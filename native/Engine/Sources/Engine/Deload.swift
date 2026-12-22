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
    struct StallReport { var pos: BlockPos; var lifts: [LiftStall] = []; var stuck: [String] = []; var trigger = false
        var recoveryKnown = false; var recoveryAvg: Double? = nil; var recoveryPoor = false }
    func liftStallReport() -> StallReport {
        let pos = getBlockPosition(today)
        var out = StallReport(pos: pos)
        if !pos.started { return out }
        let from = shift(pos.start, pos.blocksCompleted > 0 ? 7 : 0)
        // Each session of a lift: its best estimated max from real sets, with and without the reserve
        // you logged, and whether that best set was heavy (1-6 reps) or not.
        struct Point { var date: String, ts: Double, plain: Double, withRir: Double?, heavy: Bool }
        var byLift: [(name: String, pts: [Point])] = []
        for s in allSessions() {
            guard s.truthy, s["type"] == "strength", let d = s["date"].str, !d.isEmpty, d >= from, d <= today, s["exercises"].isArr else { continue }
            if isDeloadWeek(d) { continue }
            for e in s["exercises"].arr {
                let id: String? = (e["exerciseId"].truthy && lib[e["exerciseId"].text].truthy) ? e["exerciseId"].text : guessTags(e["name"].truthy ? e["name"].text : "")["exerciseId"].str
                guard let id, lib[id].truthy, lib[id]["category"] == "main_strength" else { continue }
                guard !untouched(e), let m = bestSetMax(e) else { continue }
                let rir = loggedRirOf(e)
                let p = Point(date: d, ts: s["timestamp"].n0, plain: m.kg, withRir: rir.flatMap { bestSetMax(e, rir: $0)?.kg }, heavy: m.reps <= Signal.heavyRepMax)
                let name = lib[id]["name"].text
                var k = byLift.firstIndex { $0.name == name }
                if k == nil { byLift.append((name, [])); k = byLift.count - 1 }
                if let j = byLift[k!].pts.firstIndex(where: { $0.date == d && $0.ts == p.ts }) { if p.plain > byLift[k!].pts[j].plain { byLift[k!].pts[j] = p } }
                else { byLift[k!].pts.append(p) }
            }
        }
        for (name, raw) in byLift {
            if Double(raw.count) < cn("EARLY_DELOAD_MIN_SESSIONS") { continue }
            let pts = raw.planSorted { a, b in a.date < b.date ? -1 : a.date > b.date ? 1 : a.ts - b.ts }
            // The reserve counts only when every session has it: tapped one day and not the next reads as a drop.
            let rirAll = pts.allSatisfy { $0.withRir != nil }
            let v = pts.map { rirAll ? $0.withRir! : $0.plain }
            // Heavy days against heavy days, volume days against volume days.
            func best(_ idx: Range<Int>, heavy: Bool) -> Double? { idx.filter { pts[$0].heavy == heavy }.map { v[$0] }.max() }
            let n = pts.count
            let backwards = (n - 2..<n).allSatisfy { v[$0] < best(0..<n, heavy: pts[$0].heavy)! * 0.97 }
            let stuck = (n - 3..<n).allSatisfy { i in best(0..<(n - 3), heavy: pts[i].heavy).map { v[i] <= $0 * 1.005 } ?? false }
            let status = backwards ? "backwards" : stuck ? "stuck" : "moving"
            out.lifts.append(LiftStall(name: name, status: status, sessions: pts.count))
            if status != "moving" { out.stuck.append(name) }
        }
        let stuckEnough = out.stuck.count >= 2 && out.stuck.count * 2 >= out.lifts.count
        // A stall alone is not fatigue: recovery over the last few days has to be poor too, and
        // with no readiness to read only a lift going backwards is the second signal.
        var recent: [Double] = []
        // Recovery is read only for the trigger, which needs stuckEnough: recomputing Charge for
        // the last few days is the slow part on a long history, so it waits for a stall.
        if stuckEnough && !recoveryOff && !slist("entry:").isEmpty {
            let inp = readinessInputs()
            for k in 0..<JS.int(cn("REACTIVE_RECOVERY_DAYS")) {
                let r = Readiness.compute(asOf: shift(today, -k), inp)
                if r.available { recent.append(r.shown) }
            }
        }
        if recent.count >= 2 {
            let avg = recent.reduce(0, +) / Double(recent.count)
            out.recoveryKnown = true; out.recoveryAvg = JS.round(avg); out.recoveryPoor = avg < cn("REACTIVE_DELOAD_CHARGE_BELOW")
        }
        let goingBackwards = out.lifts.contains { $0.status == "backwards" }
        out.trigger = stuckEnough && (out.recoveryKnown ? out.recoveryPoor : goingBackwards)
        return out
    }
    /// What computeSystemicReadiness reads, from the planner's store.
    func readinessInputs() -> SignalInputs {
        var inp = SignalInputs(today: today, library: timeLibrary)
        func dec<T: Decodable>(_ v: PV?, _ t: T.Type) -> T? { v.flatMap { try? JSONDecoder().decode(T.self, from: Data($0.json.utf8)) } }
        for k in slist("entry:") { if let e = dec(sget(k), SignalEntry.self) { inp.entries[String(k.dropFirst(6))] = e } }
        for k in slist("weekplan:") { if let b = dec(sget(k), Block.self) { inp.weekplan[String(k.dropFirst(9))] = b } }
        inp.sessions = TrainingRecord.chronological(slist("training:").compactMap { dec(sget($0), TrainingRecord.self) })
        if let sn = sget("settings:sleepNeed"), sn["h"].truthy { inp.sleepNeedLearned = sn["h"].number }
        if let by = sget("settings:birthYear"), by.truthy { inp.birthYear = by.number }
        for k in slist("weekmeta:") where sget(k)?["deload"].truthy == true { inp.deloadWeeks.insert(String(k.dropFirst(9))) }
        if let cfg = sget("settings:blockConfig"), cfg.isObj {
            let bc = getBlockConfig()
            inp.blockAnchor = bc.anchor; inp.blockAuto = bc.auto; inp.blockLength = bc.length; inp.blockLengths = bc.lengths
            for k in bc.early.keys { inp.blockEarly[k] = bc.early[k].int0 }
        }
        inp.injurySeverities = activeInjuries().map { $0["currentSeverity"].number }
        inp.weighIns = BodyweightLine(slist("bodymetrics:").compactMap { k in
            guard let w = sget(k)?["weight"], w.number > 0 else { return nil }
            return (String(k.dropFirst(12)), w.number)
        })
        inp.condCosts = listCondResults().compactMap { r in
            guard let it = condItem(r["key"].text) else { return nil }
            let base = c("COND_CHARGE_COST")[it["c"].text].truthy ? c("COND_CHARGE_COST")[it["c"].text].number : 4
            let k = (r["rpe"].number > 0 && it["r"].number > 0) ? max(0.6, min(1.4, r["rpe"].number / it["r"].number)) : 1
            return (r["date"].text, JS.round(base * k))
        }
        inp.guess = { [unowned self] name in let t = self.guessTags(name); return t.truthy ? (t["exerciseId"].str, t["primary"].str) : nil }
        return inp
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

    /// Days from one date string to another as new Date(b) - new Date(a) in days; NaN when either does not parse.
    func dayDiff(_ from: String, _ to: String) -> Double {
        guard let a = Day.number(from), let b = Day.number(to) else { return .nan }
        return Double(b - a)
    }
    /// The sets each row of a strength block shows today: the stored prescription (or the
    /// personal or default sets for its category), cut by DELOAD_CUT in a deload week the block
    /// was not generated for, then today's accepted adjustment if its lever is sets.
    func displayedSets(_ block: PV) -> [Double] {
        guard block["type"] == "strength" else { return [] }
        // A metcon is drawn as a conditioning card, with no sets column.
        if block["details"]["metcon"].truthy { return [] }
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
            let cut = isDeload && !block["details"]["deloadApplied"].truthy ? raw * (1 - cn("DELOAD_CUT")) : raw
            return max(1, JS.round(cut) + (adj["lever"] == "sets" ? adj["delta"].number : 0))
        }
    }
}
