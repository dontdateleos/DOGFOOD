import Foundation
import XCTest
@testable import Engine

/* The planner's fixes from the workout audit (docs/swift/WORKOUT-AUDIT.md, 2026-12-21). The app
   plans by these; the old app's rules stay behind Planner.webRules for the spec's golden plans.
   Made-up setups only. */
final class AuditFixTests: XCTestCase {
    typealias Day = (tag: String, focus: String, deload: Bool, ex: [Plan.V])

    static func weeks(len: Int, goal: String, base: String, n: Int = 6) -> [[Day]] {
        let b = ShortSessionTests.bases.first { $0.0 == base }!.1
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries,
                             stored: ShortSessionTests.stored(len: len, goal: goal, base: b), today: PlanTests.today)
        _ = p.generateMultiWeekProgram(n, "auto")
        var out: [String: [Day]] = [:]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC")
        var cal = Calendar(identifier: .iso8601); cal.timeZone = TimeZone(identifier: "UTC")!
        for k in p.store.keys.sorted() where k.hasPrefix("weekplan:") {
            let blk = p.store[k]!
            guard blk["type"] == "strength", blk["details"]["workoutTag"] != "metcon" else { continue }
            let d = f.date(from: String(k.split(separator: ":")[1]))!
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
            out["\(c.yearForWeekOfYear!)-\(String(format: "%02d", c.weekOfYear!))", default: []].append(
                (blk["details"]["workoutTag"].text, blk["details"]["plannedFocus"].text, blk["details"]["deloadApplied"].truthy, blk["details"]["exercises"].arr))
        }
        return out.keys.sorted().map { out[$0]! }
    }

    static let all: [(Int, String, String)] = [30, 60, 90].flatMap { l in ["strength", "hypertrophy"].flatMap { g in ShortSessionTests.bases.map { (l, g, $0.0) } } }

    /// Every week trains the quads, whatever the history: push/pull/legs is not kept on 3 days.
    func testEveryWeekTrainsLegs() {
        for (l, g, b) in Self.all {
            for (i, w) in Self.weeks(len: l, goal: g, base: b).enumerated() {
                XCTAssertFalse(w.contains { ["push", "pull", "legs"].contains($0.tag) } && w.count < 5, "\(l) \(g) \(b) week \(i + 1)")
                XCTAssertGreaterThan(w.flatMap(\.ex).filter { $0["area"] == "quads_knees" }.reduce(0) { $0 + $1["sets"].n0 }, 0, "\(l) \(g) \(b) week \(i + 1)")
            }
        }
    }

    /// A strength goal has a heavy day every week, in every block.
    func testStrengthGoalKeepsAHeavyDay() {
        for (l, g, b) in Self.all where g == "strength" {
            for (i, w) in Self.weeks(len: l, goal: g, base: b).enumerated() where !w.contains(where: \.deload) {
                XCTAssertTrue(w.contains { $0.focus == "strength" }, "\(l) \(b) week \(i + 1): \(w.map(\.focus))")
            }
        }
    }

    /// The planned pull is not the same row every day, and no day has three lifts for one muscle.
    func testVarietyInADayAndAWeek() {
        for (l, g, b) in Self.all {
            for (i, w) in Self.weeks(len: l, goal: g, base: b).enumerated() {
                let whole = w.filter { $0.tag == "full_body" }
                if whole.count >= 3 && !w.contains(where: \.deload) {
                    XCTAssertLessThan(whole.filter { $0.ex.contains { $0["name"] == "Barbell Row" } }.count, whole.count, "\(l) \(g) \(b) week \(i + 1)")
                }
                for d in w {
                    let most = Dictionary(grouping: d.ex, by: { $0["area"].text }).values.map(\.count).max() ?? 0
                    XCTAssertLessThan(most, 3, "\(l) \(g) \(b) week \(i + 1) \(d.ex.map { $0["name"].text })")
                }
            }
        }
    }

    /// A deload keeps two sets on a lift that had two or more: no rows of single sets.
    func testDeloadKeepsTwoSets() {
        var seen = 0
        for (l, g, b) in Self.all {
            for w in Self.weeks(len: l, goal: g, base: b) {
                for d in w where d.deload {
                    seen += 1
                    XCTAssertLessThanOrEqual(d.ex.filter { $0["sets"].n0 == 1 }.count, 1, "\(l) \(g) \(b) \(d.ex.map { "\($0["name"].text) \($0["sets"].n0)" })")
                }
            }
        }
        XCTAssertGreaterThan(seen, 0)
    }
}
