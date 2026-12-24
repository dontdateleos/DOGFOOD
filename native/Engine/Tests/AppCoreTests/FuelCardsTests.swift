import XCTest
import StoreCore
import Engine
@testable import AppCore

/// Fuel's one page: the three cards, a card opened, the glasses, the tips and the week's sentence (made-up data).
final class FuelCardsTests: XCTestCase {
    private func screen(_ edit: (inout RecordBag) -> Void = { _ in }) -> FuelScreen {
        var r = RecoverFuelTests.records
        edit(&r)
        return FuelScreen(day: RecoverFuelTests.day, records: r, content: RecoverFuelTests.content)
    }
    private func meal(_ cal: Double, _ p: Double) -> JSONValue {
        .object(JSONObject([("n", .string("Meal")), ("cal", .number(cal)), ("p", .number(p))]))
    }
    private func dayRec(_ meals: [JSONValue], water: Double = 0) -> JSONValue {
        .object(JSONObject([("meals", .array(meals)), ("water", .number(water))]))
    }

    func testThreeCardsSayWhatTheBarsDid() {
        let f = screen()
        XCTAssertEqual(f.cards.map(\.key), ["protein", "carbs", "water"])
        XCTAssertEqual(f.cards[0].figure, f.protein)
        XCTAssertEqual(f.cards[0].fraction, f.proteinFraction)
        XCTAssertTrue(f.cards[2].of.hasSuffix(" L"))
        for c in f.cards { XCTAssertTrue(c.fraction >= 0 && c.fraction <= 1); XCTAssertTrue(c.of.hasPrefix("of ")) }
    }

    func testOpenedCardSaysWhatIsLeft() {
        let today = RecoverFuelTests.day.today
        let f = screen { $0.set("fuel:\(today)", self.dayRec([self.meal(400, 22)], water: 500)) }
        let left = f.targets.protein - 22
        XCTAssertEqual(f.open("protein").headline, "\(groupedNumber(left)) g to go")
        XCTAssertEqual(f.open("protein").line, "You\u{2019}ve had 22 g so far.")
        XCTAssertEqual(f.open("carbs").line, "No carbs logged yet.")
        XCTAssertTrue(f.open("water").headline.hasSuffix(" L to go"))
        let full = screen { $0.set("fuel:\(today)", self.dayRec([self.meal(400, 900)], water: 9000)) }
        XCTAssertEqual(full.open("protein").headline, "Target met")
        XCTAssertEqual(full.open("water").headline, "Target met")
    }

    func testGlassesFillAQuarterLitreAtATime() {
        let today = RecoverFuelTests.day.today
        let f = screen { $0.set("fuel:\(today)", self.dayRec([], water: 800)) }
        XCTAssertEqual(f.glasses.full, 3)
        XCTAssertEqual(f.glasses.part, 0.2, accuracy: 0.001)
        XCTAssertEqual(f.glasses.count % 5, 0)
        XCTAssertTrue(f.glasses.count >= 5 && f.glasses.count <= 15)
        let lots = screen { $0.set("fuel:\(today)", self.dayRec([], water: 20000)) }
        XCTAssertEqual(lots.glasses.full, lots.glasses.count)
        XCTAssertEqual(lots.glasses.part, 0)
    }

    func testPicksAreYourOwnMealsRichestFirst() {
        let usual = [MealSheet.Meal(n: "Toast", cal: 200, p: 6, c: 30), MealSheet.Meal(n: "Chicken & rice", cal: 610, p: 45, c: 60),
                     MealSheet.Meal(n: "Yoghurt", cal: 150, p: 20), MealSheet.Meal(n: "Coffee", cal: 5)]
        XCTAssertEqual(FuelScreen.picks("protein", usual: usual).map(\.meal.n), ["Chicken & rice", "Yoghurt"])
        XCTAssertEqual(FuelScreen.picks("protein", usual: usual).first?.grams, "45 g")
        XCTAssertEqual(FuelScreen.picks("carbs", usual: usual).map(\.meal.n), ["Chicken & rice", "Toast"])
        XCTAssertEqual(FuelScreen.picks("protein", usual: []).count, 2)
        XCTAssertTrue(FuelScreen.picks("carbs", usual: []).isEmpty)
    }

    func testTipsSplitBeforeFromAfter() {
        let f = screen()
        for t in f.tips { XCTAssertFalse(t.label.isEmpty); XCTAssertTrue(t.text.hasSuffix("."), t.text); XCTAssertFalse(t.text.contains("..")) }
        if let n = f.nudge, n.p.contains(" before, ") {
            XCTAssertEqual(f.tips.count, 2)
            XCTAssertEqual(f.tips[1].label, "After")
            XCTAssertTrue(f.tips[0].text.hasSuffix(" before."))
        }
    }

    func testWeekSentence() {
        let today = RecoverFuelTests.day.today
        func week(_ p: [Double?], cal: Double? = nil) -> FuelScreen {
            screen { r in
                for k in r.keys where k.hasPrefix("fuel:") { r.set(k, nil) }
                let t = FuelScreen(day: RecoverFuelTests.day, records: r, content: RecoverFuelTests.content).targets
                for (i, v) in p.enumerated() {
                    guard let v else { continue }
                    r.set("fuel:\(Day.shift(today, i - 6))", self.dayRec([self.meal(cal ?? t.cal, v * t.protein)]))
                }
            }
        }
        XCTAssertEqual(week([nil, nil, nil, nil, nil, nil, nil]).weekSay.title, "Nothing logged yet")
        XCTAssertEqual(week([nil, nil, nil, nil, 1, 1, nil]).weekSay.title, "A few more days")
        // Today is still filling: a short today never counts.
        XCTAssertEqual(week([1, 1, 1, 1, 1, 1, 0.1]).weekSay.title, "On target")
        let short = week([0.5, 0.5, 0.5, 0.5, 1, 1, nil]).weekSay
        XCTAssertEqual(short.title, "Protein is running short")
        XCTAssertEqual(short.measure, "protein")
        XCTAssertTrue(short.line.contains("on 4 of the last 6 days logged"), short.line)
        XCTAssertEqual(week([1, 1, 1, 1, 1, 1, nil], cal: 9000).weekSay.title, "Eating over target")
        XCTAssertEqual(week([1, 1, 1, 1, 1, 1, nil], cal: 300).weekSay.title, "Eating under target")
        // The weekend alone, whichever days of the seven it falls on.
        let wk = (0..<6).map { Day.weekdayMon0(Day.shift(today, $0 - 6)) >= 5 ? 0.5 : 1.0 }
        if wk.filter({ $0 < 1 }).count == 2 {
            let s = week(wk + [nil]).weekSay
            XCTAssertEqual(s.title, "Protein slips at the weekend")
            XCTAssertTrue(s.line.contains("Saturday and Sunday"), s.line)
        }
        XCTAssertTrue(week([1, 1, 1, 1, 1, 1, nil]).weekHero(hydration: false).line.hasPrefix("Close to target on 6 of the last 6"))
    }
}
