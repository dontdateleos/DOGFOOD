import Foundation
import Engine
import StoreCore

/* ONE SET AT A TIME (App/LogOneView.swift): the same log sheet as the lift cards, a set to a page. Which
   set is in front, what its lines and its button say, what plus and minus do, and what is said after a
   set goes in. Nothing here logs: the page's button goes through the sheet's own tick. */
public struct LogOne: Equatable {
    /// What the big button does: log this set, go back to the set to do, on to the next lift, or to the
    /// last page once every set is in.
    public enum Act: Equatable { case log, back, next, end }
    /// A set as its line on the wheel reads.
    public struct Row: Equatable {
        public var set: Int
        /// "Set 2", "Warm-up 1"
        public var label: String
        public var load: String?, loadUnit: String, reps: String, repsUnit: String
        public var done: Bool
    }

    public var lift: Int, set: Int
    /// The lift, in sentence case.
    public var name: String
    /// "Set 2 of 4 · aim for 3 to 6 reps"
    public var line: String
    /// The set is already in, and open to be changed.
    public var logged: Bool
    /// The weight (or a jump's height, a throw's distance) and its unit; nil for a move with none.
    public var load: String?, loadUnit: String
    /// A dumbbell, cable or machine lift with no weight yet: the page asks for it beside the reps.
    public var asksLoad: Bool
    public var reps: String, repsUnit: String
    /// Every set of the lift, in order.
    public var rows: [Row]
    /// The same set last time: "105 kg × 5".
    public var last: String?
    public var act: Act
    public var button: String
}

extension LogSheet.Lift {
    /// "107.5 kg × 5", "8 reps", "20 kg × 30 s"
    public func setText(weight: Double?, reps: Double?) -> String {
        guard let w = weight, w > 0 else { return reps.map(repWords) ?? "Done" }
        guard let r = reps else { return weightWords(w) }
        return weightWords(w) + " \u{00D7} " + JS.str(r) + (isHold ? " s" : "")
    }
    /// "aim for 3 to 6 reps", "aim for 30 to 45 s each side"; nil when the plan gives no number.
    var aimFor: String? {
        guard let lo = repLow, lo > 0 else { return nil }
        let hi = repHigh.flatMap { $0 > lo ? " to " + JS.str($0) : nil } ?? ""
        return "aim for " + JS.str(lo) + hi + (isHold ? " s" : hi.isEmpty && lo == 1 ? " rep" : " reps") + (eachSide ? " each side" : "")
    }
    /// "Set 1", "Warm-up 2"
    func setName(_ i: Int) -> String { setWords(i).components(separatedBy: " of ").first ?? "" }
}

extension LogSheet {
    /// The lift in front: the one asked for when it has sets, else the next with a set to do. Nil: every
    /// set is in, and it is the last page.
    public func oneLift(_ page: Int?) -> Int? {
        if let p = page, lifts.indices.contains(p), !lifts[p].sets.isEmpty { return p }
        return next?.lift
    }

    /// The page for a lift: the set picked from its rows, else its next one, else (all in) its last.
    public func one(lift li: Int, picked: Int? = nil) -> LogOne? {
        guard lifts.indices.contains(li), !lifts[li].sets.isEmpty else { return nil }
        let l = lifts[li], up = nextSet(lift: li)
        let si = picked.flatMap { l.sets.indices.contains($0) ? $0 : nil } ?? up ?? l.sets.count - 1
        let x = l.sets[si]
        var parts = [l.setWords(si)]
        if x.done { parts.append("logged") } else {
            if x.type == "d" { parts.append("drop set") }
            if x.type == "f" { parts.append("to failure") } else if !x.warm {
                if let a = l.aimFor { parts.append(a) } else if let p = l.exercise.string("prescription"), !p.isEmpty { parts.append(units.dose(Dose.tidy(p))) }
            }
        }
        // A jump or a throw always has its number, a lift only once it has a weight.
        let rows = l.sets.indices.map { i -> LogOne.Row in
            let y = l.sets[i], load: String? = l.resultUnit != nil ? JS.str(y.weight ?? 0) : y.weight.map(units.weightNumber)
            return LogOne.Row(set: i, label: l.setName(i), load: load, loadUnit: l.resultUnit ?? units.w, reps: JS.str(y.reps ?? 0),
                              repsUnit: l.isHold ? (load == nil ? "seconds" : "s") : y.reps == 1 ? "rep" : "reps", done: y.done)
        }
        // Last time, set for set; a warm-up is not kept, so it has none.
        var last: String? = nil
        let w = workIndex(lift: li)[si]
        if w >= 0, let r0 = l.lastReps.last {
            last = l.setText(weight: l.resultUnit == nil ? l.lastKgAt(w) : nil, reps: w < l.lastReps.count ? l.lastReps[w] : r0)
        }
        let act: LogOne.Act = !x.done ? .log : up != nil ? .back : next != nil ? .next : .end
        let button: String
        switch act {
        case .log: button = "Log " + l.setName(si).lowercased()
        case .back: button = "Back to " + l.setName(up ?? 0).lowercased()
        case .next: button = "Next lift"
        case .end: button = "Next"
        }
        return LogOne(lift: li, set: si, name: Words.sentence(l.name), line: parts.joined(separator: " \u{00B7} "), logged: x.done,
                      load: rows[si].load, loadUnit: rows[si].loadUnit, asksLoad: rows[si].load == nil && l.loaded, reps: rows[si].reps, repsUnit: rows[si].repsUnit,
                      rows: rows, last: last, act: act, button: button)
    }

