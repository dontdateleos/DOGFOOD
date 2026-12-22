import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Build's pieces on the made-up sample at the frozen moment of the web reference shots
   (2026-06-17 07:30 Brisbane), expected values read off the running web app. */
final class BuildMoreTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func week(_ start: String, _ w: Int, _ dl: Bool = false) -> BlockWeek {
        BlockWeek(day: Self.day, records: Self.records, content: Self.content, start: start, week: w, deload: dl)
    }
    func flat(_ b: BlockWeek) -> String {
        b.rows.map { r in r.name + " | " + (r.bits.isEmpty ? "Rest" : r.bits.map { $0.text + ($0.score.map { " \($0)" } ?? "") }.joined(separator: " ")) }.joined(separator: " | ")
    }

    /// openBlockWeek on each of the block's five chips.
    func testBlockWeeks() {
        let w1 = week("2026-06-01", 1)
        XCTAssertEqual(w1.title, "Week 1")
        XCTAssertEqual(w1.average, 41); XCTAssertEqual(w1.averageTone, .ok)
        XCTAssertEqual(w1.summary, "average score, 1 session")
        XCTAssertNil(w1.kept)
        XCTAssertEqual(flat(w1), "1 Mon | Rest | 2 Tue | Rest | 3 Wed | Rest | 4 Thu | Lift | 5 Fri | Rest | 6 Sat | Lift | 7 Sun | Run 41")
        let w2 = week("2026-06-08", 2)
        XCTAssertEqual(w2.summary, "Fills in as you log sessions")
        XCTAssertEqual(flat(w2), "8 Mon | Rest | 9 Tue | Rest | 10 Wed | Rest | 11 Thu | Rest | 12 Fri | Rest | 13 Sat | Mobility | 14 Sun | Run")
        let w3 = week("2026-06-15", 3)
        XCTAssertEqual(w3.summary, "Fills in as you log sessions")
        XCTAssertNil(w3.kept)
        XCTAssertEqual(flat(w3), "15 Mon | Lift | 16 Tue | Rest | 17 Wed | Lift \u{00B7} today | 18 Thu | Rest | 19 Fri | Run \u{00B7} planned | 20 Sat | Tennis match \u{00B7} planned | 21 Sun | Rest")
        XCTAssertEqual(w3.rows[2].today, true)
        let w4 = week("2026-06-22", 4)
        XCTAssertEqual(w4.summary, "Still to come")
        XCTAssertEqual(flat(w4), "22 Mon | Lift \u{00B7} planned | 23 Tue | Rest | 24 Wed | Run \u{00B7} planned | 25 Thu | Rest | 26 Fri | Lift \u{00B7} planned | 27 Sat | Tennis match \u{00B7} planned | 28 Sun | Rest")
        let w5 = week("2026-06-29", 5, true)
        XCTAssertEqual(w5.title, "Week 5 \u{00B7} easy week")
        XCTAssertEqual(flat(w5), "29 Mon | Rest | 30 Tue | Rest | 1 Wed | Rest | 2 Thu | Rest | 3 Fri | Rest | 4 Sat | Rest | 5 Sun | Rest")
    }
}

