import XCTest
@testable import AppCore
@testable import Engine
import StoreCore

/* A normal that follows the cycle, on made-up cycles: the start dates, the usual length, the two
   halves, and what the switch does to the morning's baseline. Off, nothing changes. */
final class CycleNormalTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    var t: String { Self.day.today }
    func ago(_ k: Int) -> String { Day.shift(t, -k) }
    /// Periods of five days, `len` days apart, the latest starting `last` days ago.
    func flow(_ len: Int = 28, last: Int = 20, cycles: Int = 5) -> [String] {
        (0...cycles).flatMap { c in (0..<5).map { ago(last + c * len - $0) } }
    }
    func starts(_ len: Int = 28, last: Int = 20, cycles: Int = 5) -> [String] { Cycle.starts(flowDays: flow(len, last: last, cycles: cycles)) }
    /// Sixty ordinary nights; in the second half of each 28 day cycle the heart rate is 4 up,
    /// the skin 0.35 warmer and breathing 1.2 quicker. `fever` adds a real one to the last three nights.
    func bag(shift: Bool = true, fever: Bool = false, last: Int = 20) -> RecordBag {
        let m = Cycle.model(starts(last: last))!
        var b = RecordBag()
        for k in 0..<60 {
            let second = shift && Cycle.phase(ago(k), m) == 2, ill = fever && k < 3
            // The last three mornings sit in the middle of the usual spread.
            let j = k < 3 ? 2.0 : Double(k * 7 % 5), w = k < 3 ? 2.0 : Double(k * 3 % 5)
            b.set("entry:\(ago(k))", .object(JSONObject([("date", .string(ago(k))), ("durationHrs", .number(7.5 + Double(k % 5) * 0.2)), ("wakeClock", .string("06:3\(k % 6)")), ("bedClock", .string("22:3\(k % 7)")),
                ("restingHR", .number(52 + j - 2 + (second ? 4 : 0) + (ill ? 9 : 0))), ("respiratoryRate", .number(14 + w * 0.1 + (second ? 1.2 : 0) + (ill ? 3 : 0))),
                ("temperatureDeviation", .number(w * 0.04 - 0.08 + (second ? 0.35 : 0) + (ill ? 1.1 : 0))), ("steps", .number(8000 + Double(k * 13 % 7) * 300)), ("sleepSource", .string("Watch"))])))
        }
        return b
    }
    func on(_ b: RecordBag, _ starts: [String]) -> RecordBag {
        var b = b
        b.set(CycleNormal.key, .object(JSONObject([("on", .bool(true)), ("starts", .array(starts.map { .string($0) }))])))
        return b
    }
    func read(_ b: RecordBag) -> Readings { Readings(day: Self.day, records: b, content: Self.content) }

    func testStartsFromTheDaysWithFlow() {
        let s = starts()
        XCTAssertEqual(s, (0...5).reversed().map { ago(20 + $0 * 28) })
        // A day of spotting mid-cycle is not a start; a day inside a period is not either.
        XCTAssertEqual(Cycle.starts(flowDays: flow() + [ago(20 + 28 - 12), ago(18)]), s)
        XCTAssertEqual(Cycle.starts(flowDays: ["2026-01-03", "2026-01-01", "2026-01-02", "junk", "2026-01-01"]), ["2026-01-01"])
        XCTAssertEqual(Cycle.starts(flowDays: []), [])
    }

    func testTheUsualLength() {
        XCTAssertEqual(Cycle.model(starts())?.length, 28); XCTAssertEqual(Cycle.model(starts())?.cycles, 5)
        // Two full cycles are enough to begin; one is not.
        XCTAssertEqual(Cycle.model(starts(cycles: 2))?.cycles, 2)
        XCTAssertNil(Cycle.model(starts(cycles: 1))); XCTAssertNil(Cycle.model([])); XCTAssertNil(Cycle.model([ago(3)]))
        // The median of the last six: 26, 27, 28, 29, 30, 31 of seven (the oldest, 40, is left out).
        var s = [ago(0)]
        for len in [26, 27, 28, 29, 30, 31, 40] { s.append(Day.shift(s.last!, -len)) }
        XCTAssertEqual(Cycle.model(s)?.length, 29); XCTAssertEqual(Cycle.model(s)?.cycles, 6)       // 28.5, to the day
        // A period that was not logged (a gap of 84 days) is not a cycle of 84.
        let gap = [ago(200), ago(172), ago(88), ago(60), ago(32), ago(4)]
        XCTAssertEqual(Cycle.model(gap)?.length, 28); XCTAssertEqual(Cycle.model(gap)?.cycles, 4)
    }

    func testTheTwoHalves() {
        let m = Cycle.model(starts(last: 20))!          // the latest period began 20 days ago
        let s0 = m.starts.last!
        XCTAssertEqual(Cycle.phase(s0, m), 1); XCTAssertEqual(Cycle.phase(Day.shift(s0, 13), m), 1)
        XCTAssertEqual(Cycle.phase(Day.shift(s0, 14), m), 2)        // 28 less 14
        XCTAssertEqual(Cycle.phase(t, m), 2)
        XCTAssertEqual(Cycle.phase(Day.shift(s0, 34), m), 2); XCTAssertNil(Cycle.phase(Day.shift(s0, 35), m))   // a week overdue: not known
        XCTAssertNil(Cycle.phase(Day.shift(m.starts[0], -1), m))    // before the first start on record
        // A finished cycle splits on its own length: 33 days puts the split at day 19.
        let own = Cycle.Model(starts: [ago(100), ago(67), ago(39)], length: 28, cycles: 2)
        XCTAssertEqual(Cycle.phase(ago(100 - 18), own), 1); XCTAssertEqual(Cycle.phase(ago(100 - 19), own), 2)
        // A long cycle (35 days): the first half is 21 days.
        let long = Cycle.model(starts(35, last: 10))!
        XCTAssertEqual(Cycle.phase(Day.shift(long.starts.last!, 20), long), 1); XCTAssertEqual(Cycle.phase(Day.shift(long.starts.last!, 21), long), 2)
    }

    func testEachHalfAgainstItself() {
        let s = starts()
        let flat = read(bag(shift: false)), off = read(bag()), followed = read(on(bag(), s))
        // Today is in the second half. Off, the warmer half reads as strain against one flat baseline.
        XCTAssertEqual(Cycle.phase(t, Cycle.model(s)!), 2)
        func z(_ r: Readings, _ k: String) -> Double { r.sr.win.channels[k]?.zAcute ?? 0 }
        for k in ["rhr", "temp", "resp"] {
            // (Breathing's shift sits inside the band the app allows it anyway.)
            if k != "resp" { XCTAssertLessThan(z(off, k), z(flat, k) - 0.1, k) }
            // On, the morning is compared with the same half: as if the cycle were not there.
            XCTAssertEqual(z(followed, k), z(flat, k), accuracy: 0.05, k)
        }
        XCTAssertFalse(followed.sr.illness.firing)
        XCTAssertEqual(followed.sr.parts["illnessCh"] ?? 0, flat.sr.parts["illnessCh"] ?? 0, accuracy: 0.05)
        XCTAssertLessThan(off.sr.parts["illnessCh"] ?? 0, (followed.sr.parts["illnessCh"] ?? 0) - 0.1)
        XCTAssertGreaterThanOrEqual(followed.sr.shown, off.sr.shown)
        XCTAssertEqual(followed.sr.shown, flat.sr.shown, accuracy: 2)
        // What is stored is not touched: the window lines the halves up, the records keep the readings.
        XCTAssertEqual(followed.records.object("entry:\(t)")?.number("restingHR"), off.records.object("entry:\(t)")?.number("restingHR"))
        // A real fever on top of the second half is still strain.
        let ill = read(on(bag(fever: true), s))
        XCTAssertTrue(ill.sr.illness.firing); XCTAssertLessThan(ill.sr.shown, followed.sr.shown - 10)
    }

    func testOffOrStillLearningChangesNothing() {
        let b = bag(), base = read(b).sr.shown
        // The dates are there but the switch is off.
        var offRec = b
        offRec.set(CycleNormal.key, .object(JSONObject([("on", .bool(false)), ("starts", .array(starts().map { .string($0) }))])))
        XCTAssertEqual(Readings.inputs(day: Self.day, records: offRec, content: Self.content).cycleStarts, [])
        XCTAssertEqual(read(offRec).sr.shown, base)
        // One full cycle only: still learning, the usual baseline.
        let few = on(b, starts(cycles: 1))
        XCTAssertEqual(read(few).sr.shown, base)
        XCTAssertEqual(CycleNormal.status(few, today: t), "Still learning your cycle. It takes two full cycles.")
        // No period for a long while: the phase is not known, so nothing is changed.
        let stale = on(b, starts(last: 90))
        XCTAssertEqual(read(stale).sr.shown, base)
        XCTAssertTrue(CycleNormal.status(stale, today: t)!.hasPrefix("No period logged for a while"))
        // The web's rules never follow a cycle.
        var inp = Readings.inputs(day: Self.day, records: on(b, starts()), content: Self.content)
        XCTAssertEqual(inp.cycleStarts.count, 6)
        inp.ownRules = false
        var plain = Readings.inputs(day: Self.day, records: b, content: Self.content); plain.ownRules = false
        XCTAssertEqual(Readiness.compute(asOf: t, inp).shown, Readiness.compute(asOf: t, plain).shown)
    }

    func testTheSwitchAndWhatIsKept() {
        var r = RecordBag()
        XCTAssertFalse(CycleNormal.isOn(r)); XCTAssertNil(CycleNormal.status(r, today: t))
        XCTAssertEqual(CycleNormal.rowSub(r), "One normal \u{00B7} can follow your cycle")
        XCTAssertNil(CycleNormal.merged(flowDays: flow(), records: r, today: t), "off: nothing is kept")
        let w = CycleNormal.set(on: true, records: r); r.set(w.key, w.value)
        XCTAssertEqual(w.key, "settings:cycleNormal"); XCTAssertTrue(CycleNormal.isOn(r))
        XCTAssertTrue(CycleNormal.status(r, today: t)!.hasPrefix("No cycle days in Apple Health yet"))
        // A read: only the first day of each period is kept, never the days themselves.
        let m = CycleNormal.merged(flowDays: flow() + [Day.shift(t, 3)], records: r, today: t)!; r.set(m.key, m.value)
        XCTAssertEqual(CycleNormal.starts(r), starts())
        XCTAssertEqual(r.object(CycleNormal.key)!.keys.sorted(), ["on", "read", "starts"])
        XCTAssertEqual(CycleNormal.status(r, today: t), "About 28 days, from 5 cycles. Today is in the second half.")
        XCTAssertEqual(CycleNormal.rowSub(r), "Follows your cycle")
        XCTAssertNil(CycleNormal.merged(flowDays: flow(), records: r, today: t), "the same again writes nothing")
        XCTAssertNil(CycleNormal.merged(flowDays: [], records: r, today: t), "an empty read keeps what there is")
        // A later read that reaches less far back keeps the older starts.
        let later = CycleNormal.merged(flowDays: flow(cycles: 1) + [ago(1)], records: r, today: t)!; r.set(later.key, later.value)
        XCTAssertEqual(CycleNormal.starts(r), starts() + [ago(1)])
        // Off: the dates go.
        let off = CycleNormal.set(on: false, records: r); r.set(off.key, off.value)
        XCTAssertEqual(CycleNormal.starts(r), []); XCTAssertNil(r.object(CycleNormal.key)?["starts"])
        // It goes nowhere but the phone's own backup: not in what a coach key can read, nor in diagnostics.
        XCTAssertFalse(CoachSync.touchesExport([CycleNormal.key]))
        let diag = SettingsScreen(records: on(bag(), starts())).diagnostics(version: "1", day: Self.day)
        XCTAssertFalse(diag.contains("cycle")); XCTAssertFalse(starts().contains { diag.contains($0) })
        XCTAssertTrue(SettingsScreen(records: r).rows("devices").contains { $0.id == "cycle" && $0.title == "Your normal" })
        XCTAssertTrue(CycleNormal.privacy.contains("Nothing leaves the phone"))
    }

    func testThePicture() {
        let c = CycleNormal.chart(on(bag(), starts()), today: t)!
        XCTAssertEqual(c.dots.count, 28)
        XCTAssertTrue(c.dots.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        // The band steps: the second half sits higher than the first.
        let hi = c.bands.map(\.lo).max()!, lo = c.bands.map(\.lo).min()!
        XCTAssertGreaterThan(hi, lo); XCTAssertGreaterThanOrEqual(c.bands.count, 2)
        XCTAssertEqual(c.bands.first?.from, 0); XCTAssertEqual(c.bands.last?.to, 1)
        XCTAssertTrue(c.spoken.contains("first half")); 
        XCTAssertNil(CycleNormal.chart(bag(), today: t)); XCTAssertNil(CycleNormal.chart(on(bag(), starts(cycles: 1)), today: t))
        // The screenshot's made-up cycles on the sample: on, learned, and a band that steps.
        var demo = RecoverFuelTests.records
        for w in RecoverDemo.cycle(records: demo, day: Self.day) { demo.set(w.key, w.value) }
        XCTAssertTrue(CycleNormal.learned(demo)); XCTAssertEqual(CycleNormal.status(demo, today: t), "About 28 days, from 5 cycles. Today is in the second half.")
        XCTAssertGreaterThanOrEqual(CycleNormal.chart(demo, today: t)?.bands.count ?? 0, 2)
    }
}
