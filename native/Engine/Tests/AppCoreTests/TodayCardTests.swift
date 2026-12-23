import XCTest
import StoreCore
@testable import AppCore

final class TodayCardTests: XCTestCase {
    private func day(_ type: String) -> Today { Today(day: TrainTests.today.day, records: TrainTests.records, content: TrainTests.today.content, sessionType: type) }

    func testThreeKinds() {
        let c = TodayCard.all([day("strength"), day("run"), day("mobility")])
        XCTAssertEqual(c.map(\.kind), ["strength", "run", "mobility"])
        XCTAssertEqual(c.map(\.word), ["Strength", "Cardio", "Mobility"])
        XCTAssertEqual(c[0].title, "Full body")
        XCTAssertEqual(c[0].status, "In progress")
        XCTAssertEqual(c[0].lines.map(\.name), ["Back Squat", "Medicine Ball Rotational Throw", "Barbell Row", "90/90 External Rotation"])
        XCTAssertTrue(c[0].left.hasSuffix(" min"))
        XCTAssertEqual(c[0].progress, "4 of 13 sets done."); XCTAssertNil(c[1].progress)
        XCTAssertEqual([c[0].setsDone, c[0].setsTotal], [4, 13])
        XCTAssertEqual(c.map(\.action), ["Resume", "Log run", "Log it"])
        XCTAssertEqual(c.map(\.foot), ["4 of 13 sets", "", ""])
        // Nothing planned of the kind: still one tap from starting.
        XCTAssertEqual(c[1].title, "Run"); XCTAssertEqual(c[1].status, "Not planned")
        XCTAssertEqual(c[2].title, "Stretch"); XCTAssertTrue(c[2].lines.isEmpty)
    }
    func testTheOrderStays() {
        let c = TodayCard.all([day("mobility"), day("cardio"), day("strength")])
        XCTAssertEqual(c.map(\.kind), ["strength", "run", "mobility"])
    }
}
