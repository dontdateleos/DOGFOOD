import XCTest
import Engine
import StoreCore
@testable import AppCore

/// "Just stay fit": a goal with no target still plans a week and shows on Plan.
final class StayFitGoalTests: XCTestCase {
    func testItIsOfferedAndNamed() {
        XCTAssertTrue(Goals.types.contains { $0.key == "general_fitness" && $0.label == "Just stay fit" })
        XCTAssertEqual(Goals.short("general_fitness"), "Stay fit")
    }

    func testAWeekIsPlannedForIt() {
        var b = PlanGroupTests.bag(["goals:2026-06-01": #"{"date":"2026-06-01","list":[{"type":"general_fitness","role":"main"}],"skillGoals":[]}"#,
                                    "settings:trainingSetup": #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#])
        var s = ProgramSetup(day: PlanGroupTests.day, records: b, content: PlanGroupTests.content)
        s.weeks = 1
        let g = s.generate(day: PlanGroupTests.day, records: b, content: PlanGroupTests.content)
        XCTAssertFalse(g.failed, g.message)
        PlanGroupTests.apply(g.writes, &b)
        XCTAssertFalse(b.keys(prefix: "weekplan:").isEmpty)
        let board = BuildScreen(day: PlanGroupTests.day, records: b, content: PlanGroupTests.content).board
        XCTAssertEqual(board.goals.first?.title, "Stay fit")
        XCTAssertEqual(b.object("goals:2026-06-01")?.objects("list")?.map { $0.string("type") ?? "" }, ["general_fitness"], "the goal is kept as it was saved")
        XCTAssertTrue(b.keys(prefix: "weekplan:").contains { b.object($0)?.string("type") == "strength" }, "it lifts")
    }
}
