import Foundation

/* generateMultiWeekProgram and generateProgramFromGoals: how many lifts and runs the week gets,
   which split, where each goes, then the mobility day and the week's checks. */
extension Plan {
    public struct Week: Equatable {
        public var weekNum: Int
        public var isDeload: Bool
        public var blockPhase: String?
        public var weekStart: String
        public var result: Plan.V
    }
}

extension Plan.Planner {
    public struct Options {
        public var includeStrength = true, includeMobility = true, includeRunning = true
        /// Start this many weeks ahead, for a rebuild that leaves the weeks before it alone.
        public var fromWeek = 0
        public init() {}
    }

    /// generateMultiWeekProgram(numWeeks, splitOverride, options).
    public func generateMultiWeekProgram(_ numWeeks: Int, _ splitOverride: String = "auto", _ options: Options = .init()) -> [Plan.Week] {
        var out: [Plan.Week] = []
        for w in stride(from: options.fromWeek, to: numWeeks, by: 1) {
            let dates = weekDatesForOffset(w)
            let pos = getBlockPosition(dates[0])
            let weekNum = pos.weekInBlock
            // An easy week chosen by hand is planned easy too (the old app only said so).
            let byHand = !webRules && !isDeloadPosition(weekNum, pos) && deloadByHand(dates[0])
            let isDeload = isDeloadPosition(weekNum, pos) || byHand
            if byHand {
                // Its mark stays as it is.
            } else if isDeload {
                sset("weekmeta:\(dates[0])", ["deload": true, "auto": true])
            } else if let m = sget("weekmeta:\(dates[0])") {
                let ahead = dates[0] > weekStartFor(today)
                if m["deload"].truthy && !m["manual"].truthy && !m["pulled"].truthy && (m["auto"].truthy || ahead) {
                    sset("weekmeta:\(dates[0])", m.with(["deload": false]))
                }
            }
            let note = volumeWaveNote(weekNum, isDeload, pos.length)
            let phase = blockPhaseFor(weekNum, isDeload, pos.length)
            let r = generateProgramFromGoals(dates, note, phase, splitOverride, options)
            if !webRules, options.includeRunning { settleRace(dates) }
            out.append(Plan.Week(weekNum: weekNum, isDeload: isDeload, blockPhase: phase, weekStart: dates[0], result: r))
            if r["error"].truthy { break }
        }
        return out
    }

    /// This week marked easy by hand: ticked in Program, taken from Train's card, or pulled forward.
    func deloadByHand(_ monday: String) -> Bool {
        guard let m = sget("weekmeta:\(monday)"), m["deload"].truthy else { return false }
        return m["manual"].truthy || m["pulled"].truthy || (!m["auto"].truthy && monday <= weekStartFor(today))
    }

    /// The split and the mobility choice kept with the setup, for a replan that is not Generate's.
    public func keptSplit() -> String { webRules ? "auto" : (setup()?["split"].str ?? "auto") }
    public func keptOptions() -> Options {
        var o = Options()
        if !webRules, setup()?["includeMobility"] == .bool(false) { o.includeMobility = false }
        return o
    }

