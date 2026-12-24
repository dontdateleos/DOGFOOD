import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The fewer-taps changes on the made-up sample (TrainTests' frozen day). */
final class FewerTapsTests: XCTestCase {
    // Item 2: a finished lift's one-line result; the full card only for a new best.
    func testLiftResultLine() throws {
        var l = LogSheet(TrainTests.today)
        for i in l.lifts[0].sets.indices { l.lifts[0].sets[i].done = true }
        let s = try XCTUnwrap(LiftSummary(l, lift: 0))
        XCTAssertTrue(s.line.hasPrefix("\(l.lifts[0].sets.count)\u{00D7}"), s.line)
        XCTAssertTrue(s.line.contains(" vs last") || s.line.hasSuffix(" kg"), s.line)
        // Made-up lift: 3 × 5 at 100 kg after 97.5 kg last time.
        var lift = l.lifts[0]
        lift.sets = [LogSheet.SetRow(reps: 5, weight: 100, done: true), LogSheet.SetRow(reps: 5, weight: 100, done: true), LogSheet.SetRow(reps: 5, weight: 100, done: true)]
        lift.lastWeight = [97.5]; lift.lastReps = [5, 5, 5]
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: false, volumeDelta: 37.5, vsLast: "+38"), "3\u{00D7}5 \u{00B7} +2.5 kg vs last")
        lift.lastWeight = [100]
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: false, volumeDelta: 0, vsLast: "+0"), "3\u{00D7}5 \u{00B7} same as last")
        lift.lastWeight = []; lift.sets[2].reps = 4
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: false, volumeDelta: nil, vsLast: "\u{2013}"), "3 sets \u{00B7} 100 kg")
        lift.sets = [LogSheet.SetRow(reps: 12, weight: nil, done: true), LogSheet.SetRow(reps: 12, weight: nil, done: true)]
        XCTAssertEqual(LiftSummary.resultLine(lift, byReps: true, volumeDelta: 4, vsLast: "+4"), "2\u{00D7}12 \u{00B7} +4 reps vs last")
    }

    func testLiftSetBest() {
        let l = LogSheet(TrainTests.today)
        var lift = l.lifts[0]
        let best = LogSheet.bestKg(lift.name, records: TrainTests.records, before: "2026-06-17")
        XCTAssertGreaterThan(best, 0)
        lift.sets = [LogSheet.SetRow(reps: 5, weight: best, done: true)]
        XCTAssertFalse(LogSheet.liftSetBest(lift, records: TrainTests.records, before: "2026-06-17"))
        lift.sets.append(LogSheet.SetRow(reps: 3, weight: best + 2.5, done: false))
        XCTAssertFalse(LogSheet.liftSetBest(lift, records: TrainTests.records, before: "2026-06-17"))
        lift.sets[1].done = true
        XCTAssertTrue(LogSheet.liftSetBest(lift, records: TrainTests.records, before: "2026-06-17"))
    }

    // Item 3: one change fills the later sets not yet ticked.
    func testSetValueFillsLaterUnticked() {
        var l = LogSheet(TrainTests.today)
        l.lifts[1].sets = [LogSheet.SetRow(reps: 8, weight: 40, done: true), LogSheet.SetRow(reps: 8, weight: 40, done: false),
                           LogSheet.SetRow(reps: 8, weight: 40, done: true), LogSheet.SetRow(reps: 8, weight: 40, done: false)]
        l.setValue(lift: 1, set: 1, field: "kg", 42.5)
        XCTAssertEqual(l.lifts[1].sets.map(\.weight), [40, 42.5, 40, 42.5])
        l.setValue(lift: 1, set: 0, field: "reps", 6)
        XCTAssertEqual(l.lifts[1].sets.map(\.reps), [6, 6, 8, 6])
        // A warm-up set fills only warm-up sets.
        var w = LogSheet.SetRow(reps: 5, weight: 20, done: false); w.warm = true
        l.lifts[1].sets.insert(w, at: 0)
        l.setValue(lift: 1, set: 0, field: "kg", 25)
        XCTAssertEqual(l.lifts[1].sets.map(\.weight), [25, 40, 42.5, 40, 42.5])
        // Out of range: nothing.
        l.setValue(lift: 9, set: 0, field: "kg", 1)
        l.setValue(lift: 1, set: 9, field: "kg", 1)
        XCTAssertEqual(l.lifts[1].sets.count, 5)
    }

    func testKgWheel() {
        var l = LogSheet(TrainTests.today)
        let w = l.kgWheel(lift: 0)
        XCTAssertEqual(w.step, l.plateJump)
        XCTAssertEqual(w.unit, "kg")
        XCTAssertGreaterThanOrEqual(w.max, 200)
        XCTAssertEqual(w.label(w.start("107.5")), "107.5")
        l.lifts[0].sets[0].weight = 180
        XCTAssertEqual(l.kgWheel(lift: 0).max, 360)
        // A weight off the plate steps gets a finer wheel, so it stays as it is.
        l.lifts[0].sets[0].weight = 33.75
        let fine = l.kgWheel(lift: 0)
        XCTAssertEqual(fine.step, 1.25)
        XCTAssertEqual(fine.label(fine.start("33.75")), "33.75")
        l.lifts[0].sets[0].weight = 33.3
        XCTAssertEqual(l.kgWheel(lift: 0).step, 0.25)
    }

    /// A weight between the wheel's steps, typed.
    func testTypedWeight() {
        var l = LogSheet(TrainTests.today)
        let w = l.kgWheel(lift: 0)
        XCTAssertEqual(w.typed("41.3"), "41.3")
        XCTAssertEqual(w.typed(" 41,35 "), "41.35")
        XCTAssertEqual(w.typed("60.0"), "60")
        XCTAssertEqual(w.typed("0"), "0")
        XCTAssertEqual(w.typed("41.337"), "41.34")
        for bad in ["", ".", "abc", "-5", "1025", "1e9"] { XCTAssertNil(w.typed(bad), bad) }
        XCTAssertNil(l.repsWheel(lift: 0).typed("5"))
        // Into the set and the ones after it, and kept when the wheel opens on it again.
        l.setValue(lift: 0, set: 0, field: "kg", l.units.kg(fromInput: "41.3"))
        XCTAssertEqual(l.lifts[0].sets[0].weight, 41.3)
        XCTAssertEqual(l.units.weightNumber(41.3), "41.3")
        // In lb it reads back as it was typed.
        let lb = Units(lb: true)
        let kg = lb.kg(fromInput: w.typed("91.3")!)!
        XCTAssertEqual(lb.weightNumber(kg), "91.3")
    }

    // Item 6: Plan the week saves the setup as it changes; Generate only replans.
    func testProgramSetupSavesAsItChanges() {
        var recs = BuildTrackTests.records
        let day = BuildTrackTests.day
        var p = ProgramSetup(day: day, records: recs, content: BuildTrackTests.content)
        for w in p.saveWrites(day: day, records: recs) { recs.set(w.key, w.value) }
        XCTAssertTrue(p.saveWrites(day: day, records: recs).isEmpty)
        p.days = ["Mon", "Tue", "Fri"]
        p.sessionLength = "30"
        let w = p.saveWrites(day: day, records: recs)
        XCTAssertEqual(w.map(\.key), ["settings:trainingSetup"])
        XCTAssertEqual(w[0].value?.object?.strings("availableDays"), ["Mon", "Tue", "Fri"])
        XCTAssertEqual(w[0].value?.object?.string("sessionLength"), "30")
        for x in w { recs.set(x.key, x.value) }
        XCTAssertEqual(ProgramSetup(day: day, records: recs, content: BuildTrackTests.content).days, ["Mon", "Tue", "Fri"])
        p.deload.toggle()
        let d = p.saveWrites(day: day, records: recs)
        XCTAssertEqual(d.map(\.key), ["weekmeta:2026-06-15"])
        XCTAssertEqual(d[0].value?.object?.bool("deload"), p.deload)
        // No weekplan is written by a save.
        XCTAssertFalse(d.contains { $0.key.hasPrefix("weekplan:") })
    }

    // Item 8: Progress' Edit opens the log sheet on the session, and its save replaces that record.
    func testPastSessionEditsInPlace() throws {
        var recs = TrainTests.records
        let key = "training:2026-06-04:s13"
        // No plan kept for that day: still the log sheet (EditInPlaceTests seeds it from the session).
        XCTAssertEqual(WorkoutPage.logTarget(records: recs, key: key)?.slot, "am")
        // A made-up plan for the slot holding both logged lifts, and a made-up duration and heart rate.
        func ex(_ n: String) -> JSONValue { .object(JSONObject([("name", .string(n)), ("sets", .number(3)), ("repLow", .number(5)), ("repHigh", .number(8))])) }
        recs.set("weekplan:2026-06-04:am", .object(JSONObject([("type", .string("strength")),
            ("details", .object(JSONObject([("workoutTag", .string("legs")), ("exercises", .array([ex("Back Squat"), ex("Romanian Deadlift")]))])))])))
        var old = try XCTUnwrap(recs.object(key))
        old["durationMin"] = .number(52); old["avgHR"] = .number(131)
        recs.set(key, .object(old))
        let t = try XCTUnwrap(WorkoutPage.logTarget(records: recs, key: key))
        XCTAssertEqual(t.date, "2026-06-04"); XCTAssertEqual(t.slot, "am"); XCTAssertEqual(t.type, "strength")
        let day = AppDay(today: t.date, nowMs: TrainTests.day.nowMs, timeZone: TrainTests.day.timeZone)
        let today = Today(day: day, records: recs, content: TrainTests.content, sessionType: t.type, slot: t.slot)
        XCTAssertEqual(today.loggedKey, key)
        var sheet = LogSheet(today)
        XCTAssertEqual(sheet.lifts.map(\.name), ["Back Squat", "Romanian Deadlift"])
        XCTAssertEqual(sheet.lifts[0].sets.map(\.weight), [105, 105, 105, 105])
        sheet.setValue(lift: 0, set: 0, field: "kg", 107.5)
        let writes = sheet.saveRecords(nowMs: TrainTests.day.nowMs)
        XCTAssertEqual(writes.filter { $0.key.hasPrefix("training:") }.map(\.key), [key])
        let saved = try XCTUnwrap(writes.first { $0.key == key }?.value?.object)
        XCTAssertEqual(saved.number("timestamp"), 1780522200000)
        XCTAssertEqual(saved.number("durationMin"), 52)
        XCTAssertEqual(saved.number("avgHR"), 131)
        XCTAssertEqual(saved.objects("exercises")?.first?.number("weight"), 107.5)
        // A lift the plan does not hold, another kind planned in the slot, a run: the sheet all the same.
        var other = recs
        other.set("weekplan:2026-06-04:am", .object(JSONObject([("type", .string("strength")), ("details", .object(JSONObject([("exercises", .array([ex("Back Squat")]))])))])))
        XCTAssertNotNil(WorkoutPage.logTarget(records: other, key: key))
        other.set("weekplan:2026-06-04:am", .object(JSONObject([("type", .string("run"))])))
        XCTAssertNotNil(WorkoutPage.logTarget(records: other, key: key))
        let run = try XCTUnwrap(WorkoutPage.logTarget(records: recs, key: "training:2026-06-14:1781386200000"))
        XCTAssertEqual([run.date, run.slot, run.type], ["2026-06-14", "pm", "run"])
        // Not a saved session: nothing to edit.
        XCTAssertNil(WorkoutPage.logTarget(records: recs, key: "weekplan:2026-06-19:am"))
        XCTAssertNil(WorkoutPage.logTarget(records: recs, key: "training:2026-01-01:nope"))
    }

    // Item 13: Practise on a mobility skill opens the stretch log on its current rung.
    func testSkillPracticeRow() throws {
        let recs = TrainTests.records, c = TrainTests.content
        let row = try XCTUnwrap(SkillPractice.row(skill: "deepsquat", category: "mobility", records: recs, today: "2026-06-17", content: c))
        XCTAssertEqual(row.string("skill"), "deepsquat")
        XCTAssertEqual(row.string("skillLabel"), "Deep Squat")
        XCTAssertEqual(row.number("levelIndex"), 2)   // the sample's goals: L3
        XCTAssertEqual(row.string("name"), "Unassisted deep squat")
        XCTAssertGreaterThan(row.number("sets") ?? 0, 0)
        XCTAssertNil(SkillPractice.row(skill: "pullup", category: "exercise", records: recs, today: "2026-06-17", content: c))
        XCTAssertNil(SkillPractice.row(skill: "nope", category: "mobility", records: recs, today: "2026-06-17", content: c))
        // A skill with no goal starts at its first rung.
        let pike = try XCTUnwrap(SkillPractice.row(skill: "pike", category: "mobility", records: recs, today: "2026-06-17", content: c))
        XCTAssertEqual(pike.number("levelIndex"), 0)
        XCTAssertEqual(pike.number("holdSeconds"), 60)
        XCTAssertEqual(pike.number("sets"), 2)
    }

    func testSkillPracticeDose() {
        let a = SkillPractice.dose("2x30-60s each side")
        XCTAssertEqual(a.sets, 2); XCTAssertEqual(a.hold, 60); XCTAssertNil(a.reps); XCTAssertTrue(a.perSide)
        let b = SkillPractice.dose("2-3x6-8 loaded Cossack")
        XCTAssertEqual(b.sets, 3); XCTAssertNil(b.hold); XCTAssertEqual(b.reps, 8); XCTAssertFalse(b.perSide)
        let c = SkillPractice.dose("2-3 controlled reps")
        XCTAssertEqual(c.sets, 3); XCTAssertNil(c.reps); XCTAssertEqual(c.hold, 30)   // neither read: the fallback, as the planner
        let d = SkillPractice.dose(nil)
        XCTAssertEqual(d.sets, 3); XCTAssertEqual(d.hold, 30)
    }

    func testSkillPracticeSlotAndSeed() throws {
        var recs = TrainTests.records
        let today = "2026-06-17"
        // The sample's Wednesday: a lift session in the morning, nothing in the evening.
        XCTAssertEqual(recs.object("weekplan:\(today):am")?.string("type"), "strength")
        XCTAssertEqual(SkillPractice.slot(records: recs, today: today), recs["weekplan:\(today):pm"] == nil ? "pm" : nil)
        recs.set("weekplan:\(today):pm", .object(JSONObject([("type", .string("run"))])))
        XCTAssertNil(SkillPractice.slot(records: recs, today: today))
        recs.set("weekplan:\(today):pm", .object(JSONObject([("type", .string("mobility")), ("details", .object(JSONObject([("stretches", .array([]))])))])))
        XCTAssertEqual(SkillPractice.slot(records: recs, today: today), "pm")
        recs.set("training:\(today):pmx", .object(JSONObject([("date", .string(today)), ("slot", .string("pm")), ("type", .string("mobility"))])))
        XCTAssertNil(SkillPractice.slot(records: recs, today: today))
        // Seeded: the rung's row first; saved with a tick, it logs that skill's hold.
        recs.set("training:\(today):pmx", nil)
        let t = Today(day: TrainTests.day, records: recs, content: TrainTests.content, sessionType: "mobility", slot: "pm")
        var log = StretchLog(t)
        let row = try XCTUnwrap(SkillPractice.row(skill: "pike", category: "mobility", records: recs, today: today, content: TrainTests.content))
        log.seed(row)
        XCTAssertEqual(log.rows.first?.skill?.string("skill"), "pike")
        let n = log.rows.count
        log.seed(row)
        XCTAssertEqual(log.rows.count, n)
        log.toggleTick(0, 0)
        let saved = log.save(nowMs: TrainTests.day.nowMs)
        XCTAssertTrue(saved.logged)
        let session = try XCTUnwrap(saved.writes.first { $0.key.hasPrefix("training:") }?.value?.object)
        XCTAssertEqual(session.objects("stretches")?.first?.string("skill"), "pike")
        // The one tick is all the sets asked for (the web counted one).
        XCTAssertEqual(session.objects("stretches")?.first?.number("sets"), row.number("sets"))
        XCTAssertEqual(session.number("totalHoldSeconds"), 60 * (row.number("sets") ?? 0))
    }
}
