import Foundation

/* generateStrengthProgram: the week's lifting days, each a main lift, its planned second
   lifts, accessories chosen by weekly volume gap, floors for the big muscles and the arms,
   then fitted to the session length, ordered, saved, and given its cool-down. */
extension Plan.Planner {
    final class DayState {
        var i: Int; var date: String; var tag: String; var exercises: [PV]; var plannedFocus: String?; var focusNote: String; var compArea: String
        init(i: Int, date: String, tag: String, exercises: [PV], plannedFocus: String?, focusNote: String, compArea: String) {
            self.i = i; self.date = date; self.tag = tag; self.exercises = exercises; self.plannedFocus = plannedFocus; self.focusNote = focusNote; self.compArea = compArea
        }
    }

    // MARK: time
    var timeLibrary: ExerciseLibrary {
        if let l = _timeLibrary { return l }
        var out: [String: LibraryExercise] = [:]
        for id in libIds { if let e = try? JSONDecoder().decode(LibraryExercise.self, from: Data(lib[id].json.utf8)) { out[id] = e } }
        _timeLibrary = ExerciseLibrary(out)
        return _timeLibrary!
    }
    /// estimateSessionDuration, through the ported TimeEstimate.
    func estimateDuration(_ block: PV, personalPace: [String: Double]? = nil, personalSets: [String: Double]? = nil, sessionLength: Double? = nil) -> Double? {
        guard let b = try? JSONDecoder().decode(Block.self, from: Data(block.json.utf8)) else { return nil }
        return TimeEstimate.estimate(b, personalPace: personalPace, personalSets: personalSets, sessionLength: sessionLength, library: timeLibrary)
    }
    func strengthMinutes(_ exercises: [PV], _ focus: String?, _ personalSets: [String: Double], _ len: Double) -> Double? {
        estimateDuration(["type": "strength", "details": ["exercises": .arr(exercises), "plannedFocus": PV(focus)]], personalSets: personalSets, sessionLength: len)
    }

    // MARK: history readers
    func personalSetsByCategory() -> [String: Double] {
        var by: [String: [Double]] = [:], order: [String] = []
        for s in allSessions() where s["type"] == "strength" && s["exercises"].truthy {
            let ago = daysAgo(s["date"].text)
            if ago < 0 || ago > 90 { continue }
            for e in s["exercises"].arr {
                guard e["sets"].truthy, e["exerciseId"].truthy else { continue }
                let le = lib[e["exerciseId"].text]
                let cat = le.truthy ? le["category"].text : "default"
                if by[cat] == nil { order.append(cat) }
                by[cat, default: []].append(e["sets"].number)
            }
        }
        var out: [String: Double] = [:]
        for k in order where by[k]!.count >= 3 { out[k] = by[k]!.reduce(0, +) / Double(by[k]!.count) }
        return out
    }
    func preferredLift(_ movement: String) -> PV? {
        var counts: [String: Int] = [:], order: [String] = [], last: [String: (Double, PV, PV)] = [:]
        for s in allSessions() where s["type"] == "strength" && s["exercises"].truthy {
            let ago = daysAgo(s["date"].text)
            if ago < 0 || ago > 84 { continue }
            for e in s["exercises"].arr where e["movement"] == .str(movement) && e["name"].truthy {
                let key = e["name"].text.trimmingCharacters(in: .whitespaces)
                if counts[key] == nil { order.append(key) }
                counts[key, default: 0] += 1
                if last[key] == nil || ago < last[key]!.0 { last[key] = (ago, e["area"].or(""), e["secondaryArea"].or("")) }
            }
        }
        guard let name = order.planSorted({ Double(counts[$1]! - counts[$0]!) }).first else { return nil }
        let m = last[name]
        return ["name": .str(name), "count": PV(counts[name]!), "area": m?.1 ?? .undef, "secondaryArea": m?.2 ?? .undef]
    }
    func blockProgressionFactor(_ blocksCompleted: Int, _ lengthWeeks: Int) -> Double {
        if blocksCompleted == 0 { return 1 }
        let end = weekStartFor(today)
        let start = shift(end, -lengthWeeks * 7)
        let inBlock = allSessions().filter { $0["date"].text >= start && $0["date"].text < end && $0["type"] == "strength" }
        if inBlock.count < lengthWeeks { return 1 }
        var near = 0, scored = 0
        for s in inBlock { for e in s["exercises"].arr where e["effort"]["level"].truthy { scored += 1; if e["effort"]["level"] == "near_failure" { near += 1 } } }
        let grind = scored > 0 ? Double(near) / Double(scored) : 0
        var planned = 0
        for i in 0..<(lengthWeeks * 7) {
            let d = shift(start, i)
            for slot in ["am", "pm"] where sget("weekplan:\(d):\(slot)")?["type"] == "strength" { planned += 1 }
        }
        let perWeek = setup()?["availableDays"].isArr == true ? setup()!["availableDays"].count : 4
        let adherence = Double(inBlock.count) / Double(max(1, planned > 0 ? planned : perWeek * lengthWeeks))
        if adherence < 0.6 { return 1 }
        if grind > 0.5 { return trainingToleranceFlagged() ? 0.9 : 1 }
        if adherence >= 0.8 && grind < 0.35 { return 1.04 }
        return 1.02
    }
    /// getBaselineStatus().pairedDays: days with both a capacity index (computeCapacityIndices) and a
    /// morning entry. The power strand of the capacity index is left out (no power efforts logged here).
    func pairedDays() -> Int {
        let ss = allSessions().filter { $0.truthy && $0["date"].truthy }
        func sortByDate(_ a: [PV]) -> [PV] { a.planSorted { $0["date"].text < $1["date"].text ? -1 : ($0["date"].text > $1["date"].text ? 1 : 0) } }
        let st = sortByDate(ss.filter { $0["type"] == "strength" }), rn = sortByDate(ss.filter { $0["type"] == "run" })
        func liftVolume(_ s: PV) -> Double {
            let ex = s["exercises"]
            if !ex.isArr || ex.count == 0 { return s["totalVolume"].n0 }
            let v = ex.arr.reduce(0) { $0 + $1["volume"].n0 }
            return s["totalVolume"].isNullish ? v : s["totalVolume"].n0
        }
        var dates = Set<String>()
        for (i, s) in st.enumerated() {
            let prior = st[max(0, i - 5)..<i].map(liftVolume).filter { $0 > 0 }
            if prior.count >= 2 && liftVolume(s) > 0 { dates.insert(s["date"].text) }
        }
        for (i, s) in rn.enumerated() {
            let prior = rn[max(0, i - 5)..<i].map { $0["durationMin"].number / $0["distanceKm"].number }.filter { $0.isFinite && $0 > 0 }
            if prior.count >= 2 && s["distanceKm"].n0 > 0 && s["durationMin"].n0 > 0 { dates.insert(s["date"].text) }
        }
        return dates.filter { sexists("entry:\($0)") }.count
    }
    /// getTrailingAverages(beforeDate): the last seven mornings before the date.
    func trailingAverages(_ before: String) -> Scores.Trailing? {
        let dates = slist("entry:").map { String($0.dropFirst(6)) }.filter { $0 < before }.sorted().reversed().prefix(7)
        if dates.isEmpty { return nil }
        var dS = 0.0, dN = 0.0, wS = 0.0, wN = 0.0
        for d in dates {
            guard let e = scoreEntry(sget("entry:\(d)")) else { continue }
            if let v = e.durationHrs { dS += v; dN += 1 }
            if let v = e.awake { wS += v; wN += 1 }
        }
        let json = "{\"durationN\":\(dN),\"avgDuration\":\(dN > 0 ? String(dS / dN) : "null"),\"wakeTimeN\":\(wN),\"avgWakeTime\":\(wN > 0 ? String(wS / wN) : "null"),\"hrvN\":0,\"avgHRV\":null}"
        return try? JSONDecoder().decode(Scores.Trailing.self, from: Data(json.utf8))
    }
    func scoreEntry(_ v: PV?) -> Scores.Entry? {
        guard let v, v.truthy else { return nil }
        return try? JSONDecoder().decode(Scores.Entry.self, from: Data(v.json.utf8))
    }
    /// computeTrainingTolerance().flagged: recovery lower in the heavier of the last ten weeks.
    func trainingToleranceFlagged() -> Bool {
        if recoveryOff { return false }
        if pairedDays() < 7 { return false }   // baseline still establishing
        var pairs: [(vol: Double, rec: Double)] = []
        let thisWeek = weekDates()
        for w in 1...10 {
            let wd = shiftWeekBack(thisWeek, w)
            var sv = 0.0, rd = 0.0
            for s in allSessions() where wd.contains(s["date"].text) {
                if s["type"] == "strength" { sv += s["totalVolume"].n0 }
                if s["type"] == "run" { rd += s["distanceKm"].n0 }
            }
            let combined = sv + rd * 50
            if combined <= 0 { continue }
            var sum = 0.0, n = 0
            for d in shiftWeekBack(thisWeek, w - 1) {
                guard let e = scoreEntry(sget("entry:\(d)")) else { continue }
                let r = Scores.forEntry(e, trailing: trailingAverages(d))
                let parts = [r.targetScore, r.adaptiveScore].compactMap { $0 }
                if !parts.isEmpty { sum += parts.reduce(0, +) / Double(parts.count); n += 1 }
            }
            if n > 0 { pairs.append((combined, sum / Double(n))) }
        }
        if pairs.count < 4 { return false }
        let r = pearsonJS(pairs.map { $0.vol }, pairs.map { $0.rec })
        let sorted = pairs.planSorted { $0.vol - $1.vol }
        let mid = sorted.count / 2
        let lo = sorted[..<mid].map { $0.rec }, hi = sorted[mid...].map { $0.rec }
        let mean: ([Double]) -> Double = { $0.isEmpty ? .nan : $0.reduce(0, +) / Double($0.count) }
        return r < -0.3 && (mean(lo) - mean(hi)) >= 5
    }
    func pearsonJS(_ xs: [Double], _ ys: [Double]) -> Double {
        let n = xs.count
        if n < 2 { return 0 }
        let mx = xs.reduce(0, +) / Double(n), my = ys.reduce(0, +) / Double(n)
        var num = 0.0, dx2 = 0.0, dy2 = 0.0
        for i in 0..<n { let dx = xs[i] - mx, dy = ys[i] - my; num += dx * dy; dx2 += dx * dx; dy2 += dy * dy }
        let den = (dx2 * dy2).squareRoot()
        return den == 0 ? 0 : num / den
    }
    /// movementForTag: half-body tags alternate their two patterns across the week's occurrences of the tag.
    func movementForTag(_ tag: String, _ idx: Int, _ dayTags: [String]) -> String {
        let cycle = c("ALTERNATING_TAG_MOVEMENTS")[tag]
        if !cycle.isArr { return c("TAG_TO_MOVEMENT")[tag].text }
        let n = dayTags.prefix(idx).filter { $0 == tag }.count
        return cycle[n % cycle.count].text
    }
    /// getMainLiftForTag: the learned lift (rotated when due), else the goal's best-suited lift, else the default.
    func mainLiftForTag(_ tag: String, _ movement: String, _ goalList: [PV]) -> PV? {
        guard let learned = preferredLift(movement) else {
            if !goalList.isEmpty, let pick = selectMainLiftByGoal(tag, goalList, movement) { return pick }
            let D = c("MAIN_LIFT_DEFAULTS")
            let fb = D[movement].truthy ? D[movement] : D[tag]
            return fb.truthy ? fb : nil
        }
        let v = checkVariationDue(learned["name"].text)
        if v.due {
            return ["name": .str("\(v.variations[0].text) (rotated from \(learned["name"].text))"), "area": learned["area"], "secondaryArea": learned["secondaryArea"], "movement": .str(movement),
                    "rotationNote": .str("\(learned["name"].text) used \(v.streak)+ consecutive weeks — rotating for joint-path variety, not a validated protocol")]
        }
        return ["name": learned["name"], "area": learned["area"], "secondaryArea": learned["secondaryArea"], "movement": .str(movement)]
    }
    func checkVariationDue(_ name: String) -> (streak: Int, due: Bool, variations: PV) {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        let ss = allSessions()
        var streak = 0
        for w in 0..<12 {
            let wd = shiftWeekBackDates(weekDates(), w)
            let used = ss.contains { s in s["type"] == "strength" && s["exercises"].truthy && wd.contains(s["date"].text)
                && s["exercises"].arr.contains { $0["name"].truthy && $0["name"].text.trimmingCharacters(in: .whitespaces).lowercased() == key } }
            if !used && w == 0 { continue }
            if used { streak += 1 } else { break }
        }
        let vars = L["VARIATION_LIBRARY"][key]
        return (streak, Double(streak) >= cn("VARIATION_ROTATION_WEEKS") && vars.truthy, vars)
    }
    func shiftWeekBackDates(_ dates: [String], _ w: Int) -> [String] { dates.map { shift($0, -7 * w) } }
    /// selectMainLiftByGoal: the main or secondary strength lift of the movement that best suits the ranked goals.
    func selectMainLiftByGoal(_ tag: String, _ goalList: [PV], _ movement: String) -> PV? {
        var cands: [PV] = libIds.map { lib[$0] }.filter { (ex: PV) -> Bool in
            let cat = ex["category"].text
            return ex["goalSuitability"].truthy && ex["movement"].text == movement && (cat == "main_strength" || cat == "secondary_strength")
        }
        if cands.isEmpty { return nil }
        var cache: [String: Double?] = [:]
        let fatigued = cands.map { ex -> Bool in
            guard ex["area"].truthy else { return false }
            let a = ex["area"].text
            if cache[a] == nil { cache[a] = .some(areaLoadRatio(a)) }
            if let r = cache[a]!, r > 1.3 { return true }
            return false
        }
        if fatigued.contains(true) {
            let low = cands.enumerated().filter { !fatigued[$0.offset] || $0.element["category"] == "isolation" || $0.element["equipment"].strs.contains("machine") }.map(\.element)
            if !low.isEmpty { cands = low }
        }
        let map: [String: String] = ["strength": "strength", "hypertrophy": "hypertrophy", "running": "running", "speed": "running", "body_composition": "hypertrophy", "mobility": "mobility", "general_fitness": "strength", "hybrid": "strength"]
        let maxRank = Double(goalList.count)
        var best: PV? = nil, bestScore = 0.0
        for ex in cands {
            var score = 0.0
            for (i, g) in goalList.enumerated() {
                let field = map[g["type"].text] ?? "strength"
                score += ex["goalSuitability"][field].n0 * (maxRank - Double(i)) * (g["isMaintenance"].truthy ? 0.5 : 1)
            }
            if score > bestScore { bestScore = score; best = ex }
        }
        guard let b = best else { return nil }
        return ["name": b["name"], "area": b["area"], "secondaryArea": b["secondaryArea"], "movement": .str(movement)]
    }
    /// goalNamedLift: the library lift a strength or muscle goal names, if the library knows it.
    func goalNamedLift(_ goalList: [PV]) -> PV? {
        guard let g = goalList.first(where: { ($0["type"] == "strength" || $0["type"] == "hypertrophy") && !$0["isMaintenance"].truthy && $0["targetExercise"].truthy }) else { return nil }
        let t = guessTags(g["targetExercise"].text)
        let le = t.truthy && t["exerciseId"].truthy ? lib[t["exerciseId"].text] : .undef
        if !le.truthy { return nil }
        return ["name": le["name"], "area": le["area"], "secondaryArea": le["secondaryArea"].or(""), "movement": le["movement"],
                "exerciseId": t["exerciseId"], "category": le["category"], "goalNamed": true]
    }
    /// getPriorityMuscles: up to four chosen areas the volume table knows.
    func priorityMuscles() -> [String] {
        guard let v = sget(cn_str("PRIORITY_MUSCLES_KEY")), v.isArr else { return [] }
        return Array(v.arr.filter { c("VOLUME_LANDMARKS").has($0.text) }.map { $0.text }.prefix(4))
    }
    func blockEmphasisAreas(_ goalType: String?, _ date: String) -> [String] {
        let weekStart = weekStartFor(date)
        let weeks = JS.int(((utcMs(weekStart) - utcMs("2024-01-01")) / (7 * 864e5)).rounded(.down))
        var blockIndex = JS.int((Double(weeks) / cn("EMPHASIS_BLOCK_WEEKS")).rounded(.down))
        let bp = getBlockPosition(date)
        if bp.started { blockIndex = bp.blocksCompleted }
        let chosen = priorityMuscles()
        if !chosen.isEmpty {
            var areas = chosen
            let per = JS.int(cn("EMPHASIS_AREAS_PER_BLOCK"))
            if areas.count > per {
                let off = blockIndex % areas.count
                areas = Array(areas.enumerated().filter { $0.offset != off }.map(\.element).prefix(per))
            }
            return areas
        }
        let history = sget("emphasis:history") ?? [:]
        if history["blockIndex"] == PV(blockIndex) && history["areas"].isArr { return history["areas"].strs }
        let VL = c("VOLUME_LANDMARKS")
        let pool = (c("GOAL_EMPHASIS_POOLS")[goalType ?? ""].isArr ? c("GOAL_EMPHASIS_POOLS")[goalType!].strs : VL.keys).filter { VL.has($0) }
        let lastSeen = history["lastSeen"].isObj ? history["lastSeen"] : [:]
        let ranked = pool.planSorted { a, b in
            let la = lastSeen[a].isNullish ? -Double.infinity : lastSeen[a].number
            let lb = lastSeen[b].isNullish ? -Double.infinity : lastSeen[b].number
            if la != lb { return la == -.infinity ? -1 : (lb == -.infinity ? 1 : la - lb) }
            return Double(pool.firstIndex(of: a)! - pool.firstIndex(of: b)!)
        }
        var areas: [String] = [], regionCount: [String: Int] = [:]
        for a in ranked {
            if Double(areas.count) >= cn("EMPHASIS_AREAS_PER_BLOCK") { break }
            let region = c("EMPHASIS_REGION")[a].str ?? "other"
            if Double(regionCount[region] ?? 0) >= cn("EMPHASIS_MAX_PER_REGION") { continue }
            regionCount[region, default: 0] += 1
            areas.append(a)
        }
        var next = lastSeen
        for a in areas { next[a] = PV(blockIndex) }
        sset("emphasis:history", ["blockIndex": PV(blockIndex), "areas": PV(areas), "goalType": PV(goalType), "lastSeen": next])
        return areas
    }

