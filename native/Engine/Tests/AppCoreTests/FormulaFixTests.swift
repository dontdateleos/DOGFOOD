import Foundation
import XCTest
@testable import Engine
@testable import AppCore
import StoreCore

/* The training formulas put right after the 2026-12-22 review, each with the made-up case that
   showed the problem (docs/swift/MODELS.md has the simulations). */
final class FormulaFixTests: XCTestCase {
    typealias P = Progression
    static let content = try! EngineContent(librariesJSON: Data(contentsOf: TrainTests.root.appendingPathComponent("spec/libraries.json")),
                                            constantsJSON: Data(contentsOf: TrainTests.root.appendingPathComponent("spec/constants.json")))
    static let L = content.library
    static let today = "2026-06-17"

    // MARK: next weights

    static func log(_ ago: Int, _ w: Double, _ reps: [Double], rir: Double? = nil, back: Bool = false, prefilled: Bool = false, from: String = today) -> P.Logged {
        var o: [String: Any] = ["date": Day.shift(from, -ago), "weight": w, "reps": reps.reduce(0, +) / Double(reps.count), "repsPerSet": reps, "sets": reps.count]
        if let rir { o["effort"] = ["rir": rir, "source": "logged", "level": rir <= 1 ? "near_failure" : rir <= 2 ? "moderate" : "submaximal"] }
        if back { o["wasReintroSet"] = true }
        if prefilled { o["repsPrefilled"] = true }
        return try! JSONDecoder().decode(P.Logged.self, from: JSONSerialization.data(withJSONObject: o))
    }
    static func next(_ name: String, _ focus: String, _ h: [P.Logged], main: Bool = true, lifted: [Int] = [], _ set: (inout P.Context) -> Void = { _ in }) -> P.Suggestion {
        let id = content.guess(name)!.exerciseId
        var ex = PlannedExercise(exerciseId: id, name: L[id]!.name, area: L[id]!.area, repLow: nil, repHigh: nil); ex.isMainLift = main
        var c = P.Context(today: today); c.weekInBlock = 2; c.barStep = 2.5
        c.liftDates = lifted.map { Day.shift(today, -$0) }
        set(&c)
        return P.suggest(ex, focusKey: focus, history: h, context: c, library: L)
    }

    /// A lift done every 10 or 14 days, while lifting regularly, moves up like any other.
    func testRareLiftsAreNotBreaks() {
        for ago in [10, 14, 20] {
            let s = Self.next("Romanian Deadlift", "hypertrophy", [Self.log(ago, 90, [12, 12, 12])], lifted: Array(stride(from: 1, to: ago, by: 3)))
            XCTAssertEqual(s.action, "add_weight", "\(ago)"); XCTAssertGreaterThan(s.weight!, 90)
        }
        // Two weeks off everything holds too; three weeks off is a break.
        XCTAssertGreaterThan(Self.next("Back Squat", "strength", [Self.log(14, 100, [6, 6, 6])]).weight!, 100)
        let b = Self.next("Back Squat", "strength", [Self.log(21, 100, [6, 6, 6])])
        XCTAssertEqual(b.weight, 90); XCTAssertTrue(b.isReintro)
    }

    /// One lift left alone for weeks while the others went on: 5%, or 10% past three months.
    func testLiftLeftAlone() {
        let busy = Array(stride(from: 1, to: 120, by: 3))
        let a = Self.next("Back Squat", "strength", [Self.log(35, 100, [6, 6, 6])], lifted: busy)
        XCTAssertEqual(a.weight, 95); XCTAssertTrue(a.note!.hasPrefix("Not done for 5 weeks"), a.note!)
        XCTAssertEqual(Self.next("Back Squat", "strength", [Self.log(100, 100, [6, 6, 6])], lifted: busy).weight, 90)
        // Done monthly: the visit after the lighter one goes back up, so it never spirals down.
        let c = Self.next("Back Squat", "strength", [Self.log(30, 95, [6, 6, 6], rir: 3, back: true), Self.log(60, 100, [6, 6, 6])], lifted: busy)
        XCTAssertEqual(c.weight, 100)
    }

