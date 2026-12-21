import XCTest
@testable import AppCore
import Engine
import StoreCore

/* Body's skill sheet edits and "Save skill goals & assessment" on the made-up sample, against the
   web: Pike Fold opened on Mobility, its second rung ticked, Working on ticked, then saved. */
final class SkillEditTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true; PlanBridge.webRules = true }
    override func tearDown() { TimeEstimate.webTimes = false; PlanBridge.webRules = false }

    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func testTickAndActive() {
        var b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content)
        b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: b.pick("pike"))
        XCTAssertEqual(b.current, "pike")
        XCTAssertEqual(b.sheet("pike")!.note, "Tick the hardest level you can do \u{00B7} 1 of 2 skills active")
        var d = b.tick("pike", level: 1)
        b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: d)
        d = b.toggleActive("pike")!
        b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: d)
        let s = b.sheet("pike")!
        XCTAssertEqual(s.activeLabel, "Working on Pike Fold")
        XCTAssertEqual(s.note, "Tick the hardest level you can do \u{00B7} 2 of 2 skills active")
        XCTAssertEqual(b.summary, "Deep Squat L3/5 \u{00B7} Pike Fold L2/5")
        XCTAssertEqual(b.current, "pike")
        XCTAssertEqual(b.lanes.map(\.spoken), [
            "Pike Fold, training, easy, 2 of 5 \u{2014} Standing toe touch", "Deep Squat, training, easy, 3 of 5 \u{2014} Unassisted deep squat",
            "Bridge, medium, 0 of 5, not started", "Pancake, medium, 0 of 5, not started", "Overhead Squat, medium, 0 of 5, not started",
            "Front Splits, hard, 0 of 5, not started", "Middle Split, hard, 0 of 5, not started",
        ])
        // A third is refused; the rung you are on steps back, and off the first clears it.
        XCTAssertNil(b.toggleActive("bridge"))
        XCTAssertEqual(b.tick("pike", level: 1).entries["pike"]?.levelIndex, 0)
        let b2 = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: b.tick("pike", level: 0))
        XCTAssertNil(b2.tick("pike", level: 0).entries["pike"]?.levelIndex)
    }

    func testSave() {
        var b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content)
        b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: b.pick("pike"))
        b = SkillBoard(category: "mobility", day: Self.day, records: Self.records, content: Self.content, draft: b.tick("pike", level: 1))
        let mob = b.toggleActive("pike")!
        let ex = SkillBoard.Draft.seed(category: "exercise", records: Self.records, today: Self.day.today, content: Self.content)
        let sg = SkillBoard.goals(ex, content: Self.content) + SkillBoard.goals(mob, content: Self.content)
        let saved = GoalSave.save(Goals.board(day: Self.day, records: Self.records), skillGoals: sg, day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(saved.result, "Goals saved. 1 target set from your recent training.")
        XCTAssertEqual(saved.toasts, ["Goals saved", "Plan updated \u{2014} 6 sessions rebuilt from your new goals"])
        var after = Self.records
        for w in saved.writes { after.set(w.key, w.value) }
        XCTAssertEqual(after["goals:2026-06-17"]?.description,
            #"{"date":"2026-06-17","list":[{"type":"strength","role":"main","detail":"","targetExercise":"Back Squat","targetWeight":120,"isMaintenance":false},{"type":"running","role":"also","detail":"","isMaintenance":false,"targetDistance":5,"targetTime":26.2,"targetDate":"2026-09-09","autoBenchmarked":true}],"skillGoals":[{"category":"mobility","skill":"pike","levelIndex":1,"isMaintenance":false},{"category":"mobility","skill":"deepsquat","levelIndex":2,"isMaintenance":false}]}"#)
        let wp = after.keys(prefix: "weekplan:").map { k -> String in
            let b = after.object(k)!, d = b.object("details") ?? JSONObject()
            let ex = (d.objects("exercises") ?? []).compactMap { $0.string("name") }.joined(separator: ",")
            return "\(k) \([b.string("type") ?? "", ex, d.string("runType") ?? "", d.string("sessionType") ?? ""].joined(separator: "|"))"
        }
        XCTAssertEqual(wp, [
            "weekplan:2026-06-17:am strength|Back Squat,Medicine Ball Rotational Throw,Barbell Row,90/90 External Rotation||",
            "weekplan:2026-06-19:am strength|Back Squat,Medicine Ball Rotational Throw,90/90 External Rotation||",
            "weekplan:2026-06-20:am mobility|||",
            "weekplan:2026-06-22:am strength|Back Squat,Medicine Ball Rotational Throw,Seated Cable Row,90/90 External Rotation||",
            "weekplan:2026-06-24:am run||easy|",
            "weekplan:2026-06-26:am strength|Deadlift,Back Squat,Lateral Bound,Eccentric Wrist Extension||",
            "weekplan:2026-06-27:am mobility|||",
        ])
        XCTAssertEqual(after.keys(prefix: "planned_session:"), ["planned_session:2026-06-17", "planned_session:2026-06-19", "planned_session:2026-06-22", "planned_session:2026-06-26"])
    }

    /// skillForecast against the web for Pull-up practice on eight made-up days (one outside the window).
    func testForecast() {
        var recs = Self.records
        let dates = ["2026-04-20", "2026-04-24", "2026-05-01", "2026-05-08", "2026-05-15", "2026-05-29", "2026-06-05", "2026-06-12"]
        for (i, d) in dates.enumerated() {
            recs.set("training:\(d):fx\(i)", .object(JSONObject([("date", .string(d)), ("slot", .string("pm")), ("type", .string("strength")),
                ("exercises", .array([.object(JSONObject([("name", .string("Pull-up: Negatives")), ("sets", .number(3)), ("reps", .number(8)),
                                                           ("repsPerSet", .array([.number(8), .number(8), .number(8)]))]))]))])))
        }
        let b = SkillBoard(category: "exercise", day: Self.day, records: recs, content: Self.content)
        let sessions = recs.keys(prefix: "training:").compactMap { recs.decode($0, as: WeekReview.SkillSession.self) }
        let trees = b.skillTrees("exercise")
        func f(_ li: Int) -> String? {
            WeekReview.skillForecast(skill: "pullup", levelIndex: li, trees: trees, sessions: sessions, today: Self.day.today).map { "\($0.lead) \($0.tail) (\($0.rungsLeft))" }
        }
        XCTAssertEqual(f(3), "One-arm in about 28 weeks at 0.9 sessions a week, the rate of the last 8 (5)")
        XCTAssertEqual(f(2), "One-arm in about 42 weeks at 0.9 sessions a week, the rate of the last 8 (6)")
        XCTAssertEqual(f(5), "One-arm in about 21 weeks at 0.9 sessions a week, the rate of the last 8 (3)")
        XCTAssertNil(f(8))
    }
}
