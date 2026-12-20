import Foundation
import Engine
import StoreCore

/* Two cards on Train's Today that save typing:
   - WatchMatch: a strength workout Apple Health has for today (entry:<date>.appleWorkouts, kind
     "strength", as HealthMerge keeps them) while today's planned lift session is not logged.
     Confirm opens the log sheet on that session with every set ticked and the workout linked
     (settings:watchLink), so Save writes one session over the watch's times and the load counts
     it once. Not this hides that workout for good (settings:watchSkip).
   - TestDue: near the end of a block (its last week, or its easy week), the main goal's lift (else
     the most trained lift) with no heavy set of 3 reps or fewer in six weeks. Add puts a 3-rep max
     test at the top of the next lift day in the plan; Later waits for the next block
     (settings:testLater). With no lift to test, the mobility test when it is six weeks old. */

/// What Train's Today shows above the card stack: the watch card, then the test-due card.
public struct TrainPrompts: Equatable {
    public var watch: WatchMatch?
    public var test: TestDue?
    public init(watch: WatchMatch?, test: TestDue?) { self.watch = watch; self.test = test }
}

// MARK: - From your watch

public struct WatchMatch: Equatable {
    /// The workout's start as Health gave it (ISO): its id here.
    public var id: String
    public var date: String
    public var slot: String
    /// "From your Apple Watch"
    public var kicker: String
    /// "Strength · 58 min · 07:02–08:00 · 412 kcal · avg 118 bpm"
    public var line: String
    /// The card's big line ("Strength · 58 min") and the rest ("07:02–08:00 · 412 kcal · avg 118 bpm").
    public var title: String { line.components(separatedBy: " \u{00B7} ").prefix(2).joined(separator: " \u{00B7} ") }
    public var detail: String { line.components(separatedBy: " \u{00B7} ").dropFirst(2).joined(separator: " \u{00B7} ") }
    /// "Matched to today's Lower body. Check the weights, then save."
    public var body: String
    /// The workout as Health gave it.
    public var workout: JSONObject

    public static let skipKey = "settings:watchSkip"
    public static let linkKey = "settings:watchLink"
    static let minMinutes = 10.0

    public static func card(day: AppDay, records: RecordBag) -> WatchMatch? {
        let t = day.today
        let workouts = (records.object("entry:\(t)")?.objects("appleWorkouts") ?? [])
            .filter { $0.string("kind") == "strength" && ($0.number("durationMin") ?? 0) >= minMinutes && $0.string("start") != nil }
        guard !workouts.isEmpty else { return nil }
        let skipped = Set(records.object(skipKey)?.strings("ids") ?? [])
        let linked = Set(records.keys(prefix: "training:\(t)").compactMap { records.object($0)?.string("healthStart") })
        let strengthSlots = ["am", "pm"].filter { records.object("weekplan:\(t):\($0)")?.string("type") == "strength" }
        let open = strengthSlots.filter { Today.findLoggedSession(records, date: t, slot: $0, type: "strength") == nil }
        guard !open.isEmpty else { return nil }
        // The newest workout not yet answered.
        for w in workouts.reversed() {
            let id = w.string("start")!
            guard !skipped.contains(id), !linked.contains(id) else { continue }
            let start = msOf(id), end = msOf(w.string("end"))
            // A lift session already logged over the same time is that workout.
            if let s0 = start, overlapsLogged(records, date: t, start: s0, end: end ?? s0 + (w.number("durationMin") ?? 0) * 60000) { continue }
            let hour = start.map { hourOf($0, day.timeZone) } ?? 0
            let slot = open.first { ($0 == "pm") == (hour >= 12) } ?? open[0]
            let title = Today.title(records.object("weekplan:\(t):\(slot)"), sessionType: "strength")
            return WatchMatch(id: id, date: t, slot: slot, kicker: kicker(w.string("source")), line: line(w, day.timeZone),
                              body: "Matched to today\u{2019}s \(title). Check the weights, then save.", workout: w)
        }
        return nil
    }

