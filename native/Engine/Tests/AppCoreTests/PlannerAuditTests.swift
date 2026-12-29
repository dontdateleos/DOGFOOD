import XCTest
import Engine
import StoreCore
@testable import AppCore

/// The planner's faults found in the December 2026 audit. Wednesday 17 June 2026 is today.
final class PlannerAuditTests: XCTestCase {
    static let content = PlanTabTests.content
    func at(_ d: String) -> AppDay { AppDay(today: d, nowMs: Double(Day.number(d)!) * 864e5 + 3e7, timeZone: TimeZone(identifier: "UTC")!) }
    func bag(_ goals: String, days: String = #""Mon","Wed","Fri","Sat""#, setup: String = "") -> RecordBag {
        PlanTabTests.bag(["goals:2026-01-01": "{\"date\":\"2026-01-01\",\"list\":[\(goals)],\"skillGoals\":[]}",
                          "settings:trainingSetup": "{\"availableDays\":[\(days)],\"sessionLength\":\"60\"\(setup)}"])
    }
    func plan(_ b: RecordBag, on d: String, weeks: Int = 1) -> RecordBag {
        var r = b, s = ProgramSetup(day: at(d), records: b, content: Self.content); s.weeks = weeks
        PlanTabTests.apply(s.generate(day: at(d), records: b, content: Self.content).writes, &r)
        return r
    }
    func replan(_ b: RecordBag, on d: String) -> RecordBag {
        var r = b
        PlanTabTests.apply(ProgramSetup(day: at(d), records: b, content: Self.content).replan(day: at(d), records: b, content: Self.content).writes, &r)
        return r
    }
    func blocks(_ b: RecordBag, _ monday: String) -> [(date: String, type: String, x: JSONObject)] {
        (0..<7).flatMap { i -> [(date: String, type: String, x: JSONObject)] in
            let d = Day.shift(monday, i)
            return ["am", "pm"].compactMap { s in b.object("weekplan:\(d):\(s)").map { (d, $0.string("type") ?? "", $0.object("details") ?? JSONObject()) } }
        }
    }
    func done(_ d: String, _ type: String, km: Double? = nil) -> JSONValue {
        try! JSONParser.parse("{\"date\":\"\(d)\",\"slot\":\"am\",\"type\":\"\(type)\"" + (km.map { ",\"runType\":\"easy\",\"distanceKm\":\($0),\"durationMin\":\($0 * 6)" } ?? ",\"exercises\":[{\"name\":\"Bench Press\",\"area\":\"chest\",\"sets\":3}]") + "}")
    }
    let strength = #"{"type":"strength","role":"main"}"#
    func race(_ km: Double, _ d: String) -> String { "{\"type\":\"running\",\"role\":\"main\",\"targetDistance\":\(km),\"targetDate\":\"\(d)\"}" }

