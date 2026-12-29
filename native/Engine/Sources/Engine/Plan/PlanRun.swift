import Foundation

/* Running: the tier, the week's run slots, where they go beside the lifts (assignSlotsWithAdjacency),
   and the runs themselves. The walk-run tier is ported whole; the paced tiers (week volume, reps,
   long-run sizing) and the runner's lift are not yet. */
extension Plan.Planner {
    struct SlotPlacement {
        var strengthDates: [String]; var strengthDateTags: [String]?; var runDates: [String]
        var runSlotByDate: PV; var runSlotOverride: PV; var comboDates: Set<String>; var combinedCount: Int; var droppedCount: Int
    }

    // MARK: tier
    func runs() -> [PV] { allSessions().filter { $0["type"] == "run" && $0["distanceKm"].n0 > 0 } }
    func weekRunKm(_ dates: [String]) -> Double {
        allSessions().reduce(0) { $0 + ($1["type"] == "run" && dates.contains($1["date"].text) ? $1["distanceKm"].n0 : 0) }
    }
    func shiftWeekBack(_ dates: [String], _ w: Int) -> [String] { dates.map { shift($0, -7 * w) } }
    func applyRunTierCeiling(_ tier: String?, _ ceiling: PV?) -> String? {
        guard let tier, let ceiling else { return tier }
        let R = c("RUN_TIER_RANK")
        var rank = R[tier].truthy ? R[tier].number : 1
        if ceiling["tierCap"].truthy { rank = min(rank, R[ceiling["tierCap"].text].number) }
        if ceiling["tierDrop"].truthy { rank = max(1, rank - ceiling["tierDrop"].number) }
        return c("RUN_TIER_BY_RANK")[JS.str(rank)].str ?? "base"
    }
    func suggestRunTier() -> String? {
        let rs = runs()
        if let sp = sget("settings:runStartingPoint"), sp.truthy, let tier = runTierFromSelfReport(sp["longestKm"], sp["perWeek"]) {
            let ceilingNow = runningCapacityCeiling()
            var stated = tier
            if stated == "beginner" && runProgressionLevel().graduated { stated = "consolidation" }
            if stated != "beginner" && !rs.isEmpty {
                let lastR = rs.map { $0["date"].text }.sorted().last!
                if Double(Day.between(lastR, today)) <= 21 {
                    var sumS = 0.0, full = 0
                    for w in 1...4 { let k = weekRunKm(shiftWeekBack(weekDates(), w)); if k > 0 { sumS += k; full += 1 } }
                    if full == 4 {
                        let avg = sumS / 4, T = L["RUN_PLAN_TEMPLATES"]
                        let vt = avg >= T["advanced"]["minKm"].number ? "advanced" : avg >= T["intermediate"]["minKm"].number ? "intermediate" : avg >= T["base"]["minKm"].number ? "base" : "consolidation"
                        if c("RUN_TIER_RANK")[vt].number > c("RUN_TIER_RANK")[stated].number { stated = vt }
                    }
                }
            }
            return applyRunTierCeiling(stated, ceilingNow)
        }
        if rs.isEmpty { return "beginner" }
        let dates = rs.map { $0["date"].text }.sorted()
        let sinceLast = Double(Day.between(dates.last!, today))
        if sinceLast > 21 { return applyRunTierCeiling("consolidation", runningCapacityCeiling()) }
        if allSessions().count < 2 { return "base" }
        let thisWeek = weekDates()
        var sum = 0.0, weeks = 0
        for w in 1...4 {
            let ds = shiftWeekBack(thisWeek, w)
            if ds[6] < dates[0] { continue }
            sum += weekRunKm(ds); weeks += 1
        }
        if sum <= 0 { weeks = 0 }
        let T = L["RUN_PLAN_TEMPLATES"]
        var volumeTier: String? = nil
        if weeks > 0 {
            let avg = sum / Double(weeks)
            volumeTier = avg >= T["advanced"]["minKm"].number ? "advanced" : avg >= T["intermediate"]["minKm"].number ? "intermediate" : avg >= T["base"]["minKm"].number ? "base" : "consolidation"
        }
        var goalTier: String? = nil
        if let g = currentGoals()?["list"].arr.first(where: { $0["type"] == "running" && !$0["isMaintenance"].truthy }), g["targetDistance"].truthy {
            let td = g["targetDistance"].number
            goalTier = td >= 21 ? "advanced" : td >= 10 ? "intermediate" : "base"
        }
        let ceiling = runningCapacityCeiling()
        guard let vt = volumeTier else { return applyRunTierCeiling(goalTier, ceiling) }
        guard let gt = goalTier else { return applyRunTierCeiling(vt, ceiling) }
        let R = c("RUN_TIER_RANK")
        return applyRunTierCeiling(R[gt].number <= R[vt].number ? gt : vt, ceiling)
    }
    /// getRunningCapacityCeiling: the return-to-run restart first, then the worst injury on a running area.
    func runningCapacityCeiling() -> PV? {
        let byArea = matchInjuryToArea(activeInjuries())
        var worst: PV? = nil
        for area in c("RUNNING_INJURY_AREAS").strs {
            if let inj = byArea[area], worst == nil || inj["currentSeverity"].number > worst!["currentSeverity"].number { worst = inj.with(["area": .str(area)]) }
        }
        if returnToRunRestart() {
            return ["tierCap": "base", "qualityCap": 0, "dropLong": true, "reason": "Return-to-run restart — easy running only while rebuilding from zero"]
        }
        guard let w = worst else { return nil }
        let sev = w["currentSeverity"].number
        let sevS = String(format: "%.1f", sev)
        if sev >= c("REC_THRESH")["injurySevereBlock"].number {
            // A worse injury never runs more than a milder one: a tier down as well, and fewer kilometres.
            if !webRules { return ["tierCap": "base", "tierDrop": 1, "kmKeep": 0.6, "qualityCap": 0, "dropLong": true, "reason": .str("\(w["part"].text) at severity \(sevS) — easy running only, no quality or long work")] }
            return ["tierCap": "base", "qualityCap": 0, "dropLong": true, "reason": .str("\(w["part"].text) at severity \(sevS) — easy running only, no quality or long work")]
        }
        if sev >= c("REC_THRESH")["injurySeverityFlag"].number {
            if !webRules { return ["tierDrop": 1, "kmKeep": 0.8, "qualityCap": 0, "dropLong": false, "reason": .str("\(w["part"].text) at severity \(sevS) — quality sessions dropped, volume scaled back a tier")] }
            return ["tierDrop": 1, "qualityCap": 0, "dropLong": false, "reason": .str("\(w["part"].text) at severity \(sevS) — quality sessions dropped, volume scaled back a tier")]
        }
        return nil
    }
    /// checkReturnToRunRule() gives mode 'restart'.
    func returnToRunRestart() -> Bool {
        let rs = allSessions().filter { $0["type"] == "run" && $0["distanceKm"].truthy }.planSorted { utcMs($0["date"].text) - utcMs($1["date"].text) }
        guard let recent = rs.last else { return false }
        let prior = rs.dropLast().filter { let d = Double(Day.between($0["date"].text, recent["date"].text)); return d > 0 && d <= 35 }
        if prior.isEmpty {
            let anyRecent = allSessions().contains { let d = Double(Day.between($0["date"].text, recent["date"].text)); return d > 0 && d <= 35 }
            if anyRecent { return false }
            if Double(Day.between(recent["date"].text, today)) > cn("LONGEST_RUN_FLAG_WINDOW_DAYS_FRESH") { return false }
            if recent["distanceKm"].number > 1.2 { return true }
        }
        return false
    }
    /// The tier as a mutable record, with the frequency, goal-rank and block-type rules applied.
    func runTier(_ tierKey: String, _ maxSessions: Int?, _ blockType: String?) -> (tier: PV, rotation: [String], goalNote: String?) {
        var tier = L["RUN_PLAN_TEMPLATES"][tierKey]
        if let m = maxSessions { tier["runsPerWeek"] = PV(min(tier["runsPerWeek"].number, Double(m))) }
        if !tier["walkRun"].truthy {
            var weeks = 0
            if tierKey == "base" {
                let from = shift(today, -56)
                weeks = Set(allSessions().filter { $0["type"] == "run" && $0["date"].text >= from && $0["date"].text < today && $0["distanceKm"].n0 > 0 }.map { weekStartFor($0["date"].text) }).count
            }
            let rpw = tier["runsPerWeek"].number
            var q = 0.0
            if tierKey == "beginner" || tierKey == "consolidation" { q = 0 }
            else if tierKey == "base" { q = rpw >= 3 && Double(weeks) >= cn("RUN_BASE_QUALITY_AFTER_WEEKS") ? 1 : 0 }
            else if let row = c("RUN_QUALITY_BY_RUNS").arr.first(where: { rpw >= $0[0].number }) { q = row[1].number }
            tier["qualityCount"] = PV(q)
            if tierKey == "base" { tier["easyQualityOnly"] = true }
        }
        var note: String? = nil
        let list = currentGoals()?["list"].arr ?? []
        if let idx = list.firstIndex(where: { $0["type"] == "running" }) {
            let outranking = list.prefix(idx).filter { !$0["isMaintenance"].truthy }.count
            let demote = min(JS.int(cn("RUN_QUALITY_DEMOTE_MAX")), outranking + (list[idx]["isMaintenance"].truthy ? 1 : 0))
            if demote > 0 && tier["qualityCount"].number > 0 {
                tier["qualityCount"] = PV(max(0, tier["qualityCount"].number - Double(demote)))
                var why: [String] = []
                if outranking > 0 { why.append("\(outranking) higher-priority goal\(outranking > 1 ? "s" : "") ahead of it") }
                if list[idx]["isMaintenance"].truthy { why.append("running flagged maintenance") }
                note = "Fewer quality sessions — \(why.joined(separator: ", "))"
            }
        }
        if tier["runsPerWeek"].number <= 1 && (tier["longCount"].number > 0 || tier["qualityCount"].number > 0) {
            tier["longCount"] = 0; tier["qualityCount"] = 0
            note = "Kept easy — one run in the week has no weekly volume for a long or quality session to sit inside"
        }
        if !webRules, planningEasy { tier["qualityCount"] = 0 }
        var rotation = c("RUN_QUALITY_ROTATION").strs
        let run = blockType.map { c("BLOCK_TYPES")[$0]["run"] } ?? .undef
        if run == "base" { tier["qualityCount"] = PV(min(tier["qualityCount"].number, 1)); rotation = ["tempo"] }
        else if run == "sharpen" { rotation = ["interval", "fartlek", "tempo"] }
        if tier["easyQualityOnly"].truthy { rotation = rotation.filter { $0 == "tempo" || $0 == "fartlek" } }
        if let ceiling = runningCapacityCeiling() {
            if !ceiling["qualityCap"].isNullish { tier["qualityCount"] = PV(min(tier["qualityCount"].number, ceiling["qualityCap"].number)) }
            if ceiling["dropLong"].truthy { tier["longCount"] = 0 }
            note = ceiling["reason"].str
        }
        return (tier, rotation, note)
    }
    func buildRunSlots(_ tierKey: String, _ n: Int, _ blockType: String?) -> (slots: [PV], goalNote: String?) {
        let t = runTier(tierKey, n, blockType)
        var slots: [PV] = []
        if t.tier["longCount"].number > 0 { slots.append(["kind": "run", "runType": "long", "stressType": "long_run"]) }
        for q in 0..<JS.int(t.tier["qualityCount"].number) { slots.append(["kind": "run", "runType": .str(t.rotation[q % t.rotation.count]), "stressType": "quality_run"]) }
        let easy = JS.int(t.tier["runsPerWeek"].number) - slots.count
        if easy > 0 { for _ in 0..<easy { slots.append(["kind": "run", "runType": "easy", "stressType": "easy_run"]) } }
        return (slots, t.goalNote)
    }

