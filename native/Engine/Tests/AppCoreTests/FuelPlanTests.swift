import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Fuel's own rules (made-up records): Apple Health's food with meals logged here on top, water
   that rises for long or hot training, carbs that follow the day, timing tips by the session's
   slot, and the usual meals for one tap. */
final class FuelPlanTests: XCTestCase {
    static let tz = TimeZone(identifier: "Australia/Brisbane")!
    static let midnight = 1_781_618_400_000.0           // 2026-06-17 00:00 Brisbane
    static func at(_ h: Double, day k: Int = 0) -> Double { midnight + (h + Double(k * 24)) * 3_600_000 }
    static func day(_ h: Double) -> AppDay { AppDay(today: "2026-06-17", nowMs: at(h), timeZone: tz) }
    static let content = RecoverFuelTests.content

    func bag(_ json: String) -> RecordBag {
        let o = try! JSONParser.parse(json).object!
        return RecordBag(o.members.map { (key: $0.key, value: $0.value) })
    }

    func testHealthWithMealsOnTop() {
        let rec = try! JSONParser.parse("""
        {"meals": [{"n": "Oats", "cal": 400, "p": 15, "t": \(Self.at(7.2))},
                   {"n": "Shake", "cal": 150, "p": 25, "t": \(Self.at(16))}],
         "water": 500,
         "health": {"cal": 1200, "p": 60, "c": 150, "f": 30, "waterMl": 800, "times": [\(Self.at(7)), \(Self.at(12.5))]}}
        """).object!
        let e = Pillars.effective(rec, date: "2026-06-17", timeZone: Self.tz)
        // Oats sits 12 min from Health's breakfast: the same meal. The shake at 4 pm is not in Health: on top.
        XCTAssertEqual(e.cal, 1350); XCTAssertEqual(e.protein, 85); XCTAssertEqual(e.addedCal, 150); XCTAssertEqual(e.addedCount, 1)
        XCTAssertEqual(e.water, 800); XCTAssertTrue(e.fromHealth)
        // Without Health's times: the larger counts, as before.
        var old = rec; var h = old.object("health")!; h["times"] = nil; old["health"] = .object(h)
        let o = Pillars.effective(old, date: "2026-06-17", timeZone: Self.tz)
        XCTAssertEqual(o.cal, 1200); XCTAssertEqual(o.addedCal, 0)
        // A meal logged on another day (saved to yesterday) is never added on top.
        var late = rec; var ms = late["meals"]!.array!; var m = ms[1].object!; m["t"] = .number(Self.at(9, day: 1)); ms[1] = .object(m); late["meals"] = .array(ms)
        XCTAssertEqual(Pillars.effective(late, date: "2026-06-17", timeZone: Self.tz).cal, 1200)
        // Meals here that come to more than Health and the extras: theirs counts.
        let big = try! JSONParser.parse("""
        {"meals": [{"n": "Feast", "cal": 2500, "t": \(Self.at(12.4))}], "health": {"cal": 600, "times": [\(Self.at(12.5))]}}
        """).object!
        XCTAssertEqual(Pillars.effective(big, date: "2026-06-17", timeZone: Self.tz).cal, 2500)
    }

    func testHealthMergeKeepsFoodTimes() {
        let d = try! JSONParser.parse("""
        {"date": "2026-06-17", "dietaryKcal": 900, "dietaryProteinG": 50, "dietaryTimes": [\(Self.at(7)), \(Self.at(12))]}
        """).object!
        let r = HealthMerge.fuel(d, nil, nowMs: Self.at(13))!
        XCTAssertEqual(r.object("health")?["times"]?.array?.count, 2)
        XCTAssertNil(HealthMerge.fuel(d, r, nowMs: Self.at(14)))            // nothing new: no write
    }

