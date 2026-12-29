import Foundation
import Engine
import StoreCore

/* What the current app's own iOS plugins were handed, worked out here so it is tested on Linux:
   the workout each saved session becomes in Apple Health (the web's healthWorkouts.plan), the
   lines on the lock screen while you lift (liveSessionSet), the widget's snapshot
   (pushChargeToWidget), tonight's bedtime (bedtimeAdvice) and when each reminder goes off
   (bedtimeRemindAt, scheduleWeekRecap), and where a tap on a widget or a reminder lands
   (handleWidgetLink). native/App does the HealthKit, ActivityKit, WidgetKit and notification
   calls with these. */

extension AppDay {
    /// localDateFrom(day).getTime(): local midnight of a YYYY-MM-DD, epoch ms.
    public func midnightMs(_ day: String) -> Double { atMs(day, hour: 0) }
    /// That hour by the clock on the wall, on the days the clocks change too.
    public func atMs(_ day: String, hour: Int) -> Double {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: hour)) else { return .nan }
        return d.timeIntervalSince1970 * 1000
    }
}

extension JSONValue {
    /// JavaScript's truthiness, for the fields the web tests with `||`.
    var jsTruthy: Bool {
        switch self {
        case .null: return false
        case .bool(let b): return b
        case .number(let n): let d = n.double; return d != 0 && !d.isNaN
        case .string(let s): return !s.isEmpty
        case .array, .object: return true
        }
    }
    /// `+x` in JavaScript, for numbers and numeric strings (NaN otherwise).
    var jsNumber: Double {
        switch self {
        case .number(let n): return n.double
        case .string(let s): let t = s.trimmingCharacters(in: .whitespaces); return t.isEmpty ? 0 : plainDecimal(t) ?? .nan
        case .bool(let b): return b ? 1 : 0
        case .null: return 0
        default: return .nan
        }
    }
}

/* ---------- APPLE HEALTH: SEND WORKOUTS (the web's healthWorkouts) ----------
   Every lift, run, mobility session or conditioning piece logged here goes to Apple Health as a
   workout with an estimate of the active calories. Runs that came from Health are never written
   back. The session key is the workout's external id, so saving again replaces it. Settings ›
   Apple Health switches it off (settings:healthWrite = "off"). */
public enum HealthWorkout {
    public static let settingKey = "settings:healthWrite"
    public static let met: [String: Double] = ["strength": 5, "run": 9.8, "mobility": 2.5, "conditioning": 8, "walk": 3.5, "cycle": 7, "other": 5,
                                             "stairs": 9.3, "row": 7.3, "elliptical": 7, "swim": 8]

    public struct Workout: Equatable {
        public var id: String
        public var kind: String
        public var startMs: Double
        public var endMs: Double
        public var kcal: Double
        public var km: Double
    }

    /// On unless switched off; never for sample data (made-up sessions stay out of Apple Health).
    public static func on(_ records: RecordBag) -> Bool { !SampleData.isOn(records) && records.string(settingKey) != "off" }

    public static func kind(_ s: JSONObject) -> String {
        let t = (s.string("type") ?? "").lowercased()
        if t == "cardio" { return CardioKind.of(s.string("machine")).health }
        if t == "strength" { return "strength" }
        if t == "run" { return "run" }
        if t == "mobility" { return "mobility" }
        if t.range(of: "metcon|finisher|condition|hiit", options: .regularExpression) != nil { return "conditioning" }
        if t == "walk" { return "walk" }
        if t == "cycle" || t == "bike" { return "cycle" }
        return "other"
    }

    static func sets(_ s: JSONObject) -> Int {
        (s.objects("exercises") ?? []).reduce(0) { n, e in
            let v = e["sets"]?.jsNumber ?? .nan
            if v.isFinite, v != 0 { return n + Whole.int(v) }
            return n + (e["repsPerSet"]?.array?.count ?? 0)
        }
    }