    // MARK: placing lifts and runs together
    func conflictScore(_ a: PV, _ b: PV, _ wa: PV, _ wb: PV) -> Double {
        let O = c("SESSION_OVERLAP"), W = c("SESSION_STRESS_WEIGHT")
        let ab = O["\(a.text)|\(b.text)"], ba = O["\(b.text)|\(a.text)"]
        let overlap = !ab.isNullish ? ab.number : (!ba.isNullish ? ba.number : 0.4)
        let x = !wa.isNullish ? wa.number : (W[a.text].truthy ? W[a.text].number : 1)
        let y = !wb.isNullish ? wb.number : (W[b.text].truthy ? W[b.text].number : 1)
        return x * y * overlap
    }
    func assignSlotsWithAdjacency(_ dates: [String], _ strengthSlots: [PV], _ runSlots: [PV], _ allowCombine: Bool) -> SlotPlacement {
        struct Slot { var v: PV; var orig: Int; var combined: Int? }
        var all: [Slot] = strengthSlots.enumerated().map { Slot(v: $0.element, orig: $0.offset) } + runSlots.enumerated().map { Slot(v: $0.element, orig: $0.offset) }
        let total = all.count
        let restTarget: Int = {
            if dates.count < 3 { return 0 }
            return Double(total) / Double(dates.count) >= 0.9 ? min(2, dates.count - 1) : 1
        }()
        func score(_ i: Int, _ j: Int) -> Double { conflictScore(all[i].v["stressType"], all[j].v["stressType"], all[i].v["stressWeight"], all[j].v["stressWeight"]) }
        var pairs = 0
        while allowCombine && dates.count - restTarget < all.count - pairs && pairs < 2 {
            var best: (Int, Int)? = nil, bestScore = Double.infinity
            for a in all.indices { for b in (a + 1)..<max(a + 1, all.count) {
                if all[a].combined != nil || all[b].combined != nil { continue }
                if all[a].v["kind"] == all[b].v["kind"] { continue }
                let runOf = all[a].v["kind"] == "run" ? all[a].v : all[b].v
                if runOf["runType"] != "easy" { continue }
                let s = score(a, b)
                if s < bestScore { bestScore = s; best = (a, b) }
            } }
            guard let bp = best, score(bp.0, bp.1) <= 1.0 else { break }
            all[bp.0].combined = bp.1; all[bp.1].combined = bp.0
            pairs += 1
        }
        var units: [[Int]] = []
        var seen = Set<Int>()
        for i in all.indices where !seen.contains(i) {
            if let j = all[i].combined { units.append([i, j]); seen.insert(i); seen.insert(j) } else { units.append([i]); seen.insert(i) }
        }
        let targetCount = min(units.count, dates.count)
        var used: [Int] = []
        for k in 0..<targetCount {
            let v = JS.int(jsRoundD(Double(k * (dates.count - 1)) / Double(max(1, targetCount - 1))))
            if !used.contains(v) { used.append(v) }
        }
        while used.count < targetCount && used.count < dates.count {
            for i in dates.indices where !used.contains(i) { used.append(i); break }
        }
        used.sort()
        let W = c("SESSION_STRESS_WEIGHT")
        func unitStress(_ u: [Int]) -> Double { u.map { W[all[$0].v["stressType"].text].truthy ? W[all[$0].v["stressType"].text].number : 1 }.max()! }
        func unitKind(_ u: [Int]) -> String { u.contains { all[$0].v["kind"] == "run" } ? "run" : "strength" }
        var tierKeys: [Double] = [], tiers: [Double: [[Int]]] = [:]
        for u in units { let w = unitStress(u); if tiers[w] == nil { tierKeys.append(w) }; tiers[w, default: []].append(u) }
        var ranked: [[Int]] = []
        for w in tierKeys.sorted(by: >) {
            var kinds: [String] = [], byKind: [String: [[Int]]] = [:]
            for u in tiers[w]! { let k = unitKind(u); if byKind[k] == nil { kinds.append(k) }; byKind[k, default: []].append(u) }
            var i = 0
            while kinds.contains(where: { !byKind[$0]!.isEmpty }) {
                let k = kinds[i % kinds.count]
                if !byKind[k]!.isEmpty { ranked.append(byKind[k]!.removeFirst()) }
                i += 1
            }
        }
        units = ranked
        let dropped = max(0, units.count - used.count)
        let placedUnits = Array(units.prefix(used.count))
        let penalty = 2.0
        func worstOverlap(_ x: [Int], _ y: [Int]) -> Double {
            var w = 0.0
            for a in x { for b in y { w = max(w, score(a, b)) } }
            return w
        }
        func adjacentCost(_ x: [Int], _ y: [Int]) -> Double { worstOverlap(x, y) + (unitKind(x) == unitKind(y) ? penalty : 0) }
        let dayNo = dates.map { JS.int(jsRoundD(localMs($0) / 864e5)) }
        func calAdj(_ i: Int?, _ j: Int?) -> Bool { guard let i, let j else { return false }; return abs(dayNo[i] - dayNo[j]) == 1 }
        var ordered: [[Int]] = []
        var pool = placedUnits
        if !pool.isEmpty { ordered.append(pool.removeFirst()) }
        while !pool.isEmpty {
            let prev = ordered.last!
            let prevIdx: Int? = ordered.count - 1 < used.count ? used[ordered.count - 1] : nil
            let nextIdx: Int? = ordered.count < used.count ? used[ordered.count] : nil
            let lands = calAdj(prevIdx, nextIdx)
            var bestI = 0, bestS = Double.infinity
            for c in pool.indices {
                var w = worstOverlap(prev, pool[c])
                if lands && unitKind(pool[c]) == unitKind(prev) { w += penalty }
                if w < bestS { bestS = w; bestI = c }
            }
            ordered.append(pool.remove(at: bestI))
        }
        var placement: [(dateIdx: Int, unit: [Int])] = ordered.enumerated().map { (used[$0.offset], $0.element) }
        func cost() -> Double {
            var t = 0.0
            for a in placement.indices { for b in (a + 1)..<max(a + 1, placement.count) where calAdj(placement[a].dateIdx, placement[b].dateIdx) { t += adjacentCost(placement[a].unit, placement[b].unit) } }
            return t
        }
        var swapped = true, iterations = 0
        var cur = cost()
        while swapped && iterations < 24 {
            swapped = false; iterations += 1
            var a = 0
            while a < placement.count && !swapped {
                for b in (a + 1)..<max(a + 1, placement.count) {
                    var d = placement[a].dateIdx; placement[a].dateIdx = placement[b].dateIdx; placement[b].dateIdx = d
                    let after = cost()
                    if after < cur - 1e-9 { cur = after; swapped = true; break }
                    d = placement[a].dateIdx; placement[a].dateIdx = placement[b].dateIdx; placement[b].dateIdx = d
                }
                a += 1
            }
        }
        var sDates = [Int: String](), sTags = [Int: String](), rDates = [Int: String]()
        var bySlot: PV = [:], override: PV = [:]
        var combo = Set<String>()
        for p in placement {
            let date = dates[p.dateIdx]
            if p.unit.count > 1 { combo.insert(date) }
            for i in p.unit {
                let s = all[i]
                if s.v["kind"] == "strength" { sDates[s.orig] = date; sTags[s.orig] = s.v["tag"].text }
                else { rDates[s.orig] = date; bySlot[date] = s.v["runType"]; if p.unit.count > 1 { override[date] = "pm" } }
            }
        }
        let kept = sDates.keys.sorted()
        return SlotPlacement(strengthDates: kept.map { sDates[$0]! }, strengthDateTags: kept.map { sTags[$0]! }, runDates: rDates.keys.sorted().map { rDates[$0]! },
                             runSlotByDate: bySlot, runSlotOverride: override, comboDates: combo, combinedCount: pairs, droppedCount: dropped)
    }