    func testWaterRisesForLongAndHotRuns() {
        let base = """
          "bodymetrics:2026-06-01": {"date": "2026-06-01", "weight": 70},
          "training:2026-06-17:1": {"date": "2026-06-17", "slot": "am", "type": "run", "timestamp": \(Self.at(6)), "runType": "long", "durationMin": 100, "distanceKm": 17}
        """
        let cool = Pillars(day: Self.day(9), records: bag("{\(base)}"), content: Self.content).targets()
        XCTAssertEqual(cool.waterBase, 2100)
        XCTAssertEqual(cool.water, 3100)                                    // 2.1 L + 100 min at 600 ml/h
        XCTAssertEqual(cool.waterWhy, "100 min run")
        let hot = Pillars(day: Self.day(9), records: bag("""
        {\(base), "entry:2026-06-17": {"date": "2026-06-17", "appleRuns": [{"start": "x", "durationMin": 100, "tempC": 27.6}]}}
        """), content: Self.content).targets()
        XCTAssertEqual(hot.water, 3500)                                     // x1.35 from 24°: 2.1 + 1.35, to the 100 ml
        XCTAssertEqual(hot.waterWhy, "100 min run at 28\u{00B0}")
        let f = FuelScreen(day: Self.day(9), records: bag("""
        {\(base), "entry:2026-06-17": {"date": "2026-06-17", "appleRuns": [{"start": "x", "durationMin": 100, "tempC": 27.6}]}}
        """), content: Self.content)
        XCTAssertEqual(f.waterSub, "2.1 L + 1.4 L for your 100 min run at 28 \u{00B0}C")
        // A ride a watch recorded counts too; a walk does not.
        let ride = Pillars(day: Self.day(9), records: bag("""
        {"bodymetrics:2026-06-01": {"date": "2026-06-01", "weight": 70},
         "entry:2026-06-17": {"date": "2026-06-17", "appleWorkouts": [{"kind": "cycle", "durationMin": 60}, {"kind": "walk", "durationMin": 60}]}}
        """), content: Self.content).targets()
        XCTAssertEqual(ride.water, 2600); XCTAssertEqual(ride.waterWhy, "60 min ride")
        XCTAssertEqual(Pillars.heatFactor(nil), 1); XCTAssertEqual(Pillars.heatFactor(30), 1.6)
    }

    func testCarbsFollowTheDay() {
        let long = Pillars(day: Self.day(9), records: bag("""
        {"bodymetrics:2026-06-01": {"date": "2026-06-01", "weight": 70},
         "training:2026-06-17:1": {"date": "2026-06-17", "slot": "am", "type": "run", "timestamp": \(Self.at(6)), "runType": "long", "durationMin": 100, "distanceKm": 17}}
        """), content: Self.content).targets()
        XCTAssertEqual(long.dayType, "long")
        XCTAssertEqual(long.fat, JS.round(long.cal * 0.20 / 9))
        let restRecs = bag("""
        {"bodymetrics:2026-06-01": {"date": "2026-06-01", "weight": 70},
         "training:2026-06-14:1": {"date": "2026-06-14", "slot": "am", "type": "run", "timestamp": \(Self.at(6, day: -3)), "durationMin": 30}}
        """)
        let rest = Pillars(day: Self.day(9), records: restRecs, content: Self.content).targets()
        XCTAssertEqual(rest.dayType, "rest")
        XCTAssertEqual(rest.fat, JS.round(rest.cal * 0.30 / 9))
        XCTAssertGreaterThan(long.carbs / long.cal, rest.carbs / rest.cal)
        let f = FuelScreen(day: Self.day(9), records: restRecs, content: Self.content)
        XCTAssertEqual(f.nudge?.t, "Rest day"); XCTAssertEqual(f.nudge?.p, "Protein over 3 to 4 meals, about 30 g each.")
        XCTAssertEqual(f.planRow?.title, "Targets \u{00B7} rest day")
    }

