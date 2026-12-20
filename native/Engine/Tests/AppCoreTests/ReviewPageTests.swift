import XCTest
@testable import AppCore
import Engine

/// Week in review against the old app's page on the made-up sample (values read off it).
final class ReviewPageTests: XCTestCase {
    func testTheSampleWeeks() {
        let d = TrainTests.day, r = TrainTests.records, c = RecoverFuelTests.content
        XCTAssertEqual(ReviewPage.dates(today: "2026-06-17").first, "2026-06-08")
        XCTAssertEqual(ReviewPage.dates(today: "2026-06-21").first, "2026-06-15")
        let m = ReviewPage(day: d, records: r, content: c)
        XCTAssertEqual(m.range, "8 Jun to 14 Jun")
        XCTAssertEqual(m.sessions, 2); XCTAssertEqual(m.km, 7.2); XCTAssertEqual(m.tonnes, 0); XCTAssertEqual(m.band, "free")
        XCTAssertEqual(m.headline, "Your own way"); XCTAssertEqual(m.line, "No plan, still moving.")
        XCTAssertEqual(m.tiles.map(\.big), ["2", "0", "7.2"]); XCTAssertEqual(m.noBests, "None this week.")
        XCTAssertEqual(m.next, .init(label: "This week", title: "Strength \u{00B7} Week 3 of 5", sub: "Main lifts heavy at 3\u{2013}6 reps; accessories stay 8\u{2013}12.", planned: 3))
        XCTAssertFalse(m.plansNext)
        let w = ReviewPage(day: d, records: r, content: c, dates: (0..<7).map { Day.shift("2026-06-01", $0) })
        XCTAssertEqual(w.sessions, 3); XCTAssertEqual(w.km, 9.5); XCTAssertEqual(w.tonnes, 6.9)
        XCTAssertEqual(w.bests.map(\.name), ["Back Squat", "Romanian Deadlift", "Bench Press"]); XCTAssertEqual(w.moreBests, 1)
        XCTAssertEqual(w.bests[0], .init(name: "Back Squat", weight: "105 kg \u{00D7} 5", kind: "heaviest"))
        XCTAssertEqual(w.next?.title, "Strength \u{00B7} Week 2 of 5"); XCTAssertEqual(w.next?.sub, "Easy week. Lighter, so you come back stronger.")
        XCTAssertEqual(w.next?.planned, 0)
    }
}

/// History's All workouts and PRs pages on the sample (read off the old app).
final class HistoryPagesTests: XCTestCase {
    func testAllWorkoutsAndPRs() {
        let h = TrackHistory(day: TrainTests.day, records: TrainTests.records, content: RecoverFuelTests.content)
        let m = h.months(today: "2026-06-17")
        XCTAssertEqual(m.first?.label, "Jun"); XCTAssertEqual(m.first?.list.count, 6); XCTAssertEqual(m.dropFirst().first?.list.count, 14)
        XCTAssertEqual(m.first?.list.first?.name, "Lower"); XCTAssertEqual(h.all.count, 24)
        XCTAssertEqual(h.prRows.first?.title, "Overhead Press 43.75 \u{00D7} 8"); XCTAssertEqual(h.prRows.first?.sub, "6 Jun \u{00B7} heaviest")
        XCTAssertEqual(h.prRows.count, 18)
    }
}
