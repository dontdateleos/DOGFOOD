import XCTest
import Engine
import StoreCore
@testable import AppCore

/* Plan's second group of features (docs/swift/FEATURES-2.md, Plan): a length for each day, a locked
   day, a replan seen before it is taken, the safe long run, the race countdown and the question
   after a race. Made-up records only. */
final class PlanGroupTests: XCTestCase {
    static let content = RecoverFuelTests.content
    // Wednesday.
    static let day = PlanTabTests.day
    static func bag(_ m: [String: String]) -> RecordBag { PlanTabTests.bag(m) }
    static func apply(_ w: [RecordWrite], _ b: inout RecordBag) { PlanTabTests.apply(w, &b) }
    static func plan(_ b: RecordBag) -> [String: JSONValue] { PlanTabTests.plan(b) }
    static let squat = #"{"type":"hypertrophy","role":"main"}"#
    static func minutes(_ b: RecordBag, _ key: String, len: Double) -> Double? {
        guard let v = b[key], let blk = RecordBag.decode(v, as: Block.self) else { return nil }
        return TimeEstimate.estimate(blk, sessionLength: len, library: content.library)
    }

    // MARK: O. A length for each day

    func testLengthsOffPlanTheWeekAsBefore() {
        let plain = PlanTabTests.planned(goal: Self.squat)
        // Switched off, with choices left from before: nothing reads them.
        let off = PlanTabTests.planned(goal: Self.squat, setup: #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60","perDayLength":false,"dayLengths":{"Mon":"30","Wed":"30","Fri":"90","Sun":"90"}}"#)
        XCTAssertEqual(Self.plan(plain), Self.plan(off))
        // Switched on with every day at the one length: the same plan again.
        let same = PlanTabTests.planned(goal: Self.squat, setup: #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60","perDayLength":true,"dayLengths":{"Mon":"60","Wed":"60","Fri":"60","Sun":"60"}}"#)
        XCTAssertEqual(Self.plan(plain), Self.plan(same))
        // The setup as the page opens it: off, and saving it writes neither field.
        let s = ProgramSetup(day: Self.day, records: plain, content: Self.content)
        XCTAssertFalse(s.perDay)
        XCTAssertNil(s.setupRecord(plain).object?["perDayLength"]); XCTAssertNil(s.setupRecord(plain).object?["dayLengths"])
        XCTAssertEqual(s.summary, "4 days \u{00B7} ~60 min")
    }

    func testEachDayFitsItsOwnLength() throws {
        var b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#])
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content)
        s.weeks = 2
        s.setPerDay(true)
        XCTAssertEqual(s.dayRows.map(\.length), ["60", "60", "60", "60"], "each day starts at the one length")
        s.dayLengths["Mon"] = "30"; s.dayLengths["Fri"] = "90"
        Self.apply(s.saveWrites(day: Self.day, records: b), &b)
        let rec = try XCTUnwrap(b.object("settings:trainingSetup"))
        XCTAssertEqual(rec.bool("perDayLength"), true); XCTAssertEqual(rec.object("dayLengths")?.string("Mon"), "30")
        XCTAssertEqual(rec.string("sessionLength"), "60", "the one length is kept for when it is switched off")
        XCTAssertEqual(ProgramSetup(day: Self.day, records: b, content: Self.content).summary, "4 days \u{00B7} 30 to 90 min")
        Self.apply(s.generate(day: Self.day, records: b, content: Self.content).writes, &b)
        // Wednesday 60 and Friday 90 this week, Monday 30 the next.
        let mon = "weekplan:2026-06-22:am", wed = "weekplan:2026-06-17:am", fri = "weekplan:2026-06-19:am"
        let m30 = try XCTUnwrap(Self.minutes(b, mon, len: 30)), m60 = try XCTUnwrap(Self.minutes(b, wed, len: 60)), m90 = try XCTUnwrap(Self.minutes(b, fri, len: 90))
        XCTAssertLessThanOrEqual(m30, 35); XCTAssertLessThanOrEqual(m60, 65); XCTAssertLessThanOrEqual(m90, 95)
        XCTAssertLessThan(m30, m60); XCTAssertLessThan(m60, m90)
        func lifts(_ k: String) -> Int { b.object(k)?.object("details")?.objects("exercises")?.count ?? 0 }
        XCTAssertLessThan(lifts(mon), lifts(fri))
        // The same week on one length of 60 gives Monday more than its 30 minutes.
        let one = PlanTabTests.planned(goal: Self.squat)
        XCTAssertGreaterThan(try XCTUnwrap(Self.minutes(one, mon, len: 60)), 40)
        // What the app shows and rests by is the day's length too.
        XCTAssertEqual(DayLength.minutes(on: "2026-06-22", records: b), 30); XCTAssertEqual(DayLength.minutes(on: "2026-06-26", records: b), 90)
        XCTAssertEqual(DayLength.minutes(on: "2026-06-23", records: b), 60, "a day with no length of its own has the one length")
        // Switched off again: the one length for every day, the choices kept.
        var t = ProgramSetup(day: Self.day, records: b, content: Self.content); t.setPerDay(false)
        Self.apply(t.saveWrites(day: Self.day, records: b), &b)
        XCTAssertEqual(DayLength.minutes(on: "2026-06-22", records: b), 60)
        XCTAssertEqual(b.object("settings:trainingSetup")?.object("dayLengths")?.string("Fri"), "90")
    }

    // MARK: L. Lock a day

    func testALockedDayIsKeptByReplanRebalanceAndClear() throws {
        var b = PlanTabTests.planned()
        let fri = "2026-06-19"
        let key = try XCTUnwrap(b.keys(prefix: "weekplan:\(fri)").first)
        let lock = PlanLock.toggle(fri, day: Self.day, records: b)
        XCTAssertFalse(lock.refused); XCTAssertTrue(lock.locked); XCTAssertEqual(lock.message, "Friday locked. A replan leaves it.")
        Self.apply(lock.writes, &b)
        let held = b[key]
        XCTAssertEqual(b.object(key)?.object("details")?.bool("locked"), true)
        XCTAssertTrue(PlannedWeek(day: Self.day, records: b).days[4].locked)
        // A replan from other goals.
        var goals = Goals.board(day: Self.day, records: b); goals[0].type = "hypertrophy"; goals[0].targetWeight = nil; goals[0].targetExercise = ""
        let r = GoalSave.save(goals, day: Self.day, records: b, content: Self.content)
        XCTAssertGreaterThan(r.rebuilt, 0)
        var after = b; Self.apply(r.writes, &after)
        XCTAssertEqual(after[key], held)
        // Rebalance.
        let rb = ProgramMore.rebalance(day: Self.day, records: b, content: Self.content)
        var moved = b; Self.apply(rb.writes, &moved)
        XCTAssertEqual(moved[key], held)
        // Clear everything.
        let cl = ProgramMore.clearAll(day: Self.day, records: b, content: Self.content)
        var cleared = b; Self.apply(cl.writes, &cleared)
        XCTAssertEqual(cleared[key], held); XCTAssertTrue(cl.message.contains("Locked days stay"))
        XCTAssertEqual(Self.plan(cleared).keys.filter { $0 >= "weekplan:2026-06-17" }.count, 1)
        // Held again: unlocked, the mark gone.
        let un = PlanLock.toggle(fri, day: Self.day, records: b)
        XCTAssertFalse(un.locked); Self.apply(un.writes, &b)
        XCTAssertNil(b.object(key)?.object("details")?["locked"])
        XCTAssertFalse(PlannedWeek(day: Self.day, records: b).days[4].locked)
    }

    func testOnlyAnOpenPlannedDayLocks() {
        var b = PlanTabTests.planned()
        XCTAssertTrue(PlanLock.toggle("2026-06-18", day: Self.day, records: b).refused, "nothing planned on Thursday")
        XCTAssertEqual(PlanLock.toggle("2026-06-18", day: Self.day, records: b).message, "Nothing is planned on Thursday to lock.")
        XCTAssertTrue(PlanLock.toggle("2026-06-15", day: Self.day, records: b).refused, "a day gone by")
        b.set("training:2026-06-17:1", try! JSONParser.parse(#"{"date":"2026-06-17","type":"strength","exercises":[{"name":"Back Squat","sets":[{"weight":100,"reps":5}]}]}"#))
        let done = PlanLock.toggle("2026-06-17", day: Self.day, records: b)
        XCTAssertTrue(done.refused); XCTAssertEqual(done.message, "Wednesday is done, so it stays as it is.")
        XCTAssertTrue(done.writes.isEmpty)
    }

    // MARK: K. A replan seen first

    func testThePreviewSaysWhatAReplanWouldDoAndWritesNothing() throws {
        var b = PlanTabTests.planned(weeks: 2)
        XCTAssertTrue(ProgramSetup(day: Self.day, records: b, content: Self.content).generate(day: Self.day, records: b, content: Self.content).full, "a full week offers a replan")
        // Friday moved to Saturday (yours), next Wednesday a coach's, Sunday locked.
        let mv = TrainMore.moveDay("2026-06-19", to: "2026-06-20", day: Self.day, records: b, content: Self.content)
        Self.apply(mv.writes, &b)
        Self.apply(PlanLock.toggle("2026-06-21", day: Self.day, records: b).writes, &b)
        let before = b
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content)
        s.days = ["Mon", "Tue", "Thu", "Sat"]
        let g = s.replan(day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(g.failed)
        let pv = ReplanPreview(day: Self.day, records: b, writes: g.writes)
        XCTAssertEqual(b.keys.sorted().map { "\($0)=\(String(describing: b[$0]))" }, before.keys.sorted().map { "\($0)=\(String(describing: before[$0]))" }, "seeing it writes nothing")
        // What it says is what taking it does.
        var after = b; Self.apply(g.writes, &after)
        XCTAssertEqual(pv.rows.map(\.date), ["2026-06-17", "2026-06-18", "2026-06-19", "2026-06-20", "2026-06-21"])
        for r in pv.rows + pv.later {
            XCTAssertEqual(r.changed, ReplanPreview.read(r.date, b).sig != ReplanPreview.read(r.date, after).sig, r.date)
            XCTAssertEqual(r.was, ReplanPreview.read(r.date, b).words)
            XCTAssertTrue(r.willBe.hasPrefix(ReplanPreview.read(r.date, after).words))
        }
        XCTAssertGreaterThan(pv.changed, 0)
        XCTAssertEqual(pv.changed, (pv.rows + pv.later).filter(\.changed).count)
        XCTAssertEqual(pv.headline, "\(pv.changed) day\(pv.changed == 1 ? " changes" : "s change"). Nothing is saved yet.")
        // Thursday was rest and is now a day you train.
        let thu = try XCTUnwrap(pv.rows.first { $0.date == "2026-06-18" })
        XCTAssertEqual(thu.was, "Rest"); XCTAssertTrue(thu.changed); XCTAssertNotEqual(thu.willBe, "Rest")
        // Saturday (moved) and Sunday (locked) are listed and do not change.
        for d in ["2026-06-20", "2026-06-21"] { XCTAssertEqual(pv.rows.first { $0.date == d }?.changed, false, d) }
        XCTAssertTrue(pv.later.allSatisfy { $0.date > "2026-06-21" && $0.changed })
        XCTAssertFalse(pv.later.isEmpty, "next week changes too")
        XCTAssertTrue(pv.kept.contains("Locked: Sunday stays as it is."), "\(pv.kept)")
        XCTAssertTrue(pv.kept.contains("Your Saturday session stays where you put it."), "\(pv.kept)")
        // Keep what I have: the writes dropped, nothing differs.
        XCTAssertEqual(ReplanPreview(day: Self.day, records: b, writes: []).changed, 0)
        XCTAssertEqual(ReplanPreview(day: Self.day, records: b, writes: []).headline, "No day changes. Nothing is saved yet.")
    }

    func testAGoalSaveHoldsThePlanApartFromTheGoals() {
        let b = PlanTabTests.planned()
        var goals = Goals.board(day: Self.day, records: b); goals[0].type = "hypertrophy"; goals[0].targetWeight = nil; goals[0].targetExercise = ""
        let r = GoalSave.save(goals, day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(r.goalWrites.map(\.key), ["goals:2026-06-17"])
        XCTAssertFalse(r.planWrites.isEmpty); XCTAssertFalse(r.planWrites.contains { $0.key.hasPrefix("goals:") })
        XCTAssertEqual(r.goalWrites.count + r.planWrites.count, r.writes.count)
        let pv = ReplanPreview(day: Self.day, records: b, writes: r.planWrites)
        XCTAssertGreaterThan(pv.changed, 0)
        // The same goals again: nothing to see first.
        let same = GoalSave.save(Goals.board(day: Self.day, records: b), day: Self.day, records: b, content: Self.content)
        XCTAssertTrue(same.planWrites.isEmpty)
    }
}