    func generateProgramFromGoals(_ week: [String], _ volumeWaveNote: String?, _ blockPhaseIn: String?, _ splitOverride: String?, _ options: Options) -> PV {
        // warmMobilityTargets: the assessment scores (none stored in what the port supports).
        var blockPhase = blockPhaseIn
        if blockPhase == nil {   // a deload week comes in as null and resolves to 'deload' here
            let pos = getBlockPosition(week[0])
            let byHand = !webRules && !isDeloadPosition(pos.weekInBlock, pos) && deloadByHand(week[0])
            let dl = isDeloadPosition(pos.weekInBlock, pos) || byHand
            blockPhase = dl ? "deload" : blockPhaseFor(pos.weekInBlock, dl, pos.length)
            if dl && !byHand { sset("weekmeta:\(week[0])", ["deload": true, "auto": true]) }
        }
        planningEasy = blockPhase == "deload"
        let includeStrength = options.includeStrength, includeMobility = options.includeMobility, includeRunning = options.includeRunning
        guard let setup = setup(), setup["availableDays"].count > 0 else { return ["error": "no-setup"] }
        guard let goals = currentGoals(), goals["list"].count > 0 else { return ["error": "no-goals"] }
        let goalList = goals["list"].arr
        // Sport days go in first, so everything after sees those days as taken.
        let sportsOn = activeSports()
        let sportDays = sportDaysIn(week, sportsOn)
        let gameDays = sportDays.filter { $0.kind == "game" }
        if !gameDays.isEmpty { placeSportDays(gameDays) }
        var roundDates: [String] = []
        for sd in gameDays where !roundDates.contains(sd.date) { roundDates.append(sd.date) }
        let gameEve = heavyLegsEveSet(sportDays)
        let bt = getBlockTypeFor(week[0], goalList)
        let blockType: String? = blockPhase == "deload" ? nil : bt
        let daysLeft = max(0, availableDaysRemaining(week) - trainableDatesIn(roundDates).count)
        if daysLeft == 0 { return ["weekPassed": true, "goalsUsed": .arr(goalList.map { $0["type"] })] }
        let athlete = getAthleteState(goalList)
        currentExperience = athlete.experience
        var plan = weekSessions(goalList, daysLeft, setup, athlete.capacityExperience)
        let handLifts = plan?["handLifts"].truthy ?? false, handRuns = plan?["handRuns"].truthy ?? false
        if webRules, plan != nil, plan!["runnerLift"].truthy, setup["runnerLift"] == .bool(false) { plan = plan!.with(["strengthSessions": 0, "runnerLift": false]) }
        let BT = c("BLOCK_TYPES")
        let liftCap: Double? = blockType.flatMap { BT[$0]["maxLiftDays"].truthy ? BT[$0]["maxLiftDays"].number : nil }
        if plan != nil, !handLifts, let cap = liftCap, plan!["strengthSessions"].number > cap { plan = plan!.with(["strengthSessions": PV(cap)]) }
        // The week's sport already carries cardio: past the threshold one run comes off (never the only one).
        let sportLoad = sportWeekLoad(sportDays)
        if plan != nil, !handRuns, plan!["runningSessions"].number > 1, sportLoad.cardio >= cn("SPORT_CARDIO_TRIM_AT") {
            plan = plan!.with(["runningSessions": PV(plan!["runningSessions"].number - 1), "sportTrimmedRun": true])
        }
        let metconWanted = blockType.map { BT[$0]["metconDays"].n0 } ?? 0
        var metconDays = 0.0
        if plan != nil, !handLifts, metconWanted > 0, plan!["strengthSessions"].number >= 3 {
            metconDays = min(metconWanted, plan!["strengthSessions"].number - 2)
            plan = plan!.with(["strengthSessions": PV(plan!["strengthSessions"].number - metconDays)])
        }
        // Sessions kept through a replan (a coach's, ones you moved or swapped, a locked day's) and ones already done
        // are part of the week. They come off what a full week holds; one on a training day fills that day too.
        if !webRules, let p = plan, p["strengthSessions"].number + p["runningSessions"].number > 0 {
            let open = Set(trainableDatesIn(week))
            func kept(_ type: String, onOpenDay: Bool) -> Double {
                Double(week.filter { $0 >= today && (!onOpenDay || open.contains($0)) }
                    .flatMap { d in ["am", "pm"].compactMap { sget("weekplan:\(d):\($0)") } }
                    .filter { $0["type"].text == type && keptByYou($0) }.count)
            }
            let logged = week[0] < today ? allSessions().filter { week.contains($0["date"].text) } : []
            func done(_ type: String) -> Double { Double(Set(logged.filter { $0["type"].text == type }.map { $0["date"].text + $0["slot"].text }).count) }
            let full = weekSessions(goalList, max(daysLeft, open.count), setup, athlete.capacityExperience) ?? p
            func left(_ key: String, _ type: String, most: Double?) -> Double {
                let whole = max(p[key].number, min(full[key].number, most ?? .infinity))
                return max(0, min(p[key].number - kept(type, onOpenDay: true), whole - kept(type, onOpenDay: false) - done(type)))
            }
            let lifts = left("strengthSessions", "strength", most: handLifts ? nil : liftCap), runs = left("runningSessions", "run", most: nil)
            if lifts != p["strengthSessions"].number || runs != p["runningSessions"].number {
                plan = p.with(["strengthSessions": PV(lifts), "runningSessions": PV(runs)])
                if lifts + runs == 0 { return ["weekFull": true, "goalsUsed": .arr(goalList.map { $0["type"] })] }
            }
        }
        let hasMobilityGoal = goalList.contains { $0["type"] == "mobility" }
        if plan != nil {
            if !includeStrength { plan = plan!.with(["strengthSessions": 0]) }
            if !includeRunning { plan = plan!.with(["runningSessions": 0]) }
        }
        let weekDaysLeft = week.filter { $0 >= today }.count
        var mobilityDayWanted = 0
        if includeMobility && !setup["multiSessionOk"].truthy, let p = plan, p["strengthSessions"].number + p["runningSessions"].number > 0 {
            let training = (p["runnerLift"].truthy ? 0 : p["strengthSessions"].number) + p["runningSessions"].number
            if Double(weekDaysLeft) - training - 1 >= 1 {
                mobilityDayWanted = 1
            } else if !webRules && splitOverride == "ppl" && p["strengthSessions"].number >= 6 {
                // Push, pull, legs twice round needs its sixth day: legs would drop to once a week.
            } else if handLifts || handRuns {
                // Counts set by hand are kept: mobility goes beside a session, not in place of one.
            } else if training >= 4 {
                mobilityDayWanted = 1
                plan = p["strengthSessions"].number >= p["runningSessions"].number
                    ? p.with(["strengthSessions": PV(p["strengthSessions"].number - 1)])
                    : p.with(["runningSessions": PV(p["runningSessions"].number - 1)])
            }
        }
        let noStrengthOrRunning = plan == nil || (plan!["strengthSessions"].number == 0 && plan!["runningSessions"].number == 0)
        if noStrengthOrRunning {
            if hasMobilityGoal && includeMobility {
                let top = goalList[0]
                let mobilityIsTop = top["type"] == "mobility" && !top["isMaintenance"].truthy
                let empty = getAvailableEmptyDates(week)
                let n = min(empty.count, JS.int(cn("MOBILITY_ONLY_MAX_SESSIONS")))
                let placed = generateMobilityProgram(n, Array(empty.prefix(n)), mobilityIsTop ? "goalpursuit" : "development")
                return ["plan": ["emphasis": "mobility-only"], "goalsUsed": .arr(goalList.map { $0["type"] }), "mobilityPlaced": PV(placed), "mobilityHandled": true]
            }
            if plan == nil { return ["error": "no-lift-or-run-goal"] }
            return ["error": "nothing-selected"]
        }
        var p = plan!
        var result: PV = ["plan": p, "goalsUsed": .arr(goalList.map { $0["type"] })]
        result["blockType"] = PV(bt)
        if !roundDates.isEmpty { result["golfRounds"] = PV(Double(roundDates.count)) }
        if !sportDays.isEmpty { result["sportDays"] = PV(Double(sportDays.count)) }
        let topGoalTypeForSplit = goalList.first?["type"].str
        let emptyDates = getAvailableEmptyDates(week)
        var splitType = splitOverride ?? "auto"
        let sessionLength: Double = { let v = parseIntJS(weekLength(setup)); return v.isNaN || v == 0 ? 45 : v }()
        let splitAuto = splitOverride == nil || splitOverride == "auto"
        result["splitAuto"] = .bool(splitAuto)
        if splitAuto {
            var basis = p["strengthSessions"].number
            let fullDays = setup["availableDays"].count
            if fullDays > 0 && p["runningSessions"].number == 0,
               let full = weekSessions(goalList, fullDays, setup, athlete.capacityExperience),
               full["strengthSessions"].number > basis {
                basis = min(full["strengthSessions"].number, liftCap ?? full["strengthSessions"].number)
            }
            let rec = recommendedSplit(basis, topGoalTypeForSplit, habitualSplit())
            splitType = rec.split
            result["splitWhy"] = p["runnerLift"].truthy ? .null : .str(rec.why)
        }
        var strengthDates = emptyDates, runDates = emptyDates
        var runSlotByDate: PV = .null, runSlotOverride: PV = .null
        var comboDates = Set<String>(), strengthDateTags: [String]? = nil
        var strengthDatesArePlain = true   // strengthDates === emptyDates in the app
        let runTierForSlots = suggestRunTier() ?? "base"
        let flipUL = p["strengthSessions"].number > 0 && !p["runnerLift"].truthy && splitType == "upper_lower"
            && JS.int(p["strengthSessions"].number) % 2 == 1 && weekIndexLocal(week[0]) % 2 == 1
        func flipTag(_ t: String) -> String { t == "upper" ? "lower" : (t == "lower" ? "upper" : t) }
        if p["strengthSessions"].number > 0 && p["runningSessions"].number > 0 && !p["runnerLift"].truthy {
            let te = timeEfficiencyPrefs()
            let density = (te.supersets ? cn("SUPERSET_STRESS_MULTIPLIER") : 1) * (te.dropSets ? cn("DROPSET_STRESS_MULTIPLIER") : 1)
            var strengthSlots = buildStrengthSlots(JS.int(p["strengthSessions"].number), splitType, sessionLength, density)
            if flipUL {
                for i in strengthSlots.indices {
                    let tag = flipTag(strengthSlots[i]["tag"].text)
                    strengthSlots[i]["tag"] = .str(tag)
                    strengthSlots[i]["stressType"] = .str(stressTypeForSlot(tag, JS.int(p["strengthSessions"].number), i))
                    strengthSlots[i]["stressWeight"] = PV(planR10(estimateSessionStressWeight(tag, JS.int(p["strengthSessions"].number), i, sessionLength) * density))
                }
            }
            let rs = buildRunSlots(runTierForSlots, JS.int(p["runningSessions"].number), blockType)
            let placement = assignSlotsWithAdjacency(emptyDates, strengthSlots, rs.slots, setup["multiSessionOk"].truthy)
            strengthDates = placement.strengthDates
            strengthDatesArePlain = false
            strengthDateTags = placement.strengthDateTags
            runDates = placement.runDates
            runSlotByDate = placement.runSlotByDate
            runSlotOverride = placement.runSlotOverride
            comboDates = placement.comboDates
            result["spacingApplied"] = true
            result["combinedSessionDays"] = PV(placement.combinedCount)
            result["droppedSessions"] = PV(placement.droppedCount)
            result["runGoalNote"] = PV(rs.goalNote)
        }
        if flipUL && strengthDateTags == nil { strengthDateTags = splitTags("upper_lower", JS.int(p["strengthSessions"].number)).map(flipTag) }
        // With days to spare the lifts take the days that are not a game's eve (lift-only path), in date order.
        if p["strengthSessions"].number > 0 && !gameEve.isEmpty && strengthDatesArePlain {
            let n = JS.int(p["strengthSessions"].number)
            strengthDates = Array((emptyDates.filter { !gameEve.contains($0) } + emptyDates.filter { gameEve.contains($0) }).prefix(n)).sorted()
        }
        // Three lifting days with two back to back: upper, lower and a full-body day, not three
        // full-body days in a row. By itself only when the week is lifts alone; always when chosen.
        if !webRules, JS.int(p["strengthSessions"].number) == 3, !p["runnerLift"].truthy,
           splitType == "upper_lower_full" || (splitAuto && splitType == "full_body" && strengthDatesArePlain),
           strengthDateTags == nil || splitType == "upper_lower_full" && strengthDatesArePlain,
           let tags = upperLowerFullTags(Array(strengthDates.prefix(3)), chosen: splitType == "upper_lower_full") {
            strengthDateTags = tags
            if splitAuto {
                splitType = "upper_lower_full"
                result["splitWhy"] = "two of your three lifting days are back to back, so one is upper body, the next lower, and the third trains everything"
            }
        }
        if p["strengthSessions"].number > 0 && !gameEve.isEmpty {
            let tags = strengthDateTags ?? splitTags(splitType, JS.int(p["strengthSessions"].number))
            let moved = keepHeavyOffRoundEve(tags, Array(strengthDates.prefix(tags.count)), gameEve)
            strengthDateTags = moved.tags
            if moved.stuck {
                let g = sportDays.first { $0.kind == "game" }
                let gw = g.map { c("SPORTS")[$0.key]["gameWord"] } ?? .undef
                let word = (gw.truthy ? gw.text : "game").lowercased()
                result["golfNote"] = .str("Full-body days all carry legs, so the day before a \(word) keeps its lift. Go lighter on the legs that day.")
            }
            let upperEve = heavyUpperEveSet(sportDays)
            if !upperEve.isEmpty {
                strengthDateTags = keepHeavyUpperOffEve(strengthDateTags!, Array(strengthDates.prefix(strengthDateTags!.count)), upperEve, gameEve).tags
            }
        }
        if p["strengthSessions"].number > 0 && !p["runnerLift"].truthy {
            let focusSequence = distributeSessionFocuses(goalList, JS.int(p["strengthSessions"].number), blockPhase, blockType)
            let gen = generateStrengthProgram(JS.int(p["strengthSessions"].number), splitType, includeMobility, strengthDates, volumeWaveNote,
                                              focusSequence, comboDates, strengthDateTags, blockPhase, blockType)
            result["liftPlaced"] = PV(gen.placed)
            result["splitLabel"] = PV(gen.splitLabel)
            result["splitType"] = .str(splitType)
            result["focusSequence"] = PV(focusSequence)
        }
        var runCount = JS.int(p["runningSessions"].number)
        if p["runnerLift"].truthy && p["strengthSessions"].number > 0 && !setup["multiSessionOk"].truthy {
            let tplR = L["RUN_PLAN_TEMPLATES"][runTierForSlots]
            let runs = min(tplR.truthy ? JS.int(tplR["runsPerWeek"].number) : runCount, runCount, emptyDates.count)
            let spare = min(runCount, emptyDates.count) - runs
            let need = JS.int(p["strengthSessions"].number) - max(0, spare)
            if need > 0 && runs >= 4 { runCount = runs - 1 }
        }
        if p["runningSessions"].number > 0 {
            let gen = generateRunPlan(runTierForSlots, runCount, runDates, runSlotByDate, runSlotOverride, blockType)
            result["runPlaced"] = PV(gen.placed)
            result["runGoalNote"] = result["runGoalNote"].or(PV(gen.goalNote))
        }
        if p["runnerLift"].truthy && p["strengthSessions"].number > 0 {
            result["runnerLiftPlaced"] = PV(placeRunnerLifts(JS.int(p["strengthSessions"].number), week, setup["multiSessionOk"].truthy, gameEve))
        }
        if metconDays > 0 {
            var free = getAvailableEmptyDates(week).filter { !gameEve.contains($0) }
            let weekIdx = JS.int((localMs(week[0]) / (7 * 864e5)).rounded(.down))
            let bw = equipmentPrefs().bodyweightAll
            let mflags = injuryMovementFlags()
            var k = 0
            while Double(k) < metconDays && !free.isEmpty {
                let date = free.removeLast()
                let bm = k == 0 ? benchmarkDueOn(date) : nil
                let block = buildMetconBlock(weekIdx + k, bw || equipmentPrefs(on: date, moves: true).bodyweightAll, blockType, mflags, bm?.key, CondOpts(skill: condSwingKnown()))
                if block["details"]["metcon"]["benchmark"].truthy { markBenchmarkPlanned(date, block["details"]["metcon"]["key"].text) }
                sset("weekplan:\(date):am", block)
                sset("planned_session:\(date)", ["date": .str(date), "exercises": block["details"]["exercises"], "workoutTag": "metcon"])
                result["metconPlaced"] = PV(result["metconPlaced"].n0 + 1)
                k += 1
            }
        } else if p["strengthSessions"].number >= 2 && !p["runnerLift"].truthy {
            let freeB = getAvailableEmptyDates(week).filter { !gameEve.contains($0) && $0 >= today }
            if freeB.count >= 1 && blockPhase != "deload" {
                let date = freeB.last!
                if let bm = benchmarkDueOn(date), freeB.count >= 2 || bm.overdue {
                    let block = buildMetconBlock(0, equipmentPrefs(on: date, moves: true).bodyweightAll, nil, injuryMovementFlags(), bm.key)
                    if block["details"]["metcon"]["key"] == .str(bm.key) {
                        markBenchmarkPlanned(date, bm.key)
                        sset("weekplan:\(date):am", block)
                        sset("planned_session:\(date)", ["date": .str(date), "exercises": block["details"]["exercises"], "workoutTag": "metcon"])
                        result["benchmarkPlaced"] = .str(date)
                    }
                }
            }
        }
        // Sport training days, now the lifts and runs have theirs.
        let sessionDays = sportDays.filter { $0.kind == "session" && !roundDates.contains($0.date) }
        if !sessionDays.isEmpty { placeSportSessions(sessionDays) }
        let skillMobility = goals["skillGoals"].arr.contains { $0["category"] == "mobility" }
        result["mobilityHandled"] = .bool((p["strengthSessions"].number > 0 && !p["runnerLift"].truthy && includeMobility) || skillMobility)
        if includeMobility && (mobilityDayWanted > 0 || !result["mobilityHandled"].truthy) {
            let remaining = getAvailableEmptyDates(week)
            var clearDays = 0
            for d in week where d >= today { if !hasBlock(d) { clearDays += 1 } }
            let cap = result["mobilityHandled"].truthy ? mobilityDayWanted : 2
            let slots = min(max(0, min(remaining.count, clearDays - 1)), cap)
            if slots > 0 {
                let placed = generateMobilityProgram(slots, Array(remaining.prefix(slots)), "development")
                result["mobilityPlaced"] = PV(result["mobilityPlaced"].n0 + Double(placed))
                if placed > 0 { result["mobilityHandled"] = true }
            }
        }
        result["condEased"] = PV(tuneConditioningForRecovery(week))
        result["validator"] = validateWeekPlan(week)
        p = result["plan"]
        return result
    }

