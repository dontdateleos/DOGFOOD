import XCTest
import Engine
@testable import AppCore

final class PlanFrontTests: XCTestCase {
    func testTheBlockWeekByWeek() {
        let b = PlanTabTests.planned(weeks: 2)
        let p = BlockPage(day: PlanGroupTests.day, records: b, content: PlanGroupTests.content)
        XCTAssertEqual(p.tiles.count, p.weeks.count)
        XCTAssertEqual(p.tiles.flatMap(\.marks), p.ring.marks, "the weeks hold every session, in order")
        XCTAssertEqual(p.tiles.filter(\.now).count, 1)
        XCTAssertEqual(p.tiles.first { $0.now }?.foot, "Now")
        XCTAssertTrue(p.tilesNote.hasSuffix("sessions"))
        XCTAssertEqual(BlockPage.across(6), 2); XCTAssertEqual(BlockPage.across(7), 3)
    }

    func testSmallCardsAndWhatTheyOpen() {
        let b = PlanTabTests.planned(weeks: 2)
        let s = BuildScreen(day: PlanGroupTests.day, records: b, content: PlanGroupTests.content)
        let t = PlanTiles(screen: s, records: b)
        let small = PlanTiles.smalls(board: s.board, tiles: t)
        XCTAssertEqual(small.map(\.key), ["goal", "skill", "weight"])
        for c in small {
            XCTAssertFalse(c.figure.isEmpty)
            let o = PlanTiles.opened(c.key, board: s.board, tiles: t)
            XCTAssertFalse(o.headline.isEmpty); XCTAssertFalse(o.button.isEmpty)
            XCTAssertFalse(o.lines.contains { $0.hasSuffix("..") })
        }
        XCTAssertEqual(PlanTiles.level("L3/5", " / "), "3 / 5")
        XCTAssertEqual(PlanTiles.goalParts("Back Squat 120 kg").figure, "120 kg"); XCTAssertEqual(PlanTiles.goalParts("Back Squat 120 kg").of, "Back Squat")
        XCTAssertNil(PlanTiles.goalParts("Muscle").of); XCTAssertEqual(PlanTiles.goalParts("10 km in 60:00").figure, "10 km in 60:00")
        XCTAssertEqual(PlanTiles.level("Not started", " of "), "Not started")
    }
}