    /// plan(key, s, kg): the workout for one saved session, or nil when it should not go to Health.
    public static func plan(key: String, session s: JSONObject, kg: Double) -> Workout? {
        if s.string("source") == "Apple Health" || (s["healthStart"]?.jsTruthy ?? false) || (s["health"]?.jsTruthy ?? false)
            || (s["fromHealth"]?.jsTruthy ?? false) { return nil }
        // Brought in from another app, which wrote its own.
        if HistoryImport.Source(rawValue: s.string("source") ?? "") != nil { return nil }
        let kind = kind(s)
        let end = s["timestamp"]?.jsNumber ?? .nan
        guard end > 0 else { return nil }
        var km = s["distanceKm"]?.jsNumber ?? 0, dur = s["durationMin"]?.jsNumber ?? 0
        if !km.isFinite || km == 0 { km = 0 }
        if !dur.isFinite { dur = 0 }
        if dur == 0 {
            switch kind {
            case "strength":
                let n = sets(s); guard n > 0 else { return nil }
                dur = min(90, max(15, JS.round(Double(n) * 2.5)))
            case "run":
                guard km != 0 else { return nil }
                dur = JS.round(km * 6)
            case "mobility":
                var h = s["totalHoldSeconds"]?.jsNumber ?? 0
                if !h.isFinite { h = 0 }
                if h == 0 && (s["stretches"]?.array ?? []).isEmpty { return nil }
                let m = JS.round(h / 60 * 1.5)
                dur = min(45, max(5, m != 0 ? m : 10))
            default: dur = 20
            }
        }
        guard dur >= 3, dur <= 300 else { return nil }
        let started = s["startedAt"]?.jsNumber ?? .nan
        let start = (started > 0 && started < end && end - started <= dur * 60000 * 1.5 + 600000) ? started : end - dur * 60000
        let w = kg > 30 && kg < 250 ? kg : 75, hrs = (end - start) / 3_600_000
        let own = isCardio(s) ? s.number("kcal") ?? 0 : 0
        let kcal = own > 0 ? own : kind == "run" && km != 0 ? km * w * 0.95 : (met[kind]! - 1) * w * hrs
        return Workout(id: key, kind: kind, startMs: start, endMs: end, kcal: JS.round(kcal), km: km != 0 ? JS.round(km * 100) / 100 : 0)
    }

    /// The body weight the calories are worked from: the newest bodymetrics weight in 30 days, else 75.
    public static func weight(_ records: RecordBag, today: String) -> Double {
        for i in 0..<30 {
            if let w = records.object("bodymetrics:\(Day.shift(today, -i))")?.number("weight"), w > 0 { return w }
        }
        return 75
    }

    /// send(key): the workout for a session as it is stored now, if it should go (old history is
    /// not back-filled: sessions more than 14 days back are left alone).
    public static func workout(key: String, records: RecordBag, today: String) -> Workout? {
        guard let s = records.object(key), let date = s.string("date"), !date.isEmpty, date >= Day.shift(today, -14) else { return nil }
        return plan(key: key, session: s, kg: weight(records, today: today))
    }

    /// flushDeletes: many sessions deleted at once is a wipe, and Health keeps its history.
    public static func deletesToSend(_ keys: [String]) -> [String] { keys.count > 3 ? [] : keys }

    /// fillSessionHR's candidates: today's and the two days before's sessions logged here that
    /// have no heart rate yet and have been tried fewer than five times, five minutes after they ended.
    public static func heartRateDue(records: RecordBag, today: String, nowMs: Double) -> [Workout] {
        var out: [Workout] = []
        for i in 0...2 {
            for k in records.keys(prefix: "training:\(Day.shift(today, -i)):") {
                guard let s = records.object(k) else { continue }
                if (s.number("avgHR") ?? 0) > 0 || (s.number("hrTries") ?? 0) >= 5 || s.string("source") == "Apple Health"
                    || (s["healthStart"]?.jsTruthy ?? false) || s.string("type") == "run" { continue }
                guard let w = plan(key: k, session: s, kg: 75), nowMs - w.endMs >= 5 * 60000 else { continue }
                out.append(w)
            }
        }
        return out
    }

