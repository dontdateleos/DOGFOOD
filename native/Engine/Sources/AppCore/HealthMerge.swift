import Foundation
import Engine
import StoreCore

/* What Apple Health's days do to the records, as the old app's syncNativeHealthOnce,
   mergeHealthFuel and autoLogHealthRuns do it. The phone reads one object per local day (the
   HealthBridge's readDays fields: sleepHours, sleepingHR, restingHR, wakeAt, runs, weightKg,
   dietaryKcal, ...); this turns them into writes:
   - entry:<day> gets what it has no value for yet (resting HR from the lowest half hour asleep,
     breathing, steps, sleep, wake and bed time, temperature against your own 30 nights), and
     Health's own fields (stages, runs, workouts, SpO2, mindful minutes) refreshed;
   - fuel:<day>.health holds the food and water a food app wrote (the larger of it and what was
     logged by hand counts, never both);
   - bodymetrics:<day> gets the morning weigh-in unless you saved that day yourself;
   - each run Health saw becomes a logged run (matched to the day's planned run), unless one of
     about the same length is logged already.
   Not ported: VO2 max (health:vo2, a cache) and the weight-seen note for Settings. */
public enum HealthMerge {
    public struct Result {
        public var writes: [RecordWrite] = []
        /// Days whose entry or weigh-in changed.
        public var changed: [String] = []
        /// The newest run logged from Health (yesterday or today), for the toast.
        public var freshRun: String? = nil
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
            var fill: [(String, JSONValue)] = []
            func missing(_ k: String) -> Bool { existing[k] == nil || existing[k] == .null }
            func gap(_ k: String, _ v: JSONValue?) { if let v, missing(k) { fill.append((k, v)) } }
            func own(_ k: String, _ v: JSONValue?) { if let v, existing[k].map(JSONWriter.compact) != JSONWriter.compact(v) { fill.append((k, v)) } }
            gap("restingHR", num(d["sleepingHR"] ?? d["restingHR"], 0))
            own("sleepingHR", num(d["sleepingHR"], 1))
            gap("respiratoryRate", num(d["respiratoryRate"], 1))
            gap("steps", num(d["steps"], 0))
            gap("activeCalories", num(d["activeCalories"], 0))
            gap("durationHrs", num(d["sleepHours"], 2))
            gap("wakeClock", hhmm(d["wakeAt"]))
            gap("bedClock", hhmm(d["bedStart"]))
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
            if let r = d["runs"]?.array, !r.isEmpty { own("appleRuns", .array(r)) }
            if let w = d["workouts"]?.array, !w.isEmpty { own("appleWorkouts", .array(w)) }
            own("spo2", num(d["spo2"], 1))
            own("mindfulMin", num(d["mindfulMin"], 0))
            // Food and water from a food app.
            if let f = fuel(d, bag.object("fuel:\(date)"), nowMs: day.nowMs) { put("fuel:\(date)", .object(f)) }
            if !fill.isEmpty {
                var e = existing
                for (k, v) in fill { e[k] = v }
                e["date"] = .string(date)
                put("entry:\(date)", .object(e))
                out.changed.append(date)
            }
            // The scale.
            if case .number(let wn)? = d["weightKg"], wn.double > 20 {
                let bm = bag.object("bodymetrics:\(date)")
                if bm == nil || bm?.string("source") == "Apple Health" {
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
        for date in Array(NSOrderedSet(array: list.compactMap { $0.string("date") })) as! [String] {
            let runs = bag.object("entry:\(date)")?.objects("appleRuns") ?? []
            for r in runs {
                guard let dur = r.number("durationMin"), dur > 0 else { continue }
                let start = r.string("start")
                let same = sessions.first { sn in
                    sn.string("type") == "run" && sn.string("date") == date
                        && ((start != nil && sn.string("healthStart") == start) || (sn.number("durationMin").map { abs($0 - dur) <= max(5, dur * 0.2) } ?? false))
                }
                if let same {
                    if (same["avgHR"] == nil || same["avgHR"] == .null), let hr = r.number("avgHR"), hr > 0, same["healthStart"] == nil || same["healthStart"] == .null {
                        for k in bag.keys(prefix: "training:\(date):") {
                            guard var v = bag.object(k), v.number("timestamp") == same.number("timestamp"), v.string("type") == "run" else { continue }
                            v["avgHR"] = .number(hr); put(k, .object(v))
                        }
                    }
                    continue
                }
                var slot: String? = nil, runType: String? = nil
                for sl in ["am", "pm"] {
                    if let b = bag.object("weekplan:\(date):\(sl)"), b.string("type") == "run", slot == nil { slot = sl; runType = b.object("details")?.string("runType") }
                }
                let startDate = HealthMerge.date(start, iso, isoFrac)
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
                    out.freshRun = "Logged your " + (km.map { String(format: "%.1f", $0) + " km " } ?? "") + "run from " + (r.string("source") ?? "Apple Health")
                }
                if date == day.today && bag["sessionSummary:\(date)"] == nil { put("sessionSummary:\(date)", .object(session)) }
            }
        }
        return out
    }

    static func date(_ s: String?, _ a: ISO8601DateFormatter, _ b: ISO8601DateFormatter) -> Date? { s.flatMap { a.date(from: $0) ?? b.date(from: $0) } }

    /// paceLabel: "5:30/km".
    public static func pace(_ km: Double, _ min: Double) -> String {
        guard km > 0, min > 0 else { return "" }
        let t = Int(JS.round(min / km * 60))
        return "\(t / 60):" + String(format: "%02d", t % 60) + "/km"
    }

    /// mergeHealthFuel: the day's fuel record with Health's totals, or nil when nothing changes.
    static func fuel(_ d: JSONObject, _ cur: JSONObject?, nowMs: Double) -> JSONObject? {
        func n(_ k: String) -> Double { d.number(k).flatMap { $0 > 0 ? $0 : nil } ?? 0 }
        let kcal = n("dietaryKcal"), p = n("dietaryProteinG"), c = n("dietaryCarbsG"), f = n("dietaryFatG"), w = n("dietaryWaterMl")
        guard kcal > 0 || w > 0 else { return nil }
        var rec = cur ?? JSONObject([("meals", .array([])), ("water", .number(0))])
        if let h = rec.object("health"), h.number("cal") == kcal, h.number("p") == p, (h.number("c") ?? 0) == c, (h.number("f") ?? 0) == f, h.number("waterMl") == w { return nil }
        rec["health"] = .object(JSONObject([("cal", .number(kcal)), ("p", .number(p)), ("c", .number(c)), ("f", .number(f)), ("waterMl", .number(w)), ("at", .number(nowMs))]))
        return rec
    }

    /// The height on the last body record on or before a day (getLatestBodyMetrics).
    static func latestHeight(_ bag: RecordBag, before date: String) -> JSONValue? {
        for k in bag.keys(prefix: "bodymetrics:").reversed() where String(k.dropFirst(12)) <= date {
            if let h = bag.object(k)?["height"], h != .null { return h }
        }
        return nil
    }
}
