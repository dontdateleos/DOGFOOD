import XCTest
import Foundation
@testable import AppCore
@testable import Engine
import StoreCore

/* Settings › Sections: Fuel and Recover switched off, on the sample and made-up variants of it.
   On (or never set) must give exactly what it gave before; off must go quiet at each gate. */
final class SectionsTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let day = TrainTests.day
    static let base = RecoverFuelTests.records
    static func bag(_ w: [RecordWrite], _ from: RecordBag = base) -> RecordBag { var b = from; for x in w { b.set(x.key, x.value) }; return b }
    static let noRecover = bag(Sections.setRecover(false)), noFuel = bag(Sections.setFuel(false))
    static let bothOn = bag(Sections.setRecover(true) + Sections.setFuel(true))
    func at(_ h: Double) -> AppDay { AppDay(today: Self.day.today, nowMs: Self.day.nowMs + (h - Self.day.hour) * 3_600_000, timeZone: Self.day.timeZone) }
    func obj(_ s: String) -> JSONObject { try! JSONParser.parse(s).object! }

    func testSwitchesAndTabs() {
        let r = RecordBag()
        XCTAssertTrue(Sections.fuelOn(r)); XCTAssertTrue(Sections.recoverOn(r))
        XCTAssertEqual(Sections.tabs(r), ["train", "fuel", "recover", "build", "track"])
        XCTAssertEqual(Sections.tabs(Self.noFuel), ["train", "recover", "build", "track"])
        XCTAssertEqual(Sections.tabs(Self.noRecover), ["train", "fuel", "build", "track"])
        let neither = Self.bag(Sections.setFuel(false), Self.noRecover)
        XCTAssertEqual(Sections.tabs(neither), ["train", "build", "track"])
        XCTAssertEqual(Sections.tabs(Self.bothOn), Sections.allTabs)
        // A link to a tab that is off opens Train; Train, Plan and Progress are always there.
        XCTAssertEqual(Sections.landing("recover", Self.noRecover), "train")
        XCTAssertEqual(Sections.landing("fuel", Self.noRecover), "fuel")
        XCTAssertEqual(Sections.landing("fuel", neither), "train")
        for t in ["train", "build", "track"] { XCTAssertEqual(Sections.landing(t, neither), t) }
        // The stored word: "off" is off, anything else is on.
        XCTAssertEqual(Self.noFuel.string(Sections.fuelKey), "off"); XCTAssertEqual(Self.bothOn.string(Sections.recoverKey), "on")
        XCTAssertEqual(Sections.toast(fuel: false), "Fuel off"); XCTAssertEqual(Sections.toast(recover: true), "Recover on")
        // Sample data never carries the switches, and Clear leaves them.
        XCTAssertFalse(SampleKeys.cleared(Sections.fuelKey)); XCTAssertFalse(SampleKeys.cleared(Sections.recoverKey))
    }

    func testSettingsRows() {
        let on = Sections.mainRows(RecordBag())
        XCTAssertEqual(on.map(\.id), ["bodymetrics", "devices", "display", "sections", "notifications", "backup", "coach", "about"])
        XCTAssertEqual(on[3].title, "Sections"); XCTAssertEqual(on[3].sub, "Fuel \u{00B7} Recover")
        XCTAssertEqual(on.filter { $0.id != "sections" }, SettingsScreen.main)
        let off = Sections.mainRows(Self.noRecover)
        XCTAssertEqual(off[3].sub, "Recover off")
        XCTAssertEqual(off[4].sub, "Session reminders \u{00B7} Sunday recap")
        XCTAssertEqual(Sections.sub(Self.noFuel), "Fuel off")
        XCTAssertEqual(Sections.sub(Self.bag(Sections.setFuel(false), Self.noRecover)), "Fuel and Recover off")
        XCTAssertEqual(Sections.momentsLabel(RecordBag()), "Sleep in the morning, Fuel at night \u{2014} full screen")
        XCTAssertEqual(Sections.momentsLabel(Self.noFuel), "Sleep in the morning, full screen")
        XCTAssertEqual(Sections.momentsLabel(Self.noRecover), "Fuel at night, full screen")
        XCTAssertNil(Sections.momentsLabel(Self.bag(Sections.setFuel(false), Self.noRecover)))
        for s in [Sections.fuelNote, Sections.recoverNote, Sections.keepNote] { XCTAssertFalse(s.contains("!")); XCTAssertFalse(s.contains("\u{2014}")) }
    }

    // MARK: Recover off

    func testNoChargeWithoutRecover() {
        let on = Readings(day: Self.day, records: Self.base, content: Self.content)
        XCTAssertTrue(on.sr.available); XCTAssertNotNil(on.charge)
        // Set to on is the same as never set.
        let set = Readings(day: Self.day, records: Self.bothOn, content: Self.content)
        XCTAssertEqual(set.sr.shown, on.sr.shown); XCTAssertEqual(set.charge?.charge, on.charge?.charge); XCTAssertEqual(set.sr.percentile, on.sr.percentile)
        // Off: not available, as with nothing logged.
        let off = Readings(day: Self.day, records: Self.noRecover, content: Self.content)
        let empty = Readings(day: Self.day, records: RecordBag(), content: Self.content)
        XCTAssertFalse(off.sr.available); XCTAssertFalse(empty.sr.available)
        XCTAssertNil(off.charge); XCTAssertNil(off.chargeWokeWrite); XCTAssertNil(off.sr.gateReason); XCTAssertNil(off.sr.percentile)
        XCTAssertTrue(off.early); XCTAssertFalse(off.sessionDone); XCTAssertFalse(off.shortOnSleep); XCTAssertNil(off.normal)
        XCTAssertNil(off.chargeOn(Self.day.today)); XCTAssertNil(off.chargeOn(Day.shift(Self.day.today, -3)))
        XCTAssertTrue(off.sr.shownSeries.isEmpty)
        // The inputs are still read (Health history stays), only nothing is worked out from them.
        XCTAssertEqual(off.inputs.entries.count, on.inputs.entries.count)
        // A clock tick reusing these readings stays off.
        let tick = Readings(day: at(Self.day.hour + 0.1), records: Self.noRecover, content: Self.content, reusing: off)
        XCTAssertFalse(tick.sr.available); XCTAssertNil(tick.charge)
        // No bedtime note, no Low Charge note, and the bedtime reminder reads as off.
        XCTAssertNil(BedtimeAdvice(day: Self.day, records: Self.noRecover, sr: off.sr))
        XCTAssertFalse(LowChargeMorning.isOn(Self.noRecover)); XCTAssertTrue(LowChargeMorning.isOn(Self.bothOn))
        let bed: [RecordWrite] = [(ReminderTimes.bedtimeKey, .object(obj(#"{"on":true,"at":1}"#)))]
        XCTAssertTrue(ReminderTimes.bedtimeOn(Self.bag(bed))); XCTAssertFalse(ReminderTimes.bedtimeOn(Self.bag(bed, Self.noRecover)))
        XCTAssertNil(LowChargeMorning.note(RecoverScreen(day: Self.day, records: Self.noRecover, content: Self.content), records: Self.noRecover, day: Self.day, lastSent: nil))
        // Nothing moves the weights or the day options.
        XCTAssertNil(TrainMore.chargeAdjust("lift", charge: off.charge?.charge, learned: off.sr.learned))
        XCTAssertEqual(ContourRules.amp(charge: off.charge?.charge), ContourRules.amp(charge: nil))
    }

    func today(_ r: RecordBag) -> Today {
        let rd = Readings(day: Self.day, records: r, content: Self.content)
        var t = Today(day: Self.day, records: r, content: Self.content)
        t.readiness = rd.sr; t.charge = rd.sr.available ? rd.charge?.charge : nil
        return t
    }

    func testTrainIsQuietWithoutRecover() {
        // The sample's morning is a deep low: on, the stack acts on Charge.
        let clear: [RecordWrite] = ["autoAdjust:2026-06-17", "logging:2026-06-17", "todayAdjustment:2026-06-17"].map { ($0, nil) }
        let on = TrainMore.stackAndAuto(today(Self.bag(clear)))
        XCTAssertFalse(on.writes.isEmpty, "the fixture's low morning changes the session")
        let off = TrainMore.stackAndAuto(today(Self.bag(clear, Self.noRecover)))
        func words(_ c: [TrainMore.Card]) -> String { c.map { $0.title + " " + $0.signals.joined(separator: " ") }.joined(separator: " ") }
        for w in ["Charge", "charge", "leep", "Resting HR", "devices disagreed"] { XCTAssertFalse(words(off.cards).contains(w), w) }
        XCTAssertFalse(off.cards.contains { $0.type.hasPrefix("prescription_") || $0.title == "Take it easier: do fewer sets" || $0.title == "Good day to push a little harder" })
        XCTAssertFalse(off.writes.contains { $0.key.hasPrefix("weekplan:") }, "no session is changed")
        XCTAssertFalse(off.fresh.contains { $0.rule == "charge" || $0.rule == "readiness" })
        XCTAssertNil(TrainMore.prescription(today(Self.noRecover), sr: today(Self.noRecover).readiness))
        // Without a check-in this morning the rest of the stack still runs (an injury to check on).
        let inj: [RecordWrite] = clear + [("entry:2026-06-17", nil),
            ("injury:made-up", .object(obj(#"{"id":"made-up","part":"left knee","date":"2026-06-10","initialSeverity":4,"currentSeverity":4,"timestamp":1781000000000}"#)))]
        XCTAssertTrue(TrainMore.stackAndAuto(today(Self.bag(inj))).cards.isEmpty, "on: waits for the check-in, as before")
        XCTAssertTrue(TrainMore.stackAndAuto(today(Self.bag(inj, Self.noRecover))).cards.contains { $0.type == "injury_check" })
        // The day options sheet says nothing about Charge.
        let o = TrainMore.dayOptions(Self.day.today, day: Self.day, records: Self.noRecover, content: Self.content, charge: nil)
        XCTAssertFalse("\(o)".contains("Charge"))
    }

    func testPlannerReadsNoRecovery() {
        // Made up: a tempo run today after a short night with a high resting heart rate.
        var w: [RecordWrite] = [("weekplan:2026-06-17:am", .object(obj(#"{"type":"run","details":{"runType":"tempo","distanceKm":8}}"#))),
                                ("weekplan:2026-06-17:pm", nil)]
        for i in 1...7 { w.append(("entry:\(Day.shift("2026-06-17", -i))", .object(obj(#"{"restingHR":50,"durationHrs":8}"#)))) }
        let entry = obj(#"{"restingHR":62,"durationHrs":5.2}"#)
        w.append(("entry:2026-06-17", .object(entry)))
        let on = PlanBridge.planner(Self.bag(w), content: Self.content, today: "2026-06-17")
        XCTAssertFalse(on.recoveryOff)
        XCTAssertNotNil(on.cardFacts(entry: PlanBridge.value(.object(entry)), fmt: { toFixed($0, $1) }).readiness)
        let off = PlanBridge.planner(Self.bag(w, Self.noRecover), content: Self.content, today: "2026-06-17")
        XCTAssertTrue(off.recoveryOff)
        XCTAssertNil(off.cardFacts(entry: PlanBridge.value(.object(entry)), fmt: { toFixed($0, $1) }).readiness)
        XCTAssertFalse(off.trainingToleranceFlagged())
        let rep = off.liftStallReport()
        XCTAssertFalse(rep.recoveryKnown); XCTAssertNil(rep.recoveryAvg)
    }

    func testProgressWithoutRecover() {
        let on = TrackScreen(day: Self.day, records: Self.base, content: Self.content)
        XCTAssertTrue(on.withData.contains(.charge)); XCTAssertTrue(on.withData.contains(.sleepHrs))
        let set = TrackScreen(day: Self.day, records: Self.bothOn, content: Self.content)
        XCTAssertEqual(set.rows, on.rows); XCTAssertEqual(set.hero(.charge), on.hero(.charge)); XCTAssertEqual(set.performance, on.performance)
        let off = TrackScreen(day: Self.day, records: Self.noRecover, content: Self.content)
        XCTAssertEqual(off.withData, on.withData.filter { $0 == .weight || $0 == .bodyFat })
        XCTAssertFalse(off.withData.isEmpty, "the sample has weigh-ins")
        // The rows the screen draws (those with readings) are the body's only; the rest are as they were.
        XCTAssertEqual(off.rows.filter { !$0.spark.isEmpty }.map(\.key), off.withData.map(\.rawValue))
        XCTAssertEqual(off.rows.filter { $0.key == "weight" || $0.key == "bodyFat" }, on.rows.filter { $0.key == "weight" || $0.key == "bodyFat" })
        XCTAssertEqual(off.performance, on.performance)
        // The figure opens on Charge's pick: it shows weight instead, never an empty Charge.
        let h = off.hero(.charge)
        XCTAssertEqual(off.shown(.charge), .weight)
        XCTAssertTrue(h.kicker.hasPrefix("Weight")); XCTAssertNotEqual(h.figure, "\u{2013}"); XCTAssertFalse(h.bars.isEmpty)
        XCTAssertEqual(h.dots, off.withData.count > 1 ? off.withData.count : 0)
        XCTAssertEqual(off.hero(.weight), TrackScreen(day: Self.day, records: Self.base, content: Self.content).hero(.weight).with(dots: h.dots, dot: h.dot))
        // No weigh-ins either: the empty state, without the check-ins.
        var bare = Self.noRecover
        for k in bare.keys(prefix: "bodymetrics:") { bare.set(k, nil) }
        XCTAssertTrue(TrackScreen(day: Self.day, records: bare, content: Self.content).isEmpty)
        XCTAssertEqual(Sections.trendsWait(bare), "Fills in as you weigh in and log sessions.")
        XCTAssertEqual(Sections.trendsWait(Self.base), EmptyText.trends.line)
    }

    func testMomentsAndWidget() {
        let r = TrainTests.records
        let nr = Self.bag(Sections.setRecover(false), r), nf = Self.bag(Sections.setFuel(false), r)
        XCTAssertEqual(Moment.due(day: at(7), records: r), .sleep); XCTAssertEqual(Moment.due(day: at(20), records: r), .fuel)
        XCTAssertNil(Moment.due(day: at(7), records: nr)); XCTAssertEqual(Moment.due(day: at(20), records: nr), .fuel)
        XCTAssertNil(Moment.due(day: at(20), records: nf)); XCTAssertEqual(Moment.due(day: at(7), records: nf), .sleep)
        // The widget: today's session and no Charge; on is byte for byte what it was.
        let on = WidgetSnapshot.build(Readings(day: Self.day, records: Self.base, content: Self.content), bedtime: nil)
        let set = WidgetSnapshot.build(Readings(day: Self.day, records: Self.bothOn, content: Self.content), bedtime: nil)
        XCTAssertEqual(JSONWriter.compact(.object(set)), JSONWriter.compact(.object(on)))
        XCTAssertNotNil(on["charge"])
        let off = WidgetSnapshot.build(Readings(day: Self.day, records: Self.noRecover, content: Self.content), bedtime: nil)
        XCTAssertEqual(JSONWriter.compact(.object(off)), #"{"day":"2026-06-17","off":true,"session":"Full body","link":"session"}"#)
        // A rest day: the mark alone (no session line), opening Train.
        let rest = Self.bag([("weekplan:2026-06-17:am", nil), ("weekplan:2026-06-17:pm", nil)], Self.noRecover)
        let w = WidgetSnapshot.build(Readings(day: Self.day, records: rest, content: Self.content), bedtime: nil)
        XCTAssertEqual(JSONWriter.compact(.object(w)), #"{"day":"2026-06-17","off":true,"session":"","link":"today"}"#)
    }

    // MARK: Fuel off

    func testChargeReadsNoFoodWithoutFuel() {
        // Made up: a fortnight of days eaten well under the target, and little water today by the evening.
        var w: [RecordWrite] = []
        for i in 0...13 {
            w.append(("fuel:\(Day.shift("2026-06-17", -i))", .object(obj(#"{"meals":[{"n":"Lunch","cal":900,"p":40,"t":1}],"water":400}"#))))
        }
        let eve = at(21)
        let on = Self.bag(w), off = Self.bag(w, Self.noFuel)
        let drains = Pillars(day: eve, records: on, content: Self.content).drains()
        XCTAssertFalse(drains.isEmpty, "on: low fuel or water costs Charge")
        XCTAssertEqual(Pillars(day: eve, records: Self.bag(Sections.setFuel(true), on), content: Self.content).drains(), drains)
        XCTAssertTrue(Pillars(day: eve, records: off, content: Self.content).drains().isEmpty)
        let food = ["low fuel", "low water", "underfuelled"]
        let a = Readings(day: eve, records: on, content: Self.content), b = Readings(day: eve, records: off, content: Self.content)
        XCTAssertTrue(a.charge!.parts.contains { food.contains($0.label) })
        XCTAssertFalse(b.charge!.parts.contains { food.contains($0.label) })
        XCTAssertEqual(b.charge!.parts.filter { !food.contains($0.label) }, a.charge!.parts.filter { !food.contains($0.label) })
        // What Charge would be with nothing logged in Fuel at all.
        var none = on
        for k in none.keys(prefix: "fuel:") { none.set(k, nil) }
        XCTAssertEqual(b.charge!.charge, Readings(day: eve, records: none, content: Self.content).charge!.charge)
        // The morning score itself never read food: the same either way.
        XCTAssertEqual(a.sr.shown, b.sr.shown)
        // The stored goal and targets are left alone, and the weight page still reads them.
        XCTAssertEqual(off.object("settings:bodyGoal"), on.object("settings:bodyGoal"))
    }

    func testRecoverAdviceHasNoWaterButtonWithoutFuel() {
        let h = RecoverScreen.Help(title: "Drink first", text: "Water before you train.", button: "Add water", link: .water, driver: "hydration", pts: -2)
        XCTAssertEqual(Sections.help(h, Self.base), h)
        let off = Sections.help(h, Self.noFuel)!
        XCTAssertNil(off.button); XCTAssertNil(off.link); XCTAssertEqual(off.text, h.text)
        let sleep = RecoverScreen.Help(title: "An earlier night", text: "Last night was short.", button: "Sleep", link: .sleep, driver: "sleep", pts: -5)
        XCTAssertEqual(Sections.help(sleep, Self.noFuel), sleep)
        XCTAssertNil(Sections.help(nil, Self.noFuel))
    }
}

private extension TrackScreen.Hero {
    func with(dots: Int, dot: Int) -> TrackScreen.Hero { var h = self; h.dots = dots; h.dot = dot; return h }
}

/// Recover off: Apple Health's sleep and night figures are not kept; the rest of the day is.
final class RecoverHealthTests: XCTestCase {
    func testDayWithoutRecover() throws {
        let d = try JSONParser.parse(#"{"date":"2026-06-16","sleepHours":7.5,"sleepingHR":51,"restingHR":54,"respiratoryRate":14,"wristTempC":35.1,"spo2":97,"bedStart":"2026-06-15T12:55:00Z","wakeAt":"2026-06-15T20:27:00Z","deepMin":80,"steps":9000,"weightKg":65.4,"workouts":[{"kind":"cycle","durationMin":30,"avgHR":130}]}"#).object!
        var r = RecordBag()
        XCTAssertEqual(Sections.healthDay(d, r), d)
        r.set(Sections.recoverKey, .string("off"))
        let kept = Sections.healthDay(d, r)
        XCTAssertEqual(Set(kept.keys), ["date", "steps", "weightKg", "workouts"])
        let e = HealthMerge.merge(days: [kept], records: r, day: TrainTests.day).writes.first { $0.key == "entry:2026-06-16" }?.value?.object
        XCTAssertEqual(e?.number("steps"), 9000)
        for k in ["durationHrs", "restingHR", "sleepingHR", "respiratoryRate", "wristTempC", "spo2", "wakeClock", "bedClock"] { XCTAssertNil(e?[k], k) }
        // On again, the same day read again fills the night in.
        var back = r; back.set(Sections.recoverKey, .string("on")); if let e { back.set("entry:2026-06-16", .object(e)) }
        let full = HealthMerge.merge(days: [Sections.healthDay(d, back)], records: back, day: TrainTests.day).writes.first { $0.key == "entry:2026-06-16" }?.value?.object
        XCTAssertEqual(full?.number("durationHrs"), 7.5); XCTAssertEqual(full?.number("restingHR"), 51)
    }
}
