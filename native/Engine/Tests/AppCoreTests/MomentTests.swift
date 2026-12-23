import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The moment screens: when each is due, once a day, and what it says. Made-up data. */
final class MomentTests: XCTestCase {
    let day = TrainTests.day, content = TrainTests.content
    func at(_ h: Double) -> AppDay { AppDay(today: day.today, nowMs: day.nowMs + (h - day.hour) * 3_600_000, timeZone: day.timeZone) }
    func bag(_ w: [RecordWrite], _ from: RecordBag = TrainTests.records) -> RecordBag { var b = from; for x in w { b.set(x.key, x.value) }; return b }

    func testDue() {
        let r = TrainTests.records
        XCTAssertEqual(Moment.due(day: at(7), records: r), .sleep)
        XCTAssertNil(Moment.due(day: at(3.5), records: r)); XCTAssertNil(Moment.due(day: at(12), records: r)); XCTAssertNil(Moment.due(day: at(19.9), records: r))
        XCTAssertEqual(Moment.due(day: at(20), records: r), .fuel)
        // Once a day each: the other still shows.
        let s = bag([Moment.seen(.sleep, day: at(7), records: r)])
        XCTAssertNil(Moment.due(day: at(8), records: s)); XCTAssertEqual(Moment.due(day: at(21), records: s), .fuel)
        let both = bag([Moment.seen(.fuel, day: at(21), records: s)], s)
        XCTAssertNil(Moment.due(day: at(22), records: both)); XCTAssertNil(Moment.due(day: at(8), records: both))
        // Seen yesterday is not seen today.
        var y = r; y.set(Moment.seenKey, .object(JSONObject([("sleep", .string("2026-06-16"))])))
        XCTAssertEqual(Moment.due(day: at(7), records: y), .sleep)
        // Off, no food, no sleep yet.
        let off = bag([(Moment.settingKey, .string("off"))])
        XCTAssertNil(Moment.due(day: at(7), records: off)); XCTAssertNil(Moment.due(day: at(21), records: off))
        let none = bag([("fuel:2026-06-17", nil), ("entry:2026-06-17", nil)])
        XCTAssertNil(Moment.due(day: at(7), records: none)); XCTAssertNil(Moment.due(day: at(21), records: none))
    }

    func testBest() throws {
        XCTAssertNil(Moment(bestIn: TrainTests.records, content: TrainTests.content, day: TrainTests.day), "nothing saved today")
        let m = try XCTUnwrap(Moment(bestIn: bag(MomentDemo.best(records: TrainTests.records, day: day)), content: TrainTests.content, day: day))
        XCTAssertEqual(m.label, "New best \u{00B7} Back Squat"); XCTAssertEqual(m.figure, "107.5 kg")
        XCTAssertTrue(m.lines[0].hasPrefix("For 5 reps. ") && m.lines[0].hasSuffix(" kg more than last time."), m.lines[0])
        XCTAssertEqual(m.lines[1], "5 sets in 52 minutes.")
        // A plain session saved after it the same day is not a best.
        let later = bag([("training:2026-06-17:9", .object(JSONObject([("date", .string(day.today)), ("type", .string("mobility")), ("timestamp", .number(day.nowMs + 9))])))],
                        bag(MomentDemo.best(records: TrainTests.records, day: day)))
        XCTAssertNil(Moment(bestIn: later, content: TrainTests.content, day: day))
    }

