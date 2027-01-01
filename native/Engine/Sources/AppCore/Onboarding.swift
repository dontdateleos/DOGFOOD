import Foundation
import Engine
import StoreCore

/* The first run (the old app's #firstRun thread): shown on Train in place of the day until the
   app can plan a week (applyTodayStage). One question a screen, with Back: the goal, then muscles
   to bring up (or, for a runner, how far you could run today), how often (spread into named days
   you can change), how long, and what you have to train with; then male or female, an optional bodyweight and "Build my first week", which writes
   the setup and goal records in the old app's shapes and generates two weeks. */
public struct Onboarding: Equatable {
    public enum Step: String, CaseIterable { case goal, runfar, muscles, often, time, place, done }
    /// `line`: a few words under it, where the label alone leaves a question.
    public struct Answer: Equatable { public var label: String, value: String, line = "" }

    /// Today is set up: a week is planned, a session is logged, or days and a goal are saved.
    public static func isSetUp(_ records: RecordBag) -> Bool {
        if !records.keys(prefix: "weekplan:").isEmpty || !records.keys(prefix: "training:").isEmpty { return true }
        let days = records.object("settings:trainingSetup")?.strings("availableDays") ?? []
        let goal = records.keys(prefix: "goals:").contains { !(records.object($0)?.objects("list") ?? []).isEmpty }
        return !days.isEmpty && goal
    }

    public static let questions: [Step: String] = [
        .goal: "What are you training for?", .runfar: "How far could you run today?", .muscles: "Any muscles you want to bring up?",
        .often: "How often can you train?", .time: "How long is one session?",
        .place: "What do you have to use?",
    ]
    /// A line under a question that needs one: what the answer covers.
    public static let hints: [Step: String] = [.time: "That is one lift with its warm-up, or one run. Mobility is short and comes on top."]
    public static let answers: [Step: [Answer]] = [
        .goal: [Answer(label: "Get stronger", value: "strength", line: "Lifts first, heavier over time"), Answer(label: "Build muscle", value: "hypertrophy", line: "More sets, all over"),
                Answer(label: "Run better", value: "running", line: "A longer run, or a faster one"), Answer(label: "Just stay fit", value: "general_fitness", line: "Some lifting, some cardio")],
        .runfar: [Answer(label: "Not yet", value: "0"), Answer(label: "About 5 km", value: "5"), Answer(label: "10 km or more", value: "10")],
        .muscles: [Answer(label: "Arms & shoulders", value: "arms"), Answer(label: "Glutes & legs", value: "glutes"),
                   Answer(label: "Back & posture", value: "back"), Answer(label: "No priority", value: "none")],
        .often: [Answer(label: "Twice a week", value: "2"), Answer(label: "Three times a week", value: "3"), Answer(label: "Four times a week", value: "4"),
                 Answer(label: "Five times a week", value: "5"), Answer(label: "Six times a week", value: "6")],
        .time: [Answer(label: "About 30 minutes", value: "30"), Answer(label: "About an hour", value: "60"),
                Answer(label: "About an hour and a half", value: "90")],
        .place: [Answer(label: "A gym", value: "gym"), Answer(label: "Just me", value: "none", line: "Bodyweight, no equipment"), Answer(label: "Me and a pull-up bar", value: "bar")],
    ]
    static let labels: [Step: String] = [.goal: "your goal", .runfar: "your running", .muscles: "muscle focus", .often: "training days", .time: "session length", .place: "equipment"]

    public var step: Step = .goal
    public var picked: [Step: String] = [:]
    public var days: [String] = []
    public var twoSessionOk = false
    public var weight: Double? = nil
    /// "male" or "female", asked on the last step; nil: Train asks.
    public var body: String? = nil
    /// The last step's kg or lb: true for lb, false for kg; nil when it was never shown.
    /// Saved with the first week (settings:units, as Settings › Display writes it), not before:
    /// until then the phone holds nothing of its own, so sample data, a restore and an account's
    /// backup all still see an empty phone.
    public var lb: Bool? = nil
    public init() {}
    /// The last step, for the screenshots.
    public static var demo: Onboarding { var o = Onboarding(); o.step = .done; o.picked = [.goal: "strength", .muscles: "none", .often: "3", .time: "60", .place: "gym"]; o.days = ["Mon", "Wed", "Fri"]; return o }

    /// At the question of what there is to train with.
    public static var demoPlace: Onboarding { var o = demo; o.step = .place; o.picked[.place] = nil; return o }

    /// What kg or lb starts on: the unit already saved, else pounds where the phone's region
    /// measures the American way (Locale's measurement system), kilos everywhere else.
    public static func presetLb(usMeasure: Bool, records: RecordBag) -> Bool {
        records.object("settings:units")?.string("w").map { $0 == "lb" } ?? usMeasure
    }
    /// settings:units with the weight unit chosen; the distance unit stays as it was (km at first).
    public static func unitsWrite(lb: Bool, records: RecordBag) -> (key: String, value: JSONValue) {
        var o = records.object("settings:units") ?? JSONObject()
        o.setString("w", lb ? "lb" : "kg")
        o.setString("d", o.string("d") == "mi" ? "mi" : "km")
        return ("settings:units", .object(o))
    }

