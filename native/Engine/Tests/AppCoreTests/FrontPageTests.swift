import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The front page: when it opens, whose body, and what it says. Made-up data. */
final class FrontPageTests: XCTestCase {
    let day = TrainTests.day, content = TrainTests.content
    func bag(_ w: [RecordWrite], _ from: RecordBag = TrainTests.records) -> RecordBag { var b = from; for x in w { b.set(x.key, x.value) }; return b }
    func page(_ r: RecordBag, begun: TodayCard? = nil) -> FrontPage {
        FrontPage(day: day, records: r, recover: RecoverScreen(day: day, records: r, content: content),
                  fuel: Sections.fuelOn(r) ? FuelScreen(day: day, records: r, content: content) : nil,
                  week: TrainWeek(day: day, records: r, content: content), begun: begun)
    }

    func testDue() {
        XCTAssertTrue(FrontPage.due(today: "2026-06-17", seen: nil, on: true, setUp: true))
        XCTAssertTrue(FrontPage.due(today: "2026-06-17", seen: "2026-06-16", on: true, setUp: true))
        XCTAssertFalse(FrontPage.due(today: "2026-06-17", seen: "2026-06-17", on: true, setUp: true), "once a day")
        XCTAssertFalse(FrontPage.due(today: "2026-06-17", seen: nil, on: false, setUp: true))
        XCTAssertFalse(FrontPage.due(today: "2026-06-17", seen: nil, on: true, setUp: false))
    }

    func testBody() {
        XCTAssertNil(FrontPage.body(bag([(FrontPage.bodyKey, nil)])), "asked, not guessed")
        XCTAssertEqual(FrontPage.body(bag([(FrontPage.bodyKey, .string("female"))])), "female")
        XCTAssertEqual(FrontPage.body(bag([(FrontPage.bodyKey, .string("male"))])), "male")
    }

    func testNumbersMatchTheirTabs() throws {
        let r = TrainTests.records, p = page(r)
        let rec = RecoverScreen(day: day, records: r, content: content), week = TrainWeek(day: day, records: r, content: content)
        XCTAssertEqual(p.number(.charge)?.figure, rec.charge.map(JS.str))
        XCTAssertEqual(p.number(.heart)?.figure, rec.rhr.map(JS.str))
        XCTAssertEqual(p.number(.sleep)?.figure, rec.hm(rec.last))
        XCTAssertEqual(p.number(.sessions)?.figure, "\(week.workouts) of \(week.sessionsPlanned)")
        let f = FuelScreen(day: day, records: r, content: content)
        XCTAssertEqual(p.number(.fuel)?.figure, groupedNumber(abs(JS.round(f.targets.cal) - JS.round(f.caloriesEaten))))
        XCTAssertEqual(p.card.title, "Full body"); XCTAssertEqual(p.card.button, "Start"); XCTAssertEqual(p.card.act, .start)
        XCTAssertEqual(p.week.count, 7); XCTAssertEqual(p.week.filter(\.today).map(\.name), ["Wed"])
        XCTAssertLessThanOrEqual(p.title.split(separator: "\n").count, 2)
    }

    func testUnderWay() {
        let b = TodayCard(TrainTests.today), p = page(TrainTests.records, begun: b)
        XCTAssertEqual(p.title, "Under\nway"); XCTAssertEqual(p.card.button, "Resume"); XCTAssertEqual(p.card.line, b.foot)
    }

    func testSectionsOff() {
        let p = page(bag([(Sections.fuelKey, .string("off")), (Sections.recoverKey, .string("off"))]))
        XCTAssertEqual(p.numbers.map(\.part), [.sessions]); XCTAssertEqual(p.title, "Good\nmorning")
    }

    func testRestAndNothingPlanned() {
        let r = TrainTests.records
        let today = ["am", "pm"].map { (key: "weekplan:2026-06-17:\($0)", value: JSONValue?.none) }
        let rest = page(bag(today + r.keys(prefix: "training:2026-06-17").map { ($0, nil) }))
        XCTAssertEqual(rest.card.title, "Rest day"); XCTAssertNil(rest.card.button); XCTAssertTrue(rest.card.line.hasPrefix("Next: ") || rest.card.line.isEmpty)
        let none = page(bag((r.keys(prefix: "weekplan:") + r.keys(prefix: "training:")).map { ($0, nil) }))
        XCTAssertEqual(none.card.title, "Nothing planned"); XCTAssertEqual(none.card.act, .plan); XCTAssertNil(none.number(.sessions))
    }

    func testNothingLoggedLeavesNumbersOut() {
        let p = page(bag(TrainTests.records.keys(prefix: "entry:").map { ($0, nil) }))
        XCTAssertNil(p.number(.sleep)); XCTAssertNil(p.number(.heart)); XCTAssertFalse(p.numbers.contains { $0.figure.contains("\u{2013}") })
    }

    func testRows() {
        XCTAssertEqual(FrontPage.rows("Back off today"), "Back off\ntoday"); XCTAssertEqual(FrontPage.rows("On track"), "On\ntrack"); XCTAssertEqual(FrontPage.rows("Ease into it"), "Ease\ninto it")
    }
}
