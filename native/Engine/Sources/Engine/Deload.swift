import Foundation

/* When to deload. Several main lifts stuck at once is fatigue (liftStallReport); otherwise a
   goal going backwards while its load climbs is the signal (checkDeloadSignal). And a deload
   week has to reach the plan: the sets shown for a strength block are cut by DELOAD_CUT unless
   the block was already generated as a deload (the sets column of blockSummaryHtml). */
extension Plan.Planner {
    func wordsAnd(_ list: [String]) -> String {
        list.count < 2 ? (list.first ?? "") : "\(list.dropLast().joined(separator: ", ")) and \(list.last!)"
    }
    struct LiftStall { var name: String; var status: String; var sessions: Int }
    struct StallReport { var pos: BlockPos; var lifts: [LiftStall] = []; var stuck: [String] = []; var trigger = false }
    func liftStallReport() -> StallReport {
        let pos = getBlockPosition(today)
        var out = StallReport(pos: pos)
        if !pos.started { return out }
        let from = shift(pos.start, pos.blocksCompleted > 0 ? 7 : 0)
        var byLift: [(name: String, pts: [(date: String, ts: Double, v: Double)])] = []
        for s in allSessions() {
            guard s.truthy, s["type"] == "strength", let d = s["date"].str, !d.isEmpty, d >= from, d <= today, s["exercises"].isArr else { continue }
            if isDeloadWeek(d) { continue }
            for e in s["exercises"].arr {
                let id: String? = (e["exerciseId"].truthy && lib[e["exerciseId"].text].truthy) ? e["exerciseId"].text : guessTags(e["name"].truthy ? e["name"].text : "")["exerciseId"].str
                guard let id, lib[id].truthy, lib[id]["category"] == "main_strength" else { continue }
                let reps = e["repsPerSet"].isArr && e["repsPerSet"].count > 0 ? e["repsPerSet"].arr.map { $0.number }.max()! : parseFloatJS(e["reps"])
                guard let v = e1RMJS(parseFloatJS(e["weight"]), reps, loggedRirOf(e)), v != 0, !v.isNaN else { continue }
                let name = lib[id]["name"].text, ts = s["timestamp"].n0
                var k = byLift.firstIndex { $0.name == name }
                if k == nil { byLift.append((name, [])); k = byLift.count - 1 }
                if let j = byLift[k!].pts.firstIndex(where: { $0.date == d && $0.ts == ts }) { byLift[k!].pts[j].v = max(byLift[k!].pts[j].v, v) }
                else { byLift[k!].pts.append((d, ts, v)) }
            }
        }
        for (name, raw) in byLift {
            if Double(raw.count) < cn("EARLY_DELOAD_MIN_SESSIONS") { continue }
            let pts = raw.planSorted { a, b in a.date < b.date ? -1 : a.date > b.date ? 1 : a.ts - b.ts }
            let before = pts.dropLast(3), recent = pts.suffix(3)
            let bestBefore = before.map(\.v).max() ?? -.infinity, bestRecent = recent.map(\.v).max() ?? -.infinity
            let best = max(bestBefore, bestRecent)
            let backwards = pts.suffix(2).allSatisfy { $0.v < best * 0.97 }
            let stuck = bestRecent <= bestBefore * 1.005
            let status = backwards ? "backwards" : stuck ? "stuck" : "moving"
            out.lifts.append(LiftStall(name: name, status: status, sessions: pts.count))
            if status != "moving" { out.stuck.append(name) }
        }
        let stuckEnough = out.stuck.count >= 2 && out.stuck.count * 2 >= out.lifts.count
        if stuckEnough {
            // The second signal reads Systemic Readiness over the last REACTIVE_RECOVERY_DAYS days.
            fatalError("the reactive deload's recovery read is not ported (no scenario has two main lifts stuck)")
        }
        return out
    }

