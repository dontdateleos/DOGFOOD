import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Plan's six tiles on the made-up sample (2026-06-17), and the week count on made-up records. */
final class PlanTilesTests: XCTestCase {
    func testSample() {
        let s = BuildScreen(day: PlanBoardTests.day, records: PlanBoardTests.records, content: PlanBoardTests.content)
        let t = PlanTiles(screen: s, records: PlanBoardTests.records).tiles
        print("PLANTILES", t.map { "\($0.label)=\($0.value) | \($0.sub)" })
        XCTAssertEqual(t.map(\.key), PlanTiles.Key.allCases)
        XCTAssertEqual(t[0].value, "Done")          // the sample's squat goal is reached
        XCTAssertTrue(t[0].dark)
        XCTAssertEqual(t[2].value, "W3")
        XCTAssertEqual(t[2].sub, "Strength \u{00B7} of 5")
        XCTAssertEqual(t[3].value, "1")
        XCTAssertEqual(t[3].sub, "Mobility test due")
        XCTAssertFalse(t.contains { $0.value.isEmpty || $0.sub.isEmpty })
        let pt = PlanTiles(screen: s, records: PlanBoardTests.records)
        print("PLANTABS", pt.nextUp as Any, pt.injuries, pt.weights.count)
        XCTAssertEqual(pt.overview.map(\.key), [.goal, .week, .block, .weight])
        XCTAssertEqual(pt.nextUp, "Mobility test due \u{00B7} Deep Squat L3/5")
        XCTAssertEqual(pt.injuries.count, 1)
        XCTAssertTrue(pt.injuries[0].value.hasSuffix("/10"))
    }

    func testEmpty() {
        let day = PlanBoardTests.day
        let s = BuildScreen(day: day, records: RecordBag(), content: PlanBoardTests.content)
        let t = PlanTiles(screen: s, records: RecordBag()).tiles
        XCTAssertEqual(t.map(\.value), ["Set", "0", "W1", "0", "OK", "\u{2014}"])
        XCTAssertEqual(t[5].sub, "Log a weigh-in")
    }

    func testWeek() {
        // 2026-06-17 is a Wednesday: Monday and Tuesday logged, four planned, Thursday's rest not counted.
        let o = { (d: String, ty: String) -> JSONValue in .object(JSONObject([("date", .string(d)), ("type", .string(ty))])) }
        let r = RecordBag([
            ("training:2026-06-15:a", o("2026-06-15", "strength")), ("training:2026-06-16:a", o("2026-06-16", "run")),
            ("training:2026-06-14:a", o("2026-06-14", "run")),
            ("weekplan:2026-06-15:am", o("2026-06-15", "strength")), ("weekplan:2026-06-16:am", o("2026-06-16", "run")),
            ("weekplan:2026-06-18:am", o("2026-06-18", "rest")), ("weekplan:2026-06-19:am", o("2026-06-19", "strength")),
            ("weekplan:2026-06-20:pm", o("2026-06-20", "run"))])
        let w = PlanTiles.week(records: r, today: "2026-06-17")
        XCTAssertEqual(w.done, 2); XCTAssertEqual(w.planned, 4)
    }
}
