import XCTest
import Engine
import StoreCore
@testable import AppCore

/* The Plan tab's audit (docs/swift/PLAN-TAB-AUDIT.md): what a save may and may not touch, the easy
   week, Rebalance, race times and the weeks after a race. Made-up records only. */
final class PlanTabTests: XCTestCase {
    static let content = RecoverFuelTests.content
    // Wednesday.
    static let day = AppDay(today: "2026-06-17", nowMs: 1_781_690_400_000, timeZone: TimeZone(identifier: "UTC")!)
    static func bag(_ m: [String: String]) -> RecordBag {
        var b = RecordBag()
        for (k, v) in m { b.set(k, try! JSONParser.parse(v)) }
        return b
    }
    static func planned(goal: String = #"{"type":"strength","role":"main","targetExercise":"Back Squat","targetWeight":120}"#,
                        setup: String = #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#, weeks: Int = 2) -> RecordBag {
        var b = bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(goal)],\"skillGoals\":[]}", "settings:trainingSetup": setup])
        var s = ProgramSetup(day: day, records: b, content: content); s.weeks = weeks
        apply(s.generate(day: day, records: b, content: content).writes, &b)
        return b
    }
    static func apply(_ w: [RecordWrite], _ b: inout RecordBag) { for x in w { b.set(x.key, x.value) } }
    static func plan(_ b: RecordBag) -> [String: JSONValue] { Dictionary(uniqueKeysWithValues: b.keys(prefix: "weekplan:").map { ($0, b[$0]!) }) }
    static func sets(_ b: RecordBag) -> Double {
        b.keys(prefix: "weekplan:2026-06-1").compactMap { b.object($0) }.filter { $0.string("type") == "strength" }
            .flatMap { $0.object("details")?.objects("exercises") ?? [] }.reduce(0) { $0 + ($1.number("sets") ?? 0) }
    }

    func testSavingTheSameGoalsOrARungLeavesThePlanAlone() {
        let b = Self.planned()
        XCTAssertFalse(Self.plan(b).isEmpty)
        let same = GoalSave.save(Goals.board(day: Self.day, records: b), day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(same.writes.contains { $0.key.hasPrefix("weekplan:") }); XCTAssertEqual(same.toasts, ["Goals saved"])
        let rung: [JSONValue] = GoalSave.standing(b, today: Self.day.today).skills + [try! JSONParser.parse(#"{"category":"exercise","skill":"pullup","levelIndex":2,"isMaintenance":true}"#)]
        XCTAssertFalse(GoalSave.save(Goals.board(day: Self.day, records: b), skillGoals: rung, day: Self.day, records: b, content: Self.content).writes.contains { $0.key.hasPrefix("weekplan:") })
    }

    func testAReplanKeepsCoachMovedAndSwappedDays() throws {
        var b = Self.planned()
        let from = try XCTUnwrap(b.keys(prefix: "weekplan:2026-06-19").first).split(separator: ":")
        let mv = TrainMore.moveDay(String(from[1]), to: "2026-06-20", day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(mv.isError); Self.apply(mv.writes, &b)
        b.set("weekplan:2026-06-24:am", try JSONParser.parse(#"{"type":"strength","details":{"planSessionId":"c1","exercises":[{"name":"Bench Press","sets":3}]}}"#))
        let moved = b.keys(prefix: "weekplan:2026-06-20").map { ($0, b[$0]) }
        XCTAssertFalse(moved.isEmpty)
        var goals = Goals.board(day: Self.day, records: b); goals[0].type = "hypertrophy"; goals[0].targetWeight = nil; goals[0].targetExercise = ""
        let r = GoalSave.save(goals, day: Self.day, records: b, content: Self.content)
        XCTAssertGreaterThan(r.rebuilt, 0)
        let liftsBefore = Self.lifts(b, "2026-06-15")
        Self.apply(r.writes, &b)
        for (k, v) in moved { XCTAssertEqual(b[k], v) }
        XCTAssertEqual(b.object("weekplan:2026-06-24:am")?.object("details")?.string("planSessionId"), "c1")
        XCTAssertLessThanOrEqual(Self.lifts(b, "2026-06-15"), liftsBefore + 1, "the moved lift counts towards the week")
    }
    static func lifts(_ b: RecordBag, _ monday: String) -> Int {
        (0..<7).flatMap { d in ["am", "pm"].compactMap { b.object("weekplan:\(Day.shift(monday, d)):\($0)") } }.filter { $0.string("type") == "strength" }.count
    }

    func testTheDeloadBoxLightensTheWeekAndGivesItBack() {
        var b = Self.planned(weeks: 1)
        let full = Self.sets(b), before = Self.plan(b)
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content)
        s.deload = true
        Self.apply(s.saveWrites(day: Self.day, records: b, content: Self.content), &b)
        XCTAssertLessThan(Self.sets(b), full * 0.75); XCTAssertGreaterThan(Self.sets(b), 0)
        XCTAssertTrue(ProgramSetup(day: Self.day, records: b, content: Self.content).deload)
        s.deload = false
        Self.apply(s.saveWrites(day: Self.day, records: b, content: Self.content), &b)
        XCTAssertEqual(Self.sets(b), full)
        XCTAssertEqual(Set(before.keys), Set(Self.plan(b).keys))
        // Ticked first, then generated: easy too, and the mark stays.
        var e = Self.bag(["goals:2026-06-01": #"{"date":"2026-06-01","list":[{"type":"strength","role":"main","targetExercise":"Back Squat","targetWeight":120}]}"#,
                          "settings:trainingSetup": #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#])
        var s2 = ProgramSetup(day: Self.day, records: e, content: Self.content); s2.deload = true
        Self.apply(s2.saveWrites(day: Self.day, records: e, content: Self.content), &e)
        Self.apply(s2.generate(day: Self.day, records: e, content: Self.content).writes, &e)
        XCTAssertLessThan(Self.sets(e), full * 0.75); XCTAssertGreaterThan(Self.sets(e), 0)
        XCTAssertEqual(e.object("weekmeta:2026-06-15")?.bool("deload"), true)
        XCTAssertEqual(e.object("weekmeta:2026-06-15")?.bool("manual"), true)
    }

    func testSplitAndMobilityStayThroughAReplan() {
        var b = Self.planned(weeks: 1)
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content)
        s.split = "ppl"; s.flags["includeMobility"] = false; s.sessionLength = "30"
        XCTAssertTrue(s.generate(day: Self.day, records: b, content: Self.content).full, "planned already: a replan is offered")
        let r = s.replan(day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(r.failed); Self.apply(r.writes, &b)
        let again = ProgramSetup(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(again.split, "ppl"); XCTAssertEqual(again.flags["includeMobility"], false)
        let tags = Set(b.keys(prefix: "weekplan:").compactMap { b.object($0)?.object("details")?.string("workoutTag") })
        XCTAssertTrue(tags.isSubset(of: ["push", "pull", "legs"]), "\(tags)")
        XCTAssertFalse(b.keys(prefix: "weekplan:").contains { b.object($0)?.string("type") == "mobility" })
    }

    func testRebalanceLeavesTodayDoneAndLoneAndEveningMobility() {
        let lift = #"{"type":"strength","details":{"exercises":[]}}"#
        let setup = #"{"availableDays":["Mon","Tue","Wed","Thu","Fri","Sat","Sun"],"multiSessionOk":false}"#
        let done = Self.bag(["settings:trainingSetup": setup, "training:2026-06-17:1": #"{"date":"2026-06-17","type":"strength"}"#, "weekplan:2026-06-21:am": lift])
        XCTAssertTrue(ProgramMore.rebalance(day: Self.day, records: done, content: Self.content).writes.isEmpty)
        var two = Self.bag(["settings:trainingSetup": setup, "weekplan:2026-06-20:am": lift, "weekplan:2026-06-21:am": lift, "weekplan:2026-06-20:pm": #"{"type":"mobility","details":{}}"#])
        let o = ProgramMore.rebalance(day: Self.day, records: two, content: Self.content)
        XCTAssertFalse(o.isError); Self.apply(o.writes, &two)
        XCTAssertEqual(two.keys(prefix: "weekplan:").sorted(), ["weekplan:2026-06-17:am", "weekplan:2026-06-20:pm", "weekplan:2026-06-21:am"])
    }

    func testClearKeepsTheCoachAndTheDaysGone() {
        let b = Self.bag(["weekplan:2026-06-15:am": #"{"type":"run","details":{}}"#, "weekplan:2026-06-18:am": #"{"type":"run","details":{}}"#,
                          "weekplan:2026-06-19:am": #"{"type":"strength","details":{"planSessionId":"x"}}"#])
        let o = ProgramMore.clearAll(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(o.writes.map(\.key), ["weekplan:2026-06-18:am"])
    }

    func testRaceTimesAreReadOrRefused() {
        XCTAssertEqual(Goals.raceTime("1:45", km: 21.1), 105); XCTAssertEqual(Goals.raceTime("1h45", km: 21.1), 105)
        XCTAssertEqual(Goals.raceTime("25:20", km: 5), 25.333); XCTAssertEqual(Goals.raceTime("50", km: 10), 50)
        XCTAssertEqual(Goals.raceTime("1:45:30", km: nil), 105.5); XCTAssertEqual(Goals.raceTime("4.5", km: 1), 4.5)
        for bad in ["1:75", "9999", "abc", "", "1:3"] { XCTAssertNil(Goals.raceTime(bad, km: 10), bad) }
        XCTAssertNil(Goals.raceTime("5:00", km: 10))
    }

    func testTheWeekPageMatchesByKind() {
        let b = Self.bag(["weekplan:2026-06-16:am": #"{"type":"run","details":{}}"#, "training:2026-06-16:1": #"{"date":"2026-06-16","type":"strength","timestamp":1,"exercises":[]}"#,
                          "weekplan:2026-06-18:am": #"{"type":"mobility","details":{}}"#])
        let w = BlockWeek(day: Self.day, records: b, content: Self.content, start: "2026-06-15", week: 1, deload: false)
        XCTAssertEqual(w.kept, "0 of 1 planned done")
        XCTAssertEqual(w.rows[1].bits.map(\.text), ["Lift", "Run \u{00B7} missed"]); XCTAssertEqual(w.rows[3].bits.map(\.text), ["Mobility \u{00B7} planned"])
    }

    /// Weekly planned kilometres by week, for a runner on `km` a week.
    static func runWeeks(goal: String, setup: String, runs: [(Int, Double)], weeks: Int = 8) -> [(total: Double, long: Double)] {
        var m = ["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(goal)]}", "settings:trainingSetup": setup]
        for (ago, km) in runs { let d = Day.shift(day.today, -ago); m["training:\(d):1"] = "{\"date\":\"\(d)\",\"type\":\"run\",\"runType\":\"easy\",\"distanceKm\":\(km),\"durationMin\":\(km * 6.5)}" }
        var b = bag(m)
        var s = ProgramSetup(day: day, records: b, content: content); s.weeks = weeks
        apply(s.generate(day: day, records: b, content: content).writes, &b)
        var out: [(total: Double, long: Double)] = []
        for w in 0..<weeks {
            var total = 0.0, long = 0.0
            for d in 0..<7 {
                for sl in ["am", "pm"] {
                    let key: String = "weekplan:" + Day.shift("2026-06-15", w * 7 + d) + ":" + sl
                    guard let o = b.object(key), o.string("type") == "run", let det = o.object("details"), det.string("runType") != "race" else { continue }
                    let km = det.number("distanceKm") ?? 0
                    total += km; long = max(long, km)
                }
            }
            out.append((total, long))
        }
        return out
    }
    static let four: [(Int, Double)] = [(6, 10), (8, 7), (10, 7), (13, 10), (15, 7), (17, 7), (20, 10), (22, 7), (24, 7), (27, 10), (29, 7), (31, 7)]
    func testTheWeeksAfterARaceBuildBack() {
        let setup = #"{"availableDays":["Tue","Thu","Sun"],"sessionLength":"90"}"#
        let w = Self.runWeeks(goal: #"{"type":"running","role":"main","targetDistance":21.1,"targetDate":"2026-07-12"}"#, setup: setup, runs: Self.four)
        print("half", w)
        for i in 6..<8 where w[i - 1].total > 0 { XCTAssertLessThanOrEqual(w[i].total, w[i - 1].total * 1.35) }
        XCTAssertLessThan(w[6].total, w.prefix(4).map { $0.total }.max()!)
    }
    func testOneRunAWeekStaysNearTheLongest() {
        let w = Self.runWeeks(goal: #"{"type":"running","role":"main"}"#, setup: #"{"availableDays":["Sun"],"sessionLength":"60"}"#, runs: [(3, 8), (10, 8), (17, 7), (24, 7)])
        print("lone", w)
        XCTAssertLessThanOrEqual(w[0].total, 9)
        XCTAssertLessThan(w.map { $0.total }.min()!, w.map { $0.total }.max()! * 0.85, "the easy week is easier")
    }
    func testALongRunIsNoStepBack() {
        let w = Self.runWeeks(goal: #"{"type":"running","role":"main"}"#, setup: #"{"availableDays":["Tue","Thu","Sun"],"sessionLength":"60"}"#, runs: [(3, 6), (10, 6), (17, 6), (24, 6)], weeks: 2)
        print("once", w)
        XCTAssertGreaterThanOrEqual(w[1].long, 4.5)
    }
    func testSixDaysOfPushPullLegsHasLegsTwice() {
        var m = ["goals:2026-06-01": #"{"date":"2026-06-01","list":[{"type":"hypertrophy","role":"main"}]}"#,
                 "settings:trainingSetup": #"{"availableDays":["Mon","Tue","Wed","Thu","Fri","Sat"],"sessionLength":"90","split":"ppl"}"#]
        for i in 0..<120 { let d = Day.shift(Self.day.today, -2 * i - 3); m["training:\(d):1"] = "{\"date\":\"\(d)\",\"type\":\"strength\",\"exercises\":[{\"name\":\"Back Squat\",\"sets\":4,\"reps\":6,\"weight\":100}]}" }
        var b = Self.bag(m)
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content); s.weeks = 4
        Self.apply(s.generate(day: Self.day, records: b, content: Self.content).writes, &b)
        let tags = (0..<7).flatMap { d in ["am", "pm"].compactMap { b.object("weekplan:\(Day.shift("2026-06-22", d)):\($0)")?.object("details")?.string("workoutTag") } }
        print("ppl", tags)
        XCTAssertEqual(tags.filter { $0 == "legs" }.count, 2)
    }
    func testAPastRaceAndAShortMarathonBuildAreSaid() {
        let past = Self.bag(["goals:2026-06-01": #"{"date":"2026-06-01","list":[{"type":"running","role":"main","targetDistance":10,"targetTime":50,"targetDate":"2026-06-03"}]}"#])
        XCTAssertTrue(PlanBoard(day: Self.day, records: past, content: Self.content).goals[0].line.hasPrefix("Race day was 3 Jun"))
        let short = Self.bag(["goals:2026-06-01": #"{"date":"2026-06-01","list":[{"type":"running","role":"main","targetDistance":42.2,"targetDate":"2026-08-02"}]}"#,
                              "weekplan:2026-06-21:am": #"{"type":"run","details":{"distanceKm":9.5}}"#])
        XCTAssertTrue(PlanBoard(day: Self.day, records: short, content: Self.content).goals[0].line.contains("9.5 km, under half"))
    }
}