    /// A swipe: the lift before or after, and the last page after the last lift once every set is in.
    /// Nil: nowhere to go.
    public func oneTurn(from page: Int?, by d: Int) -> Int? {
        let at = oneLift(page) ?? lifts.count
        let there = lifts.indices.filter { !lifts[$0].sets.isEmpty }
        if d < 0 { return there.last { $0 < at } }
        return there.first { $0 > at } ?? (next == nil && at < lifts.count ? lifts.count : nil)
    }

    // MARK: plus and minus

    /// What one tap adds, in the unit shown: the plate jump for a weight (5 or 10 lb), the wheel's own
    /// step for a jump or a throw, one rep, a hold's five seconds.
    public func oneStep(lift li: Int, field: String) -> Double {
        guard lifts.indices.contains(li) else { return 1 }
        if field != "kg" { return repsWheel(lift: li).step }
        if lifts[li].resultUnit != nil { return kgWheel(lift: li).step }
        return units.lb ? (plateJump >= 5 ? 10 : 5) : plateJump > 0 ? plateJump : 2.5
    }
    /// The set's weight (kg as kept) or reps after one tap, for setValue; nil when it changes nothing.
    public func stepped(lift li: Int, set si: Int, field: String, up: Bool) -> Double? {
        guard lifts.indices.contains(li), lifts[li].sets.indices.contains(si) else { return nil }
        let l = lifts[li], x = l.sets[si], by = oneStep(lift: li, field: field) * (up ? 1 : -1)
        func tidy(_ v: Double) -> Double { (v * 100).rounded() / 100 }
        if field != "kg" {
            let w = repsWheel(lift: li)
            guard let r = x.reps else { return up ? l.repLow.flatMap { $0 > 0 ? $0 : nil } ?? w.min : nil }
            let v = min(max(r + by, w.min), max(w.max, r))
            return v == r ? nil : v
        }
        let top = kgWheel(lift: li).typedMax ?? 700
        if l.resultUnit != nil {
            guard let r = x.weight else { return up ? l.best ?? by : nil }
            let v = tidy(min(max(r + by, 0), max(top, r)))
            return v == r ? nil : v
        }
        guard let kg = x.weight else { return up ? units.kg(by) : nil }
        let was = units.lb ? (units.shownWeight(kg) * 10).rounded() / 10 : kg
        let v = tidy(min(max(was + by, 0), max(top, was)))
        return v == was ? nil : units.kg(v)
    }

    // MARK: what is said

    /// A lift's name inside a sentence: "bench press", and "RDL", "T-bar row" or "Romanian deadlift" as they are.
    static func inSentence(_ name: String) -> String {
        let t = Words.sentence(name), word = t.prefix { $0 != " " }
        let keep = word.dropFirst().contains { !$0.isLowercase } && !word.dropFirst().allSatisfy { $0.isLowercase || $0 == "-" }
            || ["Romanian", "Bulgarian", "Nordic", "Turkish", "Copenhagen", "Cossack", "Pallof", "Arnold", "Smith", "Zercher", "Pendlay", "Spanish"].contains(String(word))
        return keep || word.hasPrefix("T-") ? t : t.prefix(1).lowercased() + t.dropFirst()
    }