    // MARK: exercise helpers
    func isBodyweightExercise(_ ex: PV) -> Bool {
        let eq = ex["equipment"]
        if !eq.truthy || eq.count == 0 { return true }
        let e = eq.strs
        if !webRules { let n = ex["name"].text; return e.contains("bodyweight") && !Plan.needsKit.contains(n) && (pullupBar || !Plan.needsBar.contains(n)) }
        if e.contains("bodyweight") || e.contains("band") { return true }
        let ok = c("BODYWEIGHT_OK_EQUIPMENT").strs
        return e.allSatisfy { ok.contains($0) }
    }
    func identityKeys(_ ex: PV) -> [String] {
        func norm(_ s: String) -> String { PlanRX.replace("[^a-z0-9]+", s.lowercased(), " ").trimmingCharacters(in: .whitespaces) }
        return ([norm(ex["name"].isNullish ? "" : ex["name"].text)] + ex["aliases"].arr.map { norm($0.isNullish ? "" : $0.text) }).filter { !$0.isEmpty }
    }
    func movementAlreadyUsed(_ ex: PV, _ used: Set<String>) -> Bool {
        if let n = ex["name"].str, used.contains(n) { return true }
        return identityKeys(ex).contains { used.contains($0) }
    }
    func markMovementUsed(_ ex: PV, _ used: inout Set<String>) {
        guard ex.truthy else { return }
        if ex["name"].truthy { used.insert(ex["name"].text) }
        for k in identityKeys(ex) { used.insert(k) }
    }
    func goalWantsPower(_ g: PV) -> Bool { g.truthy && !g["isMaintenance"].truthy && (c("POWER_GOAL_TYPES").strs.contains(g["type"].text) || g["power"].truthy) }
    /// secondBallisticFor: in a Power block, a throw or bodyweight jump for the other half of the body.
    func secondBallisticFor(_ movement: String, bodyweightOnly: Bool, usedNames: Set<String>?, weekRotationIndex: Int) -> PV? {
        func rank(_ ex: PV) -> Double { c("POWER_TIER_RANK")[ex["powerTier"].text].n0 }
        func ask(_ ex: PV) -> Double { let d = c("POWER_LEAD_DIFFICULTY")[ex["difficulty"].text]; return d.isNullish ? 1 : d.number }
        let wanted = ["push", "pull"].contains(movement) ? ["squat"] : ["push", "core"]
        var cands: [(String, PV)] = []
        for id in libIds {
            let ex = lib[id]
            if ex["category"] != "power" || !wanted.contains(ex["movement"].text) || ex["difficulty"] == "advanced" { continue }
            if !ex["equipment"].strs.contains(where: { $0 == "medicine_ball" || $0 == "bodyweight" }) { continue }
            if bodyweightOnly && !isBodyweightExercise(ex) { continue }
            if let u = usedNames, u.contains(ex["name"].text) { continue }
            cands.append((id, ex))
        }
        cands = cands.planSorted { (a: (String, PV), b: (String, PV)) -> Double in
            let r = rank(b.1) - rank(a.1)
            return r != 0 ? r : ask(a.1) - ask(b.1)
        }
        guard let first = cands.first else { return nil }
        let ex0 = first.1
        let ties: [(String, PV)] = cands.filter { (t: (String, PV)) -> Bool in
            rank(t.1) == rank(ex0) && ask(t.1) == ask(ex0) && t.1["category"] == ex0["category"] && t.1["movement"] == ex0["movement"]
        }
        let (id, ex) = ties[rotationTurnIndex(weekRotationIndex) % ties.count]
        return ["name": ex["name"], "area": ex["area"], "secondaryArea": ex["secondaryArea"].or(""), "movement": ex["movement"],
                "exerciseId": .str(id), "isPowerLead": true, "sets": 3, "reps": "3-5", "effort": "explosive — full recovery between sets"]
    }
    func powerLeadForMovement(_ movement: String?, bodyweightOnly: Bool, usedNames: Set<String>?, weekRotationIndex: Int) -> PV? {
        func rank(_ ex: PV) -> Double { c("POWER_TIER_RANK")[ex["powerTier"].text].n0 }
        func ask(_ ex: PV) -> Double { let d = c("POWER_LEAD_DIFFICULTY")[ex["difficulty"].text]; return d.isNullish ? 1 : d.number }
        let lower = c("POWER_LEAD_LOWER_MOVEMENTS").strs
        var cands: [(String, PV)] = []
        for id in libIds {
            let ex = lib[id]
            if !(ex["category"] == "power" || ex["category"] == "running_drill") { continue }
            if bodyweightOnly && !isBodyweightExercise(ex) { continue }
            if let u = usedNames, u.contains(ex["name"].text) { continue }
            if let mv = movement, !mv.isEmpty {
                let em = ex["movement"]
                if !(!em.truthy || em == .str(mv) || (em == "isolation" && lower.contains(mv))) { continue }
            }
            cands.append((id, ex))
        }
        cands = cands.planSorted { (a: (String, PV), b: (String, PV)) -> Double in
            let r = rank(b.1) - rank(a.1)
            return r != 0 ? r : ask(a.1) - ask(b.1)
        }
        guard let first = cands.first else { return nil }
        let ex0 = first.1
        let ties: [(String, PV)] = cands.filter { (t: (String, PV)) -> Bool in
            rank(t.1) == rank(ex0) && ask(t.1) == ask(ex0) && t.1["category"] == ex0["category"] && t.1["movement"] == ex0["movement"]
        }
        let (id, ex) = ties[rotationTurnIndex(weekRotationIndex) % ties.count]
        return ["name": ex["name"], "area": ex["area"], "secondaryArea": ex["secondaryArea"].or(""),
                "movement": ex["movement"].or(PV(movement ?? "")).or(""), "exerciseId": .str(id), "isPowerLead": true,
                "sets": 3, "reps": "3-5", "effort": "explosive — full recovery between sets"]
    }
    func isSmallMuscleIsolation(_ ex: PV, _ le: PV) -> Bool {
        let area = ex["area"].or(le["area"]).or("").text
        if c("SMALL_MUSCLE_AREAS").strs.contains(area) { return true }
        return area == "shoulders" && PlanRX.test(c("SMALL_SHOULDER_RE"), ex["name"].or("").text)
    }
    func assignPrescription(_ ex: inout PV, _ plannedFocus: String?, _ personalSets: [String: Double]) {
        if ex["skippedForInjury"].truthy || ex["isSkillWork"].truthy { return }
        var libId: String? = ex["exerciseId"].truthy && lib.has(ex["exerciseId"].text) ? ex["exerciseId"].text : nil
        if libId == nil && ex["name"].truthy { let t = guessTags(ex["name"].text); if t["exerciseId"].truthy && lib.has(t["exerciseId"].text) { libId = t["exerciseId"].text } }
        let le = libEx(libId)
        let category = le.truthy ? le["category"].text : "default"
        let setsCategory = (ex["isMainLift"].truthy && !ex["isPowerLead"].truthy && ["secondary_strength", "calisthenics", "default"].contains(category)) ? "main_strength" : category
        let D = c("WORKOUT_TIME_ESTIMATE")["strength"]["defaultSetsByCategory"]
        let ps = personalSets[setsCategory] ?? 0
        let sets = max(1, jsRoundD(ps != 0 ? ps : (D[setsCategory].truthy ? D[setsCategory].number : D["default"].number)))
        let SF = c("SESSION_FOCUS_INFO")
        let focusInfo: PV = plannedFocus.map { SF[$0] } ?? .undef
        let isIsolation = category == "isolation" || category == "bulletproofing"
        let powerRange: PV = (category == "power" || ex["isPowerLead"].truthy) ? SF["power"] : .undef
        var range: (Double, Double)
        if powerRange.truthy { range = (powerRange["repLow"].number, powerRange["repHigh"].number) }
        else if isIsolation {
            let r = (category == "isolation" && isSmallMuscleIsolation(ex, le)) ? c("SMALL_MUSCLE_REP_RANGE") : c("ISOLATION_REP_RANGE")
            range = (r["repLow"].number, r["repHigh"].number)
        } else { range = focusInfo.truthy ? (focusInfo["repLow"].number, focusInfo["repHigh"].number) : (8, 12) }
        let nameLc = ex["name"].or("").text.lowercased()
        if !powerRange.truthy && !isIsolation && focusInfo.truthy {
            let fHigh = focusInfo["repHigh"].number
            let heavy = fHigh <= 6
            let mainish = ex["isMainLift"].truthy || category == "main_strength"
            if heavy && !mainish { range = category == "calisthenics" ? (5, 8) : (6, 10) }
            else if !heavy && fHigh >= 10 && PlanRX.test("deadlift", nameLc) && !PlanRX.test("romanian|stiff|single|rdl", nameLc) { range = (5, 8) }
            else if !heavy && fHigh >= 10 && PlanRX.test("front squat", nameLc) { range = (6, 10) }
        }
        var refRange: (Double, Double)? = nil
        if le.truthy && le["fromReference"].truthy {
            let goalKey = ["hypertrophy": "hypertrophy", "strength": "strength", "power": "power"][plannedFocus ?? ""] ?? (category == "bulletproofing" ? "joint_support" : "hypertrophy")
            let refId = ex["exerciseId"].truthy ? ex["exerciseId"].text : guessTags(ex["name"].text)["exerciseId"].text
            let refs = c("EXREF_BY_LIB")[refId].arr
            let ts = refs.flatMap { $0["t"].arr }.filter { $0[6].truthy && $0[6].count == 2 }
            let t = ts.first { $0[3] == .str(goalKey) } ?? ts.first { $0[3] == .str(category == "bulletproofing" ? "endurance" : "strength") } ?? ts.first
            if let t { refRange = (t[6][0].number, t[6][1].number) }
            if let r = refRange, r.1 <= 6, !(ex["isMainLift"].truthy || category == "main_strength" || category == "power") { refRange = nil }
        }
        ex["sets"] = PV(sets)
        ex["repLow"] = PV((refRange ?? range).0)
        ex["repHigh"] = PV((refRange ?? range).1)
        if let id = libId, c("TIMED_HOLD_SECONDS")[id].isArr {
            let h = c("TIMED_HOLD_SECONDS")[id]
            ex["repLow"] = h[0]; ex["repHigh"] = h[1]; ex["timedHold"] = true
        }
    }

    // MARK: trim and order
    func trimRankIn(_ order: [PV], _ group: String) -> Double {
        for (i, e) in order.enumerated() { if e.isArr ? e.strs.contains(group) : e == .str(group) { return Double(i) } }
        return Double(order.count)
    }
    func trimGroupOf(_ ex: PV) -> String {
        if ex["isPowerLead"].truthy { return "power" }
        let le = ex["exerciseId"].truthy ? lib[ex["exerciseId"].text] : .undef
        let cat = le.truthy && le["category"].truthy ? le["category"].text : "other"
        if cat == "bulletproofing" && le["evidenceConfidence"] == "rct" { return "injury_prevention" }
        return cat
    }
    func sessionOrderRank(_ ex: PV) -> Double {
        let le = ex["exerciseId"].truthy ? lib[ex["exerciseId"].text] : .undef
        let cat = le.truthy ? le["category"].text : ""
        if ex["isPowerLead"].truthy && !ex["sportWork"].truthy { return 1 }
        if ex["isMainLift"].truthy { return 2 }
        if ex["skippedForInjury"].truthy { return 3 }
        if ex["goalNamed"].truthy || ex["isSkillWork"].truthy { return 3.5 }
        if ex["sportPrehab"].truthy { return 8.5 }
        if ex["sportWork"].truthy && !ex["sportTrunk"].truthy && (cat == "power" || ex["isPowerLead"].truthy) { return 4 }
        if cat == "bulletproofing" { return ex["sportTrunk"].truthy ? 7 : 8 }
        if ex["sportTrunk"].truthy || ex["movement"] == "core" || ex["area"] == "core" || cat == "core" { return 7 }
        let compound = ["main_strength", "secondary_strength", "calisthenics", "calisthenics_progression", "power"].contains(cat)
            || (!le.truthy && ["squat", "hinge", "push", "pull", "lunge", "carry"].contains(ex["movement"].text))
        if compound { return 5 }
        let order = c("SESSION_ISOLATION_ORDER").strs
        if let i = order.firstIndex(of: ex["area"].text) { return 6 + Double(i) / 40 }
        return 6.5
    }
    func orderSessionExercises(_ list: [PV]) -> [PV] {
        if list.count < 2 { return list }
        struct Unit { var items: [PV]; var rank: Double; var at: Int }
        var units: [Unit] = []; var byGroup: [String: Int] = [:]
        for (i, ex) in list.enumerated() {
            let g = ex["supersetGroup"]
            if g.truthy, let u = byGroup[g.text] { units[u].items.append(ex); units[u].rank = min(units[u].rank, sessionOrderRank(ex)); continue }
            units.append(Unit(items: [ex], rank: sessionOrderRank(ex), at: i))
            if g.truthy { byGroup[g.text] = units.count - 1 }
        }
        return units.planSorted { ($0.rank - $1.rank) != 0 ? $0.rank - $1.rank : Double($0.at - $1.at) }.flatMap { $0.items }
    }
    func trimCandidateIndex(_ exercises: [PV], _ topGoalType: String?, _ prefersPower: Bool, floor: [String: Double]?, weekSets: ((String) -> Double)?) -> Int {
        var order = (c("TRIM_ORDER_BY_GOAL")[topGoalType ?? ""].isArr ? c("TRIM_ORDER_BY_GOAL")[topGoalType!] : c("TRIM_ORDER_DEFAULT")).arr
        if prefersPower, let i = order.firstIndex(of: "power") { order.remove(at: i); order.insert("power", at: max(0, order.count - 1)) }
        var remaining: [String: Int] = [:]
        for ex in exercises { remaining[trimGroupOf(ex), default: 0] += 1 }
        var pick = -1, pickRank = Double.infinity, pickCount = -1
        let n = Double(order.count)
        for (i, ex) in exercises.enumerated() {
            if ex["goalNamed"].truthy || ex["isSkillWork"].truthy || ex["sportWork"].truthy { continue }
            if ex["isMainLift"].truthy && !ex["isPowerLead"].truthy { continue }
            let group = trimGroupOf(ex)
            let majorLast = !ex["armFloor"].truthy && Plan.trimMajorAreas.contains(ex["area"].text) && ex["movement"] != "isolation"
                && exercises.enumerated().filter { $0.offset != i && $0.element["area"] == ex["area"] }.isEmpty
            let compoundish = ex["movement"] != "isolation" && group != "isolation"
            let planned = !ex["armFloor"].truthy && ex["plannedPattern"].truthy && compoundish
            var floorKeeps = false
            if !ex["armFloor"].truthy, let f = floor, let need = f[ex["area"].text], let ws = weekSets {
                floorKeeps = ws(ex["area"].text) - ex["sets"].n0 < need
            }
            let rank: Double = ex["skippedForInjury"].truthy ? -1 : planned ? n + 4 : majorLast ? n + 3 : floorKeeps ? n + 2.5
                : ex["armFloor"].truthy ? n + 1 + (1 - min(9, ex["floorRank"].n0) / 10) : trimRankIn(order, group)
            let count = remaining[group] ?? 0
            if rank < pickRank || (rank == pickRank && count > pickCount) { pickRank = rank; pickCount = count; pick = i }
        }
        return pick
    }
    func shaveOneSet(_ exercises: inout [PV]) -> Bool {
        let floor = cn("TRIM_SET_FLOOR")
        let can = exercises.indices.filter { !exercises[$0]["skippedForInjury"].truthy && exercises[$0]["sets"].n0 > floor }
        if can.isEmpty { return false }
        let sorted = can.planSorted { x, y in
            let mx = (exercises[x]["isMainLift"].truthy || exercises[x]["goalNamed"].truthy) ? 1.0 : 0
            let my = (exercises[y]["isMainLift"].truthy || exercises[y]["goalNamed"].truthy) ? 1.0 : 0
            return (mx - my) != 0 ? mx - my : exercises[y]["sets"].number - exercises[x]["sets"].number
        }
        exercises[sorted[0]]["sets"] = PV(exercises[sorted[0]]["sets"].number - 1)
        return true
    }

