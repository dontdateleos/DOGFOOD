import XCTest
@testable import AppCore

/* A scanned barcode: the code's own check, what is asked, and what is believed (made-up products). */
final class FoodCodeTests: XCTestCase {
    func read(_ s: String) -> FoodCode.Answer { FoodCode.read(Data(s.utf8)) }
    func product(_ s: String) -> FoodCode.Product? { if case .found(let p) = read("{\"status\":1,\"product\":{\(s)}}") { return p }; return nil }

    func testCodes() {
        XCTAssertEqual(FoodCode.clean("4006381333931"), "4006381333931")
        XCTAssertEqual(FoodCode.clean("036000291452"), "036000291452")
        XCTAssertEqual(FoodCode.clean("96385074"), "96385074")
        XCTAssertEqual(FoodCode.clean("04252614", short: true), "042100005264")
        XCTAssertNil(FoodCode.clean("4006381333932")); XCTAssertNil(FoodCode.clean("00000000")); XCTAssertNil(FoodCode.clean("123"))
        XCTAssertNil(FoodCode.clean("https://a.b/")); XCTAssertNil(FoodCode.clean("")); XCTAssertNil(FoodCode.url("../../x"))
        // Only the number is sent.
        XCTAssertEqual(FoodCode.url("96385074")?.absoluteString.hasPrefix("https://world.openfoodfacts.org/api/v2/product/96385074.json?fields="), true)
    }
    func testReads() throws {
        let p = try XCTUnwrap(product(#""product_name":" Protein Yoghurt ","brands":"Made Up, Other","nutriments":{"energy-kcal_100g":60,"proteins_100g":"10","carbohydrates_100g":4,"fat_100g":0.2},"serving_quantity":"160","serving_size":"160 g","product_quantity":160"#))
        XCTAssertEqual(p.name, "Protein Yoghurt"); XCTAssertEqual(p.unit, "g")
        XCTAssertEqual(p.amounts.map(\.label), ["1 serving \u{00B7} 160 g", "2 servings \u{00B7} 320 g", "100 g"])
        XCTAssertEqual(p.say(160), "96 cal \u{00B7} 16 g protein")
        XCTAssertEqual(p.meal(160), .init(n: "Protein Yoghurt 160 g", cal: 96, p: 16, c: 6, f: 0))
        XCTAssertNil(p.meal(0)); XCTAssertNil(p.meal(9999))
        let d = try XCTUnwrap(product(#""product_name":"Juice","nutriments":{"energy_100g":188},"serving_size":"250 ml","serving_quantity":250,"product_quantity":1000"#))
        XCTAssertEqual(d.unit, "ml"); XCTAssertEqual(d.say(250), "112 cal"); XCTAssertEqual(d.amounts.count, 4)
    }
    /// Anyone can edit the database: what cannot be true is left out.
    func testDoubts() throws {
        let p = try XCTUnwrap(product(#""product_name":"Odd","nutriments":{"energy-kcal_100g":5000,"proteins_100g":-3,"fat_100g":400},"serving_quantity":0,"product_quantity":"lots""#))
        XCTAssertNil(p.cal); XCTAssertNil(p.p); XCTAssertNil(p.f); XCTAssertNil(p.serving); XCTAssertNil(p.pack); XCTAssertNil(p.meal(100))
        XCTAssertEqual(p.say(100), "No calories listed. Add them below.")
        XCTAssertNil(product(#""product_name":"Bar","nutriments":{"energy-kcal_100g":40,"proteins_100g":60}"#)?.p, "more protein than its calories allow")
        XCTAssertEqual(product(#""product_name":"","brands":"Brand","nutriments":{}"#)?.name, "Brand")
        XCTAssertNil(product(#""product_name":"","nutriments":{}"#))
        XCTAssertEqual(product("\"product_name\":\"" + String(repeating: "a", count: 400) + "\",\"nutriments\":{}")?.name.count, 60)
    }
    func testAnswers() {
        XCTAssertEqual(read(#"{"status":0,"status_verbose":"product not found"}"#), .unknown)
        XCTAssertEqual(read("<html>busy</html>"), .unreadable); XCTAssertEqual(read(""), .unreadable); XCTAssertEqual(read("[]"), .unreadable)
    }
}