    // MARK: the runs
    func runStartLevelFromSelfReport(_ longestKm: PV) -> Int {
        if longestKm.isNullish || longestKm.number < 1 { return 0 }
        if longestKm.number < 2 { return 3 }
        return 0
    }
    func runTierFromSelfReport(_ longestKm: PV, _ perWeek: PV) -> String? {
        if longestKm.isNullish { return nil }
        let l = longestKm.number, p = perWeek.number
        if l < 2 { return "beginner" }
        if l < 5 { return "consolidation" }
        if l >= 10 && p >= 5 { return "intermediate" }
        if l >= 18 { return perWeek == PV(0) ? "base" : "intermediate" }
        return perWeek == PV(0) ? "consolidation" : "base"
    }
    func runProgressionLevel() -> (level: Int, label: String, detail: PV, levelCount: Int, graduated: Bool) {
        let tree = L["PROGRESSION_TREES"]["run"]["c25k"]
        let top = tree["levels"].count - 1
        var start: (date: String, startLevel: Int)
        if let v = sget("settings:runProgressionStart") { start = (v["date"].text, JS.int(v["startLevel"].n0)) }
        else {
            var date = today, startLevel = 0
            if let v = sget("settings:runStartingPoint"), v.truthy {
                if v["date"].truthy { date = v["date"].text }
                startLevel = runStartLevelFromSelfReport(v["longestKm"])
            }
            start = (date, startLevel)
            sset("settings:runProgressionStart", ["date": .str(date), "startLevel": PV(startLevel)])
        }
        let completed = allSessions().filter { $0["type"] == "run" && $0["date"].truthy && $0["date"].text >= start.date }.count
        let startLevel = min(top, start.startLevel)
        let level = min(top, startLevel + JS.int((Double(completed) / cn("RUN_SESSIONS_PER_LEVEL")).rounded(.down)))
        let levelsToClear = tree["levels"].count - startLevel
        return (level, tree["levels"][level].text, tree["levelDetails"][level], tree["levels"].count,
                level >= top && Double(completed) >= Double(levelsToClear) * cn("RUN_SESSIONS_PER_LEVEL"))
    }
    func parseRunLevel(_ text: String) -> PV? {
        func groups(_ p: String) -> [String]? {
            let re = PlanRX.get(p, false)
            guard let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
        if let g = groups("Run (\\d+)min continuous") { return ["continuous": true, "runMin": PV(Double(g[1])!)] }
        if let g = groups("Run (\\d+)(s|min) / walk (\\d+)(s|min) x(\\d+)") {
            let rs = Double(g[1])! * (g[2] == "min" ? 60 : 1), ws = Double(g[3])! * (g[4] == "min" ? 60 : 1)
            return ["continuous": false, "runIntervalSec": PV(rs), "walkIntervalSec": PV(ws), "intervalReps": PV(Double(g[5])!)]
        }
        let re = PlanRX.get("(run|walk) (\\d+)(s|min)", true)
        let seq: [PV] = re.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { m in
            let s = { (i: Int) in String(text[Range(m.range(at: i), in: text)!]) }
            return ["kind": .str(s(1).lowercased()), "seconds": PV(Double(s(2))! * (s(3) == "min" ? 60 : 1))]
        }
        if !seq.isEmpty { return ["continuous": false, "sequence": .arr(seq), "totalSeconds": PV(seq.reduce(0) { $0 + $1["seconds"].number })] }
        return nil
    }
    func generateRunPlan(_ tierKey: String, _ maxSessions: Int, _ forcedDates: [String], _ runSlotByDate: PV, _ runSlotOverride: PV, _ blockType: String?) -> (placed: Int, goalNote: String?) {
        refreshMobilityQualityTally()
        let multi = setup()?["multiSessionOk"].truthy ?? false
        var companionGoals = getOrCreateAutoMobilityGoal()
        for k in companionGoals.indices { companionGoals[k]["_testReady"] = .bool(isTestReady(companionGoals[k])) }
        let needed = getMobilityDomainsNeedingWork(companionGoals.map { $0["skill"].text })
        let loadedROM = recentLoadedROMCoverage()
        var ledger = loadWeekStretchLedger(weekDatesFrom(forcedDates.first ?? today), includePlanned: true)
        var goalNote: String? = nil
        var toPlace: [(date: String, runType: String)]
        if runSlotByDate.isObj {
            toPlace = forcedDates.map { ($0, runSlotByDate[$0].truthy ? runSlotByDate[$0].text : "easy") }
        } else {
            let t = runTier(tierKey, maxSessions, blockType)
            goalNote = t.goalNote
            if forcedDates.isEmpty { return (0, goalNote) }
            let runCount = min(JS.int(t.tier["runsPerWeek"].number), forcedDates.count)
            var chosen: [Int] = []
            for k in 0..<runCount { let i = JS.int(jsRoundD(Double(k * (forcedDates.count - 1)) / Double(max(1, runCount - 1)))); if !chosen.contains(i) { chosen.append(i) } }
            var i = 0
            while i < forcedDates.count && chosen.count < runCount { if !chosen.contains(i) { chosen.append(i) }; i += 1 }
            chosen.sort()
            let runDates = chosen.map { forcedDates[$0] }
            toPlace = []
            var usedDates = Set<String>()
            if t.tier["longCount"].number > 0 && runDates.count >= 2 {
                var longDate = runDates.last!, best = Double.infinity
                for d in runDates.reversed() { let c = longRunCost(d); if c < best { best = c; longDate = d } }
                toPlace.append((longDate, "long")); usedDates.insert(longDate)
            }
            var qualityPlaced = 0
            let QR = c("RUN_QUALITY_ROTATION").strs
            for d in runDates {
                if usedDates.contains(d) || Double(qualityPlaced) >= t.tier["qualityCount"].number { continue }
                let hard = toPlace.filter { $0.runType == "long" || QR.contains($0.runType) }.map { $0.date }
                if hard.contains(where: { abs(Double(Day.between($0, d))) < 2 }) { continue }
                toPlace.append((d, t.rotation[qualityPlaced % t.rotation.count])); usedDates.insert(d); qualityPlaced += 1
            }
            for d in runDates where !usedDates.contains(d) { toPlace.append((d, "easy")); usedDates.insert(d) }
            toPlace = toPlace.planSorted { $0.date < $1.date ? -1 : ($0.date > $1.date ? 1 : 0) }
        }
        var sessionLength = 45.0
        if let s = setup() { let v = parseIntJS(s["sessionLength"]); sessionLength = v.isNaN || v == 0 ? 45 : v }
        let tpl = L["RUN_PLAN_TEMPLATES"][tierKey]
        let ownPace = personalPaceByType()
        let personalPace = fullRunPaces(ownPace)
        var budgetKm: [Int: Double] = [:]
        let weekLength = sessionLength
        func due(_ idx: Int) -> Bool { lengthOn(toPlace[idx].date, weekLength) >= 75 || idx % 2 == 0 }
        var companionCount = 0
        var covered: [String: Bool] = [:]
        func placeCompanion(_ idx: Int) {
            let item = toPlace[idx]
            let sessionLength = lengthOn(item.date, weekLength)
            if !multi || !due(idx) || sexists("weekplan:\(item.date):pm") { return }
            let runDomains = ["ankles", "calves", "knees", "hips", "hamstrings", "adductors"]
            var goals = companionGoals.filter { domainsForMobilitySkill($0["skill"].text).contains { runDomains.contains($0) } }
            let seq = companionCount; companionCount += 1
            let hard = ["interval", "tempo", "race", "long", "sprint", "hills", "fartlek"].contains(item.runType)
            var a = MobilityArgs()
            a.neededDomains = needed.filter { runDomains.contains($0["domain"].text) }; a.loadedROMCoverage = loadedROM
            a.sessionType = "normal"; a.dayIdx = seq; a.budget = min(sessionLength, cn("MOBILITY_SESSION_TIME_CAP")); a.integrateIndex = seq
            a.domainFilter = runDomains; a.coveredSoFar = covered; a.bodyweightOnly = equipmentPrefs(on: item.date).bodyweightMobility
            a.blocksThisWeek = toPlace.indices.filter(due).count; a.noEccentric = hard; a.oneSkill = !webRules
            let built = buildMobilitySession(a, ledger: &ledger, goals: &goals)
            for g in goals { if let j = companionGoals.firstIndex(where: { $0["skill"] == g["skill"] }) { companionGoals[j]["_testReady"] = g["_testReady"] } }
            if built.stretches.isEmpty { return }
            for s in built.stretches where s["domain"].truthy { covered[s["domain"].text] = true }
            sset("weekplan:\(item.date):pm", ["type": "mobility", "details": ["stretches": .arr(built.stretches), "notes": .str("Post-run mobility — targeting the lower-body tissue the run just loaded" + built.trimNote)]])
            saveStretchLedgerFor(item.date, spentByArea(built.stretches))
        }
        for idx in toPlace.indices {
            let item = toPlace[idx]
            let sessionLength = lengthOn(item.date, weekLength)
            let slot = runSlotOverride[item.date].truthy ? runSlotOverride[item.date].text : "am"
            if !tpl["walkRun"].truthy {
                var distanceKm: Double? = nil
                var note = "Auto-generated starting point — adjust freely"
                let R = c("WORKOUT_TIME_ESTIMATE")["running"]
                if item.runType == "long" {
                    if let lr = longRunDistanceFor(tierKey) {
                        distanceKm = lr.km
                        let share = JS.str(jsRoundD(cn("LONG_RUN_WEEKLY_SHARE") * 100)), wk = JS.str(jsRoundD(lr.weeklyKm))
                        note = lr.fromOwn ? "Auto-generated — \(share)% of the \(wk)km week you have been running, adjust freely"
                            : "Auto-generated — \(share)% of a \(wk)km week at \(tierKey) level, adjust freely"
                    }
                } else if item.runType != "race" {
                    let using = ownPace[item.runType] != nil
                    let pace = personalPace[item.runType].truthy ? personalPace[item.runType].number : (R["defaultPaceMinPerKm"][item.runType].truthy ? R["defaultPaceMinPerKm"][item.runType].number : R["defaultPaceMinPerKm"]["easy"].number)
                    let buffer = TimeEstimate.runPrepMin(item.runType) + R["intervalRecoveryBufferMin"][item.runType].n0
                    let tb = max(2, jsRoundD((sessionLength - buffer) / pace * 10) / 10)
                    let tierCap: Double? = tpl.truthy ? jsRoundD(tpl["minKm"].number / tpl["runsPerWeek"].number * 10) / 10 : nil
                    let capped = tierCap != nil && tierCap! < tb
                    distanceKm = capped ? tierCap! : tb
                    budgetKm[idx] = tb
                    let len = JS.str(sessionLength)
                    note = capped ? "Auto-generated — capped to a conservative \(tierKey)-level starting distance rather than your full \(len)min session length budget, adjust freely"
                        : using ? "Auto-generated — distance estimated from your own logged \(item.runType) pace to fit your \(len)min session length, adjust freely"
                        : "Auto-generated — distance estimated to fit your \(len)min session length, adjust freely"
                }
                if let d = distanceKm, d != 0, isDeloadWeek(item.date) { distanceKm = jsRoundD(d * (1 - cn("DELOAD_CUT")) * 10) / 10 }
                let comboNote = slot == "pm" ? " Second session today — the lift comes first. Leave \(JS.str(cn("RUN_COMBO_GAP_HOURS"))) hours between them." : ""
                let W = c("RUN_WARMUP_BY_TYPE")
                let target: PV = item.runType != "race" ? PV(personalPace[item.runType].truthy ? personalPace[item.runType].number : (R["defaultPaceMinPerKm"][item.runType].truthy ? R["defaultPaceMinPerKm"][item.runType].number : R["defaultPaceMinPerKm"]["easy"].number)) : .null
                sset("weekplan:\(item.date):\(slot)", ["type": "run", "details": ["runType": .str(item.runType), "distanceKm": distanceKm.map { PV($0) } ?? .null,
                    "warmup": W[item.runType].truthy ? W[item.runType] : W["easy"], "targetPace": target, "notes": .str(note + comboNote)]])
                placeCompanion(idx)
                continue
            }
            let prog = runProgressionLevel()
            let p = parseRunLevel(prog.label) ?? ["continuous": false, "runIntervalSec": 60, "walkIntervalSec": 90, "intervalReps": 8]
            func secTxt(_ s: Double) -> String { s >= 60 && s.truncatingRemainder(dividingBy: 60) == 0 ? "\(JS.str(s / 60))min" : "\(JS.str(s))s" }
            var totalMin: Double, body: String
            if p["continuous"].truthy { totalMin = p["runMin"].number + 10; body = "run \(JS.str(p["runMin"].number)) min continuous" }
            else if p["sequence"].truthy {
                totalMin = jsRoundD(p["totalSeconds"].number / 60) + 10
                body = p["sequence"].arr.map { "\($0["kind"].text) \(secTxt($0["seconds"].number))" }.joined(separator: " / ")
            } else {
                totalMin = jsRoundD(p["intervalReps"].number * (p["runIntervalSec"].number + p["walkIntervalSec"].number) / 60) + 10
                body = "run \(secTxt(p["runIntervalSec"].number)) / walk \(secTxt(p["walkIntervalSec"].number)) x\(JS.str(p["intervalReps"].number))"
            }
            let crit = prog.detail.truthy ? prog.detail["advancementCriteria"].text : ""
            sset("weekplan:\(item.date):\(slot)", ["type": "run", "details": [
                "runType": .str(item.runType), "distanceKm": .null, "targetPace": .null, "walkRun": true, "runLevel": PV(prog.level), "runLevelLabel": .str(prog.label),
                "runIntervalSec": p["runIntervalSec"].truthy ? p["runIntervalSec"] : .null, "walkIntervalSec": p["walkIntervalSec"].truthy ? p["walkIntervalSec"] : .null,
                "intervalReps": p["intervalReps"].truthy ? p["intervalReps"] : .null, "durationMin": PV(totalMin), "sessionBody": .str(body),
                "notes": .str("Level \(prog.level + 1)/\(prog.levelCount) — 5 min walk to warm up · \(body) · 5 min walk to cool down (~\(JS.str(totalMin)) min). \(crit)")]])
            placeCompanion(idx)
        }
        var raceAdded = false
        if !tpl["walkRun"].truthy && !toPlace.isEmpty { raceAdded = shapeRunWeek(tierKey, tpl, &toPlace, runSlotOverride, personalPace, sessionLength, budgetKm) }
        return (toPlace.count + (raceAdded ? 1 : 0), goalNote)
    }
}

// MARK: paces, volume and the runner's lift
extension Plan.Planner {
    func medianOf(_ a: [Double]) -> Double? {
        if a.isEmpty { return nil }
        let v = a.sorted(), m = v.count >> 1
        return v.count % 2 == 1 ? v[m] : (v[m - 1] + v[m]) / 2
    }
    func personalPaceByType() -> [String: Double] {
        var by: [String: [Double]] = [:], order: [String] = []
        for s in allSessions() {
            guard s["type"] == "run", s["distanceKm"].truthy, s["durationMin"].truthy else { continue }
            let ago = daysAgo(s["date"].text)
            if ago < 0 || ago > 90 || s["walkRun"].truthy { continue }
            let pace = s["durationMin"].number / s["distanceKm"].number
            if !(pace >= 2.5 && pace <= 15) { continue }
            let t = s["runType"].truthy ? s["runType"].text : "easy"
            if by[t] == nil { order.append(t) }
            by[t, default: []].append(pace)
        }
        var out: [String: Double] = [:]
        for t in order where !["interval", "hills", "fartlek", "sprint"].contains(t) && by[t]!.count >= 3 { out[t] = medianOf(by[t]!)! }
        return out
    }
    func bestHardEffort10kPace() -> Double? {
        let from = shift(today, -JS.int(cn("RUN_HARD_EFFORT_DAYS")))
        let rs = allSessions().filter { sn in
            guard sn["type"] == "run", !sn["walkRun"].truthy, sn["date"].text >= from, sn["date"].text <= today,
                  sn["distanceKm"].number >= 3, sn["durationMin"].number > 0 else { return false }
            let p = sn["durationMin"].number / sn["distanceKm"].number
            return p >= 2.5 && p <= 15
        }
        if rs.isEmpty { return nil }
        let paces = rs.map { $0["durationMin"].number / $0["distanceKm"].number }
        let best = paces.min()!, usual = medianOf(paces)!
        let hard = rs.filter { r in
            let pc = r["durationMin"].number / r["distanceKm"].number
            return ["race", "tempo", "interval"].contains(r["runType"].text) || (pc <= best * (1 + cn("RUN_HARD_NEAR_BEST")) && pc <= usual * (1 - cn("RUN_HARD_BELOW_USUAL")))
        }
        var out: Double? = nil
        for r in hard {
            let fromKm = r["distanceKm"].number, fromMin = r["durationMin"].number, ratio = 10 / fromKm
            let range = c("RACE_PREDICT_RANGE")
            if ratio < range[0].number || ratio > range[1].number { continue }
            let t = fromMin * pow(ratio, cn("RIEGEL_EXP"))   // 10 km is never a marathon
            if out == nil || t < out! { out = t }
        }
        return out.map { $0 / 10 }
    }
    func fullRunPaces(_ own: [String: Double]) -> PV {
        let F = c("RUN_PACE_FROM_10K")
        var p10: Double? = nil
        let fromEasy = own["easy"].map { $0 / F["easy"].number }
        if let h = bestHardEffort10kPace(), h >= 2.8, h <= 9, !(fromEasy != nil && h > fromEasy!) { p10 = h }
        if p10 == nil, let fe = fromEasy { p10 = fe }
        if p10 == nil, let run = currentGoals()?["list"].arr.first(where: { $0["type"] == "running" && $0["targetDistance"].number > 0 && $0["targetTime"].number > 0 }) {
            let p = run["targetTime"].number * pow(10 / run["targetDistance"].number, cn("RIEGEL_EXP")) / 10
            if p >= 2.8 && p <= 9 { p10 = p }
        }
        let p = p10 ?? c("WORKOUT_TIME_ESTIMATE")["running"]["defaultPaceMinPerKm"]["easy"].number / F["easy"].number
        var out: PV = [:]
        for k in F.keys { out[k] = PV(jsRoundD(p * F[k].number * 100) / 100) }
        let t = pow(60 / (p * 10), cn("RUN_TEMPO_EXPONENT"))
        let tr = c("RUN_TEMPO_RANGE")
        out["tempo"] = PV(jsRoundD(p * min(tr[1].number, max(tr[0].number, t)) * 100) / 100)
        for k in ["easy", "long"] { if let v = own[k] { out[k] = PV(v) } }
        return out
    }
    func longRunCost(_ date: String) -> Double {
        let prev = dayLoadOn(shift(date, -1)), next = dayLoadOn(shift(date, 1))
        return (prev.lowerHeavy ? cn("LONGRUN_COST_LEGS_BEFORE") : 0) + (next.lowerHeavy ? cn("LONGRUN_COST_LEGS_AFTER") : 0)
            + ((prev.sport || next.sport) ? cn("LONGRUN_COST_SPORT_NEXT") : 0) + ((prev.quality || next.quality) ? cn("LONGRUN_COST_QUALITY_NEXT") : 0)
    }
    func recentWeeklyRunKm() -> Double? {
        var sum = 0.0, weeks = 0
        for w in 1...4 { let k = weekRunKm(shiftWeekBack(weekDates(), w)); if k > 0 { sum += k; weeks += 1 } }
        return weeks > 0 ? sum / Double(weeks) : nil
    }
    /// The week the next one grows from: the last two normal weeks run, easy, race and part-missed
    /// ones left out (an average with those in it shrank week by week when each week is made on its
    /// own), and whether last week was run, so that this one may be a step up.
    func normalWeeklyRunKm() -> (km: Double, grow: Bool)? {
        let ws = weekDates()
        var all: [(km: Double, back: Int)] = []
        for w in 1...6 {
            let d = shiftWeekBack(ws, w), k = weekRunKm(d)
            guard k > 0, let m = d.first, !isDeloadWeek(m) else { continue }
            if allSessions().contains(where: { $0["type"] == "run" && $0["runType"] == "race" && d.contains($0["date"].text) }) { continue }
            all.append((k, w))
        }
        guard let best = all.filter({ $0.back <= 4 }).map(\.km).max() else { return nil }
        let normal = all.filter { $0.km >= best * 0.75 }.prefix(2)
        guard !normal.isEmpty else { return nil }
        return (normal.reduce(0) { $0 + $1.km } / Double(normal.count), weekRunKm(shiftWeekBack(ws, 1)) > 0)
    }
    func longRunDistanceFor(_ tierKey: String) -> (km: Double, weeklyKm: Double, fromOwn: Bool)? {
        let tpl = L["RUN_PLAN_TEMPLATES"][tierKey]
        var weekly = tpl.truthy ? tpl["minKm"].number : 0, fromOwn = false
        if let r = recentWeeklyRunKm(), r > weekly { weekly = r; fromOwn = true }
        if tpl.truthy && tpl["maxKm"].truthy { weekly = min(weekly, tpl["maxKm"].number) }
        if !(weekly > 0) { return nil }
        return (jsRoundD(weekly * cn("LONG_RUN_WEEKLY_SHARE") * 10) / 10, weekly, fromOwn)
    }
    func buildRunReps(_ runType: String, _ weekKm: Double, _ paces: PV, _ sessionMin: Double) -> PV? {
        let P = c("RUN_REP_PLANS")[runType]
        guard P.truthy else { return nil }
        let on = paces[runType].number, easy = paces["easy"].number
        if !(on > 0) || !(easy > 0) { return nil }
        let jog = easy * cn("RUN_JOG_PACE_FACTOR")
        let onSec = P["onSec"].number, offSec = P["offSec"].number
        var n = max(P["min"].number, min(P["max"].number, jsRoundD(P["share"].number * weekKm / ((onSec / 60) / on))))
        var warm = cn("RUN_WARM_KM"), cool = cn("RUN_COOL_KM")
        func mins() -> Double { (warm + cool) * easy + n * (onSec + offSec) / 60 }
        if sessionMin > 0 {
            while n > P["floor"].number && mins() > sessionMin { n -= 1 }
            if mins() > sessionMin { warm = c("RUN_WARMCOOL_SHORT_KM")[0].number; cool = c("RUN_WARMCOOL_SHORT_KM")[1].number }
        }
        let km = warm + cool + n * (onSec / 60) / on + n * (offSec / 60) / jog
        return ["kind": .str(runType), "n": PV(n), "onSec": PV(onSec), "offSec": PV(offSec), "onPace": runType == "hills" ? .null : PV(on),
                "easyPace": PV(easy), "warmKm": PV(warm), "coolKm": PV(cool), "km": PV(jsRoundD(km * 10) / 10), "estMin": PV(jsRoundD(mins()))]
    }
    /// The week's volume, the quality runs' reps and the long run's length, once the runs are placed.
    /// runRaceWeekFactor(raceKm, wk): the taper (wk >= 0, weeks to race week) or the easy weeks after it (wk < 0).
    func runRaceWeekFactor(_ raceKm: Double, _ wk: Int?) -> (f: Double, why: String, taper: Bool, recovery: Bool)? {
        guard raceKm > 0, let wk else { return nil }
        if wk >= 0 {
            let kind = raceKm >= 30 ? "marathon" : raceKm >= 15 ? "half" : "short"
            let f = c("RUN_TAPER_BY_DISTANCE")[kind][wk]
            return f.isNullish ? nil : (f.number, wk == 0 ? "race week" : "taper", true, false)
        }
        let easy = raceRecoveryWeeks(raceKm)
        return -wk - 1 < easy.count ? (easy[-wk - 1], "easy after the race", false, true) : nil
    }
    /// The easy weeks after a race, each a share of the usual distance. A race that felt hard, or
    /// hurt (the answer to "How did it go?", kept on the goal), gets the last of them once more.
    func raceRecoveryWeeks(_ raceKm: Double) -> [Double] {
        var easy = c("RUN_RECOVERY_AFTER_RACE")[raceKm <= 10 ? "short" : "long"].arr.map(\.number)
        if !webRules, let last = easy.last, let g = currentGoals()?["list"].arr.first(where: { $0["type"] == "running" }),
           g["raceResult"]["date"].truthy, g["raceResult"]["date"] == g["targetDate"], ["hard", "hurt"].contains(g["raceResult"]["felt"].text) {
            easy.append(last)
        }
        return easy
    }