    /// What a heart-rate read does to the session: avgHR and maxHR with five or more samples,
    /// otherwise one more try counted.
    public static func withHeartRate(_ s: JSONObject, n: Int, avg: Double, max: Double) -> JSONObject {
        var o = s
        if n >= 5 && avg > 0 {
            o["avgHR"] = .number(avg); o["maxHR"] = .number(max); o["hrTries"] = nil
        } else {
            o["hrTries"] = .number(Whole.int((s.number("hrTries") ?? 0) + 1))
        }
        return o
    }
}

/* ---------- THE SESSION ON THE LOCK SCREEN (liveSessionSet) ---------- */
public enum LiveSessionText {
    public struct Lines: Equatable { public var exercise: String; public var detail: String; public var next: String }

    static func n(_ v: Double) -> String { JS.str((v * 100).rounded() / 100) }

    /// After set `i` of a lift is ticked: the lift, "Set 3 of 5 · 60 kg × 8", and what to load next.
    public static func set(name: String, index i: Int, sets: [(reps: Double?, weight: Double?, done: Bool)], unit: String = "kg", units: Units = .metric) -> Lines? {
        guard i >= 0, i < sets.count else { return nil }
        let x = sets[i]
        let detail = "Set \(i + 1) of \(sets.count) \u{00B7} " + (x.weight.map { "\(n($0)) \(unit) \u{00D7} \(n(x.reps ?? 0))" } ?? "\(n(x.reps ?? 0)) reps")
        let nx = sets[(i + 1)...].first { !$0.done }
        let next = nx.map { s in "Next \u{00B7} " + (s.weight.map { "\(n($0)) \(unit) \u{00D7} \(s.reps.map(n) ?? "?")" } ?? "\(s.reps.map(n) ?? "?") reps") } ?? "Last set of this lift"
        return Lines(exercise: name.isEmpty ? "Set" : name, detail: units.text(detail), next: units.text(next))
    }
}

/* ---------- TONIGHT'S BEDTIME (bedtimeAdvice) ----------
   Only before a hard day (a lift, or a long, tempo, interval, sprint or fartlek run), and only
   once there are 14 nights with a score. */
public struct BedtimeAdvice: Equatable {
    public static let hardRuns = ["long", "tempo", "interval", "sprint", "fartlek"]
    public static let fromHour = 19.0
    public var bed: String
    public var bedMin: Double
    public var wake: String
    public var need: Double
    public var overhead: Double
    public var pred: Double?
    public var kind: String
    public var title: String

    static func weekend(_ d: String) -> Bool { Day.weekdayMon0(d) >= 5 }

