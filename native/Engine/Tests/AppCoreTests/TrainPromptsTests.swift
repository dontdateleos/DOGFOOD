import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Train's watch card, last time while logging, and the test-due card, on the made-up sample
   (today Wed 17 Jun 2026, a lift session planned in the morning). */
final class TrainPromptsTests: XCTestCase {
    static let day = TrainTests.day
    static var content: EngineContent { TrainMoreTests.content }

    func bag(_ change: (inout RecordBag) -> Void = { _ in }) -> RecordBag {
        var r = TrainTests.records
        change(&r)
        return r
    }
    func apply(_ w: [RecordWrite], _ r: inout RecordBag) { for x in w { r.set(x.key, x.value) } }

    // MARK: the watch

    func withWatch(_ r: inout RecordBag) {
        apply(TrainDemo.watch(records: r, day: Self.day), &r)
        for k in r.keys where k.hasPrefix("logging:") || k.hasPrefix("logdraft:") { r.set(k, nil) }
    }

    func testWatchCardWords() {
        let r = bag(withWatch)
        let c = WatchMatch.card(day: Self.day, records: r)
        XCTAssertEqual(c?.kicker, "From your Apple Watch")
        XCTAssertEqual(c?.line, "Strength \u{00B7} 58 min \u{00B7} 06:02\u{2013}07:00 \u{00B7} 412 kcal \u{00B7} avg 118 bpm")
        let title = Today.title(r.object("weekplan:2026-06-17:am"), sessionType: "strength")
        XCTAssertEqual(c?.body, "Matched to today\u{2019}s \(title). Check the weights, then save.")
        XCTAssertEqual(c?.slot, "am")
        XCTAssertEqual(c?.title, "Strength \u{00B7} 58 min")
        XCTAssertEqual(c?.detail, "06:02\u{2013}07:00 \u{00B7} 412 kcal \u{00B7} avg 118 bpm")
    }

    func testWatchCardOnlyForAnOpenLiftDay() {
        // Not a strength workout.
        var r = bag(withWatch)
        var e = r.object("entry:2026-06-17")!
        var w = e.objects("appleWorkouts")![0]; w["kind"] = .string("cycle")
        e["appleWorkouts"] = .array([.object(w)]); r.set("entry:2026-06-17", .object(e))
        XCTAssertNil(WatchMatch.card(day: Self.day, records: r))
        // Too short.
        r = bag(withWatch)
        e = r.object("entry:2026-06-17")!
        w = e.objects("appleWorkouts")![0]; w["durationMin"] = .number(6)
        e["appleWorkouts"] = .array([.object(w)]); r.set("entry:2026-06-17", .object(e))
        XCTAssertNil(WatchMatch.card(day: Self.day, records: r))
        // No lift planned today.
        r = bag(withWatch); r.set("weekplan:2026-06-17:am", nil)
        XCTAssertNil(WatchMatch.card(day: Self.day, records: r))
        // The session is logged already.
        r = bag(withWatch)
        r.set("training:2026-06-17:x", .object(JSONObject([("date", .string("2026-06-17")), ("slot", .string("am")), ("type", .string("strength")),
                                                         ("timestamp", .number(1_781_645_400_000))])))
        XCTAssertNil(WatchMatch.card(day: Self.day, records: r))
    }

    func testNotThisIsKept() {
        var r = bag(withWatch)
        let c = WatchMatch.card(day: Self.day, records: r)!
        apply([c.dismiss(records: r)], &r)
        XCTAssertNil(WatchMatch.card(day: Self.day, records: r))
        XCTAssertEqual(r.object(WatchMatch.skipKey)?.strings("ids"), [c.id])
        // Twice is still one id.
        XCTAssertEqual(c.dismiss(records: r).value?.object?.strings("ids"), [c.id])
    }

    func testConfirmLogsOneSessionOverTheWatchTimes() {
        var r = bag(withWatch)
        let c = WatchMatch.card(day: Self.day, records: r)!
        apply([c.confirm()], &r)
        let t = Today(day: Self.day, records: r, content: Self.content)
        let sheet = LogSheet(t)
        XCTAssertNotNil(sheet.watch)
        XCTAssertFalse(sheet.lifts.isEmpty)
        XCTAssertTrue(sheet.lifts.allSatisfy { $0.sets.allSatisfy(\.done) }, "every set starts ticked")
        // The planned lifts, with weights to check.
        XCTAssertEqual(sheet.lifts.map(\.name), t.plannedExercises.map { $0.string("name") ?? "" })
        let w = sheet.saveRecords(nowMs: Self.day.nowMs + 3_600_000)
        let start = WatchMatch.msOf(c.id)!
        guard let s = w.first(where: { $0.key.hasPrefix("training:2026-06-17:") })?.value?.object else { return XCTFail("no session") }
        XCTAssertEqual(s.string("healthStart"), c.id)
        XCTAssertEqual(s.number("startedAt"), start)
        XCTAssertEqual(s.number("timestamp"), start + 58 * 60000)
        XCTAssertEqual(s.number("durationMin"), 58)
        XCTAssertEqual(s.number("avgHR"), 118)
        XCTAssertTrue(w.contains { $0.key == WatchMatch.linkKey && $0.value == nil }, "the link is used up")
        // Not sent back to Health, and the card goes.
        XCTAssertNil(AppCore.HealthWorkout.plan(key: "k", session: s, kg: 75))
        apply(w, &r)
        XCTAssertNil(WatchMatch.card(day: Self.day, records: r))
    }

