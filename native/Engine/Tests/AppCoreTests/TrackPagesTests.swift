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
        XCTAssertEqual(d.spoken, "Charge over 55 points: 57, 43, 64, 60, 66, 55, 59, 46, 60, 56, 60, 56, 53, 49, 54, 40, 53, 49, 50, 39, 44, 29, 51, 47, 47, 43, 46, 42, 47, 33, 36, 32, 44, 33, 37, 23, 26, 22, 35, 31, 41, 37, 50, 46, 51, 47, 58, 54, 60, 43, 29, 15, 15, 1, 12")
        XCTAssertEqual(d.big, "12 / 100")
        XCTAssertEqual(d.delta, TrackScreen.Delta(text: "\u{2191} 1.3", good: true))
        XCTAssertEqual(d.captions, ["Charge \u{00B7} vs last week"])
        let c = d.chart(width: 346)!
        XCTAssertEqual(c.ticks.map(\.text), ["74", "55", "37", "18", "0"])
        XCTAssertEqual(c.ticks.map(\.y), [10, 51.5, 93, 134.5, 176])
        XCTAssertEqual(c.labels.map { "\($0.text)@\($0.x):\($0.anchor)" },
                       ["23 May@63.8:middle", "28 May@112.8:middle", "1 Jun@165.1:middle", "6 Jun@214.1:middle", "10 Jun@266.5:middle", "17 Jun@338.0:end"])
        XCTAssertEqual(Array(c.line.prefix(4)).map { [$0.x, $0.y] }, [[34, 47.8], [41.3, 79.3], [45.3, 32], [52.5, 41]])
        let w = detail(.charge, .weekly)
        XCTAssertEqual(w.spoken, "Charge over 5 points: 61.5, 53.4, 44, 45.9, 18.7")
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
        XCTAssertEqual(hr.spoken, "Resting HR over 28 points: 51, 51, 53, 53, 51, 53, 52, 52, 51, 52, 53, 52, 52, 52, 51, 52, 52, 52, 51, 51, 53, 52, 51, 51, 52, 52, 54, 53")
        XCTAssertEqual(hr.big, "53"); XCTAssertEqual(hr.unit, "bpm")
        let hc = hr.chart(width: 346)!
        XCTAssertEqual(hc.ticks.map(\.text), ["54.4", "53.4", "52.5", "51.6", "50.6"])
        XCTAssertEqual(hc.labels.map(\.text), ["21 May", "26 May", "31 May", "5 Jun", "10 Jun", "17 Jun"])
        XCTAssertEqual(detail(.restingHR, .weekly).spoken, "Resting HR over 5 points: 52, 52, 51.9, 51.6, 53")
        let sl = detail(.sleepHrs, .weekly)
        XCTAssertEqual(sl.spoken, "Sleep over 5 points: 7.8, 7.5, 7.6, 7.6, 7.2")
        XCTAssertNil(sl.delta)
        XCTAssertEqual(sl.chart(width: 346)!.ticks.map(\.text), ["7.8", "7.6", "7.5", "7.3", "7.1"])
        let debt = detail(.sleepDebt, .daily)
        XCTAssertEqual(debt.captions, ["Sleep debt over the last 14 days", "Hours of sleep owed against 7.75 h a night. A long night pays back half. Still learning your need."])
        XCTAssertEqual(debt.chart(width: 346)!.ticks.map(\.text), ["8", "6", "4", "2", "0"])
        XCTAssertEqual(detail(.sleepDebt, .weekly).spoken, "Sleep debt over 5 points: 0.7, 3.1, 5.6, 6, 6.5")
        let wt = detail(.weight, .daily), wc = wt.chart(width: 346)!
        XCTAssertEqual(wt.spoken, "Weight over 3 points: 66.4, 65.9, 65.6")
        XCTAssertEqual(wc.ticks.map(\.text), ["66.5", "66.2", "66.0", "65.7", "65.4"])
        XCTAssertEqual(wc.labels.map { "\($0.text)@\($0.x)" }, ["19 Mar@34.0", "18 May@243.7", "14 Jun@338.0"])
        XCTAssertEqual(wc.gaps.count, 2)
        XCTAssertEqual(detail(.weight, .weekly).chart(width: 346)!.labels.map(\.text), ["16 Mar", "18 May", "8 Jun"])
        let bf = detail(.bodyFat, .daily), bc = bf.chart(width: 346)!
        XCTAssertEqual(bf.spoken, "Body fat % over 2 points: 24.5, 23.8")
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
                       ["Back Squat | 4 \u{00D7} 5 \u{00B7} 105 kg | same as last time", "Farmer Carry | 3 \u{00D7} 1 \u{00B7} 32 kg | first time"])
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

    func testWorkoutEdit() {
        let key = WorkoutPage(records: Self.records, date: "2026-06-15", timestamp: nil)!.key
        var e = WorkoutEdit(records: Self.records, key: key)!
        XCTAssertEqual(e.title, "Edit Lower")
        XCTAssertEqual(e.lifts.map { [$0.name, $0.sets, $0.reps, $0.kg] }, [["Back Squat", "4", "5", "105"], ["Farmer Carry", "3", "1", "32,32,30"]])
        e.lifts[0].reps = "6,5,5,4"; e.lifts[0].kg = "100"; e.notes = "Heavy"
        guard case .success(let v) = e.save(content: Self.content), let o = v.object else { return XCTFail() }
        let sq = o.objects("exercises")![0]
        XCTAssertEqual(sq.numbers("repsPerSet"), [6, 5, 5, 4])
        XCTAssertEqual(sq.number("sets"), 4); XCTAssertEqual(sq.number("reps"), 5); XCTAssertEqual(sq.number("volume"), 2000)
        XCTAssertEqual(sq.number("primaryVolume"), 2000); XCTAssertEqual(sq.number("secondaryVolume"), 1000)
        XCTAssertEqual(sq.object("effort")?.number("rir"), 1)
        XCTAssertNil(sq["repsPrefilled"])
        XCTAssertEqual(o.string("notes"), "Heavy")
        // Farmer carry logs a result (metres), so it moves no volume and its kg becomes the result.
        XCTAssertEqual(o.number("totalVolume"), 2000)
        XCTAssertEqual(o.objects("exercises")![1].number("result"), 32)
        e.lifts = e.lifts.map { var l = $0; l.reps = ""; return l }
        if case .failure(let f) = e.save(content: Self.content) { XCTAssertEqual(f.say, "Add reps to at least one lift, or delete the session") } else { XCTFail() }
        let runKey = WorkoutPage(records: Self.records, date: "2026-05-17", timestamp: nil)!.key
        var r = WorkoutEdit(records: Self.records, key: runKey)!
        XCTAssertEqual([r.runType, r.km, r.minutes], ["long", "7.6", "47"])
        r.km = "8"; r.minutes = "48"
        guard case .success(let rv) = r.save(content: Self.content) else { return XCTFail() }
        XCTAssertEqual(rv.object?.string("pace"), "6:00/km")
        r.minutes = ""
        if case .failure(let f) = r.save(content: Self.content) { XCTAssertEqual(f.say, "Add the time") } else { XCTFail() }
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
        XCTAssertEqual(fc.recent.map { "\($0.left) \($0.right)" }, ["15 Jun 32 kg \u{00D7} 1, 1, 1"])
    }

    func testLiftsAndBlocks() {
        let ix = LiftIndex(records: Self.records, content: Self.content)
        XCTAssertEqual(ix.search("").map { "\($0.name) \($0.sub)" },
                       ["Back Squat 8 sessions", "Bench Press 7 sessions", "Overhead Press 7 sessions", "Romanian Deadlift 7 sessions", "Farmer Carry 1 session"])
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
