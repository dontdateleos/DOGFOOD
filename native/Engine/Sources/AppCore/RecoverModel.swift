import Foundation
import Engine
import StoreCore

/* Recover (the old app's Recover tab, recPaint): Charge, Sleep, Streak and Mind, Today and Week.
   Charge shows the score out of 100 with its gauge of fifty ticks and your normal, the band's
   word and one sentence, and the two readings that feed it (sleep, resting heart rate). Sleep
   shows last night against your need, a bedtime and training against sleep; Streak the
   check-in, training and sleep streaks; Mind today's meditation minutes. */
public struct RecoverScreen {
    public enum Chip: String, CaseIterable { case charge, sleep, streak, mind }
    public struct Row: Equatable { public var key: String, icon: String, title: String, sub: String, value: String? }
    public struct Hero: Equatable {
        public var title: String, figure: String, button: String
        public var band: Band.Mark?
    }
    public struct Gauge: Equatable {
        public var value: Double
        /// Ticks in ink (of fifty): half the score.
        public var on: Int
        /// "Your normal ~50" and where it sits along the line (26 to 74%).
        public var normal: String?
        public var normalAt: Double
    }
    public struct Bars: Equatable { public var title: String, note: String, values: [Double?], labels: [String], line: Double?, lineLabel: String, text: [String], today: Int? }

    public let readings: Readings
    public let pillars: Pillars.Scores
    public let balance: Pillars.Balance
    let records: RecordBag
    let day: AppDay
    /// Last seven nights' hours (0 when not logged), oldest first; the last is last night.
    let sleepWeek: [Double]
    let night: JSONObject?
    public let rhr: Double?
    let rhrDate: String?
    public let plan: NightPlan
    public let checkins: (n: Int, todayDone: Bool, week: [Bool])
    public let trainStreak: (n: Int, thisWeek: Int, need: Int, frozen: Int)
    public let sleepStreak: Int
    public let mind: (today: Double, week: [Double], weekTotal: Double, streak: Int)
    /// What would help most today, sleep timing, today's session as Charge changed it, and the
    /// body (injuries, mobility): RecoverMore.swift.
    public let help: Help?
    public let timing: Timing?
    public let session: Session?
    public let body: [BodyRow]
    /// Writes the app makes when it reads Recover: the morning Charge it kept, a newly learned sleep need.
    public let writes: [(key: String, value: JSONValue)]

    /// `readings`: the same day's readings of the same records, when already worked out.
    public init(day: AppDay, records: RecordBag, content: EngineContent, readings: Readings? = nil) {
        self.day = day
        var recs = records
        let r0 = readings ?? Readings(day: day, records: records, content: content)
        var writes: [(String, JSONValue)] = []
        if let v = r0.chargeWokeWrite { writes.append(("chargeWoke:\(day.today)", .object(JSONObject([("v", .number(v))])))) }
        // Tonight, from your own nights (nightPlan): it can learn a new sleep need, which the
        // scores below then read.
        let np = NightPlan(day: day, records: records, sr: r0.sr, content: content)
        plan = np
        if let s = np.learnedWrite {
            let v = JSONValue.object(JSONObject([("h", .number(s.h)), ("at", .string(s.at)), ("v", .number(2)), ("state", .string(s.state))]))
            writes.append(("settings:sleepNeed", v)); recs.set("settings:sleepNeed", v)
        }
        self.writes = writes
        self.records = recs
        self.readings = r0
        let P = Pillars(day: day, records: recs, content: content)
        pillars = P.scores()
        balance = P.balance()
        var sw: [Double] = [], rhr: Double? = nil, rhrDate: String? = nil
        for d in day.lastSevenDays {
            let e = recs.object("entry:\(d)")
            sw.append(e?.number("durationHrs") ?? 0)
            if let h = e?.number("restingHR") { rhr = h; rhrDate = d }
        }
        sleepWeek = sw; self.rhr = rhr; self.rhrDate = rhrDate
        night = recs.object("entry:\(day.today)")
        checkins = Self.checkins(recs, day)
        trainStreak = Self.trainStreak(recs, day)
        sleepStreak = Self.sleepStreak(recs, day)
        mind = Self.mind(recs, day)
        let drivers = ChargeWhy.drivers(r0.sr)
        help = Self.help(drivers: drivers, plan: np, sessionDone: r0.sessionDone)
        timing = Self.timing(recs, day: day)
        let ch = r0.charge.map { JS.round($0.charge) }
        session = Self.session(records: recs, day: day, charge: ch, band: Band.of(ch, early: r0.early, target: false),
                               learned: r0.sr.available ? r0.sr.learned : nil, sessionDone: r0.sessionDone)
        body = Self.body(records: recs, day: day, muscleFatigue: drivers.contains { $0.k == "localFatigue" && $0.pts <= -1 })
    }

