import XCTest
@testable import AppCore

/// The lifts as cards: which card follows a finished lift, and the set each card's bar logs.
final class LiftCardOrderTests: XCTestCase {
    func testOrder() {
        var s = LogSheet(StackTests.today { r in for k in r.keys where k.hasPrefix("logging:") || k.hasPrefix("logdraft:") { r.set(k, nil) } })
        let n = s.lifts.count
        XCTAssertGreaterThan(n, 2)
        XCTAssertEqual(s.nextSet(lift: 1), 0)
        s.lifts[1].sets[0].done = true
        XCTAssertEqual(s.nextSet(lift: 1), 1)
        for i in s.lifts[1].sets.indices { s.lifts[1].sets[i].done = true }
        XCTAssertNil(s.nextSet(lift: 1))
        XCTAssertEqual(s.liftAfter(1), 2)
        // From the last lift, back to one that was skipped.
        for li in 1..<n { for i in s.lifts[li].sets.indices { s.lifts[li].sets[i].done = true } }
        XCTAssertEqual(s.liftAfter(n - 1), 0)
        // All in: the session's own card.
        for i in s.lifts[0].sets.indices { s.lifts[0].sets[i].done = true }
        XCTAssertEqual(s.liftAfter(0), n)
        XCTAssertNil(s.nextSet(lift: n))
    }
}