    // MARK: who you are and what the week can hold
    struct Athlete { var experience: String; var capacityExperience: String }
    func experienceFromWeeks(_ w: Int) -> String {
        Double(w) < cn("ATHLETE_BEGINNER_WEEKS") ? "beginner" : Double(w) < cn("ATHLETE_INTERMEDIATE_WEEKS") ? "intermediate" : "advanced"
    }
    func capacityDaysFor(_ exp: String?, _ days: Int) -> Int {
        guard let exp, c("ATHLETE_MAX_DAYS_BY_EXPERIENCE")[exp].num != nil else { return days }
        return min(days, JS.int(c("ATHLETE_MAX_DAYS_BY_EXPERIENCE")[exp].number))
    }
    func getAthleteState(_ goalList: [PV]) -> Athlete {
        let since = shift(today, -JS.int(cn("ATHLETE_HISTORY_DAYS")))
        let sessions = allSessions()
        let weeks = Set(sessions.filter { $0["type"] == "strength" && $0["date"].text >= since }.map { weekStartFor($0["date"].text) }).count
        let experience = experienceFromWeeks(weeks)
        let runWeeks = Set(sessions.filter { $0["type"] == "run" && $0["date"].text >= since }.map { weekStartFor($0["date"].text) }).count
        let runTier = suggestRunTier()
        let rank = ["beginner": 0, "intermediate": 1, "advanced": 2]
        let fromTier = runTier == "advanced" ? "advanced" : (runTier == "intermediate" || runTier == "base") ? "intermediate" : "beginner"
        let runExp = [experienceFromWeeks(runWeeks), fromTier].planSorted { Double(rank[$1]! - rank[$0]!) }[0]
        let cap = rank[runExp]! > rank[experience]! ? runExp : experience
        return Athlete(experience: experience, capacityExperience: cap)
    }

