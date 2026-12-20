import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Units: kg or lb, km or miles. Stored values stay kg and km; what is shown and typed is in the
   unit picked in Settings (settings:units). Made-up numbers only. */
final class UnitsTests: XCTestCase {
    let lb = Units(lb: true, mi: true)
    let metric = Units.metric

    static func bag(w: String, d: String, over base: RecordBag = TrainMoreTests.records) -> RecordBag {
        var r = base
        r.set("settings:units", .object(JSONObject([("w", .string(w)), ("d", .string(d))])))
        return r
    }

    func testReadsTheSetting() {
        XCTAssertEqual(Units(Self.bag(w: "lb", d: "mi")), Units(lb: true, mi: true))
        XCTAssertEqual(Units(Self.bag(w: "kg", d: "mi")), Units(lb: false, mi: true))
        XCTAssertTrue(Units(RecordBag()).isMetric)
        XCTAssertEqual(lb.w, "lb"); XCTAssertEqual(lb.d, "mi"); XCTAssertEqual(lb.perD, "/mi")
        XCTAssertEqual(metric.w, "kg"); XCTAssertEqual(metric.perD, "/km")
    }

    /// What you type in lb is saved as kg close enough that it shows again exactly as typed.
    func testTypedPoundsRoundTrip() {
        for typed in ["135", "225", "2.5", "47.5", "99.9", "315", "0.1", "407.3"] {
            let kg = lb.kg(fromInput: typed)!
            XCTAssertEqual(lb.weightNumber(kg), typed, typed)
            // Stored to the gram.
            XCTAssertEqual(kg, (kg * 1000).rounded() / 1000)
        }
        XCTAssertEqual(lb.kg(fromInput: "135"), 61.235)
        XCTAssertEqual(lb.kg(fromInput: "135,5"), lb.kg(fromInput: "135.5"))
        XCTAssertNil(lb.kg(fromInput: "abc"))
        // Kilograms are kept as typed.
        XCTAssertEqual(metric.kg(fromInput: "102.5"), 102.5)
    }

    func testTypedMilesRoundTrip() {
        for typed in ["3.1", "26.2", "0.5", "13.1", "10"] {
            let km = lb.km(fromInput: typed)!
            XCTAssertEqual(lb.distanceNumber(km), typed, typed)
        }
        XCTAssertEqual(lb.km(fromInput: "1"), 1.609)
        XCTAssertEqual(metric.km(fromInput: "5"), 5)
    }

    /// A field left as it was shown gives back exactly what it was filled from.
    func testUntouchedFieldKeepsItsValue() {
        XCTAssertEqual(lb.kg(fromInput: lb.weightNumber(100), was: 100), 100)
        XCTAssertEqual(lb.km(fromInput: lb.distanceNumber(5), was: 5), 5)
        XCTAssertEqual(metric.kg(fromInput: "100", was: 100), 100)
        XCTAssertEqual(lb.kg(fromInput: "221", was: 100), lb.kg(221))
    }

    func testDisplayRounding() {
        XCTAssertEqual(lb.weight(100), "220.5 lb")
        XCTAssertEqual(lb.weight(20), "44.1 lb")
        XCTAssertEqual(lb.weightNumber(500), "1,102")
        XCTAssertEqual(lb.distance(5), "3.1 mi")
        XCTAssertEqual(lb.distance(42.195), "26.2 mi")
        // Metric stays as stored (to the hundredth).
        XCTAssertEqual(metric.weight(102.5), "102.5 kg")
        XCTAssertEqual(metric.weight(33.75), "33.75 kg")
        XCTAssertEqual(metric.distance(5), "5 km")
        XCTAssertEqual(Units.round1(12.0), "12")
        XCTAssertEqual(Units.round1(12.35), "12.4")
    }

    func testPace() {
        XCTAssertEqual(metric.pace(km: 5, minutes: 27.5), "5:30/km")
        // 330 s a km is 531 s a mile.
        XCTAssertEqual(lb.pace(km: 5, minutes: 27.5), "8:51/mi")
        XCTAssertEqual(lb.paceSeconds(perKm: 300), 483)
        XCTAssertNil(lb.pace(km: 0, minutes: 20))
        XCTAssertNil(lb.pace(km: 5, minutes: nil))
        XCTAssertEqual(metric.pace(km: 5, minutes: 27.5), RunLog.paceLabel(5, 27.5))
    }

