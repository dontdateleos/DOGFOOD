import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The score's learning against spec/golden-learning.json: the learned weights and calibration,
   the learned drain factor (learnedDrainFactor) and the Charge it gives, each session's
   performance score (sessionPerformance, performanceForDates), today's score sample and the
   "What the score is made of" text, on made-up histories. Then the readouts on the sample. */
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
        let rd = c.object("readiness")!
        XCTAssertTrue(r.sr.available)
        XCTAssertEqual(r.sr.shown, rd.number("shown"))
        XCTAssertEqual(r.sr.percentile, rd.number("percentile"))
        // The calibration, restated on the scale shown.
        let cal = rd.object("learnedCalib")!.object("lift")!
        let lc = r.sr.learned!.calib["lift"]!
        XCTAssertEqual(lc.per10, cal.number("per10")!)
        XCTAssertEqual(lc.r, cal.number("r")!)
        XCTAssertEqual(lc.n, Int(cal.number("n")!))
        // As learned (before the restatement).
        let L = c.object("learned")!
        let lw = Readiness.learnWeights(asOf: Self.day.today, r.inputs)!
        XCTAssertEqual(lw.n, Int(L.number("n")!))
        XCTAssertEqual(lw.calib["lift"]!.per10, L.object("calib")!.object("lift")!.number("per10")!)
        for m in L.object("weights")! { XCTAssertEqual(lw.weights[m.key]!, m.value.lenientNumber!, accuracy: 1e-12, m.key) }
        // The drain factor, and the Charge it prices this morning's lift with.
        XCTAssertEqual(r.drainFactor, c.number("drainFactor")!, accuracy: 1e-12)
        let ch = c.object("charge")!
        XCTAssertEqual(r.charge?.drainFactor ?? 0, ch.number("drainFactor")!, accuracy: 1e-12)
        XCTAssertEqual(r.charge?.charge, ch.number("charge"))
        XCTAssertEqual(r.charge?.spent, ch.number("spent"))
        XCTAssertEqual(r.charge?.parts.map(\.pts), ch.objects("parts")!.map { $0.number("pts")! })
        // Each day with two sessions, and this week.
        let plan = Readings.planLookup(recs)
        for m in c.object("performance")! { checkScores(Performance.session(m.key, r.inputs, plan: plan), m.value.array!, m.key) }
        let week = Performance.forDates(Self.day.weekDates, r.inputs, plan: plan)
        let wp = c.object("weekPerformance")!
        XCTAssertEqual(week.keys.sorted(), wp.keys.sorted())
        for m in wp { checkScores(week[m.key] ?? [], m.value.array!, "week \(m.key)") }
        // Today's score sample and the weights readout.
        XCTAssertEqual(ScoreReadouts.sample(r.sr, today: Self.day.today), c.object("sample")!)
        let w = ScoreReadouts.weights(r.inputs, today: Self.day.today, labels: Self.content.componentLabels)
        let text = (w.rows ?? []).map { "\($0.label) \($0.pct)% \($0.arrow)" } + [w.note]
        XCTAssertEqual(text.joined(separator: " "), c.string("weightsText"))
        XCTAssertEqual(w.summary, "learned from 38 sessions")
    }

    func testTooFewSessions() {
        let c = Self.named("too few sessions")
        let recs = Self.records(c)
        let r = Readings(day: Self.day, records: recs, content: Self.content)
        XCTAssertEqual(r.drainFactor, 1)
        XCTAssertEqual(ScoreReadouts.sample(r.sr, today: Self.day.today), c.object("sample")!)
        let w = ScoreReadouts.weights(r.inputs, today: Self.day.today, labels: Self.content.componentLabels)
        XCTAssertNil(w.rows)
        XCTAssertEqual(w.note, c.string("weightsText"))
        XCTAssertEqual(w.summary, "starting weights")
        let week = Performance.forDates(Self.day.weekDates, r.inputs, plan: Readings.planLookup(recs))
        for m in c.object("weekPerformance")! { checkScores(week[m.key] ?? [], m.value.array!, "week \(m.key)") }
        // Train › Week: Monday's lift has a score (63), so it is done; nothing else is planned.
        let tw = TrainWeek(day: Self.day, records: recs, content: Self.content)
        XCTAssertEqual(tw.days.map(\.state), [.done, .rest, .now, .rest, .rest, .rest, .rest])
        XCTAssertEqual(tw.days[0].score, 63)
        XCTAssertEqual(tw.done, 1); XCTAssertEqual(tw.planned, 1)
    }

    /// The sample: six sessions, starting weights; the score log the sample export carries
    /// (scoreLog:2026-06-17, which the import drops) with today's sample after it reads as the
    /// web's About page does: one move, 71 to 0, at 07:30.
    func testReadoutsOnTheSample() throws {
        let recs = RecoverFuelTests.records
        let r = Readings(day: Self.day, records: recs, content: Self.content)
        let w = ScoreReadouts.weights(r.inputs, today: Self.day.today, labels: Self.content.componentLabels)
        XCTAssertEqual(w.note, "Starting weights. They tune to you after about a dozen sessions (6 so far).")
        let s = ScoreReadouts.sample(r.sr, today: Self.day.today)
        XCTAssertEqual(s, JSONObject([("for", .string("2026-06-17")), ("shown", .number(0)), ("raw", .number(11.9203)), ("pct", .number(0)),
                                      ("gate", .number(1)), ("gated", .null), ("present", .number(0.848)), ("complete", .number(1)),
                                      ("mature", .number(0.892)), ("avail", .bool(true)), ("learnedN", .null), ("wsum", .null)]))
        let file = RecordBag(file: try BackupFile(contentsOf: Self.root.appendingPathComponent("spec/backup-sample.json")))
        let kept = file["scoreLog:2026-06-17"]!.array!.compactMap(\.object)
        let log = ScoreReadouts.record(kept, s, atMs: Self.day.nowMs, load: "x")!
        XCTAssertNil(ScoreReadouts.record(log, s, atMs: Self.day.nowMs + 60_000, load: "y"))    // nothing new: no row
        XCTAssertEqual(ScoreReadouts.moves(log, timeZone: Self.day.timeZone),
                       [ScoreReadouts.Move(when: "07:30 \u{00B7} 71 \u{2192} 0", what: "Your data changed and 7 more")])
        XCTAssertEqual(ScoreReadouts.summary(log), "1 change")
        XCTAssertEqual(ScoreReadouts.summary([s]), "steady")
        XCTAssertEqual(ScoreReadouts.moves([s], timeZone: Self.day.timeZone), [])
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
        XCTAssertEqual(t.message, "Added Cable Lateral Raise (Wed), Cable Lateral Raise (Mon), Chin-Up (Fri)")
        XCTAssertEqual(t.writes.map(\.key).sorted(), ["planned_session:2026-06-17", "planned_session:2026-06-22", "planned_session:2026-06-26",
                                                      "weekplan:2026-06-17:am", "weekplan:2026-06-22:am", "weekplan:2026-06-26:am"])
        XCTAssertEqual(t.undo.count, t.writes.count)
        let r = ProgramMore.rebalance(day: TrainTests.day, records: recs, content: RecoverFuelTests.content)
        XCTAssertEqual(r.message, "Upcoming sessions rebalanced")
        XCTAssertTrue(r.writes.isEmpty)     // already spread: nothing moves, as on the web
        XCTAssertEqual(ProgramMore.topUpLabel(RecordBag()), "Top up arms & shoulders")
        let c = ProgramMore.clearAll(day: TrainTests.day, records: recs, content: RecoverFuelTests.content)
        let blocks = recs.keys.filter { $0.hasPrefix("weekplan:") && String($0.dropFirst(9).prefix(10)) >= "2026-06-15" }.count
        XCTAssertEqual(c.message, "Cleared \(blocks) blocks")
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
