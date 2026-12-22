import XCTest
import Foundation
@testable import AppCore
@testable import Engine
import StoreCore

/* Why this weight, and Welcome back: the line under each planned lift comes from the rule that
   chose the weight, and Train's top after three weeks off. Made-up plan and history throughout. */
final class WhyWeightTests: XCTestCase {
    typealias P = Progression
    static let T = LogDraftTests.T, now = LogDraftTests.now
    static let kg = Units.metric, lb = Units(lb: true)

    func why(_ name: String, _ focus: String, _ h: [P.Logged], main: Bool = true, lifted: [Int] = [], _ set: (inout P.Context) -> Void = { _ in }) -> String {
        let s = FormulaFixTests.next(name, focus, h, main: main, lifted: lifted, set)
        XCTAssertNotNil(s.why, "\(name): \(s.action) gives no reason")
        return s.why?.line(Self.kg) ?? ""
    }
    func log(_ ago: Int, _ w: Double, _ reps: [Double], rir: Double? = nil, back: Bool = false, prefilled: Bool = false) -> P.Logged {
        FormulaFixTests.log(ago, w, reps, rir: rir, back: back, prefilled: prefilled)
    }

    // MARK: the rule's own reasons

    func testFirstTime() {
        XCTAssertEqual(why("Back Squat", "strength", []), "First time. Start light and find it.")
    }
    func testSameAsLastTime() {
        XCTAssertEqual(why("Back Squat", "strength", [log(3, 100, [5, 5, 4])], lifted: [3]), "Same as last time. Add reps toward 6.")
        XCTAssertEqual(why("Leg Extension", "hypertrophy", [log(3, 40, [10, 10, 10], rir: 3)], main: false, lifted: [3]), "Same as last time. You had reps left.")
        XCTAssertEqual(why("Back Squat", "strength", [log(3, 100, [5, 5, 4], rir: 0)], lifted: [3]), "Same as last time. It was close to failure.")
    }
    func testUpAtTheTopOfTheRange() {
        XCTAssertEqual(why("Back Squat", "strength", [log(3, 100, [6, 6, 6])], lifted: [3]), "All sets at 6 last time. Up 2.5 kg.")
        // In lb the jump reads in lb.
        var s = FormulaFixTests.next("Back Squat", "strength", [log(3, 225 * Units.kgPerLb, [6, 6, 6])], lifted: [3]) { $0.lb = true }
        XCTAssertEqual(s.why?.line(Self.lb), "All sets at 6 last time. Up 5 lb.")
        // Reps left well past the aim on a main lift.
        s = FormulaFixTests.next("Back Squat", "strength", [log(3, 100, [5, 5, 5], rir: 3)], lifted: [3])
        XCTAssertEqual(s.action, "add_weight"); XCTAssertEqual(s.why?.line(Self.kg), "Reps left over last time. Up 2.5 kg.")
    }
    func testMoreRepsBeforeABigJump() {
        let s = FormulaFixTests.next("Dumbbell Lateral Raise", "hypertrophy", [log(3, 4, [20, 20, 20])], main: false, lifted: [3])
        XCTAssertEqual(s.action, "add_reps")
        guard case .repsFirst(let need)? = s.why else { return XCTFail("\(String(describing: s.why))") }
        XCTAssertEqual(s.why?.line(Self.kg), "Next jump is big. Get \(JS.str(need)) reps a set first.")
    }
    func testDownForTheBreak() {
        let s = FormulaFixTests.next("Back Squat", "strength", [log(24, 105, [5, 5, 5])])
        XCTAssertEqual(s.weight, 95)
        XCTAssertEqual(s.why, .afterBreak(was: 105, reps: 5))
        XCTAssertEqual(s.why?.line(Self.kg), "You did 105 \u{00D7} 5. Down for the break.")
        // Off again part-way back: the weight said is the one from before the first break.
        let again = FormulaFixTests.next("Back Squat", "strength", [log(25, 85, [6, 6, 6], back: true), log(60, 100, [6, 6, 6])])
        XCTAssertEqual(again.why?.line(Self.kg), "You did 100 \u{00D7} 6. Down for the break.")
    }
    func testTheWayBack() {
        func back(_ w: Double, _ reps: [Double], _ rir: Double?, pre: Bool = false) -> String {
            why("Back Squat", "strength", [log(3, w, reps, rir: rir, back: true, prefilled: pre), log(100, 100, [6, 6, 6])], lifted: [3])
        }
        XCTAssertEqual(back(75, [6, 6, 6], 3), "On the way back to 100 kg. Up 15 kg.")
        XCTAssertEqual(back(90, [6, 6, 6], 3), "Back to your 100 kg from before the break.")
        XCTAssertEqual(back(75, [6, 6, 6], nil, pre: true), "On the way back to 100 kg. Log your reps.")
    }
    func testEasyWeekLeftAloneAndNewBlock() {
        XCTAssertEqual(why("Back Squat", "strength", [log(3, 100, [6, 6, 6])], lifted: [3]) { $0.isDeloadWeek = true }, "Easy week. Same weight, fewer sets.")
        let busy = Array(stride(from: 1, to: 120, by: 3))
        XCTAssertEqual(why("Back Squat", "strength", [log(35, 100, [6, 6, 6])], lifted: busy), "Not done for 5 weeks. A little lighter.")
        XCTAssertEqual(why("Back Squat", "strength", [log(8, 100, [6, 6, 6])], lifted: [8]) { $0.weekInBlock = 1; $0.blocksCompleted = 1 }, "New block. Your working weight to start.")
    }
    func testYourOwnAsk() {
        let d = Day.shift(FormulaFixTests.today, -3)
        XCTAssertEqual(why("Back Squat", "strength", [log(3, 100, [5, 5, 5])], lifted: [3]) { $0.nextKg = (102.5, d) }, "You asked for 102.5 kg last time.")
    }
    func testOutOfRangeAndStuck() {
        XCTAssertTrue(why("Back Squat", "strength", [log(3, 100, [1, 1, 1])], lifted: [3]).hasPrefix("1 reps was under the range. Down "))
        XCTAssertTrue(why("Back Squat", "strength", [log(3, 60, [12, 12, 12])], lifted: [3]).hasPrefix("12 reps a set last time. Up to "))
        let flat = [log(3, 100, [5, 5, 4]), log(6, 100, [5, 5, 4]), log(9, 100, [5, 5, 4])]
        XCTAssertEqual(why("Back Squat", "strength", flat, lifted: [3, 6, 9]), "Stuck for 3 sessions. Down to build back.")
    }
    func testBodyweight() {
        XCTAssertEqual(why("Pull-Up", "strength", [log(3, 0, [4, 4, 3])], lifted: [3]), "Bodyweight. Add reps toward 6.")
        XCTAssertEqual(why("Pull-Up", "strength", [log(3, 0, [6, 6, 6])], lifted: [3]), "All sets at 6. Add load or make it harder.")
    }