    func testBestWords() throws {
        func lift(_ ts: Double, _ d: String, _ w: Double, _ reps: Double) -> RecordWrite {
            ("training:\(d):\(JS.str(ts))", .object(JSONObject([("date", .string(d)), ("type", .string("strength")), ("timestamp", .number(ts)),
                ("exercises", .array([.object(JSONObject([("name", .string("Row")), ("sets", .number(1)), ("reps", .number(reps)), ("weight", .number(w))]))]))])))
        }
        func first(_ w: Double, _ r: Double, lb: Bool = false) -> [String]? {
            var b = RecordBag(); for x in [lift(1, "2026-06-10", 60, 5), lift(2, "2026-06-17", w, r)] { b.set(x.key, x.value) }
            if lb { b.set("settings:units", .object(JSONObject([("w", .string("lb"))]))) }
            return Moment(bestIn: b, content: TrainTests.content, day: day)?.lines
        }
        XCTAssertEqual(first(62.5, 5), ["For 5 reps. 2.5 kg more than last time.", "1 set."])
        XCTAssertEqual(first(60, 6)?.first, "For 6 reps. 1 more rep than last time.")
        XCTAssertEqual(first(55, 10)?.first, "For 10 reps. Best estimated max.")
        XCTAssertNil(first(55, 12))     // past ten reps an estimated max is a guess, and 55 is no record weight
        XCTAssertEqual(first(80, 1)?.first, "For 1 rep. 20 kg more than last time.")
        XCTAssertNil(first(60, 5))
        // Pull-ups with no weight: the reps are the figure.
        func ups(_ ts: Double, _ d: String, _ n: Double) -> RecordWrite {
            ("training:\(d):\(JS.str(ts))", .object(JSONObject([("date", .string(d)), ("type", .string("strength")), ("timestamp", .number(ts)),
                ("exercises", .array([.object(JSONObject([("name", .string("Pull-Up")), ("sets", .number(1)), ("reps", .number(n)), ("repsPerSet", .array([.number(n)]))]))]))])))
        }
        var pulls = RecordBag(); for x in [ups(1, "2026-06-10", 8), ups(2, "2026-06-17", 11)] { pulls.set(x.key, x.value) }
        let m = Moment(bestIn: pulls, content: TrainTests.content, day: day)
        XCTAssertEqual(m?.figure, "11 reps"); XCTAssertEqual(m?.lines, ["Most reps.", "1 set."])
        XCTAssertEqual(first(62.5, 5, lb: true)?.first, "For 5 reps. 5.5 lb more than last time.")
    }

    func testFuel() throws {
        let t = FuelScreen(day: day, records: TrainTests.records, content: content).targets
        func say(_ cal: Double, _ p: Double?, _ water: Double) -> Moment? {
            var meal = JSONObject([("n", .string("All day")), ("cal", .number(cal)), ("t", .number(day.nowMs))])
            if let p { meal["p"] = .number(p) }
            return Moment(fuel: FuelScreen(day: at(21), records: bag([("fuel:2026-06-17", .object(JSONObject([("meals", .array([.object(meal)])), ("water", .number(water))])))]), content: content))
        }
        let cal = JS.round(t.cal)
        XCTAssertEqual(say(cal - 60, t.protein, 2800)?.lines, ["60 off your target.", "Protein done. 2.8 L of water."])
        XCTAssertEqual(say(cal, nil, 0)?.lines, ["Right on your target."])
        XCTAssertEqual(say(cal - 600, 50, 0)?.lines, ["600 left, if you\u{2019}re still eating.", "50 of \(groupedNumber(t.protein)) g protein."])
        XCTAssertEqual(say(cal + 400, nil, 0)?.lines, ["400 over today. One day changes little."])
        XCTAssertNil(say(0, nil, 500))
    }

    func testSleep() throws {
        let r = RecoverScreen(day: day, records: TrainTests.records, content: content)
        let m = try XCTUnwrap(Moment(sleep: r))
        XCTAssertEqual(m.figure, r.pillars.sleep.map(JS.str)); XCTAssertTrue(m.lines[0].hasPrefix("7 h. "), m.lines[0])
        var e = TrainTests.records.object("entry:2026-06-17")!; e["durationHrs"] = .number(4.5)
        let short = try XCTUnwrap(Moment(sleep: RecoverScreen(day: day, records: bag([("entry:2026-06-17", .object(e))]), content: content)))
        XCTAssertEqual(short.lines.count, 1); XCTAssertTrue(short.lines[0].hasPrefix("4 h 30. "), short.lines[0])
        XCTAssertNil(Moment(sleep: RecoverScreen(day: day, records: bag([("entry:2026-06-17", nil)]), content: content)))
        print("moment sample:", m.lines, m.figure, short.lines, short.figure)
    }
}
