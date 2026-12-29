import Foundation

/* Conditioning: finishers after a lift, metcon days, the benchmark rotation and its results,
   and the pass that eases a finisher or metcon before a hard day. Items come from CONDITIONING
   in spec/constants.json (k key, n name, f format, m minutes, mv/bw moves with and without kit,
   tg day tags, r RPE, c recovery cost l/m/h, sk needs swing technique, bm benchmark, kind f/m). */
extension Plan.Planner {
    var condItems: [PV] { c("CONDITIONING")["items"].arr }
    func condItem(_ key: String?) -> PV? {
        guard let key else { return nil }
        return condItems.first { $0["k"] == .str(key) }
    }
    /// condDaysBetween: whole days between two dates.
    func condDaysBetween(_ a: String, _ b: String) -> Double { JS.round((localMs(b) - localMs(a)) / 864e5) }
    func condMoves(_ list: PV) -> [PV] {
        list.arr.map { m in ["name": m[0], "dose": m[1], "movement": m[2].truthy ? m[2] : .undef] }
    }
    func condDetail(_ o: PV, _ moves: [PV]) -> PV {
        ["key": o["k"], "name": o["n"], "format": o["f"], "minutes": o["m"], "title": o["t"], "moves": .arr(moves), "note": c("FINISHER_NOTE"),
         "rpe": o["r"], "recovery": o["c"], "scoring": o["sc"], "scaleDown": o["sd"], "scaleUp": o["su"], "benchmark": .bool(o["bm"].truthy),
         "grade": o["g"], "avoid": o["av"]]
    }
    func condDayTag(_ tag: String) -> String {
        ["lower", "legs"].contains(tag) ? "lower" : ["upper", "push", "pull"].contains(tag) ? "upper" : "full_body"
    }
    struct CondOpts { var maxCost: String? = nil; var skill = false }
    func condFits(_ o: PV, _ op: CondOpts) -> Bool {
        let R = c("COND_COST_RANK")
        if let mc = op.maxCost, R[o["c"].text].number > R[mc].number { return false }
        if o["sk"].truthy && !op.skill { return false }
        return true
    }
    /// movementOfName: the library's movement, else a guess from the words.
    func movementOfName(_ name: String) -> String {
        let t = guessTags(name)
        if t.truthy && t["movement"].truthy { return t["movement"].text }
        let n = name.lowercased()
        if PlanRX.test("lunge|split squat|step-up|step up", n) { return "lunge" }
        if PlanRX.test("squat|wall sit|pistol", n) { return "squat" }
        if PlanRX.test("swing|deadlift|rdl|hinge|good morning|hip thrust", n) { return "hinge" }
        if PlanRX.test("push-up|push up|press|dip", n) { return "push" }
        if PlanRX.test("pull-up|pull up|row\\b|chin-up", n) { return "pull" }
        return ""
    }
    /// injurySafeMoves: high-flag moves drop, moderate ones are labelled; nil when under half survive.
    func injurySafeMoves(_ moves: [PV], _ flags: PV) -> [PV]? {
        if !flags.truthy || flags.keys.isEmpty { return moves }
        let kept: [PV] = moves.compactMap { m in
            let mv = m["movement"].truthy ? m["movement"].text : movementOfName(m["name"].or("").text)
            guard let safe = applyInjurySafety(m.with(["movement": .str(mv)]), flags) else { return nil }
            return m.with(["name": safe["name"], "injuryFlagged": safe["injuryFlagged"].truthy ? safe["injuryFlagged"] : .undef])
        }
        return !kept.isEmpty && kept.count * 2 >= moves.count ? kept : nil
    }
    func pickFinisher(_ tag: String, _ idx: Int, _ bodyweightOnly: Bool, _ flags: PV, _ maxMinutes: Double?, _ opts: CondOpts) -> PV? {
        let day = condDayTag(tag)
        let base = condItems.filter { o in o["kind"] == "f" && o["c"] != "h" && condFits(o, opts)
            && (day == "full_body" || o["tg"].strs.contains(day) || o["tg"].strs.contains("full_body")) }
        var pool = base.filter { maxMinutes == nil || maxMinutes == 0 || $0["m"].number <= maxMinutes! }
        if pool.isEmpty { pool = base.filter { maxMinutes == nil || maxMinutes == 0 || $0["m"].number <= maxMinutes! + 2 } }
        for k in 0..<pool.count {
            let o = pool[(((idx + k) % pool.count) + pool.count) % pool.count]
            guard let moves = injurySafeMoves(condMoves(bodyweightOnly ? o["bw"] : o["mv"]), flags) else { continue }
            return condDetail(o, moves)
        }
        return nil
    }
    func buildMetconBlock(_ idx: Int, _ bodyweightOnly: Bool, _ blockType: String?, _ flags: PV, _ forceKey: String?, _ opts: CondOpts = CondOpts()) -> PV {
        let all = condItems.filter { $0["kind"] == "m" && !$0["bm"].truthy }
        let fit = all.filter { condFits($0, opts) }
        let regular = fit.isEmpty ? all : fit
        var tries: [PV] = []
        if let f = condItem(forceKey) { tries.append(f) }
        for k in 0..<regular.count { tries.append(regular[(((idx + k) % regular.count) + regular.count) % regular.count]) }
        var o: PV? = nil, moves: [PV]? = nil
        for cand in tries {
            if let m = injurySafeMoves(condMoves(bodyweightOnly ? cand["bw"] : cand["mv"]), flags) { o = cand; moves = m; break }
        }
        if o == nil { o = regular[((idx % regular.count) + regular.count) % regular.count]; moves = condMoves(bodyweightOnly ? o!["bw"] : o!["mv"]) }
        let exercises: [PV] = moves!.map { mv in
            let t = guessTags(mv["name"].text)
            let le = t.truthy && t["exerciseId"].truthy ? lib[t["exerciseId"].text] : .undef
            return ["name": mv["name"], "area": le.truthy ? le["area"] : "", "secondaryArea": le.truthy ? le["secondaryArea"] : "",
                    "movement": mv["movement"].truthy ? mv["movement"] : (le.truthy ? le["movement"] : ""),
                    "exerciseId": t.truthy && t["exerciseId"].truthy ? t["exerciseId"] : .null, "sets": 1, "repLow": .null, "repHigh": .null,
                    "dose": mv["dose"], "isConditioning": true]
        }
        var detail = condDetail(o!, moves!)
        detail["note"] = "Hard but smooth. Stop a round early rather than let form go. Write your rounds in the notes."
        return ["type": "strength", "details": ["workoutTag": "metcon", "plannedFocus": "general", "blockType": PV(blockType),
                                                "metcon": detail, "exercises": .arr(exercises),
                                                "notes": .str((o!["bm"].truthy ? "Benchmark — " : "Metcon — ") + o!["t"].text)]]
    }