    public init?(day: AppDay, records: RecordBag, sr: Readiness.Result) {
        guard sr.available else { return nil }
        let series = sr.shownSeries
        let tomorrow = Day.shift(day.today, 1)
        var hard: JSONObject? = nil
        for sl in ["am", "pm"] {
            guard let b = records.object("weekplan:\(tomorrow):\(sl)"), hard == nil else { continue }
            if b.string("type") == "strength" || (b.string("type") == "run" && Self.hardRuns.contains(b.object("details")?.string("runType") ?? "")) { hard = b }
        }
        guard let hard else { return nil }
        func toMin(_ c: JSONValue?) -> Double? {
            guard let s = c?.string else { return nil }
            let a = s.split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
            guard let h = a.first ?? nil else { return nil }
            return h * 60 + ((a.count > 1 ? a[1] : nil) ?? 0)
        }
        func weekend(_ d: String) -> Bool { Self.weekend(d) }
        var pairs: [(h: Double, s: Double)] = [], wakes: [Double] = [], wakesSame: [Double] = [], over: [Double] = []
        for i in 0...60 {
            let d = Day.shift(day.today, -i)
            guard let e = records.object("entry:\(d)") else { continue }
            let hrs = e["durationHrs"]?.jsNumber ?? .nan
            if hrs > 0, let sc = series[d] { pairs.append((hrs, sc)) }
            let w = toMin(e["wakeClock"])
            if i <= 28, let w { wakes.append(w); if weekend(d) == weekend(tomorrow) { wakesSame.append(w) } }
            if let w, let b = toMin(e["bedClock"]), hrs > 0 {
                let tib = (w - b + 1440).truncatingRemainder(dividingBy: 1440), o = tib - hrs * 60
                if o >= 0 && o <= 180 { over.append(o) }
            }
        }
        guard pairs.count >= 14, let wake = JS.median(wakesSame.count >= 3 ? wakesSame : wakes) else { return nil }
        // The need on record (NightPlan keeps settings:sleepNeed from the signs of debt: SleepNeed).
        let need = Signal.sleepNeed(records.object("settings:sleepNeed")?.number("h"))
        let overhead = max(0, min(90, over.count >= 5 ? JS.median(over)! : 20))
        let bedRaw = ((wake - need * 60 - overhead).truncatingRemainder(dividingBy: 1440) + 1440).truncatingRemainder(dividingBy: 1440)
        let bed = (JS.round(bedRaw / 5) * 5).truncatingRemainder(dividingBy: 1440)
        let mh = pairs.reduce(0) { $0 + $1.h } / Double(pairs.count), ms = pairs.reduce(0) { $0 + $1.s } / Double(pairs.count)
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for p in pairs { sxy += (p.h - mh) * (p.s - ms); sxx += (p.h - mh) * (p.h - mh); syy += (p.s - ms) * (p.s - ms) }
        let slope = sxx > 0 ? sxy / sxx : 0, r = sxx > 0 && syy > 0 ? sxy / (sxx * syy).squareRoot() : 0
        pred = slope > 0 && r > 0.15 ? max(0, min(100, JS.round(ms + slope * (need - mh)))) : nil
        func clock(_ m: Double) -> String {
            // Whole minutes first, then hours and minutes: 419.5 is 07:00, never 06:60.
            let t = ((Whole.int(JS.round(m)) % 1440) + 1440) % 1440
            return String(format: "%02d:%02d", t / 60, t % 60)
        }
        self.bed = clock(bed); bedMin = bed; self.wake = clock(wake)
        // A sleep plan for a flight is running: tonight's bedtime is the plan's, here too.
        if let t = FlightPlan.tonight(records, day: day, otherwise: clock(bed)), let fb = MorningCheckIn.minutes(t) {
            self.bed = t; bedMin = Double(fb)
        }
        self.need = need; self.overhead = JS.round(overhead)
        kind = hard.string("type") == "run" ? "run" : "lift"
        title = PlannedWeek.title(hard)
    }
}

/* ---------- WHEN EACH REMINDER GOES OFF ---------- */
public enum ReminderTimes {
    public static let bedtimeKey = "settings:bedtimeReminder", bedtimeLeadMin = 30.0
    public static func bedtimeOn(_ records: RecordBag) -> Bool { !SampleData.isOn(records) && Sections.recoverOn(records) && records.object(bedtimeKey)?.bool("on") == true }

    /// bedtimeRemindAt: half an hour before tonight's bedtime (a bedtime after midnight is
    /// tomorrow's clock), epoch ms.
    public static func bedtime(_ a: BedtimeAdvice, day: AppDay) -> Double {
        var at = day.midnightMs(day.today) + a.bedMin * 60000
        if a.bedMin < 12 * 60 { at += 86_400_000 }
        return at - bedtimeLeadMin * 60000
    }
    /// Half an hour before a bedtime on Recover ("22:35"), whatever tomorrow holds: epoch ms and its clock.
    public static func tonight(bed: String, day: AppDay) -> (atMs: Double, clock: String)? {
        guard let m = MorningCheckIn.minutes(bed) else { return nil }
        let late = m < 12 * 60 ? m + 1440 : m
        return (day.midnightMs(day.today) + Double(late) * 60000 - bedtimeLeadMin * 60000, MorningCheckIn.clock(late - Int(bedtimeLeadMin)))
    }
    /// The bedtime reminder's words.
    public static func bedtimeText(_ a: BedtimeAdvice) -> (title: String, body: String) {
        ("Bed by \(a.bed)", "Tomorrow is \(a.title).\(a.pred.map { " A night like that has you waking near \(JS.str($0))." } ?? "")")
    }

