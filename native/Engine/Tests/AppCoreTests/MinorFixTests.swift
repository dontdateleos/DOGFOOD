import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The engine audit's minor findings, each with a made-up case. */
final class MinorFixTests: XCTestCase {
    let d = OddDataTests.day, c = OddDataTests.content

    // m2: the median of 06:59 and 07:00 is 06:59.5, shown as 07:00, never 06:60.
    func testWakeClockNeverShowsSixtyMinutes() {
        var bag = OddDataTests.sample
        for i in 0...60 {
            let k = "entry:" + Day.shift(d.today, -i)
            if var e = bag.object(k) { e["wakeClock"] = .string(i % 2 == 0 ? "06:59" : "07:00"); bag.set(k, .object(e)) }
        }
        bag.set("weekplan:" + Day.shift(d.today, 1) + ":am", .object(JSONObject([("type", .string("strength")), ("details", .object(JSONObject()))])))
        let rd = Readings(day: d, records: bag, content: c)
        let a = BedtimeAdvice(day: d, records: bag, sr: rd.sr)
        XCTAssertNotNil(a)
        XCTAssertFalse(a?.wake.hasSuffix(":60") ?? true, a?.wake ?? "")
        XCTAssertFalse(a?.bed.hasSuffix(":60") ?? true)
    }

    // m3: a morning and an evening run of about the same length are two runs.
    func testTwoHealthRunsOnOneDay() throws {
        let j = "{\"date\":\"\(d.today)\",\"runs\":[{\"start\":\"2026-06-17T06:00:00+10:00\",\"durationMin\":30,\"distanceKm\":5,\"source\":\"Watch\"},{\"start\":\"2026-06-17T17:00:00+10:00\",\"durationMin\":31,\"distanceKm\":5.1,\"source\":\"Watch\"}]}"
        let r = HealthMerge.merge(days: [try JSONParser.parse(j).object!], records: RecordBag(), day: d)
        XCTAssertEqual(r.writes.filter { $0.key.hasPrefix("training:") }.count, 2)
        // The same run read again is still one.
        var bag = RecordBag()
        for w in r.writes { bag.set(w.key, w.value) }
        let again = HealthMerge.merge(days: [try JSONParser.parse(j).object!], records: bag, day: d)
        XCTAssertTrue(again.writes.filter { $0.key.hasPrefix("training:") }.isEmpty)
        // A run logged here (no start) of about the same length is still the same run.
        var manual = RecordBag()
        manual.set("training:\(d.today):1", .object(JSONObject([("date", .string(d.today)), ("type", .string("run")), ("durationMin", .number(32)), ("timestamp", .number(1))])))
        let one = "{\"date\":\"\(d.today)\",\"runs\":[{\"start\":\"2026-06-17T06:00:00+10:00\",\"durationMin\":30,\"distanceKm\":5,\"source\":\"Watch\"}]}"
        XCTAssertTrue(HealthMerge.merge(days: [try JSONParser.parse(one).object!], records: manual, day: d).writes.filter { $0.key.hasPrefix("training:") }.isEmpty)
    }

    // m4: food deleted in the food app stops counting; meals logged here stay.
    func testFoodDeletedInHealth() throws {
        var bag = RecordBag()
        bag.set("fuel:\(d.today)", .object(JSONObject([("meals", .array([.object(JSONObject([("cal", .number(300))]))])), ("water", .number(250))])))
        let f1 = try JSONParser.parse("{\"date\":\"\(d.today)\",\"dietaryKcal\":900,\"dietaryProteinG\":40}").object!
        for w in HealthMerge.merge(days: [f1], records: bag, day: d).writes { bag.set(w.key, w.value) }
        XCTAssertEqual(bag.object("fuel:\(d.today)")?.object("health")?.number("cal"), 900)
        let f2 = try JSONParser.parse("{\"date\":\"\(d.today)\"}").object!
        for w in HealthMerge.merge(days: [f2], records: bag, day: d).writes { bag.set(w.key, w.value) }
        XCTAssertNil(bag.object("fuel:\(d.today)")?["health"])
        XCTAssertEqual(bag.object("fuel:\(d.today)")?.objects("meals")?.count, 1)
        XCTAssertEqual(bag.object("fuel:\(d.today)")?.number("water"), 250)
        // Nothing from Health before and nothing now: no write.
        XCTAssertTrue(HealthMerge.merge(days: [f2], records: bag, day: d).writes.filter { $0.key.hasPrefix("fuel:") }.isEmpty)
    }

    // m5: each bar of the week has its own day's target; the line is their average.
    func testWeekBarsUseEachDaysTarget() {
        let f = FuelScreen(day: d, records: OddDataTests.sample, content: c)
        let p = Pillars(day: d, records: OddDataTests.sample, content: c)
        let cal = f.weekBars.first { $0.title == "Calories" }!
        XCTAssertEqual(cal.dayTargets, d.lastSevenDays.map { p.targets($0).cal })
        XCTAssertEqual(cal.target, JS.round(cal.dayTargets.reduce(0, +) / 7))
    }

