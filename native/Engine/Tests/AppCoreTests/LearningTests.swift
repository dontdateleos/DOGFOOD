import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The sessions the score learns from, against spec/golden-learning.json, and
   each session's
   performance score (sessionPerformance, performanceForDates), on made-up histories. (The score
   readouts on About were cut, so their sample and text are no longer checked.) */
final class LearningTests: XCTestCase {
    static let root = TrainTests.root
    static let golden = try! JSONParser.parse(bytes: Array(Data(contentsOf: root.appendingPathComponent("spec/golden-learning.json"))))
    static let content = RecoverFuelTests.content
    static let day = TrainTests.day

    static func records(_ c: JSONObject) -> RecordBag {
        RecordBag(c.object("stored")!.members.map { m in
            // A bare string the app stored is {"__raw": …} in the records, as the export holds it.
            (m.key, m.value.string.map { .object(JSONObject([("__raw", .string($0))])) } ?? m.value)
        })
    }
    static func named(_ n: String) -> JSONObject { golden.object!.objects("cases")!.first { $0.string("name") == n }! }

    func checkScores(_ got: [Performance.Score], _ want: [JSONValue], _ what: String) {
        XCTAssertEqual(got.count, want.count, what)
        for (g, w) in zip(got, want) {
            let o = w.object!
            XCTAssertEqual(g.kind, o.string("kind"), what)
            XCTAssertEqual(Double(g.score), o.number("score"), what)
            if let p = o.number("pct") { XCTAssertEqual(g.pct, p, accuracy: 1e-12, what) }
            if let e = o["early"] { XCTAssertEqual(g.early, e == .bool(true), what) }
        }
    }

    func testLearner() {
        let c = Self.named("learner")
        let recs = Self.records(c)
        let r = Readings(day: Self.day, records: recs, content: Self.content)
        XCTAssertTrue(r.sr.available)
        // The same sessions the web app learned from; what it makes of them is the app's own now
        // (fitWeights, calibrate: LearnedScoreTests).
        let L = c.object("learned")!
        let lw = Readiness.learnWeights(asOf: Self.day.today, r.inputs)!
        XCTAssertEqual(lw.n, Int(L.number("n")!))
        XCTAssertEqual(lw.calib["lift"]!.n, Int(L.object("calib")!.object("lift")!.number("n")!))
        XCTAssertEqual(lw.weights.values.reduce(0, +), Readiness.prior.values.reduce(0, +), accuracy: 1e-9)
        XCTAssertTrue(lw.weights.values.allSatisfy { $0 >= 0 })
        // A session costs the usual figure: nothing scales it.
        XCTAssertEqual(r.charge?.drainFactor, 1)
        // Each day with two sessions, and this week.
        let plan = Readings.planLookup(recs)
        for m in c.object("performance")! { checkScores(Performance.session(m.key, r.inputs, plan: plan), m.value.array!, m.key) }
        let week = Performance.forDates(Self.day.weekDates, r.inputs, plan: plan)
        let wp = c.object("weekPerformance")!
        XCTAssertEqual(week.keys.sorted(), wp.keys.sorted())
        for m in wp { checkScores(week[m.key] ?? [], m.value.array!, "week \(m.key)") }
    }

    func testTooFewSessions() {
        let c = Self.named("too few sessions")
        let recs = Self.records(c)
        let r = Readings(day: Self.day, records: recs, content: Self.content)
        XCTAssertEqual(r.charge?.drainFactor ?? 1, 1)
        let week = Performance.forDates(Self.day.weekDates, r.inputs, plan: Readings.planLookup(recs))
        for m in c.object("weekPerformance")! { checkScores(week[m.key] ?? [], m.value.array!, "week \(m.key)") }
        // Train › Week: Monday's lift has a score (63), so it is done; nothing else is planned.
        let tw = TrainWeek(day: Self.day, records: recs, content: Self.content)
        XCTAssertEqual(tw.days.map(\.state), [.done, .rest, .now, .rest, .rest, .rest, .rest])
        XCTAssertEqual(tw.days[0].score, 63)
        XCTAssertEqual(WeekCount(Self.day.weekDates, today: Self.day.today, records: recs).sessions, 1)
    }

}

/* Build › Program › More on the sample: what the old app's buttons say and write there. */
final class ProgramMoreTests: XCTestCase {
    func testOnTheSample() {
        let recs = RecoverFuelTests.records
        XCTAssertEqual(ProgramMore.topUpLabel(recs), "Top up priority muscles")    // the sample picks side delts and biceps
        let t = ProgramMore.topUp(day: TrainTests.day, records: recs, content: RecoverFuelTests.content)
        // The web said "… (Wed), Cable Lateral Raise (Fri), Chin-Up (Mon)": next Monday and Friday tie on
        // time to spare, and the web breaks the tie by its storage's key order (not sorted, and not
        // the same in every browser). Here a tie goes to the earlier day; the same days change.
        // Since the shorter rests (2026-12-21) Wednesday has room for the chin-up as well.
        // With one rest table for the plan and the timer, Monday has the most time to spare for the second.
        XCTAssertEqual(t.message, "Added Cable Lateral Raise (Wed), Chin-Up (Wed), Cable Lateral Raise (Mon), Chin-Up (Mon)")
        XCTAssertEqual(t.writes.map(\.key).sorted(), ["planned_session:2026-06-17", "planned_session:2026-06-22",
                                                      "weekplan:2026-06-17:am", "weekplan:2026-06-22:am"])
        XCTAssertEqual(t.undo.count, t.writes.count)
        let r = ProgramMore.rebalance(day: TrainTests.day, records: recs, content: RecoverFuelTests.content)
        XCTAssertEqual(r.message, "One session left, so nothing to spread")   // today's is under way, the match stays
        XCTAssertTrue(r.writes.isEmpty)     // already spread: nothing moves, as on the web
        XCTAssertEqual(ProgramMore.topUpLabel(RecordBag()), "Top up arms & shoulders")
        let c = ProgramMore.clearAll(day: TrainTests.day, records: recs, content: RecoverFuelTests.content)
        let blocks = recs.keys.filter { $0.hasPrefix("weekplan:") && String($0.dropFirst(9).prefix(10)) >= "2026-06-17" }.count
        XCTAssertEqual(c.message, "Cleared \(blocks) sessions")
        XCTAssertGreaterThan(blocks, 0)
    }
}

final class UnavailableTests: XCTestCase {
    func testDaysOff() {
        let today = TrainTests.day.today   // Wednesday 17 June 2026
        XCTAssertEqual(ProgramMore.dateWords(today, today: today), "Today")
        XCTAssertEqual(ProgramMore.dateWords("2026-06-16", today: today), "Yesterday")
        XCTAssertEqual(ProgramMore.dateWords("2026-06-19", today: today), "Fri 19 Jun")
        let w = ProgramMore.dayOff("2026-06-19", nowMs: 1000)
        XCTAssertEqual(w.key, "dayoff:2026-06-19")
        var recs = RecoverFuelTests.records
        XCTAssertEqual(ProgramMore.unavailable(day: TrainTests.day, records: recs), [])
        recs = RecordBag(recs.values.map { ($0.key, $0.value) } + [(w.key, w.value!), ("dayoff:2026-06-30", .object(JSONObject()))])
        XCTAssertEqual(ProgramMore.unavailable(day: TrainTests.day, records: recs), ["2026-06-19"])
    }
}