    /// The week's lifts and runs: the planner's own share of the days, or the counts set by hand on
    /// Plan the week (`liftsPerWeek`, `runsPerWeek` in the setup; the Swift app's own, 2026-12-26).
    /// A count set by hand is kept as far as the days allow; the other side gives way first.
    func weekSessions(_ goalList: [PV], _ days: Int, _ setup: PV, _ experience: String?) -> PV? {
        guard let p = determineHybridPlan(goalList, days, weekLength(setup), experience) else { return nil }
        if webRules { return p }
        let L = setup["liftsPerWeek"].num, R = setup["runsPerWeek"].num
        if L == nil && R == nil { return p }
        let onTop = L == nil && p["runnerLift"].truthy   // a runner's short lifts ride on run days
        var s = L ?? p["strengthSessions"].number, r = R ?? p["runningSessions"].number
        if R != nil, p["runGoal"].isNullish { r = 0 }
        if L != nil, p["liftGoal"].isNullish { s = 0 }
        while (onTop ? 0 : s) + r > Double(days) {
            if L == nil, !onTop, s > 0 { s -= 1 } else if R == nil, r > 0 { r -= 1 } else if r >= s { r -= 1 } else { s -= 1 }
        }
        let o = p.with(["strengthSessions": PV(s), "runningSessions": PV(r), "handLifts": .bool(L != nil), "handRuns": .bool(R != nil)])
        return L != nil ? o.with(["runnerLift": false]) : o
    }

