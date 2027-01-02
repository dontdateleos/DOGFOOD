import XCTest
import Engine
import StoreCore
@testable import AppCore

final class StampTests: XCTestCase {
    func testEachKindOfSessionHasItsPicture() {
        XCTAssertEqual(Stamp.of(kind: "strength", title: "Full body"), .lift)
        XCTAssertEqual(Stamp.of(kind: "strength", title: "Upper body"), .press)
        XCTAssertEqual(Stamp.of(kind: "strength", title: "Pull"), .press)
        XCTAssertEqual(Stamp.of(kind: "strength", title: "Lower body"), .squat)
        XCTAssertEqual(Stamp.of(kind: "strength", title: "Legs"), .squat)
        XCTAssertEqual(Stamp.of(kind: "run", title: "Easy run"), .run)
        XCTAssertEqual(Stamp.of(kind: "mobility", title: "Mobility"), .flow)
        XCTAssertEqual(Stamp.of(kind: "cardio", title: "Bike", machine: "bike"), .bike)
        XCTAssertEqual(Stamp.of(kind: "cardio", title: "Rower", machine: "rower"), .row)
    }
    func testOneWithNoTruePictureHasNone() {
        for m in ["swim", "stairs", "elliptical", "incline", "other"] { XCTAssertNil(Stamp.of(kind: "cardio", title: "", machine: m), m) }
        XCTAssertNil(Stamp.of(kind: "cardio", title: ""))
    }
    /// A match is stored as mobility: it is not a stretch.
    func testAMatchIsAMatch() throws {
        let b = PlanTabTests.bag(["weekplan:2026-06-20:am": #"{"type":"mobility","details":{"sport":"tennis","title":"Tennis match"}}"#]).object("weekplan:2026-06-20:am")!
        XCTAssertEqual(Stamp.of(b, kind: "mobility", title: "Tennis match"), .match)
    }
}