    // MARK: Charge

    public var charge: Double? { readings.charge.map { JS.round($0.charge) } }
    var last: Double { sleepWeek.last ?? 0 }
    var estimated: Bool { last > 0 && (night?.bool("sleepEst") ?? false) }

    public func hero(_ c: Chip) -> Hero {
        switch c {
        case .charge:
            let band = readings.sessionDone ? Band.Mark(k: "early", label: "Session done") : Band.of(charge, early: readings.early, target: false)
            return Hero(title: "Charge", figure: charge.map { "\(JS.str($0)) / 100" } ?? "Not set", button: charge != nil ? "See why" : "Check in", band: band)
        case .sleep:
            return Hero(title: "Sleep", figure: last > 0 ? hm(last) : "Not logged", button: last > 0 ? "Edit night" : "Check in",
                        band: Band.of(pillars.sleep, early: false, target: true))
        case .streak:
            return Hero(title: "Check-ins", figure: plural(checkins.n, "day"), button: checkins.todayDone ? "Done today" : "Check in", band: nil)
        case .mind:
            return Hero(title: "Mind", figure: "\(JS.str(mind.today)) min", button: "Start", band: nil)
        }
    }

    public var gauge: Gauge? {
        guard let ch = charge else { return nil }
        let v = max(0, min(100, JS.round(ch)))
        let nm = readings.early ? nil : readings.normal
        return Gauge(value: v, on: Int(floor(v / 2)), normal: nm.map { "Your normal ~\(JS.str($0))" }, normalAt: nm.map { min(74, max(26, $0)) } ?? 50)
    }

    public func status(_ c: Chip) -> (t: String, p: String) {
        switch c {
        case .sleep:
            if last == 0 { return ("", "Check in to add last night.") }
            return ("", (Band.say("sleep", pillars.sleep)?.p ?? "") + (estimated ? " Estimated." : ""))
        case .streak:
            return (checkins.todayDone ? "Checked in today" : "Not checked in yet", "")
        case .mind:
            if mind.today >= Self.mindDay { return ("Done for today", "") }
            if mind.today > 0 { return ("", "A few more minutes gets you to \(Int(Self.mindDay)).") }
            return ("", "Three minutes counts as a day.")
        case .charge:
            guard charge != nil else { return ("", "Check in and it shows up here.") }
            if readings.sessionDone {
                let woke = readings.charge.map { JS.str($0.start) } ?? ""
                return ("Woke with \(woke)", plan.pred.map { "Back to about \(JS.str($0)) by morning if you sleep \(hm(plan.need))." } ?? "It refills overnight.")
            }
            if readings.early { return ("", "Still learning your normal.") }
            return ("", Band.say("charge", charge)?.p ?? "")
        }
    }
    /// The line under the figure (stIns): the status's halves as one sentence, with the band's pill.
    public func insight(_ c: Chip) -> String {
        let s = status(c)
        return [s.t, s.p].filter { !$0.isEmpty }.joined(separator: ". ").replacingOccurrences(of: "..", with: ".")
    }

