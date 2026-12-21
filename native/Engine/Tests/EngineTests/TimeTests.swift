import XCTest
@testable import Engine

final class TimeTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    let g = Spec.json("golden-time.json")

    func testSessionEstimates() {
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let block: Block? = Spec.decode(c["block"])
            let len = Spec.num(c["sessionLength"])
            let got = TimeEstimate.estimate(block, sessionLength: len, library: Spec.library)
            // A lifting day of 45 min and under: the Swift app diverges from the old app here on the
            // owner's request (2026-12-20) (shorter warm-up, the cool-down inside the session, 1 min
            // ramp-ups after the first compound, 180 s heavy rest at 31-45 min).
            if let want = Self.shortEstimates["\(c["name"]!)@\(len.map(JS.str) ?? "")"] {
                m.check(got == want, "\(c["name"]!) @\(len.map(JS.str) ?? "none") (Swift, short session): got \(got.map(JS.str) ?? "nil"), want \(want)")
                continue
            }
            m.check(got == Spec.num(c["minutes"]), "\(c["name"]!) @\(len.map(JS.str) ?? "none"): got \(got.map(JS.str) ?? "nil"), want \(c["minutes"]!)")
            if let want = c["minutesPersonalPace"] {
                let p = TimeEstimate.estimate(block, personalPace: ["easy": 5.9, "tempo": 4.9], sessionLength: len, library: Spec.library)
                m.check(p == Spec.num(want), "\(c["name"]!) personal pace: got \(p.map(JS.str) ?? "nil"), want \(want)")
            }
        }
        m.assertNone()
    }
    func testAllowances() {
        let m = Misses()
        for a in g["allowances"] as! [[String: Any]] {
            let len = Spec.num(a["sessionLength"])
            // 45 min and under: the Swift app diverges here on the owner's request (2026-12-20).
            if let short = Self.shortAllowances[len ?? -1] {
                m.check(TimeEstimate.warmupAllowanceMin(len) == short.warmup, "warm-up @\(String(describing: len)) (Swift, short session)")
                m.check(TimeEstimate.cooldownBudgetMin(len) == short.cooldown, "cool-down @\(String(describing: len)) (Swift, short session)")
                continue
            }
            m.check(TimeEstimate.warmupAllowanceMin(len) == Spec.num(a["warmupAllowanceMin"]), "warm-up @\(String(describing: len))")
            m.check(TimeEstimate.cooldownBudgetMin(len) == Spec.num(a["cooldownBudgetMin"]), "cool-down @\(String(describing: len))")
        }
        for r in g["runPrep"] as! [[String: Any]] {
            m.check(TimeEstimate.runPrepMin(r["runType"] as? String) == Spec.num(r["runPrepMin"]), "run prep \(String(describing: r["runType"]))")
        }
        m.assertNone()
    }
    /// The Swift app's own minutes at 45 min and under (the old app's are in spec/golden-time.json):
    /// the estimate now holds warm-up + lifts + cool-down.
    static let shortEstimates: [String: Double] = [
        "strength day@20": 37, "strength day@30": 39, "strength day@45": 46,
        "hypertrophy day@20": 37, "hypertrophy day@30": 39, "hypertrophy day@45": 46,
        "power day@20": 32, "power day@30": 34, "power day@45": 40,
        "no set counts@20": 23, "no set counts@30": 25, "no set counts@45": 30,
        "superset and drop set@20": 24, "superset and drop set@30": 26, "superset and drop set@45": 30,
        "skipped for injury@20": 18, "skipped for injury@30": 20, "skipped for injury@45": 24,
        "metcon@20": 21, "metcon@30": 23, "metcon@45": 25,
    ]
    /// Warm-up and cool-down minutes at 45 min and under, the Swift app's (old app: 3/7, 3/7, 5/7, 5/7, 5/11, 7/11).
    static let shortAllowances: [Double: (warmup: Double, cooldown: Double)] = [
        15: (3, 3), 20: (3, 3), 25: (4, 4), 30: (4, 4), 40: (4, 5), 45: (5, 5),
    ]

    func testShortSessionRules() {
        XCTAssertTrue(TimeEstimate.isShort(45)); XCTAssertTrue(TimeEstimate.isShort(20))
        XCTAssertFalse(TimeEstimate.isShort(60)); XCTAssertFalse(TimeEstimate.isShort(0)); XCTAssertFalse(TimeEstimate.isShort(nil))
        XCTAssertEqual(TimeEstimate.warmupAllowanceMin(50), 7)   // between the settings: as the old app
        XCTAssertEqual(TimeEstimate.cooldownBudgetMin(60), 15)
    }

    func testConstantsMatchSpec() {
        let w = Spec.constants["WORKOUT_TIME_ESTIMATE"] as! [String: [String: Any]]
        let st = w["strength"]!, run = w["running"]!, mob = w["mobility"]!
        XCTAssertEqual(st["defaultSetsByCategory"] as? [String: Double], TimeEstimate.defaultSetsByCategory)
        XCTAssertEqual(st["workSecondsPerSetByFocus"] as? [String: Double], TimeEstimate.workSecondsPerSetByFocus)
        XCTAssertEqual(Spec.num(st["restSecondsHeavy"]), TimeEstimate.restSecondsHeavy)
        XCTAssertEqual(Spec.num(st["restSecondsHypertrophyCompound"]), TimeEstimate.restSecondsHypertrophyCompound)
        XCTAssertEqual(Spec.num(st["restSecondsIsolation"]), TimeEstimate.restSecondsIsolation)
        XCTAssertEqual(Spec.num(st["generalWarmupMin"]), TimeEstimate.generalWarmupMin)
        XCTAssertEqual(Spec.num(st["perCompoundExerciseRampUpMin"]), TimeEstimate.perCompoundExerciseRampUpMin)
        XCTAssertEqual(Spec.num(st["cooldownMin"]), TimeEstimate.cooldownMin)
        XCTAssertEqual(st["transitionSeconds"] as? [String: Double], TimeEstimate.transitionSeconds)
        XCTAssertEqual(run["defaultPaceMinPerKm"] as? [String: Double], TimeEstimate.defaultPaceMinPerKm)
        XCTAssertEqual(Spec.num(run["warmupCooldownMin"]), TimeEstimate.warmupCooldownMin)
        XCTAssertEqual(run["intervalRecoveryBufferMin"] as? [String: Double], TimeEstimate.intervalRecoveryBufferMin)
        XCTAssertEqual(run["defaultDurationMin"] as? [String: Double], TimeEstimate.defaultDurationMin)
        XCTAssertEqual(Spec.num(mob["restSecondsBetweenSets"]), TimeEstimate.mobilityRestSecondsBetweenSets)
        XCTAssertEqual(Spec.num(mob["transitionSeconds"]), TimeEstimate.mobilityTransitionSeconds)
        XCTAssertEqual(Spec.num(mob["generalWarmupMin"]), TimeEstimate.mobilityGeneralWarmupMin)
        let c = Spec.constants
        for (k, v) in [("WARMUP_SHARE_45", TimeEstimate.warmupShare45), ("WARMUP_SHARE_30", TimeEstimate.warmupShare30), ("WARMUP_SHARE_20", TimeEstimate.warmupShare20),
                       ("SHORT_SESSION_MAX_MIN", TimeEstimate.shortSessionMaxMin), ("SHORT_SESSION_HEAVY_REST_SEC", TimeEstimate.shortSessionHeavyRestSec),
                       ("SHORT_SESSION_COMPOUND_REST_SEC", TimeEstimate.shortSessionCompoundRestSec), ("SHORT_SESSION_ISOLATION_REST_SEC", TimeEstimate.shortSessionIsolationRestSec),
                       ("SUPERSET_SHARED_REST_FACTOR", TimeEstimate.supersetSharedRestFactor), ("DROPSET_EXTRA_SECONDS", TimeEstimate.dropsetExtraSeconds),
                       ("RESTPAUSE_EXTRA_SECONDS", TimeEstimate.restpauseExtraSeconds), ("MOBILITY_SECONDS_PER_REP", TimeEstimate.mobilitySecondsPerRep),
                       ("WARMUP_TIME_CAP", TimeEstimate.warmupTimeCap), ("MOBILITY_TIME_CAP", TimeEstimate.mobilityTimeCap)] {
            XCTAssertEqual(Spec.num(c[k]), v, k)
        }
        XCTAssertEqual(Set(c["RUN_SELF_WARMING"] as! [String]), TimeEstimate.runSelfWarming)
        XCTAssertEqual((c["MOBILITY_UNILATERAL_RE"] as? [String: String])?["regex"]?.replacingOccurrences(of: "\\/", with: "/"), TimeEstimate.unilateral.pattern)
        XCTAssertEqual((c["STRETCH_SIDES_RE"] as? [String: String])?["regex"]?.replacingOccurrences(of: "\\/", with: "/"), TimeEstimate.sidesWords.pattern)
    }
}
