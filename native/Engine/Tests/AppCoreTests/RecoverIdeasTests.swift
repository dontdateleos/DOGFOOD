import XCTest
@testable import AppCore
@testable import Engine
import StoreCore

/* Recover's naps and pictures, on made-up days: a nap gives a little Charge back and never counts
   as the night; last night as one bar; your normal on the gauge and behind the week; See why as
   one bar; the week's short nights. */
final class RecoverIdeasTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    var t: String { Self.day.today }
    func ago(_ k: Int) -> String { Day.shift(t, -k) }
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
    /// A nap of `min` minutes that started at `h` o'clock today (Brisbane).
    func nap(_ h: Double, _ min: Double) -> JSONValue {
        let start = Date(timeIntervalSince1970: (Self.day.midnightMs(t) + h * 3_600_000) / 1000)
        return .object(JSONObject([("start", .string(ISO8601DateFormatter().string(from: start))), ("min", .number(min))]))
    }
    func n(_ endHour: Double, _ min: Double) -> Charge.Nap { Charge.Nap(endMs: endHour * 3_600_000, endHour: endHour, minutes: min) }

    // MARK: P, naps

    func testNapPoints() {
        func pts(_ naps: [Charge.Nap], _ room: Double = 20) -> [Double] { Charge.napPoints(naps, room: room).map(\.pts) }
        XCTAssertEqual(pts([n(14.2, 25)]), [4])                 // a point per six minutes
        XCTAssertEqual(pts([n(14, 45)]), [8]); XCTAssertEqual(pts([n(14, 90)]), [8])      // eight at most
        XCTAssertEqual(pts([n(11, 30), n(15, 60)]), [5, 3])     // eight for the day, not each
        XCTAssertEqual(pts([n(14, 19)]), []); XCTAssertEqual(pts([n(14, 95)]), [])        // 20 to 90 minutes
        XCTAssertEqual(pts([n(18.2, 40)]), []); XCTAssertEqual(pts([n(17.9, 40)]), [7])   // ended before 6 pm
        XCTAssertEqual(pts([n(14, 60)], 3), [3])                // never past a full night's morning
        XCTAssertEqual(pts([n(14, 60)], 0), [0])
        XCTAssertEqual(Charge.napParts([n(14, 60)], room: 0), [])
        XCTAssertEqual(Charge.napParts([n(14, 25)], room: 20).map(\.pts), [-4])
    }

    func testANapAfterAShortNight() {
        let short = bag { k, o in if k == 0 { o["durationHrs"] = .number(5) } }
        var napped = short
        var e = napped.object("entry:\(t)")!; e["appleNaps"] = .array([nap(13.75, 25)]); napped.set("entry:\(t)", .object(e))
        let a = read(short), b = read(napped)
        XCTAssertGreaterThan(b.napRoom, 4, "a five hour night leaves room")
        XCTAssertEqual(b.charge!.charge, a.charge!.charge + 4)
        XCTAssertEqual(b.charge!.parts.filter { $0.label == "nap" }.map(\.pts), [-4])
        // Never the night: the morning, the hours and the debt are as they were.
        XCTAssertEqual(b.sr.shown, a.sr.shown); XCTAssertEqual(b.charge!.start, a.charge!.start)
        XCTAssertEqual(Readiness.sleepDebtNow(b.sr.win), Readiness.sleepDebtNow(a.sr.win))
        XCTAssertEqual(b.records.object("entry:\(t)")?.number("durationHrs"), 5)
        XCTAssertFalse(b.sessionDone)
        // Never above what a full night would have given.
        let full = read(bag { k, o in if k == 0 { o["durationHrs"] = .number(Signal.sleepNeed(nil)) } })
        XCTAssertLessThanOrEqual(b.charge!.charge, JS.round(full.sr.shown))
        // Recover says so, first.
        let s = RecoverScreen(day: Self.day, records: napped, content: Self.content, readings: b)
        XCTAssertEqual(s.rows(.charge).first, RecoverScreen.Row(key: "nap", icon: "moon", title: "Nap", sub: "25 min \u{00B7} 14:10", value: "+4"))
        XCTAssertTrue(s.insight(.charge).hasPrefix("Up 4 since your nap. "), s.insight(.charge))
        XCTAssertNil(RecoverScreen(day: Self.day, records: short, content: Self.content, readings: a).rows(.charge).first { $0.key == "nap" })
        // See why lists it and still adds up.
        let w = ChargeWhy(b)
        XCTAssertEqual(w.rows.last?.label, "Nap \u{00B7} 14:10"); XCTAssertEqual(w.rows.last?.value, "+4")
        XCTAssertTrue(w.tagNote?.contains("never a whole night") ?? false)
        let bar = w.bar!
        XCTAssertEqual(bar.now, JS.round(b.charge!.charge)); XCTAssertEqual(bar.woke, JS.round(b.charge!.start))
        XCTAssertEqual(Array(bar.segs.map(\.kind).prefix(2)), [.left, .gain])
        XCTAssertEqual(bar.segs[1].to - bar.segs[1].from, 4); XCTAssertEqual(bar.segs[1].to, bar.now)
    }

    func testANapAfterAFullNightGivesNothing() {
        var b = bag { k, o in if k == 0 { o["durationHrs"] = .number(8.4) } }
        var e = b.object("entry:\(t)")!; e["appleNaps"] = .array([nap(13, 40)]); b.set("entry:\(t)", .object(e))
        let r = read(b)
        XCTAssertEqual(r.napRoom, 0); XCTAssertEqual(r.charge!.parts.filter { $0.label == "nap" }, [])
        let row = RecoverScreen(day: Self.day, records: b, content: Self.content, readings: r).rows(.charge).first
        XCTAssertEqual(row?.key, "nap"); XCTAssertEqual(row?.value, ""); XCTAssertEqual(row?.sub, "40 min \u{00B7} 13:40 \u{00B7} last night was long enough")
    }

    func testTheWebRulesHaveNoNaps() {
        // Without the app's own rules (the web's answer files) a nap is nothing.
        var b = bag { k, o in if k == 0 { o["durationHrs"] = .number(5) } }
        var e = b.object("entry:\(t)")!; e["appleNaps"] = .array([nap(13, 40)]); b.set("entry:\(t)", .object(e))
        var inp = Readings.inputs(day: Self.day, records: b, content: Self.content)
        XCTAssertTrue(inp.ownRules)
        inp.ownRules = false
        XCTAssertEqual(Naps.on(t, records: b, timeZone: Self.day.timeZone).count, 1)
        let c = Charge.compute(day: t, start: 60, drainFactor: 1, sessions: [], bodyweight: { _ in nil }, entry: Charge.Entry(wakeClock: "06:30"), usualSteps: [],
                               nowMs: Self.day.nowMs, nowHour: 7.5, library: Self.content.library)
        XCTAssertEqual(c.parts, []); XCTAssertEqual(c.charge, 60)
    }

    func testNapsAreReadApartFromTheNight() {
        let h = 3600.0
        // Asleep 22:40 to 06:20 with ten minutes awake, then 25 minutes at 13:45 and an evening doze.
        let spans: [(Double, Double)] = [(-1.33 * h, 2 * h), (2 * h + 600, 6.33 * h), (13.75 * h, 13.75 * h + 1500)]
        let naps = HealthMerge.naps(spans)
        XCTAssertEqual(naps.count, 1); XCTAssertEqual(naps[0].from, 13.75 * h); XCTAssertEqual(naps[0].asleep, 1500)
        XCTAssertEqual(HealthMerge.night(spans).count, 2)
        let gaps = HealthMerge.gaps(HealthMerge.night(spans))
        XCTAssertEqual(gaps.count, 1); XCTAssertEqual(gaps[0].secs, 600); XCTAssertEqual(gaps[0].at, 3.33 * h, accuracy: 0.001)
        XCTAssertEqual(HealthMerge.gaps([(0, 100), (160, 300)]).count, 0)        // under two minutes is not awake
        XCTAssertEqual(HealthMerge.naps([(13 * h, 14 * h)]).count, 1)            // the only sleep there is: still a nap, not the night
        // A doze the evening before is not after the night.
        XCTAssertEqual(HealthMerge.naps([(-5.5 * h, -5 * h), (-1 * h, 6 * h)]).count, 0)
    }

    func testTheMergeKeepsNapsOnTheDay() {
        let d = JSONObject([("date", .string(t)), ("sleepHours", .number(6.1)), ("naps", .array([nap(13.75, 25)])),
                            ("sleepGaps", .array([.object(JSONObject([("at", .number(200)), ("min", .number(12))]))]))])
        let r = HealthMerge.merge(days: [d], records: RecordBag(), day: Self.day)
        let e = r.writes.first { $0.key == "entry:\(t)" }!.value!.object!
        XCTAssertEqual(e.number("durationHrs"), 6.1)                 // the nap is not in the hours
        XCTAssertEqual(e.objects("appleNaps")?.first?.number("min"), 25)
        XCTAssertEqual(e.objects("sleepGaps")?.first?.number("min"), 12)
        // Deleted in Health: gone here at the next read.
        var b = RecordBag(); b.set("entry:\(t)", .object(e))
        let again = HealthMerge.merge(days: [JSONObject([("date", .string(t)), ("sleepHours", .number(6.1))])], records: b, day: Self.day)
        let e2 = again.writes.first { $0.key == "entry:\(t)" }!.value!.object!
        XCTAssertNil(e2["appleNaps"]); XCTAssertNil(e2["sleepGaps"]); XCTAssertEqual(e2.number("durationHrs"), 6.1)
        // A read with no night in it yet leaves them.
        XCTAssertTrue(HealthMerge.merge(days: [JSONObject([("date", .string(t))])], records: b, day: Self.day).writes.isEmpty)
    }

    func testTheScreenshotRecords() {
        // The made-up records behind the pictures give what the pictures are for.
        func with(_ w: [RecordWrite]) -> RecordBag { var b = RecoverFuelTests.records; for x in w { b.set(x.key, x.value) }; return b }
        let night = RecoverScreen(day: Self.day, records: with(RecoverDemo.night(records: RecoverFuelTests.records, day: Self.day)), content: Self.content)
        XCTAssertEqual(night.nightBar?.gaps.count, 2); XCTAssertNotNil(night.nightBar?.usual); XCTAssertEqual(night.nightBar?.note, "Awake 32 min")
        let week = RecoverScreen(day: Self.day, records: with(RecoverDemo.shortWeek(records: RecoverFuelTests.records, day: Self.day)), content: Self.content)
        XCTAssertEqual(week.week(.sleep)?.hollow, [true, true, true, false, false, false, false])   // 7 h 15, 5 h 54 and 7 h against 7 h 45
        let nb = with(RecoverDemo.nap(records: RecoverFuelTests.records, day: Self.day))
        let nap = RecoverScreen(day: Self.day, records: nb, content: Self.content)
        XCTAssertEqual(nap.rows(.charge).first?.key, "nap"); XCTAssertEqual(nap.rows(.charge).first?.sub, "25 min \u{00B7} 14:10")
        XCTAssertEqual(nap.rows(.charge).first?.value, "+4"); XCTAssertEqual(nap.insight(.charge), "Up 4 since your nap. " + (Band.say("charge", nap.charge)?.p ?? ""))
        // At the floor, where no night would have moved the number, a nap gives nothing and says why.
        var floor = RecoverFuelTests.records
        var e = floor.object("entry:\(t)")!; e["durationHrs"] = .number(6); e["appleNaps"] = .array([self.nap(13, 30)]); floor.set("entry:\(t)", .object(e))
        XCTAssertEqual(RecoverScreen(day: Self.day, records: floor, content: Self.content).rows(.charge).first?.sub, "30 min \u{00B7} 13:30 \u{00B7} sleep is not the limit today")
        let why = ChargeWhy(Readings(day: Self.day, records: with(RecoverDemo.napAndRun(records: RecoverFuelTests.records, day: Self.day)), content: Self.content))
        XCTAssertTrue(why.bar!.segs.contains { $0.kind == .drain }); XCTAssertTrue(why.rows.contains { $0.label.hasPrefix("Run") })
    }

    // MARK: A, last night as one bar

    func testLastNightAsOneBar() {
        var b = bag { k, o in if k == 0 {
            o["bedClock"] = .string("22:55"); o["wakeClock"] = .string("06:27"); o["durationHrs"] = .number(7.33); o["awakeMin"] = .number(12)
            o["sleepGaps"] = .array([.object(JSONObject([("at", .number(200)), ("min", .number(12))]))]) } }
        var s = RecoverScreen(day: Self.day, records: b, content: Self.content)
        let n = s.nightBar!
        XCTAssertEqual(n.asleep, "22:55"); XCTAssertEqual(n.woke, "06:27"); XCTAssertEqual(n.note, "Awake 12 min")
        XCTAssertEqual(n.usual, "Usual \(s.timing!.bed) to \(s.timing!.wake)")
        // The axis runs from the earlier of bed and usual bed to the later of wake and usual wake.
        XCTAssertEqual(min(n.from, n.usualBed!), 0); XCTAssertEqual(max(n.to, n.usualWake!), 1)
        XCTAssertEqual(n.gaps.count, 1)
        let span = (n.to - n.from) / 452          // 22:55 to 06:27 is 452 minutes
        XCTAssertEqual(n.gaps[0].from, n.from + 200 * span, accuracy: 1e-9); XCTAssertEqual(n.gaps[0].to - n.gaps[0].from, 12 * span, accuracy: 1e-9)
        XCTAssertTrue(n.spoken.contains("Asleep 22:55, woke 06:27. Awake 12 min."))
        // No gaps from Health: one solid bar. A guess, or no wake time: no bar.
        var e = b.object("entry:\(t)")!; e["sleepGaps"] = nil; e["awakeMin"] = nil; b.set("entry:\(t)", .object(e))
        s = RecoverScreen(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(s.nightBar?.gaps, []); XCTAssertNil(s.nightBar?.note)
        e["wakeClock"] = nil; b.set("entry:\(t)", .object(e))
        XCTAssertNil(RecoverScreen(day: Self.day, records: b, content: Self.content).nightBar)
    }

    // MARK: B and C, your normal

    func testYourNormalOnTheGaugeAndTheWeek() {
        let r = read(bag())
        let s = RecoverScreen(day: Self.day, records: r.records, content: Self.content, readings: r)
        let nm = r.normal!, range = r.normalRange!
        XCTAssertEqual(s.gauge?.normalTick, Int(nm / 2))
        XCTAssertLessThanOrEqual(range.lo, nm); XCTAssertGreaterThanOrEqual(range.hi, nm)
        let w = s.week(.charge)!
        XCTAssertEqual(w.bandLo, range.lo); XCTAssertEqual(w.bandHi, range.hi)
        XCTAssertEqual(w.note, "Your normal \(JS.str(range.lo)) to \(JS.str(range.hi))")
        XCTAssertTrue(w.spoken.hasPrefix("Charge this week. "))
        // Too few mornings to say: no tall tick, no band.
        var few = RecordBag()
        for k in 0..<4 { few.set("entry:\(ago(k))", r.records["entry:\(ago(k))"]!) }
        let f = RecoverScreen(day: Self.day, records: few, content: Self.content)
        XCTAssertNil(f.week(.charge)?.bandLo); XCTAssertNil(f.gauge?.normalTick)
    }

    // MARK: E, long enough or short

    func testShortNightsAreOutlined() {
        let b = bag { k, o in if k == 1 { o["durationHrs"] = .number(5.9) }; if k == 0 { o["durationHrs"] = .number(8.2) } }
        let s = RecoverScreen(day: Self.day, records: b, content: Self.content)
        let w = s.week(.sleep)!, i = w.today!
        XCTAssertFalse(w.hollow[i]); XCTAssertTrue(w.hollow[i - 1])
        XCTAssertEqual(w.hollow.count, 7); XCTAssertFalse(w.hollow.last! && w.values.last! == 0)
        let logged = w.values.compactMap { $0 }.filter { $0 > 0 }.count, short = w.hollow.filter { $0 }.count
        XCTAssertEqual(w.note, "\(logged - short) of \(logged) long enough")
        XCTAssertEqual(s.recap(.sleep)?.rows.first?.value, "\(short) of \(logged)")      // the same count as the row under it
        XCTAssertTrue(w.spoken.contains(", short"))
    }

    // MARK: D, See why as one bar

    func testSeeWhyAsOneBar() {
        func part(_ l: String, _ p: Double) -> Charge.Part { Charge.Part(label: l, pts: p) }
        let ch = Charge.Result(charge: 52, start: 72, spent: 20, parts: [part("lift", 13), part("low fuel", 4), part("day", 3)], drainFactor: 1)
        let b = ChargeWhy.bar(ch, labels: ["Lift \u{00B7} 07:10", "Low fuel", "Busy day"])
        XCTAssertEqual(b.now, 52); XCTAssertEqual(b.woke, 72)
        XCTAssertEqual(b.segs.map(\.from), [0, 52, 65, 69]); XCTAssertEqual(b.segs.map(\.to), [52, 65, 69, 72])
        XCTAssertEqual(b.segs.last?.to, b.woke)                      // the parts end where you woke
        XCTAssertEqual(b.spoken, "Charge 52 of 100. Woke with 72. Lift \u{00B7} 07:10 took 13, Low fuel took 4, Busy day took 3.")
        // A nap as well: ink, the nap, then the drains; ink and nap are what is left.
        let n = ChargeWhy.bar(Charge.Result(charge: 63, start: 72, spent: 9, parts: [part("lift", 13), part("nap", -4)], drainFactor: 1), labels: ["Lift", "Nap"])
        XCTAssertEqual(n.segs.map(\.kind), [.left, .gain, .drain])
        XCTAssertEqual(n.segs.map(\.to), [59, 63, 76])
        // More spent than there was: the bar stops at what you woke with, the drains share it.
        let o = ChargeWhy.bar(Charge.Result(charge: 0, start: 20, spent: 30, parts: [part("lift", 20), part("run", 10)], drainFactor: 1), labels: ["Lift", "Run"])
        XCTAssertEqual(o.segs.map(\.to), [0, 20, 30])
        // The morning: one ink bar to what you woke with.
        let m = ChargeWhy.bar(Charge.Result(charge: 72, start: 72, spent: 0, parts: [], drainFactor: 1), labels: [])
        XCTAssertEqual(m.segs.count, 1); XCTAssertEqual(m.segs[0].to, 72)
    }
}
