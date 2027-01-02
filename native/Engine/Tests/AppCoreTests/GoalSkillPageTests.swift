import XCTest
@testable import AppCore
import Engine
import StoreCore

/* The goal's page and the skill's page: their words and figures, on the made-up sample and small
   made-up logs. */
final class GoalSkillPageTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day
    var today: String { Self.day.today }

    func lift(_ kg: [(ago: Int, w: Double)]) -> RecordBag {
        var r = RecordBag()
        for x in kg {
            let d = Day.shift(today, -x.ago)
            let e = JSONObject([("name", .string("Back Squat")), ("weightPerSet", .array([.number(x.w)])), ("repsPerSet", .array([.number(1)]))])
            r.set("training:\(d):t", .object(JSONObject([("date", .string(d)), ("type", .string("strength")), ("exercises", .array([.object(e)]))])))
        }
        return r
    }
    func run(_ runs: [(ago: Int, km: Double, min: Double)]) -> RecordBag {
        var r = RecordBag()
        for x in runs {
            let d = Day.shift(today, -x.ago)
            r.set("training:\(d):r", .object(JSONObject([("date", .string(d)), ("type", .string("run")), ("distanceKm", .number(x.km)), ("durationMin", .number(x.min))])))
        }
        return r
    }
    func goal(_ type: String, _ f: (inout Goals.Goal) -> Void = { _ in }) -> Goals.Goal { var g = Goals.Goal(type: type, role: "main"); f(&g); return g }

    func testStrengthFace() {
        let g = goal("strength") { $0.targetExercise = "Back Squat"; $0.targetWeight = 120 }
        // 1.5 kg a week, 12.5 kg to go: about eight weeks.
        let f = GoalFace(g, today: today, records: lift([(35, 100), (28, 101.5), (21, 103), (14, 104.5), (7, 106), (0, 107.5)]))
        var want = GoalFace(kicker: "Get stronger", title: "Back squat", number: .weight, line: "Your estimated best is 107.5 kg. About 8 weeks away.")
        want.history = [100, 101.5, 103, 104.5, 106, 107.5]
        XCTAssertEqual(f, want)
        XCTAssertEqual(GoalFace(g, today: today, records: lift([(3, 100)])).line, "Your estimated best is 100 kg. A few more sessions and there\u{2019}s a date.")
        XCTAssertEqual(GoalFace(g, today: today, records: lift([(3, 122.5)])).line, "Your estimated best is 122.5 kg. You are there already.")
        XCTAssertEqual(GoalFace(g, today: today, records: lift([(30, 100), (15, 100), (1, 100)])).line, "Your estimated best is 100 kg. Not moving over the last 8 weeks.")
        XCTAssertEqual(GoalFace(g, today: today, records: RecordBag()).line, "Log back squat to see how close you are.")
        var blank = g; blank.targetWeight = nil
        XCTAssertEqual(GoalFace(blank, today: today, records: lift([(3, 100)])).line, "Your estimated best is 100 kg. Type a number to reach.")
        let any = GoalFace(goal("strength"), today: today, records: RecordBag())
        XCTAssertEqual(any.title, "Get stronger"); XCTAssertNil(any.kicker); XCTAssertNil(any.number)
    }

    func testRunningFace() {
        let runs = run([(28, 8, 48), (21, 9, 53), (14, 10, 58), (7, 11, 63), (1, 12, 68)])
        let far = goal("running") { $0.targetDistance = 21.1 }
        let f = GoalFace(far, today: today, records: runs)
        XCTAssertEqual(f.title, "Run further"); XCTAssertEqual(f.number, .distance)
        XCTAssertTrue(f.line.hasPrefix("Your longest lately is 12 km. About "), f.line)
        var dated = far; dated.targetDate = Day.shift(today, 200)
        XCTAssertEqual(GoalFace(dated, today: today, records: runs).line, "Your longest lately is 12 km. On course for race day.")
        dated.targetDate = Day.shift(today, 14)
        XCTAssertEqual(GoalFace(dated, today: today, records: runs).line, "Your longest lately is 12 km. Later than race day at this rate.")
        dated.targetDate = Day.shift(today, -1)
        XCTAssertEqual(GoalFace(dated, today: today, records: runs).line, "Race day has gone. Set the next one below.")
        let fast = goal("running") { $0.targetDistance = 10; $0.targetTime = 70 }
        let q = GoalFace(fast, today: today, records: runs)
        XCTAssertEqual(q.title, "Run faster"); XCTAssertTrue(q.line.hasSuffix("You are there already."), q.line)
        XCTAssertEqual(GoalFace(fast, today: today, records: RecordBag()).line, "Log a timed run of 4 km or more to see how close you are.")
        XCTAssertEqual(GoalFace(goal("running"), today: today, records: RecordBag()).line, "Type a distance, or leave it blank and one is set from your runs.")
    }

    func testOtherFaces() {
        for (t, title) in [("hypertrophy", "Build muscle"), ("general_fitness", "Just stay fit"), ("hyrox", "Hyrox")] {
            let f = GoalFace(goal(t), today: today, records: Self.records)
            XCTAssertEqual(f.title, title); XCTAssertNil(f.number); XCTAssertNil(f.kicker); XCTAssertFalse(f.line.isEmpty)
        }
    }

    func testOneSwitch() {
        let a = goal("strength"), b = { var g = Goals.Goal(type: "running", role: "also"); g.targetDistance = 10; return g }()
        // Off with another that can lead: that one leads, this is trained as well.
        var l = Goals.setMain([a, b], a.id, false)
        XCTAssertEqual(l.map(\.role), ["also", "main"])
        l = Goals.setMain([a, b], b.id, true)
        XCTAssertEqual(l.map(\.role), ["also", "main"])
        // The only goal: off is just keeping it going, and on again leads.
        l = Goals.setMain([a], a.id, false)
        XCTAssertEqual(l.map(\.role), ["maintenance"])
        XCTAssertEqual(Goals.setMain(l, a.id, true).map(\.role), ["main"])
        l = Goals.setKeeping([a, b], b.id, true)
        XCTAssertEqual(l.map(\.role), ["main", "maintenance"])
        XCTAssertEqual(Goals.setKeeping(l, b.id, false).map(\.role), ["main", "also"])
        XCTAssertEqual(Goals.roleLine("main"), "Your week is built round it")
    }

    func testPlanMyWeeksLine() {
        var s = ProgramSetup(day: Self.day, records: Self.records, content: Self.content)
        s.setPerDay(false); s.sessionLength = "60"; s.days = ["Mon", "Tue", "Thu", "Sat"]
        XCTAssertEqual(s.weekLine, "4 days, about 60 minutes each.")
        s.days = ["Mon"]; XCTAssertEqual(s.weekLine, "1 day, about 60 minutes.")
        s.days = []; XCTAssertEqual(s.weekLine, "Pick the days you can train.")
        s.days = ["Mon", "Tue"]; s.setPerDay(true); XCTAssertEqual(s.weekLine, "2 days, each its own length.")
    }

    func testSkillNow() {
        let b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content)
        let n = b.now("deepsquat")!
        XCTAssertEqual(n.title, "Deep squat"); XCTAssertEqual(n.levelLine, "Level 3 of 5"); XCTAssertEqual(n.allTitle, "All five levels")
        XCTAssertEqual(n.now, SkillNow.Move(text: "Unassisted deep squat", dose: "2 \u{00D7} 30 to 45 s"))
        XCTAssertEqual(n.next, SkillNow.Move(text: "Deep squat, heels down", dose: "2 \u{00D7} 60 s"))
        XCTAssertEqual(n.need, "Stretch it for 5 minutes a week, two weeks running, and you can test for the next.")
        XCTAssertEqual(n.button, "Do it now")
        // Done on Monday, with today and tomorrow still to come.
        var r = Self.records; for w in SkillDemo.writes(day: Self.day) { r.set(w.key, w.value) }
        XCTAssertEqual(SkillBoard(category: "mobility", day: Self.day, records: r, content: Self.content).now("deepsquat")?.week, "1 of 3")
        // Not one you are working on, and nothing ticked.
        let p = b.now("pike")!
        XCTAssertEqual(p.levelLine, "Not started \u{00B7} 5 levels"); XCTAssertEqual(p.nowLabel, "Start here"); XCTAssertEqual(p.week, "Not yet")
        XCTAssertEqual(p.act, .workOn); XCTAssertEqual(p.need, "It joins your stretch sessions.")
        // The top: nothing next.
        let top = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: b.tick("deepsquat", level: 4)).now("deepsquat")!
        XCTAssertNil(top.next); XCTAssertEqual(top.level, 5); XCTAssertEqual(top.need, "The top level. Keep it in your week to hold it.")
    }

    func testStrengthSkillNow() {
        let b = SkillBoard(category: "exercise", day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(b.now("pullup")?.allTitle, "All nine levels")
        // Muscle-up's first rung is a condition, not a level.
        XCTAssertEqual(b.now("muscleup")?.levels, 6)
        for l in b.lanes { let n = b.now(l.key)!; XCTAssertEqual(n.levels, l.rungs); XCTAssertEqual(n.act, .workOn); XCTAssertFalse(n.now.text.isEmpty) }
        // Worked on at level 2, in today's session: it opens that session.
        var r = Self.records
        let sg = JSONObject([("category", .string("exercise")), ("skill", .string("pullup")), ("levelIndex", .number(1)), ("isMaintenance", .bool(false))])
        r.set("goals:\(today)", .object(JSONObject([("date", .string(today)), ("list", .array([])), ("skillGoals", .array([.object(sg)]))])))
        var on = SkillBoard(category: "exercise", day: Self.day, records: r, content: Self.content).now("pullup")!
        XCTAssertEqual(on.act, .none); XCTAssertNil(on.button); XCTAssertEqual(on.need, "6 sessions on target and you can move up.")
        let ex = JSONObject([("name", .string("Pull-up: " + on.now.text)), ("isSkillWork", .bool(true))])
        for s in ["am", "pm"] { r.set("weekplan:\(today):\(s)", nil) }
        r.set("weekplan:\(today):pm", .object(JSONObject([("type", .string("strength")), ("details", .object(JSONObject([("exercises", .array([.object(ex)]))])))])))
        on = SkillBoard(category: "exercise", day: Self.day, records: r, content: Self.content).now("pullup")!
        XCTAssertEqual(on.act, .doIt(slot: "pm", type: "strength")); XCTAssertEqual(on.week, "0 of 1")
    }
}