    func determineHybridPlan(_ goalList: [PV], _ totalDaysRawIn: Int, _ sessionLength: PV, _ experience: String?) -> PV? {
        if totalDaysRawIn == 0 { return nil }
        var totalDaysRaw = totalDaysRawIn
        if experience != nil { totalDaysRaw = capacityDaysFor(experience, totalDaysRaw) }
        let totalDays = totalDaysRaw >= 7 ? totalDaysRaw - 1 : totalDaysRaw
        let D = c("GOAL_DOMAIN")
        let hyrox = goalList.first { $0["type"] == "hyrox" }
        var liftGoal = goalList.first { D[$0["type"].text] == "lift" }
        var runGoal = goalList.first { D[$0["type"].text] == "run" }
        if let h = hyrox { if liftGoal == nil { liftGoal = h }; if runGoal == nil { runGoal = h } }
        let liftIdx = liftGoal.flatMap { g in goalList.firstIndex(of: g) }
        let runIdx = runGoal.flatMap { g in goalList.firstIndex(of: g) }
        if let l = liftGoal, liftIdx == runIdx {
            let s: Double = hyrox != nil && liftIdx == goalList.firstIndex(of: hyrox!)
                ? max(1, min(cn("HYBRID_HYROX_MAX_STRENGTH_DAYS"), jsRoundD(Double(totalDays) * cn("HYBRID_HYROX_STRENGTH_SHARE"))))
                : jsRoundD(Double(totalDays) / 2)
            return ["emphasis": "balanced", "strengthSessions": PV(s), "runningSessions": PV(Double(totalDays) - s), "liftGoal": l, "runGoal": runGoal!, "secondaryLevel": "modest_progress"]
        }
        if let l = liftGoal, runGoal == nil { return ["emphasis": "strength-only", "strengthSessions": PV(totalDays), "runningSessions": 0, "liftGoal": l] }
        if let r = runGoal, liftGoal == nil {
            let lifts = Double(totalDays) >= cn("RUNNER_LIFT_TWO_FROM_DAYS") ? 2 : Double(totalDays) >= cn("RUNNER_LIFT_FROM_DAYS") ? 1 : 0
            return ["emphasis": "running-only", "strengthSessions": PV(lifts), "runningSessions": PV(totalDays), "runGoal": r, "runnerLift": .bool(lifts > 0)]
        }
        guard let l = liftGoal, let r = runGoal else { return nil }
        let emphasis = liftIdx! < runIdx! ? "strength" : "running"
        let secondary = emphasis == "strength" ? r : l
        let secondaryLevel = secondary["isMaintenance"].truthy ? "maintenance" : "modest_progress"
        let td = Double(totalDays)
        var s: Double, rn: Double
        if emphasis == "strength" {
            rn = secondaryLevel == "maintenance" ? min(2, jsRoundD(td / 3)) : min(3, jsRoundD(td * 0.35))
            if secondaryLevel != "maintenance" && td >= 4 { rn = max(rn, 2) }
            s = td - rn
            let floor = (td * 0.5).rounded(.up)
            if s < floor { s = floor; rn = td - s }
        } else {
            s = td <= 3 ? 1 : 2
            if secondaryLevel == "modest_progress" && td >= 6 { s = 3 }
            rn = td - s
        }
        var squeezed: PV = .null
        if rn == 0 && s > 0 { squeezed = ["type": "running", "to": l["type"]] }
        else if s == 0 && rn > 0 { squeezed = ["type": "strength", "to": r["type"]] }
        return ["emphasis": .str(emphasis), "strengthSessions": PV(s), "runningSessions": PV(rn), "liftGoal": l, "runGoal": r, "secondaryLevel": .str(secondaryLevel), "squeezedOut": squeezed]
    }

