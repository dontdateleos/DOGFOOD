import Foundation
import Engine
import StoreCore

/* What Apple Health's days do to the records, as the old app's syncNativeHealthOnce,
   mergeHealthFuel and autoLogHealthRuns do it. The phone reads one object per local day (the
   HealthBridge's readDays fields: sleepHours, sleepingHR, restingHR, wakeAt, runs, weightKg,
   dietaryKcal, ...); this turns them into writes:
   - entry:<day> gets resting HR (the lowest half hour asleep), breathing, steps, sleep, wake and
     bed time, and temperature against your own 30 nights, and again whenever Health has more: a
     watch sends a night in pieces. entry.fromHealth holds what Health last put there, so a value
     that no longer matches is one you typed, and it stays. A guessed night (sleepEst) gives way.
     Health's own fields (stages, runs, workouts, SpO2, mindful minutes, naps and the times awake
     in the night) are always refreshed;
   - fuel:<day>.health holds the food and water a food app wrote, with when each food entry was
     logged (Pillars.effective adds a meal logged here only when Health has nothing near it);
   - bodymetrics:<day> gets the morning weigh-in unless you saved that day yourself;
   - each run Health saw becomes a logged run (matched to the day's planned run), unless one of
     about the same length is logged already.
   Also as the old app: VO2 max is read once a day into health:vo2 ({day, samples}, a cache the
   Fitness lines read), and what Health said about weight is kept on the device
   (settings:healthWeightSeen) so Settings can say why a scale looks missing. */
public enum HealthMerge {
    public struct Result {
        public var writes: [RecordWrite] = []
        /// Days whose entry or weigh-in changed.
        public var changed: [String] = []
        /// The newest run logged from Health (yesterday or today), for the toast.
        public var freshRun: String? = nil
        /// settings:healthWeightSeen: {checked, days, latest: {date, kg} | null}. Nil when no day came back.
        public var weightSeen: JSONObject? = nil
    }