extension BuildMoreTests {
    /// weightGuidance and Build › Weight's sheet.
    func testWeight() {
        // The sample has a goal of its own (hold), which leads; without it, the block does.
        let mine = WeightGuidance(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(mine.band, "steady weight"); XCTAssertEqual(mine.lines[2].0, "Your goal wants")
        var recs = Self.records
        recs.set("settings:bodyGoal", nil)
        let g = WeightGuidance(day: Self.day, records: recs, content: Self.content)
        XCTAssertEqual(g.target, WeightGuidance.Target(lo: 0, hi: 0.25, type: "strength"))
        XCTAssertEqual(g.status, "unknown")
        XCTAssertEqual(g.band, "steady to +0.2 kg a week")
        XCTAssertEqual(g.big, "65.5 kg")
        XCTAssertEqual(g.small, "Weigh in a few times a week to see if eating matches the strength block.")
        XCTAssertEqual(g.lines.map { "\($0.0)=\($0.1)" }, ["Now=65.5 kg", "Last 4 weeks=Too few weigh-ins", "This block wants=steady to +0.2 kg a week"])
        XCTAssertEqual(g.why, "Strength holds up either way; steady or slowly up keeps the lifts climbing.")
        XCTAssertEqual(g.recent, "14 Jun 65.5 \u{00B7} 18 May 65.9 \u{00B7} 19 Mar 66.4")
        XCTAssertEqual(g.start, "65.5")
        // This block's answer (no cut: the sample's lifter reads under the line) is kept.
        XCTAssertEqual(g.phaseWrite?.value["decided"]?["1"], .object(JSONObject([("due", .bool(false)), ("known", .bool(true))])))
        let s = WeightGuidance.save(66.2, day: Self.day, records: Self.records)
        XCTAssertEqual(s.key, "bodymetrics:2026-06-17")
        XCTAssertEqual("\(s.value)", #"{"date":"2026-06-17","height":null,"weight":66.2,"bodyFat":null}"#)
        XCTAssertEqual([exactFixed(65.55, 1), exactFixed(0.25, 1), exactFixed(9.96, 1), exactFixed(-0.04, 1), exactFixed(1.005, 2), exactFixed(2.5, 0)],
                       ["65.5", "0.3", "10.0", "-0.0", "1.00", "3"])
    }

    /// The Goal editor's running starting point, against the web's save on each answer pair.
    func testRunStart() {
        let p = RunStart.picked(Self.records)
        XCTAssertEqual(p.far, 5); XCTAssertEqual(p.often, 1)
        XCTAssertEqual(RunStart.save(far: 5, often: nil, today: "2026-06-17").result, "Answer both to set a starting point.")
        XCTAssertTrue(RunStart.save(far: nil, often: 1, today: "2026-06-17").writes.isEmpty)
        let web: [(Double, Double, String, Int)] = [
            (0, 0, "Beginner / run-walk", 0), (1, 5, "Beginner / run-walk", 3), (3, 0, "Consolidating / post-beginner", 0),
            (5, 0, "Consolidating / post-beginner", 0), (10, 5, "Intermediate", 0), (10, 3, "Base-building / novice", 0),
            (18, 0, "Base-building / novice", 0), (18, 1, "Intermediate", 0),
        ]
        for (a, b, label, lvl) in web {
            let s = RunStart.save(far: a, often: b, today: "2026-06-17")
            XCTAssertEqual(s.result, "Starting at: \(label). Regenerate your week to apply it.")
            XCTAssertEqual(s.writes[1].value?.description, "{\"date\":\"2026-06-17\",\"startLevel\":\(lvl)}")
        }
        XCTAssertEqual(RunStart.save(far: 5, often: 1, today: "2026-06-17").writes[0].value?.description,
                       "{\"longestKm\":5,\"perWeek\":1,\"date\":\"2026-06-17\"}")
    }

    /// The share cards, against the arguments the web hands stShareCard on the same screens.
    func testShareCards() throws {
        let m = ReviewPage(day: TrainTests.day, records: TrainTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(ShareCard.week(m), ShareCard(seed: 3, amp: 1.1, label: "Week of 8 Jun", big: "2\nsessions", lines: ["7.2 km run"]))
        var l = LogSheet(TrainTests.today)
        for i in l.lifts.indices { for j in l.lifts[i].sets.indices { l.lifts[i].sets[j].done = true } }
        let out = l.saveRecords(nowMs: TrainTests.day.nowMs, morningScore: 41.5)
        var pairs = TrainTests.records.keys.map { (key: $0, value: TrainTests.records[$0]!) }
        for w in out { pairs.removeAll { $0.key == w.key }; if let v = w.value { pairs.append((w.key, v)) } }
        let d = try XCTUnwrap(SessionDone(day: TrainTests.day, records: RecordBag(pairs), content: TrainTests.content))
        // The web's line reads "Back Squat125.5 kg est. max" (textContent runs the two together).
        XCTAssertEqual(ShareCard.done(d, today: "2026-06-17"),
                       ShareCard(seed: 1, amp: 1.4, label: "New best", big: "Back Squat 107.5 kg \u{00D7} 5", lines: ["Back Squat 125.5 kg est. max"]))
        XCTAssertEqual(ShareCard.longDay("2026-06-17"), "Wednesday 17 Jun")
        XCTAssertEqual(ShareCard.longDay("2026-06-21"), "Sunday 21 Jun")
    }

    /// Week in review opening itself: Sunday (after the day's planned sessions or 5 pm), Monday, Tuesday.
    func testWeekReviewAuto() {
        let tz = TimeZone(identifier: "Australia/Brisbane")!
        func at(_ d: String, _ h: Int) -> AppDay {
            var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
            let p = d.split(separator: "-").map { Int($0)! }
            let date = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: h))!
            return AppDay(today: d, nowMs: date.timeIntervalSince1970 * 1000, timeZone: tz)
        }
        let r = TrainTests.records
        XCTAssertNil(WeekReviewAuto.due(day: at("2026-06-17", 9), records: r))
        XCTAssertEqual(WeekReviewAuto.due(day: at("2026-06-21", 18), records: r), "weekreview:seen:2026-06-15")
        XCTAssertEqual(WeekReviewAuto.due(day: at("2026-06-22", 8), records: r), "weekreview:seen:2026-06-15")
        XCTAssertEqual(WeekReviewAuto.due(day: at("2026-06-23", 8), records: r), "weekreview:seen:2026-06-15")
        XCTAssertNil(WeekReviewAuto.due(day: at("2026-06-24", 8), records: r))
        var seen = r; seen.set("weekreview:seen:2026-06-15", .string("2026-06-21"))
        XCTAssertNil(WeekReviewAuto.due(day: at("2026-06-22", 8), records: seen))
        XCTAssertNil(WeekReviewAuto.due(day: at("2026-06-21", 18), records: RecordBag()))
        // Sunday morning with a run planned and not logged: it waits.
        var planned = r; planned.set("weekplan:2026-06-21:am", .object(JSONObject([("type", .string("run"))])))
        XCTAssertNil(WeekReviewAuto.due(day: at("2026-06-21", 10), records: planned))
        XCTAssertEqual(WeekReviewAuto.due(day: at("2026-06-21", 17), records: planned), "weekreview:seen:2026-06-15")
    }
}