    /// Every reason has a line, and none runs long, in kg or lb.
    func testEveryLineIsShort() {
        let all: [P.Why] = [.first, .top(reps: 12, by: 2.5), .spare(by: 2.5), .over(reps: 15, to: 102.5), .under(reps: 3, by: 7.5), .repsFirst(need: 14),
                            .addReps(toward: 12), .pushReps, .nearFailure, .asked(kg: 102.5), .afterBreak(was: 142.5, reps: 12), .afterBreak(was: 142.5, reps: nil),
                            .asBefore, .unseen(weeks: 12), .newBlock, .wayBack(old: 142.5, by: 12.5), .wayBack(old: 142.5, by: nil), .backAt(old: 142.5), .easyWeek,
                            .stuck(sessions: 3, reset: true), .stuck(sessions: 3, reset: false), .fast(by: 2.5), .slow(by: 2.5), .speedHeld, .cleanReps(need: 3),
                            .logReps, .beat(best: 250, unit: "cm"), .best(last: 240, best: 250, unit: "cm"), .record, .bodyReps(toward: 12), .bodyTop(reps: 12),
                            .today(lower: true), .today(lower: false), .injury, .coach, .test]
        for w in all { for u in [Self.kg, Self.lb] {
            let l = w.line(u)
            XCTAssertFalse(l.isEmpty); XCTAssertLessThanOrEqual(l.count, 46, l)
            XCTAssertFalse(l.contains("!") || l.contains("\u{2014}") || l.contains(" - "), l)
        } }
    }

    // MARK: on Train and in the log sheet

