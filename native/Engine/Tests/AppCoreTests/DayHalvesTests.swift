import XCTest
@testable import AppCore
import Engine
import StoreCore

/// The logic audit of 1 January 2027: one thing logged does not answer for the whole day, one lift is in a session
/// once, and a warm-up, a meal and a number are read as they were meant.
final class DayHalvesTests: XCTestCase {
    static let day = TrainMoreTests.day, t = TrainMoreTests.day.today
    func o(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    func bag(_ kv: [String: String]) -> RecordBag { var b = RecordBag(); for (k, v) in kv { b.set(k, o(v)) }; return b }
    func logged(_ type: String, _ slot: String = "am") -> String { #"{"type":"\#(type)","date":"\#(Self.t)","slot":"\#(slot)","durationMin":20,"timestamp":1}"# }

    func testTheWatchKeepsTonightsRun() {
        let t = Self.t, run = #"{"type":"run","details":{"runType":"long","distanceKm":16}}"#, lift = #"{"type":"strength","details":{}}"#
        func runs(_ more: [String: String]) -> Int { WatchRun.ahead(day: Self.day, records: bag(["weekplan:\(t):am": lift, "weekplan:\(t):pm": run].merging(more) { $1 })).count }
        XCTAssertEqual(runs([:]), 1)
        XCTAssertEqual(runs(["training:\(t):1": logged("strength")]), 1, "a morning lift took the evening's run away")
        XCTAssertEqual(runs(["training:\(t):1": logged("run", "pm")]), 0)
        XCTAssertEqual(runs(["training:\(t):1": logged("run", "am")]), 0, "the run was done early")
        XCTAssertEqual(runs(["logging:\(t)": #"{"at":1,"pm":1}"#]), 0)
    }

    func testAStretchLeavesTheDayOpen() {
        let t = Self.t, lift = #"{"type":"strength","details":{}}"#, move = #"{"type":"mobility","details":{}}"#
        func open(_ kv: [String: String]) -> Bool { !PlanKeep.openDates([t], today: t, records: bag(kv)).isEmpty }
        XCTAssertTrue(open(["weekplan:\(t):pm": lift, "training:\(t):1": logged("mobility")]))
        XCTAssertFalse(open(["weekplan:\(t):pm": lift, "training:\(t):1": logged("strength")]))
        XCTAssertFalse(open(["weekplan:\(t):am": move, "training:\(t):1": logged("mobility")]), "the planned stretch is done")
    }

    func testTonightsLongRunStillFeedsTheDay() {
        let t = Self.t, r = bag(["weekplan:\(t):pm": #"{"type":"run","details":{"runType":"long","distanceKm":20}}"#, "training:\(t):1": logged("mobility")])
        XCTAssertEqual(Pillars(day: Self.day, records: r, content: TrainMoreTests.content).dayType(t), "long")
        var done = r; done.set("training:\(t):2", o(logged("run", "pm")))
        XCTAssertEqual(Pillars(day: Self.day, records: done, content: TrainMoreTests.content).dayType(t), "moderate")
    }

    func testUntickingDeloadAfterALiftWasAdded() {
        let t = Self.t, key = "weekplan:\(t):am"
        var r = bag([key: #"{"type":"strength","details":{"exercises":[{"name":"Back Squat","sets":4},{"name":"Bench Press","sets":4}]}}"#])
        for w in EasyWeek.writes(on: true, day: Self.day, records: r, content: TrainMoreTests.content) { r.set(w.key, w.value) }
        var b = r.object(key)!, d = b.object("details")!, x = d.objects("exercises")!
        XCTAssertLessThan(x[0].number("sets")!, 4)
        x.insert(JSONObject([("name", .string("Row")), ("sets", .number(3))]), at: 0)
        d["exercises"] = .array(x.map { .object($0) }); b["details"] = .object(d); r.set(key, .object(b))
        for w in EasyWeek.writes(on: false, day: Self.day, records: r, content: TrainMoreTests.content) { r.set(w.key, w.value) }
        XCTAssertEqual(r.object(key)!.object("details")!.objects("exercises")!.map { $0.number("sets") }, [3, 4, 4])
        XCTAssertNotEqual(r.object(key)!.object("details")!.bool("deloadApplied"), true)
    }

    func testOneLiftIsInASessionOnce() {
        var s = LogOneTests.sheet()
        let n = s.lifts.count, first = s.lifts[0].name
        s.addLift(first.uppercased()); XCTAssertEqual(s.lifts.count, n)
        XCTAssertNil(s.swapLift(1, to: first)); XCTAssertNotEqual(s.lifts[1].name, first)
    }

    func testASupersetWaitsForTheWarmUps() {
        var s = LogOneTests.sheet()
        s.addWarmupSets(lift: 0)
        _ = s.toggleSuperset(lift: 0)
        let warm = s.lifts[0].sets.filter(\.warm).count
        XCTAssertGreaterThan(warm, 1)
        let k = s.tick(lift: 0, set: 0, nowMs: 1, picked: nil)
        XCTAssertEqual(k?.next?.lift, 0); XCTAssertEqual(k?.next?.set, 1); XCTAssertNotNil(k?.restSeconds)
        for i in 1..<warm { _ = s.tick(lift: 0, set: i, nowMs: 1, picked: nil) }
        XCTAssertEqual(s.tick(lift: 0, set: warm, nowMs: 1, picked: nil)?.next?.lift, 1, "the work sets still take turns")
    }

    func testAMealChangedOnOnePhoneIsOneMeal() {
        let a = o(#"{"meals":[{"n":"Toast","cal":200,"t":3},{"n":"A","cal":1,"t":9},{"n":"B","cal":2,"t":9}]}"#)
        let b = o(#"{"meals":[{"n":"Toast","cal":100,"t":3},{"n":"A","cal":1,"t":9},{"n":"C","cal":3,"t":9}],"water":250}"#)
        let m = CloudBackup.joined(a, b, firstNewer: true)!.object!.objects("meals")!
        XCTAssertEqual(m.map { $0.number("cal")! }, [200, 1, 2, 3])
    }

    func testThousandsAreNotDecimals() {
        func same(_ a: String, _ b: String) { XCTAssertEqual(FoodLine(a).items.map(\.cal), FoodLine(b).items.map(\.cal), a) }
        same("1,000 ml milk", "1000 ml milk"); same("1,5 l milk", "1.5 l milk"); same("0,250 l milk", "0.250 l milk")
    }
}
