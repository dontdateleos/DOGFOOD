import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The sheets behind Fuel's and Recover's big buttons, on the made-up sample at the reference
   shots' moment. Expected words are what the current app shows (docs/swift/screens/web/meal-*,
   water-*, why-*, checkin-*). */
final class SheetsTests: XCTestCase {
    static let records = RecoverFuelTests.records
    static let content = RecoverFuelTests.content
    static let day = RecoverFuelTests.day

    func testWater() {
        let f = FuelScreen(day: Self.day, records: Self.records, content: Self.content)
        _ = f
        XCTAssertEqual(WaterSheet.say(250), "0.25 L today")
        let (w, write) = WaterSheet.add(500, records: Self.records, today: Self.day.today)
        XCTAssertEqual(w, 750)
        XCTAssertEqual(write.key, "fuel:2026-06-17")
        XCTAssertEqual(write.value?.object?.number("water"), 750)
        XCTAssertEqual(write.value?.object?.objects("meals")?.count, 1)
        XCTAssertEqual(WaterSheet.add(-1000, records: Self.records, today: Self.day.today).water, 0)
        // A day with nothing yet starts from an empty record.
        let fresh = WaterSheet.add(250, records: RecordBag(), today: "2026-06-17").write.value
        XCTAssertEqual(fresh.map(JSONWriter.compact), #"{"meals":[],"water":250}"#)
    }

    func testMealSheet() {
        let m = MealSheet(day: Self.day, records: Self.records)
        XCTAssertEqual(m.defaultName, "Breakfast")
        XCTAssertEqual(m.saved.map(\.n), ["Oats", "Chicken & rice"])
        XCTAssertEqual(m.saved.map(\.chip), ["420 cal \u{00B7} 18 g", "610 cal \u{00B7} 45 g"])
        XCTAssertEqual(m.recent, [])                      // both of yesterday's are saved already
        XCTAssertEqual(m.yesterdayLine, "2 meals \u{00B7} 1,030 cal")
        XCTAssertFalse(m.showFoods)
        XCTAssertEqual(m.meals("2026-06-17").map(\.n), ["Toast"])
        XCTAssertEqual(m.meals("2026-06-17").map(\.macros), ["250 cal"])
        XCTAssertNil(m.healthLine("2026-06-17"))
        XCTAssertEqual(m.healthLine("2026-06-16"), "Apple Health: 1,890 cal, 112 g protein. The larger counts.")
        XCTAssertEqual(m.dayOptions().map(\.label)[0...2], ["Today", "Yesterday", "Monday 15 Jun"])
        // Save, edit, star, remove: the record as the old app writes it.
        let w = m.save(.init(n: "Eggs", cal: 300, p: 20), on: "2026-06-17", nowMs: 1000)
        XCTAssertEqual(w.value.map(JSONWriter.compact),
                       #"{"meals":[{"n":"Toast","cal":250,"t":1781642400000},{"n":"Eggs","cal":300,"p":20,"c":null,"f":null,"t":1000}],"water":250}"#)
        let e = m.save(.init(n: "Toast", cal: 260), on: "2026-06-17", replacing: 0, nowMs: 1000)
        XCTAssertEqual(e.value?.object?.objects("meals")?.first?.number("t"), 1781642400000)
        XCTAssertEqual(m.quick(m.yesterday, on: "2026-06-17", nowMs: 5).value?.object?.objects("meals")?.count, 3)
        XCTAssertEqual(m.remove(at: 0, on: "2026-06-17").value?.object?.objects("meals")?.count, 0)
        let star = m.toggleFav(m.meals("2026-06-17")[0])
        XCTAssertEqual(star.key, "settings:fuelFavs")
        XCTAssertEqual(star.value?.array?.count, 3)
        XCTAssertEqual(m.toggleFav(m.saved[0]).value?.array?.count, 1)
        XCTAssertEqual(MealSheet.foodName("Chicken 150 g", 1.5), "Chicken 225 g")
        XCTAssertEqual(MealSheet.foodName("Eggs \u{00D7}3", 1.5), "Eggs \u{00D7}4.5")
        XCTAssertEqual(MealSheet.foodName("Whey shake", 2), "Whey shake \u{00D7}2")
    }

    func testSeeWhy() {
        let r = Readings(day: Self.day, records: Self.records, content: Self.content)
        let w = ChargeWhy(r)
        XCTAssertEqual(w.value, 12)
        XCTAssertEqual(w.band?.label, "Low")
        XCTAssertEqual(w.rows, [.init(icon: "sleep", label: "Woke with", value: "12")])
        XCTAssertEqual(w.up, [])
        XCTAssertEqual(w.down.map(\.label), ["Training load high", "Muscles still recovering"])
        XCTAssertEqual(w.down.map { ChargeWhy.points($0.pts) }, ["\u{2212}10", "\u{2212}5"])
        XCTAssertNil(w.tagNote)
        XCTAssertTrue(w.hasWhy)
    }

    func testMorningCheckIn() {
        let m = MorningCheckIn(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertFalse(m.askNight)
        XCTAssertEqual(m.summary?.charge, 12)
        XCTAssertEqual(m.summary?.band?.label, "Low")
        XCTAssertEqual(m.summary?.say, "Back off today. Go light today.")
        XCTAssertEqual(m.summary?.sleep, "7h")
        XCTAssertEqual(m.summary?.sleepLabel, "Sleep \u{00B7} 80")
        XCTAssertEqual(m.summary?.rhr, 53)
        XCTAssertEqual(m.streak, 1)
        XCTAssertEqual(m.picked("alcohol"), "0")
        XCTAssertEqual(m.picked("unwell"), "0")
        XCTAssertNotNil(m.usualHours)
        // Editing the night asks it again.
        XCTAssertTrue(MorningCheckIn(day: Self.day, records: Self.records, content: Self.content, editNight: true).askNight)
        // A field as setMorningContext writes it.
        let w = MorningCheckIn.set([("alcohol", "1"), ("wakeClock", "06:45")], records: RecordBag(), today: "2026-06-17")
        XCTAssertEqual(w.value.map(JSONWriter.compact), #"{"date":"2026-06-17","disagreements":[],"alcohol":1,"wakeClock":"06:45"}"#)
        XCTAssertEqual(MorningCheckIn.hm(7.25), "7 h 15")
    }
}

/* Apple Health's days into the records, as syncNativeHealthOnce does it, on made-up days. */
final class HealthMergeTests: XCTestCase {
    func testMerge() throws {
        let day = RecoverFuelTests.day
        let records = RecoverFuelTests.records
        let d = try JSONParser.parse(#"""
        [{"date":"2026-06-17","sleepHours":7.333,"sleepingHR":49.6,"restingHR":55,"wakeAt":"2026-06-16T20:40:00Z","bedStart":"2026-06-16T13:05:00Z",
          "steps":812,"sleepSource":"Oura","deepMin":80,"remMin":95,"coreMin":250,"awakeMin":20,
          "dietaryKcal":600,"dietaryProteinG":40,"dietaryWaterMl":500,"weightKg":79.94,
          "runs":[{"start":"2026-06-16T21:00:00Z","durationMin":31,"source":"Garmin","distanceKm":5.2,"avgHR":150}]},
         {"date":"2026-06-18","steps":5}]
        """#).array!.compactMap(\.object)
        let r = HealthMerge.merge(days: d, records: records, day: day)
        let w = Dictionary(r.writes.map { ($0.key, $0.value!) }, uniquingKeysWith: { $1 })
        let e = try XCTUnwrap(w["entry:2026-06-17"]?.object)
        // Today already has sleep and resting HR: only the gaps and Health's own fields change.
        XCTAssertEqual(e.number("durationHrs"), records.object("entry:2026-06-17")?.number("durationHrs"))
        XCTAssertEqual(e.number("restingHR"), 53)
        XCTAssertEqual(e.number("sleepingHR"), 49.6)
        XCTAssertEqual(e.number("steps"), 812)
        XCTAssertEqual(e.string("sleepSource"), "Oura")
        XCTAssertEqual(e.object("appleSleepStages")?.number("remMin"), 95)
        XCTAssertNil(w["entry:2026-06-18"])                          // a day after today is ignored
        XCTAssertEqual(w["fuel:2026-06-17"]?.object?.object("health")?.number("cal"), 600)
        XCTAssertEqual(w["fuel:2026-06-17"]?.object?.objects("meals")?.count, 1)
        let bm = try XCTUnwrap(w["bodymetrics:2026-06-17"]?.object)
        XCTAssertEqual(bm.number("weight"), 79.9)
        XCTAssertEqual(bm.string("source"), "Apple Health")
        XCTAssertEqual(r.changed, ["2026-06-17"])
        // The Garmin run becomes a logged run (07:00 Brisbane: the morning slot).
        let run = try XCTUnwrap(r.writes.first { $0.key.hasPrefix("training:2026-06-17:") }?.value?.object)
        XCTAssertEqual(run.string("slot"), "am")
        XCTAssertEqual(run.string("pace"), "5:58/km")
        XCTAssertEqual(run.string("source"), "Apple Health")
        XCTAssertEqual(r.freshRun, "Logged your 5.2 km run from Garmin")
        // A fresh entry gets the wake and bed time in local time.
        let empty = HealthMerge.merge(days: d, records: RecordBag(), day: day)
        let e2 = try XCTUnwrap(empty.writes.first { $0.key == "entry:2026-06-17" }?.value?.object)
        XCTAssertEqual(e2.string("wakeClock"), "06:40")
        XCTAssertEqual(e2.string("bedClock"), "23:05")
        XCTAssertEqual(e2.number("durationHrs"), 7.33)
        XCTAssertEqual(e2.number("restingHR"), 50)
        XCTAssertEqual(e2.keys.last, "date")                           // {...existing, ...fill, date}: last when new
        // What Health said about weight: two days read (the one after today is not), the 17th's weigh-in.
        XCTAssertEqual(r.weightSeen.map { JSONWriter.compact(.object($0)) }, #"{"checked":"2026-06-17","days":1,"latest":{"date":"2026-06-17","kg":79.94}}"#)
        XCTAssertNil(HealthMerge.merge(days: [], records: records, day: day).weightSeen)
    }

    func testWeightSeenAndVO2() throws {
        let day = RecoverFuelTests.day
        let d = try JSONParser.parse(#"[{"date":"2026-06-15","weightKg":12},{"date":"2026-06-16","weightKg":81.2},{"date":"2026-06-17","steps":4}]"#).array!.compactMap(\.object)
        var mine = RecordBag()
        mine.set("bodymetrics:2026-06-16", .object(JSONObject([("date", .string("2026-06-16")), ("weight", .number(80)), ("source", .string("manual"))])))
        let r = HealthMerge.merge(days: d, records: mine, day: day)
        XCTAssertEqual(r.weightSeen.map { JSONWriter.compact(.object($0)) }, #"{"checked":"2026-06-17","days":3,"latest":{"date":"2026-06-16","kg":81.2}}"#)
        XCTAssertNil(r.writes.first { $0.key == "bodymetrics:2026-06-16" })   // a day you saved yourself keeps
        XCTAssertEqual(HealthMerge.scaleNote(mine, seen: r.weightSeen, day: day),
                       "Apple Health has 81.2 kg on Tue 16 Jun, but you entered a weight for that day yourself, so yours is kept. Delete that entry to use the scale.")
        XCTAssertNil(HealthMerge.scaleNote(RecordBag(), seen: nil, day: day))
        XCTAssertTrue(HealthMerge.scaleNote(RecordBag(), seen: JSONObject([("checked", .string("2026-06-17")), ("days", .number(3)), ("latest", .null)]), day: day)!.hasPrefix("No weight came from Apple Health"))
        let fromHealth = HealthMerge.merge(days: d, records: RecordBag(), day: day)
        var bag = RecordBag(); for w in fromHealth.writes { bag.set(w.key, w.value!) }
        XCTAssertEqual(HealthMerge.scaleNote(bag, seen: fromHealth.weightSeen, day: day), "Scale: 81.2 kg on Tue 16 Jun, from Apple Health.")
        // VO2 max: read when health:vo2 is not from today, kept as it came.
        XCTAssertTrue(HealthMerge.vo2Due(bag, day: day))
        let s = [JSONObject([("date", .string("2026-05-01")), ("value", .number(44.3)), ("source", .string("Made-up Watch"))])]
        bag.set("health:vo2", HealthMerge.vo2Record(s, day: day))
        XCTAssertEqual(JSONWriter.compact(bag["health:vo2"]!), #"{"day":"2026-06-17","samples":[{"date":"2026-05-01","value":44.3,"source":"Made-up Watch"}]}"#)
        XCTAssertFalse(HealthMerge.vo2Due(bag, day: day))
    }
}

final class BodyMetricsTests: XCTestCase {
    func testBodyMetrics() {
        let r = RecoverFuelTests.records
        let l = BodyMetrics.latest(r, asOf: "2026-06-17")
        XCTAssertEqual(l?.string("date"), "2026-06-14")
        XCTAssertEqual(l?.number("bodyFat"), 23.8)
        XCTAssertEqual(BodyMetrics.note(r, today: "2026-06-17"), "Updated 14 Jun. Weight is logged in Build \u{203A} Weight.")
        XCTAssertNil(BodyMetrics.save(height: "", bodyFat: "", records: r, today: "2026-06-17"))
        let w = BodyMetrics.save(height: "170", bodyFat: "23.8", records: r, today: "2026-06-17")
        XCTAssertEqual(w?.value.map(JSONWriter.compact), "{\"date\":\"2026-06-17\",\"height\":170,\"weight\":\(JSONWriter.compact(l!["weight"]!)),\"bodyFat\":23.8}")
        XCTAssertEqual(r.string("settings:birthYear"), "1990")
    }
}

final class RecoverRecapTests: XCTestCase {
    func testRecap() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        let c = s.recap(.charge)!, sl = s.recap(.sleep)!
        XCTAssertEqual(c.rows.map(\.value), ["Training load balanced +7", "Sessions below your trend \u{2212}8"])
        XCTAssertEqual(c.tip, "A lighter week usually turns this around.")
        XCTAssertEqual(sl.rows.first?.value, "0 of 3")
    }
}

final class FuelMacroTests: XCTestCase {
    func testMacros() {
        let f = FuelScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(f.macros.note, "Target split")
        XCTAssertEqual(f.macros.parts.map(\.pct), [28, 47, 25])
        XCTAssertEqual(f.macros.parts.map(\.grams), ["140 g", "234 g", "56 g"])
        XCTAssertEqual(f.rows(hydration: false, more: true, health: false).map(\.title).suffix(2), ["Apple Health", "Your targets"])
        XCTAssertFalse(f.rows(hydration: false, more: true).map(\.title).contains("Apple Health"))
    }
}

final class MindTimerTests: XCTestCase {
    func testLog() {
        let w = MindTimer.log(10, src: "timer", records: RecordBag(), today: "2026-06-17", nowMs: 1)!
        XCTAssertEqual(w.key, "mind:2026-06-17")
        XCTAssertEqual(w.value?.object?.objects("sessions")?.first?.number("min"), 10)
        XCTAssertNil(MindTimer.log(0.4, src: "timer", records: RecordBag(), today: "2026-06-17", nowMs: 1))
        XCTAssertEqual(MindTimer.ended(0.5).line, "Under a minute, so not logged.")
        XCTAssertEqual(MindTimer.ended(1).line, "Logged 1 minute.")
        XCTAssertEqual(MindTimer.clock(61_000), "1:01")
    }
}
