import Foundation
import XCTest
@testable import Engine

/* The planner's fixes from the workout audit (docs/swift/WORKOUT-AUDIT.md, 2026-12-21). The app
   plans by these; the old app's rules stay behind Planner.webRules for the spec's golden plans.
   Made-up setups only. */
final class AuditFixTests: XCTestCase {
    typealias Day = (tag: String, focus: String, deload: Bool, ex: [Plan.V])

    static func weeks(len: Int, goal: String, base: String, n: Int = 6) -> [[Day]] {
        let b = base == "six days" ? ShortSessionTests.sixDays : ShortSessionTests.bases.first { $0.0 == base }!.1
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries,
                             stored: ShortSessionTests.stored(len: len, goal: goal, base: b), today: PlanTests.today)
        _ = p.generateMultiWeekProgram(n, "auto")
        var out: [String: [Day]] = [:]
        lastDates = []
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC")
        var cal = Calendar(identifier: .iso8601); cal.timeZone = TimeZone(identifier: "UTC")!
        for k in p.store.keys.sorted() where k.hasPrefix("weekplan:") {
            let blk = p.store[k]!
            guard blk["type"] == "strength", blk["details"]["workoutTag"] != "metcon" else { continue }
            let d = f.date(from: String(k.split(separator: ":")[1]))!
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
            lastDates.append(String(k.split(separator: ":")[1]))
            out["\(c.yearForWeekOfYear!)-\(String(format: "%02d", c.weekOfYear!))", default: []].append(
                (blk["details"]["workoutTag"].text, blk["details"]["plannedFocus"].text, blk["details"]["deloadApplied"].truthy, blk["details"]["exercises"].arr))
        }
        return out.keys.sorted().map { out[$0]! }
    }

    nonisolated(unsafe) static var lastDates: [String] = []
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

    /// Six lifting days a week (push/pull/legs with upper/lower): still two lifts a muscle a day at
    /// most, and inside the session length.
    func testSixDaysKeepTheCap() {
        for l in [30, 60, 90] {
            for g in ["strength", "hypertrophy"] {
                let w = Self.weeks(len: l, goal: g, base: "six days", n: 2)
                XCTAssertTrue(w.contains { $0.count >= 5 }, "\(l) \(g): \(w.map(\.count)) lifting days")
                for d in w.flatMap({ $0 }) {
                    let most = Dictionary(grouping: d.ex, by: { $0["area"].text }).values.map(\.count).max() ?? 0
                    XCTAssertLessThan(most, 3, "\(l) \(g) \(d.tag) \(d.ex.map { $0["name"].text })")
                }
            }
        }
    }

    /// Back sets keep up with chest and shoulder sets (explosive throws and jumps aside): level
    /// over all the made-up weeks together, and never under three quarters in any one week.
    func testPullKeepsUpWithPush() {
        var push = 0.0, pull = 0.0
        for (l, g, b) in Self.all + [(60, "hypertrophy", "six days")] {
            for (i, w) in Self.weeks(len: l, goal: g, base: b, n: 3).enumerated() where i > 0 && !w.contains(where: \.deload) {
                func sets(_ a: Set<String>) -> Double { w.flatMap(\.ex).filter { a.contains($0["area"].text) && !$0["isPowerLead"].truthy }.reduce(0) { $0 + $1["sets"].n0 } }
                let ps = sets(["chest", "shoulders"]), pl = sets(["thoracic", "rear_delts"])
                push += ps; pull += pl
                XCTAssertGreaterThanOrEqual(pl, ps * 0.75, "\(l) \(g) \(b) week \(i + 1)")
            }
        }
        XCTAssertGreaterThanOrEqual(pull, push * 0.95, "pull \(pull) push \(push)")
    }

    /// Three whole-body days in a full week are never back to back.
    func testWholeBodyDaysAreSpread() {
        _ = Self.weeks(len: 60, goal: "hypertrophy", base: "push/pull/legs", n: 2)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC")
        let second = Self.lastDates.filter { $0 >= "2026-06-22" }.compactMap { f.date(from: $0) }
        XCTAssertEqual(second.count, 3)
        for (a, b) in zip(second, second.dropFirst()) { XCTAssertGreaterThan(b.timeIntervalSince(a), 86400 * 1.5) }
    }

    /// Blocks of three weeks: no deload in the first, a deload to end the second, and so on.
    func testShortBlocksGetADeload() {
        var stored = ShortSessionTests.stored(len: 60, goal: "hypertrophy", base: ShortSessionTests.bases[0].1)
        stored["settings:blockConfig"] = ["length": 3, "anchor": "2026-06-15", "blockIndex": 0, "auto": false]
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: stored, today: PlanTests.today)
        let got = (0..<12).map { w -> Bool in let pos = p.getBlockPosition(p.shift("2026-06-15", w * 7)); return p.isDeloadPosition(pos.weekInBlock, pos) }
        XCTAssertEqual(got.enumerated().filter(\.element).map(\.offset), [5, 11])
        p.webRules = true
        XCTAssertFalse((0..<12).contains { w in let pos = p.getBlockPosition(p.shift("2026-06-15", w * 7)); return p.isDeloadPosition(pos.weekInBlock, pos) })
    }

    /// Drop sets and "grow every muscle" saved on before: the plan is the same as with them off.
    func testCutFlagsAreNotRead() {
        func names(_ extra: [String: Plan.V]) -> [String] {
            var stored = ShortSessionTests.stored(len: 60, goal: "strength", base: ShortSessionTests.bases[0].1)
            var ts = stored["settings:trainingSetup"]!
            for (k, v) in extra { ts[k] = v }
            stored["settings:trainingSetup"] = ts
            let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: stored, today: PlanTests.today)
            _ = p.generateMultiWeekProgram(2, "auto")
            return p.store.keys.filter { $0.hasPrefix("weekplan:") }.sorted().map { k in
                k + p.store[k]!["details"]["exercises"].arr.map { "\($0["name"].text)\($0["dropSet"].truthy ? " drop" : "")" }.joined(separator: ",") }
        }
        XCTAssertEqual(names(["useDropSets": true, "useSupersets": true, "growth": true, "bodyweightMobility": true, "mobilitySlot": "am"]), names([:]))
    }
}
