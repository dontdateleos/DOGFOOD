import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Train's first screen: whose body, and what it says. Made-up data. */
final class FrontPageTests: XCTestCase {
    let day = TrainTests.day, content = TrainTests.content
    func bag(_ w: [RecordWrite], _ from: RecordBag = TrainTests.records) -> RecordBag { var b = from; for x in w { b.set(x.key, x.value) }; return b }
    func page(_ r: RecordBag, begun: TodayCard? = nil) -> FrontPage {
        FrontPage(day: day, records: r, recover: RecoverScreen(day: day, records: r, content: content),
                  fuel: Sections.fuelOn(r) ? FuelScreen(day: day, records: r, content: content) : nil,
                  week: TrainWeek(day: day, records: r, content: content), begun: begun)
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
        XCTAssertLessThanOrEqual(p.title.split(separator: "\n").count, 2)
    }

    func testTheRowUnderTheFigure() {
        let r = TrainTests.records, p = page(r), f = FuelScreen(day: day, records: r, content: content)
        XCTAssertEqual(p.row(FrontPage.beside).map(\.part), FrontPage.beside); XCTAssertEqual(p.row(FrontPage.under).map(\.part), FrontPage.under)
        for k in ["protein", "water"] {
            let c = f.cards.first { $0.key == k }!, n = p.number(k == "water" ? .water : .protein)!
            XCTAssertTrue(n.figure.hasPrefix(c.figure == "\u{2013}" ? "0" : c.figure)); XCTAssertEqual(n.spoken, c.spoken); XCTAssertEqual(n.standing, f.standing(k))
        }
        XCTAssertNil(p.number(.weight)?.standing, "a weight is never judged")
        // An old weigh-in says when; with none there is nothing to show.
        let none = bag(r.keys(prefix: "bodymetrics:").map { ($0, nil) })
        XCTAssertNil(page(none).number(.weight))
        let old = page(bag([(key: "bodymetrics:2026-05-01", value: .object(JSONObject([("date", .string("2026-05-01")), ("weight", .number(70))])))], none)).number(.weight)
        XCTAssertEqual(old?.figure, "70.0 kg"); XCTAssertNotEqual(old?.label, "weight")
    }

    func testUnderWay() {
        let b = TodayCard(TrainTests.today), p = page(TrainTests.records, begun: b)
        XCTAssertEqual(p.title, "Under\nway")
    }

    func testSectionsOff() {
        let p = page(bag([(Sections.fuelKey, .string("off")), (Sections.recoverKey, .string("off"))]))
        XCTAssertEqual(p.numbers.map(\.part), [.sessions, .weight]); XCTAssertEqual(p.title, "Good\nmorning")
    }

    func testRestAndNothingPlanned() {
        let r = TrainTests.records
        let today = ["am", "pm"].map { (key: "weekplan:2026-06-17:\($0)", value: JSONValue?.none) }
        let rest = page(bag(today + r.keys(prefix: "training:2026-06-17").map { ($0, nil) }))
        XCTAssertEqual(rest.title, "Rest day")
        let none = page(bag((r.keys(prefix: "weekplan:") + r.keys(prefix: "training:")).map { ($0, nil) }))
        XCTAssertNil(none.number(.sessions))
    }

    func testNothingLoggedLeavesNumbersOut() {
        let p = page(bag(TrainTests.records.keys(prefix: "entry:").map { ($0, nil) }))
        XCTAssertNil(p.number(.sleep)); XCTAssertNil(p.number(.heart)); XCTAssertFalse(p.numbers.contains { $0.figure.contains("\u{2013}") })
    }

    func testRows() {
        XCTAssertEqual(FrontPage.rows("Back off today"), "Back off\ntoday"); XCTAssertEqual(FrontPage.rows("On track"), "On\ntrack"); XCTAssertEqual(FrontPage.rows("Ease into it"), "Ease\ninto it")
    }

    // MARK: how a number is going

    func testChargeStandsAsItsBandSays() {
        for v in stride(from: 0.0, through: 100, by: 1) {
            let k = Band.of(v, early: false, target: false)!.k, s = Standing.charge(v)!
            XCTAssertEqual(s.level, ["strong", "good"].contains(k) ? .good : k == "low" ? .poor : .fair, "\(v)")
            XCTAssertFalse(s.word.isEmpty)
        }
        XCTAssertNil(Standing.charge(80, early: true), "still learning your normal"); XCTAssertNil(Standing.charge(nil))
    }
    func testSleepFoodAndHeart() {
        XCTAssertEqual(Standing.sleep(score: nil, hours: 8, need: 8)?.level, .good)
        XCTAssertEqual(Standing.sleep(score: nil, hours: 6, need: 8)?.level, .fair)
        XCTAssertEqual(Standing.sleep(score: 40, hours: 7.5, need: 8)?.level, .poor, "the score leads")
        XCTAssertNil(Standing.sleep(score: nil, hours: 0, need: 8))
        XCTAssertEqual(Standing.food(96)?.word, "On track"); XCTAssertEqual(Standing.food(75)?.level, .fair); XCTAssertEqual(Standing.food(30)?.level, .poor)
        XCTAssertEqual(Standing.food(100, over: true)?.word, "Over"); XCTAssertNil(Standing.food(nil))
        let usual = [Double](repeating: 52, count: 14)
        XCTAssertEqual(Standing.heart(53, before: usual)?.level, .good); XCTAssertEqual(Standing.heart(40, before: usual)?.level, .good, "lower is not worse")
        XCTAssertEqual(Standing.heart(57, before: usual)?.level, .fair); XCTAssertEqual(Standing.heart(62, before: usual)?.level, .poor)
        XCTAssertNil(Standing.heart(62, before: [52, 52]), "too few to know your usual"); XCTAssertNil(Standing.heart(nil, before: usual))
    }
    func testSessionsStand() {
        let r = TrainTests.records, w = TrainWeek(day: day, records: r, content: content)
        let missed = w.cards.filter { $0.state == .missed }.count
        XCTAssertEqual(Standing.sessions(w)?.level, missed == 0 ? .good : missed == 1 ? .fair : .poor)
        for n in page(r).numbers { if let s = n.standing { XCTAssertFalse(s.word.isEmpty, n.label) } }
    }
}
