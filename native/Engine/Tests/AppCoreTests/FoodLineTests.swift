import XCTest
@testable import AppCore
import Engine
import StoreCore

/* A meal typed in a line, what fits, and the deficit moved off big days (made-up data). */
final class FoodLineTests: XCTestCase {
    func bag(_ json: String) -> RecordBag { RecordBag(try! JSONParser.parse(json).object!.members.map { (key: $0.key, value: $0.value) }) }
    func names(_ s: String, own: [MealSheet.Meal] = []) -> [String?] { FoodLine(s, own: own).items.map(\.name) }

    func testReads() {
        XCTAssertEqual(names("2 eggs, toast, 250 g chicken"), ["Egg \u{00D7}2", "Toast", "Chicken breast 250 g"])
        XCTAssertEqual(names("250g chicken breast and 1 cup of rice"), ["Chicken breast 250 g", "Rice 160 g"])
        XCTAssertEqual(names("Eggs x3 + half an avocado\n2 slices of sourdough"), ["Egg \u{00D7}3", "Avocado \u{00D7}0.5", "Sourdough \u{00D7}2"])
        XCTAssertEqual(names("1 tbsp peanut butter, 300ml milk, a large banana"), ["Peanut butter 15 g", "Milk 300 ml", "Banana 153 g"])
        XCTAssertEqual(names("chicken 200g; 1\u{00BD} scoops whey; 1/2 cup oats; 0,5 kg potatoes"), ["Chicken breast 200 g", "Whey shake \u{00D7}1.5", "Oats 45 g", "Potato 500 g"])
        XCTAssertEqual(names("strawberries 100 g, blueberries, 10 almonds and two rice cakes").count, 4)
    }
    func testNeverGuesses() {
        // A word it doesn't know makes it unknown, not the nearest food.
        XCTAssertEqual(names("chicken curry, dragon stew, 200 g, 3"), [nil, nil, nil, nil])
        XCTAssertEqual(names("1 cup sausage"), [nil])                 // not by the cup
        XCTAssertEqual(names("2 3 eggs"), [nil]); XCTAssertEqual(names("0 eggs"), [nil]); XCTAssertEqual(names("9999999 kg rice"), [nil])
        XCTAssertEqual(names("  , ,"), []); XCTAssertNil(FoodLine("dragon stew").meal)
        let r = FoodLine("2 eggs, dragon stew")
        XCTAssertEqual(r.button, "Add 1 of 2 \u{00B7} 147 cal"); XCTAssertEqual(r.items[1].sub, "Not known. Add it below.")
    }
    func testAddsUp() {
        let m = FoodLine("2 eggs, 200 g chicken").meal!
        XCTAssertEqual(m.cal, 477); XCTAssertEqual(m.p, 75); XCTAssertEqual(m.n, "Egg \u{00D7}2, Chicken breast 200 g")
    }
    func testYourOwnMealsWin() {
        let own = [MealSheet.Meal(n: "Chicken curry", cal: 700, p: 45), .init(n: "Toast", cal: 310, p: 9)]
        XCTAssertEqual(FoodLine("chicken curry, toast", own: own).meal?.cal, 1010)
        XCTAssertEqual(FoodLine("2 chicken curries", own: own).meal?.cal, 1400)
    }
    /// The table itself: calories agree with protein, carbs and fat, every name reads as its own food.
    func testTable() {
        for f in FoodLine.foods {
            let kc = 4 * f.p + 4 * f.c + 9 * f.f
            if !["Beer", "Wine", "Chia seeds", "Raisins"].contains(f.name) { XCTAssertEqual(kc, f.kcal, accuracy: max(16, f.kcal * 0.17), f.name) }
            XCTAssertGreaterThan(f.one, 0, f.name)
            for w in f.words { XCTAssertEqual(FoodLine.byName[w]?.name, f.name, "\(w) is on two foods") }
            XCTAssertNotNil(FoodLine(f.name).items.first?.name, f.name)
        }
    }

