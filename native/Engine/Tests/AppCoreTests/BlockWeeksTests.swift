import XCTest
import Engine
@testable import AppCore

final class BlockWeeksTests: XCTestCase {
    func testTheBlockAsCards() {
        let b = BlockPage(day: BuildMoreTests.day, records: BuildMoreTests.records, content: BuildMoreTests.content)
        XCTAssertEqual(b.name, "Strength")
        XCTAssertEqual(b.line, "Week 3 of 5. Main lifts heavy at 3\u{2013}6 reps; accessories stay 8\u{2013}12.")
        XCTAssertEqual(b.cards.count, 5)
        XCTAssertEqual(b.cards.flatMap(\.marks), b.ring.marks)
        XCTAssertEqual(b.cards.map(\.title), ["Week 1", "Week 2", "Week 3", "Week 4", "Week 5, easy"])
        XCTAssertEqual(b.cards.map(\.sub), ["All 3 done", "All 2 done", "1 of 4 done", "4 sessions", "About 4 sessions"])
        XCTAssertEqual(b.cards.map(\.now), [false, false, true, false, false])
        XCTAssertEqual(b.cards[2].count, "1 of 4")
    }

    func open(_ start: String, _ w: Int, next: Bool = false) -> BlockPage.WeekOpen {
        BlockPage.WeekOpen(day: BuildMoreTests.day, records: BuildMoreTests.records, content: BuildMoreTests.content, start: start, week: w, easy: false, next: next)
    }

    func testAWeekOpened() {
        let now = open("2026-06-15", 3, next: true)
        XCTAssertEqual(now.rows.map(\.day), ["Mon", "Wed", "Fri", "Sat"])
        XCTAssertEqual(now.rows.map(\.end), [.done, .next, .ahead, .ahead])
        XCTAssertEqual(now.rows[1].name, "Full body, today"); XCTAssertEqual(now.rows[1].right, "Next")
        XCTAssertNotNil(now.rows[0].timestamp); XCTAssertNil(now.rows[1].timestamp)
        XCTAssertTrue(now.rows[2].right.hasSuffix("km"), now.rows[2].right)
        XCTAssertEqual(now.foot, "")
        // The score the week's sheet had, on the session it belongs to.
        let first = open("2026-06-01", 1)
        XCTAssertEqual(first.rows.map(\.day), ["Thu", "Sat", "Sun"])
        XCTAssertEqual(first.rows.map(\.right), ["", "", "Score 41"])
        XCTAssertEqual(first.foot, "Average score 41 from 1 session.")
        let later = open("2026-06-29", 5)
        XCTAssertTrue(later.rows.isEmpty); XCTAssertTrue(later.foot.hasPrefix("Not planned yet."))
    }

    func testAMissedSession() {
        let b = PlanTabTests.bag(["weekplan:2026-06-16:am": #"{"type":"run","details":{}}"#, "training:2026-06-16:1": #"{"date":"2026-06-16","type":"strength","timestamp":1,"exercises":[]}"#])
        let w = BlockPage.WeekOpen(day: BuildMoreTests.day, records: b, content: BuildMoreTests.content, start: "2026-06-15", week: 1, easy: false, next: false)
        XCTAssertEqual(w.rows.map(\.end), [.done, .missed]); XCTAssertEqual(w.rows.map(\.day), ["Tue", ""])
        XCTAssertEqual(w.rows[1].right, "Missed"); XCTAssertEqual(w.foot, "0 of 1 planned done.")
    }

    func testFuelsAverage() {
        let s = RecoverFuelTests.records
        let f = FuelScreen(day: BuildMoreTests.day, records: s, content: BuildMoreTests.content)
        XCTAssertEqual(f.weekAverage == nil, !f.weekBars[0].values.contains { $0 > 0 })
        if let a = f.weekAverage { XCTAssertTrue(a.hasPrefix("About ") && a.hasSuffix("."), a) }
    }
}