    func testTextRewrite() {
        XCTAssertEqual(lb.text("4 sets · Aim 3–6 reps at 107.5 kg"), "4 sets · Aim 3–6 reps at 237 lb")
        XCTAssertEqual(lb.text("Last run: 2 Jun 10 km · 55 min · 5:30/km"), "Last run: 2 Jun 6.2 mi · 55 min · 8:51/mi")
        XCTAssertEqual(lb.text("Around 3km, or 20–30 minutes"), "Around 1.9mi, or 20–30 minutes")
        XCTAssertEqual(lb.text("5–10 km"), "3.1–6.2 mi")
        XCTAssertEqual(lb.text("12 km/h"), "12 km/h")
        XCTAssertEqual(lb.text("Carbs 400 g (5.3 g/kg) · protein 1.6 g/kg"), "Carbs 400 g (2.4 g/lb) · protein 0.73 g/lb")
        XCTAssertEqual(lb.text("12,400 kg moved"), "27,337 lb moved")
        XCTAssertEqual(lb.text("+0.4 kg/wk"), "+0.9 lb/wk")
        XCTAssertEqual(lb.text("Target distance (km)"), "Target distance (miles)")
        XCTAssertEqual(lb.text("Kg moved"), "Lb moved")
        XCTAssertEqual(lb.text("kg"), "lb"); XCTAssertEqual(lb.text("KM"), "MI")
        XCTAssertEqual(lb.text("6 min/km"), "9.7 min/mi")
        XCTAssertEqual(lb.text("Pace /km"), "Pace /mi")
        // Only the unit picked changes.
        XCTAssertEqual(Units(lb: true).text("10 km at 100 kg"), "10 km at 220.5 lb")
        XCTAssertEqual(Units(mi: true).text("10 km at 100 kg"), "6.2 mi at 100 kg")
        // Kilograms and kilometres: nothing changes.
        for s in ["Aim 5 reps at 102.5 kg", "5:30/km", "10 km", "1.6 g/kg", "(km)"] { XCTAssertEqual(metric.text(s), s) }
    }

    /// In lb a planned weight goes on what the plates make: the nearest 5 lb (2.5 under 10).
    func testLiftWeightsInPounds() {
        XCTAssertEqual(lb.weightNumber(lb.liftKg(102.5)), "225")
        XCTAssertEqual(lb.liftKg(102.5), lb.kg(225))
        XCTAssertEqual(lb.weightNumber(lb.liftKg(20)), "45")
        XCTAssertEqual(lb.weightNumber(lb.liftKg(2)), "5")
        XCTAssertEqual(lb.weightNumber(lb.liftKg(1)), "2.5")
        XCTAssertEqual(lb.liftKg(lb.liftKg(61.3)), lb.liftKg(61.3))
        XCTAssertEqual(metric.liftKg(33.75), 33.75)
        XCTAssertEqual(lb.jump(2.5), "5 lb"); XCTAssertEqual(lb.jump(5), "10 lb"); XCTAssertEqual(metric.jump(2.5), "2.5 kg")
    }

    func testPlates() {
        XCTAssertEqual(metric.plates(102.5, minPlate: 1.25), "20 kg bar + 25 + 15 + 1.25 each side")
        XCTAssertEqual(metric.plates(20, minPlate: 1.25), "Bar only")
        XCTAssertEqual(lb.plates(lb.kg(225), minPlate: 1.25), "45 lb bar + 45 + 45 each side")
        XCTAssertEqual(lb.plates(lb.kg(185), minPlate: 1.25), "45 lb bar + 45 + 25 each side")
        XCTAssertEqual(lb.plates(lb.kg(140), minPlate: 1.25), "45 lb bar + 45 + 2.5 each side")
        XCTAssertEqual(lb.plates(lb.kg(45), minPlate: 1.25), "Bar only")
    }

    func testWheels() {
        let w = lb.liftWheel(weightsKg: [lb.kg(225), lb.kg(185)], plateJump: 2.5)
        XCTAssertEqual(w.unit, "lb"); XCTAssertEqual(w.step, 5); XCTAssertEqual(w.title, "Lb")
        XCTAssertEqual(w.label(w.start("225")), "225")
        // A weight between the steps gets a finer wheel, so opening it moves nothing.
        XCTAssertEqual(lb.liftWheel(weightsKg: [100], plateJump: 2.5).step, 0.5)
        // Kilograms as before.
        let k = metric.liftWheel(weightsKg: [102.5], plateJump: 2.5)
        XCTAssertEqual(k, Wheel(title: "Kg", min: 0, max: 205, step: 2.5, decimals: 2, unit: "kg"))
        XCTAssertEqual(lb.distanceWheel.unit, "mi")
        XCTAssertEqual(metric.distanceWheel, Wheel.distance)
    }

    // MARK: on the screens