    static func kicker(_ source: String?) -> String {
        guard let s = source?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return "From Apple Health" }
        return s.localizedCaseInsensitiveContains("watch") ? "From your Apple Watch" : "From \(s)"
    }

    /// "Strength · 58 min · 07:02–08:00 · 412 kcal · avg 118 bpm"
    static func line(_ w: JSONObject, _ tz: TimeZone) -> String {
        var parts = ["Strength"]
        if let m = w.number("durationMin") { parts.append("\(JS.str(JS.round(m))) min") }
        if let s = msOf(w.string("start")) {
            let e = msOf(w.string("end")) ?? w.number("durationMin").map { s + $0 * 60000 }
            parts.append(hhmm(s, tz) + (e.map { "\u{2013}" + hhmm($0, tz) } ?? ""))
        }
        if let k = w.number("kcal"), k > 0 { parts.append("\(JS.str(JS.round(k))) kcal") }
        if let h = w.number("avgHR"), h > 0 { parts.append("avg \(JS.str(JS.round(h))) bpm") }
        return parts.joined(separator: " \u{00B7} ")
    }

    /// Confirm: the link the log sheet reads for this day and slot.
    public func confirm() -> RecordWrite {
        var o = workout
        o["date"] = .string(date); o["slot"] = .string(slot); o["id"] = .string(id)
        return (Self.linkKey, .object(o))
    }

    /// Not this: the workout is not offered again (the last 30 kept).
    public func dismiss(records: RecordBag) -> RecordWrite {
        var ids = records.object(Self.skipKey)?.strings("ids") ?? []
        if !ids.contains(id) { ids.append(id) }
        return (Self.skipKey, .object(JSONObject([("ids", .array(ids.suffix(30).map { .string($0) }))])))
    }

    /// The link for the log sheet's day and slot, while that slot has no session logged.
    public static func link(for t: Today) -> JSONObject? {
        guard t.sessionType == "strength", t.loggedKey == nil, let o = t.records.object(linkKey),
              o.string("date") == t.day.today, o.string("slot") == t.slot, o.string("start") != nil else { return nil }
        return o
    }

    /// What a session saved from the watch carries: its times (so the load counts the workout once,
    /// and nothing goes back to Health) and its heart rate.
    static func stamp(_ s: inout JSONObject, link w: JSONObject, isNew: Bool) {
        guard let start = w.string("start"), let s0 = msOf(start) else { return }
        let dur = w.number("durationMin") ?? 0
        let end = msOf(w.string("end")) ?? s0 + dur * 60000
        s["healthStart"] = .string(start)
        if let src = w.string("source") { s["healthSource"] = .string(src) }
        s["startedAt"] = .number(s0)
        if dur > 0 { s["durationMin"] = .number(JS.round(dur)) }
        if isNew { s["timestamp"] = .number(JS.round(end)) }
        if let h = w.number("avgHR"), h > 0 { s["avgHR"] = .number(h) }
    }

    static func overlapsLogged(_ records: RecordBag, date: String, start: Double, end: Double) -> Bool {
        records.keys(prefix: "training:\(date)").compactMap { records.object($0) }.contains { sn in
            guard sn.string("type") == "strength", sn.string("date") == date, let se = sn.number("timestamp"), se > 0 else { return false }
            let ss = (sn.number("startedAt") ?? 0) > 0 ? sn.number("startedAt")! : se - (sn.number("durationMin") ?? 45) * 60000
            return min(se, end) - max(ss, start) > 0.5 * min(se - ss, end - start)
        }
    }

    static func msOf(_ s: String?) -> Double? {
        guard let s else { return nil }
        let a = ISO8601DateFormatter()
        let b = ISO8601DateFormatter(); b.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return (a.date(from: s) ?? b.date(from: s)).map { $0.timeIntervalSince1970 * 1000 }
    }
    static func hourOf(_ ms: Double, _ tz: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        return cal.component(.hour, from: Date(timeIntervalSince1970: ms / 1000))
    }
    static func hhmm(_ ms: Double, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
}

// MARK: - Last time, while logging

extension LogSheet.Lift {
    static func kg(_ v: Double) -> String { JS.str(JS.round(v * 100) / 100) }

    /// Last time's weight of set i (per set when it was logged per set).
    func lastKgAt(_ i: Int) -> Double? {
        let w = lastSetKg.isEmpty ? lastWeight : lastSetKg
        guard !w.isEmpty else { return nil }
        return w[min(i, w.count - 1)]
    }

    /// A set row's "Last time 97.5 × 5" ("Last time 8 reps" with no weight); nil when last time
    /// had no set of that number.
    public func lastTime(_ i: Int) -> String? {
        guard i >= 0, i < lastReps.count else { return nil }
        let r = JS.str(lastReps[i])
        if let w = lastKgAt(i), w > 0 { return "Last time \(Self.kg(w)) \u{00D7} \(r)" }
        return "Last time \(r) reps"
    }

