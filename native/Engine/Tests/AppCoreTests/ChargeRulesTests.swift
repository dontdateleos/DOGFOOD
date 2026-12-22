import XCTest
@testable import AppCore
@testable import Engine
import StoreCore

/* The app's own rules for Charge (SignalInputs.ownRules and round it), on sixty made-up days. */
final class ChargeRulesTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    var t: String { Self.day.today }
    func ago(_ k: Int) -> String { Day.shift(t, -k) }
    /// Sixty ordinary nights; `with` changes a day's record.
    func bag(_ with: (Int, inout JSONObject) -> Void = { _, _ in }) -> RecordBag {
        var b = RecordBag()
        for k in 0..<60 {
            var o = JSONObject([("date", .string(ago(k))), ("durationHrs", .number(7.5 + Double(k % 5) * 0.2)), ("wakeClock", .string("06:3\(k % 6)")), ("bedClock", .string("22:3\(k % 7)")),
                                ("restingHR", .number(52 + Double(k * 7 % 5) - 2)), ("respiratoryRate", .number(14 + Double(k * 3 % 5) * 0.1)),
                                ("temperatureDeviation", .number(Double(k * 3 % 5) * 0.08 - 0.16)), ("steps", .number(8000 + Double(k * 13 % 7) * 300)), ("sleepSource", .string("Watch"))])
            with(k, &o)
            b.set("entry:\(ago(k))", .object(o))
        }
        return b
    }
    func read(_ b: RecordBag) -> Readings { Readings(day: Self.day, records: b, content: Self.content) }
    func run(_ k: Int, _ min: Double, _ id: String = "a") -> (String, JSONValue) {
        ("training:\(ago(k)):\(id)", .object(JSONObject([("date", .string(ago(k))), ("type", .string("run")), ("runType", .string("easy")), ("durationMin", .number(min)), ("rpe", .number(4)), ("timestamp", .number(Self.day.midnightMs(ago(k)) + 7 * 3_600_000))])))
    }

    func testAMildShiftHoldsLess() {
        // The last six nights a little warmer and quicker, as in half of every cycle; then a real fever.
        let mild = read(bag { k, o in if k < 6 { o["temperatureDeviation"] = .number(0.35); o["restingHR"] = .number(56) } })
        let ill = read(bag { k, o in if k < 6 { o["temperatureDeviation"] = .number(1.2); o["restingHR"] = .number(64); o["respiratoryRate"] = .number(17) } })
        XCTAssertTrue(ill.sr.illness.firing); XCTAssertEqual(ill.sr.gate, 0.4)
        if mild.sr.illness.firing { XCTAssertEqual(mild.sr.gate, 0.7) }
        XCTAssertGreaterThan(mild.sr.shown, ill.sr.shown)
        let w = ChargeWhy(ill)
        XCTAssertEqual(w.down.first?.label, "Body under strain")
        XCTAssertEqual(RecoverMoreHelp(ill)?.title, "Take it easy")
    }
    func RecoverMoreHelp(_ r: Readings) -> RecoverScreen.Help? { RecoverScreen.help(drivers: ChargeWhy.driversNow(r), plan: NightPlan(day: Self.day, records: r.records, sr: r.sr), sessionDone: false) }

    func testANewWatch() {
        // Five beats and two breaths higher from the day the watch changed.
        let new = read(bag { k, o in if k < 10 { o["sleepSource"] = .string("Ring"); o["restingHR"] = .number((o.number("restingHR") ?? 0) + 5); o["respiratoryRate"] = .number((o.number("respiratoryRate") ?? 0) + 2) } })
        XCTAssertFalse(new.sr.illness.firing)
        XCTAssertEqual(new.sr.shown, read(bag()).sr.shown, accuracy: 8)
    }
    func testCoolSkinIsNotStrain() {
        let cool = read(bag { k, o in if k == 0 { o["temperatureDeviation"] = .number(-1.2); o["respiratoryRate"] = .number(12) } })
        let warm = read(bag { k, o in if k == 0 { o["temperatureDeviation"] = .number(1.2); o["respiratoryRate"] = .number(17) } })
        XCTAssertEqual(cool.sr.parts["illnessCh"] ?? 0, 0, accuracy: 0.01)
        XCTAssertLessThan(warm.sr.parts["illnessCh"] ?? 0, -0.5)
    }
    func testAMissingNightIsNotAPerfectOne() {
        // Short nights all along, then the watch off for three: not suddenly rested.
        func short(_ gap: Bool) -> Readings { read(bag { k, o in
            o["durationHrs"] = gap && (1...3).contains(k) ? .null : .number(5.2 + Double(k % 3) * 0.1) }) }
        XCTAssertEqual(short(true).sr.shown, short(false).sr.shown, accuracy: 8)
        XCTAssertTrue(short(false).shortOnSleep)
        XCTAssertFalse(read(bag()).shortOnSleep)
        XCTAssertTrue(ChargeWhy(short(false)).tagNote?.contains("under your need") ?? false)
    }
    func testJetLag() {
        func jet(_ from: Double, _ to: Double, _ days: Int) -> Double {
            var b = bag(), log = JSONObject()
            for k in 0..<40 { log[ago(k)] = .number(k >= days ? from : to) }
            b.set("settings:tzByDate", .object(log))
            return read(b).sr.parts["jetLag"] ?? 0
        }
        XCTAssertLessThan(jet(600, 60, 1), -0.2)                    // Brisbane to London, the first days
        XCTAssertLessThan(jet(600, 60, 1), jet(600, 60, 7))         // wearing off
        XCTAssertEqual(jet(600, 60, 14), 0, accuracy: 0.01)
        XCTAssertEqual(jet(720, -660, 2), jet(60, 120, 2), accuracy: 0.3)   // over the date line: an hour, not 23
    }
    func testAClassTheWatchSaw() {
        var b = bag()
        let e0 = read(b).charge!.charge
        var o = b.object("entry:\(t)")!
        o["appleWorkouts"] = .array([.object(JSONObject([("start", .string("2026-06-16T20:45:00Z")), ("kind", .string("ride")), ("durationMin", .number(60)), ("avgHR", .number(140))]))])
        b.set("entry:\(t)", .object(o))
        let r = read(b)
        XCTAssertLessThan(r.charge!.charge, e0 - 2)
        XCTAssertTrue(r.charge!.parts.contains { $0.label == "cardio" })
        // A walk does not: it is in the steps.
        o["appleWorkouts"] = .array([.object(JSONObject([("start", .string("2026-06-16T20:45:00Z")), ("kind", .string("walk")), ("durationMin", .number(25))]))])
        b.set("entry:\(t)", .object(o))
        XCTAssertEqual(read(b).charge!.charge, e0, accuracy: 0.5)
    }
    func testTheNightPutRightAfterTraining() {
        var b = bag { k, o in if k == 0 { o["durationHrs"] = .number(3) } }
        let before = RecoverScreen(day: Self.day, records: b, content: Self.content)
        for w in before.writes { b.set(w.key, w.value) }
        let woke = b.object("chargeWoke:\(t)")!.number("v")!
        let (k, v) = run(0, 30); b.set(k, v)
        XCTAssertEqual(read(b).chargeWokeWrite, nil, "the same night: kept")
        var o = b.object("entry:\(t)")!; o["durationHrs"] = .number(8); b.set("entry:\(t)", .object(o))
        XCTAssertGreaterThan(read(b).chargeWokeWrite ?? 0, woke)
    }
    func testAFirstSnackCostsNothing() {
        func cost(_ kcal: Double, _ label: String) -> Double {
            var b = RecoverFuelTests.records
            b.set("fuel:\(t)", .object(JSONObject([("date", .string(t)), ("meals", .array([.object(JSONObject([("name", .string("Snack")), ("kcal", .number(kcal)), ("protein", .number(5))]))]))])))
            let day = AppDay(today: t, nowMs: Self.day.midnightMs(t) + 16 * 3_600_000, timeZone: Self.day.timeZone)
            return Pillars(day: day, records: b, content: Self.content).drains(t).first { $0.label == label }?.pts ?? 0
        }
        XCTAssertEqual(cost(120, "low fuel"), 0)
    }
    func testTheUsualWeek() {
        // Three runs a week for three weeks, the same each week: a usual week is 100%, not 133%.
        var b = bag()
        for k in [1, 3, 5, 8, 10, 12, 15, 17, 20] { let (key, v) = run(k, 30); b.set(key, v) }
        XCTAssertEqual(RecoverScreen(day: Self.day, records: b, content: Self.content).balance.acwr ?? 0, 1, accuracy: 0.1)
        var few = bag()
        for k in [1, 3, 5] { let (key, v) = run(k, 30); few.set(key, v) }
        XCTAssertNil(RecoverScreen(day: Self.day, records: few, content: Self.content).balance.acwr)
    }
    func testWhyAddsUp() {
        for b in [bag { k, o in if k == 0 { o["durationHrs"] = .number(4) } }, bag(), bag { k, o in if k == 0 { o["unwell"] = .number(1) } }] {
            let r = read(b), w = ChargeWhy(r)
            let sum = (w.up + w.down).reduce(0) { $0 + JS.round($1.pts) }
            XCTAssertEqual(50 + sum, r.sr.shown, accuracy: 2.5)
            XCTAssertLessThan(abs((w.up + w.down).first { $0.k == "rest" }?.pts ?? 0), 12)
        }
        XCTAssertEqual(ChargeWhy(read(bag { k, o in if k == 0 { o["unwell"] = .number(1) } })).down.first?.label, "You said unwell")
    }
}

