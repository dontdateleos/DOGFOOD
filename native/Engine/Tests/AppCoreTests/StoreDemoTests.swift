import XCTest
import Engine
@testable import AppCore

/// The App Store pictures' made-up week reads like an ordinary one.
final class StoreDemoTests: XCTestCase {
    func testAnOrdinaryMorning() {
        let day = TrainTests.day
        var bag = RecoverFuelTests.records
        for w in StoreDemo.writes(records: bag, day: day) { bag.set(w.key, w.value) }
        let s = RecoverScreen(day: day, records: bag, content: RecoverFuelTests.content)
        XCTAssertGreaterThan(s.charge ?? 0, 60)
    }
    /// Its lifts were logged before exercises had ids: "Last time" stands, so nothing may say "First time".
    func testALiftWithALastTimeIsNotAFirstTime() throws {
        let day = TrainTests.day
        var bag = RecoverFuelTests.records
        for w in StoreDemo.writes(records: bag, day: day) { bag.set(w.key, w.value) }
        let t = Today(day: day, records: bag, content: RecoverFuelTests.content)
        let squat = try XCTUnwrap(LogSheet(t).lifts.first { $0.name == "Back Squat" })
        XCTAssertNotNil(squat.lastTimeLine)
        XCTAssertNil(squat.whyNow)
        // One never logged still says so.
        let new = try XCTUnwrap(t.plannedExercises.first { $0.string("name") == "Back Squat" })
        for k in bag.keys where k.hasPrefix("training:") { bag.set(k, nil) }
        XCTAssertEqual(Today(day: day, records: bag, content: RecoverFuelTests.content).suggestion(new, focusKey: nil).pg.why, .first)
    }
}