    func testLinkIsOnlyForItsSlotAndDay() {
        var r = bag(withWatch)
        let c = WatchMatch.card(day: Self.day, records: r)!
        apply([c.confirm()], &r)
        XCTAssertNil(LogSheet(Today(day: Self.day, records: r, content: Self.content, slot: "pm")).watch)
        let tomorrow = AppDay(today: "2026-06-18", nowMs: Self.day.nowMs + 864e5, timeZone: Self.day.timeZone)
        XCTAssertNil(WatchMatch.link(for: Today(day: tomorrow, records: r, content: Self.content)))
    }

    // MARK: last time

    func lift(_ reps: [Double], _ kg: [Double], target: Double?) -> LogSheet.Lift {
        var l = LogSheet.Lift(name: "Back Squat", exercise: JSONObject(), repLow: 3, repHigh: 6, sets: [], lastReps: reps, lastWeight: kg,
                              rir: nil, isBarbell: true)
        l.target = target
        return l
    }

    func testLastTimeWords() {
        XCTAssertEqual(lift([5, 5, 5, 4, 4], [97.5], target: 100).lastTimeLine,
                       "Last time 97.5 kg \u{00D7} 5, 5, 5, 4, 4 \u{00B7} today\u{2019}s target is up 2.5 kg")
        XCTAssertEqual(lift([5, 5, 5], [97.5], target: 97.5).lastTimeLine, "Last time 97.5 kg \u{00D7} 5, 5, 5 \u{00B7} same as last time")
        XCTAssertEqual(lift([5, 5], [100], target: 92.5).lastTimeLine, "Last time 100 kg \u{00D7} 5, 5 \u{00B7} today\u{2019}s target is down 7.5 kg")
        XCTAssertEqual(lift([5, 5], [100], target: nil).lastTimeLine, "Last time 100 kg \u{00D7} 5, 5")
        XCTAssertEqual(lift([10, 9, 8], [], target: nil).lastTimeLine, "Last time 10, 9, 8 reps")
        XCTAssertNil(lift([], [], target: 100).lastTimeLine)
        let l = lift([5, 5, 5, 4, 4], [97.5], target: 100)
        XCTAssertEqual(l.lastTime(0), "Last time 97.5 \u{00D7} 5")
        XCTAssertEqual(l.lastTime(4), "Last time 97.5 \u{00D7} 4")
        XCTAssertNil(l.lastTime(5), "no fifth set last time")
        XCTAssertEqual(lift([8], [], target: nil).lastTime(0), "Last time 8 reps")
        // Weights that changed set to set.
        var m = lift([1, 1, 1], [32], target: 32)
        m.lastSetKg = [32, 32, 30]
        XCTAssertEqual(m.lastTime(2), "Last time 30 \u{00D7} 1")
        XCTAssertEqual(m.lastTimeLine, "Last time 32 \u{00D7} 1, 32 \u{00D7} 1, 30 \u{00D7} 1 \u{00B7} same as last time")
    }

    func testLastTimeOnTheSheet() {
        let sheet = LogSheet(StackTests.today { _ in })
        let sq = sheet.lifts.first { $0.name == "Back Squat" }!
        // Last time: 15 Jun, 4 × 5 at 105.
        XCTAssertEqual(sq.lastTime(0), "Last time 105 \u{00D7} 5")
        XCTAssertNil(sq.lastTime(4))
        XCTAssertTrue(sq.lastTimeLine?.hasPrefix("Last time 105 kg \u{00D7} 5, 5, 5, 5") == true, sq.lastTimeLine ?? "nil")
        XCTAssertNotNil(sq.target)
        // A lift with per-set weights last time keeps them.
        let fc = sheet.newLift("Farmer Carry")
        XCTAssertEqual(fc.lastTime(2), "Last time 30 \u{00D7} 1")
    }

    // MARK: test due

    func testDue(_ r: RecordBag, on day: AppDay = TrainPromptsTests.day) -> TestDue? { TestDue.card(day: day, records: r, content: Self.content) }
    func easyWeek(_ r: inout RecordBag) { apply(TrainDemo.testDue(records: r, day: Self.day), &r) }