    // MARK: volume gaps
    struct GapArgs {
        var tag: String; var onlyArea: String? = nil; var weekSetsByArea: [String: Double]; var daysRemaining: Int; var goalType: String?
        var maxPicks: Int; var emphasisAreas: [String]; var blockPhase: String?; var bodyweightOnly: Bool
        var weekRotationIndex: Int; var blockProgressionFactor: Double; var growthBlock: Bool
        var flags: PV = [:]
        /// The day's lifts so far by primary area: a third lift for one area is not picked (audit finding 5).
        var dayAreaCounts: [String: Int] = [:]
        /// Whether the week has room for three sets of a lift, and the kinds of lift the day has.
        var room: ((PV) -> Bool)? = nil
        var dayFamilies: Set<String> = []
    }
    func selectVolumeGapAccessories(_ a: GapArgs, usedNames: inout Set<String>, directPicksByArea: inout [String: Int]) -> [PV] {
        let VL = c("VOLUME_LANDMARKS")
        let candidateAreas = a.onlyArea.map { [$0] } ?? (c("TAG_TO_AREAS")[a.tag].isArr ? c("TAG_TO_AREAS")[a.tag].strs : c("TAG_TO_AREAS")["full_body"].strs)
        let emphasis = Set(a.emphasisAreas)
        let phase = a.blockPhase ?? "accumulation"
        let expCapV = c("EXPERIENCE_WEEKLY_SETS_MAX")[currentExperience ?? ""]
        let expCap: Double? = expCapV.truthy ? expCapV.number : nil
        let bpf = a.blockProgressionFactor == 0 ? 1 : a.blockProgressionFactor
        func rawTarget(_ area: String) -> Double? {
            let lm = VL[area]
            guard lm.truthy else { return nil }
            if Plan.optionalVolumeAreas.contains(area) && !emphasis.contains(area) && a.onlyArea == nil { return nil }
            let mev = lm["mev"].number, mavLow = lm["mavLow"].number, mavHigh = lm["mavHigh"].number
            if phase == "deload" { return mev }
            func eased(_ t: Double) -> Double { bpf < 1 ? max(mev, jsRoundD(t * bpf)) : t }
            if emphasis.contains(area) { return eased(phase == "intensification" ? mavHigh : mavLow) }
            let bump = min(1.20, bpf)
            func bumped(_ t: Double) -> Double { max(mev, min(mavHigh, jsRoundD(t * bump))) }
            if a.goalType == "hypertrophy" { return phase == "intensification" ? eased(mavHigh) : bumped(mavLow) }
            if a.growthBlock { return bumped(mavLow) }
            return mev
        }
        func target(_ area: String) -> Double? {
            guard let raw = rawTarget(area) else { return nil }
            guard let cap = expCap else { return raw }
            let mev = VL[area]["mev"].number
            return max(mev <= cap ? mev : cap, min(raw, cap))
        }
        let directFloor: [String: Int] = ["biceps": 2, "triceps": 2, "core": 2, "lower_back": 2, "hips": 2, "forearms": 1, "neck": 1, "calves": 2]
        let pools = c("GOAL_EMPHASIS_POOLS")
        struct Gap { var area: String; var gap: Double; var rank: Double }
        var gaps: [Gap] = []
        for area in candidateAreas {
            guard let t = target(area) else { continue }
            if a.onlyArea == nil && (a.dayAreaCounts[area] ?? 0) >= 2 { continue }
            let current = a.weekSetsByArea[area] ?? 0
            var gap = t - current
            let floorShort = directFloor[area] != nil && (directPicksByArea[area] ?? 0) < directFloor[area]!
            if floorShort && gap <= 0 { gap = 0.5 }
            if gap <= 0 { continue }
            let below = VL[area].truthy && current < VL[area]["mev"].number
            let floorOnly = floorShort && (t - current) <= 0
            let inPool = !pools[a.goalType ?? ""].truthy || pools[a.goalType!].strs.contains(area)
            gaps.append(Gap(area: area, gap: gap, rank: gap + (below ? 1000 : 0) + (floorOnly ? 800 : 0) + (emphasis.contains(area) ? 500 : 0) + (inPool ? cn("GOAL_POOL_PRIORITY") : 0)))
        }
        gaps = gaps.planSorted { $1.rank - $0.rank }
        var picks: [PV] = []
        let excluded = c("ACCESSORY_EXCLUDED_CATEGORIES").strs
        let tierField = c("GOAL_TIER_FIELD")[a.goalType ?? ""].str ?? "hypertrophyTier"
        let trimOrder = (c("TRIM_ORDER_BY_GOAL")[a.goalType ?? ""].isArr ? c("TRIM_ORDER_BY_GOAL")[a.goalType!] : c("TRIM_ORDER_DEFAULT")).arr
        for g in gaps {
            if picks.count >= a.maxPicks { break }
            struct Opt { var id: String; var ex: PV; var rank: Double }
            var options = libIds.compactMap { id -> Opt? in
                let ex = lib[id]
                guard ex["area"] == .str(g.area), !excluded.contains(ex["category"].text) else { return nil }
                if a.bodyweightOnly && !isBodyweightExercise(ex) { return nil }
                if movementAlreadyUsed(ex, usedNames) { return nil }
                if let room = a.room, !room(ex) { return nil }
                let r = c("HYPERTROPHY_TIER_RANK")[ex[tierField].text].n0 + (ex["longLengthBias"].truthy ? 0.75 : 0)
                    + c("CATEGORY_VALUE")[ex["category"].text].n0 + trimRankIn(trimOrder, trimGroupOf(["exerciseId": .str(id)])) * cn("TRIM_SURVIVAL_STEP")
                return Opt(id: id, ex: ex, rank: r)
            }.planSorted { $1.rank - $0.rank }
            if options.isEmpty { continue }
            func soft(_ keep: (Opt) -> Bool) { let k = options.filter(keep); if !k.isEmpty { options = k } }
            if !a.dayFamilies.isEmpty {
                let fresh = options.filter { o in Plan.liftFamily(o.ex["name"].text).map { !a.dayFamilies.contains($0) } ?? true }
                if !fresh.isEmpty { options = fresh }
            }
            if currentExperience != "advanced" { soft { $0.ex["difficulty"] != "advanced" } }
            if g.area == "calves" && !usedNames.contains(where: { PlanRX.test("calf raise", $0, i: true) && !PlanRX.test("seated", $0, i: true) }) {
                soft { !PlanRX.test("seated", $0.ex["name"].or("").text, i: true) }
            }
            let turn = rotationTurnIndex(a.weekRotationIndex)
            let firstOfArea = (directPicksByArea[g.area] ?? 0) == 0
            let pinned = firstOfArea ? options.filter { pinnedExercises.contains($0.id) } : []
            let subs = firstOfArea && pinned.isEmpty ? Array(Set(options.flatMap { $0.ex["subGroups"].strs })).sorted() : []
            func contenders(_ t: Int) -> [Opt] {
                var pool = options
                if !pinned.isEmpty { pool = pinned }
                else if subs.count >= 2 {
                    let sg = subs[((t % subs.count) + subs.count) % subs.count]
                    let inTurn = options.filter { $0.ex["subGroups"].count == 0 || $0.ex["subGroups"].strs.contains(sg) }
                    if !inTurn.isEmpty { pool = inTurn }
                }
                let top = pool[0].rank
                var cs = pool.filter { top - $0.rank <= 1.0 + 1e-9 }
                if cs.count < 3 { cs = Array(pool.filter { top - $0.rank <= 2.0 + 1e-9 }.prefix(3)) }
                return cs
            }
            var chosen: Opt? = nil
            var t = JS.int((Double(turn) / 52).rounded(.down)) * 52
            while t <= turn {
                let cs = contenders(t)
                func at(_ k: Int) -> Opt { cs[(((t + k) % cs.count) + cs.count) % cs.count] }
                var pk = at(0)
                if let ch = chosen, pinned.isEmpty, cs.count > 1, ch.id == pk.id { pk = at(1) }
                chosen = pk
                t += 1
            }
            let ch = chosen!
            let candidate: PV = ["name": ch.ex["name"], "area": ch.ex["area"], "secondaryArea": ch.ex["secondaryArea"].or(""),
                                 "movement": ch.ex["movement"].or(""), "exerciseId": .str(ch.id)]
            var safeOpt = applyInjurySafety(candidate, a.flags)
            if safeOpt == nil {
                let flag = a.flags[candidate["movement"].text]
                if flag.truthy && isSpinePart(flag["part"]), var alt = findSpineNeutralAlt(candidate, a.flags, usedNames) {
                    alt["substitutionNote"] = .str("\(candidate["name"].text) removed (\(flag["part"].text) flagged high) — spine-neutral variant substituted")
                    safeOpt = alt
                }
            }
            guard var safe = safeOpt else { continue }
            markMovementUsed(ch.ex, &usedNames)
            usedNames.insert(safe["name"].text)
            if safe["area"].truthy { directPicksByArea[safe["area"].text, default: 0] += 1 }
            safe["_gapArea"] = .str(g.area)
            safe["_gapSize"] = PV(planR10(g.gap))
            picks.append(safe)
        }
        return picks
    }
    func majorWeeklyFloor(_ goalType: String?, _ isDeload: Bool, _ liftMinutes: Double) -> [(String, Double)] {
        let cap = c("EXPERIENCE_WEEKLY_SETS_MAX")[currentExperience ?? ""]
        return c("MAJOR_WEEKLY_FLOOR_AREAS").strs.map { a in
            let lm = c("VOLUME_LANDMARKS")[a]
            var n = isDeload ? lm["mev"].number : (goalType == "hypertrophy" && liftMinutes >= cn("MAJOR_FLOOR_FULL_MINUTES")) ? lm["mavLow"].number : lm["mev"].number
            if cap.truthy { n = min(n, cap.number) }
            return (a, n)
        }
    }
    func smallMuscleFloor(_ goalType: String?, _ isDeload: Bool, _ liftMinutes: Double, _ priorities: [String] = []) -> [(String, Double)] {
        if !priorities.isEmpty {
            let list = liftMinutes < 160 ? Array(priorities.prefix(3)) : priorities
            return list.enumerated().map { (i, a) in (a, isDeload ? 3 : liftMinutes >= 240 ? 6 : liftMinutes >= 160 ? (i < 2 ? 6 : 3) : 3) }
        }
        let arm = cn("ARM_FLOOR_DIRECT_SETS")
        if goalType == "hypertrophy" && !isDeload {
            // Calves and abs too from 160 lifting minutes a week (2026-12-21; audit finding 6).
            if liftMinutes >= 160 { return [("biceps", arm), ("triceps", arm), ("side_delts", 6), ("rear_delts", 3), ("glutes", 3)] + (webRules ? [] : [("calves", 3), ("core", 3)]) }
            return [("biceps", 3), ("triceps", 3), ("side_delts", 3)]
        }
        return liftMinutes >= 160 ? [("biceps", 3), ("triceps", 3), ("side_delts", 3), ("glutes", 3)] + (webRules ? [] : [("rear_delts", 3), ("calves", 3), ("core", 3)]) : [("biceps", 3), ("triceps", 3)]
    }

