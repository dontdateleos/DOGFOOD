import Foundation

/* What the screens read from the planner without generating anything: the block position and
   type (blockInfo, getBlockTypeFor), the current goals, the recommended split
   (paintSplitRecommendation), the main sport, and the block timeline (planBlockList). A planner
   built for a read may write settings:blockConfig the way the app's getBlockConfig does; the
   caller decides whether to keep that write. */
extension Plan.Planner {
    public struct Position: Equatable {
        public let weekInBlock: Int, length: Int, blocksCompleted: Int
        public let start: String
        public let isDeload: Bool
    }

    /// getBlockPosition(date), with isDeloadPosition.
    public func position(_ date: String) -> Position {
        let p = getBlockPosition(date)
        return Position(weekInBlock: p.weekInBlock, length: p.length, blocksCompleted: p.blocksCompleted, start: p.start,
                        isDeload: isDeloadPosition(p.weekInBlock, p))
    }

    /// The goal list of the goals record standing on `date` (getCurrentGoals).
    public func goalList(_ date: String? = nil) -> [Plan.V] { currentGoals(date)?["list"].arr ?? [] }
    /// The whole goals record standing on `date`.
    public func goalsRecord(_ date: String? = nil) -> Plan.V? { currentGoals(date) }

    /// getBlockTypeFor(date).type: the block's type from the goal (or sport) sequence.
    public func blockType(_ date: String) -> String? { getBlockTypeFor(date, goalList(date)) }

    /// blockOrdinal(date).n: which block this is, counting the ones the settings say came before.
    public func blockOrdinal(_ date: String) -> Int { getBlockPosition(date).blocksCompleted + getBlockConfig().blockIndex }

    /// BLOCK_TYPES[type].
    public func blockTypeDef(_ type: String) -> Plan.V { c("BLOCK_TYPES")[type] }

    /// The block length the settings give (getBlockConfig().length), for blocks before the anchor.
    public var blockLength: Int { getBlockConfig().length }

    /// The blocks so far, oldest first, as the timeline the generator uses (planBlockList's spans).
    public func blockSpans(_ date: String? = nil) -> [(start: String, weeks: Int, type: String?)] {
        blockTimeline(date).spans.map { ($0.start, $0.weeks, $0.type) }
    }

    /// How many lifts and runs a full week gets as the setup stands (what Plan the week says), and
    /// whether each was set by hand.
    public func weekCounts() -> (lifts: Int, runs: Int, handLifts: Bool, handRuns: Bool)? {
        guard let setup = setup() else { return nil }
        let gl = goalList()
        guard !gl.isEmpty, let p = weekSessions(gl, setup["availableDays"].count, setup, getAthleteState(gl).capacityExperience) else { return nil }
        return (JS.int(p["strengthSessions"].number), JS.int(p["runningSessions"].number), p["handLifts"].truthy, p["handRuns"].truthy)
    }

    /// paintSplitRecommendation: "Full Body" (shown as "Full Body (auto)"), or "" when nothing
    /// can be recommended (no setup, no goals, a runner's short lift).
    public func recommendedSplitLabel() -> String {
        guard let setup = setup() else { return "" }
        let gl = goalList()
        guard !gl.isEmpty else { return "" }
        let st = getAthleteState(gl)
        guard let plan = weekSessions(gl, setup["availableDays"].count, setup, st.capacityExperience),
              plan["strengthSessions"].number > 0, !plan["runnerLift"].truthy else { return "" }
        var n = plan["strengthSessions"].number
        if let bt = getBlockTypeFor(today, gl), let cap = c("BLOCK_TYPES")[bt]["maxLiftDays"].num, cap > 0, n > cap { n = cap }
        let rec = recommendedSplit(n, gl.first?["type"].str, habitualSplit())
        if !webRules, rec.split == "full_body", n == 3, plan["runningSessions"].number == 0, setup["availableDays"].count == 3, twoTogether(setup["availableDays"].strs) {
            return splitLabel("upper_lower_full")
        }
        return L["SPLIT_TEMPLATES"][rec.split]["label"].str ?? ""
    }

    /// paintWeekSportSummary: "Tennis · off-season", or "None".
    public func sportSummary() -> String {
        guard let main = mainSportOf(activeSports()) else { return "None" }
        return "\(main.def["label"].text) · \(main.season == "in" ? "in-season" : "off-season")"
    }

    /// The sports the planner knows, in its order, each with its word for a game ("Match").
    public func sportChoices() -> [(key: String, label: String, game: String)] {
        let S = c("SPORTS")
        return c("SPORT_ORDER").strs.filter { S[$0].truthy }.map { ($0, S[$0]["label"].text, S[$0]["gameWord"].text) }
    }
    /// The sport that is on (the main one when there are several): its season and its days.
    public func sportNow() -> (key: String, inSeason: Bool, train: [String], play: [String])? {
        guard let m = mainSportOf(activeSports()) else { return nil }
        return (m.key, m.season == "in", m.days, m.gameDays)
    }

    /// romSecondsFor: the seconds a logged stretch counts toward range of motion.
    public func romSeconds(_ st: Plan.V) -> Double { romSecondsFor(st) }

    /// Every stored value after whatever this planner wrote.
    public var stored: [String: Plan.V] { store }
}
