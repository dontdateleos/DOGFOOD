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
    /// getMobilityPins(date): mobilityPin:<date>.areas as a set, in stored order.
    func getMobilityPins(_ date: String? = nil) -> [PV] {
        guard let rec = sget("mobilityPin:\(date ?? today)"), rec.truthy, rec["areas"].truthy else { return [] }
        guard rec["areas"].isArr else { return [] }   // new Set(non-iterable) throws: no pins
        var out: [PV] = []
        for a in rec["areas"].arr where !out.contains(a) { out.append(a) }
        return out
    }
    /// pinMobilityArea(area): the area joins today's pins (warm-up and post-session work).
    func pinMobilityArea(_ area: PV) {
        guard area.truthy else { return }
        var pins = getMobilityPins()
        if !pins.contains(area) { pins.append(area) }
        sset("mobilityPin:\(today)", ["date": .str(today), "areas": .arr(pins)])
    }
    /// saveBlockConfig({ early }): the record rewritten whole, with the early-deload map replaced.
    func saveBlockConfigEarly(_ early: PV) {
        let cur = getBlockConfig()
        sset("settings:blockConfig", ["length": PV(cur.length), "anchor": .str(cur.anchor), "blockIndex": PV(cur.blockIndex), "auto": .bool(cur.auto),
                                      "lengths": PV(cur.lengths.map(Double.init)), "early": early])
    }
    /// endBlockAtThisWeek(true): from week BLOCK_LENGTH_MIN on, the block ends on this week.
    /// Unticking (on = false) is the Deload week box's and is not ported.
    func endBlockAtThisWeek(_ on: Bool) -> Bool {
        let pos = getBlockPosition(today)
        if !pos.started { return false }
        guard on else { return false }   // not ported: unticking the Deload week box
        if Double(pos.weekInBlock) < cn("BLOCK_LENGTH_MIN") || pos.weekInBlock >= pos.length { return false }
        return pullDeloadForward(pos, pos.weekInBlock, ["manual": true])
    }
    /// pullDeloadForward(pos, newLength, why): the block shortened to end on the new deload week.
    /// The undo toast is the screen's; weeks after this one are rebuilt only when the deload moved past it.
    func pullDeloadForward(_ pos: BlockPos, _ newLength: Int, _ why: PV) -> Bool {
        if pos.start.isEmpty || Double(newLength) < cn("BLOCK_LENGTH_MIN") || newLength >= pos.length { return false }
        let cfg = getBlockConfig()
        let newDeload = shift(pos.start, (newLength - 1) * 7)
        let oldDeload = shift(pos.start, (pos.length - 1) * 7)
        var undo: [(key: String, value: String?, date: String?)] = []
        for key in ["settings:blockConfig", cn_str("EARLY_DELOAD_KEY"), "weekmeta:\(newDeload)", "weekmeta:\(oldDeload)"] { undo.append((key, sget(key)?.json, nil)) }
        saveBlockConfigEarly((cfg.early.isObj ? cfg.early : [:]).with([pos.start: PV(newLength)]))
        sset("weekmeta:\(newDeload)", ["deload": true, "pulled": true])
        if let m = sget("weekmeta:\(oldDeload)"), m.truthy, m["deload"].truthy { sset("weekmeta:\(oldDeload)", m.with(["deload": false])) }
        var log: PV = sget(cn_str("EARLY_DELOAD_KEY")) ?? [:]
        if !log.truthy { log = [:] }
        let entry: PV = ["week": PV(newLength), "was": PV(pos.length), "on": .str(today)]
        log[pos.start] = entry.merged(why)
        sset(cn_str("EARLY_DELOAD_KEY"), log)
        // Only weeks after this one are rebuilt: this week is under way.
        let offset = weeksBetween(weekStartFor(today), newDeload)
        if offset >= 1 { undo += rebuildPlannedWeeksFrom(offset) }
        lastWeekUndo = undo
        return true
    }
    /// rebuildPlannedWeeksFrom(offset): every planned day from that week on (not a logged day, not
    /// one under way) cleared and generated again; the undo entries, null for a day newly filled.
    func rebuildPlannedWeeksFrom(_ offset: Int) -> [(key: String, value: String?, date: String?)] {
        let logged = Set(allSessions().map { $0["date"].text })
        var undo: [(key: String, value: String?, date: String?)] = []
        var before = Set<String>()
        var lastWeek = -1
        let maxW = JS.int(cn("PROGRAM_WEEKS_MAX") > 0 ? cn("PROGRAM_WEEKS_MAX") : 8)
        if offset < maxW {
            for w in offset..<maxW {
                for date in weekDatesForOffset(w) {
                    if date < today || logged.contains(date) { continue }
                    if let l = sget("logging:\(date)"), l["at"].truthy { continue }
                    for slot in ["am", "pm"] {
                        let key = "weekplan:\(date):\(slot)"
                        guard let v = sget(key) else { continue }
                        if !webRules && (v["details"]["yours"].truthy || v["details"]["planSessionId"].truthy || v["details"]["locked"].truthy) { continue }
                        undo.append((key, v.json, date)); before.insert(key)
                        sdel(key); lastWeek = w
                    }
                    syncPlannedSessionMirror(date)
                }
            }
        }
        if lastWeek < 0 { return undo }
        var opt = keptOptions(); opt.fromWeek = offset
        _ = generateMultiWeekProgram(lastWeek + 1, keptSplit(), opt)
        for w in offset...lastWeek {
            for date in weekDatesForOffset(w) {
                for slot in ["am", "pm"] {
                    let key = "weekplan:\(date):\(slot)"
                    if !before.contains(key) && sget(key) != nil { undo.append((key, nil, date)) }
                }
            }
        }
        return undo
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
        // refreshMobilityPlacements (rebuilding the warm-up and stretch cards) is the screen's.
        if decision == "accepted" && meta.truthy && meta["mobilityArea"].truthy { pinMobilityArea(meta["mobilityArea"]) }
        if type == "return_break" && meta.truthy && meta["since"].truthy {
            sset(cn_str("RETURN_REASON_KEY"), ["since": meta["since"], "reason": .str(decision == "accepted" ? "ill" : "none"), "date": .str(today)])
        }
        if type == "deload_suggest" && decision == "accepted" {
            sset("weekmeta:\(weekStartFor(today))", ["deload": true, "manual": true])
            _ = endBlockAtThisWeek(true)
        }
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