    // MARK: the program
    func generateStrengthProgram(_ sessionsPerWeek: Int, _ splitType: String, _ includeBulletproofing: Bool, _ forcedDates: [String],
                                 _ volumeWaveNote: String?, _ focusSequence: [String], _ comboDates: Set<String>, _ explicitDayTags: [String]?,
                                 _ blockPhase: String?, _ blockType: String?) -> (placed: Int, splitLabel: String) {
        refreshMobilityQualityTally()
        let dayTags = explicitDayTags ?? splitTags(splitType, sessionsPerWeek)
        let emptyDates = forcedDates
        if emptyDates.isEmpty { return (0, splitLabel(splitType)) }
        let goals = currentGoals()
        let goalList = goals?["list"].arr ?? []
        let goalLift = goalNamedLift(goalList)
        var goalLiftDays = 0.0
        let goalLiftMax = 2.0   // GOAL_LIFT_MAX_DAYS
        let skillGoals = goals?["skillGoals"].arr ?? []
        // Only skills ticked "Working on"; an unticked one keeps its level on file but is not programmed.
        let exerciseGoals = skillGoals.filter { $0["category"] == "exercise" && !$0["isMaintenance"].truthy }
        let mobilityGoals = skillGoals.filter { $0["category"] == "mobility" && !$0["isMaintenance"].truthy }
        var sessionLength = 45.0, multiSessionOk = false, finishersPref = true, growthPref = false
        if let s = setup() {
            let v = parseIntJS(s["sessionLength"]); sessionLength = v.isNaN || v == 0 ? 45 : v
            multiSessionOk = s["multiSessionOk"].truthy
            finishersPref = s["finishers"] != .bool(false)
            growthPref = webRules && s["growth"].truthy   // the box was cut: spare time goes to untrained muscles anyway
        }
        // Each day's own length where Program gives one (lengthOn); else the one length for all.
        let weekLength = sessionLength
        func lenOn(_ d: String) -> Double { lengthOn(d, weekLength) }
        var companionGoals: [PV] = includeBulletproofing ? getOrCreateAutoMobilityGoal() : []
        for k in companionGoals.indices { companionGoals[k]["_testReady"] = .bool(isTestReady(companionGoals[k])) }
        let companionNeeded = includeBulletproofing ? getMobilityDomainsNeedingWork(companionGoals.map { $0["skill"].text }) : []
        let companionLoadedROM: PV = includeBulletproofing ? recentLoadedROMCoverage() : [:]
        // The whole week's choice; each stage below sets it to the day it is working on.
        var equipment = equipmentPrefs()
        let te = timeEfficiencyPrefs()

        var weekSetsByArea: [String: Double] = [:]
        var weekUsed = Set<String>()
        let topGoalType = goalList.first?["type"].str
        let powerGoals = goalList.filter(goalWantsPower)
        let BT = c("BLOCK_TYPES")
        let powerBlock = blockType.map { BT[$0]["powerLead"].truthy } ?? false
        let hypertrophyFirst = topGoalType == "hypertrophy"
        let wantsPowerLead = !hypertrophyFirst && (!powerGoals.isEmpty || powerBlock)
        let powerLeadIsPrimary = powerBlock || (goalList.first.map(goalWantsPower) ?? false)
        let powerLeadDayMax: Double = powerLeadIsPrimary ? .infinity : (powerGoals.contains { $0["power"].truthy } ? .infinity : cn("POWER_LEAD_SECONDARY_DAYS"))
        var powerLeadDays = 0.0
        var powerUsed = Set<String>()
        let bt: PV = blockType.map { BT[$0] } ?? .undef
        /* Each sport on puts its own work on every lift day: one fast movement from its power list and one
           from its prehab list, cycling through each; with two sports the lists are dealt alternately. */
        let sportsForWeek = activeSports()
        func interleave(_ lists: [[String]]) -> [String] {
            var out: [String] = []
            var i = 0
            while lists.contains(where: { i < $0.count }) {
                for l in lists where i < l.count && !out.contains(l[i]) { out.append(l[i]) }
                i += 1
            }
            return out
        }
        let sportPowerIds = interleave(sportsForWeek.map { $0.def["power"].arr.map(\.text) })
        let sportPrehabIds = interleave(sportsForWeek.map { $0.def["prehab"].arr.map(\.text) })
        func sportKeyFor(_ id: String) -> String {
            sportsForWeek.first { $0.def["power"].arr.contains(.str(id)) || $0.def["prehab"].arr.contains(.str(id)) }?.key ?? "sport"
        }
        let golfOn = !sportPowerIds.isEmpty
        var golfRotIdx = 0, sportPrehabIdx = 0
        let finishersWanted = bt["finishersAll"].truthy || (finishersPref && !bt["maxLiftDays"].truthy)
        var finisherIdx = 0
        let condSkill = condSwingKnown()
        let emphasisAreas = blockEmphasisAreas(topGoalType, today)
        let isDeloadThisWeek = blockPhase == "deload" || isDeloadWeek(forcedDates.first ?? today)
        let effectiveBlockPhase = isDeloadThisWeek ? "deload" : (blockPhase ?? "accumulation")
        let VS = c("VOLUME_SPLIT")
        func creditSets(_ ex: PV, _ sets: PV) {
            if ex["skippedForInjury"].truthy { return }
            let n = sets.isNullish ? c("WORKOUT_TIME_ESTIMATE")["strength"]["defaultSetsByCategory"]["default"].number : sets.number
            if ex["area"].truthy { weekSetsByArea[ex["area"].text, default: 0] += n * (ex["secondaryArea"].truthy ? VS["primary"].number : 1.0) }
            if ex["secondaryArea"].truthy { weekSetsByArea[ex["secondaryArea"].text, default: 0] += n * VS["secondary"].number }
        }
        let personalSets = personalSetsByCategory()
        let SECONDARY: [String: PV] = [
            "squat": ["name": "Front Squat", "area": "quads_knees", "secondaryArea": "hips", "movement": "squat"],
            "hinge": ["name": "Romanian Deadlift", "area": "hamstrings", "secondaryArea": "lower_back", "movement": "hinge"],
            "push": ["name": "Overhead Press", "area": "shoulders", "secondaryArea": "triceps", "movement": "push"],
            "pull": ["name": "Barbell Row", "area": "thoracic", "secondaryArea": "biceps", "movement": "pull"]]
        let chestRotation = ["Incline Bench Press", "Dumbbell Bench Press", "Machine Chest Press"]
        // The planned pull turns through a row, a pulldown and a one-arm row across the week
        // (2026-12-21; the old app repeated Barbell Row: audit finding 3).
        let pullRotation = ["Barbell Row", "Lat Pulldown", "Dumbbell Row"]
        func alternateLift(_ movement: String, _ cur: PV) -> PV? {
            let key = cur["name"].text.trimmingCharacters(in: .whitespaces).lowercased()
            let vars = L["VARIATION_LIBRARY"][key]
            // The plain name, so its history and its bests are found; the reason sits beside it.
            if vars.count > 0, !webRules { return ["name": vars[0], "area": cur["area"], "secondaryArea": cur["secondaryArea"], "movement": .str(movement), "substitutionNote": "Varied, so the week does not repeat a lift"] }
            if vars.count > 0 { return ["name": .str("\(vars[0].text) (varied — avoiding a repeat within the week)"), "area": cur["area"], "secondaryArea": cur["secondaryArea"], "movement": .str(movement)] }
            if let s = SECONDARY[movement], s["name"].text.lowercased() != key { return s }
            return nil
        }
        var usedMovements: [String: [String]] = [:]
        let flags = injuryMovementFlags()
        // Whole-body days are spread over the days open, first to last (2026-12-21): the old app
        // could put three back to back in a part week.
        let spreadWhole = !webRules && dayTags.count > 1 && emptyDates.count > dayTags.count && dayTags.allSatisfy { $0 == "full_body" }
        let placedDates: [String] = spreadWhole
            ? dayTags.indices.map { emptyDates[JS.int((Double($0) * Double(emptyDates.count - 1) / Double(dayTags.count - 1)).rounded())] }
            : emptyDates.count > dayTags.count
            ? dayTags.indices.map { emptyDates[JS.int((Double($0) * Double(emptyDates.count) / Double(dayTags.count)).rounded(.down))] }
            : Array(emptyDates.prefix(dayTags.count))
        let weekRotationIndex = placedDates.isEmpty ? 0 : rotationIndexFor(placedDates[0])
        var weekAreaCoverage = Set<String>()
        var directPicksByArea: [String: Int] = [:]
        let firstDate = forcedDates.first ?? today
        var ledger = loadWeekStretchLedger(weekDatesFrom(firstDate), includePlanned: true)
        let blockPos = getBlockPosition(firstDate)
        let mainLiftWeekBump = blockPos.weekInBlock >= 2 && blockPhase != "deload" && !isDeloadWeek(firstDate)
        var mainSetsByArea: [String: Double] = [:]
        let blocksCompleted = blockPos.blocksCompleted
        let step = blockProgressionFactor(blocksCompleted, blockPos.prevLength ?? blockPos.length)
        let bpf = step < 1 ? step : pow(step, Double(max(0, blocksCompleted)))
        var dayStates: [DayState] = []
        let SF = c("SESSION_FOCUS_INFO")
        var skillPlacementsThisWeek: [String: Int] = [:]

        for i in placedDates.indices {
            let date = placedDates[i], tag = dayTags[i]
            equipment = equipmentPrefs(on: date)
            let sessionLength = lenOn(date)
            let bulletproofingCap = sessionLength <= 30 ? 1 : sessionLength <= 45 ? 2 : 99
            var exercises: [PV] = []
            let isFull = tag == "full_body"
            let dayPlan = isFull ? fullBodyDayPlan(sessionsPerWeek, i, topGoalType) : DayPlan(primary: "", secondaries: [])
            var movement = isFull ? dayPlan.primary : movementForTag(tag, i, dayTags)
            let upperOhpDay = tag == "upper" && movement == "pull" && !equipment.bodyweightAll
                && ((i < focusSequence.count && !focusSequence[i].isEmpty) ? focusSequence[i] : topGoalType) == "strength"
            if upperOhpDay { movement = "push" }
            let ALT = c("ALTERNATING_TAG_MOVEMENTS")
            let pairedSecondary: String? = (!isFull && ALT[tag].isArr) ? ALT[tag].strs.first { $0 != movement } : nil
            var mainLift: PV?
            if isFull {
                mainLift = preferredLift(movement)
                    ?? { let d = c("MAIN_LIFT_DEFAULTS")[movement == "squat" ? "lower" : movement]; return d.truthy ? d : nil }()
                    ?? SECONDARY[movement]
            } else if upperOhpDay { mainLift = SECONDARY["push"] }
            else { mainLift = mainLiftForTag(tag, movement, goalList) }
            if let ml = mainLift, usedMovements[movement]?.contains(ml["name"].text) == true, let alt = alternateLift(movement, ml) { mainLift = alt }
            if let gl = goalLift, gl["category"] != "isolation", gl["movement"] == .str(movement), goalLiftDays < goalLiftMax {
                mainLift = ["name": gl["name"], "area": gl["area"], "secondaryArea": gl["secondaryArea"], "movement": gl["movement"], "exerciseId": gl["exerciseId"], "goalNamed": true]
                goalLiftDays += 1
            }
            if equipment.bodyweightAll, let ml = mainLift {
                let t = guessTags(ml["name"].text)
                let le = t["exerciseId"].truthy ? lib[t["exerciseId"].text] : .undef
                if le.truthy && !isBodyweightExercise(le) {
                    let BW = c("BODYWEIGHT_MAIN_LIFTS")
                    let sub = BW[movement].truthy ? BW[movement] : BW[c("TAG_TO_MOVEMENT")[tag].text]
                    if sub.truthy { mainLift = !webRules && !pullupBar && sub["movement"] == "pull" ? Plan.floorPull : sub }
                }
            }
            if wantsPowerLead && powerLeadDays < powerLeadDayMax {
                let lead = powerLeadForMovement(movement, bodyweightOnly: equipment.bodyweightAll, usedNames: powerUsed, weekRotationIndex: weekRotationIndex)
                    ?? powerLeadForMovement(movement, bodyweightOnly: equipment.bodyweightAll, usedNames: nil, weekRotationIndex: weekRotationIndex)
                if let l = lead, var safeLead = applyInjurySafety(l, flags) {
                    safeLead["isMainLift"] = true; exercises.append(safeLead); powerLeadDays += 1; powerUsed.insert(safeLead["name"].text)
                }
                if powerBlock && !golfOn {
                    let second = secondBallisticFor(movement, bodyweightOnly: equipment.bodyweightAll, usedNames: powerUsed, weekRotationIndex: weekRotationIndex)
                        ?? secondBallisticFor(movement, bodyweightOnly: equipment.bodyweightAll, usedNames: nil, weekRotationIndex: weekRotationIndex)
                    if let sc = second, var safeSecond = applyInjurySafety(sc, flags), !safeSecond["skippedForInjury"].truthy, !exercises.contains(where: { $0["name"] == safeSecond["name"] }) {
                        safeSecond["isMainLift"] = true; exercises.append(safeSecond); powerUsed.insert(safeSecond["name"].text)
                    }
                }
            }
            var dayGoalLift: PV? = nil
            if let gl = goalLift, gl["movement"] != .str(movement), goalLiftDays < goalLiftMax, c("TAG_TO_AREAS")[tag].strs.contains(gl["area"].text) {
                if let safe = applyInjurySafety(gl, flags), !safe["skippedForInjury"].truthy { dayGoalLift = safe }
            }
            func placeGoalLift() {
                guard let g = dayGoalLift else { return }
                if !exercises.contains(where: { $0["name"] == g["name"] }) { exercises.append(g); goalLiftDays += 1 }
                dayGoalLift = nil
            }
            if dayGoalLift?["category"] == "isolation" { placeGoalLift() }
            if let ml = mainLift {
                if var safe = applyInjurySafety(ml.with(["movement": .str(movement)]), flags) {
                    safe["isMainLift"] = true
                    exercises.append(safe)
                    usedMovements[movement, default: []].append(ml["name"].text)
                } else {
                    let flag = flags[movement]
                    var alt: PV? = nil
                    if isSpinePart(flag["part"]) { alt = findSpineNeutralAlt(ml.with(["movement": .str(movement)]), flags, Set(usedMovements.values.flatMap { $0 })) }
                    if var a = alt {
                        a["isMainLift"] = true
                        a["substitutionNote"] = .str("\(ml["name"].text) removed (\(flag["part"].text) flagged high) — spine-neutral variant substituted")
                        exercises.append(a)
                        usedMovements[movement, default: []].append(a["name"].text)
                    } else {
                        exercises.append(["name": .str("\(movement) pattern skipped — \(flag["part"].text) flagged high irritability, avoid loading directly today"), "area": "", "secondaryArea": "", "movement": "", "skippedForInjury": true])
                    }
                }
            }
            /* The sport's work, straight after the main lift; matched to the day's half where the list allows. */
            let dayHalf: String? = (tag == "lower" || tag == "legs") ? "lower" : (tag == "upper" || tag == "push" || tag == "pull") ? "upper" : nil
            func halfOf(_ l: PV) -> String? {
                if l["movement"] == "core" || l["area"] == "core" { return nil }
                return (["squat", "lunge", "hinge"].contains(l["movement"].text) || c("LOWER_BODY_AREAS").strs.contains(l["area"].text)) ? "lower" : "upper"
            }
            func addSportWork(_ ids: [String], _ start: Int, _ prehab: Bool = false) -> Int {
                func fits(_ id: String) -> Bool { dayHalf == nil || !lib[id].truthy || [nil, dayHalf].contains(halfOf(lib[id])) }
                let anyFits = ids.contains(where: fits)
                for k in 0..<ids.count {
                    let id = ids[(start + k) % ids.count]
                    let l = lib[id]
                    if !l.truthy || exercises.contains(where: { $0["name"] == l["name"] }) { continue }
                    if anyFits && !fits(id) { continue }
                    if equipment.bodyweightAll && !isBodyweightExercise(l) { continue }
                    let ex: PV = ["name": l["name"], "area": l["area"], "secondaryArea": l["secondaryArea"], "movement": l["movement"], "exerciseId": .str(id),
                                  "sportWork": .str(sportKeyFor(id)), "sportPrehab": .bool(prehab),
                                  "sportTrunk": .bool(!prehab && l["category"] != "power" && (l["movement"] == "core" || l["area"] == "core"))]
                    if let safe = applyInjurySafety(ex, flags), !safe["skippedForInjury"].truthy { exercises.append(safe); return (start + k + 1) % ids.count }
                }
                return start
            }
            if !sportPowerIds.isEmpty && !hypertrophyFirst { golfRotIdx = addSportWork(sportPowerIds, golfRotIdx) }
            if !sportPrehabIds.isEmpty && ["lower", "legs", "full_body"].contains(tag) { sportPrehabIdx = addSportWork(sportPrehabIds, sportPrehabIdx, true) }
            var secondaryMovements = isFull ? dayPlan.secondaries : (pairedSecondary.map { [$0] } ?? [])
            if tag == "upper" && !equipment.bodyweightAll {
                let lead = exercises.first { $0["isMainLift"].truthy && !$0["isPowerLead"].truthy && !$0["skippedForInjury"].truthy }
                let leadName = (lead ?? mainLift ?? [:])["name"].or("").text
                let hasFlatPress = movement == "push" && !PlanRX.test(c("UPPER_VERTICAL_PRESS_RE"), leadName)
                let hasRow = movement == "pull" && !PlanRX.test(c("UPPER_VERTICAL_PULL_RE"), leadName)
                secondaryMovements = (hasFlatPress ? [] : ["push"]) + (hasRow ? [] : ["pull"])
            }
            for other in secondaryMovements {
                let wholeBody = isFull && dayPlan.secondaries.count >= 2
                var secondary: PV? = SECONDARY[other]
                if wholeBody && other == "push" { secondary = ["name": "Dumbbell Bench Press", "area": "chest", "secondaryArea": "triceps", "movement": "push"] }
                if tag == "upper" && other == "push" { secondary = ["name": "Incline Bench Press", "area": "chest", "secondaryArea": "triceps", "movement": "push"] }
                let BW = c("BODYWEIGHT_MAIN_LIFTS")
                if equipment.bodyweightAll && BW[other].truthy {
                    let bw = BW[other]
                    switch other {
                    case "pull" where !webRules: secondary = pullupBar ? ["name": i % 2 == 0 ? "Pull-up" : "Chin-Up", "area": "thoracic", "secondaryArea": "biceps", "movement": "pull"] : Plan.floorPull
                    case "pull": secondary = ["name": "Inverted Row", "area": "thoracic", "secondaryArea": "biceps", "movement": "pull"]
                    case "hinge": secondary = ["name": "Single-Leg Romanian Deadlift", "area": "hamstrings", "secondaryArea": "glutes", "movement": "hinge"]
                    case "squat": secondary = ["name": "Split Squat", "area": "quads_knees", "secondaryArea": "glutes", "movement": "squat"]
                    default: secondary = bw.with(["name": .str(bw["name"] == "Push-up" ? "Pike Push-up" : bw["name"].text), "area": bw["name"] == "Push-up" ? "shoulders" : bw["area"]])
                    }
                    if wholeBody && other == "push" { secondary = bw }
                }
                guard var pick = secondary else { continue }
                if !equipment.bodyweightAll && usedMovements[other]?.contains(pick["name"].text) == true {
                    var alt = alternateLift(other, pick)
                    if (wholeBody || tag == "upper") && other == "push" && (alt == nil || PlanRX.test(c("UPPER_VERTICAL_PRESS_RE"), alt!["name"].text)) {
                        let usedP = usedMovements["push"] ?? []
                        if let next = chestRotation.first(where: { !usedP.contains($0) }) { alt = ["name": .str(next), "area": "chest", "secondaryArea": "triceps", "movement": "push"] }
                    }
                    // A whole-body week's second planned press is overhead (the first stays a bench).
                    if !webRules && wholeBody && other == "push" && (usedMovements["push"] ?? []).count == 1 && !(usedMovements["push"] ?? []).contains("Overhead Press") {
                        alt = SECONDARY["push"]
                    }
                    if !webRules, other == "pull", let next = pullRotation.first(where: { !(usedMovements["pull"] ?? []).contains($0) }) {
                        let t = guessTags(next)
                        alt = ["name": .str(next), "area": t.truthy && t["primary"].truthy ? t["primary"] : "thoracic",
                               "secondaryArea": t.truthy && t["secondary"].truthy ? t["secondary"] : "biceps", "movement": "pull"]
                    }
                    if let alt { pick = alt }
                }
                guard var safeSecondary = applyInjurySafety(pick, flags) else { continue }
                if !safeSecondary["skippedForInjury"].truthy { safeSecondary["plannedPattern"] = true }
                exercises.append(safeSecondary)
                usedMovements[other, default: []].append(safeSecondary["name"].text)
            }
            placeGoalLift()
            if webRules { placeSkillWork(exerciseGoals, tag, &exercises, &skillPlacementsThisWeek) }
            else { placeOneSkill(exerciseGoals, tag, &exercises, &skillPlacementsThisWeek, week: Int(blockPos.weekInBlock), sets: sessionLength <= 30 ? 2 : 3) }
            let compArea = ["lower", "legs"].contains(tag) ? "upper" : ["upper", "push", "pull"].contains(tag) ? "lower"
                : (movement == "squat" || movement == "hinge") ? "upper" : "lower"
            if includeBulletproofing {
                let hasRunningGoal = goalList.contains { $0["type"] == "running" && !$0["isMaintenance"].truthy }
                let bpUpperDay = ["upper", "push", "pull"].contains(tag), bpLowerDay = ["lower", "legs"].contains(tag)
                let bpRegionLock = tag != "full_body"
                var accessoryPicks: [PV]? = nil
                if hasRunningGoal && !bpUpperDay {
                    let areas = (compArea == "lower" || bpLowerDay) ? ["hamstrings", "calves", "quads_knees", "hips", "ankles"] : ["shoulders", "chest", "thoracic", "biceps", "triceps"]
                    let cands = libIds.map { lib[$0] }
                        .filter { $0["runningRelevance"].truthy && $0["category"] != "power" && areas.contains($0["area"].text) }
                        .map { ex -> (PV, Double) in
                            let rr = ex["runningRelevance"]
                            let vals = [rr["durability"], rr["tendonCapacity"], rr["singleLegStrength"]].map { $0.isUndef ? Double.nan : $0.number }
                            return (ex, vals.contains { $0.isNaN } ? .nan : vals.max()!)
                        }
                        .filter { $0.1 >= 2 }
                        .planSorted { $1.1 - $0.1 }
                    let safeRunning = cands.filter { (!equipment.bodyweightAll || isBodyweightExercise($0.0)) && applyInjurySafety(["name": $0.0["name"], "movement": $0.0["movement"]], flags) != nil }
                    if !safeRunning.isEmpty {
                        accessoryPicks = safeRunning.prefix(bulletproofingCap).map { cnd in
                            let t = guessTags(cnd.0["name"].text)
                            return applyInjurySafety(["name": cnd.0["name"], "area": t.truthy ? t["primary"] : "", "secondaryArea": t.truthy ? t["secondary"] : "",
                                    "movement": t.truthy ? t["movement"] : "", "exerciseId": t.truthy ? t["exerciseId"] : .null], flags) ?? .null
                        }
                    }
                }
                if let picks = accessoryPicks { exercises.append(contentsOf: picks) }
                else {
                    let bp = L["BULLETPROOFING_LIBRARY"][compArea].arr.filter { ex in
                        if !equipment.bodyweightAll { return true }
                        let t = guessTags(ex["name"].text)
                        let le = t["exerciseId"].truthy ? lib[t["exerciseId"].text] : .undef
                        return !le.truthy || isBodyweightExercise(le)
                    }
                    let ranked = rankBulletproofingByNeed(bp.map { ex in
                        let t = guessTags(ex["name"].text)
                        return ["name": ex["name"], "area": t.truthy ? t["primary"] : "", "secondaryArea": t.truthy ? t["secondary"] : "",
                                "movement": t.truthy ? t["movement"] : "", "exerciseId": t.truthy ? t["exerciseId"] : .null]
                    })
                    var kept = 0
                    for r in ranked {
                        if !r.isInjury && (kept >= bulletproofingCap || bpRegionLock) { continue }
                        guard let safe = applyInjurySafety(r.entry, flags) else { continue }
                        exercises.append(safe); kept += 1
                    }
                }
            }
            let plannedFocus: String? = i < focusSequence.count ? focusSequence[i] : nil
            var focusNote = ""
            if let f = plannedFocus {
                let info = SF[f]
                focusNote = " — planned focus: \(info["label"].text.components(separatedBy: " — ")[0]) (\(info["repLow"].text)-\(info["repHigh"].text) reps)"
            }
            for k in exercises.indices { assignPrescription(&exercises[k], plannedFocus, personalSets) }
            if mainLiftWeekBump {
                let capV = c("EXPERIENCE_WEEKLY_SETS_MAX")[currentExperience ?? ""]
                for k in exercises.indices {
                    let e = exercises[k]
                    if !e["isMainLift"].truthy || e["isPowerLead"].truthy || e["isSkillWork"].truthy || e["skippedForInjury"].truthy || e["sets"].isNullish { continue }
                    let have = (mainSetsByArea[e["area"].text] ?? 0) + e["sets"].n0
                    if e["sets"].number >= cn("MAIN_LIFT_MAX_SETS") || (capV.truthy && have + 1 > capV.number) { continue }
                    exercises[k]["sets"] = PV(e["sets"].number + 1); exercises[k]["weekSetBump"] = true
                }
            }
            for e in exercises where e["isMainLift"].truthy && e["area"].truthy { mainSetsByArea[e["area"].text, default: 0] += e["sets"].n0 }
            for e in exercises {
                creditSets(e, e["sets"])
                if e["name"].truthy { weekUsed.insert(e["name"].text) }
                let le = e["exerciseId"].truthy ? lib[e["exerciseId"].text] : .undef
                markMovementUsed(le.truthy ? le : e, &weekUsed)
            }
            dayStates.append(DayState(i: i, date: date, tag: tag, exercises: exercises, plannedFocus: plannedFocus, focusNote: focusNote, compArea: compArea))
        }

        // What the Muscles page will count for the week so far, and the top of each muscle's range there.
        var countNow: (String) -> Double = { area in
            dayStates.reduce(0) { acc, st in acc + st.exercises.reduce(0) { a, ex in
                a + (ex["skippedForInjury"].truthy ? 0 : ex["sets"].n0 * (MuscleCredit.shares(name: ex["name"].text, area: ex["area"].text, second: ex["secondaryArea"].text).first { $0.area == area }?.part ?? 0))
            } }
        }
        func hasRoom(_ ex: PV) -> Bool {
            MuscleCredit.shares(name: ex["name"].text, area: ex["area"].text, second: ex["secondaryArea"].text).allSatisfy { s in
                let top = c("VOLUME_LANDMARKS")[s.area]["mavHigh"]
                return s.part < 1 || !top.truthy || countNow(s.area) + 3 <= top.number
            }
        }
        func gapArgs(tag: String, onlyArea: String?, weekSets: [String: Double], daysRemaining: Int, goalType: String?, emphasis: [String], phase: String, on st: [PV] = []) -> GapArgs {
            var g = GapArgs(tag: tag, onlyArea: onlyArea, weekSetsByArea: weekSets, daysRemaining: daysRemaining, goalType: goalType, maxPicks: 1,
                    emphasisAreas: emphasis, blockPhase: phase, bodyweightOnly: equipment.bodyweightAll, weekRotationIndex: weekRotationIndex,
                    blockProgressionFactor: bpf, growthBlock: growthPref, flags: flags)
            if !webRules { g.room = hasRoom }
            if !webRules { g.dayFamilies = Set(st.filter { !$0["skippedForInjury"].truthy }.compactMap { Plan.liftFamily($0["name"].text) }) }
            return g
        }
        func goalTypeFor(_ st: DayState) -> String? { st.plannedFocus.flatMap { c("FOCUS_TO_GOAL_TYPE")[$0].str } ?? topGoalType }
        // The Swift app diverges from the old app here on the owner's request (2026-12-20): more
        // picks a day at 45 min and under (the old app's 8 / 5 / 3 / 2), the time check below
        // trims what does not fit. 60 min and up are as the old app.
        func maxPicks(_ len: Double) -> Int { len >= 75 ? 8 : len >= 45 ? 5 : len >= 30 ? 4 : 3 }
        let picksFor = dayStates.map { maxPicks(lenOn($0.date)) }
        var picksSoFar = dayStates.map { _ in 0 }
        for _ in 0..<(picksFor.max() ?? maxPicks(sessionLength)) {
            var any = false
            for d in dayStates.indices {
                if picksSoFar[d] >= picksFor[d] { continue }
                let st = dayStates[d]
                equipment = equipmentPrefs(on: st.date)
                var ga = gapArgs(tag: st.tag, onlyArea: nil, weekSets: weekSetsByArea, daysRemaining: dayStates.count - d,
                                 goalType: goalTypeFor(st), emphasis: emphasisAreas, phase: effectiveBlockPhase, on: st.exercises)
                if !webRules { for e in st.exercises where e["area"].truthy && !e["skippedForInjury"].truthy { ga.dayAreaCounts[e["area"].text, default: 0] += 1 } }
                let picks = selectVolumeGapAccessories(ga, usedNames: &weekUsed, directPicksByArea: &directPicksByArea)
                if var p = picks.first {
                    assignPrescription(&p, st.plannedFocus, personalSets)
                    st.exercises.append(p)
                    creditSets(p, p["sets"])
                    weekUsed.insert(p["name"].text)
                    let le = lib[p["exerciseId"].text]
                    markMovementUsed(le.truthy ? le : p, &weekUsed)
                    picksSoFar[d] += 1
                    any = true
                }
            }
            if !any { break }
        }

        let liftMinutes = lengthsByDay ? dayStates.reduce(0.0) { $0 + lenOn($1.date) } : Double(dayStates.count) * (sessionLength == 0 ? 60 : sessionLength)
        let majorFloor = majorWeeklyFloor(topGoalType, effectiveBlockPhase == "deload", liftMinutes)
        let majorFloorDict = Dictionary(uniqueKeysWithValues: majorFloor)
        // The week's sets for a muscle as the Muscles page counts them (MuscleCredit: a squat gives
        // the hamstrings nothing, a row gives the biceps half). The old app counts the list's main
        // muscle whole and its second at half.
        func weekSetsOf(_ area: String) -> Double {
            dayStates.reduce(0) { acc, st in acc + st.exercises.reduce(0) { a, ex in
                if !ex.truthy || ex["skippedForInjury"].truthy { return a }
                let n = ex["sets"].n0
                if !webRules {
                    return a + n * (MuscleCredit.shares(name: ex["name"].text, area: ex["area"].text, second: ex["secondaryArea"].text).first { $0.area == area }?.part ?? 0)
                }
                return a + (ex["area"] == .str(area) ? n : 0) + (ex["secondaryArea"] == .str(area) ? n * VS["secondary"].number : 0)
            } }
        }
        func slack(_ st: DayState) -> Double {
            let sessionLength = lenOn(st.date)
            return sessionLength - (strengthMinutes(st.exercises, st.plannedFocus, personalSets, sessionLength) ?? 0)
        }
        let floorPhase = effectiveBlockPhase == "deload" ? "accumulation" : effectiveBlockPhase
        for (area, need) in majorFloor {
            var guardN = 0
            while guardN < 3 && weekSetsOf(area) < need {
                guardN += 1
                func inArea(_ st: DayState) -> Int { st.exercises.filter { $0["area"] == .str(area) }.count }
                let eligible = dayStates.filter { c("TAG_TO_AREAS")[$0.tag].strs.contains(area) }
                    .planSorted { a, b in Double(inArea(a) - inArea(b)) != 0 ? Double(inArea(a) - inArea(b)) : slack(b) - slack(a) }
                guard let st = eligible.first else { break }
                equipment = equipmentPrefs(on: st.date)
                let picks = selectVolumeGapAccessories(gapArgs(tag: "full_body", onlyArea: area, weekSets: [area: 0], daysRemaining: 1, goalType: goalTypeFor(st), emphasis: [area], phase: floorPhase, on: st.exercises),
                                                       usedNames: &weekUsed, directPicksByArea: &directPicksByArea)
                guard var pk = picks.first else { break }
                assignPrescription(&pk, st.plannedFocus, personalSets)
                pk["majorFloor"] = true
                st.exercises.append(pk)
                creditSets(pk, pk["sets"])
                weekUsed.insert(pk["name"].text)
                let le = lib[pk["exerciseId"].text]
                markMovementUsed(le.truthy ? le : pk, &weekUsed)
            }
        }
        let priorities = priorityMuscles()
        let armFloor = smallMuscleFloor(topGoalType, effectiveBlockPhase == "deload", liftMinutes, priorities)
        let smallAreas = armFloor.map { $0.0 }
        func directArmSets(_ area: String) -> Double {
            dayStates.reduce(0) { acc, st in acc + st.exercises.reduce(0) { a, ex in
                let g: PV = ex["area"].truthy ? .null : guessTags(ex["name"].or("").text)
                let ar = ex["area"].truthy ? ex["area"] : (g.truthy ? g["primary"] : .undef)
                return a + (ar == .str(area) ? ex["sets"].n0 : 0)
            } }
        }
        for (area, need) in armFloor {
            var protectedSets = 0.0
            for st in dayStates {
                for k in st.exercises.indices {
                    let ex = st.exercises[k]
                    if ex["area"] == .str(area) && !ex["isMainLift"].truthy && protectedSets < need {
                        st.exercises[k]["armFloor"] = true
                        st.exercises[k]["floorRank"] = PV(smallAreas.firstIndex(of: area)!)
                        protectedSets += ex["sets"].n0
                    }
                }
            }
            var guardN = 0
            while guardN < 4 && directArmSets(area) < need {
                guardN += 1
                var eligible = dayStates.filter { c("TAG_TO_AREAS")[$0.tag].strs.contains(area) }
                if eligible.isEmpty { break }
                func armOn(_ st: DayState) -> Int { st.exercises.filter { smallAreas.contains($0["area"].text) }.count }
                func hasArea(_ st: DayState) -> Int { st.exercises.contains { $0["area"] == .str(area) } ? 1 : 0 }
                eligible = eligible.planSorted { a, b in
                    let h = Double(hasArea(a) - hasArea(b)); if h != 0 { return h }
                    let s = slack(b) - slack(a); if s != 0 && !s.isNaN { return s }
                    return Double(armOn(a) - armOn(b))
                }
                let st = eligible[0]
                let picks = selectVolumeGapAccessories(gapArgs(tag: "full_body", onlyArea: area, weekSets: [area: 0], daysRemaining: 1, goalType: goalTypeFor(st), emphasis: [area], phase: floorPhase, on: st.exercises),
                                                       usedNames: &weekUsed, directPicksByArea: &directPicksByArea)
                guard var pk = picks.first else { break }
                assignPrescription(&pk, st.plannedFocus, personalSets)
                pk["armFloor"] = true
                pk["floorRank"] = PV(smallAreas.firstIndex(of: area)!)
                st.exercises.append(pk)
                creditSets(pk, pk["sets"])
                weekUsed.insert(pk["name"].text)
                let le = lib[pk["exerciseId"].text]
                markMovementUsed(le.truthy ? le : pk, &weekUsed)
            }
        }
        if !priorities.isEmpty && effectiveBlockPhase != "deload" && Double(dayStates.count) >= cn("PRIORITY_MIN_EXPOSURES") {
            for area in priorities {
                func daysWith() -> Int { dayStates.filter { st in st.exercises.contains { $0["area"] == .str(area) && !$0["skippedForInjury"].truthy } }.count }
                var guardN = 0
                while Double(guardN) < cn("PRIORITY_MAX_EXPOSURES") && Double(daysWith()) < cn("PRIORITY_MIN_EXPOSURES") {
                    guardN += 1
                    let open = dayStates.filter { st in !st.exercises.contains { $0["area"] == .str(area) } && c("TAG_TO_AREAS")[st.tag].strs.contains(area) }
                        .planSorted { slack($1) - slack($0) }
                    guard let st = open.first else { break }
                    let picks = selectVolumeGapAccessories(gapArgs(tag: "full_body", onlyArea: area, weekSets: [area: 0], daysRemaining: 1, goalType: goalTypeFor(st), emphasis: [area], phase: effectiveBlockPhase, on: st.exercises),
                                                           usedNames: &weekUsed, directPicksByArea: &directPicksByArea)
                    guard var pk = picks.first else { break }
                    assignPrescription(&pk, st.plannedFocus, personalSets)
                    pk["armFloor"] = true
                    pk["floorRank"] = PV(priorities.firstIndex(of: area)!)
                    st.exercises.append(pk)
                    creditSets(pk, pk["sets"])
                    weekUsed.insert(pk["name"].text)
                    let le = lib[pk["exerciseId"].text]
                    markMovementUsed(le.truthy ? le : pk, &weekUsed)
                }
            }
        }

        let BTv = bt
        var weekPush = 0.0, weekPull = 0.0   // sets so far this week, by the lift's main muscle
        for st in dayStates {
            var exercises = st.exercises
            let tag = st.tag, date = st.date, i = st.i, plannedFocus = st.plannedFocus
            equipment = equipmentPrefs(on: date)
            let sessionLength = lenOn(date)
            // Two lifts a muscle a day at most, on every split (2026-12-21): a third gives its place
            // to another muscle.
            if !webRules {
                var seen: [String: [Int]] = [:]
                var k = 0
                while k < exercises.count {
                    let e = exercises[k], area = e["area"].or("").text
                    if area.isEmpty || e["skippedForInjury"].truthy || e["isPowerLead"].truthy || e["sportPrehab"].truthy { k += 1; continue }
                    if (seen[area] ?? []).count < 2 || e["isMainLift"].truthy || e["plannedPattern"].truthy || e["isSkillWork"].truthy || e["goalNamed"].truthy {
                        seen[area, default: []].append(k); k += 1; continue
                    }
                    exercises.remove(at: k)
                }
            }
            var pi = exercises.count - 1
            while pi >= 0 {
                if exercises[pi]["sportPrehab"].truthy && pi != exercises.count - 1 { exercises.append(exercises.remove(at: pi)) }
                pi -= 1
            }
            let roundEve = isGameEve(date, sportsForWeek)
            let finisherFits = finishersWanted && sessionLength >= cn("FINISHER_MIN_SESSION") && blockPhase != "deload" && !powerLeadIsPrimary
                && !exercises.contains { $0["isPowerLead"].truthy } && !comboDates.contains(date) && !roundEve
            var finisher: PV? = nil
            if finisherFits {
                let wk = JS.int((localMs(date) / (7 * 864e5)).rounded(.down))
                finisher = pickFinisher(tag, wk * 3 + finisherIdx, equipment.bodyweightAll, flags, sessionLength >= 75 ? 10 : sessionLength >= 60 ? 8 : 7, CondOpts(skill: condSkill))
                finisherIdx += 1
            }
            var supersetPairs = 0, dropSetCount = 0
            var preEstimate = strengthMinutes(exercises, plannedFocus, personalSets, sessionLength)
            // At 45 min and under, accessories pair up on their own before anything is cut (the
            // Swift app's own rule, the owner's request 2026-12-20).
            let shortDay = TimeEstimate.isShort(sessionLength)
            // Since the supersets box was cut (2026-12-21) a day of 60 min or under pairs by itself; a
            // longer day has the room and stays in single lifts.
            if te.supersets || shortDay || (!webRules && sessionLength <= 60), let pe = preEstimate, pe > sessionLength {
                supersetPairs = applySupersets(&exercises, anyAccessories: shortDay)
                preEstimate = strengthMinutes(exercises, plannedFocus, personalSets, sessionLength)
            }
            if te.dropSets, let pe = preEstimate, pe > sessionLength {
                for j in exercises.indices {
                    let ex = exercises[j]
                    if ex["skippedForInjury"].truthy || ex["isMainLift"].truthy || ex["isSkillWork"].truthy || ex["injuryFlagged"].truthy || ex["goalNamed"].truthy { continue }
                    let le = ex["exerciseId"].truthy ? lib[ex["exerciseId"].text] : .undef
                    if le.truthy && le["category"] == "isolation" { exercises[j]["dropSet"] = true; dropSetCount += 1 }
                }
            }
            var trimmed: [String] = [], trimmedEx: [PV] = []
            func clearGroup(_ g: PV) {
                for j in exercises.indices where exercises[j]["supersetGroup"] == g { exercises[j].remove("supersetGroup"); exercises[j].remove("supersetSlot") }
            }
            func refitLoop() {
                var est = strengthMinutes(exercises, plannedFocus, personalSets, sessionLength)
                while let e = est, e > sessionLength, exercises.count > 1 {
                    if exercises.count <= 2 && shaveOneSet(&exercises) { est = strengthMinutes(exercises, plannedFocus, personalSets, sessionLength); continue }
                    // A short day pairs what a cut left single before it cuts again.
                    if shortDay && applySupersets(&exercises, anyAccessories: true) > 0 { est = strengthMinutes(exercises, plannedFocus, personalSets, sessionLength); continue }
                    st.exercises = exercises   // weekSetsOf reads the day states (the same array in the app)
                    let cut = trimCandidateIndex(exercises, topGoalType, powerLeadIsPrimary, floor: majorFloorDict, weekSets: weekSetsOf)
                    if cut < 0 { break }
                    let removed = exercises.remove(at: cut)
                    if !removed["skippedForInjury"].truthy { trimmed.append(removed["name"].text); trimmedEx.append(removed) }
                    if removed["supersetGroup"].truthy { clearGroup(removed["supersetGroup"]) }
                    est = strengthMinutes(exercises, plannedFocus, personalSets, sessionLength)
                }
            }
            refitLoop()
            let firstTrimmed = trimmed.count
            var groupCounts: [String: Int] = [:], groupOrder: [String] = []
            for e in exercises where e["supersetGroup"].truthy {
                let g = e["supersetGroup"].text
                if groupCounts[g] == nil { groupOrder.append(g) }
                groupCounts[g, default: 0] += 1
            }
            for j in exercises.indices where exercises[j]["supersetGroup"].truthy && (groupCounts[exercises[j]["supersetGroup"].text] ?? 0) < 2 {
                exercises[j].remove("supersetGroup"); exercises[j].remove("supersetSlot")
            }
            let paired = exercises.filter { $0["supersetGroup"].truthy }, singles = exercises.filter { !$0["supersetGroup"].truthy }
            if !paired.isEmpty {
                let ps = paired.planSorted { a, b in
                    a["supersetGroup"] == b["supersetGroup"] ? (a["supersetSlot"] == "A1" ? -1 : 1)
                        : (a["supersetGroup"].text < b["supersetGroup"].text ? -1 : (a["supersetGroup"].text > b["supersetGroup"].text ? 1 : 0))
                }
                func leads(_ e: PV) -> Bool { e["isMainLift"].truthy || e["goalNamed"].truthy }
                exercises = singles.filter(leads) + ps + singles.filter { !leads($0) }
            }
            supersetPairs = groupCounts.values.filter { $0 >= 2 }.count
            refitLoop()
            // A short day takes back what the cuts overshot: the last lifts cut first, each paired
            // up if that is what makes it fit (the Swift app's own rule, the owner's request 2026-12-20).
            var readded = Set<Int>()
            // Longer days take back what fits too (2026-12-21), as single lifts: a cut can leave
            // five minutes or more unused.
            if shortDay || !webRules {
                var backOrder = Array(trimmedEx.indices.reversed())
                if !webRules {   // a muscle with nothing yet this week comes back first
                    st.exercises = exercises
                    let bare = backOrder.filter { trimmedEx[$0]["area"].truthy && weekSetsOf(trimmedEx[$0]["area"].text) == 0 }
                    backOrder = bare + backOrder.filter { !bare.contains($0) }
                }
                for t in backOrder {
                    var cand = trimmedEx[t]; cand.remove("supersetGroup"); cand.remove("supersetSlot")
                    if !webRules && cand["area"].truthy && exercises.filter({ $0["area"] == cand["area"] }).count >= 2 { continue }
                    var trial = exercises + [cand]
                    var e = strengthMinutes(trial, plannedFocus, personalSets, sessionLength)
                    if shortDay, let v = e, v > sessionLength, applySupersets(&trial, anyAccessories: true) > 0 { e = strengthMinutes(trial, plannedFocus, personalSets, sessionLength) }
                    if let v = e, v <= sessionLength { exercises = trial; readded.insert(t) }
                }
                if shortDay { supersetPairs = Set(exercises.compactMap { $0["supersetGroup"].str }).count }
            }
            let cutNames = trimmed.prefix(firstTrimmed).enumerated().filter { i, _ in !readded.contains(i) }.map { $0.element }
            let trimNote = cutNames.isEmpty ? "" : " — trimmed \(cutNames.joined(separator: ", ")) to fit your \(JS.str(sessionLength))min session length\(finisher != nil ? " with its finisher" : "")"
            var k = exercises.count - 1
            while k > 0 {
                let e = exercises[k]
                func fam(_ x: PV) -> String? {
                    guard x["area"].truthy, PlanRX.test("isolation", x["movement"].or("").text) else { return nil }
                    let words = x["name"].or("").text.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    return x["area"].text + "|" + words.suffix(2).joined(separator: " ")
                }
                if !e["supersetGroup"].truthy, let key = fam(e), let first = exercises.indices.first(where: { $0 < k && !exercises[$0]["supersetGroup"].truthy && fam(exercises[$0]) == key }) {
                    if !exercises[first]["sets"].isNullish && !e["sets"].isNullish {
                        exercises[first]["sets"] = PV(min(cn("ISOLATION_MERGE_MAX_SETS"), exercises[first]["sets"].n0 + e["sets"].n0))
                    }
                    exercises.remove(at: k)
                }
                k -= 1
            }
            // Pulling keeps up with pressing over the week (2026-12-21): while chest and shoulder sets
            // lead back sets, a pull on this day gains a set, taken from a press accessory when the
            // time is full.
            func setsIn(_ areas: Set<String>, _ list: [PV]) -> Double {
                list.reduce(0) { $0 + (!$1["skippedForInjury"].truthy && !$1["isPowerLead"].truthy && areas.contains($1["area"].or("").text) ? $1["sets"].n0 : 0) }
            }
            let pushAreas: Set<String> = ["chest", "shoulders"], pullAreas: Set<String> = ["thoracic", "rear_delts"]
            if !webRules {
                var turns = 0
                while turns < 4 && weekPush + setsIn(pushAreas, exercises) > weekPull + setsIn(pullAreas, exercises) {
                    turns += 1
                    guard let to = exercises.indices.first(where: { pullAreas.contains(exercises[$0]["area"].or("").text) && !exercises[$0]["skippedForInjury"].truthy
                        && !exercises[$0]["sets"].isNullish && exercises[$0]["sets"].number < 5 }) else { break }
                    var trial = exercises
                    trial[to]["sets"] = PV(trial[to]["sets"].number + 1)
                    if let m = strengthMinutes(trial, plannedFocus, personalSets, sessionLength), m <= sessionLength { exercises = trial; continue }
                    func spare(_ j: Int, _ press: Bool) -> Bool {
                        let e = exercises[j], a = e["area"].or("").text
                        return !e["isMainLift"].truthy && !e["skippedForInjury"].truthy && !e["sets"].isNullish && e["sets"].number >= 3
                            && (press ? pushAreas.contains(a) : !pullAreas.contains(a))
                    }
                    // a press accessory gives the set up first, else the day's last other accessory
                    guard let from = exercises.indices.last(where: { spare($0, true) }) ?? exercises.indices.last(where: { spare($0, false) }) else { break }
                    trial[from]["sets"] = PV(trial[from]["sets"].number - 1)
                    if let m = strengthMinutes(trial, plannedFocus, personalSets, sessionLength), m <= sessionLength { exercises = trial } else { break }
                }
            }
            let deloadApplied = blockPhase == "deload"
            if deloadApplied {
                let cut = cn("DELOAD_CUT")
                let idx = exercises.indices.filter { !exercises[$0]["sets"].isNullish }
                let before = idx.map { exercises[$0]["sets"].n0 }
                let total = before.reduce(0, +)
                let want = max(idx.isEmpty ? 0 : 1, jsRoundD(total * (1 - cut)))
                // Never down to one set (2026-12-21; audit finding 7): a lift that had two or more keeps two.
                for j in idx { let b = exercises[j]["sets"].number; exercises[j]["sets"] = PV(max(webRules ? 1 : min(b, 2), (b * (1 - cut)).rounded(.down))) }
                var now = idx.reduce(0.0) { $0 + exercises[$1]["sets"].number }
                var g = 0
                while now < want && g < 50 {
                    let m = g % idx.count
                    if exercises[idx[m]]["sets"].number < before[m] { exercises[idx[m]]["sets"] = PV(exercises[idx[m]]["sets"].number + 1); now += 1 }
                    g += 1
                }
            }
            if !deloadApplied && BTv["setsKeep"].truthy {
                for j in exercises.indices where !exercises[j]["sets"].isNullish { exercises[j]["sets"] = PV(max(1, jsRoundD(exercises[j]["sets"].number * BTv["setsKeep"].number))) }
            }
            for e in exercises { if e["area"].truthy { weekAreaCoverage.insert(e["area"].text) }; if e["secondaryArea"].truthy { weekAreaCoverage.insert(e["secondaryArea"].text) } }
            st.exercises = exercises
            weekPush += setsIn(pushAreas, exercises); weekPull += setsIn(pullAreas, exercises)
            let ordered = orderSessionExercises(applyExerciseSwaps(exercises))
            let notes = "Auto-generated — adjust weights/reps freely, this is a starting structure" + (volumeWaveNote.map { " — " + $0 } ?? "") + st.focusNote + trimNote
            sset("weekplan:\(date):am", ["type": "strength", "details": [
                "exercises": .arr(ordered), "workoutTag": .str(tag), "plannedFocus": PV(plannedFocus), "deloadApplied": .bool(deloadApplied),
                "supersetPairs": PV(supersetPairs), "dropSetCount": PV(dropSetCount),
                "densityMultiplier": PV(JS.round((supersetPairs > 0 ? cn("SUPERSET_STRESS_MULTIPLIER") : 1) * (dropSetCount > 0 ? cn("DROPSET_STRESS_MULTIPLIER") : 1) * 100) / 100),
                "blockType": PV(blockType), "finisher": finisher ?? .null, "notes": .str(notes)]])
            sset("planned_session:\(date)", ["date": .str(date), "exercises": .arr(ordered), "workoutTag": .str(tag)])
            if includeBulletproofing && !comboDates.contains(date) {
                let compDomains = st.compArea == "upper" ? ["shoulders", "chest", "scapula", "spine", "wrists", "neck"]
                    : ["ankles", "calves", "knees", "hips", "hamstrings", "adductors", "spine", "neck"]
                var args = MobilityArgs()
                args.neededDomains = companionNeeded; args.loadedROMCoverage = companionLoadedROM
                args.sessionType = "normal"; args.dayIdx = i
                args.budget = multiSessionOk ? min(sessionLength, cn("MOBILITY_SESSION_TIME_CAP")) : TimeEstimate.cooldownBudgetMin(sessionLength)
                args.integrateIndex = i; args.domainFilter = compDomains; args.bodyweightOnly = equipment.bodyweightMobility
                args.blocksThisWeek = placedDates.count; args.oneSkill = !webRules; args.week = Int(blockPos.weekInBlock)
                let built = buildMobilitySession(args, ledger: &ledger, goals: &companionGoals)
                let base = "Complementary mobility — today's strength focus is \(tag.replacingOccurrences(of: "_", with: " ", options: [], range: tag.range(of: "_"))), so mobility targets \(st.compArea) body"
                if !built.stretches.isEmpty && !multiSessionOk {
                    if var blk = sget("weekplan:\(date):am"), blk["type"] == "strength" {
                        var d = blk["details"]
                        d["cooldown"] = .arr(built.stretches); d["cooldownNote"] = .str(base)
                        blk["details"] = d
                        sset("weekplan:\(date):am", blk)
                    }
                } else if !built.stretches.isEmpty && !sexists("weekplan:\(date):pm") {
                    sset("weekplan:\(date):pm", ["type": "mobility", "details": ["stretches": .arr(built.stretches), "notes": .str(base + built.trimNote)]])
                    var spent: [(String, Double)] = []
                    func add(_ a: String, _ s: Double) { if let j = spent.firstIndex(where: { $0.0 == a }) { spent[j].1 += s } else { spent.append((a, s)) } }
                    for s in built.stretches {
                        let secs = romSecondsFor(s); if secs == 0 { continue }
                        if s["area"].truthy { add(s["area"].text, secs) }
                        for a in c("MOBILITY_SKILL_TARGET_AREAS")[s["skill"].text].strs { add(a, secs) }
                    }
                    saveStretchLedgerFor(date, spent)
                }
            }
        }

        // Weekly coverage top-ups.
        if !placedDates.isEmpty {
            let lastDate = placedDates.last!
            func noKit(_ g: PV) -> PV {
                if g["area"] == "shoulders" { return g.with(["name": "Pike Push-Up"]) }
                if g["area"] == "hamstrings" { return g.with(["name": "Single-Leg Glute Bridge", "secondaryArea": "glutes", "exerciseId": .null]) }
                return g
            }
            var fillers: [PV] = []
            if !weekAreaCoverage.contains("hamstrings") { fillers.append(["name": "Romanian Deadlift", "area": "hamstrings", "secondaryArea": "lower_back", "movement": "hinge", "exerciseId": "rdl"]) }
            if !weekAreaCoverage.contains("calves") { fillers.append(["name": "Calf Raise", "area": "calves", "secondaryArea": "", "movement": "isolation", "exerciseId": "calf_raise"]) }
            if !weekAreaCoverage.contains("shoulders") { fillers.append(["name": "Overhead Press", "area": "shoulders", "secondaryArea": "triceps", "movement": "push", "exerciseId": .null]) }
            var gi = fillers.count - 1
            while gi >= 0 {
                var g = fillers[gi]
                if equipmentPrefs().bodyweightAll { g = noKit(g) }
                let safe = applyInjurySafety(g, flags)
                let areaStem = g["area"].text.hasSuffix("s") ? String(g["area"].text.dropLast()) : g["area"].text
                let areaHit = flags.keys.contains { m in
                    let f = flags[m]
                    return f.truthy && f["irritability"] == "high" && f["part"].truthy && f["part"].text.lowercased().contains(areaStem)
                }
                if safe == nil || areaHit { fillers.remove(at: gi) } else { fillers[gi] = safe! }
                gi -= 1
            }
            let fillTags: [String: [String]] = ["calves": ["lower", "legs", "full_body"], "hamstrings": ["lower", "legs", "full_body"], "shoulders": ["upper", "push", "full_body"]]
            var blocks: [String: PV] = [:]
            for d in placedDates.sorted().reversed() { if let b = sget("weekplan:\(d):am") { blocks[d] = b } }
            func weekHas(_ area: PV) -> Bool { blocks.values.contains { $0["details"]["exercises"].arr.contains { $0.truthy && $0["area"] == area } } }
            var byDate: [String: [PV]] = [:], byOrder: [String] = []
            for g in fillers {
                if weekHas(g["area"]) { continue }
                let want = fillTags[g["area"].text]
                let d = blocks.keys.sorted().reversed().first { dd in want == nil || want!.contains(blocks[dd]!["details"]["workoutTag"].text) } ?? lastDate
                // A day at home in a gym week takes the no-equipment version, if it is safe.
                var g = g
                if someDaysAtHome && equipmentPrefs(on: d).bodyweightAll { guard let h = applyInjurySafety(noKit(g), flags) else { continue }; g = h }
                if byDate[d] == nil { byOrder.append(d) }
                byDate[d, default: []].append(g)
            }
            for fillDate in byOrder {
                guard var block = blocks[fillDate] ?? sget("weekplan:\(fillDate):am") else { continue }
                let sessionLength = lenOn(fillDate)
                var details = block["details"]
                let fillKeep = details["deloadApplied"].truthy ? (1 - cn("DELOAD_CUT")) : (BTv["setsKeep"].truthy ? BTv["setsKeep"].number : 1)
                var exs = details["exercises"].arr
                for var g in byDate[fillDate]! {
                    assignPrescription(&g, details["plannedFocus"].str, personalSets)
                    if !g["sets"].isNullish && fillKeep < 1 {
                        g["sets"] = PV(max(1, details["deloadApplied"].truthy ? (g["sets"].number * fillKeep).rounded(.down) : jsRoundD(g["sets"].number * fillKeep)))
                    }
                    exs.append(g)
                }
                let wasLoaded = blocks[fillDate] != nil
                func sync() { details["exercises"] = .arr(exs); block["details"] = details; if wasLoaded { blocks[fillDate] = block } }
                sync()
                var est = strengthMinutes(exs, details["plannedFocus"].str, personalSets, sessionLength)
                let shortFill = TimeEstimate.isShort(sessionLength)
                var fillCut: [PV] = []
                while let e = est, e > sessionLength, exs.count > 1 {
                    // A short day pairs accessories before it cuts (the owner's request 2026-12-20).
                    if shortFill && applySupersets(&exs, anyAccessories: true) > 0 { sync(); est = strengthMinutes(exs, details["plannedFocus"].str, personalSets, sessionLength); continue }
                    let list = Array(blocks.values) + (wasLoaded ? [] : [block])
                    let fillWeekSets: (String) -> Double = { area in
                        list.reduce(0) { acc, bk in acc + bk["details"]["exercises"].arr.reduce(0) { a, ex in
                            a + ((!ex.truthy || ex["skippedForInjury"].truthy) ? 0 : (ex["area"] == .str(area) ? ex["sets"].n0 : 0) + (ex["secondaryArea"] == .str(area) ? ex["sets"].n0 * VS["secondary"].number : 0))
                        } }
                    }
                    let cut = trimCandidateIndex(exs, topGoalType, powerLeadIsPrimary, floor: majorFloorDict, weekSets: fillWeekSets)
                    if cut < 0 { break }
                    let gone = exs.remove(at: cut)
                    fillCut.append(gone)
                    if shortFill && gone["supersetGroup"].truthy {
                        for j in exs.indices where exs[j]["supersetGroup"] == gone["supersetGroup"] { exs[j].remove("supersetGroup"); exs[j].remove("supersetSlot") }
                    }
                    sync()
                    est = strengthMinutes(exs, details["plannedFocus"].str, personalSets, sessionLength)
                }
                if shortFill {   // take back what the cuts overshot, as on the day itself
                    for var cand in fillCut.reversed() where !cand["skippedForInjury"].truthy {
                        cand.remove("supersetGroup"); cand.remove("supersetSlot")
                        var trial = exs + [cand]
                        var e = strengthMinutes(trial, details["plannedFocus"].str, personalSets, sessionLength)
                        if let v = e, v > sessionLength, applySupersets(&trial, anyAccessories: true) > 0 { e = strengthMinutes(trial, details["plannedFocus"].str, personalSets, sessionLength) }
                        if let v = e, v <= sessionLength { exs = trial }
                    }
                }
                details["exercises"] = .arr(orderSessionExercises(exs))
                if shortFill {
                    let pairs = Set(exs.compactMap { $0["supersetGroup"].str }).count
                    details["supersetPairs"] = PV(pairs)
                    let dropSets = details["dropSetCount"].n0
                    details["densityMultiplier"] = PV(JS.round((pairs > 0 ? cn("SUPERSET_STRESS_MULTIPLIER") : 1) * (dropSets > 0 ? cn("DROPSET_STRESS_MULTIPLIER") : 1) * 100) / 100)
                }
                details["notes"] = .str(details["notes"].or("").text + " — added to guarantee weekly hamstring/calf coverage")
                block["details"] = details
                if wasLoaded { blocks[fillDate] = block }
                sset("weekplan:\(fillDate):am", block)
                sset("planned_session:\(fillDate)", ["date": .str(fillDate), "exercises": details["exercises"], "workoutTag": details["workoutTag"]])
            }
        }

        if !mobilityGoals.isEmpty, multiSessionOk, let mobDate = placedDates.last {
            let cover = recentLoadedROMCoverage()
            var existing: [PV] = []
            if let b = sget("weekplan:\(mobDate):pm"), b["type"] == "mobility" { existing = b["details"]["stretches"].arr }
            // One skill a session: none added to a block that has one.
            let adds = webRules ? mobilityGoals : existing.contains { $0["skill"].truthy } ? [] : [mobilityGoals[max(0, Int(blockPos.weekInBlock)) % mobilityGoals.count]]
            let stretches = adds.flatMap { buildMobilitySkillStretches($0, 0, cover, "maintenance") }
            if !stretches.isEmpty { sset("weekplan:\(mobDate):pm", ["type": "mobility", "details": ["stretches": .arr(existing + stretches), "notes": "Includes skill goal progressions"]]) }
        }
        // The week balanced on the sets the Muscles page counts (the Swift app's own, 2026-12-26).
        // A muscle under its weekly minimum gets a lift: added where a day has the time, else in
        // place of an accessory for a muscle that stays in its range without it. When more are
        // short than the week can take, the first claim turns week by week, so each rotates in.
        if !webRules, effectiveBlockPhase != "deload", !placedDates.isEmpty {
            let VL = c("VOLUME_LANDMARKS"), TTA = c("TAG_TO_AREAS")
            let expCap = c("EXPERIENCE_WEEKLY_SETS_MAX")[currentExperience ?? ""]
            func floorOf(_ a: String) -> Double { var n = VL[a]["mev"].n0; if expCap.truthy { n = min(n, expCap.number) }; return n }
            var bal: [String: PV] = [:]
            for d in placedDates { if let b = sget("weekplan:\(d):am"), b["type"] == "strength", !b["details"]["planSessionId"].truthy { bal[d] = b } }
            func shares(_ ex: PV) -> [MuscleCredit.Share] {
                (!ex.truthy || ex["skippedForInjury"].truthy) ? [] : MuscleCredit.shares(name: ex["name"].text, area: ex["area"].text, second: ex["secondaryArea"].text)
            }
            func credit(_ a: String) -> Double {
                bal.values.reduce(0) { acc, b in acc + b["details"]["exercises"].arr.reduce(0) { x, ex in x + ex["sets"].n0 * (shares(ex).first { $0.area == a }?.part ?? 0) } }
            }
            countNow = credit
            var short = Plan.balanceAreas.filter { floorOf($0) > 0 && credit($0) < floorOf($0) }
            if short.count > 1 { let r = ((weekRotationIndex % short.count) + short.count) % short.count; short = Array(short[r...] + short[..<r]) }
            var moves = 0
            for area in short {
                var tries = 0
                while tries < 2 && moves < Plan.balanceMoves && credit(area) < floorOf(area) {
                    tries += 1
                    func has(_ st: DayState) -> Double { bal[st.date]!["details"]["exercises"].arr.reduce(0) { $0 + ($1["sets"].n0 * (shares($1).first { $0.area == area }?.part ?? 0)) } }
                    let days = dayStates.filter { st in bal[st.date] != nil && (TTA[st.tag].truthy ? TTA[st.tag] : TTA["full_body"]).strs.contains(area) }
                        .planSorted { a, b in has(a) - has(b) }
                    var done = false
                    for st in days {
                        var block = bal[st.date]!
                        var details = block["details"]
                        var exs = details["exercises"].arr
                        equipment = equipmentPrefs(on: st.date)
                        guard var pk = selectVolumeGapAccessories(gapArgs(tag: "full_body", onlyArea: area, weekSets: [area: 0], daysRemaining: 1, goalType: topGoalType, emphasis: [area], phase: floorPhase, on: exs),
                                                                  usedNames: &weekUsed, directPicksByArea: &directPicksByArea).first else { break }
                        if exs.contains(where: { $0["name"] == pk["name"] }) || (shares(pk).first { $0.area == area }?.part ?? 0) < 1 { continue }
                        assignPrescription(&pk, details["plannedFocus"].str, personalSets)
                        pk["balance"] = true
                        let len = lenOn(st.date)
                        if let e = strengthMinutes(exs + [pk], details["plannedFocus"].str, personalSets, len), e <= len {
                            exs.append(pk)
                        } else {
                            // In place of the accessory whose own muscle has the most to spare.
                            func spare(_ ex: PV) -> Double? {
                                if ex["isMainLift"].truthy || ex["isPowerLead"].truthy || ex["isSkillWork"].truthy || ex["goalNamed"].truthy || ex["armFloor"].truthy
                                    || ex["majorFloor"].truthy || ex["balance"].truthy || ex["supersetGroup"].truthy || ex["skill"].truthy || ex["skippedForInjury"].truthy { return nil }
                                guard let lead = shares(ex).first(where: { $0.part >= 1 })?.area, lead != area, VL[lead]["mavLow"].truthy else { return nil }
                                let left = credit(lead) - ex["sets"].n0
                                // Nothing it helps by half a set or more may fall under its own minimum for the swap.
                                for sh in shares(ex) where sh.area != lead && sh.area != area && sh.part >= 0.5 && Plan.balanceAreas.contains(sh.area) {
                                    if credit(sh.area) - ex["sets"].n0 * sh.part < min(floorOf(sh.area), credit(sh.area)) { return nil }
                                }
                                // Its own muscle keeps its minimum, and still has more than the short one will.
                                let keep = max(floorOf(lead), VL[lead]["mev"].n0)
                                return left >= keep && left >= credit(area) + ex["sets"].n0 ? left - keep : nil
                            }
                            guard let i = exs.indices.filter({ spare(exs[$0]) != nil }).max(by: { spare(exs[$0])! < spare(exs[$1])! }) else { continue }
                            if !exs[i]["sets"].isNullish { pk["sets"] = exs[i]["sets"] }
                            exs[i] = pk
                        }
                        details["exercises"] = .arr(orderSessionExercises(exs))
                        block["details"] = details
                        bal[st.date] = block
                        sset("weekplan:\(st.date):am", block)
                        sset("planned_session:\(st.date)", ["date": .str(st.date), "exercises": details["exercises"], "workoutTag": details["workoutTag"]])
                        moves += 1; done = true
                        break
                    }
                    if !done { break }
                }
            }
        }
        return (placedDates.count, splitLabel(splitType))
    }

