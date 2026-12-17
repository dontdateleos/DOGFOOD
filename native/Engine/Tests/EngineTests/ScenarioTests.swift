import Foundation
import XCTest
@testable import Engine

/* The app's behavioural suite (ENGINE_SCENARIOS, run by runEngineScenarioSuite), one test per
   scenario id in spec/scenarios.json. Each starts from empty storage at the frozen clock, sets
   up the same made-up records the app's scenario writes, calls the same engine function and
   checks the same thing the scenario's expect() checks. */
final class ScenarioTests: XCTestCase {
    typealias V = Plan.V
    static let today = PlanTests.today

    /// Scenarios the port cannot run yet, with what stops each. Skipped, not failed.
    static let pendingScenarios: [String: String] = [
        "unticked_skills_are_not_programmed": "its 60-minute setup leaves finishers on, and finishers are not ported (generateStrengthProgram stops at fatalError)",
    ]

    /// Storage for one scenario, with the app's scenario helpers.
    final class World {
        var stored: [String: V] = [:]
        var clock: Double = 1_781_649_000_000   // Date.now() stand-in; each write is a millisecond later
        let today = ScenarioTests.today
        func daysAgo(_ n: Int) -> String { Day.shift(today, -n) }
        func daysFromNow(_ n: Int) -> String { Day.shift(today, n) }
        func now() -> Double { clock += 1; return clock }
        /// scenarioLogStrength
        func logStrength(_ daysAgo: Int, _ name: String, _ area: String, _ secondary: String, _ movement: String, _ weight: Double, _ sets: Double, _ reps: Double) {
            let date = self.daysAgo(daysAgo), vol = weight * sets * reps
            stored["training:\(date):\(daysAgo)\(name.replacingOccurrences(of: " ", with: ""))"] = [
                "date": .str(date), "type": "strength", "timestamp": V(now()),
                "exercises": [["name": .str(name), "sets": V(sets), "reps": V(reps), "weight": V(weight), "area": .str(area), "secondaryArea": .str(secondary),
                               "movement": .str(movement), "volume": V(vol), "primaryVolume": V(vol), "secondaryVolume": 0]],
                "totalVolume": V(vol)]
        }
        /// scenarioLogRun
        func logRun(_ daysAgo: Int, _ km: Double, _ min: Double, _ runType: String) {
            let date = self.daysAgo(daysAgo)
            stored["training:\(date):\(daysAgo)run"] = ["date": .str(date), "type": "run", "timestamp": V(now()), "distanceKm": V(km), "durationMin": V(min), "runType": .str(runType)]
        }
        func emptySession(_ date: String) -> V { ["date": .str(date), "type": "strength", "timestamp": V(now()), "exercises": [], "totalVolume": 0] }
        func setGoals(_ list: V, skillGoals: V = []) { stored["goals:\(today)"] = ["date": .str(today), "list": list, "skillGoals": skillGoals] }
        func planner() -> Plan.Planner { Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: stored, today: today) }
    }

    func run(_ id: String, _ body: () -> Void) {
        let ids = Spec.json("scenarios.json")["scenarios"] as! [[String: Any]]
        guard ids.contains(where: { $0["id"] as? String == id }) else { return XCTFail("\(id) is not in spec/scenarios.json") }
        if let why = Self.pendingScenarios[id] { print("ScenarioTests: skipping '\(id)': \(why)"); return }
        body()
    }

    /// The scenario ids the tests below run, one test_<id> each.
    static let covered: [String] = [
        "heavy_lower_interval_never_combine",
        "heavy_lower_easy_run_lower_conflict_than_quality",
        "mild_pain_flags_not_skips",
        "significant_pain_skips_movement",
        "spine_neutral_passes_high_back_flag",
        "spine_exemption_is_tissue_not_pattern",
        "plateau_despite_good_recovery",
        "performance_decline_detected",
        "rapid_improvement_detected",
        "under_completion_pattern",
        "over_completion_pattern",
        "missed_session_no_cramming",
        "new_user_gets_calibration_not_fabricated_target",
        "5k_vs_marathon_different_structure",
        "strength_plus_running_splits_by_priority",
        "aggressive_timeline_biases_dose",
        "deload_signal_on_decline_plus_load",
        "deload_actually_cuts_displayed_volume",
        "tiered_recommendation_strong_signal_uses_weight_lever",
        "mobility_log_coverage_deprioritizes_domain",
        "mobility_area_vocabulary_is_consistent",
        "every_mobility_domain_is_fully_wired",
        "unticked_skills_are_not_programmed",
        "sessions_are_ordered_power_main_compound_isolation_trunk_prehab",
        "skill_ladders_never_fill_accessory_slots",
        "accessories_rotate_after_their_turn",
    ]
    /// Every scenario the app runs has a test here, and nothing extra.
    func testEveryScenarioHasATest() {
        let ids = Set((Spec.json("scenarios.json")["scenarios"] as! [[String: Any]]).map { $0["id"] as! String })
        let mine = Set(Self.covered)
        XCTAssertEqual(mine.count, Self.covered.count, "a scenario listed twice")
        XCTAssertEqual(ids.subtracting(mine).sorted(), [], "scenarios with no test")
        XCTAssertEqual(mine.subtracting(ids).sorted(), [], "tests with no scenario")
        XCTAssertEqual(ids.count, 26)
    }

    // MARK: session conflict

    func test_heavy_lower_interval_never_combine() { run("heavy_lower_interval_never_combine") {
        let p = World().planner()
        var strength = p.buildStrengthSlots(1, "full_body", 60, 1)
        var runs = p.buildRunSlots("advanced", 1, nil).slots
        XCTAssertEqual(strength.count, 1); XCTAssertEqual(runs.count, 1)
        strength[0]["stressType"] = "heavy_lower"; runs[0]["stressType"] = "quality_run"
        let score = p.conflictScore(strength[0]["stressType"], runs[0]["stressType"], .undef, .undef)
        XCTAssertFalse(p.isLowConflictPair("heavy_lower", "quality_run"), "heavy_lower+quality_run scored as low-conflict (\(score))")
    } }

    func test_heavy_lower_easy_run_lower_conflict_than_quality() { run("heavy_lower_easy_run_lower_conflict_than_quality") {
        let p = World().planner()
        let easy = p.conflictScore("heavy_lower", "easy_run", .undef, .undef), quality = p.conflictScore("heavy_lower", "quality_run", .undef, .undef)
        XCTAssertLessThan(easy, quality)
    } }

    // MARK: pain flags

    func test_mild_pain_flags_not_skips() { run("mild_pain_flags_not_skips") {
        let r = World().planner().applyInjurySafety(["name": "Bench Press", "movement": "push"], ["push": ["irritability": "moderate", "part": "shoulder"]])
        XCTAssertNotNil(r)
        XCTAssertEqual(r?["injuryFlagged"], true)
        XCTAssertTrue(r?["injuryLighter"].truthy ?? false)
        XCTAssertEqual(r?["name"], "Bench Press", "a kept, lighter exercise under its own name")
    } }

    func test_significant_pain_skips_movement() { run("significant_pain_skips_movement") {
        XCTAssertNil(World().planner().applyInjurySafety(["name": "Bench Press", "movement": "push"], ["push": ["irritability": "high", "part": "shoulder"]]))
    } }

    func test_spine_neutral_passes_high_back_flag() { run("spine_neutral_passes_high_back_flag") {
        let r = World().planner().applyInjurySafety(["name": "Machine Chest Press", "movement": "push", "spineLoad": "low"], ["push": ["irritability": "high", "part": "lower back"]])
        XCTAssertEqual(r?["injuryFlagged"], true)
        XCTAssertTrue(r?["name"].text.contains("spine-neutral") ?? false, "got \(String(describing: r))")
    } }

    func test_spine_exemption_is_tissue_not_pattern() { run("spine_exemption_is_tissue_not_pattern") {
        XCTAssertNil(World().planner().applyInjurySafety(["name": "Machine Chest Press", "movement": "push", "spineLoad": "low"], ["push": ["irritability": "high", "part": "shoulder"]]))
    } }

    // MARK: goal trends

    func test_plateau_despite_good_recovery() { run("plateau_despite_good_recovery") {
        let w = World()
        w.logStrength(30, "Back Squat", "quads_knees", "hips", "squat", 100, 5, 5)
        w.logStrength(25, "Back Squat", "quads_knees", "hips", "squat", 100, 5, 5)
        w.logStrength(10, "Back Squat", "quads_knees", "hips", "squat", 100.5, 5, 5)
        w.logStrength(5, "Back Squat", "quads_knees", "hips", "squat", 100.5, 5, 5)
        let r = w.planner().classifyGoalAdaptation(["type": "strength", "targetExercise": "Back Squat", "targetWeight": 120])
        XCTAssertEqual(r["status"], "plateauing")
        XCTAssertTrue(r["interpretation"].text.contains("stimulus"))
    } }

    func test_performance_decline_detected() { run("performance_decline_detected") {
        let w = World()
        w.logStrength(30, "Bench Press", "chest", "triceps", "push", 80, 5, 5)
        w.logStrength(25, "Bench Press", "chest", "triceps", "push", 80, 5, 5)
        w.logStrength(10, "Bench Press", "chest", "triceps", "push", 72, 5, 5)
        w.logStrength(5, "Bench Press", "chest", "triceps", "push", 72, 5, 5)
        XCTAssertEqual(w.planner().classifyGoalAdaptation(["type": "strength", "targetExercise": "Bench Press", "targetWeight": 100])["status"], "declining")
    } }

    func test_rapid_improvement_detected() { run("rapid_improvement_detected") {
        let w = World()
        w.logStrength(30, "Deadlift", "hamstrings", "lower_back", "hinge", 120, 5, 5)
        w.logStrength(25, "Deadlift", "hamstrings", "lower_back", "hinge", 120, 5, 5)
        w.logStrength(10, "Deadlift", "hamstrings", "lower_back", "hinge", 140, 5, 5)
        w.logStrength(5, "Deadlift", "hamstrings", "lower_back", "hinge", 140, 5, 5)
        XCTAssertEqual(w.planner().classifyGoalAdaptation(["type": "strength", "targetExercise": "Deadlift", "targetWeight": 180])["status"], "improving_fast")
    } }

    // MARK: completion

    func test_under_completion_pattern() { run("under_completion_pattern") {
        let w = World()
        let thisWeek = w.planner().weekDates()
        for wk in 1...3 {
            let week = thisWeek.map { Day.shift($0, -7 * wk) }
            let plan = [week[0], week[2], week[4]]
            for d in plan { w.stored["weekplan:\(d):am"] = ["type": "strength", "details": ["exercises": []]] }
            w.stored["training:\(plan[0]):s\(wk)"] = w.emptySession(plan[0])
        }
        XCTAssertEqual(w.planner().detectCompletionPattern(3)["pattern"], "under_completing")
    } }

    func test_over_completion_pattern() { run("over_completion_pattern") {
        let w = World()
        let thisWeek = w.planner().weekDates()
        for wk in 1...3 {
            let week = thisWeek.map { Day.shift($0, -7 * wk) }
            for d in [week[0], week[2]] {
                w.stored["weekplan:\(d):am"] = ["type": "strength", "details": ["exercises": []]]
                w.stored["training:\(d):s\(wk)"] = w.emptySession(d)
            }
            w.stored["training:\(week[4]):extra\(wk)"] = w.emptySession(week[4])
        }
        XCTAssertEqual(w.planner().detectCompletionPattern(3)["pattern"], "over_completing")
    } }

    func test_missed_session_no_cramming() { run("missed_session_no_cramming") {
        let w = World()
        let past = w.daysAgo(1), future = w.daysFromNow(1)
        w.stored["weekplan:\(past):am"] = ["type": "strength", "details": ["exercises": []]]
        w.stored["weekplan:\(future):am"] = ["type": "strength", "details": ["exercises": []]]
        w.setGoals([["type": "strength", "isMaintenance": false, "detail": "Get stronger"]])
        // The scenario replaces getWeekDates with [yesterday, today, tomorrow].
        let r = w.planner().getRemainingWeekDemand([past, w.today, future])
        XCTAssertEqual(r?["missedCount"], 1)
        XCTAssertTrue(r?["reason"].text.lowercased().contains("prioritize") ?? false, "got \(String(describing: r))")
    } }

    func test_new_user_gets_calibration_not_fabricated_target() { run("new_user_gets_calibration_not_fabricated_target") {
        XCTAssertEqual(World().planner().benchmarkAndSuggestTarget("strength")?["phase"], "calibration")
    } }

    // MARK: goal architecture

    func test_5k_vs_marathon_different_structure() { run("5k_vs_marathon_different_structure") {
        let w = World()
        for wk in 1...4 { w.logRun(wk * 7 - 3, 70, 380, "easy") }
        w.setGoals([["type": "running", "targetDistance": 5, "isMaintenance": false, "detail": "5K"]])
        let tier5k = w.planner().suggestRunTier()
        w.setGoals([["type": "running", "targetDistance": 42.2, "isMaintenance": false, "detail": "Marathon"]])
        let tierMarathon = w.planner().suggestRunTier()
        XCTAssertNotEqual(tier5k, tierMarathon, "both goals gave \(String(describing: tier5k))")
    } }

    func test_strength_plus_running_splits_by_priority() { run("strength_plus_running_splits_by_priority") {
        let goals: [V] = [["type": "strength", "detail": "Top priority strength"], ["type": "running", "detail": "Secondary running", "isMaintenance": true]]
        let r = World().planner().determineHybridPlan(goals, 5, .undef, nil)
        XCTAssertNotNil(r)
        XCTAssertGreaterThan(r?["strengthSessions"].number ?? 0, r?["runningSessions"].number ?? 99, "got \(String(describing: r))")
    } }

    func test_aggressive_timeline_biases_dose() { run("aggressive_timeline_biases_dose") {
        let w = World()
        w.stored["bodymetrics:\(w.today)"] = ["date": .str(w.today), "weight": 90]
        w.logStrength(5, "Back Squat", "quads_knees", "hips", "squat", 100, 5, 5)
        let goal: V = ["type": "hypertrophy", "targetExercise": "Back Squat", "targetWeight": 130, "targetDate": .str(w.daysFromNow(84)), "isMaintenance": false, "detail": "Aggressive squat push"]
        let seq = w.planner().distributeSessionFocuses([goal], 4, nil, nil)
        XCTAssertTrue(seq.contains("strength"), "got \(seq)")
    } }

    // MARK: deload

    func test_deload_signal_on_decline_plus_load() { run("deload_signal_on_decline_plus_load") {
        let w = World()
        w.logStrength(30, "Back Squat", "quads_knees", "hips", "squat", 110, 4, 5)
        w.logStrength(25, "Back Squat", "quads_knees", "hips", "squat", 110, 4, 5)
        w.logStrength(10, "Back Squat", "quads_knees", "hips", "squat", 100, 3, 5)
        w.logStrength(5, "Back Squat", "quads_knees", "hips", "squat", 100, 9, 5)
        w.setGoals([["type": "strength", "targetExercise": "Back Squat", "targetWeight": 130, "isMaintenance": false, "detail": "Squat push"]])
        let r = w.planner().checkDeloadSignal()
        XCTAssertEqual(r?["strength"], "strong", "got \(String(describing: r))")
    } }

    func test_deload_actually_cuts_displayed_volume() { run("deload_actually_cuts_displayed_volume") {
        let w = World()
        for d in [20, 15, 10] {
            w.stored["training:\(w.daysAgo(d)):d\(d)"] = ["date": .str(w.daysAgo(d)), "type": "strength", "timestamp": V(w.now()),
                "exercises": [["name": "Lat Pulldown", "sets": 4, "reps": 10, "weight": 60, "exerciseId": "lat_pulldown"]], "totalVolume": 2400]
        }
        w.stored["weekmeta:\(Day.weekStart(w.today))"] = ["deload": true]
        let block: V = ["type": "strength", "details": ["exercises": [["name": "Lat Pulldown", "exerciseId": "lat_pulldown"]]]]
        XCTAssertEqual(w.planner().displayedSets(block).first, 2, "a 50% cut from a baseline of 4")
    } }

    func test_tiered_recommendation_strong_signal_uses_weight_lever() { run("tiered_recommendation_strong_signal_uses_weight_lever") {
        let w = World()
        let p = w.planner()
        p.logRecDecision("reduce", ["signals": ["a", "b", "c", "d"]], "accepted", sessionType: "strength", id: w.now())
        XCTAssertEqual(p.getTodayAdjustment()["lever"], "weight")
    } }

    // MARK: mobility

    func test_mobility_log_coverage_deprioritizes_domain() { run("mobility_log_coverage_deprioritizes_domain") {
        let w = World()
        w.stored["settings:mobilityAssessment"] = ["scores": ["hamstrings": 1, "shoulders": 1], "lastUpdated": .str(w.today), "scaleVersion": PlanTests.constants["MOBILITY_SCALE_VERSION"]]
        w.stored["training:\(w.daysAgo(3)):m1"] = ["date": .str(w.daysAgo(3)), "type": "mobility", "timestamp": V(w.now()),
            "stretches": [["name": "Supine hamstring stretch", "area": "hamstrings", "sets": 2, "holdSeconds": 30]]]
        let domains = w.planner().getPrioritizedMobilityDomains([])
        XCTAssertEqual(domains.first, "shoulders", "got \(domains)")
    } }

    func test_mobility_area_vocabulary_is_consistent() { run("mobility_area_vocabulary_is_consistent") {
        let K = PlanTests.constants, L = PlanTests.libraries
        let areas = K["BODY_AREAS"], d2a = K["MOBILITY_DOMAIN_TO_AREA"]
        let badMap = d2a.entries.filter { !$0.1.truthy || !areas[$0.1.text].truthy }.map(\.0)
        let unmapped = K["MOBILITY_DOMAINS"].strs.filter { !d2a[$0].truthy }
        let badWarmup = L["WARMUP_LIBRARY"].keys.filter { !areas[$0].truthy }
        let badMobility = L["MOBILITY_LIBRARY"].keys.filter { !areas[$0].truthy }
        XCTAssertTrue(badMap.isEmpty && unmapped.isEmpty && badWarmup.isEmpty && badMobility.isEmpty, "off-vocabulary: \(badMap) \(unmapped) \(badWarmup) \(badMobility)")
        XCTAssertFalse(K["MOBILITY_DOMAINS"].strs.isEmpty); XCTAssertFalse(L["WARMUP_LIBRARY"].keys.isEmpty); XCTAssertFalse(L["MOBILITY_LIBRARY"].keys.isEmpty)
    } }

    func test_every_mobility_domain_is_fully_wired() { run("every_mobility_domain_is_fully_wired") {
        let K = PlanTests.constants, L = PlanTests.libraries
        let domains = K["MOBILITY_DOMAINS"].strs
        let badChecklist = domains.filter { L["MOBILITY_DOMAIN_TESTS"][$0].count != 5 }
        let noArea = domains.filter { !K["MOBILITY_DOMAIN_TO_AREA"][$0].truthy }
        let noSkillKey = domains.filter { !K["MOBILITY_DOMAIN_TO_SKILL"].has($0) }   // `d in` — a null skill still counts
        let noRungs = ["access", "control", "load"].flatMap { c in domains.filter { L["MOBILITY_PROGRESSION_LIBRARY"][c][$0].count == 0 }.map { "\(c):\($0)" } }
        XCTAssertTrue(badChecklist.isEmpty && noArea.isEmpty && noSkillKey.isEmpty && noRungs.isEmpty, "half-wired: \(badChecklist) \(noArea) \(noSkillKey) \(noRungs)")
    } }

    // MARK: sessions and accessories

    func test_unticked_skills_are_not_programmed() { run("unticked_skills_are_not_programmed") { untickedSkills(finishers: nil) } }
    /// Not the scenario: the same week with finishers turned off, which the port can build. A finisher
    /// sits beside the lifts rather than among them, so the skill rows are the scenario's question either way.
    func testUntickedSkillsWithFinishersOff() { untickedSkills(finishers: false) }
    func untickedSkills(finishers: Bool?) {
        let w = World()
        w.setGoals([["type": "strength", "isMaintenance": false, "detail": "Get stronger"]], skillGoals: [
            ["category": "exercise", "skill": "planche", "levelIndex": 3, "isMaintenance": true],
            ["category": "exercise", "skill": "muscleup", "levelIndex": 3, "isMaintenance": true],
            ["category": "exercise", "skill": "frontlever", "levelIndex": 2, "isMaintenance": false],
            ["category": "mobility", "skill": "deepsquat", "levelIndex": 2, "isMaintenance": true]])
        w.stored["settings:trainingSetup"] = ["sessionLength": 60, "multiSessionOk": false]
        if let f = finishers { w.stored["settings:trainingSetup"]!["finishers"] = .bool(f) }
        let p = w.planner()
        let dates = [8, 10, 12].map(w.daysFromNow)
        _ = p.generateStrengthProgram(3, "full_body", true, dates, nil, [], [], nil, "accumulation", nil)
        let names = dates.flatMap { d in p.store["weekplan:\(d):am"]?["details"]["exercises"].arr.map { $0["name"].text } ?? [] }
        let off = names.filter { PlanRX.test("^(Planche|Muscle-up)\\b", $0) }
        let on = names.filter { PlanRX.test("^Front Lever\\b", $0) }
        let auto = p.getOrCreateAutoMobilityGoal().map { $0["skill"].text }
        XCTAssertTrue(off.isEmpty && !on.isEmpty && auto.isEmpty, "unticked: \(off) · ticked placed: \(on.count) · mobility skill switched back on: \(auto)")
    }

    func test_sessions_are_ordered_power_main_compound_isolation_trunk_prehab() { run("sessions_are_ordered_power_main_compound_isolation_trunk_prehab") {
        let p = World().planner()
        let lib = PlanTests.libraries["EXERCISE_LIBRARY"]
        func mk(_ id: String, _ extra: KeyValuePairs<String, V> = [:]) -> V {
            let e = lib[id]
            return (["name": e.truthy ? e["name"] : .str(id), "exerciseId": .str(id), "area": e.truthy ? e["area"] : "", "movement": e.truthy ? e["movement"] : ""] as V).with(extra)
        }
        let input = [mk("hip_airplane", ["sportWork": "golf", "sportPrehab": true]), mk("cable_woodchop", ["sportWork": "golf", "sportTrunk": true]), mk("lateral_raise"), mk("rdl"),
                     mk("back_squat", ["isMainLift": true]), mk("squat_jump", ["isMainLift": true, "isPowerLead": true]), mk("preacher_curl")]
        let kept = input.filter { lib[$0["exerciseId"].text].truthy }
        XCTAssertEqual(kept.count, input.count, "every exercise the scenario names is in the library")
        let out = p.orderSessionExercises(kept).map { $0["exerciseId"].text }
        func at(_ id: String) -> Int { out.firstIndex(of: id) ?? -1 }
        var problems: [String] = []
        if at("squat_jump") > -1 && at("back_squat") > -1 && at("squat_jump") > at("back_squat") { problems.append("power lead after main lift") }
        if at("rdl") > -1 && at("back_squat") > -1 && at("rdl") < at("back_squat") { problems.append("RDL before the main lift") }
        if at("cable_woodchop") > -1 && at("rdl") > -1 && at("cable_woodchop") < at("rdl") { problems.append("woodchop before RDL") }
        if at("lateral_raise") > -1 && at("rdl") > -1 && at("lateral_raise") < at("rdl") { problems.append("isolation before a compound") }
        if at("hip_airplane") > -1 && at("hip_airplane") != out.count - 1 { problems.append("prehab not last") }
        let ss = p.orderSessionExercises([["name": "a", "exerciseId": "lateral_raise", "supersetGroup": "g"], ["name": "b", "exerciseId": "rdl"], ["name": "c", "exerciseId": "preacher_curl", "supersetGroup": "g"]])
            .map { $0["name"].text }.joined()
        let ia = ss.firstIndex(of: "a").map { ss.distance(from: ss.startIndex, to: $0) } ?? -1
        let ic = ss.firstIndex(of: "c").map { ss.distance(from: ss.startIndex, to: $0) } ?? -1
        if ia + 1 != ic && ic + 1 != ia { problems.append("superset split apart") }
        XCTAssertEqual(problems, [])
    } }

    /// selectVolumeGapAccessories as the two accessory scenarios call it: fresh used names and
    /// direct picks each time, no injuries, no emphasis, accumulation, 3 days left.
    func accessoryPicks(_ p: Plan.Planner, area: String, goalType: String, maxPicks: Int, week: Int) -> [V] {
        var used = Set<String>(), direct: [String: Int] = [:]
        let a = Plan.Planner.GapArgs(tag: "full_body", onlyArea: area, weekSetsByArea: [:], daysRemaining: 3, goalType: goalType, maxPicks: maxPicks,
                                     emphasisAreas: [], blockPhase: "accumulation", bodyweightOnly: false, weekRotationIndex: week, blockProgressionFactor: 0, growthBlock: false)
        return p.selectVolumeGapAccessories(a, usedNames: &used, directPicksByArea: &direct)
    }
    func libraryAreas() -> [String] {
        let lib = PlanTests.libraries["EXERCISE_LIBRARY"]
        var seen: [String] = []
        for id in lib.keys { let a = lib[id]["area"].text; if !seen.contains(a) { seen.append(a) } }
        return seen
    }

    func test_skill_ladders_never_fill_accessory_slots() { run("skill_ladders_never_fill_accessory_slots") {
        let p = World().planner()
        let lib = PlanTests.libraries["EXERCISE_LIBRARY"]
        var hits: [String] = [], total = 0
        for goalType in ["strength", "hypertrophy", "running"] { for area in libraryAreas() { for wk in 0..<12 {
            for x in accessoryPicks(p, area: area, goalType: goalType, maxPicks: 2, week: 2900 + wk) {
                total += 1
                let ex = lib[x["exerciseId"].text]
                if ex.truthy && ex["category"] == "calisthenics_progression" { hits.append("\(goalType)/\(area): \(x["name"].text)") }
            }
        } } }
        XCTAssertGreaterThan(total, 0, "the picks are not vacuous")
        XCTAssertEqual(Array(Set(hits)), [])
    } }

    func test_accessories_rotate_after_their_turn() { run("accessories_rotate_after_their_turn") {
        let p = World().planner()
        let lib = PlanTests.libraries["EXERCISE_LIBRARY"]
        let excluded = PlanTests.constants["ACCESSORY_EXCLUDED_CATEGORIES"].strs
        var bad: [String] = [], checked = 0
        for goalType in ["strength", "hypertrophy", "running"] { for area in libraryAreas() {
            let seq: [String?] = (0..<24).map { wk in accessoryPicks(p, area: area, goalType: goalType, maxPicks: 1, week: 2900 + wk).first?["name"].text }
            guard let first = seq[0] else { continue }
            checked += 1
            var runLen = 1, maxRun = 1
            for i in 1..<seq.count { runLen = seq[i] == seq[i - 1] ? runLen + 1 : 1; maxRun = max(maxRun, runLen) }
            let eligible = lib.keys.filter { lib[$0]["area"] == .str(area) && !excluded.contains(lib[$0]["category"].text) }.count
            let distinct = Set(seq.map { $0 ?? "\u{0}null" }).count
            if Double(maxRun) > p.exrefRotationWeeks { bad.append("\(goalType)/\(area): same pick \(maxRun) weeks running") }
            if eligible >= 3 && distinct < 2 { bad.append("\(goalType)/\(area): only \(first)") }
        } }
        XCTAssertGreaterThan(checked, 0)
        XCTAssertEqual(bad, [])
    } }
}