final class RecoverButtonsTests: XCTestCase {
    let day = RecoverFuelTests.day
    func testTonight() {
        let mid = day.midnightMs(day.today)
        XCTAssertEqual(ReminderTimes.tonight(bed: "22:35", day: day)?.clock, "22:05"); XCTAssertEqual(ReminderTimes.tonight(bed: "22:35", day: day)?.atMs, mid + 1325 * 60000)
        XCTAssertEqual(ReminderTimes.tonight(bed: "00:15", day: day)?.clock, "23:45"); XCTAssertEqual(ReminderTimes.tonight(bed: "00:15", day: day)?.atMs, mid + 1425 * 60000)
        XCTAssertNil(ReminderTimes.tonight(bed: "", day: day))
    }
    func testAnotherNight() {
        var b = RecordBag(); let d = Day.shift(day.today, -3)
        b.set("entry:\(d)", .object(JSONObject([("durationHrs", .number(5)), ("bedClock", .string("01:00")), ("wakeClock", .string("06:00"))])))
        let m = MorningCheckIn(day: day, records: b, content: RecoverFuelTests.content, editNight: true, date: d)
        XCTAssertTrue(m.askNight); XCTAssertEqual(m.times.bed, 60); XCTAssertEqual(m.times.wake, 360)
        XCTAssertEqual(MorningCheckIn.set(m.night(bed: 1380, wake: 360, changed: true, rhr: nil, editing: true), records: b, today: m.today).key, "entry:\(d)")
        XCTAssertEqual(MorningCheckIn.nightTitle(day.today, today: day.today), "Last night"); XCTAssertTrue(MorningCheckIn.nightTitle(d, today: day.today).hasPrefix("Night to "))
    }
}