    /// The cut comes off the weight from before the break, not off a comeback weight, and never adds up.
    func testSecondBreakMidComeback() {
        let s = Self.next("Back Squat", "strength", [Self.log(25, 85, [6, 6, 6], back: true), Self.log(60, 100, [6, 6, 6])])
        XCTAssertEqual(s.weight, 85)
    }

    /// The way back: big steps while the reps and reserve say so, up to the old weight and no further.
    func testComebackSteps() {
        func back(_ w: Double, _ reps: [Double], _ rir: Double?, pre: Bool = false) -> P.Suggestion {
            Self.next("Back Squat", "strength", [Self.log(3, w, reps, rir: rir, back: true, prefilled: pre), Self.log(100, 100, [6, 6, 6])], lifted: [3])
        }
        XCTAssertEqual(back(75, [6, 6, 6], 3).weight, 90)                 // easy: 20%
        XCTAssertTrue(back(75, [6, 6, 6], 3).isReintro)
        XCTAssertEqual(back(75, [6, 6, 6], nil).weight, 82.5)             // top reps, reserve unknown: 10%
        XCTAssertEqual(back(90, [6, 6, 6], 3).weight, 100)                // never past the old weight
        XCTAssertFalse(back(90, [6, 6, 6], 3).isReintro)
        XCTAssertLessThanOrEqual(back(75, [3, 3, 3], 0).weight!, 75)      // the reps don't support more
        XCTAssertEqual(back(75, [6, 6, 6], nil, pre: true).weight, 75)    // reps nobody touched earn nothing
    }

    /// A jump over 20% waits for reps that support the new weight, instead of waiting for ever.
    func testLightWeightsHaveAWayOut() {
        func raise(_ r: Double) -> P.Suggestion { Self.next("Dumbbell Lateral Raise", "hypertrophy", [Self.log(3, 4, [r, r, r])], main: false) }
        XCTAssertEqual(raise(20).weight, 4); XCTAssertTrue(raise(20).note!.contains("Next jump"), raise(20).note!)
        XCTAssertGreaterThan(raise(30).weight!, 4)
    }

    /// Jumps you can load: 5 kg with home plates; whole 5 lb steps in lb.
    func testPlatesAndPounds() {
        let h = [Self.log(3, 60, [12, 12, 12])]
        XCTAssertEqual(Self.next("Barbell Bench Press", "hypertrophy", h).weight, 62.5)
        XCTAssertEqual(Self.next("Barbell Bench Press", "hypertrophy", h) { $0.barStep = 5 }.weight, 65)
        let lb = 0.45359237
        let p = Self.next("Barbell Bench Press", "hypertrophy", [Self.log(3, 135 * lb, [12, 12, 12])]) { $0.lb = true }
        XCTAssertEqual(p.weight! / lb, 140, accuracy: 0.01)
    }

    /// The buttons stop at 3, so 3 means 3 or more and can earn the quicker jump.
    func testThreeInReserve() {
        let easy = Self.next("Barbell Bench Press", "hypertrophy", [Self.log(3, 60, [9, 9, 9], rir: 3)])
        XCTAssertEqual(easy.action, "add_weight"); XCTAssertTrue(easy.fastLane); XCTAssertEqual(easy.note, "+2.5kg — 3+ reps left last time")
        XCTAssertEqual(Self.next("Barbell Bench Press", "hypertrophy", [Self.log(3, 60, [9, 9, 9], rir: 2)]).action, "add_reps")
    }

    /// Stopping short as told is not "too heavy".
    func testReserveBeforeTooHeavy() {
        XCTAssertEqual(Self.next("Barbell Bench Press", "hypertrophy", [Self.log(3, 60, [6, 6, 6], rir: 3)]).weight, 60)
        XCTAssertLessThan(Self.next("Barbell Bench Press", "hypertrophy", [Self.log(3, 60, [5, 5, 5], rir: 0)]).weight!, 60)
    }

