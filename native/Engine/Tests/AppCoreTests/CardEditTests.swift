import XCTest
import StoreCore
@testable import AppCore

/* Today's lifts changed on the back of Train's card. Made-up plan throughout. */
final class CardEditTests: XCTestCase {
    typealias L = LogDraftTests
    private func bag() -> RecordBag { L.bag([L.ex("Back Squat", 4, 5, 8, #","exerciseId":"back_squat","weightPerSet":[60,60,60,65]"#), L.ex("Barbell Row"), L.ex("Leg Curl")]) }
    private func go(_ c: CardEdit.Change, _ i: Int, _ name: String, _ r: inout RecordBag) -> String? {
        guard let o = CardEdit.apply(c, lift: i, name: name, to: L.today(r), nowMs: L.now) else { return nil }
        L.apply(o.writes, &r); return o.say
    }
    private func names(_ r: RecordBag) -> [String] { TodayCard(L.today(r)).lines.map(\.name) }

    /// Nothing entered: the plan changes, no draft is left, and a replan keeps its hands off.
    func testThePlan() {
        var r = bag()
        XCTAssertTrue(TodayCard(L.today(r)).edits)
        XCTAssertEqual(go(.fewerSets, 0, "Back Squat", &r), "Back Squat: 3 sets")
        XCTAssertEqual(go(.moreSets, 1, "Barbell Row", &r), "Barbell Row: 4 sets")
        XCTAssertEqual(go(.swap(to: "Dumbbell Row"), 1, "Barbell Row", &r), "Barbell Row \u{2192} Dumbbell Row")
        XCTAssertEqual(go(.remove, 2, "Leg Curl", &r), "Leg Curl removed")
        XCTAssertEqual(go(.add("Plank"), 0, "", &r), "Plank added")
        XCTAssertEqual(names(r), ["Back Squat", "Dumbbell Row", "Plank"])
        let t = L.today(r), s = LogSheet(t)
        XCTAssertNil(r["logdraft:\(L.T):am"]); XCTAssertNil(r["logging:\(L.T)"])
        XCTAssertTrue(PlanKeep.kept(r.object("weekplan:\(L.T):am")))
        XCTAssertEqual(t.plannedExercises[0]["weightPerSet"]?.array?.count, 3)
        XCTAssertEqual(r.object("planned_session:\(L.T)")?.objects("exercises")?.count, 3)
        // The log sheet opens on what the card says.
        XCTAssertEqual(s.lifts.map(\.name), names(r)); XCTAssertEqual(s.lifts.map(\.work.count), [3, 4, 3])
        XCTAssertEqual(TodayCard(t).lines.map(\.sets), [3, 4, 3]); XCTAssertEqual(TodayCard(t).foot, "3 lifts"); XCTAssertEqual(TodayCard(t).status, "Today")
    }
    /// Under way: the draft changes, the plan does not, and logged sets stay.
    func testUnderWay() {
        var r = bag()
        var l = LogSheet(L.today(r))
        l.lifts[0].sets[0].done = true; l.lifts[0].sets[1].done = true
        L.apply(l.draftRecords(nowMs: L.now), &r)
        let plan = r["weekplan:\(L.T):am"]
        XCTAssertEqual(go(.swap(to: "Dumbbell Row"), 1, "Barbell Row", &r), "Barbell Row \u{2192} Dumbbell Row")
        XCTAssertEqual(go(.remove, 2, "Leg Curl", &r), "Leg Curl removed")
        XCTAssertEqual(go(.add("Plank"), 0, "", &r), "Plank added")
        XCTAssertEqual(go(.fewerSets, 0, "Back Squat", &r), "Back Squat: 3 sets")
        XCTAssertEqual(go(.fewerSets, 0, "Back Squat", &r), "Back Squat: 2 sets")
        // Only the logged ones left.
        XCTAssertNil(go(.fewerSets, 0, "Back Squat", &r))
        let c = TodayCard(L.today(r))
        XCTAssertEqual(c.lines.map(\.name), ["Back Squat", "Dumbbell Row", "Plank"])
        XCTAssertEqual(c.lines[0].done, 2); XCTAssertEqual(c.lines.map(\.sets), [2, 3, 3]); XCTAssertTrue(c.lines[0].dose.hasPrefix("2 \u{00D7} "))
        XCTAssertEqual([c.setsDone, c.setsTotal], [2, 8])
        XCTAssertEqual(r["weekplan:\(L.T):am"], plan)
    }
    /// What can't be done writes nothing.
    func testRefused() {
        var r = bag()
        XCTAssertNil(go(.remove, 0, "Leg Curl", &r))                    // not the lift shown there
        XCTAssertNil(go(.add("back squat"), 0, "", &r))                 // already in it
        XCTAssertNil(go(.swap(to: "Leg Curl"), 0, "Back Squat", &r))
        XCTAssertNil(go(.add("  "), 0, "", &r))
        XCTAssertNotNil(go(.remove, 2, "Leg Curl", &r)); XCTAssertNotNil(go(.remove, 1, "Barbell Row", &r))
        XCTAssertNil(go(.remove, 0, "Back Squat", &r))                  // the last one
        for _ in 0..<3 { XCTAssertNotNil(go(.fewerSets, 0, "Back Squat", &r)) }
        XCTAssertNil(go(.fewerSets, 0, "Back Squat", &r))
        // Saved, or nothing planned: not from the card.
        var done = bag(); done.set("training:\(L.T):1", L.done(L.T, #"{"name":"Back Squat","sets":1,"reps":5,"weight":60}"#))
        XCTAssertFalse(TodayCard(L.today(done)).edits); XCTAssertNil(go(.moreSets, 0, "Back Squat", &done))
        XCTAssertFalse(TodayCard(L.today(RecordBag([]))).edits)
    }
}
