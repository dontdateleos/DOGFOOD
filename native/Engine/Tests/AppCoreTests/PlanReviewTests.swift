import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* What the coach reads back: planned against done, on a made-up week (today is Wed 17 June 2026). */
final class PlanReviewTests: XCTestCase {
    func bag() throws -> RecordBag {
        var r = RecordBag()
        func put(_ k: String, _ v: String) throws { r.set(k, try JSONParser.parse(v)) }
        try put("weekplan:2026-06-15:am", #"{"type":"strength","details":{"title":"Lower","planSessionId":"p1","exercises":[{"name":"Back Squat","sets":4,"repLow":4,"repHigh":6,"coachKg":100},{"name":"Leg Curl","sets":3,"repLow":10,"repHigh":12}]}}"#)
        try put("training:2026-06-15:am", #"{"type":"strength","date":"2026-06-15","slot":"am","exercises":[{"name":"Back Squat","sets":3,"repsPerSet":[5,5,0],"weightPerSet":[95,100,100]},{"name":"Plank","sets":2}]}"#)
        try put("weekplan:2026-06-16:am", #"{"type":"run","details":{"runType":"easy","distanceKm":5}}"#)
        try put("weekplan:2026-06-15:pm", #"{"type":"mobility","details":{"stretches":[]}}"#)
        try put("training:2026-06-16:pm", #"{"type":"mobility","date":"2026-06-16","slot":"pm","durationMin":12}"#)
        try put("weekplan:2026-06-17:am", #"{"type":"strength","details":{"title":"Upper","exercises":[]}}"#)
        try put("weekplan:2026-06-19:am", #"{"type":"run","details":{"runType":"easy","distanceKm":8}}"#)
        try put("training:2026-06-10:am", #"{"type":"run","date":"2026-06-10","slot":"am","distanceKm":4}"#)
        return r
    }

    func testWeek() throws {
        let day = TrainTests.day
        XCTAssertEqual(day.today, "2026-06-17")
        let e = PlanReview.export(day: day, records: try bag(), content: RecoverFuelTests.content).object!
        let weeks = e.objects("weeks")!
        XCTAssertEqual(weeks.map { $0.string("week_start") }, ["2026-06-15", "2026-06-08"])
        let w = weeks[0], s = w.objects("sessions")!
        XCTAssertEqual(s.map { $0.string("status") }, ["done", "late", "missed", "today", "ahead"])
        XCTAssertEqual([w.number("planned"), w.number("done"), w.number("missed")], [5, 2, 1])
        XCTAssertEqual(s[0].bool("coach_plan"), true); XCTAssertEqual(s[2].bool("coach_plan"), false)
        XCTAssertEqual(s[1].string("done_on"), "2026-06-16")
        // Asked 4 of 4 to 6 at 100, did three sets, one without a number; Leg Curl was left out, Plank added.
        let l = s[0].objects("lifts")!
        XCTAssertEqual(l[0].object("asked")?.number("kg"), 100)
        XCTAssertEqual(l[0].object("did")?.number("sets"), 3)
        XCTAssertEqual(l[0].object("did")?["reps"], .array([.number(5), .number(5), .null]))
        XCTAssertEqual(l[0].object("did")?.number("kg"), 100)
        XCTAssertNil(l[1].object("did"))
        XCTAssertEqual(s[0].objects("added")?.map { $0.string("name") }, ["Plank"])
        XCTAssertEqual(s[2].object("asked")?.number("distance_km"), 5)
        // A run nobody planned.
        XCTAssertEqual(weeks[1].objects("extra_sessions")?.count, 1)
        XCTAssertEqual(weeks[1].number("planned"), 0)
    }

    func testInTheSummary() throws {
        let e = PersonalSync.buildExport(state: .init(), day: TrainTests.day, records: try bag(), content: RecoverFuelTests.content, nowISO: "2026-06-17T07:30:00Z").object!
        XCTAssertEqual(e.object("plan_vs_done")?.objects("weeks")?.count, 2)
    }
}