    public var isRun: Bool { picked[.goal] == "running" }
    public var order: [Step] { isRun ? [.goal, .runfar, .often, .time, .place, .done] : picked[.goal] == "general_fitness" ? [.goal, .often, .time, .place, .done] : [.goal, .muscles, .often, .time, .place, .done] }
    /// "Step 1 of 5 · your goal", "Last step · build your week".
    public var progress: String {
        if step == .done { return "Last step \u{00B7} build your week" }
        let i = order.firstIndex(of: step) ?? 0
        return "Step \(max(1, i + 1)) of \(order.count - 1) \u{00B7} \(Self.labels[step] ?? "your goal")"
    }
    /// "Mon · Wed · Fri", or "no days yet".
    public var daysSaid: String { days.isEmpty ? "no days yet" : days.joined(separator: " \u{00B7} ") }

    /// Picks an answer; every question but How often moves on.
    public mutating func pick(_ value: String, today: String) {
        picked[step] = value
        switch step {
        case .often: days = Self.spread(Int(value) ?? 3, today: today)
        case .done: break
        default: next()
        }
    }
    public mutating func next() { if let i = order.firstIndex(of: step), i + 1 < order.count { step = order[i + 1] } }
    public mutating func back() { if let i = order.firstIndex(of: step), i > 0 { step = order[i - 1] } }
    public mutating func toggle(_ day: String) {
        if days.contains(day) { days.removeAll { $0 == day } } else { days = ProgramSetup.weekdays.filter { days.contains($0) || $0 == day } }
    }

    /// firstRunSpread: n days spread evenly from today, in week order.
    public static func spread(_ n: Int, today: String) -> [String] {
        let at = Day.weekdayMon0(today)
        let names = ProgramSetup.weekdays
        let out = Set((0..<n).map { names[(at + ($0 * 7) / n) % 7] })
        return names.filter { out.contains($0) }
    }

    public struct Built { public var writes: [(key: String, value: JSONValue?)]; public var message: String; public var failed: Bool }

    /// Build my first week: the records the old app writes, then two weeks generated.
    public func build(day: AppDay, records: RecordBag, content: EngineContent) -> Built {
        let missing = [picked[.goal] == nil ? "what you are training for" : nil, days.isEmpty ? "at least one day" : nil].compactMap { $0 }
        if !missing.isEmpty { return Built(writes: [], message: "Still need \(missing.joined(separator: " and ")).", failed: true) }
        let t = day.today
        var w: [(String, JSONValue)] = []
        if let lb { let u = Self.unitsWrite(lb: lb, records: records); w.append((u.key, u.value)) }
        if let bw = weight, bw > 0 { w.append(("bodymetrics:\(t)", .object(JSONObject([("date", .string(t)), ("weight", .number(bw))])))) }
        if let body, ["male", "female"].contains(body) { w.append((FrontPage.bodyKey, .string(body))) }
        if isRun, let far = picked[.runfar], let km = Double(far) {
            let per = km >= 5 ? 3 : km > 0 ? 1 : 0
            w.append(("settings:runStartingPoint", .object(JSONObject([("longestKm", .number(km)), ("perWeek", .number(per)), ("date", .string(t))]))))
            w.append(("settings:runProgressionStart", .object(JSONObject([("date", .string(t)), ("startLevel", .number(Self.runStartLevel(km)))]))))
        }
        if let pre = picked[.muscles], order.contains(.muscles) {
            let list = Array(content.planConstants["PRIORITY_PRESETS"][pre].strs.prefix(4))
            w.append(("settings:priorityMuscles", .array(list.map { .string($0) })))
        }
        var setup = JSONObject([
            ("availableDays", .array(days.map { .string($0) })), ("sessionLength", .string(picked[.time] ?? "60")),
            ("multiSessionOk", .bool(twoSessionOk)), ("bodyweightAll", .bool(["none", "bar"].contains(picked[.place] ?? ""))), ("bodyweightMobility", .bool(false)),
            ("useSupersets", .bool(false)), ("useDropSets", .bool(false))])
        if picked[.place] == "bar" { setup.setBool("pullupBar", true) }
        w.append(("settings:trainingSetup", .object(setup)))
        let goal = JSONObject([("type", .string(picked[.goal]!)), ("role", .string("main")), ("detail", .string("")), ("targetExercise", .string("")),
                               ("targetWeight", .null), ("targetDistance", .null), ("targetTime", .null), ("targetDate", .null), ("isMaintenance", .bool(false))])
        w.append(("goals:\(t)", .object(JSONObject([("date", .string(t)), ("skillGoals", .array([])), ("list", .array([.object(goal)]))]))))
        // Set up today: there was no morning to ask about.
        w.append(("morningAsked:\(t)", .object(JSONObject([("at", .number(day.nowMs))]))))
        var recs = records
        for (k, v) in w { recs.set(k, v) }
        let p = PlanBridge.planner(recs, content: content, today: t)
        let res = p.generateMultiWeekProgram(2, "auto")
        var writes: [(key: String, value: JSONValue?)] = w.map { ($0.0, Optional($0.1)) }
        for c in PlanBridge.changes(from: recs, p) { writes.append(c) }
        let err = res.first?.result["error"].truthy ?? true
        return Built(writes: writes, message: err ? "Saved, but the week came back empty. Plan it by hand." : "Week built", failed: err)
    }

    /// runStartLevelFromSelfReport: the walk-run ladder's starting rung from how far you can run.
    static func runStartLevel(_ km: Double) -> Double { km < 1 ? 0 : km < 2 ? 3 : 0 }
}