    /// The lift's head: "Last time 97.5 kg × 5, 5, 5, 4, 4 · today's target is up 2.5 kg".
    public var lastTimeLine: String? {
        guard !lastReps.isEmpty else { return nil }
        let reps = lastReps.map { JS.str($0) }
        let ws = lastReps.indices.map { lastKgAt($0) ?? 0 }
        let top = ws.max() ?? 0
        var head: String
        if top <= 0 { head = "Last time \(reps.joined(separator: ", ")) reps" }
        else if Set(ws).count == 1 { head = "Last time \(Self.kg(top)) kg \u{00D7} \(reps.joined(separator: ", "))" }
        else { head = "Last time " + zip(ws, reps).map { "\(Self.kg($0)) \u{00D7} \($1)" }.joined(separator: ", ") }
        if top > 0, let tg = target, tg > 0 {
            let d = JS.round((tg - top) * 100) / 100
            head += d == 0 ? " \u{00B7} same as last time" : " \u{00B7} today\u{2019}s target is \(d > 0 ? "up" : "down") \(Self.kg(abs(d))) kg"
        }
        return head
    }
}

// MARK: - Test due

public struct TestDue: Equatable {
    public enum Kind: String, Equatable { case lift, mobility }
    public var kind: Kind
    /// "Test due · end of block"
    public var kicker: String
    /// "Back squat 3-rep max"
    public var title: String
    /// "Week 5 is your easy week, a good time to test. Last test 112.5 kg, 8 weeks ago."
    public var body: String
    /// "Add to Fri", or "Start test" for the mobility test.
    public var button: String
    public var lift: String?
    /// Where Add puts the test.
    public var date: String?, slot: String?
    /// Later waits until this day (the next block's first).
    public var laterUntil: String

    public static let laterKey = "settings:testLater"
    static let dueDays = 42
    static let testReps = 3.0

    public static func card(day: AppDay, records: RecordBag, content: EngineContent) -> TestDue? {
        let t = day.today
        let p = PlanBridge.planner(records, content: content, today: t)
        let pos = p.position(t)
        guard pos.weekInBlock > 0, pos.length > 0 else { return nil }
        let easy = pos.isDeload || records.object("weekmeta:\(Day.weekStart(t))")?.bool("deload") == true
        let last = pos.weekInBlock >= pos.length
        guard easy || last else { return nil }
        if let until = records.object(laterKey)?.string("until"), until > t { return nil }
        let nextBlock = Day.shift(pos.start, pos.length * 7)
        let lead = easy ? "Week \(pos.weekInBlock) is your easy week, a good time to test."
                        : "Week \(pos.weekInBlock) is the last of this block, a good time to test."
        let kicker = "Test due \u{00B7} end of block"
        let sessions = records.keys(prefix: "training:").compactMap { records.object($0) }
            .filter { $0.string("type") == "strength" && ($0.string("date") ?? "9") <= t }

        if let lift = pickLift(day: day, records: records, sessions: sessions) {
            let lastTest = lastTest(lift, sessions: sessions)
            let age = lastTest.map { Day.between($0.date, t) }
            if age.map({ $0 >= dueDays }) ?? true, !alreadyPlanned(lift, records: records, from: t),
               let spot = nextLiftDay(records, day: day, lift: lift) {
                let tail: String
                if let lt = lastTest, let a = age {
                    tail = "Last test \(LogSheet.Lift.kg(lt.kg)) kg, \(weeksAgo(a))."
                } else if let b = bestSet(lift, sessions: sessions) {
                    tail = "No test yet. Best set lately \(LogSheet.Lift.kg(b.kg)) kg \u{00D7} \(JS.str(b.reps))."
                } else { tail = "No test yet." }
                return TestDue(kind: .lift, kicker: kicker, title: "\(sentence(lift)) 3-rep max", body: "\(lead) \(tail)",
                               button: "Add to \(dayWord(spot.date, today: t))", lift: lift, date: spot.date, slot: spot.slot, laterUntil: nextBlock)
            }
        }
        // No lift to test: the mobility test, once it is six weeks old.
        if let a = records.object("settings:mobilityAssessment"), let d = a.string("lastUpdated"), d.count >= 10 {
            let age = Day.between(String(d.prefix(10)), t)
            if age >= dueDays {
                return TestDue(kind: .mobility, kicker: kicker, title: "Mobility test", body: "\(lead) Last test \(weeksAgo(age)).",
                               button: "Start test", lift: nil, date: nil, slot: nil, laterUntil: nextBlock)
            }
        }
        return nil
    }