    /// After a set goes in, over the page now in front: "Set 1 logged", "Back squat done. Now bench press",
    /// "Set 1 logged. Now bent row" between the two of a superset. Nil once it is no longer true.
    public func oneSaid(lift li: Int, set si: Int, front: Int?) -> String? {
        guard lifts.indices.contains(li), lifts[li].sets.indices.contains(si), lifts[li].sets[si].done else { return nil }
        let l = lifts[li], done = l.sets.allSatisfy(\.done)
        let head = done ? Words.sentence(l.name) + " done" : l.setName(si) + " logged"
        guard let f = front else { return done ? head : nil }
        if f == li { return head }
        guard f == upNext(after: li)?.lift else { return nil }
        return head + ". Now " + Self.inSentence(lifts[f].name)
    }
    /// The quiet line before a set: what the coach asked for, else the lift it is paired with.
    public func oneNote(lift li: Int) -> String? {
        guard lifts.indices.contains(li) else { return nil }
        if let c = lifts[li].coach, !c.isEmpty { return "Your coach: " + c }
        return pairOf(lift: li).map { "Superset with " + Self.inSentence($0) }
    }
    /// Once a lift is in: "Back squat: how many more reps could you do?" Nil when it is answered.
    public func oneAsks(lift li: Int) -> String? {
        guard lifts.indices.contains(li), !lifts[li].sets.isEmpty, lifts[li].rir == nil, lifts[li].sets.allSatisfy(\.done) else { return nil }
        return Words.sentence(lifts[li].name) + ": how many more reps could you do?"
    }
    /// "13 sets logged"
    public var oneEnd: String { "\(doneSets) set\(doneSets == 1 ? "" : "s") logged" }
}

/// Made-up sessions for the pictures of the page (-PMScreen logone and its others).
public enum LogOneDemo {
    /// What the screen needs written: a plan, a lift logged before, and the sets already in.
    public static func writes(_ screen: String, day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        func lift(_ name: String, _ id: String, _ sets: Int, _ lo: Int, _ hi: Int, _ kg: Double?) -> JSONValue {
            var o = JSONObject([("name", .string(name)), ("exerciseId", .string(id)), ("sets", .number(Double(sets))), ("repLow", .number(Double(lo))), ("repHigh", .number(Double(hi)))])
            if let kg { o["coachKg"] = .number(kg) }
            return .object(o)
        }
        let hold = screen == "logonehold"
        var plan = [lift("Back Squat", "back_squat", 4, 3, 6, 107.5), lift("Bench Press", "bench_press", 3, 6, 8, 80), lift("Pull-Up", "pull_up", 3, 6, 10, nil), lift("Side Plank", "side_plank", 3, 30, 45, nil)]
        if hold { plan.reverse() }
        let block = JSONObject([("type", .string("strength")), ("details", .object(JSONObject([("workoutTag", .string("full_body")), ("exercises", .array(plan))])))])
        func past(_ back: Int, _ kg: Double, _ reps: Int) -> RecordWrite {
            let d = Day.shift(day.today, -back)
            func did(_ name: String, _ id: String, _ reps: Int, _ kg: Double?) -> JSONValue {
                var o = JSONObject([("name", .string(name)), ("exerciseId", .string(id)), ("sets", .number(Double(4))), ("reps", .number(Double(reps)))])
                if let kg { o["weight"] = .number(kg) }
                return .object(o)
            }
            return ("training:\(d):1", .object(JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("strength")), ("timestamp", .number(Double(1))),
                ("exercises", .array([did("Back Squat", "back_squat", reps, kg), did("Side Plank", "side_plank", 30, nil)]))])))
        }
        // An older, heavier single, so no set here is a new best.
        var out: [RecordWrite] = [("weekplan:\(day.today):am", .object(block)), ("logdraft:\(day.today):am", nil), past(40, 140, 1), past(1, 105, 5)]
        var r = records
        for w in out { r.set(w.key, w.value) }
        var s = LogSheet(Today(day: day, records: r, content: content, sessionType: "strength", slot: "am"))
        guard !s.lifts.isEmpty else { return out }
        if !hold { for i in s.lifts[0].sets.indices { s.lifts[0].sets[i].weight = 107.5; s.lifts[0].sets[i].reps = 5 } }
        let n = s.lifts[0].sets.count
        switch screen {
        // One short of the lift's end: the page logs the last as it opens.
        case "logonenext": for i in 0..<(n - 1) { s.lifts[0].sets[i].done = true }
        case "logonedone": for l in s.lifts.indices { for i in s.lifts[l].sets.indices { s.lifts[l].sets[i].done = true }; s.lifts[l].rir = 1 }
        default: s.lifts[0].sets[0].done = true
        }
        // The session began 18 minutes ago.
        out += s.draftRecords(nowMs: day.nowMs - 1_100_000, live: r)
        return out
    }
}