    func habitualSplit() -> String? {
        let since = shift(today, -56)
        let ss = allSessions().filter { $0["type"] == "strength" && $0["date"].text >= since && $0["date"].text < today && $0["workoutTag"].truthy }
        if ss.count < 6 { return nil }
        func of(_ t: String) -> String? {
            (t == "upper" || t == "lower") ? "upper_lower" : (t == "push" || t == "pull" || t == "legs") ? "ppl" : (t == "full_body" || t == "full") ? "full_body" : nil
        }
        var count: [String: Int] = [:], order: [String] = [], weeks: [String: [String: Int]] = [:], wOrder: [String: [String]] = [:]
        for s in ss {
            guard let k = of(s["workoutTag"].text) else { continue }
            if count[k] == nil { order.append(k) }
            count[k, default: 0] += 1
            let ws = weekStartFor(s["date"].text)
            if weeks[k]?[ws] == nil { wOrder[k, default: []].append(ws) }
            weeks[k, default: [:]][ws, default: 0] += 1
        }
        guard let top = order.planSorted({ Double(count[$1]! - count[$0]!) }).first, Double(count[top]!) >= 0.7 * Double(ss.count) else { return nil }
        let solid = weeks[top]!.values.filter { $0 >= 2 }.count
        return solid >= 3 ? top : nil
    }