    // MARK: the long run's ceiling (shapeRunWeek's own, also shown on Plan as next week's safe long run)

    /// A tenth more a week.
    static let longRunGrowth = 1.10
    /// The longest run of the last 30 days, and when.
    func longestRecentRun() -> (km: Double, date: String)? {
        let from = shift(today, -30)
        var out: (km: Double, date: String)? = nil
        for sn in allSessions() where sn["type"] == "run" && sn["date"].text >= from && sn["distanceKm"].n0 > 0 {
            if out == nil || sn["distanceKm"].number > out!.km { out = (sn["distanceKm"].number, sn["date"].text) }
        }
        return out
    }
    /// What the long run grows from: that run, or with none the longest you said you run (the starting point).
    func knownLongRun(_ recent: (km: Double, date: String)?) -> Double? {
        if let r = recent, r.km != 0 { return r.km }
        if let sp = sget("settings:runStartingPoint"), sp["longestKm"].number > 0 { return sp["longestKm"].number }
        return nil
    }
    /// Weeks of growth allowed `weeksAhead` weeks on: one for each week from the longest run's own.
    /// A longest run from this week already is this week's growth (the old app counted it twice).
    func longRunWeeksGrown(_ recent: (km: Double, date: String)?, _ weeksAhead: Int) -> Int {
        if !webRules, let r = recent, r.km != 0, r.date >= weekStartFor(today), r.date <= today { return weeksAhead }
        return weeksAhead + 1
    }
    /// No long run past what the race needs.
    func longRunRaceCapKm(_ raceKm: Double) -> Double { raceKm <= 5 ? 10 : raceKm <= 10 ? 16 : raceKm <= 21.1 ? 21 : 32 }
    /// No long run past the time on your feet the race distance allows, at your long-run pace.
    func longRunTimeCapKm(_ raceKm: Double?, _ paces: PV) -> Double {
        paces["long"].number > 0 ? runLongMaxMin(raceKm) / paces["long"].number : .infinity
    }