    public func rows(_ c: Chip) -> [Row] {
        switch c {
        case .charge:
            var out = [Row(key: "sleep", icon: "moon", title: "Sleep", sub: last > 0 ? hm(last) + " last night" + (estimated ? ", estimated" : "") : "Not logged for today",
                           value: pillars.sleep.map(JS.str) ?? "-")]
            if let h = rhr, let d = rhrDate {
                let when = d == day.today ? "This morning" : d == Day.shift(day.today, -1) ? "From yesterday" : "From " + Self.weekdayName(d)
                out.append(Row(key: "rhr", icon: "heart", title: "Resting heart rate", sub: when, value: "\(JS.str(h)) bpm"))
            }
            out.append(Self.tomorrowRow(plan: plan, hm: hm))
            return out
        case .sleep:
            var out: [Row] = [Self.timingRow(timing)]
            if let bed = plan.bed { out.append(Row(key: "bed", icon: "moon", title: "Lights out by \(bed)", sub: "For \(hm(plan.need)) of sleep", value: "")) }
            // The sleep need everything here measures against (SleepNeed), and how sure it is.
            let settled = Pillars.sleepNeedWords(records).learning.isEmpty
            out.append(Row(key: "need", icon: "moon", title: "Your sleep need", sub: settled ? "Settled from your nights" : "Still learning from your nights", value: hm(plan.need)))
            let B = balance
            let sub = B.score != nil ? (B.acwr.map { "Training \(JS.str(JS.round($0 * 100)))% of your usual week" } ?? "Not enough training logged to compare") : "Needs three nights of sleep logged"
            out.append(Row(key: "balance", icon: "scale", title: "Training and sleep", sub: sub, value: B.score.map(JS.str) ?? "-"))
            return out
        case .streak:
            let t = trainStreak
            return [Row(key: "train", icon: "flame", title: "Training streak",
                        sub: "\(t.thisWeek) of \(t.need) sessions this week" + (t.frozen > 0 ? " \u{00B7} \(plural(t.frozen, "week")) paused" : ""), value: plural(t.n, "week")),
                    Row(key: "sleepstreak", icon: "moon", title: "Sleep streak", sub: "Week averaging 7 h or more", value: plural(sleepStreak, "night"))]
        case .mind:
            return [Row(key: "mindweek", icon: "flame", title: "Mind streak", sub: "\(Int(Self.mindCounts)) min or more a day", value: plural(mind.streak, "day")),
                    Row(key: "mindlog", icon: "plus", title: "Log minutes", sub: "From another app", value: "")]
        }
    }

    // MARK: Week

    public var weekLabels: [String] { day.weekDates.map(Self.dayLetter) }
    var todayIndex: Int? { day.weekDates.firstIndex(of: day.today) }
    public func week(_ c: Chip) -> Bars? {
        let dates = day.weekDates
        switch c {
        case .charge:
            let vals = dates.map { $0 > day.today ? nil : readings.chargeOn($0) }
            let cv = vals.compactMap { $0 }
            let avg = cv.isEmpty ? nil : JS.round(cv.reduce(0, +) / Double(cv.count))
            return Bars(title: "Charge", note: avg.map { "Average \(JS.str($0))" } ?? "Each morning", values: vals, labels: weekLabels, line: 50, lineLabel: "Your normal",
                        text: vals.map { v in v.flatMap { $0 > 0 ? JS.str(JS.round($0)) : nil } ?? "" }, today: todayIndex)
        case .sleep:
            let vals = dates.map { d -> Double? in d > day.today ? 0 : (records.object("entry:\(d)")?.number("durationHrs") ?? 0) }
            let lg = vals.compactMap { $0 }.filter { $0 > 0 }
            return Bars(title: "Sleep", note: lg.isEmpty ? "Nothing logged this week" : "Average " + hm(lg.reduce(0, +) / Double(lg.count)), values: vals, labels: weekLabels,
                        line: plan.need, lineLabel: hm(plan.need), text: vals.map { v in v.flatMap { $0 > 0 ? hmShort($0) : nil } ?? "" }, today: todayIndex)
        case .mind:
            return Bars(title: "Minutes", note: mind.weekTotal > 0 ? "\(JS.str(mind.weekTotal)) of \(Int(Self.mindWeek)) this week" : "Nothing logged yet", values: mind.week,
                        labels: weekLabels, line: Self.mindDay, lineLabel: "\(Int(Self.mindDay)) min", text: mind.week.map { $0 > 0 ? JS.str(JS.round($0)) : "" }, today: todayIndex)
        case .streak: return nil
        }
    }