    /// canSuperset: two accessories on antagonist areas; never a main lift, skill, goal lift, sport or flagged work.
    func canSuperset(_ a: PV, _ b: PV) -> Bool {
        if !a.truthy || !b.truthy || a["skippedForInjury"].truthy || b["skippedForInjury"].truthy { return false }
        for k in ["isMainLift", "isSkillWork", "goalNamed", "sportWork", "injuryFlagged"] where a[k].truthy || b[k].truthy { return false }
        if !a["area"].truthy || !b["area"].truthy || a["area"] == b["area"] { return false }
        if a["secondaryArea"].truthy && a["secondaryArea"] == b["area"] { return false }
        if b["secondaryArea"].truthy && b["secondaryArea"] == a["area"] { return false }
        return c("SUPERSET_ANTAGONIST")[a["area"].text].strs.contains(b["area"].text)
    }
    /// Two accessories that work different muscles and stay off each other's: what a short
    /// session pairs when no antagonist is left.
    func canPairAccessories(_ a: PV, _ b: PV) -> Bool {
        if !a.truthy || !b.truthy || a["skippedForInjury"].truthy || b["skippedForInjury"].truthy { return false }
        for k in ["isMainLift", "isSkillWork", "goalNamed", "sportWork", "injuryFlagged", "isPowerLead"] where a[k].truthy || b[k].truthy { return false }
        if !a["area"].truthy || !b["area"].truthy || a["area"] == b["area"] { return false }
        if a["secondaryArea"].truthy && (a["secondaryArea"] == b["area"] || a["secondaryArea"] == b["secondaryArea"]) { return false }
        if b["secondaryArea"].truthy && b["secondaryArea"] == a["area"] { return false }
        return true
    }
    /// Pairs lifts into supersets (A1/A2, B1/B2...): antagonists first; with `anyAccessories`
    /// (a short session), the accessories left then pair with each other too.
    func applySupersets(_ exercises: inout [PV], anyAccessories: Bool = false) -> Int {
        // Lifts already in a pair stay in it; new pairs take the next free letters.
        var taken = Set(exercises.indices.filter { exercises[$0]["supersetGroup"].truthy })
        var used = Set(exercises.compactMap { $0["supersetGroup"].str })
        var letters = Set(exercises.compactMap { $0["supersetSlot"].str?.first })
        var pairs = 0, next = used.count
        for loose in anyAccessories ? [false, true] : [false] {
            for i in exercises.indices where !taken.contains(i) {
                for j in (i + 1)..<exercises.count where !taken.contains(j) {
                    if !(loose ? canPairAccessories(exercises[i], exercises[j]) : canSuperset(exercises[i], exercises[j])) { continue }
                    var n = next + 1
                    while used.contains("ss\(n)") { n += 1 }
                    let gid = "ss\(n)"
                    var l = next
                    while letters.contains(Character(UnicodeScalar(UInt8(65 + l % 26)))) && l < next + 26 { l += 1 }
                    let letter = String(UnicodeScalar(UInt8(65 + l % 26)))
                    next += 1; pairs += 1; used.insert(gid); letters.insert(Character(letter))
                    exercises[i]["supersetGroup"] = .str(gid); exercises[i]["supersetSlot"] = .str(letter + "1")
                    exercises[j]["supersetGroup"] = .str(gid); exercises[j]["supersetSlot"] = .str(letter + "2")
                    taken.insert(i); taken.insert(j)
                    break
                }
            }
        }
        return pairs
    }
    /// applyExerciseSwaps(exercises, loadExerciseSwaps()): a lift swapped out the same way twice is
    /// swapped at write time, keeping the original's area, movement and prescription.
    func applyExerciseSwaps(_ exercises: [PV]) -> [PV] {
        guard let swaps = sget("settings:exerciseSwaps"), swaps.truthy else { return exercises }
        return exercises.map { ex in
            let hit = swaps[ex["name"].or("").text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
            if !hit.truthy || hit["count"].number < 2 || ex["skippedForInjury"].truthy { return ex }
            let g = guessTags(hit["to"].text)
            return ex.with(["name": hit["to"], "swappedFrom": ex["name"], "exerciseId": g.truthy && g["exerciseId"].truthy ? g["exerciseId"] : .null])
        }
    }
    func movementFitsTag(_ movement: String?, _ tag: String) -> Bool {
        let fits = ["pull": ["pull", "upper", "full_body"], "push": ["push", "upper", "full_body"], "squat": ["legs", "lower", "full_body"]]
        return fits[movement ?? ""]?.contains(tag) ?? false
    }
    func skillGateLevels(_ tree: PV) -> Double { tree.truthy && tree["prereq"].truthy && tree["prereq"]["levels"].truthy ? tree["prereq"]["levels"].number : 0 }
    /// The skill rows of one day (the exerciseGoals pass of generateStrengthProgram): the current rung,
    /// or at the gate the prerequisites from their own trees, past it the prerequisites kept at a
    /// maintenance dose; at most three days a week per skill, and only on a day whose tag fits.
    func placeSkillWork(_ exerciseGoals: [PV], _ tag: String, _ exercises: inout [PV], _ placements: inout [String: Int]) {
        let trees = L["PROGRESSION_TREES"]["exercise"]
        for sg in exerciseGoals {
            let tree = trees[sg["skill"].text]
            if !tree.truthy { continue }
            let gate = skillGateLevels(tree)
            let atGate = sg["levelIndex"].isNullish || sg["levelIndex"].number < gate
            struct Pick { var t: PV; var idx: Double; var toward: PV; var maintain: Bool }
            let needs = tree["prereq"]["needs"].arr.map { n in Pick(t: trees[n["skill"].text], idx: n["minLevel"].number, toward: tree["label"], maintain: false) }.filter { $0.t.truthy }
            let picks: [Pick] = !atGate ? [Pick(t: tree, idx: sg["levelIndex"].number, toward: .null, maintain: false)] + needs.map { var n = $0; n.maintain = true; return n }
                : !needs.isEmpty ? needs : [Pick(t: tree, idx: max(0, gate - 1), toward: .null, maintain: false)]
            let fitting = picks.filter { movementFitsTag($0.t["movement"].str, tag) }
            if fitting.isEmpty { continue }
            let placed = placements[sg["skill"].text] ?? 0
            if placed >= 3 { continue }   // SKILL_MAX_SESSIONS_PER_WEEK
            placements[sg["skill"].text] = placed + 1
            for x in fitting {
                exercises.append(["name": .str("\(x.t["label"].text): \(x.t["levels"][JS.int(x.idx)].text)"),
                                  "area": x.t["area"].or(""), "secondaryArea": x.t["secondaryArea"].or(""),
                                  "movement": x.t["movement"], "isSkillWork": true,
                                  "towardSkill": x.maintain ? .null : x.toward, "maintainingFor": x.maintain ? tree["label"] : .null,
                                  "sets": x.maintain ? 1 : 2, "repLow": .null, "repHigh": .null,
                                  "prescription": c(x.maintain ? "SKILL_MAINTENANCE_PRESCRIPTION" : "SKILL_WORK_PRESCRIPTION")])
            }
        }
    }

    /// One skill movement a session, for 3 sets (2 in a 30-minute one): the skill trained least so
    /// far this week, the first turn passing to the next skill each week. Before a skill's gate its
    /// prerequisites take turns; past it the skill itself, or a prerequisite kept up on a day the
    /// skill does not fit and no other skill does.
    func placeOneSkill(_ exerciseGoals: [PV], _ tag: String, _ exercises: inout [PV], _ placements: inout [String: Int], week: Int, sets: Int) {
        let trees = L["PROGRESSION_TREES"]["exercise"]
        struct Pick { var skill: String; var tree: PV; var t: PV; var idx: Double; var prep: Bool; var maintain: Bool; var turn: Int }
        var picks: [Pick] = []
        let n = exerciseGoals.count
        for (i, sg) in exerciseGoals.enumerated() {
            let skill = sg["skill"].text, tree = trees[skill]
            if !tree.truthy || (placements[skill] ?? 0) >= 3 { continue }
            let gate = skillGateLevels(tree)
            let atGate = sg["levelIndex"].isNullish || sg["levelIndex"].number < gate
            let turn = (i + max(0, week)) % n
            let needs = tree["prereq"]["needs"].arr.map { Pick(skill: skill, tree: tree, t: trees[$0["skill"].text], idx: $0["minLevel"].number, prep: true, maintain: !atGate, turn: turn) }
                .filter { $0.t.truthy }
            if !atGate { picks.append(Pick(skill: skill, tree: tree, t: tree, idx: sg["levelIndex"].number, prep: false, maintain: false, turn: turn)) }
            else if needs.isEmpty { picks.append(Pick(skill: skill, tree: tree, t: tree, idx: max(0, gate - 1), prep: false, maintain: false, turn: turn)) }
            picks += needs
        }
        func prepKey(_ p: Pick) -> String { p.skill + ">" + p.t["label"].text }
        let fitting = picks.filter { movementFitsTag($0.t["movement"].str, tag) }
        guard let x = fitting.planSorted({ a, b in
            if a.maintain != b.maintain { return a.maintain ? 1 : -1 }
            let pa = placements[a.skill] ?? 0, pb = placements[b.skill] ?? 0
            if pa != pb { return Double(pa - pb) }
            if a.turn != b.turn { return Double(a.turn - b.turn) }
            return Double((placements[prepKey(a)] ?? 0) - (placements[prepKey(b)] ?? 0))
        }).first else { return }
        if !x.maintain { placements[x.skill, default: 0] += 1 }
        placements[prepKey(x), default: 0] += 1
        exercises.append(["name": .str("\(x.t["label"].text): \(x.t["levels"][JS.int(x.idx)].text)"),
                          "area": x.t["area"].or(""), "secondaryArea": x.t["secondaryArea"].or(""),
                          "movement": x.t["movement"], "isSkillWork": true,
                          "towardSkill": x.prep && !x.maintain ? x.tree["label"] : .null, "maintainingFor": x.maintain ? x.tree["label"] : .null,
                          "sets": PV(x.maintain ? 1 : sets), "repLow": .null, "repHigh": .null,
                          "prescription": x.maintain ? c("SKILL_MAINTENANCE_PRESCRIPTION") : .str("\(sets) easy sets, short of failure")])
    }

    struct Ranked { var entry: PV; var need: Double; var isInjury: Bool }
    func rankBulletproofingByNeed(_ candidates: [PV]) -> [Ranked] {
        let injuryByArea = matchInjuryToArea(activeInjuries())
        let scores = mobilityScores
        let covered = weekBulletproofingCoverage()
        let scored = candidates.map { entry -> Ranked in
            let areas = [entry["area"], entry["secondaryArea"]].filter { $0.truthy }.map { $0.text }
            var need = 0.0
            let injured = areas.first { injuryByArea[$0] != nil }
            if injured != nil { need += 100 }
            for a in areas {
                let domain = mobilityDomainsForArea(a).filter { !scores[$0].isNullish }.planSorted { scores[$0].number - scores[$1].number }.first
                if let d = domain, scores[d].number <= 3 { need += (4 - scores[d].number) * 10 }
            }
            if areas.contains(where: { a in mobilityDomainsForArea(a).contains { covered.contains($0) } }) { need -= 15 }
            return Ranked(entry: entry, need: need, isInjury: injured != nil)
        }.planSorted { $1.need - $0.need }
        let flagged = scored.filter { $0.need > 0 }
        return flagged.isEmpty ? Array(scored.prefix(1)) : flagged
    }
    func weekBulletproofingCoverage() -> Set<String> {
        var covered = Set<String>()
        for date in weekDates() {
            for slot in ["am", "pm"] {
                guard let b = sget("weekplan:\(date):\(slot)"), b["type"] == "strength" else { continue }
                for ex in b["details"]["exercises"].arr {
                    let le = ex["exerciseId"].truthy ? lib[ex["exerciseId"].text] : .undef
                    guard le.truthy, le["category"] == "isolation" || le["category"] == "calisthenics" else { continue }
                    for a in [ex["area"], ex["secondaryArea"]] { for d in mobilityDomainsForArea(a.truthy ? a.text : "") { covered.insert(d) } }
                }
            }
        }
        return covered
    }
}

extension Plan {
    /// OPTIONAL_VOLUME_AREAS and TRIM_MAJOR_AREAS are Sets in the app, which the spec dump writes as {}.
    /// Marked bodyweight in the list, yet done on a bench or a machine.
    static let needsKit: Set<String> = ["Hip Thrust", "Back Extension", "Copenhagen Plank", "Copenhagen adduction", "Dragon Flag", "Bench Dip", "Lying Neck Extension", "Lying Neck Flexion", "Single-Leg Decline Squat", "Resisted push-up plus", "Single-Leg Balance with Perturbation", "4-Way Neck Isometric",
                                        "Dip", "Inverted Row", "Explosive Inverted Row"]
    /// Marked bodyweight in the list, and done hanging from a bar: only for someone who says there is one.
    public static let needsBar: Set<String> = ["Pull-up", "Chin-Up", "Explosive Pull-up", "One-Arm Pull-up", "Front Lever", "Back Lever", "Muscle-up",
                                               "Dead Hang", "Hanging Leg Raise", "Fingertip Hang"]
    /// The pull of a week with no gym and no bar: off the floor, nothing held.
    static let floorPull: PV = ["name": "Prone Y-T-W Raise", "area": "thoracic", "secondaryArea": "rear_delts", "movement": "pull", "exerciseId": "prone_ytw_raise"]
    static let optionalVolumeAreas: Set<String> = ["neck", "forearms", "ankles"]
    static let trimMajorAreas: Set<String> = ["chest", "thoracic", "quads_knees", "hamstrings", "glutes"]
    /// The muscles the week is balanced on, in the order they are looked at: the ones the plan
    /// most often left short first (measured over thirty kinds of week, 2026-12-26).
    static let balanceAreas = ["hamstrings", "calves", "core", "side_delts", "biceps", "rear_delts", "triceps", "chest", "thoracic", "quads_knees", "glutes"]
    /// At most this many lifts are added or swapped in a week to balance it.
    static let balanceMoves = 6
}
