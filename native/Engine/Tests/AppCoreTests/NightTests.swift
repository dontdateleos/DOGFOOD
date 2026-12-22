import XCTest
@testable import AppCore
import Engine
import StoreCore

/* A night that arrives in pieces, a guess, a typed night and a nap (made-up nights). */
final class NightTests: XCTestCase {
    let d = RecoverFuelTests.day
    var key: String { "entry:\(d.today)" }
    func read(_ bag: RecordBag, _ json: String) -> RecordBag {
        var b = bag
        let o = try! JSONParser.parse("{\"date\":\"\(d.today)\",\(json)}").object!
        for w in HealthMerge.merge(days: [o], records: b, day: d).writes { b.set(w.key, w.value) }
        return b
    }
    let part = #""sleepHours":2.48,"wakeAt":"2026-06-16T16:00:00Z","bedStart":"2026-06-16T13:00:00Z","sleepingHR":61,"steps":40,"sleepSource":"Watch""#
    let full = #""sleepHours":7.82,"wakeAt":"2026-06-16T20:40:00Z","bedStart":"2026-06-16T12:40:00Z","sleepingHR":50,"steps":14000,"sleepSource":"Watch""#

    func testTheRestOfTheNight() {
        let e = read(read(RecordBag(), part), full).object(key)!
        XCTAssertEqual(e.number("durationHrs"), 7.82); XCTAssertEqual(e.string("wakeClock"), "06:40"); XCTAssertEqual(e.string("bedClock"), "22:40")
        XCTAssertEqual(e.number("restingHR"), 50); XCTAssertEqual(e.number("steps"), 14000)
        // The same again writes nothing.
        let b = read(read(RecordBag(), part), full), o = try! JSONParser.parse("{\"date\":\"\(d.today)\",\(full)}").object!
        XCTAssertTrue(HealthMerge.merge(days: [o], records: b, day: d).writes.isEmpty)
    }
    func testWhatYouTypedStays() {
        var b = read(RecordBag(), part)
        b.set(key, MorningCheckIn.set([("durationHrs", "6"), ("wakeClock", "05:30"), ("sleepEst", nil)], records: b, today: d.today).value)
        let e = read(b, full).object(key)!
        XCTAssertEqual(e.number("durationHrs"), 6); XCTAssertEqual(e.string("wakeClock"), "05:30")
        XCTAssertEqual(e.number("restingHR"), 50, "not typed, so Health's newer one")
        // Typed first, before Health had anything.
        var t = RecordBag(); t.set(key, .object(JSONObject([("durationHrs", .number(6.5)), ("restingHR", .number(48))])))
        XCTAssertEqual(read(t, full).object(key)?.number("durationHrs"), 6.5); XCTAssertEqual(read(t, full).object(key)?.number("restingHR"), 48)
    }
    func testAGuessGivesWay() {
        var b = RecordBag(); b.set(key, .object(JSONObject([("durationHrs", .number(8)), ("sleepEst", .number(1)), ("wakeClock", .string("06:30"))])))
        let e = read(b, full).object(key)!
        XCTAssertEqual(e.number("durationHrs"), 7.82); XCTAssertNil(e["sleepEst"]); XCTAssertEqual(e.string("wakeClock"), "06:40")
        XCTAssertEqual(read(b, #""steps":10"#).object(key)?.number("sleepEst"), 1, "no night yet: still a guess")
    }
    /// Nights cut short before this was fixed: put right where the hours were clearly a watch's.
    func testOldNights() {
        func old(_ h: Double, _ src: String?) -> Double? {
            var b = RecordBag(); b.set(key, .object(JSONObject([("durationHrs", .number(h)), ("sleepSource", src.map { .string($0) } ?? .null)])))
            return read(b, full).object(key)?.number("durationHrs")
        }
        XCTAssertEqual(old(2.48, "Watch"), 7.82); XCTAssertEqual(old(6.5, "Watch"), 6.5); XCTAssertEqual(old(2.48, nil), 2.48); XCTAssertEqual(old(6.0 + 40.0 / 60, "Watch"), 6.0 + 40.0 / 60)
    }
    func testFlyingWestIsOneRun() {
        let run = #""runs":[{"start":"2026-06-16T22:00:00Z","durationMin":31,"source":"Watch","distanceKm":5}]"#
        let b = read(RecordBag(), run)
        let there = AppDay(today: "2026-06-17", nowMs: d.nowMs + 86_400_000 * 0.5, timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let o = try! JSONParser.parse("{\"date\":\"2026-06-16\",\(run)}").object!
        XCTAssertTrue(HealthMerge.merge(days: [o], records: b, day: there).writes.filter { $0.key.hasPrefix("training:") }.isEmpty)
    }
    func testNaps() {
        func n(_ s: [(Double, Double)]) -> [[Double]] { HealthMerge.night(s.map { ($0.0 * 3600, $0.1 * 3600) }).map { [$0.0 / 3600, $0.1 / 3600] } }
        XCTAssertEqual(n([(-1, 3), (3.5, 6.5), (13, 13.7)]), [[-1, 3], [3.5, 6.5]])               // an afternoon nap
        XCTAssertEqual(n([(-5.5, -4.5), (-1, 6)]), [[-1, 6]])                                      // an early evening one
        XCTAssertEqual(n([(-1, 2), (4, 7.5)]), [[-1, 2], [4, 7.5]])                                // two hours awake in the night
        XCTAssertEqual(n([(8.5, 13.9)]), [[8.5, 13.9]])                                            // a night shift
        XCTAssertTrue(n([]).isEmpty)
    }
    func testCheckInTimes() {
        XCTAssertEqual(MorningCheckIn.hours(bed: 22 * 60 + 45, wake: 6 * 60 + 30), 7.75); XCTAssertEqual(MorningCheckIn.hours(bed: 60, wake: 480), 7)
        XCTAssertNil(MorningCheckIn.hours(bed: 400, wake: 400)); XCTAssertNil(MorningCheckIn.hours(bed: 400, wake: 380))
        let fresh = MorningCheckIn(day: d, records: RecordBag(), content: RecoverFuelTests.content)
        XCTAssertEqual(fresh.times.bed, 1350); XCTAssertEqual(fresh.times.wake, 390)
        func f(_ m: MorningCheckIn, _ changed: Bool, _ editing: Bool, _ rhr: String? = nil) -> [String] {
            m.night(bed: 1350, wake: 390, changed: changed, rhr: rhr, editing: editing).map { $0.0 + "=" + ($0.1 ?? "nil") }
        }
        XCTAssertEqual(f(fresh, false, false), ["durationHrs=8", "sleepEst=1", "wakeClock=06:30"])
        XCTAssertEqual(f(fresh, true, false, "52"), ["durationHrs=8", "sleepEst=nil", "bedClock=22:30", "wakeClock=06:30", "restingHR=52"])
        XCTAssertEqual(f(fresh, false, true), []); XCTAssertEqual(f(fresh, false, true, "500"), [])
        var b = RecordBag(); b.set(key, .object(JSONObject([("durationHrs", .number(7)), ("wakeClock", .string("07:10")), ("bedClock", .string("23:20"))])))
        let e = MorningCheckIn(day: d, records: b, content: RecoverFuelTests.content, editNight: true)
        XCTAssertEqual(e.times.bed, 1400); XCTAssertEqual(e.times.wake, 430)
    }
    /// Tonight's bedtime on Recover is the evening reminder's.
    func testOneBedtime() {
        var b = RecoverFuelTests.records
        for i in 0...40 {
            let x = Day.shift(d.today, -i), we = Day.weekdayMon0(x) >= 5
            b.set("entry:\(x)", .object(JSONObject([("date", .string(x)), ("durationHrs", .number(7.5 + Double(i % 3) * 0.2)), ("restingHR", .number(52)),
                ("wakeClock", .string(we ? "08:30" : "06:30")), ("bedClock", .string(we ? "00:20" : "22:20"))])))
        }
        b.set("weekplan:\(Day.shift(d.today, 1)):am", .object(JSONObject([("type", .string("strength"))])))
        let s = RecoverScreen(day: d, records: b, content: RecoverFuelTests.content)
        let a = BedtimeAdvice(day: d, records: s.records, sr: s.readings.sr)
        XCTAssertNotNil(a); XCTAssertEqual(s.plan.bed, a?.bed); XCTAssertEqual(s.plan.wake, "06:30")
    }
    /// Without a watch: when you fell asleep comes from the wake time and the hours.
    func testTimingWithoutAWatch() {
        var b = RecordBag()
        for i in 0..<8 { b.set("entry:\(Day.shift(d.today, -i))", .object(JSONObject([("durationHrs", .number(7.5)), ("wakeClock", .string("06:30"))]))) }
        XCTAssertEqual(RecoverScreen.timing(b, day: d)?.bed, "23:00")
        XCTAssertEqual(RecoverScreen.timedNights(b, d), 8)
    }
    func testBeforeLastNightIsIn() {
        var b = RecoverFuelTests.records; b.set(key, nil)
        let s = RecoverScreen(day: d, records: b, content: RecoverFuelTests.content)
        XCTAssertNotNil(s.charge); XCTAssertEqual(s.hero(.charge).button, "Check in"); XCTAssertTrue(s.insight(.charge).hasPrefix("Before last night"))
    }
}