    func testTimingTips() {
        let plan = { (slot: String, runType: String) in """
          "bodymetrics:2026-06-01": {"date": "2026-06-01", "weight": 70},
          "weekplan:2026-06-17:\(slot)": {"type": "run", "details": {"runType": "\(runType)", "durationMin": 45}}
        """ }
        XCTAssertEqual(FuelScreen(day: Self.day(7), records: bag("{\(plan("am", "tempo"))}"), content: Self.content).nudge?.p,
                       "A carb snack 30 to 60 min before, protein after.")
        XCTAssertEqual(FuelScreen(day: Self.day(9), records: bag("{\(plan("pm", "tempo"))}"), content: Self.content).nudge?.p,
                       "Carbs 2 to 3 h before, protein after.")
        // Done this morning, now late afternoon, a long run tomorrow: carbs with dinner.
        let recs = bag("""
        {"bodymetrics:2026-06-01": {"date": "2026-06-01", "weight": 70},
         "training:2026-06-17:1": {"date": "2026-06-17", "slot": "am", "type": "strength", "timestamp": \(Self.at(7)), "durationMin": 50},
         "weekplan:2026-06-18:am": {"type": "run", "details": {"runType": "long", "distanceKm": 20}}}
        """)
        let n = FuelScreen(day: Self.day(17), records: recs, content: Self.content).nudge
        XCTAssertEqual(n?.t, "Long run tomorrow"); XCTAssertEqual(n?.p, "Carbs with dinner tonight, a light breakfast before.")
        XCTAssertEqual(FuelScreen(day: Self.day(8.5), records: recs, content: Self.content).nudge?.t, "Session done")
    }

    func testUsualNowAndHealthRow() {
        var pairs: [String] = []
        for k in 1...5 {
            pairs.append("""
            "fuel:\(Day.shift("2026-06-17", -k))": {"meals": [{"n": "Oats", "cal": 420, "p": 18, "t": \(Self.at(7.5, day: -k))},
                                                     {"n": "Wrap", "cal": 600, "p": 35, "t": \(Self.at(12.5, day: -k))}]}
            """)
        }
        pairs.append("""
        "fuel:2026-06-17": {"meals": [], "health": {"cal": 300, "p": 20, "times": [\(Self.at(6))]}}
        """)
        let recs = bag("{\(pairs.joined(separator: ","))}")
        let m = MealSheet(day: Self.day(8), records: recs)
        XCTAssertEqual(m.usualNow.map(\.n), ["Oats"])
        XCTAssertEqual(MealSheet(day: Self.day(12), records: recs).usualNow.map(\.n), ["Wrap"])
        XCTAssertEqual(MealSheet(day: Self.day(12), records: recs).recent.first?.n, "Wrap")
        XCTAssertEqual(m.healthLine("2026-06-17"), "Apple Health: 300 cal, 20 g protein. Meals logged here add to that, unless Health has food within 90 min of one.")
        // Logged today already: not offered again.
        var b = recs; var f = b.object("fuel:2026-06-17")!; f["meals"] = .array([.object(JSONObject([("n", .string("Oats")), ("cal", .number(420)), ("p", .number(18)), ("t", .number(Self.at(7.9)))]))]); b.set("fuel:2026-06-17", .object(f))
        XCTAssertEqual(MealSheet(day: Self.day(8), records: b).usualNow, [])
        let row = FuelScreen(day: Self.day(8), records: b, content: Self.content).rows(hydration: false).first { $0.key == "fromhealth" }
        XCTAssertEqual(row?.sub, "300 cal \u{00B7} 20 g protein \u{00B7} +420 cal logged here")
    }

    func testDemoScreen() {
        var b = RecoverFuelTests.records
        for w in FuelDemo.writes(records: b, day: RecoverFuelTests.day) { b.set(w.key, w.value) }
        let f = FuelScreen(day: RecoverFuelTests.day, records: b, content: Self.content)
        XCTAssertEqual(f.calories, "560")
        XCTAssertEqual(f.nudge?.t, "Session done")
        XCTAssertEqual(f.rows(hydration: false).first { $0.key == "fromhealth" }?.sub, "310 cal \u{00B7} 22 g protein \u{00B7} +250 cal logged here")
        print("demo:", f.rows(hydration: false).map(\.sub), f.rows(hydration: true).map(\.sub), f.waterTitle)
        XCTAssertTrue(f.waterSub.hasSuffix("for your 95 min run at 25 \u{00B0}C"))
        XCTAssertEqual(MealSheet(day: RecoverFuelTests.day, records: b).usualNow.map(\.n), ["Flat white", "Oats"])
    }

    func testMoreDetailsRows() {
        // The sample has no week of meals: no energy availability row, and no body trend on Fuel.
        let f = FuelScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: Self.content)
        let keys = f.rows(hydration: false, more: true).map(\.key)
        XCTAssertFalse(keys.contains("ea")); XCTAssertFalse(keys.contains("body"))
        XCTAssertNil(f.ea.ea)
    }
}
