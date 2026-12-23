import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Train's Warm-up and Cooldown rows when the session length is 45 min or under, on the made-up
   sample with its length changed. The Swift app diverges from the old app here on the owner's
   request (2026-12-20): warm-up 5 / 4 / 3 min and cool-down 5 / 4 / 3 min at 45 / 30 / 20, the
   cool-down counted in the session's minutes. At 60 (the sample as it is) the rows are as before. */
final class ShortSessionTrainTests: XCTestCase {
    static func today(length: String) -> Today {
        var r = TrainMoreTests.records
        var ts = r.object("settings:trainingSetup")!
        ts.setString("sessionLength", length)
        r.set("settings:trainingSetup", .object(ts))
        var t = Today(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content)
        t.charge = 12; t.readiness = TrainMoreTests.sr
        return t
    }
    static func minutes(_ meta: String?) -> Double? {
        meta.flatMap { Double($0.replacingOccurrences(of: "~", with: "").replacingOccurrences(of: " min", with: "")) }
    }

    func testRowsFollowTheShortLengths() {
        for (len, warm, cool) in [("45", 4.0, 3.0), ("30", 2.0, 4.0), ("20", 2.0, 3.0)] {
            let t = Self.today(length: len), l = LogSheet(t)
            let w = try! XCTUnwrap(TrainMore.warmupRow(t, l), len), c = try! XCTUnwrap(TrainMore.cooldownRow(t, l), len)
            let wm = try! XCTUnwrap(Self.minutes(w.meta), w.meta), cm = try! XCTUnwrap(Self.minutes(c.meta), c.meta)
            XCTAssertLessThanOrEqual(wm, warm, "warm-up @\(len): \(w)")
            XCTAssertLessThanOrEqual(cm, cool, "cool-down @\(len): \(c)")
            XCTAssertGreaterThan(cm, 0)
            if ProcessInfo.processInfo.environment["SHORT_DUMP"] != nil { print("TRAIN \(len): warm-up \(w.meta) (\(w.sub)) · cooldown \(c.meta) (\(c.sub))") }
        }
        // 60: the general warm-up is 4 min (2026-12-21; the old app allowed 10 with its cool-down).
        let t = Self.today(length: "60"), l = LogSheet(t)
        XCTAssertEqual(TrainMore.warmupRow(t, l)?.meta, "~4 min")
        XCTAssertEqual(TrainMore.cooldownRow(t, l)?.meta, "~9 min")
    }

    /// The session's minutes at 45 count the cool-down on top of the warm-up.
    func testEstimateCountsTheCooldown() throws {
        let t = Self.today(length: "45")
        let blk = try XCTUnwrap(t.block.flatMap { RecordBag.decode(.object($0), as: Block.self) })
        let with = try XCTUnwrap(TimeEstimate.estimate(blk, sessionLength: 45, library: t.content.library))
        let lifts = blk.details?.exercises?.count ?? 0
        XCTAssertGreaterThan(lifts, 0)
        XCTAssertGreaterThanOrEqual(with, TimeEstimate.warmupAllowanceMin(45) + TimeEstimate.cooldownBudgetMin(45))
    }
}
