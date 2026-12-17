import Foundation
import XCTest
@testable import Engine

/* Branches of the Today engine that no answer file reaches, checked against what the app's code
   does (logRecDecision, endBlockAtThisWeek, ensureLocalDeloadCheck, blockSummaryHtml). Made-up data. */
final class AdjustmentPortTests: XCTestCase {
    typealias V = Plan.V
    typealias World = ScenarioTests.World

    func testAcceptingAMobilityCardPinsTheArea() {
        let w = World()
        let p = w.planner()
        p.logRecDecision("modify", ["mobilityArea": "hips"], "accepted", sessionType: "strength", id: w.now())
        p.logRecDecision("modify", ["mobilityArea": "ankles"], "accepted", sessionType: "strength", id: w.now())
        p.logRecDecision("modify", ["mobilityArea": "hips"], "accepted", sessionType: "strength", id: w.now())
        p.logRecDecision("modify", ["mobilityArea": "thoracic"], "dismissed", sessionType: "strength", id: w.now())
        XCTAssertEqual(p.store["mobilityPin:\(w.today)"], ["date": .str(w.today), "areas": ["hips", "ankles"]])
    }

    func testAcceptingADeloadSuggestionEndsTheBlockThisWeek() {
        let w = World()
        let monday = Day.weekStart(w.today), anchor = Day.shift(monday, -14)
        w.logStrength(15, "Back Squat", "quads_knees", "hips", "squat", 100, 3, 5)
        w.stored["settings:blockConfig"] = ["length": 6, "anchor": .str(anchor), "blockIndex": 0, "auto": false, "lengths": [], "early": [:]]
        let p = w.planner()
        XCTAssertEqual(p.getBlockPosition(w.today).weekInBlock, 3)
        p.logRecDecision("deload_suggest", [:], "accepted", sessionType: "strength", id: w.now())
        XCTAssertEqual(p.store["weekmeta:\(monday)"], ["deload": true, "pulled": true])
        XCTAssertEqual(p.store["settings:blockConfig"]?["early"], [anchor: 3])
        XCTAssertEqual(p.store["settings:earlyDeloads"], [anchor: ["week": 3, "was": 6, "on": .str(w.today), "manual": true]])
        XCTAssertEqual(p.getBlockPosition(w.today).length, 3)
    }

    func testADeloadSuggestionInWeekOneOnlyMarksTheWeek() {
        let w = World()
        let monday = Day.weekStart(w.today)
        w.logStrength(2, "Back Squat", "quads_knees", "hips", "squat", 100, 3, 5)
        w.stored["settings:blockConfig"] = ["length": 6, "anchor": .str(monday), "blockIndex": 0, "auto": false, "lengths": [], "early": [:]]
        let p = w.planner()
        p.logRecDecision("deload_suggest", [:], "accepted", sessionType: "strength", id: w.now())
        XCTAssertEqual(p.store["weekmeta:\(monday)"], ["deload": true, "manual": true])
        XCTAssertNil(p.store["settings:earlyDeloads"])
    }

    func testALocalisedDeloadCutsOnlyThatLift() {
        let w = World()
        w.stored["settings:localDeloads"] = ["Back Squat": ["start": .str(w.daysAgo(2))], "Bench Press": ["start": .str(w.daysAgo(9))]]
        let block: V = ["type": "strength", "details": ["exercises": [
            ["name": "Back Squat", "exerciseId": "back_squat", "sets": 4],
            ["name": "Bench Press", "exerciseId": "bench_press", "sets": 4],
            ["name": "Lat Pulldown", "exerciseId": "lat_pulldown", "sets": 4]]]]
        XCTAssertEqual(w.planner().displayedSets(block), [2, 4, 4])
    }

    func testAMetconHasNoSetsColumn() {
        let w = World()
        let block: V = ["type": "strength", "details": ["metcon": ["key": "metcon_001"], "exercises": [["name": "Row", "dose": "500 m"]]]]
        XCTAssertEqual(w.planner().displayedSets(block), [])
    }
}