    /// scheduleWeekRecap: the coming Sunday at 19:00, or the one after if that has passed.
    public static func weekRecap(nowMs: Double, timeZone: TimeZone) -> Double {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let now = Date(timeIntervalSince1970: nowMs / 1000)
        var c = cal.dateComponents([.year, .month, .day, .weekday], from: now)
        let add = (7 - (c.weekday! - 1)) % 7
        c.hour = 19; c.minute = 0; c.second = 0; c.weekday = nil
        var d = cal.date(byAdding: .day, value: add, to: cal.date(from: c)!)!
        if d.timeIntervalSince1970 * 1000 <= nowMs { d = cal.date(byAdding: .day, value: 7, to: d)! }
        return d.timeIntervalSince1970 * 1000
    }
    public static func weekRecapOn(_ records: RecordBag) -> Bool { !SampleData.isOn(records) && records.string("settings:weekRecap") != "off" }

    /* WORKOUT REMINDERS (settings:workoutReminders): 7:00 on each of the next seven days with a
       session planned, naming it; none on a day already trained, or once 7:00 has passed. The
       web's switch scheduled nothing. */
    public static let workoutHour = 7
    public static func workoutOn(_ records: RecordBag) -> Bool {
        if SampleData.isOn(records) { return false }      // no reminders from made-up plans
        return records["settings:workoutReminders"]?.lenientBool ?? (records.string("settings:workoutReminders") == "on")
    }
    public struct Nudge: Equatable { public var id: String, atMs: Double, title: String, body: String }
    /// The ids a schedule may leave behind (cancelled before each schedule).
    public static func workoutIds(_ day: AppDay) -> [String] { (-1..<8).map { "workout:" + Day.shift(day.today, $0) } }
    public static func workouts(_ records: RecordBag, day: AppDay) -> [Nudge] {
        guard workoutOn(records) else { return [] }
        var out: [Nudge] = []
        for i in 0..<7 {
            let d = Day.shift(day.today, i)
            let blocks = ["am", "pm"].compactMap { records.object("weekplan:\(d):\($0)") }.filter { ($0.string("type") ?? "rest") != "rest" }
            guard !blocks.isEmpty, records.keys(prefix: "training:\(d):").allSatisfy({ records.object($0).map { isCardio($0) || $0.string("type") == "mobility" && !blocks.contains { $0.string("type") == "mobility" } } ?? false }) else { continue }
            let at = day.atMs(d, hour: workoutHour)
            guard at > day.nowMs else { continue }
            let names = blocks.map(PlannedWeek.title)
            out.append(Nudge(id: "workout:\(d)", atMs: at, title: names.joined(separator: " and ") + " today",
                             body: blocks.count > 1 ? "Two sessions planned. Open Uptempo when you\u{2019}re ready." : "Open Uptempo when you\u{2019}re ready to start."))
        }
        return out
    }
    public static let weekRecapText = (title: "Your week", body: "Your week in review is ready. Take a look, and share it if you like.")
}

/* ---------- WHERE A TAP LANDS (handleWidgetLink) ----------
   dogfood://today, dogfood://session (today's session still to do), dogfood://review (the week
   in review), dogfood://recover (Recover). */
public enum DeepLink: Equatable {
    case today, session, review, recover
    public static let scheme = "dogfood"
    public init?(scheme: String?, host: String?) {
        guard scheme == Self.scheme else { return nil }
        switch host ?? "today" {
        case "session": self = .session
        case "review": self = .review
        case "recover": self = .recover
        default: self = .today
        }
    }
}

/* ---------- THE WIDGET'S SNAPSHOT (pushChargeToWidget) ----------
   What the headline shows, and nothing on a day with no reading, so last night's number never
   sits on the lock screen the next morning. The widget carries the long-day points on by the
   clock, so it is sent the charge without them and the moment they start. */
public enum WidgetSnapshot {
    public static let group = "group.com.touringgroup.dogfood"
    public static let key = "chargeSnapshot"
    public static let sessionTypical = 13.0, sessionMin = 4.0, sessionMax = 30.0