    func testAWalkRunBeginnersRaceIsOnThePlan() {
        var b = bag(race(5, "2026-06-21"))
        b.set("settings:runStartingPoint", try! JSONParser.parse(#"{"longestKm":0.5,"perWeek":0,"date":"2026-06-15"}"#))
        let w = blocks(plan(b, on: "2026-06-15"), "2026-06-15")
        XCTAssertEqual(w.filter { $0.x.string("runType") == "race" }.map(\.date), ["2026-06-21"])
        // Planned on the Saturday, with no day left to train, it is still there.
        let late = blocks(plan(bag(race(5, "2026-06-21"), days: #""Mon","Wed""#), on: "2026-06-20"), "2026-06-15")
        XCTAssertEqual(late.filter { $0.x.string("runType") == "race" }.count, 1)
    }

    func testRaceWeekKeepsWhatYouKept() {
        for mark in ["locked", "yours"] {
            var b = bag(race(10, "2026-06-20"))
            b.set("weekplan:2026-06-20:am", try! JSONParser.parse("{\"type\":\"strength\",\"details\":{\"\(mark)\":true,\"exercises\":[{\"name\":\"Bench Press\",\"area\":\"chest\",\"sets\":3}]}}"))
            b.set("weekplan:2026-06-21:am", try! JSONParser.parse("{\"type\":\"run\",\"details\":{\"\(mark)\":true,\"runType\":\"easy\",\"distanceKm\":4}}"))
            let r = plan(b, on: "2026-06-15")
            XCTAssertEqual(r.object("weekplan:2026-06-20:am")?.string("type"), "strength", mark)
            XCTAssertEqual(r.object("weekplan:2026-06-20:pm")?.object("details")?.string("runType"), "race", mark)
            XCTAssertNotNil(r["weekplan:2026-06-21:am"], mark)
        }
    }

    func testNoLegWorkTheDayBeforeARace() {
        let legs: Set<String> = ["quads_knees", "hamstrings", "glutes", "adductors", "calves", "hips"]
        for n in [#""Mon","Wed","Fri","Sat""#, #""Mon","Tue","Wed","Thu","Fri","Sat""#] {
            let w = blocks(plan(bag(strength + "," + race(10, "2026-06-20").replacingOccurrences(of: "main", with: "secondary"), days: n), on: "2026-06-15"), "2026-06-15")
            let eve = w.filter { $0.date == "2026-06-19" && $0.type == "strength" }.flatMap { $0.x.objects("exercises") ?? [] }
            XCTAssertTrue(eve.allSatisfy { !legs.contains($0.string("area") ?? "") }, "\(eve.map { $0.string("name") ?? "" })")
        }
    }

    func testAReplanMidWeekCountsWhatIsDone() {
        var b = bag(strength, setup: #","liftsPerWeek":3"#)
        b = plan(b, on: "2026-06-15")
        for d in ["2026-06-15", "2026-06-17", "2026-06-19"] { b.set("training:\(d):am", done(d, "strength")) }
        XCTAssertEqual(blocks(replan(b, on: "2026-06-20"), "2026-06-15").filter { $0.type == "strength" && $0.date >= "2026-06-20" }.count, 0, "three asked for, three done")
        // One of three done: the rest are still planned.
        var c = plan(bag(strength, setup: #","liftsPerWeek":3"#), on: "2026-06-15")
        c.set("training:2026-06-15:am", done("2026-06-15", "strength"))
        XCTAssertEqual(blocks(replan(c, on: "2026-06-16"), "2026-06-15").filter { $0.type == "strength" && $0.date >= "2026-06-16" }.count, 2)
    }

    func testAMobilityOnlyWeekIsStillPlannedMidWeek() {
        let b = bag(#"{"type":"mobility","role":"main"}"#)
        XCTAssertFalse(blocks(plan(b, on: "2026-06-17"), "2026-06-15").filter { $0.type == "mobility" }.isEmpty)
    }

    func testAShortRunnerMovesOnOnceARunIsLogged() {
        var b = bag(#"{"type":"running","role":"main"}"#)
        b.set("settings:runStartingPoint", try! JSONParser.parse(#"{"longestKm":3,"perWeek":2,"date":"2026-06-01"}"#))
        func longest(_ r: RecordBag) -> Double { blocks(r, "2026-06-15").compactMap { $0.x.number("distanceKm") }.max() ?? 0 }
        XCTAssertLessThanOrEqual(longest(plan(b, on: "2026-06-15")), 3, "nothing logged yet: what you said you can do")
        // Every run done, eight weeks on.
        var top: [Double] = []
        for i in 0..<8 {
            let m = Day.shift("2026-06-15", 7 * i)
            b = plan(b, on: m)
            let runs = blocks(b, m).filter { $0.type == "run" }
            top.append(runs.compactMap { $0.x.number("distanceKm") }.max() ?? 0)
            for r in runs { b.set("training:\(r.date):am", done(r.date, "run", km: r.x.number("distanceKm") ?? 3)) }
        }
        XCTAssertGreaterThan(top.max()!, 4, "\(top)")
        for k in top.indices.dropFirst() { XCTAssertLessThanOrEqual(top[k], top[..<k].max()! + 0.5, "\(top)") }
    }

    /// Nothing that needs a bench or a machine, and no easy week with a hard run in it.
    func testNoGymMeansNoBenchAndEasyMeansEasy() {
        var b = bag(#"{"type":"hypertrophy","role":"main"},{"type":"running","role":"secondary"}"#, days: #""Mon","Tue","Thu","Fri","Sat""#, setup: #","bodyweightAll":true"#)
        b = plan(b, on: "2026-06-15", weeks: 6)
        var easy = 0
        for i in 0..<6 {
            let m = Day.shift("2026-06-15", 7 * i), w = blocks(b, m)
            for e in w.filter({ $0.type == "strength" }).flatMap({ $0.x.objects("exercises") ?? [] }) {
                XCTAssertFalse(["Hip Thrust", "Back Extension", "Copenhagen Plank", "Bench Dip"].contains(e.string("name") ?? ""), m)
            }
            if b.object("weekmeta:\(m)")?.bool("deload") == true {
                easy += 1
                XCTAssertTrue(w.filter { $0.type == "run" }.allSatisfy { ["easy", "long", "recovery"].contains($0.x.string("runType") ?? "") }, m)
            }
        }
        XCTAssertGreaterThan(easy, 0)
    }
}
