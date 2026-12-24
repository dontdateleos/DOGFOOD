import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Cardio other than a run: what the form fills in and saves, that it never stands in for a planned
   session or changes a run, the week's minutes and each machine's progress. Made-up data. */
final class CardioTests: XCTestCase {
    static let content = TrainMoreTests.content
    static let day = TrainTests.day
    static let now = 1781645400000.0
    static func adding(_ w: [RecordWrite], to r: RecordBag = TrainTests.records) -> RecordBag { var b = r; for x in w { b.set(x.key, x.value) }; return b }
    static func today(_ r: RecordBag, _ type: String? = "cardio") -> Today { Today(day: day, records: r, content: content, sessionType: type) }

    func testFormAndSave() {
        let t = Self.today(TrainTests.records)
        var c = CardioLog(t, machine: "stairs")
        XCTAssertEqual(c.minutes, 30)   // 5, 20 and 5 to start with
        XCTAssertNil(c.lastLine)
        XCTAssertGreaterThan(c.kcalGuess, 100)
        c.level = "8"; c.main = "25"
        let s = c.save(nowMs: Self.now)
        XCTAssertTrue(s.logged)
        XCTAssertFalse(s.writes.contains { $0.key.hasPrefix("weekplan:") })
        let r = Self.adding(s.writes)
        let sn = r.object("training:2026-06-17:1781645400000")!
        XCTAssertEqual(sn.string("type"), "cardio")
        XCTAssertEqual(sn.number("durationMin"), 35)
        XCTAssertEqual(sn.number("kcal"), c.kcalGuess)
        // The same machine again today opens that session; another one starts afresh; both save.
        XCTAssertNotNil(CardioLog(Self.today(r), machine: "stairs").editKey)
        var bike = CardioLog(Self.today(r), machine: "bike")
        XCTAssertNil(bike.editKey)
        bike.distance = "12"; bike.kcalText = "240"
        let r2 = Self.adding(bike.save(nowMs: Self.now + 1000).writes, to: r)
        XCTAssertEqual(Cardio.logged(r2, on: "2026-06-17").count, 2)
        XCTAssertEqual(r2.object("training:2026-06-17:1781645401000")?.number("kcal"), 240)
        // The next day's form is filled in as last time.
        let next = Today(day: AppDay(today: "2026-06-18", nowMs: Self.now + 864e5, timeZone: Self.day.timeZone), records: r2, content: Self.content, sessionType: "cardio")
        let again = CardioLog(next, machine: "stairs")
        XCTAssertEqual([again.warm, again.main, again.cool, again.level], ["5", "25", "5", "8"])
        XCTAssertTrue(again.lastLine!.hasPrefix("Last time: 35 min \u{00B7} level 8"))
        XCTAssertEqual(CardioLog(next).machine, "bike")
        // Correcting it from Progress writes the same record.
        let key = "training:2026-06-17:1781645400000"
        XCTAssertEqual(WorkoutPage.logTarget(records: r2, key: key)?.type, "cardio")
        var fix = CardioLog(Today(day: Self.day, records: r2, content: Self.content, sessionType: "cardio", slot: "pm", editing: key))
        fix.main = "20"
        XCTAssertEqual(fix.save(nowMs: 5).writes.first?.key, key)
        XCTAssertEqual(WorkoutPage(records: r2, date: "2026-06-17", timestamp: "1781645400000")?.title, "Stair climber")
        XCTAssertEqual(SessionDone(day: Self.day, records: r2, content: Self.content)?.figs.first?.value, "30")
        XCTAssertEqual(HealthWorkout.plan(key: key, session: sn, kg: 80)?.kind, "stairs")
    }