    /// The fields WidgetBridgePlugin.update wrote, in its order, without updatedAt.
    public static func build(_ r: Readings, bedtime: BedtimeAdvice?) -> JSONObject {
        let day = r.day, t = day.today, records = r.records
        // Made-up numbers never go to the Home or Lock Screen: the widget says sample data is on.
        if SampleData.isOn(records) { return JSONObject([("day", .string(t)), ("sample", .bool(true))]) }
        if !Sections.recoverOn(records) { return Sections.widget(day: day, records: records, content: r.content) }
        guard let ch = r.charge else { return JSONObject([("day", .string(t))]) }
        let shown = ch.charge
        var merged: [(label: String, pts: Double, n: Int)] = []
        var longPts = 0.0
        for p in ch.parts {
            if p.label == "long day" { longPts += p.pts; continue }
            if let i = merged.firstIndex(where: { $0.label == p.label }) { merged[i].pts += p.pts; merged[i].n += 1 }
            else { merged.append((p.label, p.pts, 1)) }
        }
        var wakeH = 7.0
        if let w = records.object("entry:\(t)")?.string("wakeClock") {
            let a = w.split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
            if let h = a.first ?? nil { wakeH = h + ((a.count > 1 ? a[1] : nil) ?? 0) / 60 }
        }
        let longFrom = day.midnightMs(t) + (wakeH + Charge.longDayH) * 3_600_000
        var session = "", nextLabel = "", nextCost = 0.0, link = "today"
        let today = Today(day: day, records: records, content: r.content)
        if let b = today.block, let type = b.string("type"), type == "strength" || type == "run" {
            let done = Readings.sessions(records).contains { $0.date == t && $0.type == type }
            session = done ? "Done for today" : PlannedWeek.title(b)
            if !done {
                nextCost = JS.round(max(sessionMin, min(sessionMax, sessionTypical * ch.drainFactor)))
                nextLabel = type == "run" ? "Run" : "Lift"
                link = "session"
            }
        }
        var lastPerf = ""
        let plan = Readings.planLookup(records)
        for d in [t, Day.shift(t, -1)] {
            if let p = Performance.session(d, r.inputs, plan: plan).last {
                lastPerf = "\(p.kind == "run" ? "Run" : "Lift")\(d == t ? "" : " yesterday") scored \(p.score)"
                break
            }
        }
        var o = JSONObject()
        o["day"] = .string(t)
        o["charge"] = .number(Whole.int(JS.round(shown)))
        o["base"] = .number(Whole.int(JS.round(shown + longPts)))
        o["start"] = .number(Whole.int(JS.round(ch.start)))
        o["drain"] = .string(merged.map { "\($0.n > 1 ? $0.label + "s" : $0.label) " + ($0.pts < 0 ? "+" + JS.str(-$0.pts) : "\u{2212}" + JS.str($0.pts)) }.joined(separator: " \u{00B7} "))
        o["session"] = .string(session)
        o["longFrom"] = .number(longFrom)
        o["longMax"] = .number(Int(Charge.longDayMax))
        if !nextLabel.isEmpty { o["nextLabel"] = .string(nextLabel) }
        if nextCost > 0 { o["nextCost"] = .number(Whole.int(nextCost)) }
        if !lastPerf.isEmpty { o["lastPerf"] = .string(lastPerf) }
        o["link"] = .string(link)
        if let a = bedtime { o["bedtime"] = .string("Bed by \(a.bed) for tomorrow\u{2019}s \(a.kind)") }
        o["bedtimeFrom"] = .number(day.midnightMs(t) + BedtimeAdvice.fromHour * 3_600_000)
        let wakeMs = day.midnightMs(t) + wakeH * 3_600_000
        o["bedAt"] = .number(Whole.int(JS.round(bedAt(records, day: day, wakeMs: wakeMs) / 60000)))
        o["line"] = .array(line(ch, wakeMs: wakeMs, nowMs: day.nowMs).flatMap { [JSONValue.number(Whole.int(JS.round($0.ms / 60000))), .number(Whole.int(JS.round($0.v)))] })
        return o
    }

