import XCTest
import StoreCore
import Engine
@testable import AppCore

/* A missed session's new day, Not feeling 100%, and planned runs as the watch takes them (made-up sample:
   today is Wednesday 17 June, full body; Friday an easy run, Saturday a match; full body on Mon 22 and Fri 26). */
final class EaseOffTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    /// Today's session not begun (the sample has four sets in).
    static let records: RecordBag = { var r = RecoverFuelTests.records; for k in ["logging:2026-06-17", "logdraft:2026-06-17:am"] { r.set(k, nil) }; return r }()
    private func week(_ r: RecordBag) -> TrainWeek { TrainWeek(day: Self.day, records: r, content: Self.content) }
    private func after(_ w: [RecordWrite], _ r: RecordBag) -> RecordBag { var b = r; for x in w { b.set(x.key, x.value) }; return b }
    private func at(_ d: String) -> AppDay { AppDay(today: d, nowMs: Self.day.nowMs + Double(Day.between(Self.day.today, d)) * 864e5, timeZone: Self.day.timeZone) }
    private func sets(_ r: RecordBag, _ d: String) -> Double { (r.object("weekplan:\(d):am")?.object("details")?.objects("exercises") ?? []).reduce(0) { $0 + ($1.number("sets") ?? 0) } }

    // MARK: missed

    func testAMissedSessionIsOfferedItsNextGoodDay() throws {
        let r = after(EaseDemo.missed(records: Self.records, day: Self.day), Self.records)
        let m = try XCTUnwrap(MissedSession.find(day: Self.day, records: r))
        XCTAssertEqual(m.kicker, "Missed on Monday")
        XCTAssertEqual(m.headline, "Lower body fits on Thursday")
        let o = m.move(records: r), moved = after(o.writes, r)
        XCTAssertEqual(o.message, "Lower body moved to Thursday")
        XCTAssertEqual(week(moved).sessions(on: "2026-06-18").map(\.short), ["Lower"])
        XCTAssertTrue(week(moved).sessions(on: "2026-06-15").isEmpty)
        XCTAssertNil(MissedSession.find(day: Self.day, records: moved))
        let back = after(LogSheet.restoreWeek(o.undo, records: moved), moved)
        XCTAssertEqual(MissedSession.find(day: Self.day, records: back), m)
        // Let it go: still missed, never asked again.
        let left = after(m.leave(records: r).writes, r)
        XCTAssertNil(MissedSession.find(day: Self.day, records: left))
        XCTAssertEqual(week(left).sessions(on: "2026-06-15").first?.state, .missed)
    }

    func testNoDayIsOfferedNextToTheSameMuscles() throws {
        // Full body missed: Thursday is after today's full body, Sunday before Monday's.
        var r = after(EaseDemo.missed(records: Self.records, day: Self.day), Self.records)
        var b = try XCTUnwrap(r.object("weekplan:2026-06-15:am")), d = try XCTUnwrap(b.object("details"))
        d["workoutTag"] = .string("full_body"); b["details"] = .object(d); r.set("weekplan:2026-06-15:am", .object(b))
        XCTAssertNil(MissedSession.find(day: Self.day, records: r))
        // Legs the day before the match are out too, and a day off is no free day.
        d["workoutTag"] = .string("lower"); b["details"] = .object(d); r.set("weekplan:2026-06-15:am", .object(b))
        r.set("weekplan:2026-06-19:am", nil); r.set("weekplan:2026-06-22:am", nil)
        let off = ProgramMore.dayOff("2026-06-18", nowMs: 0); r.set(off.key, off.value)
        XCTAssertEqual(MissedSession.find(day: Self.day, records: r)?.to, "2026-06-21")
        XCTAssertNil(MissedSession.find(day: Self.day, records: Self.records), "nothing was missed")
    }

    func testAMissedMatchIsNotMoved() {
        var r = Self.records
        r.set("training:2026-06-15:1781472600000", nil)
        r.set("weekplan:2026-06-15:am", r["weekplan:2026-06-20:am"])
        XCTAssertNil(MissedSession.find(day: Self.day, records: r))
    }

    func testNothingHardTheDayBeforeARace() {
        var r = after(EaseDemo.missed(records: Self.records, day: Self.day), Self.records)
        r.set("weekplan:2026-06-19:am", .object(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("runType", .string("race")), ("distanceKm", .number(21))])))])))
        r.set("weekplan:2026-06-20:am", nil); r.set("weekplan:2026-06-22:am", nil)
        XCTAssertEqual(MissedSession.find(day: Self.day, records: r)?.to, "2026-06-21")   // Friday is the race, Saturday the day after it
    }

    // MARK: not feeling 100%

    func testANewerPlanIsNeverPlannedOver() throws {
        let r = after(EaseOff.plan(.away, days: 7, day: Self.day, records: Self.records, content: Self.content).writes, Self.records)
        // Clear plan while away: what it cleared, and what being away took off, stay gone.
        let c = after(ProgramMore.clearAll(day: Self.day, records: r, content: Self.content).writes, r)
        let o = try XCTUnwrap(EaseOff.better(day: at("2026-06-19"), records: c, content: Self.content)), b = after(o.writes, c)
        XCTAssertTrue(b.keys(prefix: "weekplan:").filter { $0 >= "weekplan:2026-06-19" }.isEmpty)
        XCTAssertNil(b["dayoff:2026-06-20"])
        XCTAssertEqual(o.message, "Back. Your days off are free to plan again")
        // Undo of Clear plan brings the lot back.
        let u = after(ProgramMore.clearAll(day: Self.day, records: r, content: Self.content).undo, c)
        XCTAssertEqual(u[EaseOff.key], r[EaseOff.key])
    }

    func testTwoMoreDays() throws {
        let r = after(EaseOff.plan(.unwell, days: 2, day: Self.day, records: Self.records, content: Self.content).writes, Self.records)
        // Thursday, still unwell: off until Sunday, and the originals are what comes back.
        let o = try XCTUnwrap(EaseOff.longer(day: at("2026-06-18"), records: r, content: Self.content)), b = after(o.writes, r)
        XCTAssertEqual(o.message, "Resting until Sunday")
        XCTAssertNil(b["weekplan:2026-06-19:am"]); XCTAssertNil(b["weekplan:2026-06-20:am"])
        let full = after(try XCTUnwrap(EaseOff.better(day: at("2026-06-18"), records: b, content: Self.content)).writes, b)
        let all = after(try XCTUnwrap(EaseOff.better(day: at("2026-06-19"), records: full, content: Self.content)).writes, full)
        XCTAssertEqual(all["weekplan:2026-06-20:am"], Self.records["weekplan:2026-06-20:am"])
        XCTAssertEqual(all["weekplan:2026-06-22:am"], Self.records["weekplan:2026-06-22:am"])
        XCTAssertEqual(all["weekplan:2026-06-19:am"], Self.records["weekplan:2026-06-19:am"])
        // Run down is not halved twice.
        let d = after(EaseOff.plan(.rundown, days: 2, day: Self.day, records: Self.records, content: Self.content).writes, Self.records)
        let l = after(try XCTUnwrap(EaseOff.longer(day: Self.day, records: d, content: Self.content)).writes, d)
        XCTAssertEqual(sets(l, "2026-06-17"), sets(d, "2026-06-17"))
    }

    func testAWeekUnwellKeepsTheStreak() {
        var r = RecordBag([])
        for i in 0..<3 { let o = ProgramMore.dayOff("2026-06-\(15 + i)", nowMs: 0); var v = o.value!.object!; v["reason"] = .string("unwell"); r.set(o.key, .object(v)) }
        XCTAssertTrue(RecoverScreen.frozenWeek("2026-06-15", r, [], today: "2026-06-21"))
        r.set("dayoff:2026-06-15", ProgramMore.dayOff("2026-06-15", nowMs: 0).value)
        XCTAssertFalse(RecoverScreen.frozenWeek("2026-06-15", r, [], today: "2026-06-21"))
    }

    func testUnwellRestsThenBuildsBack() throws {
        let p = EaseOff.plan(.unwell, days: 4, day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(p.lines, ["Wed to Sat become rest.", "Monday starts back easy.", "Full sessions again from Wed 24 Jun."])
        let r = after(p.writes, Self.records)
        for d in ["2026-06-17", "2026-06-18", "2026-06-19", "2026-06-20"] {
            XCTAssertTrue(week(r).sessions(on: d).isEmpty, d); XCTAssertNotNil(r["dayoff:\(d)"], d); XCTAssertNil(r["planned_session:\(d)"], d)
        }
        XCTAssertEqual(sets(Self.records, "2026-06-22"), 14)
        XCTAssertEqual(sets(r, "2026-06-22"), 8)
        XCTAssertEqual(r["weekplan:2026-06-24:am"], Self.records["weekplan:2026-06-24:am"])
        let s = try XCTUnwrap(EaseOff.spell(day: Self.day, records: r))
        XCTAssertEqual([s.kicker, s.headline, s.button], ["Unwell", "Resting until Sunday", "I\u{2019}m better"])
        XCTAssertEqual(EaseOff.spell(day: at("2026-06-22"), records: r)?.headline, "Easing back until Wednesday")
        XCTAssertNil(EaseOff.spell(day: at("2026-06-24"), records: r))
        // Undo, and I'm better the same day: everything as it was.
        for w in [LogSheet.restoreWeek(p.outcome.undo, records: r), try XCTUnwrap(EaseOff.better(day: Self.day, records: r, content: Self.content)).writes] {
            let b = after(w, r)
            for k in Set(b.keys(prefix: "") + Self.records.keys(prefix: "")) where !k.hasPrefix("planned_session:") { XCTAssertEqual(b[k], Self.records[k], k) }
        }
    }

    func testBetterEarlyEasesInFirst() throws {
        let r = after(EaseOff.plan(.unwell, days: 4, day: Self.day, records: Self.records, content: Self.content).writes, Self.records)
        // Friday, two days off: Friday's run and Saturday's match are back, the run shorter, until Sunday.
        let fri = at("2026-06-19"), o = try XCTUnwrap(EaseOff.better(day: fri, records: r, content: Self.content))
        XCTAssertEqual(o.message, "Back, and easy until Sunday")
        let b = after(o.writes, r)
        XCTAssertEqual(b.object("weekplan:2026-06-19:am")?.object("details")?.number("distanceKm"), 5)
        XCTAssertEqual(b["weekplan:2026-06-20:am"], Self.records["weekplan:2026-06-20:am"])
        XCTAssertNil(b["dayoff:2026-06-19"]); XCTAssertNotNil(b["dayoff:2026-06-18"], "days gone stay as they were")
        XCTAssertEqual(sets(b, "2026-06-22"), 14)
        XCTAssertEqual(EaseOff.spell(day: fri, records: b)?.button, "Full sessions now")
        let full = after(try XCTUnwrap(EaseOff.better(day: fri, records: b, content: Self.content)).writes, b)
        XCTAssertEqual(full["weekplan:2026-06-19:am"], Self.records["weekplan:2026-06-19:am"])
        XCTAssertNil(EaseOff.spell(day: fri, records: full))
        // One you changed since stays as you made it.
        var mine = b; mine.set("weekplan:2026-06-19:am", nil)
        XCTAssertNil(after(try XCTUnwrap(EaseOff.better(day: fri, records: mine, content: Self.content)).writes, mine)["weekplan:2026-06-19:am"])
    }

    func testRunDownKeepsTheSessionsAndAwayDoesNotEase() throws {
        let p = EaseOff.plan(.rundown, days: 4, day: Self.day, records: Self.records, content: Self.content), r = after(p.writes, Self.records)
        XCTAssertEqual(p.lines, ["Wed to Sat: half the sets, and shorter, easy runs.", "Full sessions again from Sunday."])
        XCTAssertEqual(week(r).cards.count, week(Self.records).cards.count)
        XCTAssertLessThan(sets(r, "2026-06-17"), sets(Self.records, "2026-06-17"))
        XCTAssertEqual(r["weekplan:2026-06-22:am"], Self.records["weekplan:2026-06-22:am"])
        let a = EaseOff.plan(.away, days: 7, day: Self.day, records: Self.records, content: Self.content), ra = after(a.writes, Self.records)
        XCTAssertEqual(a.lines, ["Wed to Tue become rest.", "The plan carries on from Wed 24 Jun."])
        XCTAssertNil(ra["weekplan:2026-06-22:am"])
        XCTAssertEqual(ra["weekplan:2026-06-24:am"], Self.records["weekplan:2026-06-24:am"])
        XCTAssertEqual(EaseOff.spell(day: Self.day, records: ra)?.button, "I\u{2019}m back")
    }

    func testARaceStaysAndATrainedDayIsLeftAlone() {
        var r = Self.records
        r.set("weekplan:2026-06-18:am", .object(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("runType", .string("race")), ("distanceKm", .number(10))])))])))
        r.set("training:2026-06-17:x", .object(JSONObject([("type", .string("strength")), ("date", .string("2026-06-17"))])))
        let p = EaseOff.plan(.unwell, days: 2, day: Self.day, records: r, content: Self.content), b = after(p.writes, r)
        XCTAssertEqual(b["weekplan:2026-06-17:am"], r["weekplan:2026-06-17:am"])
        XCTAssertEqual(b["weekplan:2026-06-18:am"], r["weekplan:2026-06-18:am"])
        XCTAssertNil(b["dayoff:2026-06-18"])
        XCTAssertTrue(p.lines.contains("Your race tomorrow stays."), p.lines.joined(separator: " "))
    }

    // MARK: the watch

    func testPlannedRunsForTheWatch() throws {
        let runs = WatchRun.ahead(day: Self.day, records: Self.records)
        XCTAssertEqual(runs.map(\.date), ["2026-06-19"], "the seventh day on is not sent yet")
        let easy = try XCTUnwrap(runs.first)
        XCTAssertEqual(easy.warmup, .km(1)); XCTAssertEqual(easy.cooldown, .km(1)); XCTAssertEqual(easy.title, "Easy run")
        XCTAssertEqual(easy.steps.count, 1); XCTAssertEqual(easy.steps[0].goal, .km(6.5)); XCTAssertEqual(try XCTUnwrap(easy.steps[0].pace), 6.1886, accuracy: 0.001)
        XCTAssertEqual(WatchRun.ready("2026-06-19", today: Self.day.today), "Ready for Friday")
        func run(_ x: [(String, JSONValue)]) -> WatchRun? { WatchRun.make(JSONObject([("type", .string("run")), ("details", .object(JSONObject(x)))]), date: "2026-06-18", slot: "am") }
        let reps = try XCTUnwrap(run([("runType", .string("interval")), ("reps", .object(JSONObject([("n", .number(5)), ("onSec", .number(180)), ("offSec", .number(120)), ("onPace", .number(4.5)), ("warmKm", .number(2)), ("coolKm", .number(1))])))]))
        XCTAssertEqual(reps.times, 5); XCTAssertEqual(reps.warmup, .km(2))
        XCTAssertEqual(reps.steps, [.init(goal: .seconds(180), pace: 4.5, easy: false), .init(goal: .seconds(120), pace: nil, easy: true)])
        let walk = try XCTUnwrap(run([("walkRun", .bool(true)), ("runIntervalSec", .number(60)), ("walkIntervalSec", .number(90)), ("intervalReps", .number(8))]))
        XCTAssertEqual(walk.warmup, .seconds(300)); XCTAssertEqual(walk.times, 8)
        XCTAssertEqual(run([("runType", .string("easy")), ("distanceKm", .null)])?.steps, [.init(goal: .open, pace: nil, easy: false)])
        XCTAssertEqual(run([("runType", .string("race")), ("distanceKm", .number(10))])?.steps, [.init(goal: .km(10), pace: nil, easy: false)])
    }
}