    /// Whether a day was opened at another offset from UTC (DayOpen's log) than this zone had that day.
    static func elsewhere(_ date: String, records: RecordBag, day: AppDay) -> Bool {
        guard let was = records.object(DayOpen.tzKey)?[date]?.lenientNumber else { return false }
        let p = date.split(separator: "-").compactMap { Int($0) }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        guard p.count == 3, let noon = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) else { return false }
        // An hour is a clock change, or a day opened before it.
        return abs(Double(day.timeZone.secondsFromGMT(for: noon) / 60) - was) > 60
    }

    public static func merge(days: [JSONObject], records: RecordBag, day: AppDay) -> Result {
        var bag = records
        var out = Result()
        func put(_ k: String, _ v: JSONValue) { bag.set(k, v); out.writes.append((k, v)) }
        let list = days.filter { d in
            guard let s = d.string("date"), s.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return false }
            return s <= day.today
        }
        guard let first = list.first?.string("date") else { return out }
        out.weightSeen = weightSeen(list, day: day)
        func num(_ v: JSONValue?, _ dp: Int) -> JSONValue? {
            guard case .number(let n)? = v, n.double.isFinite else { return nil }
            let p = pow(10.0, Double(dp))
            return .number(JS.round(n.double * p) / p)
        }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let iso = ISO8601DateFormatter()
        let isoFrac = ISO8601DateFormatter(); isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func date(_ s: String?) -> Date? { s.flatMap { iso.date(from: $0) ?? isoFrac.date(from: $0) } }
        func hhmm(_ v: JSONValue?) -> JSONValue? {
            guard let d = date(v?.string) else { return nil }
            let c = cal.dateComponents([.hour, .minute], from: d)
            return .string(String(format: "%02d:%02d", c.hour!, c.minute!))
        }
        // Wrist temperature against the median of up to the 30 nights before.
        var temps: [String: Double] = [:]
        for d in list { if case .number(let n)? = d["wristTempC"] { temps[d.string("date")!] = n.double } }
        for i in 1...30 {
            let k = Day.shift(first, -i)
            if case .number(let n)? = bag.object("entry:\(k)")?["wristTempC"] { temps[k] = n.double }
        }
        for d in list {
            let date = d.string("date")!
            let existing = bag.object("entry:\(date)") ?? JSONObject()
            // A day lived in another time zone: read again here its hours are cut in the wrong place, so what was read there stays.
            if date < day.today, existing.count > 0, elsewhere(date, records: records, day: day) { continue }
            var fill: [(String, JSONValue)] = []
            func missing(_ k: String) -> Bool { existing[k] == nil || existing[k] == .null }
            var from = existing.object("fromHealth") ?? JSONObject()
            let guessed = existing.bool("sleepEst") == true
            let old = existing.object("fromHealth") == nil && Self.cutShort(existing, now: d.number("sleepHours"))
            /// Health's value, unless you typed one.
            func gap(_ k: String, _ v: JSONValue?) {
                guard let v else { return }
                let same = existing[k].map(JSONWriter.compact), sleep = ["durationHrs", "wakeClock", "bedClock"].contains(k)
                guard missing(k) || same == from[k].map(JSONWriter.compact) || sleep && guessed
                        || old && (sleep || k == "restingHR" || k == "awakeMin") else { return }
                if same != JSONWriter.compact(v) { fill.append((k, v)) }
                from[k] = v
            }
            func own(_ k: String, _ v: JSONValue?) { if let v, existing[k].map(JSONWriter.compact) != JSONWriter.compact(v) { fill.append((k, v)) } }
            gap("restingHR", num(d["sleepingHR"] ?? d["restingHR"], 0))
            own("sleepingHR", num(d["sleepingHR"], 1))
            gap("respiratoryRate", num(d["respiratoryRate"], 1))
            // Never typed: the day's total so far.
            own("steps", num(d["steps"], 0))
            own("activeCalories", num(d["activeCalories"], 0))
            gap("durationHrs", num(d["sleepHours"], 2))
            gap("wakeClock", hhmm(d["wakeAt"]))
            gap("bedClock", hhmm(d["bedStart"]))
            if guessed, d["sleepHours"] != nil { fill.append(("sleepEst", .null)) }
            own("hrNadirFrac", num(d["hrNadirFrac"], 2))
            let awake = ["wakeTimeOura", "wakeTimeGarmin", "awakeMin"].contains { !missing($0) }
            if !awake { gap("awakeMin", num(d["awakeMin"], 0)) }
            own("sleepSource", d["sleepSource"]?.string.map { .string($0) })
            if case .number(let t)? = d["wristTempC"] {
                own("wristTempC", num(d["wristTempC"], 2))
                let prior = temps.filter { $0.key < date && $0.key >= Day.shift(date, -30) }.map(\.value)
                if prior.count >= 7, let m = JS.median(prior) { gap("temperatureDeviation", num(.number(t.double - m), 2)) }
            }
            if ["deepMin", "remMin", "coreMin", "awakeMin"].contains(where: { d[$0] != nil && d[$0] != .null }) {
                own("appleSleepStages", .object(JSONObject(["deepMin", "remMin", "coreMin", "awakeMin"].map { ($0, d[$0] ?? .null) })))
            }
            // An empty list is a read that found none: one deleted in Health goes here too, on a day Health has
            // other things for (a phone not allowed to read workouts sees none either, and must not take them away).
            for (field, from) in [("appleRuns", "runs"), ("appleWorkouts", "workouts")] {
                guard let a = d[from]?.array else { continue }
                if !a.isEmpty { own(field, .array(a)) }
                else if existing[field] != nil, (d.number("activeCalories") ?? 0) > 0 || d["sleepHours"] != nil { fill.append((field, .null)) }
            }
            // Naps and the times awake in the night: Health's own, kept apart from the night's hours.
            // A read that has the night but no longer has them takes them away.
            for (field, from) in [(Naps.field, "naps"), ("sleepGaps", "sleepGaps"), ("sleepStages", "sleepStages")] {
                if let a = d[from]?.array, !a.isEmpty { own(field, .array(a)) }
                else if d["sleepHours"] != nil, existing[field] != nil { fill.append((field, .null)) }
            }
            own("spo2", num(d["spo2"], 1))
            own("mindfulMin", num(d["mindfulMin"], 0))
            // Food and water from a food app.
            if let f = fuel(d, bag.object("fuel:\(date)"), nowMs: day.nowMs) { put("fuel:\(date)", .object(f)) }
            if !fill.isEmpty {
                var e = existing
                for (k, v) in fill { e[k] = k == "sleepEst" || v == .null ? nil : v }
                if from.count > 0 { e["fromHealth"] = .object(from) }
                e["date"] = .string(date)
                put("entry:\(date)", .object(e))
                out.changed.append(date)
            }
            // The scale.
            if case .number(let wn)? = d["weightKg"], wn.double > 20 {
                let bm = bag.object("bodymetrics:\(date)")
                // Yours stays; a day that holds only your height or body fat still takes the scale's weight.
                // A weigh-in you removed on the Weight page stays removed.
                if bm?.bool(WeightPage.removedFlag) != true, bm == nil || bm?.string("source") == "Apple Health" || bm?.number("weight") == nil {
                    let prevHeight = bm?["height"].flatMap { $0 == .null ? nil : $0 } ?? latestHeight(bag, before: date)
                    let bf: JSONValue = { if case .number? = d["bodyFatPct"] { return num(d["bodyFatPct"], 1)! }; return bm?["bodyFat"] ?? .null }()
                    let rec = JSONObject([("date", .string(date)), ("height", prevHeight ?? .null), ("weight", num(d["weightKg"], 1)!),
                                          ("bodyFat", bf), ("source", .string("Apple Health"))])
                    if bm == nil || bm?["weight"] != rec["weight"] || bm?["bodyFat"] != rec["bodyFat"] {
                        put("bodymetrics:\(date)", .object(rec))
                        if !out.changed.contains(date) { out.changed.append(date) }
                    }
                }
            }
        }
        // Runs Health saw become logged runs.
        var sessions = bag.keys(prefix: "training:").compactMap { bag.object($0) }
        let gone = removedRuns(bag).compactMap { HealthMerge.date($0, iso, isoFrac) }, goneAs = Set(removedRuns(bag))
        // A run typed here stands for one run in Health, not every one of its length.
        var claimed: Set<Double> = []
        for date in Array(NSOrderedSet(array: list.compactMap { $0.string("date") })) as! [String] {
            let runs = bag.object("entry:\(date)")?.objects("appleRuns") ?? []
            for r in runs {
                guard let dur = r.number("durationMin"), dur > 0 else { continue }
                let start = r.string("start")
                let began = HealthMerge.date(start, iso, isoFrac)
                // You deleted it here. A watch app that saves the run again can move its start by seconds.
                if let start, goneAs.contains(start) { continue }
                if let began, gone.contains(where: { abs($0.timeIntervalSince(began)) < 120 }) { continue }
                // Two runs that both came from Health are the same run only when they started at the
                // same time (a morning and an evening run of the same length are two); a run logged
                // here, with no start, is the same when its length is close.
                let same = sessions.first { sn in
                    guard sn.string("type") == "run" else { return false }
                    // Its start says it is the same run, whatever day it falls on here (you flew west).
                    if let start, let hs = sn.string("healthStart"), !hs.isEmpty {
                        if hs == start { return true }
                        // The same run saved again (another app's copy of it): most of one lies in the other.
                        guard let a = HealthMerge.date(hs, iso, isoFrac), let b = began else { return false }
                        let long = (sn.number("durationMin") ?? 0) * 60, mine = dur * 60
                        let over = min(a.addingTimeInterval(long), b.addingTimeInterval(mine)).timeIntervalSince(max(a, b))
                        return min(long, mine) > 0 && over > min(long, mine) / 2
                    }
                    guard sn.string("date") == date, !claimed.contains(sn.number("timestamp") ?? -1) else { return false }
                    // Typed here: the same when its length is close, or its distance is.
                    if let m = sn.number("durationMin"), abs(m - dur) <= max(5, dur * 0.2) { return true }
                    if let km = sn.number("distanceKm"), km > 0, let there = r.number("distanceKm"), there > 0 { return abs(km - there) <= max(0.3, there * 0.08) }
                    return false
                }
                if let same {
                    if same["healthStart"] == nil || same["healthStart"] == .null, let t = same.number("timestamp") { claimed.insert(t) }
                    if (same["avgHR"] == nil || same["avgHR"] == .null), let hr = r.number("avgHR"), hr > 0, same["healthStart"] == nil || same["healthStart"] == .null {
                        for k in bag.keys(prefix: "training:\(date):") {
                            guard var v = bag.object(k), v.number("timestamp") == same.number("timestamp"), v.string("type") == "run" else { continue }
                            v["avgHR"] = .number(hr); put(k, .object(v))
                        }
                    }
                    continue
                }
                var slot: String? = nil, runType: String? = nil
                let startDate = began
                // The run planned for that half of the day, else the other one, if nothing has been logged for it.
                let halves = startDate.map { cal.component(.hour, from: $0) >= 12 } == true ? ["pm", "am"] : ["am", "pm"]
                for sl in halves where slot == nil {
                    guard let b = bag.object("weekplan:\(date):\(sl)"), b.string("type") == "run",
                          !sessions.contains(where: { $0.string("date") == date && $0.string("slot") == sl && $0.string("type") == "run" }) else { continue }
                    slot = sl; runType = b.object("details")?.string("runType")
                }
                if slot == nil { slot = startDate.map { cal.component(.hour, from: $0) >= 12 ? "pm" : "am" } ?? "am" }
                let ts = startDate.map { JS.round($0.timeIntervalSince1970 * 1000) + JS.round(dur * 60000) } ?? day.nowMs
                let km = r.number("distanceKm").flatMap { $0 > 0 ? $0 : nil }
                let session = JSONObject([("date", .string(date)), ("slot", .string(slot!)), ("type", .string("run")), ("timestamp", .number(ts)),
                    ("runType", .string(runType ?? "easy")), ("distanceKm", km.map { .number($0) } ?? .null), ("durationMin", .number(dur)),
                    ("avgHR", r.number("avgHR").flatMap { $0 > 0 ? .number($0) : nil } ?? .null), ("pace", .string(km.map { pace($0, dur) } ?? "")),
                    ("notes", .string("")), ("source", .string("Apple Health")), ("healthStart", start.map { .string($0) } ?? .null),
                    ("healthSource", r.string("source").map { .string($0) } ?? .null)])
                put("training:\(date):\(JS.str(ts))", .object(session))
                sessions.append(session)
                if date >= Day.shift(day.today, -1) {
                    out.freshRun = Units(bag).text("Logged your " + (km.map { toFixed($0, 1) + " km " } ?? "") + "run from " + (r.string("source") ?? "Apple Health"))
                }
                if date == day.today && bag["sessionSummary:\(date)"] == nil { put("sessionSummary:\(date)", .object(session)) }
            }
        }
        return out
    }

    /// The runs from Apple Health you deleted here, by when they started: they are still in Health,
    /// and must not come back at the next check.
    public static let removedKey = "settings:removedHealthRuns"
    static func removedRuns(_ bag: RecordBag) -> [String] { bag.object(removedKey)?["starts"]?.array?.compactMap(\.string) ?? [] }
    /// What deleting this session writes: the record gone, and a Health run remembered.
    public static func deleting(_ key: String, records: RecordBag) -> [(key: String, value: JSONValue?)] {
        var out: [(key: String, value: JSONValue?)] = [(key: key, value: nil)]
        if let s = records.object(key)?.string("healthStart"), !s.isEmpty {
            let list = (removedRuns(records).filter { $0 != s } + [s]).suffix(100)
            out.append((key: removedKey, value: .object(JSONObject([("starts", .array(list.map { .string($0) }))]))))
        }
        return out
    }

    /// A night saved before fromHealth was kept, from the first piece of it a watch sent: the hours
    /// are shorter than Health has now and not a figure anyone types (7.43, not 7.5).
    static func cutShort(_ e: JSONObject, now: Double?) -> Bool {
        guard let now, let h = e.number("durationHrs"), e.string("sleepSource") != nil, now > h + 0.1 else { return false }
        return abs(h * 4 - (h * 4).rounded()) > 0.01 && abs(h * 100 - (h * 100).rounded()) < 0.0001
    }

    /// The night among everything slept from 6 pm to 6 pm: the longest stretch, and any other
    /// that belongs to the night. A gap under 90 minutes is lying awake; a separate sleep that ends
    /// before 9 pm or starts after 10 am is a nap, not when you went to bed or woke.
    /// Seconds from midnight (the evening before is negative).
    public static func night(_ spans: [(Double, Double)]) -> [(Double, Double)] {
        var blocks: [[(Double, Double)]] = []
        for s in spans.filter({ $0.1 > $0.0 }).sorted(by: { $0.0 < $1.0 }) {
            if let end = blocks.last?.map(\.1).max(), s.0 - end < 5400 { blocks[blocks.count - 1].append(s) } else { blocks.append([s]) }
        }
        func from(_ b: [(Double, Double)]) -> Double { b.map(\.0).min() ?? 0 }
        func to(_ b: [(Double, Double)]) -> Double { b.map(\.1).max() ?? 0 }
        // The night when there was one, even beside a longer sleep in the day.
        let nights = blocks.indices.filter { to(blocks[$0]) > -3 * 3600 && from(blocks[$0]) < 10 * 3600 && to(blocks[$0]) - from(blocks[$0]) >= 3 * 3600 }
        // Sleep that only touches the day (a nap on a day with no night recorded) is not the night, unless it is as long as one.
        let any = blocks.indices.filter { to(blocks[$0]) > -3 * 3600 && from(blocks[$0]) < 10 * 3600 || to(blocks[$0]) - from(blocks[$0]) >= 3 * 3600 }
        guard let main = (nights.isEmpty ? any : nights).max(by: { to(blocks[$0]) - from(blocks[$0]) < to(blocks[$1]) - from(blocks[$1]) }) else { return [] }
        return blocks.indices.filter { $0 == main || to(blocks[$0]) > -3 * 3600 && from(blocks[$0]) < 10 * 3600 }.flatMap { blocks[$0] }
    }

    /// Sleep outside the night, after it ended: each stretch (pieces under 90 minutes apart are
    /// one) with the seconds actually asleep in it. These are the naps; they are never part of the
    /// night's hours. Seconds from midnight, as `night` has them.
    public static func naps(_ spans: [(Double, Double)]) -> [(from: Double, to: Double, asleep: Double)] {
        let kept = night(spans)
        // No night: what was slept in the day itself is all naps.
        let nightEnd = kept.map(\.1).max() ?? 0
        let rest = spans.filter { s in s.1 > s.0 && s.0 >= nightEnd && !kept.contains { $0.0 == s.0 && $0.1 == s.1 } }.sorted { $0.0 < $1.0 }
        var blocks: [[(Double, Double)]] = []
        for s in rest {
            if let end = blocks.last?.map(\.1).max(), s.0 - end < 5400 { blocks[blocks.count - 1].append(s) } else { blocks.append([s]) }
        }
        return blocks.map { b in (b.map(\.0).min()!, b.map(\.1).max()!, joined(b).reduce(0) { $0 + $1.1 - $1.0 }) }
    }

    /// The times awake inside a night: the gaps of two minutes or more between its stretches of
    /// sleep, each as seconds from when the night began and how long it lasted.
    public static func gaps(_ night: [(Double, Double)]) -> [(at: Double, secs: Double)] {
        let j = joined(night)
        guard let zero = j.first?.0 else { return [] }
        return zip(j, j.dropFirst()).compactMap { a, b in b.0 - a.1 >= 120 ? (a.1 - zero, b.0 - a.1) : nil }
    }

    /// Spans in order with the overlapping ones made one.
    static func joined(_ spans: [(Double, Double)]) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        for s in spans.filter({ $0.1 > $0.0 }).sorted(by: { $0.0 < $1.0 }) {
            if let l = out.last, s.0 <= l.1 { out[out.count - 1].1 = max(l.1, s.1) } else { out.append(s) }
        }
        return out
    }

    /// What Health said about weight: the newest day with a weigh-in over 20 kg.
    static func weightSeen(_ list: [JSONObject], day: AppDay) -> JSONObject {
        let withW = list.filter { ($0.number("weightKg") ?? 0) > 20 }.sorted { ($0.string("date") ?? "") > ($1.string("date") ?? "") }
        let latest: JSONValue = withW.first.map { .object(JSONObject([("date", $0["date"]!), ("kg", $0["weightKg"]!)])) } ?? .null
        return JSONObject([("checked", .string(day.today)), ("days", .number(Double(list.count))), ("latest", latest)])
    }

    /// Whether VO2 max is due a read: health:vo2 was not read today.
    public static func vo2Due(_ records: RecordBag, day: AppDay) -> Bool {
        records.object("health:vo2")?.string("day") != day.today
    }

    /// health:vo2 as the old app writes it: {day, samples: [{date, value, source}]} as they came.
    public static func vo2Record(_ samples: [JSONObject], day: AppDay) -> JSONValue {
        .object(JSONObject([("day", .string(day.today)), ("samples", .array(samples.map { .object($0) }))]))
    }

    /// The scale, in words (Settings > Apple Health): the newest weigh-in from Health in the last
    /// two weeks, else why Health's weight was not used. Nil before the first read.
    public static func scaleNote(_ records: RecordBag, seen: JSONObject?, day: AppDay) -> String? {
        var ah: (String, Double)? = nil
        for i in 0..<14 {
            let d = Day.shift(day.today, -i)
            guard let bm = records.object("bodymetrics:\(d)"), let w = bm.number("weight"), w > 0 else { continue }
            if bm.string("source") == "Apple Health" { ah = (d, w); break }
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_AU"); f.timeZone = day.timeZone; f.dateFormat = "EEE d MMM"
        func name(_ d: String) -> String {
            var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
            let p = d.split(separator: "-").compactMap { Int($0) }
            guard p.count == 3, let dt = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) else { return d }
            return f.string(from: dt)
        }
        if let ah { return Units(records).text("Scale: \(JS.str(ah.1)) kg on \(name(ah.0)), from Apple Health.") }
        guard let seen else { return nil }
        if let l = seen.object("latest"), let d = l.string("date"), let kg = l.number("kg") {
            return Units(records).text("Apple Health has \(JS.str(kg)) kg on \(name(d)), but you entered a weight for that day yourself, so yours is kept. Delete that entry to use the scale.")
        }
        return "No weight came from Apple Health in the last two weeks. Check Health \u{2192} your profile \u{2192} Apps \u{2192} Uptempo that Weight is on, and that your scale\u{2019}s own app is set to write to Apple Health."
    }

    static func date(_ s: String?, _ a: ISO8601DateFormatter, _ b: ISO8601DateFormatter) -> Date? { s.flatMap { a.date(from: $0) ?? b.date(from: $0) } }

    /// paceLabel: "5:30/km".
    public static func pace(_ km: Double, _ min: Double) -> String {
        guard km > 0, min > 0 else { return "" }
        let t = Whole.int(JS.round(min / km * 60))
        return "\(t / 60):" + String(format: "%02d", t % 60) + "/km"
    }

    /// mergeHealthFuel: the day's fuel record with Health's totals, or nil when nothing changes.
    static func fuel(_ d: JSONObject, _ cur: JSONObject?, nowMs: Double) -> JSONObject? {
        func n(_ k: String) -> Double { d.number(k).flatMap { $0 > 0 ? $0 : nil } ?? 0 }
        let kcal = n("dietaryKcal"), p = n("dietaryProteinG"), c = n("dietaryCarbsG"), f = n("dietaryFatG"), w = n("dietaryWaterMl")
        guard kcal > 0 || w > 0 else {
            // Nothing in Health for the day now (the food was deleted in the food app): what Health
            // said before stops counting. Meals and water logged here stay.
            guard var r = cur, r["health"] != nil else { return nil }
            r["health"] = nil
            return r
        }
        var rec = cur ?? JSONObject([("meals", .array([])), ("water", .number(0))])
        // When each food entry was logged in Health (epoch ms, a minute apart at least): a meal
        // logged here near one of them is the same meal (Pillars.effective).
        let times: JSONValue? = d["dietaryTimes"]?.array.map { a in .array(a.compactMap { $0.lenientNumber.map { .number($0) } }) }
        if let h = rec.object("health"), h.number("cal") == kcal, h.number("p") == p, (h.number("c") ?? 0) == c, (h.number("f") ?? 0) == f, h.number("waterMl") == w,
           times == nil || h["times"] == times { return nil }
        var hr = JSONObject([("cal", .number(kcal)), ("p", .number(p)), ("c", .number(c)), ("f", .number(f)), ("waterMl", .number(w)), ("at", .number(nowMs))])
        if let times { hr["times"] = times }
        rec["health"] = .object(hr)
        return rec
    }

    /// The height on the last body record on or before a day (getLatestBodyMetrics).
    static func latestHeight(_ bag: RecordBag, before date: String) -> JSONValue? {
        BodyMetrics.latest(bag, asOf: date)?["height"].flatMap { $0 == .null ? nil : $0 }
    }
}