    static let squat = LogDraftTests.ex("Back Squat", 3, 5, 8, #","exerciseId":"back_squat","area":"quads_knees""#)
    static func did(_ ago: Int, _ w: Double, _ reps: Int = 8, id: Int = 1) -> (String, JSONValue) {
        let d = Day.shift(T, -ago)
        return ("training:\(d):\(id)", LogDraftTests.done(d, #"{"name":"Back Squat","exerciseId":"back_squat","sets":3,"reps":\#(reps),"weight":\#(w)}"#))
    }

    /// Train's row, the plan's line and the log sheet's lift say the same reason, from the same suggestion.
    func testOneReasonEverywhere() {
        let r = LogDraftTests.bag([Self.squat, LogDraftTests.ex("Leg Curl")], [Self.did(3, 100)])
        let t = LogDraftTests.today(r)
        let s = TrainScreen(t), c = TodayCard(t), l = LogSheet(t)
        XCTAssertEqual(s.rows[0].why, "All sets at 8 last time. Up 2.5 kg.")
        XCTAssertEqual(s.rows[0].weight, "102.5 kg")
        XCTAssertEqual(c.lines[0].why, s.rows[0].why); XCTAssertEqual(c.lines[0].weight, "102.5 kg")
        XCTAssertEqual(l.lifts[0].whyNow, s.rows[0].why)
        XCTAssertEqual(l.lifts[0].sets[0].weight, 102.5)
        // Never done: start light.
        XCTAssertEqual(s.rows[1].why, "First time. Start light and find it."); XCTAssertEqual(l.lifts[1].whyNow, s.rows[1].why)
        XCTAssertNil(s.welcome)
    }
    /// A weight changed on the sheet is your own, and says so.
    func testYourOwnEdit() {
        let r = LogDraftTests.bag([Self.squat], [Self.did(3, 100)])
        var l = LogSheet(LogDraftTests.today(r))
        l.setValue(lift: 0, set: 0, field: "kg", 95)
        XCTAssertEqual(l.lifts[0].whyNow, "Your own weight today.")
        // Kept across leaving and coming back.
        var b = r; LogDraftTests.apply(l.draftRecords(nowMs: Self.now), &b)
        XCTAssertEqual(LogSheet(LogDraftTests.today(b)).lifts[0].whyNow, "Your own weight today.")
        l.setValue(lift: 0, set: 0, field: "kg", 102.5)
        XCTAssertEqual(l.lifts[0].whyNow, "All sets at 8 last time. Up 2.5 kg.")
    }
    /// Today only, an injury, the coach's weight and a test: said by the code that lays them on.
    func testLaidOnReasons() {
        let lighter = LogDraftTests.ex("Back Squat", 3, 5, 8, #","exerciseId":"back_squat","area":"quads_knees","todayKg":90"#)
        var t = LogDraftTests.today(LogDraftTests.bag([lighter], [Self.did(3, 100)]))
        XCTAssertEqual(TrainScreen(t).rows[0].why, "Down for today\u{2019}s Charge."); XCTAssertEqual(LogSheet(t).lifts[0].whyNow, "Down for today\u{2019}s Charge.")
        let more = LogDraftTests.ex("Back Squat", 3, 5, 8, #","exerciseId":"back_squat","area":"quads_knees","todayKg":107.5"#)
        t = LogDraftTests.today(LogDraftTests.bag([more], [Self.did(3, 100)]))
        XCTAssertEqual(TrainScreen(t).rows[0].why, "Up for today\u{2019}s Charge.")
        t = LogDraftTests.today(LogDraftTests.bag([LogDraftTests.ex("Back Squat", 3, 5, 8, #","coachKg":60"#)]))
        XCTAssertEqual(TrainScreen(t).rows[0].why, "Your coach set this weight.")
        t = LogDraftTests.today(LogDraftTests.bag([LogDraftTests.ex("Back Squat", 1, 3, 3, #","coachKg":110,"isTest":true"#)], [Self.did(3, 100)]))
        XCTAssertEqual(TrainScreen(t).rows[0].why, "Test day. This is the weight to try.")
        let hurt = JSONValue.object(JSONObject([("id", .string("k1")), ("part", .string("knee")), ("side", .string("left")), ("severity", .number(6)),
                                                ("date", .string(Day.shift(Self.T, -1))), ("status", .string("active"))]))
        t = LogDraftTests.today(LogDraftTests.bag([Self.squat], [Self.did(3, 100), ("injury:k1", hurt)]))
        if t.suggestion(t.plannedExercises[0], focusKey: "hypertrophy").pg.action == "injury_lighter" {
            XCTAssertEqual(TrainScreen(t).rows[0].why, "Lighter while the injury settles.")
        }
    }

    // MARK: welcome back

    /// 24 days off with a lift planned: how long, how much lighter and about how long back, from the rules.
    func testWelcomeBack() {
        // Squatted weekly at 100, then nothing for 24 days.
        let r = LogDraftTests.bag([Self.squat], [Self.did(24, 100), Self.did(31, 100, id: 2), Self.did(38, 100, id: 3)])
        let t = LogDraftTests.today(r), s = TrainScreen(t)
        guard let w = s.welcome else { return XCTFail("no welcome") }
        XCTAssertEqual(w.label, "Welcome back"); XCTAssertEqual(w.figure, "24 days off"); XCTAssertEqual(w.since, Day.shift(Self.T, -24))
        // The break rule's own cut at 24 days, and the quick way back at the half step, a week a session.
        let cut = Progression.breakCut(daysOff: 24)
        XCTAssertEqual(w.percent, Int(((1 - cut) * 20).rounded()) * 5)
        var steps = 0, at = 1 - cut
        while at < 0.999 { at *= 1 + Progression.comebackHalfStep; steps += 1 }
        XCTAssertEqual(w.backDays, steps * 7)
        XCTAssertEqual(w.line, "Start at about 90% of your old weights. You will be back to them in two weeks or so.")
        XCTAssertFalse(w.asBefore); XCTAssertFalse(w.started)
        XCTAssertEqual(s.rows[0].weight, "90 kg"); XCTAssertEqual(s.rows[0].why, "You did 100 \u{00D7} 8. Down for the break.")
        // A longer break cuts more and takes longer.
        let long = TrainScreen(LogDraftTests.today(LogDraftTests.bag([Self.squat], [Self.did(100, 100), Self.did(107, 100, id: 2)]))).welcome
        XCTAssertEqual(long?.figure, "100 days off"); XCTAssertEqual(long?.percent, 75)
        XCTAssertEqual(long?.line, "Start at about 75% of your old weights. You will be back to them in about 4 weeks.")
    }
    func testWelcomeBackOnlyAfterThreeWeeksWithALiftPlanned() {
        func welcome(_ ago: Int, plan: [String] = [Self.squat], more: [(String, JSONValue)] = []) -> WelcomeBack? {
            TrainScreen(LogDraftTests.today(LogDraftTests.bag(plan, [Self.did(ago, 100)] + more))).welcome
        }
        XCTAssertNil(welcome(20)); XCTAssertNotNil(welcome(21))
        XCTAssertEqual(Double(21), Progression.reintroBreakDays)
        // Nothing planned today: no welcome.
        let none = RecordBag([(key: Self.did(30, 100).0, value: Self.did(30, 100).1)])
        XCTAssertNil(TrainScreen(LogDraftTests.today(none)).welcome)
        // A run planned: not here either.
        let run = RecordBag([(key: "weekplan:\(Self.T):am", value: LogDraftTests.j(#"{"type":"run","details":{"distanceKm":5}}"#)), (key: Self.did(30, 100).0, value: Self.did(30, 100).1)])
        XCTAssertNil(TrainScreen(Today(day: LogDraftTests.today(run).day, records: run, content: TrainMoreTests.content)).welcome)
        // Never lifted: nothing to come back to.
        XCTAssertNil(TrainScreen(LogDraftTests.today(LogDraftTests.bag([Self.squat]))).welcome)
        // A lift with no weight from before: the plain line.
        let w = TrainScreen(LogDraftTests.today(LogDraftTests.bag([LogDraftTests.ex("Leg Curl")], [Self.did(30, 100)]))).welcome
        XCTAssertNil(w?.percent); XCTAssertEqual(w?.line, "Ease in today. Your weights come back quickly.")
    }

    /// As planned: this session at the weights from before, the rule told so; saved honestly; gone once logged.
    func testAsPlannedAfterABreak() {
        var r = LogDraftTests.bag([Self.squat], [Self.did(24, 100), Self.did(31, 100, id: 2)])
        var t = LogDraftTests.today(r)
        let w = TrainScreen(t).welcome!
        XCTAssertTrue(w.choose(asPlanned: false, records: r).isEmpty)
        LogDraftTests.apply(w.choose(asPlanned: true, records: r), &r)
        XCTAssertEqual(r.object("settings:breakOverride")?.string("date"), Self.T)
        t = LogDraftTests.today(r)
        let s = TrainScreen(t)
        XCTAssertEqual(s.welcome?.asBefore, true)
        // The hero still says what the lighter start would be.
        XCTAssertEqual(s.welcome?.percent, 90)
        XCTAssertEqual(s.rows[0].weight, "100 kg"); XCTAssertEqual(s.rows[0].why, "Your weight from before the break.")
        var l = LogSheet(t)
        XCTAssertEqual(l.lifts[0].sets.map(\.weight), [100, 100, 100]); XCTAssertEqual(l.lifts[0].whyNow, "Your weight from before the break.")
        // Lifted at the old weight: an ordinary session, not a comeback one.
        for i in 0..<3 { l.lifts[0].sets[i].done = true }
        var saved = r; LogDraftTests.apply(l.saveRecords(nowMs: Self.now), &saved)
        XCTAssertEqual(LogDraftTests.lifts(l.saveRecords(nowMs: Self.now))[0].bool("wasReintroSet"), false)
        XCTAssertEqual(LogDraftTests.lifts(l.saveRecords(nowMs: Self.now))[0].number("weight"), 100)
        // Logged: the welcome is gone.
        XCTAssertNil(TrainScreen(LogDraftTests.today(saved)).welcome)
        // Asked for the old weight but lifted lighter: saved as a comeback set, so the quick way back runs next time.
        var light = LogSheet(t)
        light.setValue(lift: 0, set: 0, field: "kg", 85)
        for i in 0..<3 { light.lifts[0].sets[i].done = true }
        XCTAssertEqual(LogDraftTests.lifts(light.saveRecords(nowMs: Self.now))[0].bool("wasReintroSet"), true)
        // Start lighter takes the choice back.
        let back = w.choose(asPlanned: false, records: r)
        XCTAssertEqual(back.count, 1); XCTAssertNil(back[0].value)
        LogDraftTests.apply(back, &r)
        XCTAssertEqual(TrainScreen(LogDraftTests.today(r)).rows[0].weight, "90 kg")
        // The choice is for its day only: tomorrow the rule is itself again.
        var next = LogDraftTests.bag([Self.squat], [Self.did(24, 100)])
        next.set("settings:breakOverride", .object(JSONObject([("date", .string(Day.shift(Self.T, -1)))])))
        XCTAssertEqual(TrainScreen(LogDraftTests.today(next)).rows[0].weight, "90 kg")
    }
    /// The rule itself: asked for the old weights, a break holds the working weight and nothing else changes.
    func testRuleHonoursTheOverride() {
        let h = [log(24, 105, [6, 6, 6])]
        let s = FormulaFixTests.next("Back Squat", "strength", h) { $0.asBeforeBreak = true }
        XCTAssertEqual(s.weight, 105); XCTAssertEqual(s.action, "hold"); XCTAssertFalse(s.isReintro); XCTAssertEqual(s.why, .asBefore)
        // No break: the flag does nothing.
        let n = FormulaFixTests.next("Back Squat", "strength", [log(3, 105, [6, 6, 6])], lifted: [3]) { $0.asBeforeBreak = true }
        XCTAssertEqual(n, FormulaFixTests.next("Back Squat", "strength", [log(3, 105, [6, 6, 6])], lifted: [3]))
    }

    /// The picture's made-up data: the sample with its last lifting sessions taken out shows the welcome.
    func testWelcomeDemo() {
        var r = TrainTests.records
        XCTAssertNil(TrainScreen(Today(day: TrainTests.day, records: r, content: TrainMoreTests.content, sessionType: "strength")).welcome)
        LogDraftTests.apply(WelcomeBack.demo(Today(day: TrainTests.day, records: r, content: TrainMoreTests.content, sessionType: "strength")), &r)
        let s = TrainScreen(Today(day: TrainTests.day, records: r, content: TrainMoreTests.content, sessionType: "strength"))
        XCTAssertEqual(s.welcome?.figure, "24 days off")
        XCTAssertEqual(s.welcome?.line, "Start at about 90% of your old weights. You will be back to them in two weeks or so.")
        XCTAssertEqual(s.rows[0].why, "You did 105 \u{00D7} 5. Down for the break.")
        XCTAssertEqual(s.state, .planned)
        XCTAssertTrue(s.rows.contains { $0.why?.hasSuffix("Down for the break.") == true }, "\(s.rows.map { $0.why ?? "-" })")
        print("welcome demo:", s.welcome!.figure, "|", s.welcome!.line, "|", s.rows.map { "\($0.name) \($0.dose) \($0.weight ?? "") \($0.why ?? "-")" })
    }
    func testSampleWhyLines() {
        let t = Today(day: TrainTests.day, records: TrainTests.records, content: TrainMoreTests.content, sessionType: "strength")
        let s = TrainScreen(t), l = LogSheet(t)
        print("sample why:", s.rows.map { "\($0.name) \($0.dose) \($0.weight ?? "") \($0.why ?? "-")" }, l.lifts.map { $0.whyNow ?? "-" })
        XCTAssertTrue(s.rows.contains { $0.why != nil })
    }
}
