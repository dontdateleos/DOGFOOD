import XCTest
import Engine
import StoreCore
@testable import AppCore

/// Races too soon and the week of one; the sleep card with no night. Wednesday 17 June 2026 is today.
final class NextIdeasTests: XCTestCase {
    static let content = EaseOffTests.content, day = EaseOffTests.day, records = EaseOffTests.records
    func after(_ w: [RecordWrite], _ b: RecordBag) -> RecordBag { var r = b; for x in w { r.set(x.key, x.value) }; return r }
    func runner(_ days: Int, short: Bool) -> RecordBag {
        let r = after(PlanDemo.runner(raceIn: days, day: Self.day, records: Self.records, content: Self.content), Self.records)
        return short ? after(PlanDemo.shortRuns(day: Self.day), r) : r
    }
    func soon(_ r: RecordBag) -> RaceSoon? { RaceSoon(day: Self.day, records: r, content: Self.content) }

    func testARaceTooSoonIsSaidOnce() throws {
        let r = runner(18, short: true), s = try XCTUnwrap(soon(r))
        print(s)
        XCTAssertEqual(s.kicker, "Half marathon in 2 weeks")
        XCTAssertTrue(s.headline.hasPrefix("The plan can build your long run to about "), s.headline)
        XCTAssertTrue(s.headline.hasSuffix("The race is 21.1 km."))
        XCTAssertNil(soon(after(s.keep, r)), "said once")
        // Another day asks again.
        let moved = after(PlanDemo.runner(raceIn: 25, day: Self.day, records: r, content: Self.content) + PlanDemo.shortRuns(day: Self.day), after(s.keep, r))
        XCTAssertNotNil(soon(moved))
        XCTAssertNil(soon(runner(47, short: false)), "enough running, enough weeks")
        XCTAssertNil(soon(runner(130, short: true)), "far enough off")
        XCTAssertNil(soon(runner(-1, short: true)))
    }
    func testSomeoneNotRunningYet() throws {
        var r = runner(30, short: false)
        for k in r.keys(prefix: "training:") { r.set(k, nil) }
        r.set("settings:runStartingPoint", nil)
        XCTAssertNil(soon(r), "nothing known, nothing said")
        r.set("settings:runStartingPoint", try JSONParser.parse(#"{"longestKm":0.5,"perWeek":0,"date":"2026-06-15"}"#))
        XCTAssertEqual(soon(r)?.headline, "The plan builds to a first half marathon over about 20 weeks.")
    }
    func testTheWeekOfTheRace() throws {
        let w = try XCTUnwrap(RaceWeek(day: Self.day, records: runner(4, short: false)))
        XCTAssertEqual(w.kicker, "Race Sunday"); XCTAssertTrue(w.thisWeek); XCTAssertEqual(w.date, "2026-06-21")
        XCTAssertEqual(w.headline, "Half marathon at 5:18/km")
        XCTAssertEqual(RaceWeek(day: Self.day, records: runner(1, short: false))?.kicker, "Race tomorrow")
        XCTAssertEqual(RaceWeek(day: Self.day, records: runner(5, short: false))?.thisWeek, false)
        for d in [0, 7, -1] { XCTAssertNil(RaceWeek(day: Self.day, records: runner(d, short: false))) }
        // Without a target time: what the last weeks say.
        var r = runner(4, short: false)
        let k = r.keys(prefix: "goals:")[0]
        r.set(k, try JSONParser.parse(JSONWriter.compact(r[k]!).replacingOccurrences(of: "\"targetTime\":112,", with: "")))
        let h = try XCTUnwrap(RaceWeek(day: Self.day, records: r)?.headline)
        XCTAssertTrue(h.hasPrefix("Half marathon, about "), h)
    }
    func testNoNightIsTheWatchsOnlyForSomeoneWithOne() {
        func card(_ r: RecordBag, _ health: Bool = true) -> String { RecoverScreen(day: Self.day, records: r, content: Self.content).noNight(health: health) }
        let r = after(RecoverDemo.noNight(records: Self.records, day: Self.day), Self.records)
        XCTAssertEqual(card(r), "No night from your watch")
        XCTAssertEqual(card(r, false), "Not logged")
        var none = r
        for k in none.keys(prefix: "entry:") { var e = none.object(k)!; e["sleepSource"] = nil; none.set(k, .object(e)) }
        XCTAssertEqual(card(none), "Not logged")
    }
}