    /// The main goal's lift, else the lift with the most sets in the last 8 weeks.
    static func pickLift(day: AppDay, records: RecordBag, sessions: [JSONObject]) -> String? {
        if let g = Goals.board(day: day, records: records).first(where: { $0.role == "main" }), g.type == "strength",
           !g.targetExercise.trimmingCharacters(in: .whitespaces).isEmpty {
            return g.targetExercise.trimmingCharacters(in: .whitespaces)
        }
        let from = Day.shift(day.today, -56)
        var sets: [String: Double] = [:], names: [String: String] = [:], order: [String] = []
        for s in sessions where (s.string("date") ?? "") >= from {
            for e in s.objects("exercises") ?? [] {
                guard let n = e.string("name")?.trimmingCharacters(in: .whitespaces), !n.isEmpty, (e.number("weight") ?? 0) > 0 else { continue }
                let k = Today.histKey(n)
                if names[k] == nil { names[k] = n; order.append(k) }
                sets[k, default: 0] += e.number("sets") ?? Double((e.numbers("repsPerSet") ?? []).count)
            }
        }
        guard let best = order.max(by: { (sets[$0] ?? 0) < (sets[$1] ?? 0) }), (sets[best] ?? 0) > 0 else { return nil }
        return names[best]
    }

    /// Each logged set of the lift: (reps, kg), from the per-set lists when there are any.
    static func sets(_ e: JSONObject) -> [(reps: Double, kg: Double)] {
        guard e.bool("repsPrefilled") != true else { return [] }
        let rs = (e.numbers("repsPerSet") ?? []).isEmpty ? Array(repeating: e.number("reps") ?? 0, count: max(1, Int(e.number("sets") ?? 1))) : e.numbers("repsPerSet")!
        let ws = (e.numbers("weightPerSet") ?? []).isEmpty ? [e.number("weight") ?? 0] : e.numbers("weightPerSet")!
        return rs.enumerated().map { ($0.element, ws[min($0.offset, ws.count - 1)]) }
    }
    static func entries(_ lift: String, sessions: [JSONObject]) -> [(date: String, e: JSONObject)] {
        let k = Today.histKey(lift)
        return sessions.flatMap { s in (s.objects("exercises") ?? []).filter { Today.histKey($0.string("name") ?? "") == k }.map { (s.string("date") ?? "", $0) } }
            .sorted { $0.date < $1.date }
    }

    /// The last session with a set of 1 to 3 reps under load: its date and the heaviest such set.
    static func lastTest(_ lift: String, sessions: [JSONObject]) -> (date: String, kg: Double)? {
        for (d, e) in entries(lift, sessions: sessions).reversed() {
            let heavy = sets(e).filter { $0.reps >= 1 && $0.reps <= testReps && $0.kg > 0 }
            if let m = heavy.map(\.kg).max() { return (d, m) }
        }
        return nil
    }
    /// The heaviest set in the last three sessions of the lift.
    static func bestSet(_ lift: String, sessions: [JSONObject]) -> (kg: Double, reps: Double)? {
        let recent = entries(lift, sessions: sessions).suffix(3).flatMap { sets($0.e) }.filter { $0.kg > 0 && $0.reps > 0 }
        return recent.max { ($0.kg, $0.reps) < ($1.kg, $1.reps) }.map { ($0.kg, $0.reps) }
    }
    /// The test's weight: three reps at the best estimated max of the last three sessions.
    static func testKg(_ lift: String, sessions: [JSONObject], jump: Double) -> Double? {
        let e1 = entries(lift, sessions: sessions).suffix(3).flatMap { sets($0.e) }.compactMap { PlanBoard.e1RM($0.kg, $0.reps) }.max()
        guard let e1 else { return nil }
        return max(20, (e1 / (1 + testReps / 30) / jump).rounded(.down) * jump)
    }

    /// A test already in the plan from today on.
    static func alreadyPlanned(_ lift: String, records: RecordBag, from t: String) -> Bool {
        records.keys(prefix: "weekplan:").contains { k in
            let p = k.split(separator: ":")
            guard p.count == 3, String(p[1]) >= t else { return false }
            return (records.object(k)?.object("details")?.objects("exercises") ?? []).contains {
                $0.bool("isTest") == true && Today.histKey($0.string("name") ?? "") == Today.histKey(lift)
            }
        }
    }

    /// The next lift day in the next 7 days not logged (today only before it is started),
    /// one with the lift in it first.
    static func nextLiftDay(_ records: RecordBag, day: AppDay, lift: String) -> (date: String, slot: String)? {
        var first: (String, String)? = nil
        for i in 0...7 {
            let d = Day.shift(day.today, i)
            if i == 0 && records["logging:\(d)"] != nil { continue }
            for sl in ["am", "pm"] {
                guard let b = records.object("weekplan:\(d):\(sl)"), b.string("type") == "strength",
                      Today.findLoggedSession(records, date: d, slot: sl, type: "strength") == nil else { continue }
                if (b.object("details")?.objects("exercises") ?? []).contains(where: { Today.histKey($0.string("name") ?? "") == Today.histKey(lift) }) {
                    return (d, sl)
                }
                if first == nil { first = (d, sl) }
            }
        }
        return first
    }