    func testLogSheetInPounds() {
        let r = Self.bag(w: "lb", d: "mi")
        var t = Today(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content); t.charge = 12
        let l = LogSheet(t)
        XCTAssertTrue(l.units.lb)
        for lift in l.lifts {
            XCTAssertFalse(lift.aim.contains(" kg"), lift.aim)
            XCTAssertFalse((lift.lastTimeLine ?? "").contains(" kg"))
            XCTAssertFalse((lift.plates(min: 1.25) ?? "").contains(" kg"))
            // What the plan fills (not the draft read back) is on a 5 lb step.
            guard lift.draftBoxes == nil else { continue }
            for s in lift.sets { if let w = s.weight, w > 5 { XCTAssertEqual(Double(lb.weightNumber(w))!.truncatingRemainder(dividingBy: 5), 0, "\(lift.name) \(w)") } }
        }
        // The same records in kg read as before.
        let k = LogSheet({ var t = Today(day: TrainMoreTests.day, records: TrainMoreTests.records, content: TrainMoreTests.content); t.charge = 12; return t }())
        XCTAssertEqual(k.lifts.map(\.aim), LogSheet({ var t = Today(day: TrainMoreTests.day, records: Self.bag(w: "kg", d: "km"), content: TrainMoreTests.content); t.charge = 12; return t }()).lifts.map(\.aim))
    }

    func testRunFormInMiles() {
        var r = Self.bag(w: "lb", d: "mi")
        r.set("training:2026-06-16:1781553600000", try! JSONParser.parse(#"{"date":"2026-06-16","slot":"am","type":"run","runType":"easy","timestamp":1781553600000,"distanceKm":8,"durationMin":44}"#))
        let t = Today(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content)
        var f = RunLog(t)
        f.distance = "3.1"; f.minutes = "27:30"
        XCTAssertEqual(f.km, lb.km(3.1))
        XCTAssertEqual(f.mins, 27.5)
        XCTAssertEqual(f.pace, lb.pace(km: lb.km(3.1), minutes: 27.5))
        XCTAssertTrue(f.pace!.hasSuffix("/mi"))
        XCTAssertTrue(f.barLine(clock: "0:00").contains("3.1 mi"))
        XCTAssertTrue(f.lastRun?.contains("5 mi") == true, f.lastRun ?? "")
        // Saved in km, the stored pace per km as before.
        let s = f.save(nowMs: t.day.nowMs)
        let run = s.writes.first { $0.key.hasPrefix("training:2026-06-17") }?.value?.object
        XCTAssertEqual(run?.number("distanceKm"), lb.km(3.1))
        XCTAssertEqual(run?.string("pace"), RunLog.paceLabel(lb.km(3.1), 27.5))
        XCTAssertTrue(run?.string("pace")?.hasSuffix("/km") == true)
    }

    func testWeighInsAndTrackInPounds() {
        var r = Self.bag(w: "lb", d: "mi")
        r.set("bodymetrics:2026-06-16", .object(JSONObject([("date", .string("2026-06-16")), ("weight", .number(80))])))
        let g = WeightGuidance(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content)
        XCTAssertEqual(g.start, "176.4")
        XCTAssertTrue(g.lines[0].1.hasSuffix(" lb"), g.lines[0].1)
        XCTAssertFalse(g.big.contains("kg"))
        let track = TrackScreen(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content)
        XCTAssertEqual(track.series[.weight]?.last.map(Units.round1), "176.4")
        XCTAssertEqual(TrackScreen.meta(.weight, units: track.units).unit, "lb")
        XCTAssertEqual(track.rows.first { $0.key == "weight" }?.unit, "lb")
    }

    func testRestAndBestLines() {
        XCTAssertEqual(RestTimer.nextLine(set: 2, of: 3, reps: 5, weight: lb.kg(135), units: lb), "Set 2 of 3 \u{00B7} 135 lb \u{00D7} 5")
        XCTAssertEqual(RestTimer.nextLine(set: 2, of: 3, reps: 5, weight: 60), "Set 2 of 3 \u{00B7} 60 kg \u{00D7} 5")
        XCTAssertEqual(Celebration.bestLine(lift: "Squat", kg: lb.kg(225), reps: 5, units: lb), "New best \u{00b7} Squat 225 lb \u{00d7} 5")
        XCTAssertEqual(LiveSessionText.set(name: "Squat", index: 0, sets: [(5, lb.kg(135), true), (5, lb.kg(135), false)], units: lb)?.detail,
                       "Set 1 of 2 \u{00B7} 135 lb \u{00D7} 5")
    }
}