    // MARK: results and benchmarks
    func listCondResults() -> [PV] {
        slist("condresult:").compactMap { sget($0) }.filter { $0.truthy && $0["key"].truthy && $0["date"].truthy }
            .planSorted { a, b in
                let da = a["date"].text, db = b["date"].text
                return da < db ? -1 : da > db ? 1 : a["at"].n0 - b["at"].n0
            }
    }
    func benchmarkState() -> (results: [PV], lastDate: String?, lastResult: String?) {
        let all = listCondResults().filter { condItem($0["key"].text)?["bm"].truthy == true }
        let planned = sget("settings:benchmarkPlanned")
        let pd = planned?["date"].str
        let missed = pd != nil && !pd!.isEmpty && pd! < today && !all.contains { $0["date"].text >= pd! }
        let dates = (all.map { $0["date"].text } + ((pd != nil && !pd!.isEmpty && !missed) ? [pd!] : [])).sorted()
        return (all, dates.last, all.last?["date"].text)
    }
    func nextBenchmarkKey(_ results: [PV]) -> String {
        let order = c("BENCHMARK_ORDER").strs
        guard let last = results.last?["key"].text else { return order[0] }
        let n = results.filter { $0["key"] == .str(last) }.count
        if Double(n) < cn("BENCHMARK_RESULTS_BEFORE_NEXT") { return last }
        let i = order.firstIndex(of: last) ?? -1
        return order[(i + 1) % order.count]
    }
    func benchmarkDueOn(_ date: String) -> (key: String, overdue: Bool)? {
        if isDeloadWeek(date) { return nil }
        let st = benchmarkState()
        if let l = st.lastDate, condDaysBetween(l, date) < cn("BENCHMARK_EVERY_DAYS") { return nil }
        let from = shift(date, -28)
        let n = allSessions().filter { $0.truthy && $0["date"].text >= from && $0["date"].text < date }.count
        if n < 6 { return nil }
        let overdue = st.lastResult != nil && condDaysBetween(st.lastResult!, date) >= cn("BENCHMARK_OVERDUE_DAYS")
        return (nextBenchmarkKey(st.results), overdue)
    }
    func markBenchmarkPlanned(_ date: String, _ key: String) { sset("settings:benchmarkPlanned", ["date": .str(date), "key": .str(key)]) }
    /// condSwingKnown: any logged swing in the last six months.
    func condSwingKnown() -> Bool {
        let from = shift(today, -180)
        return allSessions().contains { sn in sn.truthy && sn["date"].text >= from && sn["exercises"].arr.contains { $0.truthy && PlanRX.test("swing", $0["name"].or("").text, i: true) } }
    }

