import XCTest
@testable import AppCore
import StoreCore

/* Saving a height is not a weigh-in, and leaves room for the scale's own. */
final class BodySaveTests: XCTestCase {
    let d = RecoverFuelTests.day
    func testHeightIsNotAWeighIn() {
        var b = RecordBag()
        b.set("bodymetrics:2026-05-10", .object(JSONObject([("date", .string("2026-05-10")), ("height", .number(178)), ("weight", .number(80))])))
        let w = BodyMetrics.save(height: "180", bodyFat: "", records: b, today: d.today)!
        b.set(w.key, w.value)
        XCTAssertNil(b.object(w.key)?.number("weight")); XCTAssertEqual(b.object(w.key)?.number("height"), 180)
        XCTAssertEqual(Pillars.weighIns(b).points.count, 1)
        // The scale this morning still comes in, beside the height.
        let o = try! JSONParser.parse("{\"date\":\"\(d.today)\",\"weightKg\":82.4}").object!
        for x in HealthMerge.merge(days: [o], records: b, day: d).writes { b.set(x.key, x.value) }
        XCTAssertEqual(b.object(w.key)?.number("weight"), 82.4); XCTAssertEqual(b.object(w.key)?.number("height"), 180)
        // Today's own weight stays through a second save.
        let again = BodyMetrics.save(height: "181", bodyFat: "15", records: b, today: d.today)!
        XCTAssertEqual(again.value?.object?.number("weight"), 82.4)
    }
}
