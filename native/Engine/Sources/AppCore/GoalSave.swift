import Foundation
import Engine
import StoreCore

/* Saving the goals (index.html saveGoalsFromForm), from the Goals sheet and from Body's "Save
   skill goals & assessment" alike: both write the one goals:<today> record with the priority
   goals and the skill goals together. A goal with no target is given the first one the app can
   offer (autoBenchmarked); a goal with a target and a date gets its four-point timeline. Then the
   days ahead that were planned from the old goals are cleared and planned again
   (rebuildFutureDaysFromGoals). */
public enum GoalSave {
    public struct Saved {
        public var writes: [(key: String, value: JSONValue?)]
        /// The line under the button: "Goals saved." or how many targets were set.
        public var result: String
        /// "Goals saved", then "Plan updated — 6 sessions rebuilt from your new goals" when it was.
        public var toasts: [String]
        /// Planned sessions cleared and placed again.
        public var rebuilt: Int
        /// Nothing written: no goal to save.
        public var refused: Bool
    }

    /// The skill goals as they stand today, through the picker's drafts (what a save from the
    /// Goals sheet hands back).
    public static func standingSkillGoals(day: AppDay, records: RecordBag, content: EngineContent) -> [JSONValue] {
        ["exercise", "mobility"].flatMap { c in
            SkillBoard.goals(SkillBoard.Draft.seed(category: c, records: records, today: day.today, content: content), content: content)
        }
    }

    public static func save(_ goals: [Goals.Goal], skillGoals: [JSONValue]? = nil, day: AppDay, records: RecordBag, content: EngineContent) -> Saved {
        let today = day.today
        let p = PlanBridge.planner(records, content: content, today: today)
        var list: [JSONValue] = []
        var auto = 0
        for goal in Goals.sorted(Goals.normalised(goals)) {
            var o = fields(goal)
            let type = goal.type
            func t(_ k: String) -> Bool { PlanBridge.value(o[k] ?? .null).truthy }
            let hasTarget = type == "running" ? (t("targetDistance") || t("targetTime")) : t("targetWeight")
            if goal.role != "maintenance", !hasTarget, ["strength", "hypertrophy", "running"].contains(type),
               let s = p.suggestTarget(type), s["phase"] == "suggested" {
                if s["exerciseName"].truthy {
                    o.setString("targetExercise", s["exerciseName"].text)
                    o["targetWeight"] = PlanBridge.json(s["targetWeight"]) ?? .null
                } else {
                    o["targetDistance"] = PlanBridge.json(s["targetDistance"]) ?? .null
                    o["targetTime"] = PlanBridge.json(s["targetTime"]) ?? .null
                }
                o["targetDate"] = PlanBridge.json(s["targetDate"]) ?? .null
                o.setBool("autoBenchmarked", true)
            }
            let g = PlanBridge.value(.object(o))
            if let target = targetValue(g), g["targetDate"].truthy, let now = p.goalCurrentValue(g) {
                o["timeline"] = .array(timeline(now.value, today, target, g["targetDate"].text).map { pt in
                    .object(JSONObject([("date", .string(pt.date)), ("expectedValue", .number(pt.value))]))
                })
                o.setString("timelineUnit", now.unit)
            }
            if o.bool("autoBenchmarked") == true { auto += 1 }
            list.append(.object(o))
        }
        if list.isEmpty { return Saved(writes: [], result: "", toasts: ["Add detail for at least one goal"], rebuilt: 0, refused: true) }
        let sg = skillGoals ?? standingSkillGoals(day: day, records: records, content: content)
        let record = JSONValue.object(JSONObject([("date", .string(today)), ("list", .array(list)), ("skillGoals", .array(sg))]))
        var recs = records
        recs.set("goals:\(today)", record)
        let rb = rebuild(recs, day: day, content: content)
        var writes: [(key: String, value: JSONValue?)] = []
        if records["goals:\(today)"] != record { writes.append(("goals:\(today)", record)) }
        writes += rb.writes.filter { $0.key != "goals:\(today)" }
        var toasts = ["Goals saved"]
        if rb.generated { toasts.append("Plan updated \u{2014} \(rb.cleared) session\(rb.cleared == 1 ? "" : "s") rebuilt from your new goals") }
        let result = auto > 0 ? "Goals saved. \(auto) target\(auto > 1 ? "s" : "") set from your recent training." : "Goals saved."
        return Saved(writes: writes, result: result, toasts: toasts, rebuilt: rb.generated ? rb.cleared : 0, refused: false)
    }

