import Foundation
import Engine
import StoreCore

/* A skill's page (owner, 1 January 2027): the level you are on and its dose, this week's practice and
   what moves you up, the level after it, and one button. From the same ladder, goals and advice as
   SkillBoard's sheet, which opens under it with every level. */
public struct SkillNow: Equatable {
    public struct Move: Equatable { public var text: String, dose: String? }
    public enum Act: Equatable {
        /// Ready: the level goes up one ("Move up to level 4").
        case advance(Int)
        /// Opens a log with it in: today's stretching, or today's lift session.
        case doIt(slot: String, type: String)
        /// Not one of the skills you are working on yet.
        case workOn
        /// Working on it, with nothing today to log it in.
        case none
    }
    public var title: String
    public var levels: Int
    /// 0: not started.
    public var level: Int
    public var levelLine: String
    public var nowLabel: String
    public var now: Move
    /// "1 of 3", or "Not yet this week".
    public var week: String
    public var need: String
    public var next: Move?
    public var allTitle: String
    public var act: Act

    public var button: String? {
        switch act {
        case .advance(let n): return "Move up to level \(n)"
        case .doIt: return "Do it now"
        case .workOn: return "Work on this"
        case .none: return nil
        }
    }

    static let counts = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
    static func move(_ r: SkillBoard.Rung) -> Move { Move(text: r.text, dose: r.target.map(words)) }
    /// "2x30-45s" as "2 × 30 to 45 s".
    static func words(_ t: String) -> String { Dose.tidy(t).replacingOccurrences(of: "(\\d)\u{2013}(\\d)", with: "$1 to $2", options: .regularExpression) }
}

extension SkillBoard {
    public func now(_ key: String) -> SkillNow? {
        guard let s = sheet(key) else { return nil }
        let rungs = s.rungs.filter { !$0.gate }
        guard !rungs.isEmpty else { return nil }
        let gate = s.rungs.count - rungs.count
        let level = min(rungs.count, rungs.filter(\.done).count)
        let at = max(0, level - 1)
        let n = rungs.count
        let days = practice(key, label: trees[key]["label"].text)
        let need = needs(key, s, level: level, gate: gate, top: level == n)
        var act = SkillNow.Act.none
        if s.progress?.advance != nil, draft.entries[key]?.levelIndex == saved[key]?.levelIndex { act = .advance(level + 1) }
        else if !s.active { act = .workOn }
        else if let sg = saved[key], !sg.isMaintenance {
            if category == "mobility" { if let slot = SkillPractice.slot(records: records, today: day.today) { act = .doIt(slot: slot, type: "mobility") } }
            else if let slot = days.slot { act = .doIt(slot: slot, type: "strength") }
        }
        return SkillNow(title: Words.sentence(s.title), levels: n, level: level, levelLine: level > 0 ? "Level \(level) of \(n)" : "Not started \u{00B7} \(n) levels",
                        nowLabel: level > 0 ? "Now" : "Start here", now: SkillNow.move(rungs[at]),
                        week: days.all > 0 ? "\(days.done) of \(days.all)" : "Not yet", need: need,
                        next: at + 1 < n ? SkillNow.move(rungs[at + 1]) : nil,
                        allTitle: "All \(n < SkillNow.counts.count ? SkillNow.counts[n] : String(n)) levels", act: act)
    }

    /// This week's days with the skill in them: done, and done or still planned. `slot`: today's lift
    /// session that holds it, not logged yet.
    func practice(_ key: String, label: String) -> (done: Int, all: Int, slot: String?) {
        let monday = Day.weekStart(day.today)
        let week = (0..<7).map { Day.shift(monday, $0) }
        func holds(_ list: [JSONObject]?) -> Bool { (list ?? []).contains { $0.string("skill") == key } }
        func lifts(_ list: [JSONObject]?) -> Bool { (list ?? []).contains { ($0.string("name") ?? "").hasPrefix(label + ": ") } }
        var done = Set<String>(), planned = Set<String>(), slot: String? = nil
        for k in records.keys(prefix: "training:") {
            guard let o = records.object(k), let d = o.string("date"), week.contains(d), d <= day.today else { continue }
            if category == "mobility" ? holds(o.objects("stretches")) : lifts(o.objects("exercises")) { done.insert(d) }
        }
        for d in week where d >= day.today {
            for sl in ["am", "pm"] {
                guard let b = records.object("weekplan:\(d):\(sl)"), let det = b.object("details") else { continue }
                if category == "mobility" {
                    if holds(det.objects("stretches")) || holds(det.objects("cooldown")) { planned.insert(d) }
                } else if lifts(det.objects("exercises")), Today.findLoggedSession(records, date: d, slot: sl, type: "strength") == nil {
                    planned.insert(d)
                    if d == day.today, slot == nil { slot = sl }
                }
            }
        }
        return (done.count, done.union(planned).count, slot)
    }