    func testWhatFits() {
        let usual = [MealSheet.Meal(n: "Curry", cal: 800, p: 45), .init(n: "Oats", cal: 400, p: 15), .init(n: "Steak and rice", cal: 650, p: 55)]
        let f = WhatFits(cal: 700, protein: 55, target: 2400, proteinTarget: 150, usual: usual)
        XCTAssertEqual(f.picks.first?.name, "Steak and rice")
        XCTAssertFalse(f.picks.contains { $0.cal > 735 })
        XCTAssertEqual(Set(f.picks.flatMap { $0.meals.map(\.n) }).count, f.picks.flatMap(\.meals).count)
        XCTAssertTrue(WhatFits(cal: 60, protein: 0, target: 2400, proteinTarget: 150, usual: usual).picks.isEmpty)
    }
    func testWhatFitsShowsLater() {
        let r = bag("{\"bodymetrics:2026-06-10\": {\"weight\": 80}, \"fuel:2026-06-17\": {\"meals\": [{\"n\": \"All\", \"cal\": 1500, \"p\": 80, \"t\": 1}]}}")
        func rows(_ h: Double) -> [String] { FuelScreen(day: FuelPlanTests.day(h), records: r, content: FuelPlanTests.content).rows(hydration: false).map(\.key) }
        XCTAssertFalse(rows(9).contains("fits")); XCTAssertTrue(rows(18).contains("fits"))
    }

    func testBigDaysKeepTheirFood() {
        func week(_ goal: String, _ run: Double) -> [Pillars.Targets] {
            let r = bag("""
            {"bodymetrics:2026-06-10": {"weight": 80, "height": 180}, "settings:birthYear": "1990", "settings:bodyGoal": {"dir": "\(goal)"},
             "weekplan:2026-06-20:am": {"type": "run", "details": {"runType": "long", "distanceKm": \(run)}}}
            """)
            let p = Pillars(day: FuelPlanTests.day(8), records: r, content: FuelPlanTests.content)
            return (0..<7).map { p.targets(Day.shift("2026-06-15", $0)) }
        }
        let w = week("lose", 18), e = w.map(\.eased)
        XCTAssertGreaterThan(e[5], 0); XCTAssertTrue(e.enumerated().allSatisfy { $0.offset == 5 || $0.element <= 0 })
        // The week comes to about the same: only rounding to 50 between them.
        XCTAssertEqual(e.reduce(0, +), 0, accuracy: 150)
        XCTAssertTrue(w.allSatisfy { $0.cal >= $0.floor }); XCTAssertTrue(e.allSatisfy { $0 >= -150 })
        XCTAssertTrue(week("maintain", 18).allSatisfy { $0.eased == 0 }); XCTAssertTrue(week("gain", 18).allSatisfy { $0.eased == 0 })
    }

    /// A food it does not know is asked for its size, logged as a meal of its own, and known the next time.
    func testUnknownFoodTakesASize() {
        let r = FoodLine("2 eggs, mum\u{2019}s stew")
        XCTAssertEqual(r.unknown.map(\.typed), ["mum\u{2019}s stew"])
        let ms = r.meals()
        XCTAssertEqual(ms.count, 2)
        XCTAssertEqual(ms[1].n, "Mum\u{2019}s stew")
        XCTAssertEqual(ms[1].cal, 650)
        XCTAssertEqual(r.meals(sized: ["mum\u{2019}s stew": 950])[1].cal, 950)
        // A food picked from the list joins what was read, as one meal.
        let with = r.meals(parts: [MealSheet.Meal(n: "Flat white", cal: 120, p: 6)])
        XCTAssertEqual(with.count, 2)
        XCTAssertEqual(with[0].cal, 120 + (r.meal?.cal ?? 0))
        XCTAssertEqual(FoodLine("").meals(parts: []).count, 0)
        let again = FoodLine("mum\u{2019}s stew", own: [ms[1]])
        XCTAssertTrue(again.unknown.isEmpty)
        XCTAssertEqual(again.meal?.cal, 650)
    }
}
