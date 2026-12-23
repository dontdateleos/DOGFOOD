import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* A coach plan's dates are checked before it is stored, and the app's own tidy-ups (the purge a
   few seconds after opening, Rebalance week, Top up) leave the coach's sessions as they came.
   Made-up plans only. */
final class CoachPlanSafetyTests: XCTestCase {
    static func u(_ n: Int) -> String { String(format: "%08d-1111-4111-8111-111111111111", n) }
    static func plan(start: String?, sched: String? = nil, weekday: String = "Tue", lifts: [String] = ["Box Jump", "Nordic Hamstring Curl", "Bench Press", "Calf Raise"]) -> String {
        let s = start.map { "\"start_date\":\"\($0)\"," } ?? ""
        let d = sched.map { "\"scheduled_date\":\"\($0)\"," } ?? ""
        let ex = lifts.enumerated().map { "{\"id\":\"\(u($0.offset + 10))\",\"name\":\"\($0.element)\",\"sets\":3,\"reps\":{\"min\":5,\"max\":8}}" }.joined(separator: ",")
        return "{\"schema_version\":1,\"id\":\"\(u(1))\",\"updated_at\":\"2026-06-17T00:00:00Z\",\(s)\"title\":\"T\",\"block\":{\"length_weeks\":1,\"weeks\":[{\"week_number\":1,\"sessions\":[{\"id\":\"\(u(2))\",\(d)\"kind\":\"training\",\"name\":\"Upper\",\"tag\":\"upper\",\"weekday\":\"\(weekday)\",\"exercises\":[\(ex)]}]}]}}"
    }

    func testDatesAreCheckedStrictly() {
        for bad in ["2026-06-15T00:00:00Z", "17/06/2026", "", "2026-02-30"] {
            var st = PersonalSync.State()
            XCTAssertNotNil(PersonalSync.check(Self.plan(start: bad), state: &st), bad)
            XCTAssertNil(st.pending, bad)
            var st2 = PersonalSync.State()
            XCTAssertNotNil(PersonalSync.check(Self.plan(start: "2026-06-15", sched: bad), state: &st2), bad)
            XCTAssertNil(st2.pending, bad)
        }
        XCTAssertEqual(PersonalSync.validate(try! JSONParser.parse(Self.plan(start: "2026-06-15T00:00:00Z"))), "start_date is not a date (YYYY-MM-DD)")
        var ok = PersonalSync.State()
        XCTAssertNil(PersonalSync.check(Self.plan(start: "2026-06-15", sched: "2026-06-18"), state: &ok))
        var none = PersonalSync.State()
        XCTAssertNil(PersonalSync.check(Self.plan(start: nil), state: &none))
    }

    static func accepted(start: String, weekday: String) -> (bag: RecordBag, key: String) {
        var st = PersonalSync.State()
        XCTAssertNil(PersonalSync.check(plan(start: start, weekday: weekday), state: &st))
        var bag = OddDataTests.sample
        let a = PersonalSync.accept(st.pendingPlan!, previous: nil, day: OddDataTests.day, records: bag, content: OddDataTests.content)
        for w in a.writes { bag.set(w.key, w.value) }
        let key = bag.keys(prefix: "weekplan:").first { bag.object($0)?.object("details")?.string("planSessionId") == u(2) }!
        return (bag, key)
    }

    func testPurgeLeavesTheCoachsLiftsAlone() {
        let (bag, key) = Self.accepted(start: "2026-06-22", weekday: "Tue")
        XCTAssertEqual(key, "weekplan:2026-06-23:am")
        let w = ProgramMore.purgeStale(day: OddDataTests.day, records: bag, content: OddDataTests.content)
        XCTAssertFalse(w.contains { $0.key == key })
    }

    func testRebalanceAndTopUpLeaveTheCoachsSessionAlone() {
        for wd in ["Thu", "Fri", "Sat", "Sun"] { check(wd) }
    }
    func check(_ wd: String) {
        let (bag, key) = Self.accepted(start: "2026-06-15", weekday: wd)
        let before = bag[key]
        let r = ProgramMore.rebalance(day: OddDataTests.day, records: bag, content: OddDataTests.content)
        var after = bag
        for w in r.writes { after.set(w.key, w.value) }
        XCTAssertEqual(after[key], before, wd)
        XCTAssertEqual(after.keys(prefix: "weekplan:").filter { after.object($0)?.object("details")?.string("planSessionId") == Self.u(2) }, [key], wd)
        let t = ProgramMore.topUp(day: OddDataTests.day, records: bag, content: OddDataTests.content)
        XCTAssertFalse(t.writes.contains { $0.key == key })
    }

    func testRebalanceKeepsTheCoachsDayAndMovesTheRest() {
        var (bag, key) = Self.accepted(start: "2026-06-15", weekday: "Thu")
        let other = bag.keys(prefix: "weekplan:").compactMap { bag.object($0) }.first { $0.string("type") == "strength" && $0.object("details")?.string("planSessionId") == nil }!
        for k in bag.keys(prefix: "weekplan:") where k != key && k >= "weekplan:2026-06-17" && k < "weekplan:2026-06-22" { bag.set(k, nil) }
        // Two of the app's own at the end of the week, with today under way.
        bag.set("weekplan:2026-06-20:am", .object(other)); bag.set("weekplan:2026-06-21:am", .object(other))
        let r = ProgramMore.rebalance(day: OddDataTests.day, records: bag, content: OddDataTests.content)
        XCTAssertFalse(r.isError, r.message)
        var after = bag
        for w in r.writes { after.set(w.key, w.value) }
        XCTAssertEqual(after[key], bag[key])
        XCTAssertNotEqual(after.keys(prefix: "weekplan:2026-06-2").sorted(), bag.keys(prefix: "weekplan:2026-06-2").sorted())   // the app's own spread out
    }
}
