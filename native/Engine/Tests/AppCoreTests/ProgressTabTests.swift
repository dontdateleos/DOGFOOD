import XCTest
import Engine
import StoreCore
@testable import AppCore

/* The Progress tab's audit (docs/swift/PROGRESS-AUDIT.md). Made-up records only. */
final class ProgressTabTests: XCTestCase {
    static let content = PlanTabTests.content, day = PlanTabTests.day
    static func lift(_ date: String, _ ts: Int, _ exs: String, tag: String = "upper") -> (String, String) {
        ("training:\(date):\(ts)", "{\"date\":\"\(date)\",\"timestamp\":\(ts),\"type\":\"strength\",\"workoutTag\":\"\(tag)\",\"exercises\":[\(exs)]}")
    }
    static func ex(_ n: String, _ w: String, _ r: String, _ more: String = "") -> String {
        "{\"name\":\"\(n)\",\"sets\":\(r.split(separator: ",").count),\"weightPerSet\":[\(w)],\"repsPerSet\":[\(r)]\(more)}"
    }
    static func bag(_ l: [(String, String)]) -> RecordBag { PlanTabTests.bag(Dictionary(uniqueKeysWithValues: l)) }

    func testADeletedHealthRunStaysGoneAndUndoBringsItBack() {
        let start = "2026-06-16T06:00:00Z"
        var b = PlanTabTests.bag([:])
        b.set("training:2026-06-16:1", try! JSONParser.parse(#"{"date":"2026-06-16","type":"run","timestamp":1,"healthStart":"2026-06-16T06:00:00Z"}"#))
        let w = HealthMerge.deleting("training:2026-06-16:1", records: b)
        XCTAssertEqual(w.count, 2)
        var after = b
        for x in w { after.set(x.key, x.value) }
        XCTAssertNil(after["training:2026-06-16:1"])
        XCTAssertEqual(HealthMerge.removedRuns(after), [start])
        // One logged here leaves nothing behind.
        b.set("training:2026-06-16:2", try! JSONParser.parse(#"{"date":"2026-06-16","type":"run","timestamp":2}"#))
        XCTAssertEqual(HealthMerge.deleting("training:2026-06-16:2", records: b).count, 1)
    }

    func testSetsSavedAsPlannedReachNoGoal() {
        let goal = ("goals:2026-06-01", #"{"date":"2026-06-01","list":[{"type":"strength","targetExercise":"Back Squat","targetWeight":120}]}"#)
        let typed = Self.bag([goal, Self.lift("2026-06-15", 1, Self.ex("Back Squat", "120", "3"))])
        let planned = Self.bag([goal, Self.lift("2026-06-15", 1, Self.ex("Back Squat", "120", "3", #","repsPrefilled":true"#))])
        XCTAssertEqual(TrackScreen.goalChecks(day: Self.day, records: typed).map(\.done), [true])
        XCTAssertTrue(TrackScreen.goalChecks(day: Self.day, records: planned).isEmpty)
    }

    func testNewBestsFollowSessionDonesRule() {
        let b = Self.bag([Self.lift("2026-06-01", 1, Self.ex("Bench Press", "80,60", "5,8") + "," + Self.ex("Pull-Up", "0", "8")),
                          Self.lift("2026-06-03", 2, Self.ex("Bench Press", "80,60", "5,12")),       // more reps at a back-off weight: not a best
                          Self.lift("2026-06-05", 3, Self.ex("Bench Press", "82.5", "5") + "," + Self.ex("Pull-Up", "0", "10")),
                          Self.lift("2026-06-05", 4, Self.ex("Bench Press", "82.5", "7"))])
        let h = TrackHistory(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(h.prs.map { "\($0.name) \($0.kind) \($0.timestamp)" }, ["Bench Press e1rm 4", "Pull-Up reps 3", "Bench Press weight 3"])
        XCTAssertEqual(h.prRows[1].title, "Pull-Up 10 reps")
        // Two sessions on one day, newest first.
        XCTAssertEqual(h.all.prefix(2).map(\.timestamp), ["4", "3"])
        for (k, n) in [("training:2026-06-05:4", 1), ("training:2026-06-03:2", 0)] {
            let all = b.keys(prefix: "training:").filter { $0 <= k }.compactMap { b.object($0) }
            XCTAssertEqual(SessionDone.bestLift(b.object(k)!, all: all, body: .init(b, Self.content)) == nil ? 0 : 1, n, k)
        }
    }

    func testAnUntaggedSessionHasAName() {
        let b = Self.bag([Self.lift("2026-06-15", 1, Self.ex("Pull-Up", "0", "8,7"), tag: "")])
        XCTAssertEqual(TrackHistory(day: Self.day, records: b, content: Self.content).all.first?.name, "Session")
        let w = WorkoutPage(records: b, date: "2026-06-15", timestamp: "1", content: Self.content)!
        XCTAssertEqual(w.title, "Session")
        XCTAssertEqual(w.rows.first?.detail, "2 \u{00D7} 8, 7")        // no "0 kg"
    }

    func testMixedWeightsAndHighReps() {
        let b = Self.bag([Self.lift("2026-06-15", 1, Self.ex("Goblet Squat", "20,22.5", "15,12"))])
        XCTAssertEqual(WorkoutPage(records: b, date: "2026-06-15", timestamp: "1")!.rows.first?.detail, "2 \u{00D7} 15, 12 \u{00B7} 20, 22.5 kg")
        let l = LiftPage(day: Self.day, records: b, key: "goblet squat")
        XCTAssertNil(l.big); XCTAssertEqual(l.why, "Sets of 10 reps or fewer give an estimated max")
    }

    func testChangesGoByTheCalendar() {
        let pts: [TrackScreen.Reading] = [("2026-05-01", 60), ("2026-05-02", 60), ("2026-05-03", 60), ("2026-06-16", 70), ("2026-06-17", 70)]
        XCTAssertNil(TrackScreen.change(pts, days: 7, today: "2026-06-17"))     // six weeks ago is not last week
        XCTAssertEqual(TrackScreen.change(pts + [("2026-06-08", 68)], days: 7, today: "2026-06-17", least: 2), 2)
    }

    func testAMuscleLeftForTwoMonthsIsNotTrained() {
        let b = Self.bag([Self.lift("2026-03-01", 1, Self.ex("Barbell Curl", "30", "8")), Self.lift("2026-06-15", 2, Self.ex("Bench Press", "80", "5"))])
        let m = MusclesScreen(day: Self.day, records: b, content: Self.content)
        XCTAssertTrue(m.rows.contains { $0.area == "chest" }); XCTAssertFalse(m.rows.contains { $0.area == "biceps" })
    }

    func testAWeighInIsCheckedAndCopiesNoOldBodyFat() {
        let k = Units.metric
        XCTAssertEqual(WeightGuidance.check(8, last: 80, units: k), .refuse("That does not read as a body weight"))
        XCTAssertEqual(WeightGuidance.check(79, last: 80, units: k), .fine)
        if case .sure = WeightGuidance.check(98, last: 80, units: k) {} else { XCTFail() }
        let b = PlanTabTests.bag(["bodymetrics:2026-05-01": #"{"date":"2026-05-01","height":180,"weight":80,"bodyFat":18}"#])
        var after = b
        let w = WeightGuidance.save(79, day: Self.day, records: b); after.set(w.key, w.value)
        XCTAssertEqual(w.value["bodyFat"], .null)
        XCTAssertEqual(Pillars(day: Self.day, records: after, content: Self.content).bodyFat("2026-06-17"), 18)
    }

    func testTheStrengthScoreComparesTheSameLifts() {
        let w = ("bodymetrics:2026-01-01", #"{"date":"2026-01-01","weight":80}"#)
        let b = Self.bag([w, Self.lift("2026-04-01", 1, Self.ex("Back Squat", "120", "5")), Self.lift("2026-06-15", 2, Self.ex("Back Squat", "120", "5") + "," + Self.ex("Overhead Press", "30", "5"))])
        let r = TrackScreen.performance(day: Self.day, records: b, content: Self.content).first { $0.key == "strength" }
        XCTAssertEqual(r?.delta?.text, "Same")
    }

    /// Trends' rows: this month's average against the one before, mint only when that is better.
    func testRowsCompareWithLastMonth() {
        let b = Self.bag((0..<56).map { k in
            let d = Day.shift("2026-06-17", -k), now = k < 28
            return ("entry:\(d)", #"{"date":"\#(d)","restingHR":\#(now ? 50 : 54),"durationHrs":\#(now ? 7 : 7.5)}"#)
        })
        let rows = TrackScreen(day: Self.day, records: b, content: Self.content).rows
        let hr = rows.first { $0.key == "restingHR" }, sleep = rows.first { $0.key == "sleepHrs" }
        XCTAssertEqual(hr?.value, "50"); XCTAssertEqual(hr?.delta, .init(text: "\u{2212}4", good: true))
        XCTAssertEqual(sleep?.value, "7 h"); XCTAssertEqual(sleep?.delta, .init(text: "\u{2212}30 min", good: false))
    }

    /// Lifts: the heaviest so far against the heaviest as of four weeks ago; what was only planned is not a best.
    func testLiftsSayHowFarTheBestMoved() {
        let planned = #"{"name":"Back Squat","sets":1,"weightPerSet":[200],"repsPerSet":[5],"repsPrefilled":true}"#
        let b = Self.bag([Self.lift("2026-04-20", 1, Self.ex("Back Squat", "100", "5") + "," + Self.ex("Bench Press", "80", "5")),
                          Self.lift("2026-06-10", 2, Self.ex("Back Squat", "105", "5") + "," + Self.ex("Bench Press", "75", "5") + "," + Self.ex("Hip Thrust", "90", "8")),
                          Self.lift("2026-06-15", 3, planned)])
        let r = Dictionary(uniqueKeysWithValues: LiftIndex(records: b, content: Self.content, today: "2026-06-17").rows.map { ($0.name, $0) })
        XCTAssertEqual(r["Back Squat"]?.best, "105 kg"); XCTAssertEqual(r["Back Squat"]?.delta, .init(text: "+5 kg", good: true))
        XCTAssertEqual(r["Back Squat"]?.spark, [100, 105])
        XCTAssertEqual(r["Bench Press"]?.best, "80 kg"); XCTAssertEqual(r["Bench Press"]?.delta, .init(text: "Same", good: false))
        XCTAssertEqual(r["Hip Thrust"]?.delta?.text, "New")
    }

    func testSleepDebtIsChargesOwn() {
        let n = Dictionary(uniqueKeysWithValues: (0..<14).map { (Day.shift("2026-06-17", -$0), 6.75) })
        XCTAssertEqual(Pillars.sleepDebts(n, need: 7.75).last?.hours, 14)
        XCTAssertEqual(Pillars.sleepDebts(["2026-06-17": 9], need: 8).last?.hours, 0)
    }
}