    /// The card under the week's bars (rc-recap): short nights for Sleep; for Charge what helped
    /// and what cost most over the week, and one thing to do.
    public struct Recap: Equatable {
        public struct Row: Equatable { public var key: String, value: String }
        public var rows: [Row]
        public var tip: String?
    }
    static let driverFix = [
        "sleep": "Last night was short or broken. Tonight, in bed at your usual time with nothing to wake for.",
        "sleepDebt": "Several short nights are adding up. An extra 30 to 45 minutes a night for four nights pays back most of it.",
        "regularity": "Your wake time is moving around. Getting up within half an hour of the same time each day helps on its own.",
        "bedtime": "You went to bed later than usual. Your usual bedtime counts as much as the hours.",
        "fitFatigue": "Recent training is heavier than you have adapted to. That is normal in a hard block; an easier day or the deload brings it back.",
        "localFatigue": "The muscles today uses are still recovering. Go lighter on them today or train something else.",
        "form": "Recent sessions came in under your trend. A lighter week usually turns this around.",
        "rhrTrend": "Resting heart rate has been above your normal. Common after hard weeks, late meals, alcohol, or before a cold; keep intensity easy.",
        "rhrAcute": "Resting heart rate was high last night. Often a drink, a late meal, heat or stress.",
        "hrvTrend": "HRV has been under your normal. Easy training and good sleep bring it back.",
        "hrvAcute": "HRV was low last night. Often a drink, a late meal or stress.",
        "illnessCh": "Breathing rate or skin temperature is up. You may be getting ill: rest is the fast way back.",
        "activity": "Yesterday was much busier on your feet than usual. Keep today\u{2019}s extra walking easy.",
        "circadian": "You are training soon after waking. A few hours later in the day reads higher.",
        "nadir": "Your heart rate bottomed out late in the night. Late meals, alcohol and late hard sessions do this.",
        "jetLag": "Your body clock is still catching up with the time zone. Morning light and a normal bedtime speed it up.",
        "hydration": "This morning\u{2019}s weight is under your trend. Drink before you train."]
    public func recap(_ c: Chip) -> Recap? {
        let sleep = day.weekDates.map { d -> Double in d > day.today ? 0 : (records.object("entry:\(d)")?.number("durationHrs") ?? 0) }
        let lg = sleep.filter { $0 > 0 }, under = lg.filter { $0 < 7 }.count
        switch c {
        case .sleep: return Recap(rows: [.init(key: "Nights under 7 h", value: "\(under) of \(lg.count)")], tip: nil)
        case .charge:
            let dw = ChargeWhy.driversWeek(readings.sr, days: 7)
            let worst = dw.first { $0.pts <= -0.75 }, best = dw.last { $0.pts >= 0.75 }
            var rows: [Recap.Row] = []
            if let b = best { rows.append(.init(key: "Helped most", value: b.label + " " + ChargeWhy.points(b.pts))) }
            if let w = worst { rows.append(.init(key: "Cost most", value: w.label + " " + ChargeWhy.points(w.pts))) }
            let tip: String
            if let w = worst, let fix = Self.driverFix[w.k] {
                tip = fix.replacingOccurrences(of: #"^.*\.\s"#, with: "", options: .regularExpression)
            } else { tip = under >= 2 ? "More nights of 7 h or more would lift it." : "A steady week. Keep it going." }
            return Recap(rows: rows, tip: tip)
        default: return nil
        }
    }

    // MARK: helpers

    /// Hours as people say them: 7.25 is "7 h 15".
    public func hm(_ h: Double) -> String {
        let m = Int(JS.round(h * 60)), H = m / 60, M = m % 60
        return "\(H) h" + (M > 0 ? " " + String(format: "%02d", M) : "")
    }
    func hmShort(_ h: Double) -> String { let m = Int(JS.round(h * 60)); return "\(m / 60):" + String(format: "%02d", m % 60) }
    func plural(_ n: Int, _ w: String) -> String { "\(n) \(w)\(n == 1 ? "" : "s")" }
    static func dayLetter(_ d: String) -> String { ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"][Day.weekdayMon0(d)] }
    static func weekdayName(_ d: String) -> String { ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][Day.weekdayMon0(d)] }

    // MARK: streaks and minutes

    static let mindDay = 10.0, mindWeek = 70.0, mindCounts = 3.0

    /// The morning streak (__s2streak): a day counts when its check-in answered drinks or unwell.
    static func checkins(_ r: RecordBag, _ day: AppDay) -> (n: Int, todayDone: Bool, week: [Bool]) {
        var done = Set<String>()
        for k in r.keys(prefix: "entry:") {
            guard let e = r.object(k) else { continue }
            func answered(_ f: String) -> Bool { guard let v = e[f], v != .null else { return false }; return v.lenientString != "" }
            if answered("alcohol") || answered("unwell") { done.insert(String(k.dropFirst(6))) }
        }
        let today = day.today, todayDone = done.contains(today)
        let d0 = todayDone ? today : Day.shift(today, -1)
        var n = 0, gap = 0, i = 0
        while i < 400 {
            if done.contains(Day.shift(d0, -i)) { n += 1 }
            else if gap == 0 && i > 0 && n > 0 { gap = 1 }
            else { break }
            i += 1
        }
        return (n, todayDone, day.weekDates.map { done.contains($0) })
    }

    /// The training streak: weeks in a row with two or more sessions; a week ill or hurt is paused.
    static func trainStreak(_ r: RecordBag, _ day: AppDay) -> (n: Int, thisWeek: Int, need: Int, frozen: Int) {
        let need = 2
        var cnt: [String: Int] = [:]
        for s in Readings.sessions(r) where (s.type == "strength" || s.type == "run") && !s.date.isEmpty { cnt[Day.weekStart(s.date), default: 0] += 1 }
        let injuries = r.keys(prefix: "injury:").compactMap { r.object($0) }
        let w = Day.weekStart(day.today), thisWeek = cnt[w] ?? 0
        var n = thisWeek >= need ? 1 : 0, frozen = 0
        for i in 1...104 {
            let k = Day.shift(w, -7 * i)
            if (cnt[k] ?? 0) >= need { n += 1 }
            else if frozenWeek(k, r, injuries, today: day.today) { frozen += 1 }
            else { break }
        }
        return (n, thisWeek, need, frozen)
    }
    static func frozenWeek(_ monday: String, _ r: RecordBag, _ injuries: [JSONObject], today: String) -> Bool {
        var unwell = 0
        for j in 0..<7 {
            let d = Day.shift(monday, j)
            if d > today { break }
            if (r.object("entry:\(d)")?.number("unwell") ?? 0) > 0 { unwell += 1 }
            if injuries.contains(where: { injuryOn($0, d) >= 5 }) { return true }
        }
        return unwell >= 3
    }
    /// The worst rating of an injury on a day: the last check-in, else the onset rating, halving
    /// every halfLife days, never under the gate the rating crossed.
    static func injuryOn(_ inj: JSONObject, _ d: String) -> Double {
        guard let start = inj.string("date"), d >= start else { return 0 }
        if inj.bool("resolved") == true, let ro = inj.string("resolvedOn"), d >= ro { return 0 }
        let ck = (inj.objects("checkins") ?? []).filter { ($0.string("d") ?? "") <= d }.last
        let from = ck?.string("d") ?? start
        let v = ck?.number("v") ?? inj.number("onsetSeverity") ?? inj.number("initialSeverity") ?? 0
        let days = Double(Day.between(from, d))
        let floor = v >= 5 ? 5.0 : v >= 3 ? 3.0 : 0
        return max(v * pow(0.5, days / (inj.number("halfLife").flatMap { $0 != 0 ? $0 : nil } ?? 14)), floor)
    }

    /// The sleep streak: nights of 6 h or more whose seven nights average 7 h or more.
    static func sleepStreak(_ r: RecordBag, _ day: AppDay) -> Int {
        func h(_ i: Int) -> Double? { let v = r.object("entry:\(Day.shift(day.today, -i))")?.number("durationHrs"); return (v ?? 0) > 0 ? v : nil }
        var n = 0
        for i in 0..<400 {
            guard let t = h(i) else { if i == 0 { continue }; break }
            let xs = (i..<(i + 7)).compactMap(h)
            if t >= 6 && !xs.isEmpty && xs.reduce(0, +) / Double(xs.count) >= 7 { n += 1 } else { break }
        }
        return n
    }

    /// Meditation minutes: your own (mind:<date>) plus what Apple Health wrote (mindfulMin).
    static func mind(_ r: RecordBag, _ day: AppDay) -> (today: Double, week: [Double], weekTotal: Double, streak: Int) {
        func total(_ d: String) -> Double {
            let own = (r.object("mind:\(d)")?.objects("sessions") ?? []).reduce(0) { $0 + ($1.number("min") ?? 0) }
            let hl = max(0, r.object("entry:\(d)")?.number("mindfulMin") ?? 0)
            return own + hl
        }
        let week = day.weekDates.map { $0 > day.today ? 0 : total($0) }
        var streak = 0
        for i in 0..<60 { if total(Day.shift(day.today, -i)) >= mindCounts { streak += 1 } else if i > 0 { break } }
        return (total(day.today), week, week.reduce(0, +), streak)
    }
}

/* TONIGHT, FROM YOUR OWN NIGHTS (nightPlan): the hours your best mornings came after, your
   usual wake time, a bedtime, and the Charge nights like that have given you. */
public struct NightPlan {
    public var need: Double
    public var wake: String?
    public var bed: String?
    public var pred: Double?
    /// Nights the prediction stands on (of the last 28, measured, with a morning score), and
    /// whether longer nights have clearly gone with higher mornings (the slope up, r over 0.15).
    public var nights = 0
    public var predSure = false
    /// The sleep need to keep after this week's look at the signs of debt (SleepNeed), when there was one.
    public var learnedWrite: SleepNeed.Stored?