    func testDueInTheEasyWeek() {
        let r = bag(easyWeek)
        let c = testDue(r)
        XCTAssertEqual(c?.kind, .lift)
        XCTAssertEqual(c?.kicker, "Test due \u{00B7} end of block")
        XCTAssertEqual(c?.title, "Back squat 3-rep max")
        XCTAssertEqual(c?.lift, "Back Squat")
        let wk = PlanBridge.planner(r, content: Self.content, today: Self.day.today).position(Self.day.today).weekInBlock
        XCTAssertEqual(c?.body, "Week \(wk) is your easy week, a good time to test. Last test 112.5 kg, 8 weeks ago.")
        // Today's session is under way in the sample: the next lift day with the squat, Monday.
        XCTAssertEqual(c?.date, "2026-06-22")
        XCTAssertEqual(c?.button, "Add to Mon")
        XCTAssertGreaterThan(c?.laterUntil ?? "", Self.day.today)
    }

    func testNotDueMidBlockOrWhenRecent() {
        // Mid block, not the easy week: nothing.
        var r = bag(easyWeek)
        let pos = PlanBridge.planner(r, content: Self.content, today: Self.day.today).position(Self.day.today)
        if !pos.isDeload && pos.weekInBlock < pos.length {
            var m = r.object("weekmeta:2026-06-15")!; m["deload"] = .bool(false); r.set("weekmeta:2026-06-15", .object(m))
            XCTAssertNil(testDue(r))
        }
        // A heavy triple three weeks ago: not due (and the mobility test is under six weeks old).
        r = bag(easyWeek)
        r.set("training:2026-05-27:t", .object(JSONObject([("date", .string("2026-05-27")), ("type", .string("strength")),
            ("exercises", .array([.object(JSONObject([("name", .string("Back Squat")), ("sets", .number(1)), ("reps", .number(3)), ("weight", .number(110))]))]))])))
        XCTAssertNil(testDue(r))
        // The mobility test, once it is six weeks old.
        var a = r.object("settings:mobilityAssessment")!; a["lastUpdated"] = .string("2026-04-29"); r.set("settings:mobilityAssessment", .object(a))
        let m = testDue(r)
        XCTAssertEqual(m?.kind, .mobility)
        XCTAssertEqual(m?.button, "Start test")
        XCTAssertTrue(m?.body.hasSuffix("Last test 7 weeks ago.") == true, m?.body ?? "nil")
    }

    func testNeverTestedIsDue() {
        let r = bag { r in easyWeek(&r); for k in r.keys where k.hasSuffix(":demo") { r.set(k, nil) } }
        let c = testDue(r)
        XCTAssertEqual(c?.title, "Back squat 3-rep max")
        XCTAssertTrue(c?.body.hasSuffix("No test yet. Best set lately 105 kg \u{00D7} 5.") == true, c?.body ?? "nil")
    }

    func testLaterWaitsForTheNextBlock() {
        var r = bag(easyWeek)
        let c = testDue(r)!
        apply([c.later()], &r)
        XCTAssertNil(testDue(r))
        XCTAssertEqual(r.object(TestDue.laterKey)?.string("until"), c.laterUntil)
        XCTAssertEqual(Day.weekdayMon0(c.laterUntil), 0, "a block starts on a Monday")
    }

    func testAddPutsTheTestFirstOnThatDay() {
        var r = bag(easyWeek)
        let c = testDue(r)!
        let w = c.add(records: r, content: Self.content)
        XCTAssertTrue(w.contains { $0.key == "planned_session:2026-06-22" }, "the mirror follows")
        apply(w, &r)
        let ex = r.object("weekplan:2026-06-22:am")!.object("details")!.objects("exercises")!
        XCTAssertEqual(ex[0].string("name"), "Back Squat")
        XCTAssertEqual(ex[0].bool("isTest"), true)
        XCTAssertEqual(ex[0].number("sets"), 1)
        XCTAssertEqual(ex[0].number("repLow"), 3)
        XCTAssertEqual(ex.filter { $0.string("name") == "Back Squat" }.count, 1, "in place of the usual squat sets")
        // Three reps at the best estimated max lately (112.5 × 3 eight weeks ago is not in the last three).
        let kg = ex[0].number("coachKg")!
        XCTAssertEqual(kg.truncatingRemainder(dividingBy: 2.5), 0)
        XCTAssertGreaterThan(kg, 100)
        // Added: the card goes; the log sheet on that day aims at the test's weight.
        XCTAssertNil(testDue(r))
        let mon = AppDay(today: "2026-06-22", nowMs: Self.day.nowMs + 5 * 864e5, timeZone: Self.day.timeZone)
        let sheet = LogSheet(Today(day: mon, records: r, content: Self.content))
        XCTAssertEqual(sheet.lifts[0].sets.count, 1)
        XCTAssertEqual(sheet.lifts[0].sets[0].weight, kg)
    }

    func testMostTrainedLiftWithoutALiftGoal() {
        var r = bag(easyWeek)
        for k in r.keys where k.hasPrefix("goals:") { r.set(k, nil) }
        let lift = TestDue.pickLift(day: Self.day, records: r, sessions: r.keys(prefix: "training:").compactMap { r.object($0) }.filter { $0.string("type") == "strength" })
        XCTAssertEqual(lift, "Back Squat")
    }
}