    // MARK: records for the rest

    static let start = "2026-04-06"
    static func ms(_ d: String, _ h: Double = 7.5) -> Double { TrainTests.day.nowMs + Double(Day.between(today, d)) * 864e5 + (h - 7.5) * 36e5 }
    static func J(_ x: Any) -> JSONValue { try! JSONParser.parse(String(data: JSONSerialization.data(withJSONObject: x), encoding: .utf8)!) }
    typealias R = [(String, JSONValue)]
    static func bag(_ rs: R...) -> RecordBag { var b = RecordBag(); for r in rs { for x in r { b.set(x.0, x.1) } }; return b }
    static func ex(_ name: String, _ w: Double, _ reps: [Double], ws: [Double]? = nil, rir: Double? = nil, prefilled: Bool = false) -> [String: Any] {
        let id = content.guess(name)!.exerciseId, l = L[id]!
        var o: [String: Any] = ["name": l.name, "exerciseId": id, "area": l.area!, "sets": reps.count, "reps": reps.reduce(0, +) / Double(reps.count), "repsPerSet": reps, "weight": w, "weightPerSet": ws ?? reps.map { _ in w },
                                "volume": zip(reps, ws ?? reps.map { _ in w }).map(*).reduce(0, +)]
        if let rir { o["effort"] = ["rir": rir, "source": "logged"] }
        if prefilled { o["repsPrefilled"] = true }
        return o
    }
    static func lift(_ d: String, _ e: [[String: Any]]) -> R { [("training:\(d):s", J(["date": d, "slot": "am", "type": "strength", "timestamp": ms(d), "durationMin": 50, "exercises": e, "totalVolume": e.reduce(0.0) { $0 + ($1["volume"] as! Double) }]))] }
    static func mornings(_ from: String, _ n: Int) -> R { (0..<n).map { let d = Day.shift(from, $0); return ("entry:\(d)", J(["date": d, "durationHrs": 8.0, "restingHR": 55, "hrv": 60])) } }
    static func day(_ d: String, _ h: Double = 20) -> AppDay { AppDay(today: d, nowMs: ms(d, h), timeZone: TrainTests.day.timeZone) }
    static func score(_ d: String, _ b: RecordBag) -> Performance.Score? {
        Performance.session(d, Readings.inputs(day: day(d), records: b, content: content), plan: Readings.planLookup(b)).first
    }

    // MARK: scores

    /// Tapping reps in reserve on some days only does not move the score.
    func testReserveTappedNowAndThen() throws {
        func past(_ rir: Double?) -> R { (0..<20).flatMap { Self.lift(Day.shift(Self.start, $0 * 3), [Self.ex("Back Squat", 100, [5, 5, 5], rir: rir)]) } }
        let block: R = [("settings:blockConfig", Self.J(["length": 8, "anchor": "2026-06-01", "auto": false, "blockIndex": 0]))]   // no deload week in the way
        let d = Day.shift(Self.start, 60), m = block + Self.mornings(Self.start, 70)
        XCTAssertEqual(try XCTUnwrap(Self.score(d, Self.bag(m, past(nil), Self.lift(d, [Self.ex("Back Squat", 100, [5, 5, 5], rir: 3)])))).score, 50)
        XCTAssertEqual(try XCTUnwrap(Self.score(d, Self.bag(m, past(3), Self.lift(d, [Self.ex("Back Squat", 100, [5, 5, 5])])))).score, 50)
        XCTAssertGreaterThan(try XCTUnwrap(Self.score(d, Self.bag(m, past(nil), Self.lift(d, [Self.ex("Back Squat", 105, [5, 5, 5])])))).score, 80)
        // Logged every time, it counts: the same weight and reps with more left is a better day.
        XCTAssertGreaterThan(try XCTUnwrap(Self.score(d, Self.bag(m, past(1), Self.lift(d, [Self.ex("Back Squat", 100, [5, 5, 5], rir: 3)])))).score, 80)
    }