    func recommendedSplit(_ strengthSessions: Double, _ goalType: String?, _ habit: String?) -> (split: String, why: String) {
        let n = JS.int(max(0, strengthSessions))
        // Push/pull/legs is kept as a habit only from 5 lifting days (2026-12-21; the old app: 3).
        // On 3 or 4 days it trains each muscle about once a week, and a 3-day week can go by with
        // no leg day at all (docs/swift/WORKOUT-AUDIT.md, finding 1).
        let habitMin = habit == "full_body" ? 1 : habit == "upper_lower" ? JS.int(cn("HABIT_UPPER_LOWER_MIN_DAYS")) : webRules ? 3 : 5
        if let h = habit, ["full_body", "upper_lower", "ppl"].contains(h), n >= habitMin, !(h == "ppl" && goalType == "strength") {
            return (h, "it is the split you have been training, and it fits \(n) lifting days")
        }
        if n <= 3 {
            return ("full_body", n <= 2 ? "at \(n) lifting day\(n == 1 ? "" : "s") it is the only way to train each muscle more than once a week"
                    : "three lifting days trains everything three times; a split over three days trains half the body once")
        }
        if n <= 5 { return ("upper_lower", "\(n) lifting days gives each half \(n == 4 ? "two sessions" : "two or three sessions") with a day's volume behind each") }
        if goalType == "strength" {
            return ("upper_lower", "a strength block keeps the main lifts frequent; push/pull/legs would put the squat and the deadlift on one day and leave five before either came round again")
        }
        return ("ppl", "\(n) lifting days is enough to train each muscle twice with a full session behind it")
    }

    func splitTags(_ split: String, _ n: Int) -> [String] {
        switch split {
        case "upper_lower": return (0..<n).map { $0 % 2 == 0 ? "upper" : "lower" }
        case "ppl": return (0..<n).map { ["push", "pull", "legs"][$0 % 3] }
        case "upper_lower_full": return (0..<n).map { ["upper", "lower", "full_body"][$0 % 3] }
        default: return Array(repeating: "full_body", count: n)
        }
    }
    func splitLabel(_ split: String) -> String { split == "upper_lower_full" ? "Upper / Lower / Full" : L["SPLIT_TEMPLATES"][split]["label"].text }

    /// Upper / Lower / Full over three lifting days (the Swift app's own, 2026-12-26): the two
    /// days that are back to back take upper then lower, so neither repeats what the day before
    /// trained, and the day on its own is full body. With no two days together: nil, or in the
    /// order given when the split was chosen by hand.
    func upperLowerFullTags(_ dates: [String], chosen: Bool) -> [String]? {
        let d = dates.sorted()
        guard d.count == 3 else { return chosen ? splitTags("upper_lower_full", dates.count) : nil }
        if Day.between(d[0], d[1]) == 1 { return ["upper", "lower", "full_body"] }
        if Day.between(d[1], d[2]) == 1 { return ["full_body", "upper", "lower"] }
        return chosen ? ["upper", "lower", "full_body"] : nil
    }
    /// Whether three weekdays have two together (Sunday and Monday are not: the week starts on Monday).
    func twoTogether(_ weekdays: [String]) -> Bool {
        let i = weekdays.compactMap { Plan.Planner.weekDayShort.firstIndex(of: $0) }.sorted()
        return zip(i, i.dropFirst()).contains { $1 - $0 == 1 }
    }

    func liftGoalToFocus(_ t: String) -> String {
        t == "strength" ? "strength" : t == "hypertrophy" ? "hypertrophy" : "general"
    }

