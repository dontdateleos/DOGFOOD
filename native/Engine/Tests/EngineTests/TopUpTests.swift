import Foundation
import XCTest
@testable import Engine

/* Build › Program › More against spec/golden-topup.json: Top up (topUpSmallMuscleWork) and
   Rebalance week on hand-made weeks. Each must say what the app said and change exactly the keys
   it changed, to the same values. */
final class TopUpTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let golden: Plan.V = try! Plan.V.parse(data: Data(contentsOf: Spec.root.appendingPathComponent("spec/golden-topup.json")))

    func check(_ name: String) {
        guard let c = Self.golden["cases"].arr.first(where: { $0["name"] == .str(name) }) else { return XCTFail("no case \(name)") }
        var stored: [String: Plan.V] = [:]
        for k in c["stored"].keys { stored[k] = c["stored"][k] }
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: stored, today: PlanTests.today)
        p.webRules = true   // spec/ records the old app
        if c["action"] == "topup" {
            let r = p.topUpSmallMuscleWork()
            let got: Plan.V = ["added": .arr(r.added.map { ["date": .str($0.date), "name": .str($0.name)] }), "missed": .arr(r.missed.map { .str($0) })]
            if let d = PlanTests.firstDiff(got, c["result"], "result") { XCTFail("\(name): \(d)") }
        } else {
            let r = p.rebalanceWeek()
            XCTAssertEqual(r.message, c["toast"].str, name)
        }
        // Every key the app changed, to the same value, and nothing else.
        var changed: [String: Plan.V] = [:]
        for k in Set(stored.keys).union(p.store.keys) where stored[k] != p.store[k] { changed[k] = p.store[k] ?? .null }
        XCTAssertEqual(changed.keys.sorted(), c["writes"].keys.sorted(), name)
        for k in c["writes"].keys {
            if let d = PlanTests.firstDiff(changed[k] ?? .undef, c["writes"][k], k) { XCTFail("\(name): \(d)") }
        }
    }

    func testStrengthNoArmWork() { check("strength, no arm work") }
    func testPriorityMuscles() { check("priority muscles, 45 minutes") }
    func testDeloadTodayLogged() { check("deload, today logged") }
    func testNothingShort() { check("nothing short") }
    func testRebalanceCrowded() { check("crowded") }
    func testRebalanceTwoADay() { check("two a day") }
    func testRebalanceNoRoom() { check("no room") }
}
