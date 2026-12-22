import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Plan's finish line on made-up lifts and runs: a reached main goal says when, offers two next
   targets and, when the trend allows, how far the bigger one is; picking one saves it and keeps
   the old target on the goal. */
final class GoalFinishTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let day = TrainTests.day   // 2026-06-17

    static func goalsOn(_ date: String, _ goal: JSONObject) -> (String, JSONValue) {
        ("goals:\(date)", .object(JSONObject([("date", .string(date)), ("list", .array([.object(goal)]))])))
    }
    static let bench100 = JSONObject([("type", .string("strength")), ("role", .string("main")), ("targetExercise", .string("Bench Press")),
                                      ("targetWeight", .number(100)), ("targetDate", .string("2026-09-30"))])

    /// Bench 80 to 90 kg × 5, a week apart from 13 May: est. max 93.3 up to 105, past 100 on 3 Jun.
    static func benchRecords(goalDates: [String] = ["2026-04-01", "2026-05-01"]) -> RecordBag {
        var r = RecordBag()
        for (i, w) in [80.0, 82.5, 85, 87.5, 90].enumerated() {
            let x = PlanBoardTests.lift(Day.shift("2026-05-13", i * 7), w, "s\(i)"); r.set(x.0, x.1)
        }
        for d in goalDates { let g = goalsOn(d, bench100); r.set(g.0, g.1) }
        return r
    }

    func testLiftReached() {
        let g = PlanBoard(day: Self.day, records: Self.benchRecords(), content: Self.content).goals[0]
        XCTAssertTrue(g.reached)
        let f = try! XCTUnwrap(g.finish)
        XCTAssertEqual(f.title, "\u{1F389} Goal reached")
        // Set on 1 Apr (both records hold it), first past 100 on 3 Jun: 63 days.
        XCTAssertEqual(f.line, "100 kg on 3 Jun, 9 weeks after setting it.")
        XCTAssertEqual(f.reachedOn, "2026-06-03")
        // From 105 now: about 2.5 % and 5 % on, to the nearest 2.5; the hint counts from the old target.
        XCTAssertEqual(f.chips.map(\.label), ["107.5 kg", "110 kg"])
        XCTAssertEqual(f.chips.map(\.sub), ["+7.5 kg", "+10 kg"])
        XCTAssertEqual(f.chips.map(\.field), ["targetWeight", "targetWeight"])
        // Rising about 2.9 kg a week: 5 kg is under two weeks.
        XCTAssertEqual(f.forecast, "At your pace, 110 kg is under two weeks away.")
        XCTAssertTrue(f.celebrate)
        XCTAssertEqual(f.key, "goal-reached:strength:bench press:100")
        XCTAssertEqual(f.alsoKey, "goal:bench press 100:100")
    }

    func testNotReachedHasNoFinish() {
        var r = Self.benchRecords(goalDates: [])
        var goal = Self.bench100; goal["targetWeight"] = .number(120)
        let g0 = Self.goalsOn("2026-05-01", goal); r.set(g0.0, g0.1)
        let g = PlanBoard(day: Self.day, records: r, content: Self.content).goals[0]
        XCTAssertFalse(g.reached)
        XCTAssertNil(g.finish)
    }

    func testSetDateBreaksOnAnotherTarget() {
        var r = Self.benchRecords(goalDates: ["2026-05-20"])
        var older = Self.bench100; older["targetWeight"] = .number(95)
        let g0 = Self.goalsOn("2026-04-01", older); r.set(g0.0, g0.1)
        let f = try! XCTUnwrap(PlanBoard(day: Self.day, records: r, content: Self.content).goals[0].finish)
        // Set on 20 May (the 1 Apr record was another target): 14 days to 3 Jun.
        XCTAssertEqual(f.line, "100 kg on 3 Jun, 2 weeks after setting it.")
    }

    func testOldGoalNotCelebrated() {
        let late = AppDay(today: "2026-07-20", nowMs: Self.day.nowMs + 33 * 86_400_000, timeZone: Self.day.timeZone)
        // Last lift 10 Jun, so "now" is still 105 from the last three sessions.
        let f = try! XCTUnwrap(PlanBoard(day: late, records: Self.benchRecords(), content: Self.content).goals[0].finish)
        // Reached over two weeks ago: shown, not rained on.
        XCTAssertFalse(f.celebrate)
        XCTAssertEqual(f.chips.count, 2)
    }

    func testNextTargets() {
        XCTAssertEqual(PlanBoard.nextTargets(.lift, now: 120, target: 120).map(\.label), ["122.5 kg", "125 kg"])
        XCTAssertEqual(PlanBoard.nextTargets(.lift, now: 121, target: 120).map(\.label), ["125 kg", "127.5 kg"])
        XCTAssertEqual(PlanBoard.nextTargets(.lift, now: 20, target: 20).map(\.label), ["22.5 kg", "25 kg"])
        XCTAssertEqual(PlanBoard.nextTargets(.lift, now: 200, target: 200).map(\.label), ["205 kg", "210 kg"])
        // A race time: 2 % and 4 % off the faster of now and the target, to the second.
        let t = PlanBoard.nextTargets(.time(10), now: 60, target: 60)
        XCTAssertEqual(t.map(\.label), ["58:48", "57:36"])
        XCTAssertEqual(t.map(\.sub), ["\u{2212}2%", "\u{2212}4%"])
        XCTAssertEqual(t.map(\.field), ["targetTime", "targetTime"])
        XCTAssertEqual(PlanBoard.nextTargets(.time(5), now: 24.5, target: 25).map(\.label), ["24:01", "23:31"])
        // Distance: 10 % and 20 % further, whole km from 10 km, half km under.
        XCTAssertEqual(PlanBoard.nextTargets(.distance, now: 10, target: 10).map(\.label), ["11 km", "12 km"])
        XCTAssertEqual(PlanBoard.nextTargets(.distance, now: 5.2, target: 5).map(\.label), ["5.5 km", "6 km"])
        XCTAssertEqual(PlanBoard.nextTargets(.distance, now: 21.1, target: 21.1).map(\.label), ["23 km", "25 km"])
    }

    func testRaceReached() {
        var r = RecordBag()
        // 5 km runs getting quicker: 30:00, 29:00, 28:00 a week apart; Riegel at 10 km under 60.
        for (i, min) in [30.0, 29.0, 28.0].enumerated() {
            let d = Day.shift("2026-05-27", i * 7)
            r.set("training:\(d):r\(i)", .object(JSONObject([("date", .string(d)), ("type", .string("run")), ("distanceKm", .number(5)), ("durationMin", .number(min))])))
        }
        let g = Self.goalsOn("2026-05-20", JSONObject([("type", .string("running")), ("role", .string("main")), ("targetDistance", .number(10)), ("targetTime", .number(61))]))
        r.set(g.0, g.1)
        let goal = PlanBoard(day: Self.day, records: r, content: Self.content).goals[0]
        let f = try! XCTUnwrap(goal.finish, goal.line)
        // 29:00 for 5 km is 60:28 at 10 km: under 61 on 3 Jun.
        XCTAssertEqual(f.line, "10 km in 1:01:00 on 3 Jun, 2 weeks after setting it.")
        XCTAssertEqual(f.chips.map(\.field), ["targetTime", "targetTime"])
        XCTAssertNotNil(f.forecast)
    }

    func testPickSavesAndKeepsHistory() {
        let recs = Self.benchRecords()
        let f = try! XCTUnwrap(PlanBoard(day: Self.day, records: recs, content: Self.content).goals[0].finish)
        let s = GoalSave.nextTarget(f.chips[0], reachedOn: f.reachedOn, day: Self.day, records: recs, content: Self.content)
        XCTAssertFalse(s.refused)
        XCTAssertEqual(s.toasts.first, "New target \u{00B7} 107.5 kg")
        let w = try! XCTUnwrap(s.writes.first { $0.key == "goals:2026-06-17" }?.value?.object)
        let g = try! XCTUnwrap(w.objects("list")?.first)
        XCTAssertEqual(g.number("targetWeight"), 107.5)
        XCTAssertEqual(g.string("targetExercise"), "Bench Press")
        XCTAssertEqual(g["targetDate"], .null)
        XCTAssertNil(g["timeline"])
        let old = try! XCTUnwrap(g["reached"]?.array?.first?.object)
        XCTAssertEqual(old.number("targetWeight"), 100)
        XCTAssertEqual(old.string("reachedOn"), "2026-06-03")
        XCTAssertEqual(old.string("movedOn"), "2026-06-17")
        // The earlier records stay as they were.
        XCTAssertFalse(s.writes.contains { $0.key == "goals:2026-05-01" || $0.key == "goals:2026-04-01" })
        // With the new target saved, the goal is open again: no finish line.
        var after = recs
        for x in s.writes { after.set(x.key, x.value) }
        let g2 = PlanBoard(day: Self.day, records: after, content: Self.content).goals[0]
        XCTAssertEqual(g2.title, "Bench Press 107.5 kg")
        XCTAssertNil(g2.finish)
    }

    func testSampleMainGoalReached() {
        let b = PlanBoard(day: Self.day, records: RecoverFuelTests.records, content: Self.content)
        let f = try! XCTUnwrap(b.goals[0].finish)
        print("SAMPLE FINISH", f)
        XCTAssertEqual(f.chips.map(\.label), ["125 kg", "127.5 kg"])
        XCTAssertNil(b.goals[1].finish)
    }
}
