import XCTest
import StoreCore
import Engine
@testable import AppCore

/* Train's days: their short names, the line over them, trading two and taking a session out (made-up sample). */
final class TrainDaysTests: XCTestCase {
    static let day = RecoverFuelTests.day, records = RecoverFuelTests.records, content = RecoverFuelTests.content
    private func week(_ r: RecordBag) -> TrainWeek { TrainWeek(day: Self.day, records: r, content: Self.content) }
    private func after(_ o: ProgramMore.Outcome, _ r: RecordBag) -> RecordBag { var b = r; for w in o.writes { b.set(w.key, w.value) }; return b }

    func testShortNamesAndTheLine() {
        let w = week(Self.records)
        XCTAssertEqual(w.cards.map(\.short), ["Lower", "Full", "Run", "Tennis"])
        XCTAssertEqual(w.say(today: Self.day.today, off: false), "1 of 4 done this week. Full body today.")
        XCTAssertEqual(week(RecordBag([])).say(today: Self.day.today, off: false), "Nothing planned this week.")
    }

    func testSwapDays() {
        // Friday's run: today, Thursday, Saturday and Sunday; never a day gone.
        let fri = TrainMore.swapDays("2026-06-19", day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(fri, ["2026-06-17", "2026-06-18", "2026-06-20", "2026-06-21"])
        // Thursday is empty: Sunday, empty too, has nothing to give.
        let thu = TrainMore.swapDays("2026-06-18", day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(thu, ["2026-06-17", "2026-06-19", "2026-06-20"])
        let o = TrainMore.moveDay("2026-06-19", to: "2026-06-20", day: Self.day, records: Self.records, content: Self.content)
        XCTAssertFalse(o.isError)
        let w = week(after(o, Self.records))
        XCTAssertEqual(w.sessions(on: "2026-06-19").map(\.short), ["Tennis"])
        XCTAssertEqual(w.sessions(on: "2026-06-20").map(\.short), ["Run"])
    }

    func testRemoveASessionAndUndo() throws {
        let c = try XCTUnwrap(week(Self.records).sessions(on: "2026-06-19").first)
        let o = try XCTUnwrap(TrainMore.removeSession(c.date, slot: try XCTUnwrap(c.slot), day: Self.day, records: Self.records))
        XCTAssertEqual(o.message, "Easy run removed from Friday")
        var r = after(o, Self.records)
        XCTAssertTrue(week(r).sessions(on: "2026-06-19").isEmpty)
        XCTAssertEqual(week(r).cards.count, 3)
        for w in LogSheet.restoreWeek(o.undo, records: r) { r.set(w.key, w.value) }
        XCTAssertEqual(week(r).cards, week(Self.records).cards)
        XCTAssertNil(TrainMore.removeSession("2026-06-15", slot: "am", day: Self.day, records: Self.records), "a day gone stays")
    }
}