    // MARK: easing before a hard day
    func condBlocksOn(_ date: String) -> [(sl: String, b: PV)] {
        ["am", "pm"].compactMap { sl in sget("weekplan:\(date):\(sl)").flatMap { $0.truthy ? (sl, $0) : nil } }
    }
    func condBlockIsHard(_ b: PV) -> Bool {
        if !b.truthy { return false }
        if b["type"] == "run" { return c("COND_HARD_RUNS").strs.contains(b["details"]["runType"].or("").text) }
        if b["type"] == "strength" && b["details"].truthy {
            if b["details"]["metcon"].truthy { return true }
            return ["lower", "legs"].contains(b["details"]["workoutTag"].or("").text) && PlanRX.test("strength|power", b["details"]["plannedFocus"].or("").text)
        }
        return false
    }
    /// condCostCapFor: 'l' before a hard day. Today's Charge (the app's last readiness result) is not
    /// part of plan generation here, so the low-Charge cap is not applied.
    func condCostCapFor(_ date: String) -> String? {
        if condBlocksOn(shift(date, 1)).contains(where: { condBlockIsHard($0.b) }) { return "l" }
        return nil
    }
    func tuneConditioningForRecovery(_ dates: [String]) -> Int {
        var changed = 0
        var ctx: (flags: PV, bw: Bool, skill: Bool)? = nil
        for date in dates where date >= today {
            let blocks = condBlocksOn(date).filter { x in x.b["type"] == "strength" && x.b["details"].truthy
                && (x.b["details"]["finisher"].truthy || (x.b["details"]["metcon"].truthy && !x.b["details"]["metcon"]["benchmark"].truthy)) }
            if blocks.isEmpty { continue }
            guard let cap = condCostCapFor(date) else { continue }
            if ctx == nil { ctx = (injuryMovementFlags(), equipmentPrefs().bodyweightAll, condSwingKnown()) }
            for (sl, b0) in blocks {
                var b = b0
                var d = b["details"]
                let seed = JS.int((localMs(date) / 864e5).rounded(.down))
                let R = c("COND_COST_RANK")
                if d["finisher"].truthy && R[d["finisher"]["recovery"].text].number > R[cap].number {
                    var f = pickFinisher(d["workoutTag"].text, seed, ctx!.bw || equipmentPrefs(on: date, moves: true).bodyweightAll, ctx!.flags, d["finisher"]["minutes"].number, CondOpts(maxCost: cap, skill: ctx!.skill))
                    if f != nil { f!["note"] = "Optional. Kept light: hard day next." }
                    d["finisher"] = f ?? .null
                    b["details"] = d
                    changed += 1
                    sset("weekplan:\(date):\(sl)", b)
                } else if d["metcon"].truthy && !d["metcon"]["benchmark"].truthy && d["metcon"]["recovery"] == "h" {
                    let nb = buildMetconBlock(seed, ctx!.bw || equipmentPrefs(on: date, moves: true).bodyweightAll, d["blockType"].str, ctx!.flags, nil, CondOpts(maxCost: "m", skill: ctx!.skill))
                    if nb["details"]["metcon"]["recovery"] != "h" {
                        changed += 1
                        sset("weekplan:\(date):\(sl)", nb)
                        sset("planned_session:\(date)", ["date": .str(date), "exercises": nb["details"]["exercises"], "workoutTag": "metcon"])
                    }
                }
            }
        }
        return changed
    }
}
