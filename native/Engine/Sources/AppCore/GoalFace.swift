import Foundation
import Engine
import StoreCore

/* A goal's own page (owner, 1 January 2027): what you want, the number you want it at, and one line
   saying how far off it is. The figures are PlanBoard's (the same estimated max, race time and trend
   the Plan tab reads); only the sentence is worked out here. In kg and km: the page says it in yours. */
public struct GoalFace: Equatable {
    public enum Number: Equatable { case weight, distance }
    /// "Get stronger" over "Back squat"; nil where the title says it all.
    public var kicker: String?
    public var title: String
    /// The big number this kind of goal is set at; nil when it has none.
    public var number: Number?
    public var line: String
    /// A lift's best at each of its last sessions, oldest first: the line that climbs to the target.
    public var history: [Double] = []

    public init(_ g: Goals.Goal, today: String, records: RecordBag) {
        let want = Goals.wants.first { $0.key == g.type }?.title
        switch g.type {
        case "strength":
            let ex = g.targetExercise.trimmingCharacters(in: .whitespaces)
            guard !ex.isEmpty else {
                self.init(kicker: nil, title: want ?? "", number: nil, line: "The lift and the number are picked from your training. Choose your own under Change what you want.")
                return
            }
            let pts = PlanBoard.liftSeries(ex, sessions: Self.sessions(records, today: today))
            self.init(kicker: want, title: Words.sentence(ex), number: .weight, line: Self.strength(g, Words.sentence(ex), pts, today: today))
            history = pts.suffix(16).map(\.v)
        case "running":
            self.init(kicker: "Running", title: (g.targetTime ?? 0) > 0 ? "Run faster" : "Run further", number: .distance,
                      line: Self.running(g, sessions: Self.sessions(records, today: today), today: today))
        case "hypertrophy":
            self.init(kicker: nil, title: want ?? "", number: nil, line: "No number needed. Growth comes from enough sets each week, held for months.")
        case "general_fitness":
            self.init(kicker: nil, title: want ?? "", number: nil, line: "No number needed. A mix of lifting, cardio and mobility.")
        default:
            self.init(kicker: nil, title: Goals.short(g.type), number: nil, line: "Kept as you set it.")
        }
    }
    init(kicker: String?, title: String, number: Number?, line: String) { self.kicker = kicker; self.title = title; self.number = number; self.line = line }

    private static func sessions(_ records: RecordBag, today: String) -> [JSONObject] {
        records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") != "" && ($0.string("date") ?? "") <= today }
    }

    static func strength(_ g: Goals.Goal, _ name: String, _ pts: [(date: String, v: Double)], today: String) -> String {
        guard let now = PlanBoard.nowBest(pts, today: today) else {
            return g.targetWeight == nil ? "Type a number, or leave it blank." : "Log \(afterFirst(name)) to see how close you are."
        }
        let best = "Your estimated best is \(TrackScreen.one(now)) kg."
        guard let target = g.targetWeight, target > 0 else { return best + " Type a number to reach." }
        return best + " " + away(PlanBoard.project(pts, now: now, target: target, rising: true, today: today), today: today)
    }

    static func running(_ g: Goals.Goal, sessions: [JSONObject], today: String) -> String {
        if let d = g.targetDate, !d.isEmpty, d < today { return "Race day has gone. Set the next one below." }
        let date = g.targetDate.flatMap { $0.isEmpty ? nil : $0 }
        guard let D = g.targetDistance, D > 0 else { return "Type a distance, or leave it blank and one is set from your runs." }
        if let T = g.targetTime, T > 0 {
            guard let est = PlanBoard.raceNow(sessions, today: today, km: D) else { return "Log a timed run of \(JS.str(PlanBoard.raceLeast(D))) km or more to see how close you are." }
            return "About \(Goals.timeText(est.now)) today. " + away(PlanBoard.project(est.pts, now: est.now, target: T, rising: false, today: today), today: today, race: date)
        }
        let recent = PlanBoard.runList(sessions).filter { Day.between($0.date, today) < 56 }
        let pts = PlanBoard.weekLongest(recent, today: today)
        guard let now = recent.filter({ Day.between($0.date, today) < 28 }).map(\.km).max() ?? pts.last?.v else { return "Log a run to see how close you are." }
        return "Your longest lately is \(TrackScreen.one(now)) km. " + away(PlanBoard.project(pts, now: now, target: D, rising: true, today: today), today: today, race: date)
    }

    /// "About 9 weeks away.", or why there is no date. `race`: whether that is in time for it.
    static func away(_ p: PlanBoard.Projection, today: String, race: String? = nil) -> String {
        switch p {
        case .reached: return "You are there already."
        case .notEnough: return "A few more sessions and there\u{2019}s a date."
        case .flat: return "Not moving over the last 8 weeks."
        case .far: return "Over a year away at this rate."
        case .on(let d):
            if let race { return d <= race ? "On course for race day." : "Later than race day at this rate." }
            let days = Day.between(today, d)
            return days < 14 ? "Under two weeks away." : "About \(Whole.int((Double(days) / 7).rounded())) weeks away."
        }
    }
    /// "back squat" in the middle of a sentence ("RDL" stays).
    private static func afterFirst(_ s: String) -> String {
        guard let w = s.split(separator: " ").first, w.dropFirst().allSatisfy({ $0.isLowercase }) else { return s }
        return s.prefix(1).lowercased() + s.dropFirst()
    }
}

extension Goals {
    /// The one switch: on, the week is built round this goal (the one that led goes to Also). Off, it is
    /// trained as well while another can lead; the only one that could is just kept going.
    public static func setMain(_ goals: [Goal], _ id: UUID, _ on: Bool) -> [Goal] {
        if on { return setRole(goals, id, "main") }
        guard goals.contains(where: { $0.id == id && $0.role == "main" }) else { return goals }
        // The next in line leads, which puts this one at Also.
        if let next = sorted(goals).first(where: { $0.id != id && $0.role != "maintenance" }) { return setRole(goals, next.id, "main") }
        return setRole(goals, id, "maintenance")
    }
    /// Just keep it going, for a goal beside others.
    public static func setKeeping(_ goals: [Goal], _ id: UUID, _ on: Bool) -> [Goal] { setRole(goals, id, on ? "maintenance" : "also") }
    /// The line under the Main goal switch: what this goal gets as it stands.
    public static func roleLine(_ role: String) -> String {
        role == "main" ? "Your week is built round it" : role == "maintenance" ? "Just kept going" : "Trained as well as your main goal"
    }
    public static let keepTitle = "Just keep it going", keepLine = "A little each week, so it does not slip"
    public static let powerTitle = "Explosive", powerLine = "Starts sessions with power work"
}
