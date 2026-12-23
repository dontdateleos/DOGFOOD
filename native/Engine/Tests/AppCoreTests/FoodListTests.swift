import XCTest
@testable import AppCore

/* Food search for Log a meal (FoodList), on a made-up list. */
final class FoodListTests: XCTestCase {
    static let list = FoodList(foods: [
        Food(id: 1, name: "Oats, rolled", kcal: 380, p: 13.5, c: 68.7, f: 5.9, serves: [.init(name: "\u{00BD} cup", g: 40), .init(name: "1 cup", g: 80)]),
        Food(id: 2, name: "Oat milk", kcal: 48, p: 0.8, c: 5.1, f: 2.8, serves: [.init(name: "1 cup", g: 250)]),
        Food(id: 3, name: "Porridge, made with oats", kcal: 71, p: 2.5, c: 12, f: 1.5),
        Food(id: 4, name: "Milk, full cream", kcal: 60, p: 3.3, c: 4.6, f: 3.2, serves: [.init(name: "1 cup", g: 249)]),
        Food(id: 5, name: "Egg, whole", kcal: 143, p: 12.6, serves: [.init(name: "1 large", g: 50)]),
        Food(id: 6, name: "Rice, white, cooked", kcal: 130, p: 2.7, c: 28.2, f: 0.3),
    ])

    func testSearchNeedsTwoLettersAndEveryWord() {
        XCTAssertTrue(Self.list.search("").isEmpty)
        XCTAssertTrue(Self.list.search("o").isEmpty)
        XCTAssertTrue(Self.list.search("  ").isEmpty)
        XCTAssertTrue(Self.list.search("zz").isEmpty)
        XCTAssertEqual(Self.list.search("oat mi").map(\.id), [2])
        XCTAssertEqual(Self.list.search("MILK").map(\.id), [4, 2])
        XCTAssertEqual(Self.list.search("rice white").map(\.id), [6])
    }

    func testNamesThatStartWithItLeadThenShorter() {
        // "Oat milk" and "Oats, rolled" start with it (shorter first); Porridge only has it inside.
        XCTAssertEqual(Self.list.search("oat").map(\.id), [2, 1, 3])
        XCTAssertEqual(Self.list.search("oat", limit: 2).map(\.id), [2, 1])
        // A word inside the name is found by its start, not its middle.
        XCTAssertTrue(Self.list.search("ream").isEmpty)
        XCTAssertEqual(Self.list.search("cream").map(\.id), [4])
    }

    func testAnAmountOfAFood() {
        let oats = Self.list.foods[0]
        XCTAssertEqual(oats.options.map(\.name), ["\u{00BD} cup", "1 cup", "100 g"])
        XCTAssertEqual(oats.amount(grams: 40), MealSheet.Meal(n: "Oats, rolled", cal: 152, p: 5, c: 27, f: 2))
        XCTAssertEqual(oats.line, "per \u{00BD} cup \u{00B7} 152 cal \u{00B7} 5 g protein")
        XCTAssertEqual(oats.label(serve: oats.options[1], count: 1), "Oats, rolled, 1 cup")
        // No serves of its own: 100 g. No carbs or fat in the list: none in the meal.
        let egg = Self.list.foods[4]
        XCTAssertEqual(Self.list.foods[5].options.map(\.name), ["100 g"])
        XCTAssertEqual(egg.amount(grams: 150), MealSheet.Meal(n: "Egg, whole", cal: 215, p: 19))
        XCTAssertEqual(egg.label(serve: egg.options[0], count: 3), "Egg, whole, 3 \u{00D7} 1 large")
    }

    func testSeveralFoodsAsOneMeal() {
        let oats = Self.list.foods[0].amount(grams: 40), milk = Self.list.foods[3].amount(grams: 200), egg = Self.list.foods[4].amount(grams: 50)
        XCTAssertNil(FoodList.total([]))
        XCTAssertEqual(FoodList.total([oats]), oats)
        XCTAssertEqual(FoodList.total([oats, milk]), MealSheet.Meal(n: "Oats, Milk", cal: 272, p: 12, c: 36, f: 8))
        // The egg has no carbs or fat in the list: the others' still add up.
        XCTAssertEqual(FoodList.total([oats, milk, egg]), MealSheet.Meal(n: "Oats, Milk + 1 more", cal: 344, p: 18, c: 36, f: 8))
        XCTAssertEqual(FoodList.total([egg, egg]), MealSheet.Meal(n: "Egg, Egg", cal: 144, p: 12))
    }