    /// Add: the test at the top of that day's lifts (in place of the lift's usual sets), as the
    /// log sheet's Save keeps a day's lifts (the block, then its planned_session mirror).
    public func add(records: RecordBag, content: EngineContent) -> [RecordWrite] {
        guard kind == .lift, let lift, let date, let slot, var block = records.object("weekplan:\(date):\(slot)") else { return [] }
        var details = block.object("details") ?? JSONObject()
        var list = details.objects("exercises") ?? []
        let k = Today.histKey(lift)
        var ex: JSONObject
        if let i = list.firstIndex(where: { Today.histKey($0.string("name") ?? "") == k }) { ex = list.remove(at: i) }
        else {
            ex = JSONObject([("name", .string(lift))])
            if let id = content.guess(lift)?.exerciseId {
                ex["exerciseId"] = .string(id)
                if let l = content.library[id] {
                    if let a = l.area { ex["area"] = .string(a) }
                    if let a = l.secondaryArea { ex["secondaryArea"] = .string(a) }
                    if let m = l.movement { ex["movement"] = .string(m) }
                }
            }
        }
        ex["sets"] = .number(1); ex["repLow"] = .number(Self.testReps); ex["repHigh"] = .number(Self.testReps)
        ex["isTest"] = .bool(true)
        ex["prescription"] = .string("Work up to a hard 3")
        let sessions = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { $0.string("type") == "strength" }
        if let kg = Self.testKg(lift, sessions: sessions, jump: records.string("df_plates") == "home" ? 5 : 2.5) { ex["coachKg"] = .number(kg) }
        list.insert(ex, at: 0)
        details["exercises"] = .array(list.map { .object($0) })
        block["details"] = .object(details)
        return LogSheet.withMirrors([("weekplan:\(date):\(slot)", .object(block))], records: records)
    }

    /// Later: not again until the next block.
    public func later() -> RecordWrite {
        (Self.laterKey, .object(JSONObject([("until", .string(laterUntil))])))
    }

    static func sentence(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst().lowercased() }
    static func weeksAgo(_ days: Int) -> String {
        let w = days / 7
        return w <= 1 ? "a week ago" : "\(w) weeks ago"
    }
    static func dayWord(_ d: String, today: String) -> String {
        let n = Day.between(today, d)
        return n == 0 ? "today" : n == 1 ? "tomorrow" : Day.names[Day.weekdayMon0(d)]
    }
}

// MARK: - Screenshots

/* Made-up records for Train's shots (debug builds): -PMScreen watchmatch puts a 58 min strength
   workout from a watch on today; testdue makes this the block's easy week, with a back squat
   3-rep max eight weeks ago. */
public enum TrainDemo {
    public static func watch(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let iso = ISO8601DateFormatter(); iso.timeZone = day.timeZone
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let p = day.today.split(separator: "-").compactMap { Int($0) }
        let start = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 6, minute: 2))!
        let end = start.addingTimeInterval(58 * 60)
        var e = records.object("entry:\(day.today)") ?? JSONObject([("date", .string(day.today))])
        e["appleWorkouts"] = .array([.object(JSONObject([("start", .string(iso.string(from: start))), ("end", .string(iso.string(from: end))),
            ("durationMin", .number(58)), ("kind", .string("strength")), ("kcal", .number(412)), ("avgHR", .number(118)), ("source", .string("Apple Watch"))]))])
        return [("entry:\(day.today)", .object(e))]
    }
    public static func testDue(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let monday = Day.weekStart(day.today)
        var m = records.object("weekmeta:\(monday)") ?? JSONObject()
        m["deload"] = .bool(true)
        let d = Day.shift(day.today, -56)
        let s = JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("strength")), ("timestamp", .number(day.nowMs - 56 * 86_400_000)),
            ("exercises", .array([.object(JSONObject([("name", .string("Back Squat")), ("exerciseId", .string("back_squat")), ("sets", .number(3)),
                ("reps", .number(3)), ("repsPerSet", .array([.number(3), .number(3), .number(3)])), ("weight", .number(112.5))]))]))])
        return [("weekmeta:\(monday)", .object(m)), ("training:\(d):demo", .object(s)), (TestDue.laterKey, nil)]
    }
}