    /// Heavy fives and tens in turn, as strong as ever: both score about 50 (they were 86 and 21).
    func testHeavyAndVolumeDays() throws {
        let past = (0..<24).flatMap { Self.lift(Day.shift(Self.start, $0 * 3), [$0 % 2 == 0 ? Self.ex("Back Squat", 130, [5, 5, 5]) : Self.ex("Back Squat", 105, [10, 10, 10])]) }
        let b = Self.bag(Self.mornings(Self.start, 80), past)
        for i in [22, 23] { XCTAssertEqual(try XCTUnwrap(Self.score(Day.shift(Self.start, i * 3), b)).score, 50, "\(i)") }
    }

    static func runRec(_ d: String, _ km: Double, _ min: Double, _ hr: Double, _ type: String) -> R {
        [("training:\(d):r", J(["date": d, "slot": "am", "type": "run", "timestamp": ms(d), "distanceKm": km, "durationMin": min, "runType": type])),
         ("entry:\(d)", J(["date": d, "durationHrs": 8.0, "restingHR": 55, "appleRuns": [["durationMin": min, "distanceKm": km, "avgHR": hr]]]))]
    }
    /// An ordinary hill run is not a bad easy run (it scored 1).
    func testRunsAgainstTheirOwnKind() throws {
        var r = Self.mornings(Self.start, 70)
        for i in 0..<20 { r += Self.runRec(Day.shift(Self.start, i * 3), 6, 36, 140, "easy") }
        for i in 0..<5 { r += Self.runRec(Day.shift(Self.start, i * 9 + 2), 6, 40, 165, "hills") }
        let d = Day.shift(Self.start, 61)
        XCTAssertEqual(try XCTUnwrap(Self.score(d, Self.bag(r, Self.runRec(d, 6, 40, 165, "hills")))).score, 50)
    }

    // MARK: fatigue and cardio

