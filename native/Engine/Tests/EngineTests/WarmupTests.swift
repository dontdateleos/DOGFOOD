import XCTest
@testable import Engine

final class WarmupTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let libs = Spec.json("libraries.json")["libraries"] as! [String: Any]

    /// The drill content, from spec/libraries.json. The warm-up rotates through the library's
    /// warmupSuitable exercises in the library's own order, which a parsed dictionary loses, so
    /// the order is read off the file text.
    static let content: Warmup.Content = {
        let raw = libs["EXERCISE_LIBRARY"] as! [String: [String: Any]]
        let text = try! String(contentsOf: Spec.root.appendingPathComponent("spec/libraries.json"), encoding: .utf8)
        let start = text.range(of: "\"EXERCISE_LIBRARY\"")!.upperBound
        func pos(_ id: String) -> String.Index { text.range(of: "\"\(id)\":", range: start..<text.endIndex)!.lowerBound }
        let suitable = raw.filter { ($0.value["warmupSuitable"] as? Bool) == true }.map(\.key).sorted { pos($0) < pos($1) }
        let drills = suitable.map { id -> Warmup.LibraryDrill in
            let e = raw[id]!
            return .init(name: e["name"] as! String, area: e["area"] as? String, secondaryArea: e["secondaryArea"] as? String)
        }
        let unsuitable = Set(raw.filter { ($0.value["stretchingSuitable"] as? Bool) == false }.map(\.key))
        return Warmup.Content(warmupLibrary: libs["WARMUP_LIBRARY"] as! [String: [String]],
                              mobilityLibrary: Spec.decode(libs["MOBILITY_LIBRARY"])!,
                              libraryDrills: drills, stretchingUnsuitable: unsuitable, library: Spec.library)
    }()

    /// Today as the app would read it from a case's stored keys.
    static func day(_ c: [String: Any], today: String) -> Warmup.Day {
        let stored = c["stored"] as! [String: Any]
        let planned = (stored["planned_session:\(today)"] as? [String: Any]).flatMap { Spec.decode($0["exercises"], as: [Warmup.Exercise].self) } ?? []
        let blocks: [Warmup.DayBlock] = ["am", "pm"].compactMap { Spec.decode(stored["weekplan:\(today):\($0)"]) }
        let setup = stored["settings:trainingSetup"] as? [String: Any]
        let len: String? = (setup?["sessionLength"] as? String) ?? Spec.num(setup?["sessionLength"]).map(JS.str)
        let sessions = Warmup.LoggedSession.chronological(stored.keys.filter { $0.hasPrefix("training:") }.sorted().compactMap { Spec.decode(stored[$0]) })
        var d = Warmup.Day(today: today, timeZone: TimeZone(identifier: "Australia/Brisbane")!, sessionType: c["sessionType"] as! String,
                           plannedExercises: planned, blocks: blocks, sessionLength: len, sessions: sessions)
        d.pins = ((stored["mobilityPin:\(today)"] as? [String: Any])?["areas"] as? [String]) ?? []
        // getCurrentGoals: the latest record on or before today.
        if let k = stored.keys.filter({ $0.hasPrefix("goals:") && String($0.dropFirst(6)) <= today }).sorted().last,
           let sg = (stored[k] as? [String: Any])?["skillGoals"] as? [[String: Any]] {
            d.mobilityGoalSkills = sg.filter { $0["category"] as? String == "mobility" && !(($0["isMaintenance"] as? Bool) ?? false) }.compactMap { $0["skill"] as? String }
        }
        if let a = stored["settings:mobilityAssessment"] as? [String: Any], Spec.num(a["scaleVersion"]) == Warmup.mobilityScaleVersion {
            d.mobilityScores = (a["scores"] as? [String: Double]) ?? [:]
        }
        return d
    }

    func testGoldenWarmup() {
        let g = Spec.json("golden-warmup.json")
        let today = "2026-06-17"
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let n = c["name"] as! String
            let stored = c["stored"] as! [String: Any]
            // Inputs this port takes ready-made: none of the cases carry them, so they stay empty.
            XCTAssertFalse(stored.keys.contains { $0.hasPrefix("injury:") || $0.hasPrefix("warmupLog:") || $0.hasPrefix("postMobilityLog:") }, n)
            let d = Self.day(c, today: today)
            let week = Set((0..<7).map { Engine.Day.shift(Engine.Day.weekStart(today), $0) })
            XCTAssertFalse(d.sessions.contains { week.contains($0.date) && ($0.type == "strength" || $0.type == "mobility") }, "\(n): the week's stretch ledger is not empty")

            let a = Warmup.areas(d, library: Spec.library)
            let wa = c["areas"] as! [String: Any]
            m.check(a.ordered == wa["ordered"] as! [String], "\(n) ordered: \(a.ordered)")
            m.check(a.priority == (wa["priority"] as! [String: Double]), "\(n) priority: \(a.priority)")
            m.check(a.pinnedAreas == wa["pinnedAreas"] as! [String], "\(n) pins: \(a.pinnedAreas)")
            m.check(a.loadFlagged == (wa["loadFlagged"] as! [String: Double]), "\(n) loadFlagged: \(a.loadFlagged)")
            m.check(a.runFlagged == (wa["runFlagged"] as! [String: Double]), "\(n) runFlagged: \(a.runFlagged)")
            let wk = wa["mustKeep"] as! [String: [String: Any]]
            m.check(Set(a.mustKeep.keys) == Set(wk.keys), "\(n) mustKeep: \(a.mustKeep.keys.sorted())")
            for (k, v) in wk {
                let want = Warmup.MustKeep.opener(name: v["opener"] as? String, power: (v["power"] as? Bool) ?? false)
                m.check(a.mustKeep[k] == want, "\(n) mustKeep[\(k)]: \(String(describing: a.mustKeep[k]))")
            }
            let wantCool = (c["plannedCooldown"] as! [[String: Any]]).map { $0["name"] as? String }
            m.check(Warmup.plannedCooldownStretches(d).map(\.stretch.name) == wantCool, "\(n) planned cool-down")

            func drills(_ key: String) -> [Warmup.Drill] {
                (c[key] as! [[String: Any]]).map { .init(stage: $0["stage"] as! String, text: $0["text"] as! String, dose: $0["dose"] as? String) }
            }
            let w = Warmup.warmup(d, content: Self.content), cd = Warmup.cooldown(d, content: Self.content)
            // A lifting day of 45 min and under: the Swift app diverges from the old app here on
            // the owner's request (2026-12-20), a shorter warm-up and cool-down. Those cases are
            // checked against the Swift app's own lists and the new minutes.
            if let short = ShortSessionTests.shortWarmups[n] {
                m.check(w.map(\.description) == short.warmup, "\(n) warm-up (Swift, short session):\n  got  \(w)")
                m.check(cd.map(\.description) == short.cooldown, "\(n) cool-down (Swift, short session):\n  got  \(cd)")
                let len = Double(d.sessionLength ?? "")
                m.check(Warmup.warmupMinutes(d, content: Self.content) <= TimeEstimate.warmupAllowanceMin(len), "\(n) warm-up minutes")
                m.check(Warmup.cooldownMinutes(d, content: Self.content) <= TimeEstimate.cooldownBudgetMin(len), "\(n) cool-down minutes")
                continue
            }
            let ww = drills("warmup")
            m.check(w == ww, "\(n) warm-up:\n  got  \(w)\n  want \(ww)")
            let wc = drills("cooldown")
            m.check(cd == wc, "\(n) cool-down:\n  got  \(cd)\n  want \(wc)")
        }
        m.assertNone()
    }

    func testRules() {
        // Branches the answer file does not reach.
        XCTAssertEqual(Warmup.runProtocolKey("race", 21.1), "race_long")
        XCTAssertEqual(Warmup.runProtocolKey("race", 10), "race")
        XCTAssertEqual(Warmup.drillsForInjury(["pogo hops, 15", "ankle circles", "heel-elevated squat rocks"], .init(part: "calf", currentSeverity: 6)), ["ankle circles", "heel-elevated squat rocks"])
        XCTAssertEqual(Warmup.drillsForInjury(["pogo hops, 15", "toy-soldier walks"], .init(part: "calf", currentSeverity: 3)), ["toy-soldier walks"])
        XCTAssertEqual(Warmup.matchInjuryToArea([.init(part: "Achilles", currentSeverity: 4), .init(part: "Lower back", currentSeverity: 3)]).order, ["calves", "lower_back"])
        XCTAssertEqual(Warmup.groundAdapt("hover", ["forearms"])?.name, "Forearm hover, knees an inch up")
        XCTAssertEqual(Warmup.groundAdapt("cossack", ["quads_knees"])?.name, "Cossack squat, half depth, holding on")
        XCTAssertNil(Warmup.groundAdapt("activeHang", ["shoulders"]))
        XCTAssertEqual(Warmup.groundAdapt("bearCrawl", ["lower_back"])?.name, "Bird dog")
        XCTAssertEqual(Warmup.primeForOpener(.init(name: "Back Squat"), false, "40kg×5, 60kg×3", Spec.library), "Ramp up on Back Squat: 40kg×5, 60kg×3 — 3 min")
        XCTAssertEqual(Warmup.rampUpSets(100, 5, plateJump: 2.5).map(\.kg), [40, 60, 80, 90])
        XCTAssertEqual(Warmup.withDefaultDose("foam roll hamstrings"), "foam roll hamstrings, 30-45s")
        XCTAssertEqual(Warmup.shortDose("hip CARs, 3 each side"), "hip CARs 3/side")
        XCTAssertEqual(Warmup.tighten("Copenhagen plank, slow lower — 3 sets x 6-8 each side, short lever to start"), "Copenhagen plank · slow lower — 3×6-8/side · short lever to start")
        let (lo, hi) = Warmup.drillDoseSeconds("band monster walks 8-10/side")
        XCTAssertEqual([lo, hi], [48, 64])
    }

    func testConstantsMatchSpec() {
        let c = Spec.constants
        func rx(_ k: String) -> String? { (c[k] as? [String: Any])?["regex"] as? String }
        for (k, v) in [("WARMUP_TIME_CAP", Warmup.warmupTimeCap), ("WARMUP_TIME_PER_AREA", Warmup.warmupTimePerArea), ("MOBILITY_TIME_CAP", Warmup.mobilityTimeCap),
                       ("MOBILITY_TIME_PER_AREA", Warmup.mobilityTimePerArea), ("RUN_DYNAMIC_CAP_S", Warmup.runDynamicCapS), ("RACE_LONG_MIN_KM", Warmup.raceLongMinKm),
                       ("LOAD_RATIO_THRESH_AREA", Warmup.loadRatioThreshArea), ("LOAD_RATIO_THRESH_RUN", Warmup.loadRatioThreshRun), ("DRILL_TRANSITION_S", Warmup.drillTransitionS),
                       ("DRILL_LIST_MAX", Double(Warmup.drillListMax)), ("COOLDOWN_FOCUS_AREAS", Double(Warmup.cooldownFocusAreas)), ("PNF_CYCLE_SECONDS", Warmup.pnfCycleSeconds),
                       ("MOBILITY_SECONDS_PER_REP", Warmup.mobilitySecondsPerRep), ("MOBILITY_WEEKLY_TARGET_SECONDS", Warmup.mobilityWeeklyTargetSeconds),
                       ("MOBILITY_WEEKLY_FLOOR_SECONDS", Warmup.mobilityWeeklyFloorSeconds), ("MOBILITY_SCALE_VERSION", Warmup.mobilityScaleVersion),
                       ("WARMUP_INJURY_GENTLE_FROM", Warmup.warmupInjuryGentleFrom)] {
            XCTAssertEqual(Spec.num(c[k]), v, k)
        }
        XCTAssertEqual(Warmup.warmupTimeCap, TimeEstimate.warmupTimeCap)
        XCTAssertEqual(Warmup.mobilityTimeCap, TimeEstimate.mobilityTimeCap)
        XCTAssertEqual(c["RUN_WARMUP_BUDGET"] as? [String: Double], Warmup.runWarmupBudget)
        XCTAssertEqual(c["RUN_COOLDOWN_BUDGET"] as? [String: Double], Warmup.runCooldownBudget)
        XCTAssertEqual(c["RUN_RAISE_BY_TYPE"] as? [String: String], Warmup.runRaiseByType)
        XCTAssertEqual(c["MOBILITY_TARGET_BY_LEVEL"] as? [String: Double], Warmup.mobilityTargetByLevel)
        XCTAssertEqual(c["MOBILITY_LEVEL_TO_CATEGORY"] as? [String: String], Warmup.mobilityLevelToCategory)
        XCTAssertEqual(c["MOBILITY_DOMAINS"] as? [String], Warmup.mobilityDomains)
        XCTAssertEqual(c["MOBILITY_DOMAIN_TO_AREA"] as? [String: String], Warmup.mobilityDomainToArea)
        XCTAssertEqual(c["MOBILITY_SKILL_TARGET_AREAS"] as? [String: [String]], Warmup.mobilitySkillTargetAreas)
        XCTAssertEqual(c["STATIC_EXCLUDED_MODALITIES"] as? [String], Warmup.staticExcludedModalities)
        XCTAssertEqual(c["ROM_LOADED_CATEGORIES"] as? [String], Warmup.romLoadedCategories)
        XCTAssertEqual(c["RAMP_UP_SETS"] as? [String: [[Double]]], Warmup.rampUpSets)
        XCTAssertEqual((c["PLAN_TYPES"] as? [String: [String: Any]])?.mapValues { $0["areas"] as! [String] }, Warmup.planTypeAreas)
        XCTAssertEqual(rx("DRILL_DOSE_TAIL"), Warmup.drillDoseTail)
        XCTAssertEqual((c["DRILL_DOSE_TAIL"] as? [String: Any])?["flags"] as? String, "i")
        XCTAssertEqual(rx("WARMUP_INJURY_EXCLUDE_RE"), Warmup.warmupInjuryExcludeRE)
        XCTAssertEqual(rx("WARMUP_INJURY_GENTLE_RE"), Warmup.warmupInjuryGentleRE)
        let parts = (c["INJURY_PART_AREA"] as! [[Any]]).map { (($0[0] as! [String: Any])["regex"] as! String, $0[1] as! String) }
        XCTAssertEqual(parts.map(\.0), Warmup.injuryPartArea.map(\.pattern))
        XCTAssertEqual(parts.map(\.1), Warmup.injuryPartArea.map(\.area))
        let moves = c["GROUND_MOVES"] as! [String: [String: Any]]
        XCTAssertEqual(Set(moves.keys), Set(Warmup.groundMoves.keys))
        for (k, v) in moves {
            let want = Warmup.GroundMove(name: v["name"] as! String, dose: v["dose"] as! String, tags: v["tags"] as! [String], area: v["area"] as? String,
                                         positional: v["positional"] as? String, highOnly: (v["highOnly"] as? Bool) ?? false, kneeAlt: v["kneeAlt"] as? String)
            XCTAssertEqual(Warmup.groundMoves[k], want, k)
        }
        let menus = c["GROUND_MENUS"] as! [String: [String: [String]]]
        XCTAssertEqual(Set(menus.keys), Set(Warmup.groundMenus.keys))
        for (k, v) in menus {
            XCTAssertEqual(Warmup.groundMenus[k]?.move, v["move"], k)
            XCTAssertEqual(Warmup.groundMenus[k]?.prime, v["prime"], k)
        }
    }
}