    func distributeSessionFocuses(_ goalList: [PV], _ count: Int, _ blockPhase: String?, _ blockType: String?) -> [String] {
        let D = c("GOAL_DOMAIN"), BT = c("BLOCK_TYPES")
        let liftGoals = goalList.filter { D[$0["type"].text] == "lift" }
        if liftGoals.isEmpty || count == 0 { return [] }
        let blockFocus = blockType.flatMap { BT[$0]["liftFocus"].str }
        func focusOf(_ g: PV, _ i: Int) -> String { (i == 0 && blockFocus != nil && !g["isMaintenance"].truthy) ? blockFocus! : liftGoalToFocus(g["type"].text) }
        let topFocus = focusOf(liftGoals[0], 0)
        let maxRank = Double(goalList.count)
        let weights = liftGoals.map { g -> Double in
            var w = maxRank - Double(goalList.firstIndex(of: g)!)
            if g["isMaintenance"].truthy { w = max(0.5, w * 0.5) }
            return w
        }
        let total = weights.reduce(0, +)
        var counts = liftGoals.indices.map { max(0, jsRoundD(Double(count) * weights[$0] / total)) }
        counts[0] += Double(count) - counts.reduce(0, +)
        var seq: [String] = []
        for (i, g) in liftGoals.enumerated() { for _ in 0..<max(0, JS.int(counts[i])) { seq.append(focusOf(g, i)) } }
        let top = liftGoals[0]
        if !top["isMaintenance"].truthy && topFocus != "strength" {
            // A tight timeline biases the top goal's last session to strength, unless the target area's load is already up.
            if let demand = computeStrengthDemandPressure(top), demand.pressure > 1.5 {
                var loadSafe = true
                if top["targetExercise"].truthy {
                    let tags = guessTags(top["targetExercise"].text)
                    if tags.truthy && tags["primary"].truthy, let ratio = areaLoadRatio(tags["primary"].text), ratio > 1.3 { loadSafe = false }
                }
                if loadSafe && !seq.isEmpty {
                    let last = JS.int(counts[0]) - 1
                    if last >= 0 && last < seq.count { seq[last] = "strength" }
                }
            }
        }
        if blockPhase == "intensification" {
            seq = seq.map { _ in topFocus }
        } else if blockPhase == "accumulation" && count > 1 && topFocus != "hypertrophy" && !(blockType.map { BT[$0]["powerLead"].truthy } ?? false) {
            seq[seq.count - 1] = "hypertrophy"
        }
        // A strength goal keeps heavy days in every block (2026-12-21; audit finding 2): at least
        // one lifting day in three is planned for strength, whatever the block's own focus, since
        // heavy loads are what build maximal strength.
        if !webRules && liftGoals[0]["type"] == "strength" && !liftGoals[0]["isMaintenance"].truthy {
            let want = JS.int((Double(seq.count) / 3).rounded(.up))
            var i = 0
            while seq.filter({ $0 == "strength" }).count < want && i < seq.count { seq[i] = "strength"; i += 1 }
        }
        return seq
    }

    // MARK: strength and run slots for the hybrid week
    func isHeavyStrengthTag(_ tag: String) -> Bool { ["lower", "legs", "full_body"].contains(tag) }
    struct DayPlan { var primary: String; var secondaries: [String] }
    func fullBodyDayPlan(_ n: Int, _ idx: Int, _ goalType: String?) -> DayPlan {
        if n <= 2 { return idx % 2 == 0 ? DayPlan(primary: "squat", secondaries: ["push", "pull"]) : DayPlan(primary: "hinge", secondaries: ["pull", "push"]) }
        if n == 3 {
            if goalType == "strength" && idx % 3 == 2 { return DayPlan(primary: "push", secondaries: ["squat", "pull"]) }
            return DayPlan(primary: c("FULL_BODY_3_PRIMARY")[idx % 3].text, secondaries: idx % 2 == 1 ? ["pull", "push"] : ["push", "pull"])
        }
        if n <= 4 { return DayPlan(primary: ["squat", "hinge", "push", "pull"][idx % 4], secondaries: []) }
        let cyc = c("FULL_BODY_CYCLE_5PLUS")
        return DayPlan(primary: cyc[idx % cyc.count].text, secondaries: [])
    }
    func estimateSessionStressWeight(_ tag: String, _ n: Int, _ idx: Int, _ len: Double) -> Double {
        let m = len >= 75 ? 1.15 : (len != 0 && len <= 40 ? 0.85 : 1.0)
        if tag == "full_body" {
            let p = fullBodyDayPlan(n, idx, nil)
            return planR10((1.5 + Double(1 + p.secondaries.count) * 0.75) * m)
        }
        return planR10((isHeavyStrengthTag(tag) ? 3 : 1) * m)
    }
    func stressTypeForSlot(_ tag: String, _ n: Int, _ idx: Int) -> String {
        if tag == "full_body" {
            let p = fullBodyDayPlan(n, idx, nil).primary
            return (p == "squat" || p == "hinge") ? "heavy_lower" : "upper"
        }
        return isHeavyStrengthTag(tag) ? "heavy_lower" : "upper"
    }
    func buildStrengthSlots(_ n: Int, _ split: String, _ len: Double, _ density: Double) -> [PV] {
        splitTags(split, n).enumerated().map { idx, tag in
            ["kind": "strength", "tag": .str(tag), "stressType": .str(stressTypeForSlot(tag, n, idx)),
             "stressWeight": PV(planR10(estimateSessionStressWeight(tag, n, idx, len) * density))]
        }
    }
}

func jsRoundD(_ x: Double) -> Double { JS.round(x) }
/// parseInt(x, 10) for a setting stored as "60" or 60.
func parseIntJS(_ v: PV) -> Double {
    switch v {
    case .num(let d): return d.rounded(.towardZero)
    case .str(let s):
        let t = s.trimmingCharacters(in: .whitespaces)
        var digits = ""
        for (i, ch) in t.enumerated() { if ch.isNumber || (i == 0 && (ch == "-" || ch == "+")) { digits.append(ch) } else { break } }
        return Double(digits) ?? .nan
    default: return .nan
    }
}