    public struct LongRunCeiling: Equatable {
        /// The most the long run may be, to the half kilometre.
        public var km: Double
        /// The run it grows from, and whether that is one you logged (else your starting point).
        public var from: Double
        public var logged: Bool
        public var weeks: Int
        /// What holds it: "growth" (a tenth a week), "race" (the race needs no more) or "time" (minutes on your feet).
        public var held: String
        public var raceKm: Double?
        public var maxMinutes: Double
    }
    /// The long run's ceiling `weeksAhead` weeks from this one (1: next week), by the rules
    /// shapeRunWeek plans with. nil with no run to grow from.
    public func longRunCeiling(weeksAhead: Int) -> LongRunCeiling? {
        let recent = longestRecentRun()
        guard let k = knownLongRun(recent), k > 0 else { return nil }
        let runGoal = currentGoals()?["list"].arr.first(where: { $0["type"] == "running" })
        let raceKm: Double? = runGoal.flatMap { $0["targetDistance"].truthy ? $0["targetDistance"].number : nil }
        let weeks = longRunWeeksGrown(recent, weeksAhead)
        let growth = k * pow(Plan.Planner.longRunGrowth, Double(weeks))
        let race = raceKm.map(longRunRaceCapKm) ?? .infinity
        let time = longRunTimeCapKm(raceKm, fullRunPaces(personalPaceByType()))
        let most = min(growth, race, time)
        let held = most == growth ? "growth" : most == race ? "race" : "time"
        return LongRunCeiling(km: max(1, jsRoundD(most * 2) / 2), from: k, logged: (recent?.km ?? 0) != 0, weeks: weeks, held: held,
                              raceKm: raceKm, maxMinutes: runLongMaxMin(raceKm))
    }