    /// A next target picked on Plan's finish line: the main goal moves on to `next`, its old
    /// target kept on the goal under "reached" (with the day it was reached), the old date and
    /// checkpoints dropped. The goals record before today stays as it was, so history keeps it.
    public static func nextTarget(_ next: PlanBoard.Next, reachedOn: String?, day: AppDay, records: RecordBag, content: EngineContent) -> Saved {
        var list = Goals.board(day: day, records: records)
        guard let i = list.firstIndex(where: { $0.role == "main" }) else {
            return Saved(writes: [], result: "", toasts: [], rebuilt: 0, refused: true)
        }
        var g = list[i]
        var old = JSONObject()
        if !g.targetExercise.isEmpty { old.setString("targetExercise", g.targetExercise) }
        if let v = g.targetWeight { old["targetWeight"] = .number(v) }
        if let v = g.targetDistance { old["targetDistance"] = .number(v) }
        if let v = g.targetTime { old["targetTime"] = .number(v) }
        if let r = reachedOn { old.setString("reachedOn", r) }
        old.setString("movedOn", day.today)
        var reached = g.rest["reached"]?.array ?? []
        reached.append(.object(old))
        g.rest["reached"] = .array(reached)
        for k in ["timeline", "timelineUnit", "autoBenchmarked"] { g.rest[k] = nil }
        switch next.field {
        case "targetTime": g.targetTime = next.value
        case "targetDistance": g.targetDistance = next.value
        default: g.targetWeight = next.value
        }
        g.targetDate = nil
        list[i] = g
        var r = save(list, day: day, records: records, content: content)
        if !r.refused, !r.toasts.isEmpty { r.toasts[0] = "New target \u{00B7} " + next.label }
        return r
    }

    /// goalDraftList's goal: the saved goal's own fields kept as they were, the form's fields
    /// written where the goal has them or they are set, then isMaintenance and an emptied detail.
    static func fields(_ g: Goals.Goal) -> JSONObject {
        var o = g.rest
        o.setString("type", g.type); o.setString("role", g.role)
        func put(_ k: String, _ v: JSONValue, _ isDefault: Bool) { if o.contains(k) || !isDefault { o[k] = v } }
        put("targetExercise", .string(g.targetExercise), g.targetExercise.isEmpty)
        put("targetWeight", g.targetWeight.map { .number($0) } ?? .null, g.targetWeight == nil)
        put("targetDistance", g.targetDistance.map { .number($0) } ?? .null, g.targetDistance == nil)
        put("targetTime", g.targetTime.map { .number($0) } ?? .null, g.targetTime == nil)
        put("targetDate", g.targetDate.map { .string($0) } ?? .null, g.targetDate == nil)
        put("power", .bool(g.type == "strength" && g.power), !(g.type == "strength" && g.power))
        o.setBool("isMaintenance", g.role == "maintenance")
        o.setString("detail", "")
        return o
    }

    /// goalTargetValue.
    static func targetValue(_ g: Plan.V) -> Double? {
        let type = g["type"].text
        if (type == "strength" || type == "hypertrophy") && g["targetWeight"].truthy { return g["targetWeight"].number }
        if type == "running" && g["targetTime"].truthy { return g["targetTime"].number }
        if type == "running" && g["targetDistance"].truthy { return g["targetDistance"].number }
        if type == "hyrox" && g["targetTime"].truthy { return g["targetTime"].number }
        return nil
    }

    /// buildGoalTimeline: straight-line checkpoints at a quarter, a half, three quarters and the day.
    static func timeline(_ start: Double, _ startDate: String, _ end: Double, _ endDate: String) -> [(date: String, value: Double)] {
        guard let a = Day.number(startDate), let b = Day.number(endDate), b - a > 0 else { return [] }
        let total = Double(b - a)
        return [0.25, 0.5, 0.75, 1.0].map { f in
            (Day.shift(startDate, Int(JS.round(total * f))), JS.round((start + (end - start) * f) * 10) / 10)
        }
    }

    /// rebuildFutureDaysFromGoals: every planned day from today on in the eight weeks a plan can
    /// reach, unless it is logged or under way, is cleared, and the weeks that held any are planned
    /// again. Writes are against `records`, which already hold the new goals.
    public static func rebuild(_ records: RecordBag, day: AppDay, content: EngineContent) -> (writes: [(key: String, value: JSONValue?)], cleared: Int, generated: Bool) {
        let today = day.today
        let logged = Set(records.keys(prefix: "training:").compactMap { records.object($0) }.filter { !isCardio($0) }.compactMap { $0.string("date") })
        var recs = records
        var cleared = 0, weeks = 0
        let monday = Day.weekStart(today)
        for w in 0..<8 {
            for i in 0..<7 {
                let date = Day.shift(monday, 7 * w + i)
                if date < today || logged.contains(date) { continue }
                if let at = records.object("logging:\(date)")?["at"], PlanBridge.value(at).truthy { continue }
                var had = false
                for slot in ["am", "pm"] where recs["weekplan:\(date):\(slot)"] != nil {
                    recs.set("weekplan:\(date):\(slot)", nil); cleared += 1; had = true
                }
                if had { recs.set("planned_session:\(date)", nil); weeks = w + 1 }
            }
        }
        if cleared == 0 { return ([], 0, false) }
        for k in recs.keys(prefix: "planSummary:") { recs.set(k, nil) }
        let p = PlanBridge.planner(recs, content: content, today: today)
        _ = p.generateMultiWeekProgram(weeks, "auto")
        return (PlanBridge.changes(from: records, p), cleared, true)
    }
}
