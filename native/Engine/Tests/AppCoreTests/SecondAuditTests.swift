import XCTest
import StoreCore
@testable import AppCore
@testable import Engine

/// The faults found by going over everything again (December 2026): two phones, Health, food and flights.
final class SecondAuditTests: XCTestCase {
    static let brisbane = TimeZone(identifier: "Australia/Brisbane")!
    static func at(_ s: String, zone: TimeZone = SecondAuditTests.brisbane) -> AppDay {
        let f = ISO8601DateFormatter(); f.timeZone = zone; f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime]
        return AppDay.current(f.date(from: s)!, timeZone: zone)
    }
    let day = SecondAuditTests.at("2026-06-17T15:00:00")
    let t = "2026-06-17"
    func o(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    func bag(_ kv: [String: String]) -> RecordBag { var b = RecordBag(); for (k, v) in kv { b.set(k, o(v)) }; return b }

    // MARK: two phones

    func testADayOnTwoPhonesKeepsBothMeals() {
        let a = o(#"{"meals":[{"n":"Eggs","cal":200,"t":1},{"n":"Toast","cal":100,"t":3}],"water":500}"#)
        let b = o(#"{"meals":[{"n":"Eggs","cal":200,"t":1},{"n":"Apple","cal":80,"t":2}],"water":750}"#)
        let j = CloudBackup.joined(a, b, firstNewer: true)!.object!
        XCTAssertEqual(j.objects("meals")!.map { $0.string("n")! }, ["Eggs", "Apple", "Toast"])
        XCTAssertEqual(j.number("water"), 750)
        // The morning: the newer copy's own fields, the other's where it has none.
        let m = CloudBackup.joined(o(#"{"feel":4,"soreness":null}"#), o(#"{"feel":2,"soreness":3,"durationHrs":7.5}"#), firstNewer: true)!.object!
        XCTAssertEqual(m.number("feel"), 4); XCTAssertEqual(m.number("soreness"), 3); XCTAssertEqual(m.number("durationHrs"), 7.5)
        XCTAssertNil(CloudBackup.joined(.string("x"), a, firstNewer: true))
        XCTAssertTrue(CloudBackup.joins("fuel:2026-06-17")); XCTAssertFalse(CloudBackup.joins("training:2026-06-17:1"))
    }

    /// The whole pass, phone and account: both changed the day, both are kept once; a meal deleted here is not
    /// brought back by the account's copy of what this phone sent.
    func testAPullJoinsADayBothChanged() {
        let k = "fuel:\(t)", now = day.nowMs
        func row(_ s: String, _ ms: Double) -> CloudBackup.Row { .init(k: k, v: s, deleted: false, updatedAt: CloudBackup.iso(ms), syncedAt: "a") }
        let base = #"{"meals":[{"n":"Eggs","cal":200,"t":1}],"water":0}"#
        var st = CloudBackup.State()
        _ = st.pull([row(base, now - 90_000)], records: RecordBag(), nowMs: now - 80_000)
        let mine = bag([k: #"{"meals":[{"n":"Eggs","cal":200,"t":1},{"n":"Toast","cal":100,"t":3}],"water":250}"#])
        st.note([k], before: bag([k: base]), after: mine, nowMs: now - 60_000)
        let theirs = row(#"{"meals":[{"n":"Eggs","cal":200,"t":1},{"n":"Apple","cal":80,"t":2}],"water":0}"#, now - 30_000)
        let w = st.pull([theirs], records: mine, nowMs: now)
        XCTAssertEqual(w.first?.value?.object?.objects("meals")?.map { $0.string("n")! }, ["Eggs", "Apple", "Toast"])
        XCTAssertGreaterThan(st.ts[k]!.ms, now - 30_000)          // so it goes up again
        let both = bag([k: JSONWriter.compact(w[0].value!)])
        XCTAssertEqual(st.dirtyRows(both, uid: "u", nowMs: now).count, 1)
        // Toast deleted here; then our own row comes back down: it stays deleted.
        let sent = st.ts[k]!.ms, less = bag([k: theirs.v!])
        st.note([k], before: both, after: less, nowMs: now + 60_000)
        XCTAssertTrue(st.pull([row(JSONWriter.compact(w[0].value!), sent)], records: less, nowMs: now + 61_000).isEmpty)
    }

    func testUndoingARestoreKeepsWhatCameAfter() {
        let snap = BackupFile(entries: JSONObject([("training:2026-06-10:1", o(#"{"type":"run"}"#))]))
        let now = bag(["training:2026-06-12:2": #"{"type":"strength"}"#, "training:2026-06-17:3": #"{"type":"run"}"#])
        let w = RestoreUndo.writes(current: now, snapshot: snap, since: { $0 == "training:2026-06-17:3" })
        XCTAssertEqual(w.map(\.key).sorted(), ["training:2026-06-10:1", "training:2026-06-12:2"])
    }

    func testAWeighInFromTheCoachIsYours() {
        XCTAssertEqual(PersonalSync.kg(o(#"{"type":"bodyweight","value":10}"#).object), 10)
        XCTAssertNil(PersonalSync.kg(o(#"{"type":"bodyweight"}"#).object))
        XCTAssertNil(PersonalSync.kg(o(#"{"type":"rpe","value":8}"#).object))
    }

    // MARK: Health

    let h = 3600.0
    func testANapAloneIsNotTheNight() {
        let nap = [(13 * h, 14 * h)]
        XCTAssertTrue(HealthMerge.night(nap).isEmpty)
        XCTAssertEqual(HealthMerge.naps(nap).count, 1)
        XCTAssertEqual(HealthMerge.night([(11 * h, 17 * h)]).count, 1)          // after a night shift it is
        XCTAssertEqual(HealthMerge.night([(1 * h, 3 * h)]).count, 1)            // a short night still is one
    }
    func run(_ start: String, _ min: Double, km: Double? = nil) -> String {
        "{\"start\":\"\(start)\",\"durationMin\":\(min),\"source\":\"Watch\"" + (km.map { ",\"distanceKm\":\($0)" } ?? "") + "}"
    }
    func merged(_ runs: [String], _ b: RecordBag) -> RecordBag {
        var out = b
        let d = o("{\"date\":\"\(t)\",\"activeCalories\":300,\"runs\":[" + runs.joined(separator: ",") + "]}").object!
        for w in HealthMerge.merge(days: [d], records: b, day: day).writes { out.set(w.key, w.value) }
        return out
    }
    func runs(_ b: RecordBag) -> [JSONObject] { b.keys(prefix: "training:\(t):").compactMap { b.object($0) }.sorted { ($0.number("timestamp") ?? 0) < ($1.number("timestamp") ?? 0) } }

    func testARunWhoseStartMovedIsTheSameRun() {
        let once = merged([run("2026-06-16T20:00:00Z", 40, km: 7)], RecordBag())
        XCTAssertEqual(runs(once).count, 1)
        XCTAssertEqual(runs(merged([run("2026-06-16T20:00:08Z", 41, km: 7)], once)).count, 1)
        XCTAssertEqual(runs(merged([run("2026-06-16T20:00:00Z", 40, km: 7), run("2026-06-17T04:00:00Z", 40, km: 7)], once)).count, 2)
        // Deleted here: it does not come back seconds later.
        var gone = RecordBag()
        gone.set(HealthMerge.removedKey, o(#"{"starts":["2026-06-16T20:00:00Z"]}"#))
        XCTAssertEqual(runs(merged([run("2026-06-16T20:00:08Z", 40, km: 7)], gone)).count, 0)
    }
    func testATypedRunIsMatchedByItsDistance() {
        let b = bag(["training:\(t):5": #"{"date":"2026-06-17","type":"run","slot":"am","timestamp":5,"distanceKm":8,"durationMin":60}"#])
        XCTAssertEqual(runs(merged([run("2026-06-16T20:00:00Z", 44, km: 8.1)], b)).count, 1)
        XCTAssertEqual(runs(merged([run("2026-06-16T20:00:00Z", 44, km: 4)], b)).count, 2)
    }
    func testEachRunTakesThePlannedOneOfItsHalf() {
        let b = bag(["weekplan:\(t):am": #"{"type":"run","details":{"runType":"easy"}}"#, "weekplan:\(t):pm": #"{"type":"run","details":{"runType":"tempo"}}"#])
        let r = runs(merged([run("2026-06-16T20:00:00Z", 40, km: 7), run("2026-06-17T04:00:00Z", 25, km: 5)], b))
        XCTAssertEqual(r.map { $0.string("slot") }, ["am", "pm"]); XCTAssertEqual(r.map { $0.string("runType") }, ["easy", "tempo"])
    }
    func testAWorkoutDeletedInHealthGoesHereToo() {
        let b = bag(["entry:\(t)": #"{"appleWorkouts":[{"start":"2026-06-16T20:00:00Z","durationMin":30,"kind":"cycling"}]}"#])
        func after(_ s: String) -> JSONValue? {
            HealthMerge.merge(days: [o(s).object!], records: b, day: day).writes.first { $0.key == "entry:\(t)" }?.value ?? b["entry:\(t)"]
        }
        XCTAssertNil(after("{\"date\":\"\(t)\",\"activeCalories\":300,\"workouts\":[]}")?.object?["appleWorkouts"])
        XCTAssertNotNil(after("{\"date\":\"\(t)\",\"activeCalories\":300}")?.object?["appleWorkouts"])      // not read
        XCTAssertNotNil(after("{\"date\":\"\(t)\",\"workouts\":[]}")?.object?["appleWorkouts"])             // Health shows this phone nothing
    }

    // MARK: Fuel

    func testUndoTakesBackOnlyItsOwn() {
        let was = o(#"{"meals":[{"n":"Eggs","cal":200}],"water":500}"#)
        let wrote = o(#"{"meals":[{"n":"Eggs","cal":200},{"n":"Toast","cal":100}],"water":500}"#)
        let now = o(#"{"meals":[{"n":"Eggs","cal":200},{"n":"Toast","cal":100},{"n":"Apple","cal":80}],"water":750}"#)
        let r = FuelUndo.write("fuel:x", was: was, wrote: wrote, now: now).value!.object!
        XCTAssertEqual(r.objects("meals")!.map { $0.string("n")! }, ["Eggs", "Apple"]); XCTAssertEqual(r.number("water"), 750)
        // Nothing since: the record as it was, none if there was none.
        XCTAssertNil(FuelUndo.write("fuel:x", was: nil, wrote: wrote, now: wrote).value)
        // A changed meal goes back to what it was; a glass comes off.
        let e = FuelUndo.write("fuel:x", was: was, wrote: o(#"{"meals":[{"n":"Eggs","cal":300}],"water":750}"#), now: o(#"{"meals":[{"n":"Eggs","cal":300},{"n":"Apple","cal":80}],"water":1000}"#)).value!.object!
        XCTAssertEqual(e.objects("meals")!.map { $0.number("cal")! }, [200, 80]); XCTAssertEqual(e.number("water"), 750)
    }

    func testATypedFoodIsFoundInTheLongList() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Resources/foods.json")
        let list = FoodList(json: try Data(contentsOf: url))
        XCTAssertGreaterThan(list.foods.count, 3000)
        func item(_ s: String) -> FoodLine.Item? { FoodLine(s, list: list).items.first }
        for w in ["lasagne", "muesli bar", "2 chicken nuggets", "fried rice", "paella"] { XCTAssertNotNil(item(w)?.name, w) }
        for w in ["pie", "soup", "nuggets", "blorp"] { XCTAssertNil(item(w)?.name, w) }      // could be many things: asked instead
        XCTAssertEqual(item("lasagne")!.cal, 149 * 2.6, accuracy: 60)
        XCTAssertNil(FoodLine("lasagne").items.first?.name)
        for f in list.foods where f.top == true { if let s = list.sure(FoodList.words(f.name)) { XCTAssertEqual(s.kcal, f.kcal, accuracy: max(20, f.kcal * 0.35), f.name) } }
    }
    func testAFoodLoggedTodayIsKnown() {
        let m = MealSheet(day: day, records: bag(["fuel:\(t)": #"{"meals":[{"n":"Blorp","cal":321}]}"#, "fuel:2026-02-01": #"{"meals":[{"n":"Zib","cal":50}]}"#]))
        XCTAssertEqual(FoodLine("blorp, zib", own: m.known).items.map(\.cal), [321, 50])
    }
    func testAStretchDoesNotTakeTheRunOffFuel() {
        let plan = "weekplan:\(t):am", run = #"{"type":"run","details":{"runType":"long","distanceKm":18}}"#
        func types(_ s: String) -> [String] {
            Pillars(day: day, records: bag([plan: run, "training:\(t):1": s]), content: TrackPagesTests.content).daySessions(t).map(\.type)
        }
        XCTAssertEqual(types(#"{"date":"2026-06-17","type":"mobility","slot":"am","durationMin":10,"timestamp":1}"#), ["mobility", "run"])
        XCTAssertEqual(types(#"{"date":"2026-06-17","type":"run","slot":"am","durationMin":50,"timestamp":1}"#), ["run"])
        XCTAssertEqual(types(#"{"date":"2026-06-17","type":"strength","slot":"am","durationMin":50,"timestamp":1}"#), ["strength"])
    }

    // MARK: flights and clocks

    func testFlightsOverTheDateLine() {
        func lands(_ home: String, _ zone: String) -> String {
            FlightPlan(.init(zone: zone, home: home, depart: "2026-06-20", made: "2026-06-17"), today: "2026-06-17", usualBed: "22:30").arrive
        }
        XCTAssertEqual(lands("Australia/Brisbane", "America/Los_Angeles"), "2026-06-20")
        XCTAssertEqual(lands("America/Los_Angeles", "Australia/Brisbane"), "2026-06-22")
        XCTAssertEqual(lands("Australia/Brisbane", "Europe/London"), "2026-06-21")
        XCTAssertEqual(lands("Australia/Brisbane", "Asia/Tokyo"), FlightPlan(.init(zone: "Asia/Tokyo", home: "Australia/Brisbane", depart: "2026-06-20", made: "2026-06-17"), today: "2026-06-17", usualBed: nil).arrive)
    }
    func testOneBedtimeWithAFlightPlan() {
        let b = bag([FlightPlan.key: #"{"zone":"Europe/London","home":"Australia/Brisbane","depart":"2026-06-19","made":"2026-06-17"}"#])
        let s = RecoverScreen(day: day, records: b, content: TrackPagesTests.content)
        XCTAssertNotNil(s.flight?.tonightBed); XCTAssertEqual(s.plan.bed, s.flight?.tonightBed)
        XCTAssertEqual(FlightPlan.tonight(b, day: day, otherwise: s.usualBed), s.plan.bed)
    }
    func testTheMorningReminder() {
        let syd = TimeZone(identifier: "Australia/Sydney")!, d = Self.at("2026-10-03T12:00:00", zone: syd)      // clocks go forward on the 4th
        let b = bag(["settings:workoutReminders": "true", "weekplan:2026-10-04:am": #"{"type":"run","details":{}}"#])
        let n = ReminderTimes.workouts(b, day: d)
        XCTAssertEqual(n.count, 1); XCTAssertEqual(AppDay.current(Date(timeIntervalSince1970: n[0].atMs / 1000), timeZone: syd).hour, 7)
        // A flow after midnight does not cancel the run's reminder.
        let early = Self.at("2026-06-17T00:30:00")
        let c = bag(["settings:workoutReminders": "true", "weekplan:\(t):am": #"{"type":"run","details":{}}"#, "training:\(t):1": #"{"type":"mobility","date":"2026-06-17"}"#])
        XCTAssertEqual(ReminderTimes.workouts(c, day: early).count, 1)
    }
}

/// What the screens showed (29 December 2026).
final class ScreenWordsTests: XCTestCase {
    func testNothingOnTheHandsBeforeARun() {
        for i in 0..<14 {
            let areas = ["ankles", "calves"]
            let web = Warmup.groundWarmupFor([], "easy", [], i, [], areas, band: "mid")
            let ours = Warmup.groundWarmupFor([], "easy", [], i, [], areas, band: "mid", runsOnFeet: true)
            XCTAssertFalse((ours.move + ours.prime).contains { ["wristPrep", "bearCrawl", "walkOut", "frogHop", "hover"].contains($0.key) }, "\(i)")
            XCTAssertFalse(ours.move.isEmpty)
            XCTAssertFalse(web.move.isEmpty)
        }
        // A lift day keeps them.
        let bench = Warmup.groundWarmupFor(["Bench Press"], nil, [], 0, [], [], band: "mid", runsOnFeet: true)
        XCTAssertTrue(bench.move.contains { $0.key == "wristPrep" })
    }
}