    func runLongMaxMin(_ raceKm: Double?) -> Double {
        guard let r = raceKm, r > 0 else { return cn("RUN_LONG_MAX_MIN_DEFAULT") }
        for row in c("RUN_LONG_MAX_MIN").arr {
            let lim: Double = { if case .num(let v) = row[0] { return v }; return .infinity }()
            if r <= lim { return row[1].number }
        }
        return cn("RUN_LONG_MAX_MIN_DEFAULT")
    }
    /// A session a replan leaves: a coach's, one you moved or changed, one on a locked day.
    func keptByYou(_ b: PV) -> Bool { let d = b["details"]; return d["yours"].truthy || d["planSessionId"].truthy || d["locked"].truthy }
    /// The race is on the plan whatever else the week holds (a walk-run week, one with no run days left, one with no
    /// day left to train), nothing hard comes after it, and no leg work the day before.
    func settleRace(_ week: [String]) {
        guard let g = currentGoals()?["list"].arr.first(where: { $0["type"] == "running" }), g["targetDistance"].number > 0,
              let rd = g["targetDate"].str, rd >= today, !isDayOff(rd) else { return }
        func isRace(_ b: PV) -> Bool { b["details"]["runType"] == "race" }
        func drop(_ d: String, _ sl: String, _ b: PV) {
            sdel("weekplan:\(d):\(sl)")
            if b["type"] == "strength" { sdel("planned_session:\(d)") }
        }
        let eve = Day.shift(rd, -1)
        if week.contains(eve), eve >= today {
            let legs: Set<String> = ["quads_knees", "hamstrings", "glutes", "adductors", "calves", "hips"]
            for sl in ["am", "pm"] {
                guard var b = sget("weekplan:\(eve):\(sl)"), !keptByYou(b), b["type"] == "strength" else { continue }
                let all = b["details"]["exercises"].arr, rest = all.filter { !legs.contains($0["area"].text) }
                guard rest.count < all.count || b["details"]["metcon"].truthy else { continue }
                if rest.count < 3 || b["details"]["metcon"].truthy { drop(eve, sl, b); continue }
                b["details"]["exercises"] = .arr(rest)
                b["details"]["workoutTag"] = "upper"
                b["details"]["finisher"] = .undef
                sset("weekplan:\(eve):\(sl)", b)
                if sexists("planned_session:\(eve)") { sset("planned_session:\(eve)", ["date": .str(eve), "exercises": .arr(rest), "workoutTag": "upper"]) }
            }
        }
        guard week.contains(rd) else { return }
        for d in week where d >= rd {
            for sl in ["am", "pm"] {
                guard let b = sget("weekplan:\(d):\(sl)"), !keptByYou(b), !isRace(b), b["type"] == "run" || b["type"] == "strength" || d == rd else { continue }
                drop(d, sl, b)
            }
        }
        guard !["am", "pm"].contains(where: { sget("weekplan:\(rd):\($0)").map(isRace) ?? false }),
              !allSessions().contains(where: { $0["type"] == "run" && $0["date"].text == rd }),
              let seat = ["am", "pm"].first(where: { !sexists("weekplan:\(rd):\($0)") }) else { return }
        placeRace(rd, seat, g)
    }
    func placeRace(_ rd: String, _ seat: String, _ g: PV) {
        let km = g["targetDistance"].number, tt = g["targetTime"]
        sset("weekplan:\(rd):\(seat)", ["type": "run", "details": ["runType": "race", "race": true, "distanceKm": PV(km),
            "targetPace": tt.number > 0 ? PV(tt.number / km) : .null, "warmup": c("RUN_WARMUP_BY_TYPE")["race"], "notes": "Race day. Start steady, finish strong."]])
    }
    /// Returns whether the race itself was placed.
    @discardableResult
    func shapeRunWeek(_ tierKey: String, _ tpl: PV, _ toPlace: inout [(date: String, runType: String)], _ override: PV, _ personalPace: PV, _ sessionLength: Double, _ budgetKm: [Int: Double]) -> Bool {
        func keyOf(_ i: Int) -> String { let d = toPlace[i].date; return "weekplan:\(d):\(override[d].truthy ? override[d].text : "am")" }
        let planWeek = weekStartFor(toPlace[0].date), nowWeek = weekStartFor(today)
        let runGoal = currentGoals()?["list"].arr.first(where: { $0["type"] == "running" })
        let raceKm: Double? = runGoal.flatMap { $0["targetDistance"].truthy ? $0["targetDistance"].number : nil }
        let raceDate: String? = runGoal.flatMap { $0["targetDate"].truthy ? $0["targetDate"].text : nil }
        let wk: Int? = raceDate.map { JS.int(JS.round((localMs(weekStartFor($0)) - localMs(planWeek)) / (7 * 864e5))) }
        let rw = raceKm.flatMap { runRaceWeekFactor($0, wk) }
        var raceAdded = false
        func easyBlock(_ blk: inout PV) {
            var d = blk["details"]
            d["runType"] = "easy"
            d["targetPace"] = personalPace["easy"].truthy ? personalPace["easy"] : d["targetPace"]
            d["warmup"] = c("RUN_WARMUP_BY_TYPE")["easy"]
            d.remove("reps")
            blk["details"] = d
        }
        var active = Array(toPlace.indices)
        let QT = c("QUALITY_RUN_TYPES").strs
        if wk == 0, let rd = raceDate {
            let after = (0..<7).map { shift(planWeek, $0) }.filter { $0 > rd && $0 >= today }
            for d in after + (rd >= today ? [rd] : []) {
                for sl in ["am", "pm"] {
                    guard let bk = sget("weekplan:\(d):\(sl)") else { continue }
                    if !webRules, keptByYou(bk) { continue }
                    if bk["type"] == "run" || bk["type"] == "strength" || d == rd {
                        sdel("weekplan:\(d):\(sl)")
                        if bk["type"] == "strength" { sdel("planned_session:\(d)") }
                    }
                }
            }
            active = active.filter { toPlace[$0].date < rd }
            if rd >= today, let rk = raceKm {
                let tt = runGoal!["targetTime"]
                let seat = !webRules && sexists("weekplan:\(rd):am") ? "pm" : "am"
                if sexists("weekplan:\(rd):\(seat)") {} else { sset("weekplan:\(rd):\(seat)", ["type": "run", "details": ["runType": "race", "race": true, "distanceKm": PV(rk),
                    "targetPace": tt.number > 0 ? PV(tt.number / rk) : .null, "warmup": c("RUN_WARMUP_BY_TYPE")["race"], "notes": "Race day. Start steady, finish strong."]]) }
                raceAdded = true
            }
            for i in active {
                guard var blk = sget(keyOf(i)), blk["type"] == "run", blk["details"].truthy else { continue }
                let daysOut = (localMs(rd) - localMs(toPlace[i].date)) / 864e5
                let rt = blk["details"]["runType"].text
                if rt == "long" || (QT.contains(rt) && daysOut < cn("RUN_LAST_QUALITY_DAYS_BEFORE_RACE")) {
                    easyBlock(&blk); toPlace[i].runType = "easy"
                    sset(keyOf(i), blk)
                }
            }
        } else if let r = rw, r.recovery {
            for i in active {
                guard var blk = sget(keyOf(i)), blk["type"] == "run", blk["details"].truthy, QT.contains(blk["details"]["runType"].text) else { continue }
                easyBlock(&blk); toPlace[i].runType = "easy"
                sset(keyOf(i), blk)
            }
        }
        defer { toPlace = active.map { toPlace[$0] } }
        var blocks: [(i: Int, blk: PV)] = []
        for i in active {
            if let b = sget(keyOf(i)), b["type"] == "run", b["details"].truthy, b["details"]["distanceKm"].truthy, b["details"]["runType"] != "race" { blocks.append((i, b)) }
        }
        if blocks.isEmpty { return raceAdded }
        let built = blocks.reduce(0) { $0 + $1.blk["details"]["distanceKm"].number }
        let recent = recentWeeklyRunKm()
        let weeksAhead = max(0, JS.int(jsRoundD((localMs(planWeek) - localMs(nowWeek)) / (7 * 864e5))))
        let deload = isDeloadWeek(toPlace[active[0]].date)
        let builtFull = deload ? built / (1 - cn("DELOAD_CUT")) : built
        // Not around a race: its own easy weeks are worked out from the plain average below.
        let normal = webRules || (wk ?? 0) < 0 ? nil : normalWeeklyRunKm()
        let base = normal?.km ?? ((recent ?? 0) > 0 ? recent! : builtFull)
        let hurt = webRules ? nil : runningCapacityCeiling()?["kmKeep"].num
        let steps = weeksAhead + (normal?.grow == true && hurt == nil && !deload ? 1 : 0)
        var target = min(base * pow(1 + cn("RUN_RAMP_WEEKLY"), Double(steps)), max(tpl["maxKm"].truthy ? tpl["maxKm"].number : base, base))
        var why: String? = weeksAhead > 0 ? "building about \(JS.str(jsRoundD(cn("RUN_RAMP_WEEKLY") * 100)))% a week" : nil
        var f = 1.0
        if deload { f = cn("RUN_CUTBACK_KEEP"); why = "cutback week" }
        if let r = rw, r.f <= f { f = r.f; why = r.why }
        if let h = hurt, h < f { f = h; why = "less while you are injured" }
        target *= f
        if !webRules, weeksAhead == 0 { target = max(target * 0.15, target - weekRunKm(weekDates())) }
        let tapering = rw?.taper ?? false
        var buildingBack = false
        // Back from a race: the weeks after it start from three quarters of what came before the
        // taper (and no more than a quarter over the last easy week), not from where eight weeks of growth would be.
        if !webRules, rw == nil, let wk, wk < 0, let rk = raceKm {
            let easy = raceRecoveryWeeks(rk)
            let taper = c("RUN_TAPER_BY_DISTANCE")[rk >= 30 ? "marathon" : rk >= 15 ? "half" : "short"].count
            let since = -wk - easy.count, toRace = weeksAhead + wk
            if since >= 1, since <= 6 {
                let ramp = 1 + cn("RUN_RAMP_WEEKLY")
                let lastEasy = base * pow(ramp, Double(max(0, toRace + easy.count))) * (easy.last ?? 1)
                var back = lastEasy * pow(1.25, Double(since))
                // Planned from before the race: three quarters of the peak as well. Planned after it
                // (the race is in the weeks `base` is drawn from), the quarter a week alone.
                if toRace >= 0 { back = min(back, 0.75 * base * pow(ramp, Double(max(0, toRace - taper))) * pow(ramp, Double(since - 1))) }
                if back < target { target = back; why = "building back after the race"; buildingBack = true }
            }
        }
        let longIdx = blocks.firstIndex { $0.blk["details"]["runType"] == "long" }
        let RP = c("RUN_REP_PLANS")
        let qualityIdx = blocks.indices.filter { $0 != longIdx && RP[blocks[$0].blk["details"]["runType"].text].truthy }
        let otherIdx = blocks.indices.filter { $0 != longIdx && !qualityIdx.contains($0) }
        var qualityKm = 0.0
        for q in qualityIdx {
            guard let reps = buildRunReps(blocks[q].blk["details"]["runType"].text, target, personalPace, lengthOn(toPlace[blocks[q].i].date, sessionLength)) else { continue }
            var d = blocks[q].blk["details"]
            d["reps"] = reps; d["distanceKm"] = reps["km"]; d["estMin"] = reps["estMin"]
            d["targetPace"] = reps["onPace"].truthy ? reps["onPace"] : d["targetPace"]
            blocks[q].blk["details"] = d
            qualityKm += reps["km"].number
        }
        func dist(_ k: Int) -> Double { blocks[k].blk["details"]["distanceKm"].number }
        let maxOther = (otherIdx + qualityIdx).reduce(0.0) { max($0, dist($1)) }
        let recentLong = longestRecentRun()
        let longest30: Double? = recentLong?.km
        func r05(_ v: Double) -> Double { max(1, jsRoundD(v * 2) / 2) }
        var longKm = 0.0
        let knownLong = knownLongRun(recentLong)
        let longCapKm = longRunTimeCapKm(raceKm, personalPace)
        // Weeks of growth since the longest run: one fewer when it was run this week already.
        let grown = longRunWeeksGrown(recentLong, weeksAhead)
        if longIdx != nil {
            longKm = max(target * cn("LONG_RUN_WEEKLY_SHARE"), maxOther * 1.25, knownLong.map { $0 * pow(1.05, Double(weeksAhead)) * (deload ? cn("RUN_CUTBACK_KEEP") : 1) } ?? 0)
            longKm = min(longKm, target * (blocks.count <= 2 ? cn("RUN_LONG_SHARE_MAX_TWO_RUNS") : cn("RUN_LONG_SHARE_MAX")))
            if let rk = raceKm { longKm = min(longKm, longRunRaceCapKm(rk)) }
            if let k = knownLong, k != 0 { longKm = min(longKm, k * pow(Plan.Planner.longRunGrowth, Double(grown))) }
            if tapering { longKm = min(longKm, target * 0.35) }
            longKm = r05(min(longKm, longCapKm))
            // Never far short of what you already run in one go: the other runs stay short instead.
            // (Not while building back after a race: the race itself is the longest run then.)
            if !webRules, !deload, !tapering, !(rw?.recovery ?? false), !buildingBack, let k = longest30, k > 0 {
                longKm = max(longKm, r05(min(k * 0.8, longCapKm)))
            }
        }
        let rest = max(0, target - longKm - qualityKm)
        let otherSum = otherIdx.reduce(0.0) { $0 + dist($1) }
        for o in otherIdx {
            let share = otherSum > 0 ? dist(o) / otherSum : 1 / Double(otherIdx.count)
            let cap = budgetKm[blocks[o].i].flatMap { $0 != 0 ? $0 : nil } ?? dist(o) * 1.5
            blocks[o].blk["details"]["distanceKm"] = PV(r05(min(cap, rest * share)))
        }
        // Building to a long race with the other runs at their time limit: the rest of the week's
        // kilometres go on the long run, within what it may grow to. They were dropped before, so the
        // week, and the one after it, stopped growing.
        if !webRules, longIdx != nil, let rk = raceKm, rk >= 15, !deload, !tapering, !buildingBack, hurt == nil, !(rw?.recovery ?? false), let k = knownLong, k > 0 {
            let others = (otherIdx + qualityIdx).reduce(0.0) { $0 + dist($1) }
            let most = min(k * pow(Plan.Planner.longRunGrowth, Double(grown)), longRunRaceCapKm(rk), longCapKm, target * cn("RUN_LONG_SHARE_MAX_TWO_RUNS"))
            longKm = max(longKm, (min(target - others, most) * 2).rounded(.down) / 2)
        }
        if let l = longIdx {
            let maxNow = (otherIdx + qualityIdx).reduce(0.0) { max($0, dist($1)) }
            blocks[l].blk["details"]["distanceKm"] = PV(max(longKm, min(r05(maxNow + 1), r05(longCapKm))))
        }
        // No run past what the longest you have done allows: the long one, and the easy ones with it
        // (a first week from "2 km" was three runs of 4 and 5).
        if !webRules, let k = knownLong, k > 0 {
            var most = max(1, (k * pow(Plan.Planner.longRunGrowth, Double(grown)) * 2).rounded(.down) / 2)
            // A tenth of a short run is less than the half kilometre plans are written in: it goes up by that, once
            // there is a run logged to go up from.
            if !deload, recentLong != nil { most = max(most, k + 0.5) }
            for b in blocks.indices where !blocks[b].blk["details"]["reps"].truthy && dist(b) > most { blocks[b].blk["details"]["distanceKm"] = PV(most) }
        }
        // One run a week: no more than a tenth over the longest you have done, and an easy week is easy.
        if !webRules, blocks.count == 1, let k = knownLong, k > 0, raceAdded == false {
            var v = min(dist(0), k * pow(Plan.Planner.longRunGrowth, Double(grown)))
            if deload { v = min(v, min(k * pow(Plan.Planner.longRunGrowth, Double(max(0, grown - 1))), budgetKm[blocks[0].i].flatMap { $0 > 0 ? $0 : nil } ?? .infinity) * cn("RUN_CUTBACK_KEEP")) }
            if blocks[0].blk["details"]["reps"].isNullish || !blocks[0].blk["details"]["reps"].truthy { blocks[0].blk["details"]["distanceKm"] = PV(r05(v)) }
        }
        if qualityIdx.isEmpty && blocks.count <= 2 && tierKey != "consolidation" && !(rw?.recovery ?? false), let o = otherIdx.first {
            blocks[o].blk["details"]["strides"] = ["n": c("RUN_STRIDES")["n"], "sec": c("RUN_STRIDES")["sec"]]
        }
        let total = jsRoundD(blocks.indices.reduce(0.0) { $0 + dist($1) } * 10) / 10
        for k in blocks.indices {
            let old = blocks[k].blk["details"]["notes"].or("").text
            let combo = old.range(of: " Second session today.*$", options: .regularExpression).map { String(old[$0]) } ?? ""
            blocks[k].blk["details"]["notes"] = .str("Auto-generated — part of a \(JS.str(total)) km week" + (why.map { " (\($0))" } ?? "") + (k == longIdx ? ", the week’s long run" : "") + ", adjust freely" + combo)
            blocks[k].blk["details"]["weekKm"] = PV(total)
            sset(keyOf(blocks[k].i), blocks[k].blk)
        }
        return raceAdded
    }

