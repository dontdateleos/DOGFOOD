import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Plan's board on the made-up sample (2026-06-17), and the goal projection on made-up lifts and runs. */
final class PlanBoardTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func testSample() {
        let b = PlanBoard(day: Self.day, records: Self.records, content: Self.content)
        print("PLANBOARD", b.goals, b.block as Any, b.gaps, b.muscleLine as Any, b.bests, b.tests)
        XCTAssertEqual(b.goals.map(\.role), ["Main", "Also"])
        XCTAssertEqual(b.goals[0].title, "Back Squat 120 kg")
        XCTAssertEqual(b.goals[0].figure, "122.5")
        XCTAssertTrue(b.goals[0].reached)
        XCTAssertEqual(b.goals[1].title, "Running")
        XCTAssertEqual(b.goals[1].figure, "33.7")
        XCTAssertEqual(b.block?.title, "Strength \u{00B7} Week 3 of 5")
        XCTAssertEqual(b.block?.note, "Easy week in 2 weeks, then a new block.")
        XCTAssertEqual(b.tests.map(\.title), ["Mobility test"])
        XCTAssertEqual(b.tests.map(\.value), ["Retest"])
        XCTAssertEqual(b.skills.map(\.label), ["Deep Squat"])
        XCTAssertEqual(b.skills.map(\.level), ["L3/5"])
        XCTAssertTrue(b.skills[0].next.hasPrefix("Next: ") || b.skills[0].next.hasPrefix("Ready for "), b.skills[0].next)
        XCTAssertEqual(b.slots.map(\.title), ["Pick a strength skill", "Add a mobility skill"])
    }

    static func lift(_ date: String, _ w: Double, _ id: String) -> (String, JSONValue) {
        ("training:\(date):\(id)", .object(JSONObject([("date", .string(date)), ("type", .string("strength")),
            ("exercises", .array([.object(JSONObject([("name", .string("Bench Press")), ("weight", .number(w)), ("sets", .number(3)),
                                                      ("repsPerSet", .array([.number(5), .number(5), .number(5)]))]))]))])))
    }
    static func goals(_ list: [JSONValue]) -> (String, JSONValue) {
        ("goals:2026-05-01", .object(JSONObject([("date", .string("2026-05-01")), ("list", .array(list))])))
    }

    func testLiftGoalProjects() {
        var r = RecordBag()
        // 80, 82.5, 85, 87.5 kg × 5 a week apart: est. max 102.1 now, rising about 2.9 a week.
        for (i, w) in [80.0, 82.5, 85, 87.5].enumerated() { let x = Self.lift(Day.shift("2026-05-27", i * 7), w, "s\(i)"); r.set(x.0, x.1) }
        let g = Self.goals([.object(JSONObject([("type", .string("strength")), ("role", .string("main")), ("targetExercise", .string("Bench Press")),
                                                ("targetWeight", .number(110)), ("targetDate", .string("2026-09-30"))]))])
        r.set(g.0, g.1)
        let b = PlanBoard(day: Self.day, records: r, content: Self.content)
        let c = b.goals[0]
        XCTAssertEqual(c.figure, "102.1")
        XCTAssertFalse(c.reached)
        XCTAssertEqual(c.history.count, 4)
        XCTAssertTrue(c.line.hasPrefix("7.9 kg to go. On course for "), c.line)
        XCTAssertTrue(c.line.hasSuffix("before your 30 Sep date."), c.line)
    }

    func testProjectionHonesty() {
        let t = "2026-06-17"
        // Two points: not enough.
        XCTAssertEqual(PlanBoard.project([("2026-06-01", 100), ("2026-06-15", 102)], now: 102, target: 110, rising: true, today: t), .notEnough)
        // Falling: no date.
        XCTAssertEqual(PlanBoard.project([("2026-05-20", 104), ("2026-06-01", 102), ("2026-06-15", 100)], now: 102, target: 110, rising: true, today: t), .flat)
        // Rising 1 kg a week, 8 to go: 56 days.
        XCTAssertEqual(PlanBoard.project([("2026-05-27", 100), ("2026-06-03", 101), ("2026-06-10", 102)], now: 102, target: 110, rising: true, today: t),
                       .on(Day.shift(t, 56)))
        // Rising, but too slowly for a year.
        XCTAssertEqual(PlanBoard.project([("2026-05-20", 100), ("2026-06-03", 100.3), ("2026-06-15", 100.5)], now: 100.5, target: 120, rising: true, today: t), .far)
        // A time falling a minute a week, two to find: 14 days.
        XCTAssertEqual(PlanBoard.project([("2026-05-27", 64), ("2026-06-03", 63), ("2026-06-10", 62)], now: 62, target: 60, rising: false, today: t),
                       .on(Day.shift(t, 14)))
        XCTAssertEqual(PlanBoard.project([], now: 59, target: 60, rising: false, today: t), .reached)
        XCTAssertEqual(PlanBoard.Projection.on("2026-08-12").words(deadline: "2026-08-31"), "On course for 12 Aug, before your 31 Aug date.")
        XCTAssertEqual(PlanBoard.Projection.on("2026-09-12").words(deadline: "2026-08-31"), "At this rate 12 Sep, after your 31 Aug date.")
    }

    func testRaceGoal() {
        var r = RecordBag()
        for (i, (km, min)) in [(5.0, 31.0), (6.0, 37.0), (5.0, 30.0)].enumerated() {
            let d = Day.shift("2026-06-01", i * 6)
            r.set("training:\(d):r\(i)", .object(JSONObject([("date", .string(d)), ("type", .string("run")), ("distanceKm", .number(km)), ("durationMin", .number(min))])))
        }
        let g = Self.goals([.object(JSONObject([("type", .string("running")), ("role", .string("main")), ("targetDistance", .number(10)), ("targetTime", .number(60))]))])
        r.set(g.0, g.1)
        let c = PlanBoard(day: Self.day, records: r, content: Self.content).goals[0]
        XCTAssertEqual(c.title, "10 km in 1:00:00")
        // 30 min for 5 km: Riegel puts 10 km at 62:33.
        XCTAssertEqual(c.figure, "1:02:33")
        XCTAssertTrue(c.line.hasPrefix("2:33 to find."), c.line)
    }

    func testEmpty() {
        let b = PlanBoard(day: Self.day, records: RecordBag(), content: Self.content)
        XCTAssertTrue(b.goals.isEmpty)
        XCTAssertTrue(b.bests.isEmpty)
        XCTAssertNil(b.muscleLine)
    }

    func testBodyTrendLine() {
        var t = Pillars.BodyTrend()
        XCTAssertEqual(MetricDetail.trendLine(t, weighIns: 2), "Needs 4 weigh-ins over 10 days or more in the last 4 weeks (2 so far).")
        t.goal = "lose"; t.pct = -0.62
        XCTAssertEqual(MetricDetail.trendLine(t, weighIns: 6), "\u{2212}0.6% a week \u{00B7} on track to lose")
        t.pct = -0.1
        XCTAssertEqual(MetricDetail.trendLine(t, weighIns: 6), "\u{2212}0.1% a week \u{00B7} slower than your goal to lose")
        t.goal = "maintain"; t.pct = 0.4
        XCTAssertEqual(MetricDetail.trendLine(t, weighIns: 6), "+0.4% a week \u{00B7} drifting up from your goal to hold")
        let d = MetricDetail(day: Self.day, records: Self.records, content: Self.content, metric: .weight, period: .daily)
        XCTAssertNotNil(d.trend)
        // The hero and the weigh-in form's Now read the same figure.
        let g = WeightGuidance(day: Self.day, records: Self.records, content: Self.content)
        if let big = d.big { XCTAssertEqual(g.lines.first?.1, big + " kg") }
        XCTAssertNil(MetricDetail(day: Self.day, records: Self.records, content: Self.content, metric: .charge, period: .daily).trend)
    }
}
