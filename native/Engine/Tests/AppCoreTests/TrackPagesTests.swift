import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Track's pages on the made-up sample at the frozen moment of the web reference shots
   (2026-06-17 07:30 Brisbane). Expected values are read off the running web app: the detail
   page's chart (its aria-label, gridline and date texts, the path), the score drivers, every
   workout's page, every lift's page, the Lifts list and its search, and Blocks. */
final class TrackPagesTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func detail(_ m: TrackScreen.Metric, _ p: MetricDetail.Period) -> MetricDetail {
        MetricDetail(day: Self.day, records: Self.records, content: Self.content, metric: m, period: p)
    }

    func testChargeDetail() {
        let d = detail(.charge, .daily)
        XCTAssertEqual(d.spoken, "Charge, 21 May to 17 Jun: from 57 to 12, low 0, high 66")
        // The month's own average leads: this morning's is on Recover. No change is shown without a month to compare.
        XCTAssertEqual(d.big, "47")
        XCTAssertEqual(d.unit, "/ 100")
        XCTAssertNil(d.delta)
        XCTAssertEqual(d.captions, ["28-day average"])
        let c = d.chart(width: 346)!
        XCTAssertEqual(c.ticks.map(\.text), ["74", "55", "37", "18", "0"])
        XCTAssertEqual(c.ticks.map(\.y), [10, 51.5, 93, 134.5, 176])
        XCTAssertEqual(c.labels.map { "\($0.text)@\($0.x):\($0.anchor)" },
                       ["23 May@63.8:middle", "28 May@112.8:middle", "1 Jun@165.1:middle", "6 Jun@214.1:middle", "10 Jun@266.5:middle", "17 Jun@338.0:end"])
        XCTAssertEqual(Array(c.line.prefix(4)).map { [$0.x, $0.y] }, [[34, 48], [41.3, 79.4], [45.3, 32.3], [52.5, 41.3]])
        let w = detail(.charge, .weekly)
        XCTAssertEqual(w.spoken, "Charge, 18 May to 15 Jun: from 61.5 to 18.7, low 18.7, high 61.5")
        let wc = w.chart(width: 346)!
        XCTAssertEqual(wc.ticks.map(\.text), ["67", "53", "40", "27", "14"])
        XCTAssertEqual(wc.labels.map(\.text), ["18 May", "25 May", "1 Jun", "8 Jun", "15 Jun"])
        XCTAssertEqual(wc.line.map { [$0.x, $0.y] }, [[34, 26.1], [110, 51.3], [186, 80.8], [262, 74.9], [338, 159.9]])
        // What has been moving it: costs with how to improve, then what holds it up.
        let dr = d.drivers!
        XCTAssertEqual(dr.dropping.map(\.label), ["Sessions below your trend", "Muscles still recovering"])
        XCTAssertEqual(dr.dropping.map(\.pts), ["\u{2212}8", "\u{2212}3"])
        XCTAssertEqual(dr.dropping.map(\.sub), ["today \u{2212}5 \u{00B7} 7 of 7 mornings", "today \u{2212}5 \u{00B7} 4 of 7 mornings"])
        XCTAssertEqual(dr.dropping[0].fix, "Recent sessions came in under your trend. An easy week usually turns this around.")
        XCTAssertEqual(dr.holding.map(\.label), ["Fitness ahead of fatigue", "Good sleep last night"])
        XCTAssertEqual(dr.holding.map(\.pts), ["+7", "+1"])
        XCTAssertEqual(dr.holding.map(\.sub), ["today \u{2212}10 \u{00B7} 7 of 7 mornings", "today \u{2212}1 \u{00B7} 7 of 7 mornings"])
        XCTAssertEqual((dr.dropping + dr.holding).map(\.bar), [1, 0.34, 0.83, 0.12])
    }

    func testOtherDetails() {
        let hr = detail(.restingHR, .daily)
        XCTAssertEqual(hr.spoken, "Resting HR, 21 May to 17 Jun: from 51 to 53, low 51, high 54")
        XCTAssertEqual(hr.big, "52"); XCTAssertEqual(hr.unit, "bpm")
        let hc = hr.chart(width: 346)!
        XCTAssertEqual(hc.ticks.map(\.text), ["54.4", "53.4", "52.5", "51.6", "50.6"])
        XCTAssertEqual(hc.labels.map(\.text), ["21 May", "26 May", "31 May", "5 Jun", "10 Jun", "17 Jun"])
        XCTAssertEqual(detail(.restingHR, .weekly).spoken, "Resting HR, 18 May to 15 Jun: from 52 to 53, low 51.6, high 53")
        let sl = detail(.sleepHrs, .weekly)
        XCTAssertEqual(sl.spoken, "Sleep, 18 May to 15 Jun: from 7.8 to 7.2, low 7.2, high 7.8")
        XCTAssertNil(sl.delta)
        XCTAssertEqual(sl.chart(width: 346)!.ticks.map(\.text), ["7.8", "7.6", "7.5", "7.3", "7.1"])
        let debt = detail(.sleepDebt, .daily)
        XCTAssertEqual(debt.captions, ["Sleep debt over the last 14 days", "Hours of sleep owed against 7.75 h a night. A long night pays back half. Still learning your need."])
        XCTAssertEqual(debt.chart(width: 346)!.ticks.map(\.text), ["5", "4", "2", "1", "0"])
        XCTAssertEqual(detail(.sleepDebt, .weekly).spoken, "Sleep debt, 18 May to 15 Jun: from 0.2 to 3.7, low 0.2, high 3.7")
        let wt = detail(.weight, .daily), wc = wt.chart(width: 346)!
        XCTAssertEqual(wt.spoken, "Weight, 19 Mar to 14 Jun: from 66.4 to 65.6, low 65.6, high 66.4")
        XCTAssertEqual(wc.ticks.map(\.text), ["66.5", "66.2", "66.0", "65.7", "65.4"])
        XCTAssertEqual(wc.labels.map { "\($0.text)@\($0.x)" }, ["19 Mar@34.0", "18 May@243.7", "14 Jun@338.0"])
        XCTAssertEqual(wc.gaps.count, 2)
        XCTAssertEqual(detail(.weight, .weekly).chart(width: 346)!.labels.map(\.text), ["16 Mar", "18 May", "8 Jun"])
        let bf = detail(.bodyFat, .daily), bc = bf.chart(width: 346)!
        XCTAssertEqual(bf.spoken, "Body fat %, 19 Mar to 14 Jun: from 24.5 to 23.8, low 23.8, high 24.5")
        XCTAssertNotNil(bf.note)
        XCTAssertEqual(bc.ticks.map(\.text), ["31", "27", "23", "19", "16"])
        XCTAssertEqual(bc.line.map { [$0.x, $0.y] }, [[34, 77.8], [338, 85.7]])
    }

    func testWorkoutPages() {
        let w = WorkoutPage(records: Self.records, date: "2026-06-15", timestamp: "1781472600000")!
        XCTAssertEqual(w.title, "Lower"); XCTAssertEqual(w.sub, "Mon 15 Jun")
        XCTAssertEqual(w.stats.map { "\($0.value) \($0.label)" }, ["52 min Duration", "7 Sets", "4,200 kg moved"])
        XCTAssertEqual(w.heading, "Lifts \u{00B7} vs last time")
        XCTAssertEqual(w.rows.map { "\($0.name) | \($0.detail) | \($0.vs ?? "")" },
                       ["Back Squat | 4 \u{00D7} 5 \u{00B7} 105 kg | same as last time", "Farmer Carry | 3 \u{00D7} 1 \u{00B7} 32, 32, 30 kg \u{00B7} best 40 m | first time"])
        XCTAssertEqual(w.notes, "Felt good \u{2014} 5/5 & no pain")
        let push = WorkoutPage(records: Self.records, date: "2026-05-02", timestamp: nil)!
        XCTAssertEqual(push.stats.map(\.value), ["7", "2,670"])
        XCTAssertEqual(push.rows.map(\.vs), ["+1.3 kg", "same as last time"])
        XCTAssertEqual(push.rows[0].detail, "4 \u{00D7} 6 \u{00B7} 71.25 kg")
        let run = WorkoutPage(records: Self.records, date: "2026-05-17", timestamp: nil)!
        XCTAssertEqual(run.title, "Long run")
        XCTAssertEqual(run.stats.map { "\($0.value) \($0.label)" }, ["7.6 km Distance", "47 min Time", "6:11 Pace /km"])
        let mob = WorkoutPage(records: Self.records, date: "2026-06-13", timestamp: nil)!
        XCTAssertEqual(mob.title, "Mobility")
        XCTAssertEqual(mob.stats.map { "\($0.value) \($0.label)" }, ["2 Movements", "5 min Held"])
        XCTAssertEqual(mob.rows.map { "\($0.name) \($0.detail)" }, ["Couch Stretch 2 \u{00D7} 45 s", "Deep Squat Hold 1 \u{00D7} 90 s"])
        let iv = WorkoutPage(records: Self.records, date: "2026-06-14", timestamp: nil)!
        XCTAssertEqual(iv.title, "Intervals"); XCTAssertEqual(iv.rows.map(\.detail), ["6 x 400 m"])
        XCTAssertEqual(WorkoutPage(records: Self.records, date: "2026-04-23", timestamp: nil)!.rows.map(\.vs), ["first time", "first time"])
    }

    func testLiftPages() {
        let sq = LiftPage(day: Self.day, records: Self.records, key: "back squat")
        XCTAssertEqual(sq.title, "Back Squat"); XCTAssertEqual(sq.big, "122.5")
        XCTAssertEqual(sq.chip, TrackScreen.Delta(text: "+14.6 kg", good: true))
        XCTAssertEqual(sq.line, "Goal 120 kg reached.")
        XCTAssertNil(sq.goal)
        XCTAssertEqual(sq.prs.map { "\($0.tag ?? "") \($0.left) / \($0.right)" },
                       ["new 105 kg \u{00D7} 5 / 4 Jun \u{00B7} heaviest", "pr 102.5 kg \u{00D7} 5 / 28 May \u{00B7} heaviest",
                        "pr 100 kg \u{00D7} 5 / 21 May \u{00B7} heaviest", "pr 97.5 kg \u{00D7} 5 / 14 May \u{00B7} heaviest"])
        XCTAssertEqual(sq.recent.count, 8)
        XCTAssertEqual(sq.recent.first.map { "\($0.left) \($0.right)" }, "15 Jun 105 kg \u{00D7} 5, 5, 5, 5")
        let ch = sq.chart!
        XCTAssertEqual(ch.grid.map(\.text), ["103", "114", "124"])
        XCTAssertEqual(ch.grid.map { JS.round($0.y * 10) / 10 }, [146, 78, 10])
        XCTAssertEqual(ch.line.map { [JS.round($0.x * 10) / 10, JS.round($0.y * 10) / 10] },
                       [[34, 134.7], [83.3, 115.8], [132.7, 96.9], [182, 78], [231.3, 59.1], [280.7, 40.2], [330, 21.3]])
        XCTAssertEqual(LiftPage(day: Self.day, records: Self.records, key: "bench press").chip?.text, "+7.5 kg")
        XCTAssertEqual(LiftPage(day: Self.day, records: Self.records, key: "overhead press").big, "55.4")
        XCTAssertEqual(LiftPage(day: Self.day, records: Self.records, key: "romanian deadlift").big, "98.2")
        let fc = LiftPage(day: Self.day, records: Self.records, key: "farmer carry")
        XCTAssertEqual(fc.big, "32"); XCTAssertNil(fc.chip); XCTAssertNil(fc.chart); XCTAssertTrue(fc.prs.isEmpty)
        XCTAssertEqual(fc.recent.map { "\($0.left) \($0.right)" }, ["15 Jun 32, 32, 30 kg \u{00B7} 40 m"])
    }

    func testLiftsAndBlocks() {
        let ix = LiftIndex(records: Self.records, content: Self.content, today: Self.day.today)
        XCTAssertEqual(ix.search("").map { "\($0.name) \($0.sub)" },
                       ["Back Squat 105 kg \u{00B7} 8 sessions", "Bench Press 77.5 kg \u{00B7} 7 sessions", "Overhead Press 43.75 kg \u{00B7} 7 sessions", "Romanian Deadlift 77.5 kg \u{00B7} 7 sessions", "Farmer Carry 32 kg \u{00B7} 1 session"])
        XCTAssertEqual(ix.search("sq").map(\.name), ["Back Squat"])
        XCTAssertEqual(ix.search("press").map(\.name), ["Bench Press", "Overhead Press"])
        XCTAssertEqual(ix.search("row").count, 0)
        let b = BlockHistory(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(b.rows.map { "\($0.title) | \($0.right) | \($0.sub)\($0.delta.map { " \u{00B7} " + $0 } ?? "")" },
                       ["Block 1 | 12 sessions \u{00B7} 38,460 kg | from 20 Apr \u{00B7} Back Squat 102.5 kg \u{00B7} Bench Press 76.25 kg \u{00B7} Overhead Press 42.5 kg",
                        "Block 2 (current) | 3 sessions \u{00B7} 11,070 kg | from 1 Jun \u{00B7} Back Squat 105 kg \u{00B7} Bench Press 77.5 kg \u{00B7} Overhead Press 43.75 kg \u{00B7} in progress"])
        XCTAssertNil(b.summary)
    }
}

final class MetricDeltaTests: XCTestCase {
    /// A metric's page and its row on Trends say the same change, against the same month.
    func testPageAgreesWithItsRow() {
        var r = RecordBag()
        let day = RecoverFuelTests.day
        for i in 0..<60 {
            let d = Day.shift(day.today, -i)
            r.set("entry:\(d)", .object(JSONObject([("date", .string(d)), ("restingHR", .number(i < 28 ? 50 : 54))])))
        }
        let row = TrackScreen(day: day, records: r, content: RecoverFuelTests.content).rows.first { $0.key == "restingHR" }?.delta
        let page = MetricDetail(day: day, records: r, content: RecoverFuelTests.content, metric: .restingHR, period: .daily)
        XCTAssertNotNil(row)
        XCTAssertEqual(page.delta, row)
        XCTAssertTrue(page.captions.first?.hasSuffix("vs last month") == true, page.captions.first ?? "")
    }
}