    func buildRunnerLiftBlock(_ idx: Int, _ bodyweightOnly: Bool) -> PV {
        let T = L["RUNNER_LIFT_TEMPLATES"]
        let tpl = T[idx % T.count]
        var exs: [PV] = []
        for t in tpl.arr {
            let id = bodyweightOnly && t["bw"].truthy ? t["bw"].text : t["id"].text
            let le = lib[id]
            guard le.truthy else { continue }
            exs.append(["name": le["name"], "exerciseId": .str(id), "area": le["area"].or(""), "secondaryArea": le["secondaryArea"].or(""), "movement": le["movement"].or(""),
                        "sets": PV(cn("RUNNER_LIFT_SETS")), "repLow": t["reps"][0], "repHigh": t["reps"][1], "isMainLift": .bool(t["main"].truthy)])
        }
        return ["type": "strength", "details": ["workoutTag": "runner_lift", "plannedFocus": "strength", "runnerLift": true, "exercises": .arr(exs),
                                                "notes": "Runner’s lift. Heavy and short, 2 reps in reserve."]]
    }
    func placeRunnerLifts(_ n: Int, _ week: [String], _ multi: Bool, _ blocked: Set<String> = []) -> Int {
        if n <= 0 { return 0 }
        var runOn: [String: String] = [:], taken: [String: [String: Bool]] = [:]
        for d in week {
            taken[d] = [:]
            for sl in ["am", "pm"] {
                if let bk = sget("weekplan:\(d):\(sl)") {
                    taken[d]![sl] = true
                    if bk["type"] == "run" { runOn[d] = bk["details"]["runType"].truthy ? bk["details"]["runType"].text : "easy" }
                }
            }
        }
        if runOn.values.contains("race") { return 0 }
        let QT = c("QUALITY_RUN_TYPES").strs
        func isQ(_ t: String?) -> Bool { t.map { QT.contains($0) } ?? false }
        func isHard(_ t: String?) -> Bool { isQ(t) || t == "long" || t == "race" }
        let empty = getAvailableEmptyDates(week)
        var cands: [(d: String, slot: String, score: Double)] = []
        for d in week where d >= today {
            if blocked.contains(d) { continue }
            let next = runOn[shift(d, 1)], prev = runOn[shift(d, -1)]
            if isHard(next) || runOn[d] == "long" || runOn[d] == "race" { continue }
            if isQ(runOn[d]) && multi && taken[d]!["pm"] != true { cands.append((d, "pm", 0)) }
            else if empty.contains(d) { cands.append((d, "am", isQ(prev) ? 1 : 2)) }
            else if multi && runOn[d] != nil && taken[d]!["pm"] != true && isQ(prev) { cands.append((d, "pm", 1.5)) }
        }
        cands = cands.planSorted { a, b in a.score - b.score != 0 ? a.score - b.score : (a.d < b.d ? -1 : 1) }
        var pick: [(d: String, slot: String, score: Double)] = []
        for c in cands {
            if pick.count >= n { break }
            if pick.contains(where: { abs(Double(Day.between($0.d, c.d))) < 2 }) { continue }
            pick.append(c)
        }
        let bw = equipmentPrefs().bodyweightAll
        let weekIdx = JS.int((localMs(week[0]) / (7 * 864e5)).rounded(.down))
        var k = 0
        for c in pick.sorted(by: { $0.d < $1.d }) {
            var block = buildRunnerLiftBlock(weekIdx + k, bw || equipmentPrefs(on: c.d).bodyweightAll)
            if block["details"]["exercises"].count == 0 { continue }
            if !webRules, planningEasy {
                block["details"]["exercises"] = .arr(block["details"]["exercises"].arr.map { e in
                    let s = e["sets"].n0
                    return e.with(["sets": PV(max(min(s, 2), (s * (1 - cn("DELOAD_CUT"))).rounded(.down)))])
                })
                block["details"]["deloadApplied"] = true
            }
            if c.slot == "pm" && runOn[c.d] != nil { block["details"]["notes"] = .str(block["details"]["notes"].text + " Run first, lift after.") }
            sset("weekplan:\(c.d):\(c.slot)", block)
            sset("planned_session:\(c.d)", ["date": .str(c.d), "exercises": block["details"]["exercises"], "workoutTag": "runner_lift"])
            k += 1
        }
        return k
    }
}