    // m6: a morning lift logged keeps the evening run's fuel in today's target.
    func testSecondPlannedSessionStaysInTheTarget() {
        var bag = OddDataTests.sample
        for k in bag.keys(prefix: "training:\(d.today)") { bag.set(k, nil) }
        bag.set("weekplan:\(d.today):am", .object(JSONObject([("type", .string("strength")), ("details", .object(JSONObject()))])))
        bag.set("weekplan:\(d.today):pm", .object(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("distanceKm", .number(12)), ("runType", .string("long"))])))])))
        let planned = Pillars(day: d, records: bag, content: c).daySessions(d.today)
        XCTAssertEqual(planned.map(\.type), ["strength", "run"])
        bag.set("training:\(d.today):1", .object(JSONObject([("date", .string(d.today)), ("slot", .string("am")), ("type", .string("strength")), ("durationMin", .number(45)), ("timestamp", .number(1))])))
        let p = Pillars(day: d, records: bag, content: c)
        let after = p.daySessions(d.today)
        XCTAssertEqual(after.map(\.type), ["strength", "run"])
        XCTAssertEqual(after.first?.durationMin, 45)
        XCTAssertEqual(after.last?.distanceKm, 12)
        // A past day counts only what was logged.
        let y = Day.shift(d.today, -1)
        bag.set("weekplan:\(y):pm", .object(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("distanceKm", .number(12))])))])))
        bag.set("training:\(y):9", .object(JSONObject([("date", .string(y)), ("slot", .string("am")), ("type", .string("strength")), ("timestamp", .number(2))])))
        XCTAssertFalse(Pillars(day: d, records: bag, content: c).daySessions(y).contains { $0.type == "run" && $0.distanceKm == 12 })
    }

    // m7: two sessions alike in date, slot, time and kind stay two for fuel.
    func testTwinSessionsStayTwo() {
        var bag = RecordBag()
        for (i, km) in [(1, 5.0), (2, 10.0)] {
            bag.set("training:\(d.today):\(i)", .object(JSONObject([("date", .string(d.today)), ("slot", .string("am")), ("type", .string("run")), ("distanceKm", .number(km)), ("timestamp", .number(5))])))
        }
        XCTAssertEqual(Pillars.loggedSessions(bag).map(\.distanceKm), [5, 10])
    }
}

/* A user's own calorie target below the safety floor is kept, and flagged with words. */
final class CalorieFloorTests: XCTestCase {
    func testOwnTargetBelowTheFloorIsFlagged() {
        var bag = OddDataTests.sample
        let base = Pillars(day: OddDataTests.day, records: bag, content: OddDataTests.content).targets()
        XCTAssertGreaterThan(base.floor, 0)
        XCTAssertFalse(base.ownBelowFloor); XCTAssertNil(base.floorWarning)
        bag.set("settings:fuelTarget", .object(JSONObject([("cal", .number(base.floor - 300))])))
        let low = Pillars(day: OddDataTests.day, records: bag, content: OddDataTests.content).targets()
        XCTAssertEqual(low.cal, base.floor - 300)
        XCTAssertTrue(low.ownBelowFloor)
        XCTAssertEqual(low.floorWarning, "Below your safe floor of \(groupedNumber(base.floor)) kcal. Eating this little for long can stall recovery.")
        bag.set("settings:fuelTarget", .object(JSONObject([("cal", .number(base.floor + 100))])))
        XCTAssertFalse(Pillars(day: OddDataTests.day, records: bag, content: OddDataTests.content).targets().ownBelowFloor)
    }
}

/* The run form reads a clock as minutes: "27:30" is 27.5 min. */
final class RunMinutesTests: XCTestCase {
    func testMinutesAsAClock() {
        XCTAssertEqual(RunLog.minutesText("27:30"), 27.5)
        XCTAssertEqual(RunLog.minutesText(" 1:05:30 "), 65.5)
        XCTAssertEqual(RunLog.minutesText("27:20"), 27.33)
        XCTAssertEqual(RunLog.minutesText("27.5"), 27.5)
        XCTAssertEqual(RunLog.minutesText("27,5"), 27.5)
        for bad in ["27:75", "27:", ":30", "a:30", "1:2:3:4", "nan", "inf", "0x1F"] { XCTAssertNil(RunLog.minutesText(bad), bad) }
    }
    func testSaveWithAClock() {
        var r = RunLog(SessionFormTests.today("run"))
        r.distance = "5"; r.minutes = "27:30"
        XCTAssertEqual(r.pace, "5:30/km")
        let s = r.save(nowMs: SessionFormTests.now)
        XCTAssertTrue(s.logged)
        XCTAssertTrue(SessionFormTests.value(s.writes, "training:2026-06-17:1781645400000")?.contains("\"durationMin\":27.5") ?? false)
    }
}
