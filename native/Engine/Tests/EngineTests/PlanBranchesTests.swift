import Foundation
import XCTest
@testable import Engine

/* Plan generation against spec/golden-planBranches.json: histories that reach the branches the plain
   plan cases never do (injuries, sports, conditioning, splits, races, power blocks...). Each case runs
   generateMultiWeekProgram(call.numWeeks, "auto") and must match the weeks and weekplan blocks. */
final class PlanBranchesTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let golden: Plan.V = try! Plan.V.parse(data: Data(contentsOf: Spec.root.appendingPathComponent("spec/golden-planBranches.json")))

    /// Cases the port does not reach yet: skipped, not failed, so the package stays green.
    static let pending: [String: String] = [:]

    func check(_ name: String) {
        guard let c = Self.golden["cases"].arr.first(where: { $0["name"] == .str(name) }) else { return XCTFail("no case \(name)") }
        if let why = Self.pending[name], ProcessInfo.processInfo.environment["PLAN_BRANCHES_ALL"] == nil {
            print("PlanBranchesTests: skipping '\(name)': \(why)"); return
        }
        let got = PlanTests.run(c, numWeeks: Int(c["call"]["numWeeks"].number))
        if let dir = ProcessInfo.processInfo.environment["PLAN_DUMP"] {
            let out: Plan.V = ["weeks": got.weeks, "plan": got.plan]
            try? out.json.write(toFile: dir + "/" + name.replacingOccurrences(of: "/", with: "_") + ".json", atomically: true, encoding: .utf8)
        }
        if let d = PlanTests.firstDiff(got.weeks, c["weeks"], "weeks") { XCTFail("\(name): \(d)") }
        if let d = PlanTests.firstDiff(got.plan, c["plan"], "plan") { XCTFail("\(name): \(d)") }
    }

    func testKneeAndShoulderInjuries() { check("knee and shoulder injuries") }
    func testTennisInSeason() { check("tennis in season") }
    func testEngineBlock() { check("engine block") }
    func testBenchmarkDue() { check("benchmark due") }
    func testBenchmarkOverdueResultsLogged() { check("benchmark overdue, results logged") }
    func testFinishersOn() { check("finishers on") }
    func testFinisherEasedBeforeAHardDay() { check("finisher eased before a hard day") }
    func testSupersetsAndDropSets() { check("supersets and drop sets") }
    func testUpperLowerHabit() { check("upper/lower habit") }
    func testPushPullLegsHabit() { check("push/pull/legs habit") }
    func testGoalNamesTheSquat() { check("goal names the squat") }
    func testMuscleGoalNamesTheBench() { check("muscle goal names the bench") }
    func testPullUpSkillGoal() { check("pull-up skill goal") }
    func testPriorityMuscles() { check("priority muscles") }
    func testMobilityAssessment() { check("mobility assessment") }
    func testLoggedMobilitySkillWork() { check("logged mobility skill work") }
    func test5KRace() { check("5K race") }
    func testMarathonInTheTaper() { check("marathon in the taper") }
    func testMarathonMonthsAway() { check("marathon months away") }
    func testRunningStartingPoint() { check("running starting point") }
    func testNearFailureNoMornings() { check("near failure, no mornings") }
    func testNearFailureRecoverySliding() { check("near failure, recovery sliding") }
    func testPowerBlock() { check("power block") }
    func testPowerBlockUpperLower() { check("power block, upper/lower") }
    func testLearnedSwaps() { check("learned swaps") }
    func testSixWeeksFromNew() { check("six weeks from new") }

    func testEveryCaseHasATest() {
        XCTAssertEqual(Self.golden["cases"].count, 26)
        for c in Self.golden["cases"].arr { XCTAssertEqual(c["call"]["splitOverride"], "auto") }
    }
}
