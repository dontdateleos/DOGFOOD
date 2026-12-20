import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The fewer-taps changes on the made-up sample (TrainTests' frozen day). */
final class FewerTapsTests: XCTestCase {
    // Item 2: a finished lift's one-line result; the full card only for a new best.
    func testLiftResultLine() throws {
        var l = LogSheet(TrainTests.today)
        for i in l.lifts[0].sets.indices { l.lifts[0].sets[i].done = true }
        let s = try XCTUnwrap(LiftSummary(l, lift: 0))
        XCTAssertTrue(s.line.hasPrefix("\(l.lifts[0].sets.count)\u{00D7}"), s.line)
        XCTAssertTrue(s.line.contains(" vs last") || s.line.hasSuffix(" kg"), s.line)
        // Made-up lift: 3 × 5 at 100 kg after 97.5 kg last time.
        var lift = l.lifts[0]
        lift.sets = [LogSheet.SetRow(reps: 5, weight: 100, done: true), LogSheet.SetRow(reps: 5, weight: 100, done: true), LogSheet.SetRow(reps: 5, weight: 100, done: true)]
        lift.lastWeight = [97.5]; lift.lastReps = [5, 5, 5]
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: false, volumeDelta: 37.5, vsLast: "+38"), "3\u{00D7}5 \u{00B7} +2.5 kg vs last")
        lift.lastWeight = [100]
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: false, volumeDelta: 0, vsLast: "+0"), "3\u{00D7}5 \u{00B7} same as last")
        lift.lastWeight = []; lift.sets[2].reps = 4
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: false, volumeDelta: nil, vsLast: "\u{2013}"), "3 sets \u{00B7} 100 kg")
        lift.sets = [LogSheet.SetRow(reps: 12, weight: nil, done: true), LogSheet.SetRow(reps: 12, weight: nil, done: true)]
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: true, volumeDelta: 4, vsLast: "+4"), "2\u{00D7}12 \u{00B7} +4 reps vs last")
    }

    func testLiftSetBest() {
        let l = LogSheet(TrainTests.today)
        var lift = l.lifts[0]
        let best = LogSheet.bestKg(lift.name, records: TrainTests.records, before: "2026-06-17")
        XCTAssertGreaterThan(best, 0)
        lift.sets = [LogSheet.SetRow(reps: 5, weight: best, done: true)]
        XCTAssertFalse(LogSheet.liftSetBest(lift, records: TrainTests.records, before: "2026-06-17"))
        lift.sets.append(LogSheet.SetRow(reps: 3, weight: best + 2.5, done: false))
        XCTAssertFalse(LogSheet.liftSetBest(lift, records: TrainTests.records, before: "2026-06-17"))
        lift.sets[1].done = true
        XCTAssertTrue(LogSheet.liftSetBest(lift, records: TrainTests.records, before: "2026-06-17"))
    }
}