    func testWhichTypedNamesAreAskedFor() {
        // Not in the list: the name alone, tidied (amounts, numbers and filler words off).
        XCTAssertEqual(FoodWanted.name(for: "Vegemite", list: Self.list), "vegemite")
        XCTAssertEqual(FoodWanted.name(for: "  Tim Tams x2 ", list: Self.list), "tim tams")
        XCTAssertEqual(FoodWanted.name(for: "Chicken parmigiana 350 g", list: Self.list), "chicken parmigiana")
        XCTAssertEqual(FoodWanted.name(for: "Caf\u{00E9} latte", list: Self.list), "cafe latte")
        XCTAssertEqual(FoodWanted.name(for: "Bowl of pho with beef", list: Self.list), "bowl pho beef")
        // Already in the list.
        XCTAssertNil(FoodWanted.name(for: "Oats", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "rice 200 g", list: Self.list))
        // A meal, or somebody's own dish: never.
        XCTAssertNil(FoodWanted.name(for: "Lunch", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "Mum's lasagne", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "Sam\u{2019}s curry", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "my usual", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "leftover pasta", list: Self.list))
        // Too little, too much, or nothing but numbers.
        XCTAssertNil(FoodWanted.name(for: "ab", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "600", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "", list: Self.list))
        XCTAssertNil(FoodWanted.name(for: "one two three four five", list: Self.list))
    }

    func testTheFileFormat() {
        let json = #"{"source":"made up","foods":[{"id":9,"name":"Toast","kcal":250,"p":8.5,"c":48,"f":3,"serves":[{"name":"1 slice","g":30}]},{"id":10,"name":"Tea","kcal":1,"p":0,"c":null,"f":null,"serves":[]}]}"#
        let list = FoodList(json: Data(json.utf8))
        XCTAssertEqual(list.foods.count, 2)
        XCTAssertEqual(list.foods[0].serves, [Food.Serve(name: "1 slice", g: 30)])
        XCTAssertNil(list.foods[1].c)
        XCTAssertTrue(FoodList(json: Data("not json".utf8)).foods.isEmpty)
    }

    func testTheAppsOwnList() throws {
        let l = FoodList(json: try Data(contentsOf: TrainTests.root.appendingPathComponent("native/App/Resources/foods.json")))
        XCTAssertGreaterThanOrEqual(l.foods.count, 3000)
        XCTAssertEqual(Set(l.foods.map(\.id)).count, l.foods.count)
        for f in l.foods { XCTAssertLessThanOrEqual(f.p + (f.c ?? 0) + (f.f ?? 0), 101, f.name) }
        for typed in ["banana", "chicken br", "avo", "flat white", "scotch", "greek yog", "oats", "salmon", "lamb", "coke", "meat pie", "kangaroo", "sushi", "weet bix", "yogurt", "hot chips"] { XCTAssertFalse(l.search(typed).isEmpty, typed) }
        XCTAssertEqual(l.search("banana").first?.name.hasPrefix("Banana"), true)
        XCTAssertEqual(l.search("chicken breast").first?.name, "Chicken breast, cooked")
        XCTAssertEqual(l.search("chicken").first?.name, "Chicken breast, cooked")
        XCTAssertEqual(l.search("flat white").first?.name, "Flat white, latte or cappuccino, full cream")
        XCTAssertEqual(l.search("water").first?.name.hasPrefix("Water,"), true)
        XCTAssertEqual(l.search("coke").first?.name, "Cola")
        XCTAssertEqual(l.search("gin").first?.name, "Spirits")
        XCTAssertEqual(l.search("eggs").first?.name.hasPrefix("Egg,"), true)
        XCTAssertFalse(l.search("almonds").isEmpty)
        // Names from elsewhere, and a word that only starts the same comes after the word itself.
        XCTAssertEqual(l.search("bell pepper").first?.name, "Capsicum")
        XCTAssertEqual(l.search("jelly").first?.name, "Jelly")
        XCTAssertTrue(l.search("ribs").allSatisfy { $0.name.lowercased().contains("rib") })
        XCTAssertFalse(l.search("peas").contains { $0.name.hasPrefix("Peach") })
        XCTAssertFalse(l.search("lemonade").isEmpty)
        XCTAssertFalse(l.search("tater tots").isEmpty)
        XCTAssertFalse(l.search("fish and chips").isEmpty)
        // Carbs are without fibre, as on Australian labels.
        XCTAssertLessThan(try XCTUnwrap(l.search("oats, rolled").first?.c), 62)
    }
}
