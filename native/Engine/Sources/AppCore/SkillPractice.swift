import Foundation
import Engine
import StoreCore

/* Practise on a mobility skill: the stretch log opened on today's practice with the current rung's
   drill and dose, so the practice is logged and counts toward the week's stretching minutes. The
   row has the shape the planner gives a skill row (buildMobilitySkillStretches): the level's name,
   the skill, its label, level and count, and the dose read off the level's target
   (parseLevelTarget). A strength skill has no stretch row: Practise opens its ladder. */
public enum SkillPractice {
    /// The skill row for a mobility skill at the level the goals hold (else its first), or nil.
    public static func row(skill: String, category: String, records: RecordBag, today: String, content: EngineContent) -> JSONObject? {
        guard category == "mobility" else { return nil }
        let tree = content.planLibraries["PROGRESSION_TREES"]["mobility"][skill]
        let levels = tree["levels"].strs
        guard !levels.isEmpty else { return nil }
        let sg = SkillBoard.goals(records, today: today).first { $0.category == "mobility" && $0.skill == skill }
        let li = max(0, min(levels.count - 1, sg?.levelIndex ?? 0))
        let details = tree["levelDetails"].arr
        let target: String? = li < details.count ? details[li]["holdOrRepTarget"].str : nil
        let d = dose(target)
        return JSONObject([("name", .string(levels[li])), ("area", .string("")), ("skill", .string(skill)), ("skillLabel", .string(tree["label"].text)),
                           ("levelIndex", .number(Double(li))), ("levelCount", .number(Double(levels.count))), ("sets", .number(d.sets)),
                           ("holdSeconds", d.hold.map { .number($0) } ?? .null), ("reps", d.reps.map { .number($0) } ?? .null),
                           ("perSide", .bool(d.perSide)), ("isReadinessTest", .bool(false)), ("category", .string("goal"))])
    }

    /// The level's target as sets and a hold or reps ("2x30-60s each side": 2 × 60 s a side), the
    /// upper end of a range, as parseLevelTarget reads it; 3 × 30 s when it says neither.
    static func dose(_ text: String?) -> (sets: Double, hold: Double?, reps: Double?, perSide: Bool) {
        let t = (text ?? "").lowercased()
        let perSide = t.range(of: "/side|each side|per side|each leg", options: .regularExpression) != nil
        func match(_ p: String) -> [String?]? {
            guard let re = try? NSRegularExpression(pattern: p),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } }
        }
        func upper(_ m: [String?]) -> Double? {
            let hi: String? = m.count > 2 ? m[2] : nil
            let lo: String? = m.count > 1 ? m[1] : nil
            return Double(hi ?? lo ?? "")
        }
        let sets: Double? = match("(\\d+)(?:\\s*[-\u{2013}]\\s*(\\d+))?\\s*[x\u{00D7}]").flatMap(upper)
        if let sec = match("(\\d+)(?:\\s*[-\u{2013}]\\s*(\\d+))?\\s*s\\b"), let h = upper(sec) { return (sets ?? 2, h, nil, perSide) }
        if let rep = match("[x\u{00D7}]\\s*(\\d+)(?:\\s*[-\u{2013}]\\s*(\\d+))?") ?? match("(\\d+)(?:\\s*[-\u{2013}]\\s*(\\d+))?\\s*reps?"), let r = upper(rep) {
            return (sets ?? 3, nil, r, perSide)
        }
        return (3, 30, nil, false)
    }

    /// The slot today's practice is logged in: today's stretching session, else a slot with
    /// nothing planned; never one that already holds a logged stretch session (its save would
    /// replace it) or another kind of session. Nil: nowhere safe, so Practise opens the ladder.
    public static func slot(records: RecordBag, today: String) -> String? {
        let slots: [String] = ["am", "pm"]
        let free: [String] = slots.filter { Today.findLoggedSession(records, date: today, slot: $0, type: "mobility") == nil }
        for s in free where records.object("weekplan:\(today):\(s)")?.string("type") == "mobility" { return s }
        for s in free where records.object("weekplan:\(today):\(s)") == nil { return s }
        return nil
    }
}

extension StretchLog {
    /// Practise's row at the top: the skill's row moved up when the session has it, else added;
    /// an empty placeholder row goes.
    public mutating func seed(_ st: JSONObject) {
        let key = st.string("skill") ?? ""
        rows.removeAll { $0.skill == nil && $0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if let i = rows.firstIndex(where: { $0.skill?.string("skill") == key && $0.skill?.bool("isReadinessTest") != true }) {
            let r = rows.remove(at: i)
            rows.insert(r, at: 0)
            return
        }
        rows.insert(Row(name: st.string("name") ?? "", area: "", sets: st.int("sets") ?? 0, value: 0, isReps: false,
                        category: st.string("category") ?? "goal", skill: st, ticks: [false]), at: 0)
    }
}