    /// Cardio logged by hand tires you as much as the same ride from the watch, and never twice.
    func testCardioInFatigue() {
        func morning(watch: Bool, hand: Double?) -> Double {
            var r = Self.mornings("2026-04-20", 59)
            for i in 0..<20 { r += Self.lift(Day.shift("2026-04-20", i * 2), [Self.ex("Back Squat", 100, [5, 5, 5])]) }
            for i in 0..<14 {
                let d = Day.shift("2026-06-03", i)
                if watch { r.append(("entry:\(d)", Self.J(["date": d, "durationHrs": 8.0, "restingHR": 55, "hrv": 60, "appleWorkouts": [["kind": "cycle", "start": ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Self.ms(d, 7.5) / 1000)), "durationMin": 60]]]))) }
                if let hand { r.append(("training:\(d):c", Self.J(["date": d, "slot": "am", "type": "cardio", "machine": "bike", "timestamp": Self.ms(d, hand), "durationMin": 60, "effort": "hard"]))) }
            }
            return Readiness.compute(asOf: Self.today, Readings.inputs(day: Self.day(Self.today, 7.5), records: Self.bag(r), content: Self.content)).shown
        }
        let none = morning(watch: false, hand: nil), hand = morning(watch: false, hand: 8.6)
        XCTAssertLessThan(hand, none - 5)
        XCTAssertEqual(morning(watch: true, hand: 8.6), hand)     // logged as it ended
        XCTAssertEqual(morning(watch: true, hand: 20), hand)      // logged that evening
    }

    /// The week's minutes: hard rides count double, a short log hides only its own copy, a run only the watch saw counts.
    func testWeekMinutes() {
        let d = "2026-06-16"
        func en(_ o: [String: Any]) -> R { [("entry:\(d)", Self.J(["date": d, "restingHR": 55].merging(o) { $1 }))] }
        func week(_ r: R) -> Double { Cardio.weeks(Self.bag(r), today: Self.today, n: 1)[0] }
        func ride(_ hr: Double) -> R { en(["appleWorkouts": [["kind": "cycle", "durationMin": 75, "avgHR": hr]]]) }
        XCTAssertEqual(week(ride(165)), 150); XCTAssertEqual(week(ride(110)), 75)
        let bike: R = [("training:\(d):c", Self.J(["date": d, "type": "cardio", "machine": "bike", "timestamp": Self.ms(d), "durationMin": 10, "effort": "easy"]))]
        XCTAssertEqual(week(ride(165) + bike), 160)
        let same: R = [("training:\(d):c", Self.J(["date": d, "type": "cardio", "machine": "bike", "timestamp": Self.ms(d), "durationMin": 75, "effort": "hard"]))]
        XCTAssertEqual(week(ride(165) + same), 150)
        XCTAssertEqual(week(en(["appleRuns": [["durationMin": 40, "distanceKm": 7]]])), 80)
        func ran(_ km: Double, _ min: Double) -> R { [("training:\(d):r", Self.J(["date": d, "type": "run", "durationMin": min, "distanceKm": km]))] }
        XCTAssertEqual(week(ran(7, 40) + en(["appleRuns": [["durationMin": 40, "distanceKm": 7]]])), 80)
        XCTAssertEqual(week(ran(4, 38)), 38)      // 9:30 a km is mostly walking
    }

    // MARK: the run shortened today

    func testRunCut() {
        // Two of the last four weeks had running, last week none: still checked.
        XCTAssertNotNil(AutoAdjust.runLoadCut(weeks: [0, 20, 20, 20], past6: 10, planned: 16))
        XCTAssertNil(AutoAdjust.runLoadCut(weeks: [0, 0, 0, 0], past6: 0, planned: 8))
        // Within the week's room but far past the longest run of the month.
        XCTAssertNil(AutoAdjust.runLoadCut(weeks: [40, 40, 40, 40], past6: 20, planned: 15))
        XCTAssertEqual(AutoAdjust.runLoadCut(weeks: [40, 40, 40, 40], past6: 20, planned: 15, longest: 10), 11)
        XCTAssertNil(AutoAdjust.runLoadCut(weeks: [40, 40, 40, 40], past6: 20, planned: 11, longest: 10))
    }
    /// Fewer than four runs in the month is too little to judge a longest run by.
    func testLongestRunNeedsHistory() {
        func inputs(_ n: Int) -> Double? { AutoAdjust.runLoadInputs(Self.bag((0..<n).flatMap { Self.runRec(Day.shift(Self.today, -3 - 4 * $0), 6 + Double($0), 40, 140, "easy") }), today: Self.today).longest }
        XCTAssertNil(inputs(3)); XCTAssertEqual(inputs(4), 9)
    }

    // MARK: stalls, goals, new bests

    func planner(_ r: R, _ d: String) -> Plan.Planner {
        PlanBridge.planner(Self.bag([("settings:blockConfig", Self.J(["length": 8, "anchor": "2026-05-04", "auto": false, "blockIndex": 0]))], r), content: Self.content, today: d)
    }
    /// One drop set of 15 at 60 kg is not a 100 kg set of 15.
    func testDropSetIsNotABest() {
        let r = (0..<6).flatMap { i -> R in
            let d = Double(i)
            return Self.lift(Day.shift("2026-05-04", i * 3), i == 0 ? [Self.ex("Back Squat", 100, [5, 5, 15], ws: [100, 100, 60]), Self.ex("Bench Press", 80, [5, 5, 15], ws: [80, 80, 50])]
                             : [Self.ex("Back Squat", 100 + 2.5 * d, [5, 5, 5]), Self.ex("Bench Press", 80 + 1.25 * d, [5, 5, 5])])
        }
        let rep = planner(r, "2026-05-21").liftStallReport()
        XCTAssertEqual(rep.lifts.map(\.status), ["moving", "moving"]); XCTAssertFalse(rep.trigger)
        let down = (0..<7).flatMap { i in Self.lift(Day.shift("2026-05-04", i * 3), [Self.ex("Back Squat", i < 4 ? 110 : 102.5, [5, 5, 5]), Self.ex("Bench Press", i < 4 ? 80 : 75, [5, 5, 5])]) }
        XCTAssertTrue(planner(down, "2026-05-24").liftStallReport().trigger)
    }
    /// More reps at the same weight is progress toward a strength goal.
    func testRepsMoveAGoal() {
        func goals(_ gain: Double) -> Bool {
            var r: R = (0..<12).flatMap { i in Self.lift(Day.shift("2026-05-04", i * 3), [Self.ex("Back Squat", 100, Array(repeating: 5 + (gain * Double(i)).rounded(.down), count: 3)), Self.ex("Bench Press", 80, Array(repeating: 5 + (gain * Double(i)).rounded(.down), count: 3))]) }
            r.append(("goals:2026-05-01", Self.J(["date": "2026-05-01", "list": [["type": "strength", "targetExercise": "Back Squat", "targetWeight": 140, "detail": "Squat 140"], ["type": "strength", "targetExercise": "Bench Press", "targetWeight": 100, "detail": "Bench 100"]]])))
            return planner(r, "2026-06-08").checkDeloadSignal() == nil
        }
        XCTAssertTrue(goals(0.5)); XCTAssertFalse(goals(0))
    }

    func testNewBests() {
        func best(_ n: String, _ a: (Double, Double), _ b: (Double, Double), prefilled: Bool = false) -> SessionDone.BestKind? {
            let r = Self.bag([("bodymetrics:2026-04-06", Self.J(["date": "2026-04-06", "weight": 80]))], Self.lift("2026-06-10", [Self.ex(n, a.0, [a.1])]), Self.lift(Self.today, [Self.ex(n, b.0, [b.1], prefilled: prefilled)]))
            let all = r.keys(prefix: "training:").compactMap { r.object($0) }
            return SessionDone.bestLift(all.first { $0.string("date") == Self.today }!, all: all, body: .init(r, Self.content))?.kind
        }
        XCTAssertNil(best("Bench Press", (80, 3), (60, 15)))
        XCTAssertNil(best("Bench Press", (100, 1), (70, 14)))
        XCTAssertEqual(best("Bench Press", (100, 5), (90, 10)), .estimatedMax)
        XCTAssertEqual(best("Deadlift", (200, 1), (202, 1)), .heaviest)
        XCTAssertEqual(best("Bench Press", (100, 5), (110, 1)), .heaviest)
        XCTAssertNil(best("Bench Press", (100, 3), (102.5, 3), prefilled: true))    // a planned set nobody touched
        XCTAssertEqual(best("Pull-Up", (0, 8), (0, 12)), .mostReps)
        XCTAssertNil(best("Pull-Up", (10, 5), (5, 6)))
        XCTAssertNil(best("Bench Press", (100, 5), (100, 5)))
    }

    // MARK: rest

    func testRestTable() {
        func rest(_ id: String, _ focus: String?, main: Bool = false, len: Double? = 60) -> Double { RestTable.seconds(Self.L[Self.content.guess(id)!.exerciseId], focus: focus, isMain: main, sessionLength: len) }
        XCTAssertEqual(rest("Back Squat", "strength", main: true), 180); XCTAssertEqual(rest("Back Squat", "hypertrophy", main: true), 120)
        XCTAssertEqual(rest("Barbell Row", "strength"), 120); XCTAssertEqual(rest("Dumbbell Lateral Raise", "strength"), 75)
        XCTAssertEqual(rest("Back Squat", "strength", main: true, len: 30), 150)
        XCTAssertEqual(rest("Barbell Row", nil, len: 30), 90); XCTAssertEqual(rest("Dumbbell Lateral Raise", nil, len: 30), 60)
    }
}
