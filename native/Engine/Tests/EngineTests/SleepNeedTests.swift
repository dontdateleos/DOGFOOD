import XCTest
@testable import Engine

/// Made-up nights only.
final class SleepNeedTests: XCTestCase {
    let today = "2026-06-28"
    func nights(_ f: (Int) -> Double?, count: Int = 42) -> [String: Double] {
        var o: [String: Double] = [:]
        for i in 0..<count { if let h = f(i) { o[Day.shift(today, -i)] = h } }
        return o
    }
    // A small repeatable wobble, symmetric about 0.
    func wob(_ i: Int) -> Double { [0.0, 0.2, -0.2, 0.4, -0.4, 0.1, -0.1][i % 7] }
    // Runs of three nights, long then short.
    func runs(_ i: Int) -> Double { (i / 3) % 2 == 0 ? 0.6 : -0.6 }

    func testTooFewNightsGivesNothing() {
        XCTAssertNil(SleepNeed.estimate(nights: nights({ 7.5 + self.wob($0) }, count: 20), body: [:], outcomes: []))
    }

    func testSteadySleeperNeedsWhatTheySleep() {
        let e = SleepNeed.estimate(nights: nights { 7.5 + self.wob($0) }, body: [:], outcomes: [])!
        XCTAssertEqual(e.target, 7.5)
        XCTAssertEqual(e.catchUp, 0)
    }

    func testShortWeekLongWeekendLeansUp() {
        // 6.5 h on five nights, 9 h on two: held short, catching up.
        let e = SleepNeed.estimate(nights: nights { $0 % 7 < 2 ? 9 : 6.5 }, body: [:], outcomes: [])!
        XCTAssertGreaterThan(e.catchUp, 0.3)
        XCTAssertEqual(e.target, 7.5)
    }

    func testOddShortNightDoesNotLowerOrRaise() {
        let e = SleepNeed.estimate(nights: nights { $0 % 7 == 3 ? 5.5 : 8 }, body: [:], outcomes: [])!
        XCTAssertEqual(e.catchUp, 0)
        XCTAssertEqual(e.target, 8.0)
    }

    func testShortSleeperHeldAtSevenWithoutConfirmation() {
        // 6.25 h, hardly varying, nothing to test against: doubted.
        let e = SleepNeed.estimate(nights: nights { 6.25 + self.wob($0) * 0.3 }, body: [:], outcomes: [])!
        XCTAssertFalse(e.confirmed)
        XCTAssertEqual(e.target, 7.0)
    }

    func testShortSleeperConfirmedWhenBodyShowsNoGain() {
        // Varies by over an hour, and the body reads the same after short and long stretches.
        let n = nights { 6.5 + self.runs($0) }
        var body: [String: Double] = [:]
        for i in 0..<40 { body[Day.shift(today, -i)] = [0.3, -0.3, 0.1, -0.1, 0.0][i % 5] }
        let e = SleepNeed.estimate(nights: n, body: body, outcomes: [])!
        XCTAssertEqual(e.body, false)
        XCTAssertTrue(e.confirmed)
        XCTAssertEqual(e.target, 6.5)
    }

    func testBodyStillGainingAddsAQuarterHour() {
        let n = nights { 7.25 + self.runs($0) }
        var body: [String: Double] = [:]
        for i in 0..<40 {
            let d = Day.shift(today, -i)
            let v = (0..<3).compactMap { n[Day.shift(d, -$0)] }
            body[d] = (v.reduce(0, +) / Double(v.count) - 7.25) * 2
        }
        let e = SleepNeed.estimate(nights: n, body: body, outcomes: [])!
        XCTAssertEqual(e.body, true)
        XCTAssertEqual(e.target, 7.5)
    }

    func testNeverOutsideSixToTen() {
        var body: [String: Double] = [:]
        for i in 0..<40 { body[Day.shift(today, -i)] = [0.3, -0.3, 0.1, -0.1, 0.0][i % 5] }
        XCTAssertEqual(SleepNeed.estimate(nights: nights { 5 + self.runs($0) }, body: body, outcomes: [])!.target, 6.0)
        XCTAssertEqual(SleepNeed.estimate(nights: nights { 11 + self.wob($0) }, body: [:], outcomes: [])!.target, 10.0)
    }

    func testWeeklyQuarterHourSteps() {
        let e = SleepNeed.estimate(nights: nights { 7.0 + self.wob($0) }, body: [:], outcomes: [])!
        // The first look takes the target.
        XCTAssertEqual(SleepNeed.next(today: today, stored: nil, estimate: e), .init(h: 7.0, at: today, state: "learning"))
        // Within the week: nothing.
        XCTAssertNil(SleepNeed.next(today: today, stored: .init(h: 8, at: Day.shift(today, -6), state: "learning"), estimate: e))
        // After it: a quarter hour toward the target.
        XCTAssertEqual(SleepNeed.next(today: today, stored: .init(h: 8, at: Day.shift(today, -7), state: "learning"), estimate: e),
                       .init(h: 7.75, at: today, state: "learning"))
        XCTAssertEqual(SleepNeed.next(today: today, stored: .init(h: 7.25, at: Day.shift(today, -7), state: "learning"), estimate: e),
                       .init(h: 7.0, at: today, state: "settled"))
        // Too few nights: what is stored stays.
        XCTAssertNil(SleepNeed.next(today: today, stored: .init(h: 8, at: Day.shift(today, -30), state: "settled"), estimate: nil))
    }

    func testNeedReadBetweenSixAndTen() {
        XCTAssertEqual(Signal.sleepNeed(nil), 8)
        XCTAssertEqual(Signal.sleepNeed(6.5), 6.5)
        XCTAssertEqual(Signal.sleepNeed(5), 6)
        XCTAssertEqual(Signal.sleepNeed(11), 10)
    }
}