    /// The stored need as SleepNeed left it; nil for none, or one the old way learned (looked at afresh).
    static func storedNeed(_ records: RecordBag) -> SleepNeed.Stored? {
        guard let o = records.object("settings:sleepNeed"), o.number("v") == 2, let h = o.number("h"), h > 0, let at = o.string("at") else { return nil }
        return SleepNeed.Stored(h: h, at: at, state: o.string("state") ?? "learning")
    }

    /// This week's look: the measured nights of the last six weeks, each morning's body reading
    /// (HRV and resting heart rate against your own usual) and how the year's sessions went.
    static func look(day: AppDay, records: RecordBag, sr: Readiness.Result, content: EngineContent?) -> SleepNeed.Stored? {
        let stored = storedNeed(records)
        // Within the week of the last look nothing is worked out at all.
        if let s = stored, Day.number(s.at) != nil, (0..<SleepNeed.everyDays).contains(Day.between(s.at, day.today)) { return nil }
        var nights: [String: Double] = [:]
        for i in 0..<SleepNeed.windowDays {
            let d = Day.shift(day.today, -i)
            guard let e = records.object("entry:\(d)"), !(e.bool("sleepEst") ?? false), let h = e.number("durationHrs"), h > 0 else { continue }
            nights[d] = h
        }
        var body: [String: Double] = [:]
        if sr.available {
            let win = sr.win
            for (i, d) in win.dates.enumerated() where Day.between(d, day.today) < 60 {
                let v = ["hrv", "rhr"].compactMap { k -> Double? in
                    guard let ch = win.channels[k], ch.available, let a = ch.zAcuteSeries, i < a.count else { return nil }
                    return a[i]
                }
                if !v.isEmpty { body[d] = v.reduce(0, +) / Double(v.count) }
            }
        }
        var outcomes: [(date: String, y: Double)] = []
        if let content, nights.count >= SleepNeed.minNights {
            let from = Day.shift(day.today, -120)
            outcomes = Readiness.outcomeSeries(asOf: day.today, Readings.inputs(day: day, records: records, content: content)).filter { $0.date >= from }
            // The training test reads the nights before each session, further back than six weeks.
            for o in outcomes { for k in 0..<3 {
                let d = Day.shift(o.date, -k)
                if nights[d] == nil, let e = records.object("entry:\(d)"), !(e.bool("sleepEst") ?? false), let h = e.number("durationHrs"), h > 0 { nights[d] = h }
            } }
        }
        let recent = nights.filter { Day.between($0.key, day.today) < SleepNeed.windowDays }
        guard let est = SleepNeed.estimate(nights: recent, stretchNights: nights, body: body, outcomes: outcomes) else { return nil }
        return SleepNeed.next(today: day.today, stored: stored, estimate: est)
    }

