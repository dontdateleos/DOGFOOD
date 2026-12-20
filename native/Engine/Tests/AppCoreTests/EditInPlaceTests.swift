import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Progress' Edit opens the log sheet on the saved session, for a lift, a run and a stretch
   session, and Save writes that same record back without losing a field. All on the made-up
   sample (TrainTests' frozen day) with made-up changes. */
final class EditInPlaceTests: XCTestCase {
    static let content = TrainTests.content
    static let liftKey = "training:2026-06-15:1781472600000"      // am, no plan kept for the day
    static let runKey = "training:2026-06-14:1781386200000"       // pm, from the watch
    static let stretchKey = "training:2026-06-13:m1"              // pm, a test row in it

    static func today(_ recs: RecordBag, key: String) throws -> Today {
        let t = try XCTUnwrap(WorkoutPage.logTarget(records: recs, key: key))
        let day = AppDay(today: t.date, nowMs: TrainTests.day.nowMs, timeZone: TrainTests.day.timeZone)
        return Today(day: day, records: recs, content: content, sessionType: t.type, slot: t.slot, editing: key)
    }
    static func trainingKeys(_ w: [RecordWrite]) -> [String] { w.map(\.key).filter { $0.hasPrefix("training:") } }

    // Editing a saved session: "Last time" and "vs last" read the session before it, never itself.
    func testEditComparesWithSessionBefore() throws {
        let recs = TrainTests.records
        let t = try Self.today(recs, key: Self.liftKey)
        let sheet = LogSheet(t)
        let earlier = recs.keys(prefix: "training:").filter { $0 != Self.liftKey }.compactMap { recs.object($0) }
            .filter { $0.string("type") == "strength" && ($0.string("date") ?? "") < "2026-06-15" }
            .filter { ($0.objects("exercises") ?? []).contains { $0.string("name") == "Back Squat" } }
        let h = LogSheet.history("Back Squat", t)
        if earlier.isEmpty { XCTAssertNil(h) } else { XCTAssertNotNil(h) }
        // Without the edited record the history is the same: it was never in it.
        var other = recs; other.set(Self.liftKey, nil)
        XCTAssertEqual(LogSheet.history("Back Squat", Today(day: t.day, records: other, content: Self.content, sessionType: "strength"))?.weight, h?.weight)
        XCTAssertEqual(sheet.lifts[0].lastWeight, h?.weight ?? [])
    }

    // A lift session with no plan: every logged lift on the sheet, ticked as saved.
    func testLiftSeedsFromSessionWithoutPlan() throws {
        let recs = TrainTests.records
        XCTAssertNil(recs["weekplan:2026-06-15:am"])
        let t = try Self.today(recs, key: Self.liftKey)
        XCTAssertEqual(t.editKey, Self.liftKey); XCTAssertEqual(t.loggedKey, Self.liftKey)
        XCTAssertEqual(t.sessionType, "strength"); XCTAssertNil(t.block)
        var sheet = LogSheet(t)
        XCTAssertNil(sheet.watch)
        XCTAssertEqual(sheet.lifts.map(\.name), ["Back Squat", "Farmer Carry"])
        XCTAssertEqual(sheet.lifts[0].sets.map(\.weight), [105, 105, 105, 105])
        XCTAssertEqual(sheet.lifts[0].sets.map(\.reps), [5, 5, 5, 5])
        XCTAssertTrue(sheet.lifts.allSatisfy { $0.sets.allSatisfy(\.done) })
        XCTAssertEqual(sheet.lifts[0].sets.map(\.type), [nil, nil, nil, "f"])
        XCTAssertEqual(sheet.lifts[0].rir, 1)
        XCTAssertEqual(sheet.lifts[1].sets.map(\.weight), [32, 32, 30])
        XCTAssertEqual(sheet.lifts[1].exercise.string("exerciseId"), "farmer_carry")

        // Saved untouched: the record comes back exactly as it was, and nothing else moves.
        let same = sheet.saveRecords(nowMs: TrainTests.day.nowMs, morningScore: 12)
        XCTAssertEqual(Self.trainingKeys(same), [Self.liftKey])
        XCTAssertEqual(same.first { $0.key == Self.liftKey }?.value, recs[Self.liftKey])
        XCTAssertFalse(same.contains { $0.key.hasPrefix("weekplan:") || $0.key.hasPrefix("planned_session:") || $0.key.hasPrefix("logging:") })
        // The day's summary is this session's, so it follows.
        XCTAssertTrue(same.contains { $0.key == "sessionSummary:2026-06-15" })

        // A made-up correction: the first set at 107.5 kg.
        sheet.setValue(lift: 0, set: 0, field: "kg", 107.5)
        let w = sheet.saveRecords(nowMs: TrainTests.day.nowMs, morningScore: 12)
        XCTAssertEqual(Self.trainingKeys(w), [Self.liftKey])
        let old = try XCTUnwrap(recs.object(Self.liftKey))
        let o = try XCTUnwrap(w.first { $0.key == Self.liftKey }?.value?.object)
        XCTAssertEqual(o.keys.prefix(old.keys.count).map { $0 }, old.keys.map { $0 })   // its own order kept
        for k in ["timestamp", "durationMin", "startedAt", "morningScore", "notes", "deload", "workoutTag", "focus", "slot"] {
            XCTAssertEqual(o[k], old[k], k)
        }
        let ex = try XCTUnwrap(o.objects("exercises"))
        XCTAssertEqual(ex.map { $0.string("name") }, ["Back Squat", "Farmer Carry"])
        XCTAssertEqual(ex[0].numbers("weightPerSet"), [107.5, 105, 105, 105])
        XCTAssertEqual(ex[0].string("exerciseId"), "back_squat")
        XCTAssertEqual(ex[0].object("effort")?.number("rir"), 1)
        // The lift not touched stays as saved, its result and all.
        XCTAssertEqual(ex[1], old.objects("exercises")![1])
    }

    // A plan holding only some of the lifts, or a plan of another kind in the slot.
    func testLiftMergesWithPlanAndLeavesOtherPlans() throws {
        var recs = TrainTests.records
        let squat = JSONObject([("name", .string("Back Squat")), ("sets", .number(4)), ("repLow", .number(5)), ("repHigh", .number(5))])
        let lunge = JSONObject([("name", .string("Walking Lunge")), ("sets", .number(3)), ("repLow", .number(8)), ("repHigh", .number(10))])
        recs.set("weekplan:2026-06-15:am", .object(JSONObject([("type", .string("strength")),
            ("details", .object(JSONObject([("workoutTag", .string("lower")), ("exercises", .array([.object(squat), .object(lunge)]))])))])))
        let sheet = LogSheet(try Self.today(recs, key: Self.liftKey))
        // The plan's lifts first (a planned lift not done stays unticked), then the logged lift it lacks.
        XCTAssertEqual(sheet.lifts.map(\.name), ["Back Squat", "Walking Lunge", "Farmer Carry"])
        XCTAssertTrue(sheet.lifts[0].sets.allSatisfy(\.done))
        XCTAssertFalse(sheet.lifts[1].sets.contains(where: \.done))
        XCTAssertTrue(sheet.lifts[2].sets.allSatisfy(\.done))
        let w = sheet.saveRecords(nowMs: TrainTests.day.nowMs)
        XCTAssertEqual(Self.trainingKeys(w), [Self.liftKey])
        let names = w.first { $0.key == Self.liftKey }?.value?.object?.objects("exercises")?.map { $0.string("name") ?? "" } ?? []
        XCTAssertTrue(names.contains("Farmer Carry"), "\(names)")
        XCTAssertTrue(names.contains("Back Squat"))
        // The plan of its own kind follows the session, Farmer Carry with it.
        let plan = w.first { $0.key == "weekplan:2026-06-15:am" }?.value?.object?.object("details")?.objects("exercises")?.map { $0.string("name") ?? "" }
        XCTAssertEqual(plan, ["Back Squat", "Walking Lunge", "Farmer Carry"])

        // A run planned in that slot now: the sheet is still the lifts, and the run plan is left alone.
        recs.set("weekplan:2026-06-15:am", .object(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("distanceKm", .number(5))])))])))
        let t = try Self.today(recs, key: Self.liftKey)
        XCTAssertEqual(t.sessionType, "strength"); XCTAssertNil(t.block)
        let s2 = LogSheet(t)
        XCTAssertEqual(s2.lifts.map(\.name), ["Back Squat", "Farmer Carry"])
        let w2 = s2.saveRecords(nowMs: TrainTests.day.nowMs)
        XCTAssertFalse(w2.contains { $0.key.hasPrefix("weekplan:") })
        XCTAssertEqual(Self.trainingKeys(w2), [Self.liftKey])
    }

    // The record key stays the same: another lift session in the same slot that day is not touched.
    func testEditKeepsItsOwnKey() throws {
        var recs = TrainTests.records
        let twin = "training:2026-06-15:1781400000000"
        recs.set(twin, .object(JSONObject([("date", .string("2026-06-15")), ("slot", .string("am")), ("type", .string("strength")),
            ("timestamp", .number(1781400000000)), ("exercises", .array([.object(JSONObject([("name", .string("Bench Press")), ("sets", .number(3)), ("reps", .number(8)), ("weight", .number(60))]))]))])))
        // The made-up twin sorts first, so a lookup by day and slot would find it.
        XCTAssertEqual(Today.findLoggedSession(recs, date: "2026-06-15", slot: "am", type: "strength"), twin)
        var sheet = LogSheet(try Self.today(recs, key: Self.liftKey))
        XCTAssertEqual(sheet.lifts.map(\.name), ["Back Squat", "Farmer Carry"])
        sheet.setValue(lift: 0, set: 3, field: "reps", 4)
        let w = sheet.saveRecords(nowMs: TrainTests.day.nowMs)
        XCTAssertEqual(Self.trainingKeys(w), [Self.liftKey])
        let tw = try Self.today(recs, key: twin)
        XCTAssertEqual(LogSheet(tw).lifts.map(\.name), ["Bench Press"])
        // Edited from the twin, the day's summary (the other session's) is left as it is.
        XCTAssertFalse(LogSheet(tw).saveRecords(nowMs: TrainTests.day.nowMs).contains { $0.key.hasPrefix("sessionSummary:") })
        // A correction never starts the day's clock.
        XCTAssertFalse(sheet.draftRecords(nowMs: TrainTests.day.nowMs).contains { $0.key.hasPrefix("logging:") })
    }

    // A run from the watch: the sheet's run form filled from it; Save keeps the watch's fields.
    func testRunEditKeepsWatchFields() throws {
        var recs = TrainTests.records
        // A stale draft for that slot is not read back over the saved run.
        recs.set("logdraft:2026-06-14:pm", .object(JSONObject([("rows", .array([])), ("runMin", .string("99"))])))
        let t = try Self.today(recs, key: Self.runKey)
        XCTAssertEqual(t.sessionType, "run"); XCTAssertEqual(t.slot, "pm"); XCTAssertNil(t.block)
        var r = RunLog(t)
        XCTAssertEqual([r.runType, r.distance, r.minutes], ["interval", "7.2", "41"])
        r.minutes = "42"; r.notes = "Windy"
        let f = r.save(nowMs: TrainTests.day.nowMs)
        XCTAssertFalse(f.isError); XCTAssertEqual(f.toast, "Run updated")
        XCTAssertEqual(Self.trainingKeys(f.writes), [Self.runKey])
        XCTAssertFalse(f.writes.contains { $0.key.hasPrefix("weekplan:") || $0.key.hasPrefix("logging:") })
        let old = try XCTUnwrap(recs.object(Self.runKey))
        let o = try XCTUnwrap(f.writes.first { $0.key == Self.runKey }?.value?.object)
        for k in ["timestamp", "slot", "avgHR", "healthStart", "healthSource", "source", "walkRun", "plan", "planReps", "runType", "distanceKm"] {
            XCTAssertEqual(o[k], old[k], k)
        }
        XCTAssertEqual(o.number("durationMin"), 42)
        XCTAssertEqual(o.string("notes"), "Windy")
        XCTAssertEqual(o.string("pace"), RunLog.paceLabel(7.2, 42))
        // The time cleared: the sheet stays open and nothing is written.
        r.minutes = ""
        let bad = r.save(nowMs: TrainTests.day.nowMs)
        XCTAssertTrue(bad.isError); XCTAssertTrue(bad.writes.isEmpty)
        // A run with no slot (saved before sessions had one) keeps none.
        let slotless = "training:2026-05-17:r31"
        var r2 = RunLog(try Self.today(recs, key: slotless))
        XCTAssertEqual([r2.runType, r2.distance, r2.minutes], ["long", "7.6", "47"])
        r2.distance = "8"
        let f2 = r2.save(nowMs: TrainTests.day.nowMs)
        XCTAssertEqual(Self.trainingKeys(f2.writes), [slotless])
        let o2 = try XCTUnwrap(f2.writes.first { $0.key == slotless }?.value?.object)
        XCTAssertNil(o2["slot"]); XCTAssertEqual(o2.number("distanceKm"), 8); XCTAssertEqual(o2.number("timestamp"), 1778967000000)
    }

    // A stretch session: rows from the saved session (not only the plan); Save keeps what it does not edit.
    func testStretchEditKeepsUneditedFields() throws {
        var recs = TrainTests.records
        var old = try XCTUnwrap(recs.object(Self.stretchKey))
        old["notes"] = .string("Tight hips"); old["durationMin"] = .number(12); old["avgHR"] = .number(92)
        recs.set(Self.stretchKey, .object(old))
        let t = try Self.today(recs, key: Self.stretchKey)
        XCTAssertEqual(t.sessionType, "mobility"); XCTAssertNil(t.block)
        var st = StretchLog(t)
        XCTAssertEqual(st.rows.map(\.displayName), ["Couch Stretch", "Deep Squat Hold"])
        XCTAssertEqual(st.rows[0].ticks, [true, true]); XCTAssertEqual(st.rows[0].value, 45); XCTAssertEqual(st.rows[0].area, "hips")
        XCTAssertEqual(st.rows[1].ticks, [true]); XCTAssertEqual(st.rows[1].skill?.bool("passed"), true)
        // Untouched: the stretches come back as saved.
        let same = st.save(nowMs: TrainTests.day.nowMs)
        XCTAssertEqual(Self.trainingKeys(same.writes), [Self.stretchKey])
        let o0 = try XCTUnwrap(same.writes.first { $0.key == Self.stretchKey }?.value?.object)
        XCTAssertEqual(o0.number("totalHoldSeconds"), 270)
        XCTAssertEqual(o0.objects("stretches")?.map { $0.number("holdSeconds") }, [45, 90])
        XCTAssertEqual(o0.objects("stretches")?[1].string("skill"), "deepsquat")
        XCTAssertEqual(o0.objects("stretches")?[1].bool("passed"), true)
        // A made-up correction: the couch stretch held 60 s.
        st.rows[0].value = 60
        let f = st.save(nowMs: TrainTests.day.nowMs)
        XCTAssertFalse(f.isError)
        XCTAssertEqual(Self.trainingKeys(f.writes), [Self.stretchKey])
        XCTAssertFalse(f.writes.contains { $0.key.hasPrefix("weekplan:") })
        let o = try XCTUnwrap(f.writes.first { $0.key == Self.stretchKey }?.value?.object)
        for k in ["timestamp", "slot", "notes", "durationMin", "avgHR", "date", "type"] { XCTAssertEqual(o[k], old[k], k) }
        XCTAssertEqual(o.objects("stretches")?.first?.number("holdSeconds"), 60)
        XCTAssertEqual(o.number("totalHoldSeconds"), 2 * 60 + 90)
        // Every tick off: the sheet stays open, the session as it was.
        for i in st.rows.indices { st.rows[i].ticks = st.rows[i].ticks.map { _ in false } }
        let none = st.save(nowMs: TrainTests.day.nowMs)
        XCTAssertTrue(none.isError); XCTAssertTrue(none.writes.isEmpty)
    }

    // A stretch plan in the slot: its rows ticked as saved, the saved stretch it lacks after them.
    func testStretchMergesWithPlan() throws {
        var recs = TrainTests.records
        let couch = JSONObject([("name", .string("Couch Stretch")), ("area", .string("hips")), ("sets", .number(2)), ("holdSeconds", .number(45)), ("category", .string("access"))])
        let pigeon = JSONObject([("name", .string("Pigeon")), ("area", .string("hips")), ("sets", .number(2)), ("holdSeconds", .number(30)), ("category", .string("access"))])
        recs.set("weekplan:2026-06-13:pm", .object(JSONObject([("type", .string("mobility")), ("details", .object(JSONObject([("stretches", .array([.object(couch), .object(pigeon)]))])))])))
        let st = StretchLog(try Self.today(recs, key: Self.stretchKey))
        XCTAssertEqual(st.rows.map(\.displayName), ["Couch Stretch", "Pigeon", "Deep Squat Hold"])
        XCTAssertEqual(st.rows.map(\.done), [2, 0, 1])
        let f = st.save(nowMs: TrainTests.day.nowMs)
        XCTAssertEqual(Self.trainingKeys(f.writes), [Self.stretchKey])
        let o = try XCTUnwrap(f.writes.first { $0.key == Self.stretchKey }?.value?.object)
        XCTAssertEqual(o.objects("stretches")?.map { $0.string("name") ?? "" }, ["Couch Stretch", "Deep Squat Hold"])
        let plan = f.writes.first { $0.key == "weekplan:2026-06-13:pm" }?.value?.object?.object("details")?.objects("stretches")?.map { $0.string("name") ?? "" }
        XCTAssertEqual(plan, ["Couch Stretch", "Pigeon", "Deep Squat Hold"])
    }
}