    func checkDeloadSignal() -> PV? {
        let pos = getBlockPosition(today)
        if pos.started && pos.blocksCompleted > 0 && pos.weekInBlock <= 2 { return nil }
        if isDeloadWeek(today) { return nil }
        let cfgNow = getBlockConfig()
        if pos.started && cfgNow.early[pos.start].truthy && pos.length - pos.weekInBlock <= 1 { return nil }
        let rep = liftStallReport()
        if rep.trigger {
            return ["strength": "strong", "lifts": PV(rep.stuck),
                    "reason": .str("\(wordsAnd(rep.stuck)) have stopped improving this block: \(rep.stuck.count) of \(rep.lifts.count) main lifts are stuck or going backwards. That is fatigue rather than one bad lift, and a deload is the fix.")]
        }
        guard let goals = currentGoals(today), goals["list"].truthy else { return nil }
        let trackable = goals["list"].arr.filter { g in
            !g["isMaintenance"].truthy && (((g["type"] == "strength" || g["type"] == "hypertrophy") && g["targetExercise"].truthy) || (g["type"] == "running" && g["targetDistance"].truthy))
        }
        if trackable.isEmpty { return nil }
        var results: [(goal: PV, a: PV)] = []
        for g in trackable {
            let a = classifyGoalAdaptation(g)
            if a["status"] != "insufficient_data" { results.append((g, a)) }
        }
        if results.isEmpty { return nil }
        if let r = results.first(where: { $0.a["status"] == "declining" && $0.a["loadTrend"] == "rising" }) {
            let what = r.goal["detail"].truthy ? r.goal["detail"].text : r.goal["type"].text
            return ["strength": "strong", "reason": .str("\(what) is trending backward (\(r.a["pctChange"].text)%) while training load has been climbing — the classic \"push through it\" pattern that a deload is meant to interrupt.")]
        }
        let stalled = results.filter { $0.a["status"] == "declining" || $0.a["status"] == "plateauing" }.count
        if stalled >= 2 && stalled == results.count {
            return ["strength": "moderate", "reason": .str("\(stalled) of your active goals are flat or declining over the last ~2.5 weeks. Not a single-goal blip — worth a genuine reduced-volume week rather than pushing through on all fronts.")]
        }
        return nil
    }

    /// isLocalDeloadFor: only a main lift can be on a localised deload.
    func isLocalDeloadFor(_ ex: PV) -> Bool {
        let le = ex["exerciseId"].truthy ? lib[ex["exerciseId"].text] : .undef
        guard le.truthy, le["category"] == "main_strength" else { return false }
        fatalError("the localised deload check is not ported (ensureLocalDeloadCheck)")
    }

    /// The sets each row of a strength block shows today: the stored prescription (or the
    /// personal or default sets for its category), cut by DELOAD_CUT in a deload week the block
    /// was not generated for, then today's accepted adjustment if its lever is sets.
    func displayedSets(_ block: PV) -> [Double] {
        guard block["type"] == "strength" else { return [] }
        if block["details"]["metcon"].truthy { fatalError("metcon blocks are not ported") }
        let exercises = block["details"]["exercises"].arr
        if exercises.isEmpty { return [] }
        let isDeload = isDeloadWeek(today)
        let personal = personalSetsByCategory()
        let adj = getTodayAdjustment()
        let D = c("WORKOUT_TIME_ESTIMATE")["strength"]["defaultSetsByCategory"]
        return exercises.map { ex in
            let le = ex["exerciseId"].truthy ? lib[ex["exerciseId"].text] : .undef
            let category = le.truthy ? le["category"].text : "default"
            let raw: Double
            if !ex["sets"].isNullish { raw = ex["sets"].number }
            else if let p = personal[category], p != 0 { raw = p }
            else if D[category].truthy { raw = D[category].number }
            else { raw = D["default"].number }
            let localDl = !isDeload && isLocalDeloadFor(ex)
            let cut = (isDeload && !block["details"]["deloadApplied"].truthy) || localDl ? raw * (1 - cn("DELOAD_CUT")) : raw
            return max(1, JS.round(cut) + (adj["lever"] == "sets" ? adj["delta"].number : 0))
        }
    }
}