    /* WHERE THE WIDGET'S DAY ENDS: tonight at the median bedtime of the last fourteen nights
       logged (a bedtime after midnight counts as late, not early), or sixteen hours after waking
       with fewer than three. In ms. */
    public static func bedAt(_ records: RecordBag, day: AppDay, wakeMs: Double) -> Double {
        var mins: [Double] = []
        for i in 1...14 {
            guard let c = records.object("entry:\(Day.shift(day.today, -i + 1))")?.string("bedClock") else { continue }
            let a = c.split(separator: ":").compactMap { Double($0) }
            guard a.count == 2 else { continue }
            var m = a[0] * 60 + a[1]
            if m < 12 * 60 { m += 24 * 60 }
            mins.append(m)
        }
        guard mins.count >= 3 else { return wakeMs + 16 * 3_600_000 }
        let sorted = mins.sorted()
        let mid = sorted[sorted.count / 2]
        return max(wakeMs + 6 * 3_600_000, day.midnightMs(day.today) + mid * 60_000)
    }

    /* THE DAY SO FAR, for the widget's line: Charge from waking to now, as (minute since 1970, Charge)
       pairs. Sessions with a time drop at that time; the drain with no time (steps, the day's load)
       runs down evenly from waking to now; the long-day points are left out, as the widget adds them
       by the clock. It ends on "base", the headline without the long day. */
    public static func line(_ ch: Charge.Result, wakeMs: Double, nowMs: Double) -> [(ms: Double, v: Double)] {
        let end = max(nowMs, wakeMs + 60_000)
        let timed = ch.parts.filter { p in p.label != "long day" && (p.at ?? 0) > wakeMs && (p.at ?? 0) < end }
            .sorted { ($0.at ?? 0) < ($1.at ?? 0) }
        let steady = ch.parts.filter { $0.label != "long day" }.reduce(0) { $0 + $1.pts } - timed.reduce(0) { $0 + $1.pts }
        let span = end - wakeMs
        func value(_ ms: Double, dropped: Double) -> Double {
            max(0, min(100, ch.start - steady * (ms - wakeMs) / span - dropped))
        }
        var out: [(ms: Double, v: Double)] = [(wakeMs, ch.start)]
        var dropped = 0.0
        for p in timed {
            let at = p.at!
            out.append((at, value(at, dropped: dropped)))
            dropped += p.pts
            // A session takes its points over about forty minutes, not in an instant.
            let after = min(end, at + 40 * 60_000)
            out.append((after, value(after, dropped: dropped)))
        }
        out.append((end, value(end, dropped: dropped)))
        return out.filter { $0.ms <= end }
    }
}

/* ---------- THE BEDTIME NOTE ON TRAIN (renderBedtimeNote) ----------
   From 19:00, before a hard day: the bedtime and the Charge a night like that has given you,
   the reasoning, and the offer to be reminded while there is still a reminder to give tonight. */
public struct BedtimeNote: Equatable {
    public var time: String
    public var forecast: String?
    public var text: String
    /// "hh:mm" of the reminder on offer, or nil when there is none to give.
    public var remindAt: String?

    public init?(_ a: BedtimeAdvice?, day: AppDay, nowMs: Double, records: RecordBag) {
        guard let a else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let now = Date(timeIntervalSince1970: nowMs / 1000)
        let c = cal.dateComponents([.hour, .minute], from: now)
        let nowMin = Double(c.hour! * 60 + c.minute!)
        guard nowMin >= BedtimeAdvice.fromHour * 60 else { return nil }
        let past = a.bedMin >= BedtimeAdvice.fromHour * 60 && nowMin > a.bedMin
        time = (past ? "Past " : "Bed by ") + a.bed
        forecast = a.pred.map { "wake near \(JS.str($0))" }
        let h = a.need, m = Whole.int(JS.round(h.truncatingRemainder(dividingBy: 1) * 60))
        let needText = "\(Whole.int(h.rounded(.down))) h" + (m != 0 ? " " + String(format: "%02d", m) : "")
        text = "Tomorrow is \(a.title). You need about \(needText) asleep, you usually wake at \(a.wake)"
            + (a.overhead != 0 ? " and spend about \(JS.str(a.overhead)) min of the night awake" : "") + "."
            + (past ? " Sooner is still better than later." : "")
        let at = ReminderTimes.bedtime(a, day: day)
        if !past, !ReminderTimes.bedtimeOn(records), at > nowMs {
            let t = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: at / 1000))
            remindAt = String(format: "%02d:%02d", t.hour!, t.minute!)
        } else { remindAt = nil }
    }
}