    /// What moves you up a level, in a sentence, from the same advice as the progress box.
    func needs(_ key: String, _ s: Sheet, level: Int, gate: Int, top: Bool) -> String {
        let joins = category == "mobility" ? "It joins your stretch sessions." : "It joins your lift sessions, up to three times a week."
        guard s.active else { return joins }
        guard var sg = saved[key], !sg.isMaintenance else { return joins }
        if let li = draft.entries[key]?.levelIndex, li != sg.levelIndex { sg.levelIndex = li; sg.advancedOn = nil }
        let sessions = records.keys(prefix: "training:").compactMap { records.decode($0, as: WeekReview.SkillSession.self) }
        if top { return "The top level. Keep it in your week to hold it." }
        if category == "mobility" {
            guard let a = WeekReview.mobilityAdvance(sg, trees: skillTrees("mobility"), sessions: sessions, today: day.today) else { return joins }
            let min = JS.str(JS.round(WeekReview.mobilityWeeklyProductiveSeconds / 60))
            switch a.action {
            case "advance": return "Two level tests held. You are ready for the next."
            case "test": return "You can test for the next. The level test is in your stretch sessions."
            default:
                let left = WeekReview.mobilityMinWeeksAtDose - (a.weeksAtDose ?? 0)
                if (a.weeklySeconds ?? 0) >= WeekReview.mobilityWeeklyProductiveSeconds {
                    return left > 0 ? "\(left == 1 ? "One more week" : "\(left) weeks") at \(min) minutes and you can test for the next." : "Hold the level test twice and you move up."
                }
                return "Stretch it for \(min) minutes a week, two weeks running, and you can test for the next."
            }
        }
        guard level > 0 else {
            let first = s.rungs.first { $0.gate && !$0.done }.map(\.text)
            return first ?? "Do this one on target and tick it below."
        }
        guard let a = WeekReview.exerciseAdvance(sg, trees: skillTrees("exercise"), sessions: sessions) else { return joins }
        let need = WeekReview.exerciseSkillSessionsToAdvance, done = a.atLevel ?? 0
        if a.action == "advance" { return "\(done) sessions on target. You are ready for the next." }
        return done == 0 ? "\(need) sessions on target and you can move up." : "\(done) of \(need) sessions on target. \(need - done) more and you can move up."
    }
}

/// Made-up practice for the pictures: the sample's deep squat done on Monday, with two more days to come.
public enum SkillDemo {
    public static func writes(day: AppDay) -> [RecordWrite] {
        let st = JSONObject([("name", .string("Unassisted deep squat")), ("area", .string("")), ("skill", .string("deepsquat")), ("skillLabel", .string("Deep Squat")),
                             ("levelIndex", .number(2)), ("levelCount", .number(5)), ("sets", .number(2)), ("holdSeconds", .number(45)), ("category", .string("goal"))])
        let monday = Day.weekStart(day.today), next = Day.shift(day.today, 1)
        let log = JSONObject([("date", .string(monday)), ("slot", .string("pm")), ("type", .string("mobility")), ("stretches", .array([.object(st)]))])
        let plan = JSONObject([("type", .string("mobility")), ("details", .object(JSONObject([("stretches", .array([.object(st)]))])))])
        return [("training:\(monday):skilldemo", .object(log)), ("weekplan:\(next):pm", .object(plan))]
    }
}
