import Foundation

/* Accepting a reduce or add recommendation changes one lever of today's plan, never more:
   the number of corroborating signals sets the tier, the tier picks the lever (reps, then
   sets, then weight for strength; distance, then pace for a run), and the lever has its own
   step. The decision is recorded under rec:<date>:<id>, the change under todayAdjustment:<date>. */
extension Plan.Planner {
    func getAdjustmentTier(_ signalCount: Double) -> String {
        signalCount >= 4 ? "strong" : signalCount >= 3 ? "medium" : "weak"
    }
    func getAdjustmentLever(_ tier: String, _ sessionType: String?) -> String {
        if sessionType == "run" { return tier == "strong" ? "pace" : "distance" }
        return tier == "weak" ? "reps" : tier == "medium" ? "sets" : "weight"
    }
    func getAdjustmentDelta(_ lever: String, _ direction: String, _ tier: String) -> Double {
        if lever == "distance" { return (direction == "reduce" ? -10 : 8) * (tier == "medium" ? 2 : 1) }
        let table: [String: [String: Double]] = ["reps": ["reduce": -2, "add": 2], "sets": ["reduce": -1, "add": 1],
                                                 "weight": ["reduce": -10, "add": 5], "pace": ["reduce": 8, "add": -5]]
        return table[lever]![direction]!
    }
    func applyTodayAdjustment(_ lever: String, _ delta: Double) {
        sset("todayAdjustment:\(today)", ["date": .str(today), "lever": .str(lever), "delta": PV(delta)])
    }
    func getTodayAdjustment() -> PV {
        if let r = sget("todayAdjustment:\(today)") { return r }
        return ["lever": .null, "delta": 0]
    }
    /// The engine half of logRecDecision (the card, toast and undo button are the screen's).
    /// `sessionType` is todaySessionType; `id` is Date.now(), which keys the record.
    func logRecDecision(_ type: String, _ meta: PV, _ decision: String, title: PV = .undef, sessionType: String?, id: Double) {
        sset("rec:\(today):\(JS.str(id))", ["date": .str(today), "type": .str(type), "title": title, "meta": meta, "decision": .str(decision), "timestamp": PV(id)])
        if decision == "accepted" && meta.truthy && meta["mobilityArea"].truthy { fatalError("pinning a mobility area is not ported") }
        if type == "return_break" && meta.truthy && meta["since"].truthy {
            sset(cn_str("RETURN_REASON_KEY"), ["since": meta["since"], "reason": .str(decision == "accepted" ? "ill" : "none"), "date": .str(today)])
        }
        if type == "deload_suggest" && decision == "accepted" { fatalError("accepting a deload suggestion (endBlockAtThisWeek) is not ported") }
        let direction: String? = type == "reduce" || type == "prescription_reduce" ? "reduce" : type == "add" || type == "prescription_add" ? "add" : nil
        if decision == "accepted", let direction, !(meta.truthy && meta["noAdjust"].truthy) {
            let count: Double = meta.truthy && meta["signalCount"].truthy ? meta["signalCount"].number
                : meta.truthy && meta["signals"].truthy ? Double(meta["signals"].count) : 2
            let tier = getAdjustmentTier(count)
            let lever = getAdjustmentLever(tier, sessionType)
            applyTodayAdjustment(lever, getAdjustmentDelta(lever, direction, tier))
        }
    }
}