    init(day: AppDay, records: RecordBag, sr: Readiness.Result, content: EngineContent? = nil) {
        let ser = sr.available ? sr.shownSeries : [:]
        var pairs: [(h: Double, s: Double)] = [], wakes: [Double] = []
        func toMin(_ c: String?) -> Double? {
            guard let c else { return nil }
            let a = c.split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
            guard let h = a.first ?? nil else { return nil }
            return h * 60 + ((a.count > 1 ? a[1] : nil) ?? 0)
        }
        for i in 1...60 {
            let d = Day.shift(day.today, -i)
            guard let e = records.object("entry:\(d)") else { continue }
            let h = e.number("durationHrs") ?? .nan
            if i <= 28, h > 0, let s = ser[d], !(e.bool("sleepEst") ?? false) { pairs.append((h, s)) }
            if i <= 28, let w = toMin(e["wakeClock"]?.string) { wakes.append(w) }
        }
        learnedWrite = Self.look(day: day, records: records, sr: sr, content: content)
        let need = Signal.sleepNeed(learnedWrite?.h ?? records.object("settings:sleepNeed")?.number("h"))
        self.need = need
        var pred: Double? = nil
        nights = pairs.count
        if pairs.count >= 7 {
            let mh = pairs.reduce(0) { $0 + $1.h } / Double(pairs.count), ms = pairs.reduce(0) { $0 + $1.s } / Double(pairs.count)
            var sxy = 0.0, sxx = 0.0, syy = 0.0
            for p in pairs { sxy += (p.h - mh) * (p.s - ms); sxx += (p.h - mh) * (p.h - mh); syy += (p.s - ms) * (p.s - ms) }
            pred = max(0, min(100, JS.round(ms + (sxx > 0 ? sxy / sxx : 0) * (need - mh))))
            predSure = sxx > 0 && syy > 0 && sxy > 0 && sxy / (sxx * syy).squareRoot() > 0.15
        }
        self.pred = pred
        let wake = JS.median(wakes)
        func clk(_ m: Double) -> String { String(format: "%02d:%02d", Int(m) / 60, Int(m) % 60) }
        if let w = wake {
            let bedMin = Double(Int(JS.round(((w - need * 60 - 15).truncatingRemainder(dividingBy: 1440) + 1440).truncatingRemainder(dividingBy: 1440) / 5) * 5) % 1440)
            bed = clk(bedMin)
            self.wake = clk(Double(Int(JS.round(w / 5) * 5) % 1440))
        } else { bed = nil; self.wake = nil }
    }
}
