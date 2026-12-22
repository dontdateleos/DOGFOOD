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
        XCTAssertEqual(e.water, 1300); XCTAssertTrue(e.fromHealth)        // a glass added here is on top of Health's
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

    func testOutsideWorkoutsFeedTheTarget() {
        let body = """
        "bodymetrics:2026-06-10": {"weight": 70, "height": 175}, "settings:birthYear": "1990"
        """
        func t(_ extra: String) -> Pillars.Targets { Pillars(day: Self.day(20), records: bag("{\(body)\(extra)}"), content: Self.content).targets() }
        let game = """
        , "entry:2026-06-17": {"appleWorkouts": [{"start": "2026-06-17T09:00:00+10:00", "durationMin": 90, "kind": "sport", "kcal": 700}]}
        """
        XCTAssertEqual(t("").sessionKcal, 0)
        XCTAssertEqual(t(game).sessionKcal, 560)                    // four fifths of the watch's
        XCTAssertEqual(t(game).cal, t("").cal + 560, accuracy: 50)   // both are rounded to 50
        // The same session logged here as cardio is counted once; a second one the watch saw still counts.
        func cardio(_ h: Double, _ min: Double) -> String { """
        , "training:2026-06-17:9": {"date": "2026-06-17", "slot": "am", "type": "cardio", "timestamp": \(Self.at(h)), "durationMin": \(min), "machine": "bike", "kcal": 500}
        """ }
        XCTAssertEqual(t(game + cardio(10.5, 90)).sessionKcal, 500)
        XCTAssertEqual(t(game + cardio(19, 88)).sessionKcal, 500)   // typed in that evening
        XCTAssertEqual(t(game + cardio(19, 20)).sessionKcal, 1060)
    }

    func testFloorLeavesRoomForTraining() {
        func t(_ extra: String) -> Pillars.Targets {
            Pillars(day: Self.day(20), records: bag("""
            {"bodymetrics:2026-06-10": {"weight": 60, "height": 165, "bodyFat": 25}, "settings:strengthStandardSex": "female", "settings:birthYear": "1990", "settings:bodyGoal": {"dir": "lose"}\(extra)}
            """), content: Self.content).targets()
        }
        let run = """
        , "training:2026-06-17:1": {"date": "2026-06-17", "slot": "am", "type": "run", "timestamp": \(Self.at(9)), "distanceKm": 20, "durationMin": 120}
        """
        XCTAssertEqual(t("").floor, 1350)                            // 45 kg lean x 30
        XCTAssertEqual(t(run).floor, 2550)                           // and the run's 1,200 on top
        XCTAssertGreaterThanOrEqual(t(run).cal, 2550)
    }

    func testMissedAndRestDaysAskForNothing() {
        let r = bag("""
        {"bodymetrics:2026-06-10": {"weight": 70}, "weekplan:2026-06-16:am": {"type": "run", "details": {"runType": "long", "distanceKm": 20}},
         "weekplan:2026-06-17:am": {"type": "rest"}, "training:2026-06-14:1": {"date": "2026-06-14", "type": "run", "timestamp": 1, "distanceKm": 5, "durationMin": 30}}
        """)
        let p = Pillars(day: Self.day(12), records: r, content: Self.content)
        XCTAssertEqual(p.targets("2026-06-16").sessionKcal, 0)       // planned yesterday, not done
        XCTAssertEqual(p.targets().dayType, "rest")
    }

    func testWeekAverageLeavesTodayOut() {
        func day(_ d: String, _ cal: Double) -> String { "\"fuel:\(d)\": {\"meals\": [{\"n\": \"All\", \"cal\": \(cal), \"t\": 1}]}" }
        let f = FuelScreen(day: Self.day(8), records: bag("{" + [day("2026-06-15", 2400), day("2026-06-16", 2600), day("2026-06-17", 300)].joined(separator: ",") + "}"), content: Self.content)
        XCTAssertEqual(f.weekHero(hydration: false).figure, "2,500")
        let only = FuelScreen(day: Self.day(8), records: bag("{" + day("2026-06-17", 300) + "}"), content: Self.content)
        XCTAssertEqual(only.weekHero(hydration: false).figure, "300")
    }

    func testMealsKeepTheirTimeOfDay() {
        let r = bag("""
        {"fuel:2026-06-16": {"meals": [{"n": "Oats", "cal": 400, "t": \(Self.at(7.5, day: -1))}, {"n": "Curry", "cal": 800, "t": \(Self.at(19, day: -1))}]}}
        """)
        let m = MealSheet(day: Self.day(9), records: r)
        XCTAssertEqual(m.again(on: "2026-06-17").value?.object?.objects("meals")?.compactMap { $0.number("t") }, [Self.at(7.5), Self.at(19)])
        // Put on yesterday from today: that day's lunch, not this minute.
        let late = m.save(.init(n: "Lunch", cal: 500), on: "2026-06-16", nowMs: Self.at(9)).value?.object?.objects("meals")?.last?.number("t")
        XCTAssertEqual(late, Self.at(12.5, day: -1))
        XCTAssertEqual(m.save(.init(n: "Toast", cal: 200), on: "2026-06-17", nowMs: Self.at(9)).value?.object?.objects("meals")?.last?.number("t"), Self.at(9))
    }

    func testYourTargets() {
        var r = bag("{\"bodymetrics:2026-06-10\": {\"weight\": 80, \"height\": 180}, \"settings:birthYear\": \"1990\", \"settings:fuelTarget\": {\"carbs\": 250, \"protein\": 170}}")
        func sheet() -> TargetsSheet { TargetsSheet(day: Self.day(12), records: r, content: Self.content) }
        XCTAssertEqual(sheet().goal, "maintain"); XCTAssertEqual(sheet().protein, "170"); XCTAssertEqual(sheet().cal, "")
        let hold = sheet().targets.cal
        let w = TargetsSheet.setGoal("lose", today: "2026-06-17"); r.set(w.key, w.value)
        XCTAssertLessThan(sheet().targets.cal, hold); XCTAssertTrue(sheet().goalLine.contains("under what you use"), sheet().goalLine)
        XCTAssertEqual(sheet().learnedLine, "Corrects itself after about two weeks of meals and weigh-ins.")
        XCTAssertNotNil(TargetsSheet.problem(cal: "200", protein: "", water: "")); XCTAssertNotNil(TargetsSheet.problem(cal: "abc", protein: "", water: ""))
        XCTAssertNil(TargetsSheet.problem(cal: "", protein: "150", water: "2,5"))
        let s = sheet().save(cal: "2300", protein: "", water: "2,5"); r.set(s.key, s.value)
        XCTAssertEqual(sheet().targets.cal, 2300); XCTAssertEqual(sheet().targets.water, 2500)
        XCTAssertEqual(r.object("settings:fuelTarget")?.number("carbs"), 250); XCTAssertNil(r.object("settings:fuelTarget")?.number("protein"))
    }

    func testMoreDetailsRows() {
        // The sample has no week of meals: no energy availability row, and no body trend on Fuel.
        let f = FuelScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: Self.content)
        let keys = f.rows(hydration: false, more: true).map(\.key)
        XCTAssertFalse(keys.contains("ea")); XCTAssertFalse(keys.contains("body"))
        XCTAssertNil(f.ea.ea)
    }
}
