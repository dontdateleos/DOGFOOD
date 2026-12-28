import XCTest
import Foundation
@testable import AppCore
@testable import Engine
import StoreCore

/* Train's page, forms and count: the cases that used to lose, double or miscount a session.
   Wednesday 2026-06-17, made-up records only. */
final class TrainFixTests: XCTestCase {
    static let content = TrainMoreTests.content
    static let now = 1_781_645_400_000.0
    static let T = "2026-06-17"
    static let week = (15...21).map { "2026-06-\($0)" }

    func o(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    func bag(_ p: [(String, String)]) -> RecordBag { RecordBag(p.map { (key: $0.0, value: o($0.1)) }) }
    func adding(_ w: [RecordWrite], to r: RecordBag) -> RecordBag { var b = r; for x in w { b.set(x.key, x.value) }; return b }
    func day(_ d: String = T) -> AppDay { AppDay(today: d, nowMs: Self.now + Double(Day.between(Self.T, d)) * 864e5, timeZone: TrainTests.day.timeZone) }
    func today(_ r: RecordBag, _ type: String? = nil, slot: String? = nil, on d: String = T) -> Today { Today(day: day(d), records: r, content: Self.content, sessionType: type, slot: slot) }
    func plan(_ d: String, _ s: String, _ type: String, _ details: String = "{}") -> (String, String) { ("weekplan:\(d):\(s)", #"{"type":"\#(type)","details":\#(details)}"#) }
    func log(_ d: String, _ id: Int, _ type: String, _ more: String = "") -> (String, String) { ("training:\(d):\(id)", #"{"date":"\#(d)","timestamp":\#(id),"type":"\#(type)"\#(more)}"#) }
    static let squat = #"{"exercises":[{"name":"Back Squat","sets":3,"repLow":5,"repHigh":5,"isMainLift":true,"coachKg":100},{"name":"Leg Curl","sets":3,"repLow":10,"repHigh":12,"coachKg":40}]}"#

    // MARK: one count for the week

    func testCount() {
        // Monday's lift done on Tuesday answers Monday's; Tuesday's bike answers its run.
        var c = WeekCount(Self.week, today: Self.T, records: bag([plan("2026-06-15", "am", "strength"), plan("2026-06-16", "am", "run"), plan("2026-06-19", "am", "strength"),
                                                                  log("2026-06-16", 1, "strength"), log("2026-06-16", 2, "cardio", #","machine":"bike","durationMin":30"#)]))
        XCTAssertEqual([c.done, c.missed, c.toCome, c.sessions, c.extra, c.total], [2, 0, 1, 2, 0, 3])
        // Two lifts on Tuesday do not answer Friday's: a session is never early.
        c = WeekCount(Self.week, today: Self.T, records: bag([plan("2026-06-16", "am", "strength"), plan("2026-06-19", "am", "strength"), log("2026-06-16", 1, "strength"), log("2026-06-16", 2, "strength")]))
        XCTAssertEqual([c.done, c.toCome, c.sessions, c.extra, c.total], [1, 1, 2, 1, 3])
        // A bike beside a missed lift is work done; the lift is still missed.
        c = WeekCount(Self.week, today: Self.T, records: bag([plan("2026-06-16", "am", "strength"), log("2026-06-16", 1, "cardio", #","machine":"bike""#)]))
        XCTAssertEqual([c.done, c.missed, c.sessions, c.extra], [0, 1, 1, 1])
        XCTAssertFalse(c.allDone)
        // Two lifts planned on one day need two sessions.
        let two = [plan(Self.T, "am", "strength"), plan(Self.T, "pm", "strength"), log(Self.T, 1, "strength", #","slot":"am""#)]
        XCTAssertFalse(WeekCount(Self.week, today: Self.T, records: bag(two)).allDone)
        XCTAssertTrue(WeekCount(Self.week, today: Self.T, records: bag(two + [log(Self.T, 2, "strength", #","slot":"pm""#)])).allDone)
        XCTAssertFalse(WeekCount(Self.week, today: Self.T, records: RecordBag()).allDone)
    }

    /// Train's week, Plan's tile and the review say the same numbers.
    func testCountsAgree() {
        let r = bag([plan("2026-06-15", "am", "strength"), plan("2026-06-16", "am", "run"), plan("2026-06-21", "am", "run"), log("2026-06-16", 1, "strength"), log("2026-06-17", 2, "cardio", #","machine":"bike","durationMin":30"#)])
        let c = WeekCount(Self.week, today: Self.T, records: r), tile = PlanTiles.week(records: r, today: Self.T)
        XCTAssertEqual(tile.done, c.sessions); XCTAssertEqual(tile.planned, c.total)
        let sunday = day("2026-06-21"), rev = ReviewPage(day: sunday, records: r, content: Self.content, dates: Self.week)
        XCTAssertEqual([rev.planned, rev.done, rev.missed, rev.toCome, rev.sessions, rev.extra], [3, 1, 1, 1, 2, 1])
    }

    func testReviewHeadlines() {
        let sunday = day("2026-06-21")
        func head(_ p: [(String, String)]) -> ReviewPage { ReviewPage(day: sunday, records: bag(p), content: Self.content, dates: Self.week) }
        XCTAssertEqual(head([]).headline, "A quiet week")
        XCTAssertEqual(head([plan("2026-06-15", "am", "strength")]).headline, "A week off")
        // Sunday's own session is still to come, not missed.
        let near = head([plan("2026-06-15", "am", "strength"), log("2026-06-15", 1, "strength"), plan("2026-06-21", "am", "run")])
        XCTAssertEqual([near.missed, near.toCome], [0, 1])
        XCTAssertNotEqual(near.headline, head([plan("2026-06-15", "am", "strength"), plan("2026-06-16", "am", "run")]).headline)
    }

    // MARK: Train

    func testOpensOnWhatIsLeft() {
        let two = [plan(Self.T, "am", "strength", Self.squat), plan(Self.T, "pm", "run", #"{"distanceKm":5}"#)]
        XCTAssertEqual(today(bag(two)).sessionType, "strength")
        XCTAssertEqual(today(bag(two + [log(Self.T, 1, "strength", #","slot":"am""#)])).sessionType, "run")
        // The floating button and As planned go by the kind shown.
        let cardio = today(bag([two[0]]), "cardio")
        XCTAssertFalse(TrainMore.holdArmed(cardio)); XCTAssertEqual(TrainMore.fabWord(cardio), "Log")
        XCTAssertTrue(TrainMore.holdArmed(today(bag([two[0]]))))
    }

    /// A run from the watch, saved in the evening slot with nothing planned: opened, not logged twice.
    func testFindsTheLoggedRun() {
        let r = bag([log(Self.T, 7, "run", #","slot":"pm","distanceKm":6,"durationMin":36"#)])
        let t = today(r, "run")
        XCTAssertEqual(t.loggedKey, "training:\(Self.T):7")
        let f = RunLog(t)
        XCTAssertEqual([f.distance, f.minutes], ["6", "36"])
        XCTAssertEqual(f.save(nowMs: Self.now).writes.filter { $0.key.hasPrefix("training:") }.map(\.key), ["training:\(Self.T):7"])
    }

    /// Accepting a change changes today's plan, and Undo puts the block back exactly.
    func testLevers() {
        let lift = bag([plan(Self.T, "am", "strength", Self.squat)]), run = bag([plan(Self.T, "am", "run", #"{"distanceKm":8,"targetPace":5}"#)])
        for (r, lever, delta) in [(lift, "sets", -1.0), (lift, "reps", -1), (lift, "weight", -10), (run, "distance", -25), (run, "pace", 5)] {
            let t = today(r); var w = AutoAdjust.Work(bag: r, today: Self.T, nowMs: Self.now)
            guard let did = TrainMore.applyLever(lever, delta, t, &w) else { XCTFail(lever); continue }
            let key = "weekplan:\(Self.T):am"
            XCTAssertNotEqual(w.bag[key], r[key], lever); XCTAssertFalse(did.said.isEmpty)
            var after = w.bag
            after.set("todayAdjustment:\(Self.T)", .object(JSONObject([("lever", .string(lever)), ("delta", .number(JSONNumber(delta))), ("changes", .array(did.changes))])))
            let back = adding(TrainMore.revertAdjustment(today: Self.T, records: after), to: after)
            XCTAssertEqual(back[key]?.description, r[key]?.description, "\(lever) undone")
            XCTAssertNil(back["todayAdjustment:\(Self.T)"])
        }
        var w = AutoAdjust.Work(bag: lift, today: Self.T, nowMs: Self.now)
        _ = TrainMore.applyLever("weight", -10, today(lift), &w)
        let e = today(w.bag).plannedExercises[0]
        XCTAssertEqual(e.number("todayKg"), 90)
        XCTAssertEqual(today(w.bag).suggestion(e, focusKey: nil).pg.weight, 90)
    }

    func testDayOptions() {
        let r = bag([plan(Self.T, "am", "strength", Self.squat), plan(Self.T, "pm", "run", #"{"distanceKm":5}"#), log(Self.T, 1, "strength", #","slot":"am""#)])
        let c = TrainMoreTests.content
        // The morning is done: skipping the day takes the run, and leaves the lift's plan.
        let s = TrainMore.dayAction(.skip, date: Self.T, day: day(), records: r, content: c, charge: 50)!
        XCTAssertEqual(s.writes.filter { $0.value == nil && $0.key.hasPrefix("weekplan:") }.map(\.key), ["weekplan:\(Self.T):pm"])
        XCTAssertTrue(s.message.hasSuffix("removed from today"))
        // Moving it moves the run alone.
        let m = TrainMore.moveDay(Self.T, to: "2026-06-18", day: day(), records: r, content: c)
        XCTAssertFalse(m.writes.contains { $0.key == "weekplan:\(Self.T):am" })
    }

    // MARK: the forms

    func testRunSaves() {
        // Minutes alone: a treadmill run, no distance made up.
        var f = RunLog(today(RecordBag(), "run")); f.minutes = "30"
        let s = f.save(nowMs: Self.now)
        XCTAssertTrue(s.logged)
        let sn = s.writes.first { $0.key.hasPrefix("training:") }!.value!.object!
        XCTAssertEqual(sn.number("durationMin"), 30); XCTAssertNil(sn.number("distanceKm")); XCTAssertEqual(sn.string("pace"), "")
        // A time that can't be read keeps the sheet open.
        f.minutes = "half an hour"
        XCTAssertTrue(f.save(nowMs: Self.now).isError); XCTAssertTrue(f.save(nowMs: Self.now).writes.isEmpty)
        for (t, m) in [("27:30", 27.5), ("1:05:30", 65.5), ("1h05", 65), ("1h", 60), ("65 min", 65), ("65'30", 65.5), ("1.05.30", 65.5), ("27.5", 27.5)] { XCTAssertEqual(RunLog.minutesText(t), m, t) }
        XCTAssertNil(RunLog.minutesText("fast")); XCTAssertNil(RunLog.minutesText(""))
        // "1:05" over 10 km is an hour and five; over 200 m it is a minute.
        f.distance = "10"; f.minutes = "1:05"; XCTAssertEqual(f.mins, 65)
        f.distance = "0.2"; XCTAssertEqual(try XCTUnwrap(f.mins), 1.08, accuracy: 0.01)
    }

    /// A day still ahead: its plan is kept, nothing is logged. Minutes alone leave the planned distance.
    func testPlanOnly() {
        let r = bag([plan("2026-06-19", "am", "run", #"{"runType":"easy","distanceKm":8}"#)])
        var f = RunLog(today(r, "run", on: "2026-06-19")); f.distance = "10"
        let s = f.save(nowMs: Self.now, planOnly: true)
        XCTAssertFalse(s.logged); XCTAssertFalse(s.writes.contains { $0.key.hasPrefix("training:") })
        XCTAssertEqual(s.writes.first { $0.key == "weekplan:2026-06-19:am" }?.value?.object?.object("details")?.number("distanceKm"), 10)
        var st = StretchLog(today(RecordBag(), "mobility", on: "2026-06-19")); st.rows = [StretchLog.Row(name: "Pigeon", area: "hips", sets: 2, value: 30, isReps: false, category: "goal", skill: nil, ticks: [true, true])]
        XCTAssertFalse(st.save(nowMs: Self.now, planOnly: true).writes.contains { $0.key.hasPrefix("training:") })
        var m = RunLog(today(r, "run", on: "2026-06-19")); m.distance = ""; m.minutes = "40"
        XCTAssertEqual(m.save(nowMs: Self.now).writes.first { $0.key == "weekplan:2026-06-19:am" }?.value?.object?.object("details")?.number("distanceKm"), 8)
    }

    /// Another kind of run than planned: the plan's efforts are not said to have been done.
    func testOtherRunType() {
        let r = bag([plan(Self.T, "am", "run", #"{"runType":"interval","distanceKm":8,"reps":{"n":6,"onSec":90,"offSec":90}}"#)])
        var f = RunLog(today(r, "run")); f.distance = "8"; f.minutes = "45"
        XCTAssertNotNil(f.save(nowMs: Self.now).writes.first { $0.key.hasPrefix("training:") }!.value!.object!["planReps"])
        f.runType = "easy"
        let sn = f.save(nowMs: Self.now).writes.first { $0.key.hasPrefix("training:") }!.value!.object!
        XCTAssertNil(sn["planReps"]); XCTAssertNil(sn["plan"])
    }

    /// Both slots planned with other kinds: the session is logged, both plans stay.
    func testBothSlotsTaken() {
        let r = bag([plan(Self.T, "am", "strength", Self.squat), plan(Self.T, "pm", "mobility", #"{"stretches":[{"name":"Pigeon","sets":2,"holdSeconds":30}]}"#)])
        var f = RunLog(today(r, "run")); f.distance = "5"; f.minutes = "27"
        let w = f.save(nowMs: Self.now).writes
        XCTAssertTrue(w.contains { $0.key.hasPrefix("training:") }); XCTAssertFalse(w.contains { $0.key.hasPrefix("weekplan:") })
        // Nor does its draft write over theirs.
        XCTAssertEqual(f.draftRecords(nowMs: Self.now, records: r, minutesTyped: false).first?.key, "logdraft:\(Self.T):run")
        let r2 = bag([plan(Self.T, "am", "strength", Self.squat), plan(Self.T, "pm", "run", #"{"distanceKm":5}"#)])
        var st = StretchLog(today(r2, "mobility"))
        st.rows = [StretchLog.Row(name: "Pigeon", area: "hips", sets: 2, value: 30, isReps: false, category: "goal", skill: nil, ticks: [true, true])]
        let sw = st.save(nowMs: Self.now).writes
        XCTAssertTrue(sw.contains { $0.key.hasPrefix("training:") }); XCTAssertFalse(sw.contains { $0.key.hasPrefix("weekplan:") })
    }

    /// Only this session's own start is cleared.
    func testStartOfTheOtherSession() {
        var r = bag([plan(Self.T, "am", "strength", Self.squat), plan(Self.T, "pm", "run", #"{"distanceKm":5}"#)])
        r.set("logging:\(Self.T)", o(#"{"at":9,"am":5,"pm":9}"#))
        var f = RunLog(today(r, "run")); f.distance = "5"; f.minutes = "27"
        XCTAssertEqual(f.save(nowMs: Self.now).writes.first { $0.key.hasPrefix("logging:") }?.value?.description, #"{"at":5,"am":5}"#)
    }

    func testStretchDraftAndPlan() {
        let r = bag([plan(Self.T, "am", "mobility", #"{"stretches":[{"name":"Pigeon","area":"hips","sets":3,"holdSeconds":30,"perSide":true},{"name":"Arm circles","sets":2,"reps":10}]}"#)])
        var s = StretchLog(today(r, "mobility"))
        s.toggleTick(0, 0); s.rows[1].name = "Big arm circles"; s.toggleTick(1, 0)
        let back = StretchLog(today(adding(s.draftRecords(nowMs: Self.now, records: r), to: r), "mobility"))
        XCTAssertEqual(back.rows, s.rows)
        let w = back.save(nowMs: Self.now).writes
        let logged = w.first { $0.key.hasPrefix("training:") }!.value!.object!.objects("stretches")!
        XCTAssertEqual(logged[0].number("sets"), 1); XCTAssertEqual(logged[0].bool("perSide"), true)
        XCTAssertEqual(logged[1].number("reps"), 10); XCTAssertNil(logged[1].number("holdSeconds"))
        // One set done of three: the plan still asks for three, each side.
        let kept = w.first { $0.key.hasPrefix("weekplan:") }!.value!.object!.object("details")!.objects("stretches")!
        XCTAssertEqual(kept[0].number("sets"), 3); XCTAssertEqual(kept[0].bool("perSide"), true); XCTAssertEqual(kept[1].number("sets"), 2)
        XCTAssertTrue(w.contains { $0.key == "logdraft:\(Self.T):am" && $0.value == nil })
        // A draft from before holds no rows: the plan's.
        var old = r; old.set("logdraft:\(Self.T):am", o(#"{"rows":[],"runMin":""}"#))
        XCTAssertEqual(StretchLog(today(old, "mobility")).rows.map(\.name), ["Pigeon", "Arm circles"])
    }

    func testFlowPauseAndRemoval() {
        func row(_ n: String) -> StretchLog.Row { StretchLog.Row(name: n, area: "", sets: 1, value: 30, isReps: false, category: "goal", skill: nil, ticks: [false]) }
        var s = StretchLog(today(RecordBag(), "mobility")); s.rows = [row("A"), row("B"), row("C")]
        var f = StretchFlow(); f.auto = true
        f.act("start", &s, nowMs: 0); _ = f.step(&s, nowMs: 30_000)
        XCTAssertEqual(f.mode, .rest)
        // Paused in the get-ready: it goes on as the get-ready, not as a hold.
        f.act("pause", &s, nowMs: 32_000); f.act("resume", &s, nowMs: 60_000)
        XCTAssertEqual(f.mode, .rest)
        // Skip B, take A out: B is still the one skipped.
        f.act("skip", &s, nowMs: 61_000)
        XCTAssertEqual(f.card(s, nowMs: 61_000)?.name, "C")
        f.rowRemoved(0, from: s); s.rows.remove(at: 0)
        XCTAssertEqual(f.card(s, nowMs: 61_000)?.name, "C")
        // Its own row taken out: the clock stops.
        f.act("start", &s, nowMs: 62_000); XCTAssertEqual(f.mode, .hold)
        f.rowRemoved(1, from: s); XCTAssertEqual(f.mode, .idle)
    }

    func testCardio() {
        var c = CardioLog(today(RecordBag(), "cardio"), machine: "stairs"); c.main = "33"
        let r = adding(c.save(nowMs: Self.now).writes, to: RecordBag())
        let key = "training:\(Self.T):\(JS.str(Self.now))"
        // Another machine from the saved one: a new session, and the stairs stay.
        var again = CardioLog(today(r, "cardio")); XCTAssertEqual(again.editKey, key)
        again.pick("bike"); XCTAssertNil(again.editKey)
        let w = again.save(nowMs: Self.now + 1000).writes
        XCTAssertFalse(w.contains { $0.key == key })
        // Back to it opens it again; the same machine a second time is asked for.
        again.pick("stairs"); XCTAssertEqual(again.editKey, key); XCTAssertEqual(again.main, "33")
        XCTAssertTrue(again.canStartAnother); again.another(); XCTAssertNil(again.editKey)
        // Minutes typed stay when the machine changes.
        var typed = CardioLog(today(RecordBag(), "cardio"), machine: "stairs"); typed.main = "41"; typed.pick("bike"); XCTAssertEqual(typed.main, "41")
        // The draft: the whole form, gone once saved.
        typed.notes = "hills"; typed.level = "6"
        let d = adding(typed.draftRecords(nowMs: Self.now, records: RecordBag()), to: RecordBag()), back = CardioLog(today(d, "cardio"))
        XCTAssertEqual([back.machine, back.main, back.notes, back.level], ["bike", "41", "hills", "6"])
        XCTAssertTrue(back.save(nowMs: Self.now).writes.contains { $0.key == "logdraft:\(Self.T):cardio" && $0.value == nil })
        // From Progress another machine corrects that session.
        var fix = CardioLog(Today(day: day(), records: r, content: Self.content, sessionType: "cardio", slot: "pm", editing: key))
        fix.pick("bike"); XCTAssertEqual(fix.save(nowMs: 5).writes.first?.key, key)
    }

    // MARK: Session done

    func testSessionDone() {
        let ex = { (n: String, kg: Int) in #","exercises":[{"name":"\#(n)","sets":1,"reps":5,"weight":\#(kg),"repsPerSet":[5],"weightPerSet":[\#(kg)]}]"# }
        let r = bag([log("2026-06-10", 1, "strength", ex("Goblet Squat", 20)), log(Self.T, 5, "strength", ex("Goblet Squat", 30)), log(Self.T, 9, "run", #","distanceKm":5,"durationMin":29.995"#),
                     ("goals:2026-06-01", #"{"list":[{"targetExercise":"Back Squat","targetWeight":140}]}"#)])
        // The page is about the session just saved, though a later one is on the day.
        let d = SessionDone(day: day(), records: r, content: Self.content, saved: "training:\(Self.T):5")!
        XCTAssertEqual(d.headline, "New\nbest"); XCTAssertEqual(d.figs.first?.label, "Sets")
        XCTAssertEqual(SessionDone(day: day(), records: r, content: Self.content)!.headline, "Session\ndone")
        // A goblet squat is not on the way to a back squat goal; 5:59.94 a km is 6:00, not 5:60.
        XCTAssertFalse(d.moved[0].sub.contains("140")); XCTAssertTrue(d.moved.contains { $0.sub.hasPrefix("6:00 a km") })
    }

    func testMobilityBoxes() {
        let m = MobilityAssessment(day: day(), records: bag([("settings:mobilityAssessment", #"{"scaleVersion":\#(JS.str(Warmup.mobilityScaleVersion)),"scores":{"ankles":2},"lastUpdated":"2026-06-01"}"#)]), content: Self.content)
        var d = m.setKTW(m.draft, left: true, "10,5")
        XCTAssertEqual(d.ktwL, 10.5); XCTAssertEqual(d.scores["ankles"], 4)
        d = m.setKTW(d, left: true, "")
        XCTAssertEqual(d.scores["ankles"], 2)
    }

    func testRamp() {
        for (kg, bar) in [(30.0, true), (8, false), (100, true)] {
            let w = Warmup.rampUpSets(kg, 5, plateJump: 2.5, bar: bar).map { $0.kg }
            XCTAssertEqual(Set(w).count, w.count, "\(kg)"); XCTAssertTrue(w.allSatisfy { $0 < kg })
        }
    }
}