    /// The day's planned lift is still planned, and still to do, with a bike ride on the day.
    func testNeverStandsInForThePlan() {
        let r = Self.adding(CardioLog(Self.today(TrainTests.records), machine: "bike").save(nowMs: Self.now).writes)
        XCTAssertNil(Self.today(r, nil).anyLoggedKey)
        XCTAssertEqual(TrainScreen(Self.today(r, nil)).state, TrainScreen(Self.today(TrainTests.records, nil)).state)
        XCTAssertEqual(LiftSwap.upcoming(day: Self.day, records: r).count, LiftSwap.upcoming(day: Self.day, records: TrainTests.records).count)
        // The pill: this session, with no run planned or logged; the run once there is one.
        XCTAssertEqual(Cardio.pillType(TrainTests.records, today: "2026-06-17"), "run")
        XCTAssertEqual(Cardio.pillType(r, today: "2026-06-17"), "cardio")
        var run = RunLog(Self.today(r, "run")); run.distance = "5"; run.minutes = "27"
        XCTAssertEqual(Cardio.pillType(Self.adding(run.save(nowMs: Self.now).writes, to: r), today: "2026-06-17"), "run")
        // It spends some of the day's Charge.
        XCTAssertEqual(TrainScreen(Self.today(r)).title, "Bike")
    }

    /// Easy minutes count once, hard ones and runs twice; a watch's copy of a day logged here is left out.
    func testWeekMinutes() {
        func s(_ m: String, _ min: Double, _ effort: String, _ id: Int) -> RecordWrite {
            ("training:2026-06-16:\(id)", .object(JSONObject([("date", .string("2026-06-16")), ("type", .string("cardio")), ("timestamp", .number(id)), ("machine", .string(m)),
                ("durationMin", .number(min)), ("warmMin", .number(5)), ("coolMin", .number(5)), ("effort", .string(effort))])))
        }
        func week(_ w: [RecordWrite]) -> Double { Cardio.weeks(Self.adding(w, to: RecordBag()), today: "2026-06-17", n: 2)[1] }
        XCTAssertEqual(week([s("bike", 40, "easy", 1)]), 40)
        XCTAssertEqual(week([s("bike", 40, "hard", 1)]), 70)
        let watch: RecordWrite = ("entry:2026-06-16", .object(JSONObject([("appleWorkouts", .array([.object(JSONObject([("kind", .string("cycle")), ("durationMin", .number(40))]))]))])))
        XCTAssertEqual(week([watch]), 40)
        XCTAssertEqual(week([watch, s("bike", 40, "easy", 1)]), 40)
        let run: RecordWrite = ("training:2026-06-15:9", .object(JSONObject([("date", .string("2026-06-15")), ("type", .string("run")), ("distanceKm", .number(5)), ("durationMin", .number(30))])))
        XCTAssertEqual(week([run]), 60)
    }

    func testProgressPage() {
        let p = CardioPage(day: Self.day, records: Self.adding(CardioDemo.writes(day: Self.day)))
        XCTAssertEqual(p.rows.map(\.key), ["run", "stairs", "bike"])   // running first
        XCTAssertEqual(p.rows[1].change, "+3 levels")
        XCTAssertEqual(p.rows[1].sub, "Level 9, 30 min")
        XCTAssertEqual(p.rows[2].change, "+10 min")
        XCTAssertGreaterThan(p.minutes, 0)
        let track = TrackScreen(day: Self.day, records: Self.adding(CardioDemo.writes(day: Self.day)), content: Self.content)
        XCTAssertTrue(track.performance.contains { $0.key == "cardio" })
        XCTAssertTrue(track.performance.contains { $0.key == "run" })
    }

    /// Half an hour on the stairs costs Charge as a run does.
    func testSpendsCharge() {
        let r = Self.adding(CardioLog(Self.today(TrainTests.records), machine: "stairs").save(nowMs: Self.now).writes)
        let rd = Readings(day: Self.day, records: r, content: Self.content)
        XCTAssertTrue(rd.charge?.parts.contains { $0.label == "cardio" && $0.pts > 0 } ?? false)
    }
}
