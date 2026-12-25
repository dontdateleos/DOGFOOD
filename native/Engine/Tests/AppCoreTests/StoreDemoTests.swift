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
}
