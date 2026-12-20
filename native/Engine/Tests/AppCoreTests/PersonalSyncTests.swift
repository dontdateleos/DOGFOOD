import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Personal sync without the network: a made-up coach plan is checked, laid on the calendar and
   accepted; ids match the old app's detId (worked out with the same SHA-1 recipe in node). */
final class PersonalSyncTests: XCTestCase {
    static let plan = """
    {"schema_version":1,"id":"11111111-2222-4333-8444-555555555555","updated_at":"2026-06-16T08:00:00Z","title":"Test block",
     "start_date":"2026-06-15","block":{"length_weeks":1,"weeks":[{"week_number":1,"sessions":[
      {"id":"aaaaaaaa-2222-4333-8444-555555555555","kind":"training","weekday":"Thu","name":"Lower","exercises":[
        {"id":"bbbbbbbb-2222-4333-8444-555555555555","name":"Back Squat","sets":4,"reps":{"min":4,"max":6},"load":{"type":"weight","value":100,"unit":"kg"}}]},
      {"id":"cccccccc-2222-4333-8444-555555555555","kind":"run","weekday":"Sat","name":"Easy run","run_type":"easy","distance_km":5}]}]}}
    """

    func testStableIdMatchesWeb() {
        XCTAssertEqual(PersonalSync.stableId("session:training:2026-03-02:am"), "4680e266-34c6-5165-962b-9a3082dac923")
    }

    func testCheckAndAccept() throws {
        var st = PersonalSync.State()
        XCTAssertNil(PersonalSync.check(Self.plan, state: &st))
        XCTAssertEqual(st.proposal, "proposed")
        XCTAssertEqual(PersonalSync.check("{", state: &st), "The plan from your coach is not valid JSON \u{2014} nothing changed")
        let p = try JSONParser.parse(Self.plan).object!
        let rows = PersonalSync.flatten(p, today: "2026-06-17")
        XCTAssertEqual(rows.map(\.date), ["2026-06-18", "2026-06-20"])
        let a = PersonalSync.accept(p, previous: nil, day: TrainTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(a.applied, 2)
        let squat = a.writes.first { $0.key == "weekplan:2026-06-18:am" }?.value?.object
        XCTAssertEqual(squat?.string("type"), "strength")
        XCTAssertEqual(squat?.object("details")?.objects("exercises")?.first?.number("coachKg"), 100)
        // The web's accept rebuilds the planned_session mirror for each date it touched.
        let mirror = a.writes.first { $0.key == "planned_session:2026-06-18" }?.value?.object
        XCTAssertNotNil(mirror)
        XCTAssertEqual(mirror?.string("date"), "2026-06-18")
        var bad = p; bad["schema_version"] = .number(2)
        XCTAssertEqual(PersonalSync.validate(.object(bad)), "schema_version is 2, this app reads 1")
    }

    func testExport() {
        let e = PersonalSync.buildExport(state: .init(), day: TrainTests.day, records: RecoverFuelTests.records,
                                         content: RecoverFuelTests.content, nowISO: "2026-06-17T07:30:00Z").object!
        XCTAssertEqual(e.number("schema_version"), 1)
        XCTAssertFalse((e.objects("completed_sessions") ?? []).isEmpty)
        XCTAssertEqual(e.object("plan_sync")?.string("proposal_status"), "none")
        // Every exercise a session names is in exercise_library (the export schema requires it).
        let lib = Set((e.objects("exercise_library") ?? []).compactMap { $0.string("id") })
        let used = (e.objects("completed_sessions") ?? []).flatMap { $0.objects("exercises") ?? [] }.compactMap { $0.string("exercise_id") }
        XCTAssertFalse(used.isEmpty)
        XCTAssertTrue(used.allSatisfy { lib.contains($0) })
        XCTAssertEqual(lib.count, Set(used).count)
    }
}
