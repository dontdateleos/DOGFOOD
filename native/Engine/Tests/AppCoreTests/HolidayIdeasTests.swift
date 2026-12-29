import XCTest
import StoreCore
@testable import Engine
@testable import AppCore

/* No gym for a few days, a run on a hot day, the week said once, and history from Hevy or Strong (made-up sample:
   today is Wednesday 17 June, full body; Friday an easy run, Saturday a match; full body on Mon 22 and Fri 26). */
final class HolidayIdeasTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    static let records = EaseOffTests.records
    private func after(_ w: [RecordWrite], _ r: RecordBag) -> RecordBag { var b = r; for x in w { b.set(x.key, x.value) }; return b }
    private func names(_ r: RecordBag, _ d: String) -> [String] { (r.object("weekplan:\(d):am")?.object("details")?.objects("exercises") ?? []).compactMap { $0.string("name") } }

    // MARK: no gym

    func testLiftDaysAreMadeFromWhatYouHaveAndTheRestStays() throws {
        for kit in NoGym.Kit.allCases {
            let o = NoGym.plan(kit, last: "2026-06-22", day: Self.day, records: Self.records, content: Self.content), r = after(o.outcome.writes, Self.records)
            XCTAssertEqual(o.days, ["2026-06-17", "2026-06-22"], kit.rawValue)
            XCTAssertEqual(o.lines, ["2 lift days become \(kit.words).", "Your gym sessions are back on Tuesday."])
            for d in o.days {
                let n = names(r, d)
                print(kit, d, names(Self.records, d), n)
                XCTAssertGreaterThanOrEqual(n.count, 3)
                XCTAssertEqual(Set(n).count, n.count, "no lift twice")
                for x in n { XCTAssertTrue(NoGym.works(x, kit, Self.content), x) }
                for e in r.object("weekplan:\(d):am")?.object("details")?.objects("exercises") ?? [] { XCTAssertNotNil(e.number("repLow")); XCTAssertNil(e.number("coachKg")) }
            }
            for k in ["weekplan:2026-06-19:am", "weekplan:2026-06-20:am", "weekplan:2026-06-26:am"] { XCTAssertEqual(r[k], Self.records[k], k) }
        }
    }
    func testASessionUnderWayStays() {
        let o = NoGym.plan(.nothing, last: "2026-06-19", day: Self.day, records: RecoverFuelTests.records, content: Self.content)
        XCTAssertEqual(o.days, [])
        XCTAssertTrue(o.lines[0].hasPrefix("Today\u{2019}s session is under way"), o.lines[0])
    }
    func testBackEarlyPutsBackWhatIsLeftAndItEndsByItself() throws {
        let r = after(NoGym.plan(.nothing, last: "2026-06-22", day: Self.day, records: Self.records, content: Self.content).outcome.writes, Self.records)
        XCTAssertEqual(NoGym.spell(day: Self.day, records: r)?.headline, "No gym until Tuesday")
        let thu = AppDay(today: "2026-06-18", nowMs: Self.day.nowMs + 864e5, timeZone: Self.day.timeZone)
        let b = after(try XCTUnwrap(NoGym.over(day: thu, records: r, content: Self.content)).writes, r)
        XCTAssertEqual(names(b, "2026-06-22"), names(Self.records, "2026-06-22"))
        XCTAssertNotEqual(names(b, "2026-06-17"), names(Self.records, "2026-06-17"), "a day gone by stays as it was done")
        XCTAssertNil(NoGym.spell(day: thu, records: b))
        let tue = AppDay(today: "2026-06-23", nowMs: Self.day.nowMs + 6 * 864e5, timeZone: Self.day.timeZone)
        XCTAssertNil(NoGym.spell(day: tue, records: r))
    }
    func testChangingItAgainStartsFromTheGymSessions() throws {
        let a = after(NoGym.plan(.nothing, last: "2026-06-22", day: Self.day, records: Self.records, content: Self.content).outcome.writes, Self.records)
        let b = after(NoGym.plan(.dumbbells, last: "2026-06-18", day: Self.day, records: a, content: Self.content).outcome.writes, a)
        XCTAssertEqual(names(b, "2026-06-22"), names(Self.records, "2026-06-22"), "shorter: the days after are back at the gym")
        let direct = after(NoGym.plan(.dumbbells, last: "2026-06-18", day: Self.day, records: Self.records, content: Self.content).outcome.writes, Self.records)
        XCTAssertEqual(names(b, "2026-06-17"), names(direct, "2026-06-17"))
        XCTAssertEqual(names(after(try XCTUnwrap(NoGym.over(day: Self.day, records: b, content: Self.content)).writes, b), "2026-06-17"), names(Self.records, "2026-06-17"))
    }
    func testDaysPlannedMeanwhileArePlannedWithoutAGym() {
        let r = after([(key: NoGym.key, value: .object(JSONObject([("kit", .string("nothing")), ("from", .string("2026-06-17")), ("back", .string("2026-06-22"))])))], Self.records)
        let p = PlanBridge.planner(r, content: Self.content, today: Self.day.today)
        // Circuits and mobility need no kit; the lifts are planned for the gym and made over when they are saved (below).
        XCTAssertTrue(p.equipmentPrefs(on: "2026-06-21", moves: true).bodyweightAll)
        XCTAssertTrue(p.equipmentPrefs(on: "2026-06-21").bodyweightMobility)
        XCTAssertFalse(p.equipmentPrefs(on: "2026-06-21").bodyweightAll)
        XCTAssertFalse(p.equipmentPrefs(on: "2026-06-22", moves: true).bodyweightAll)
    }

    // MARK: no gym and not feeling 100% at once

    /// Whichever began first, ending both in either order leaves the week as it was planned.
    func testTwoSpellsAtOnceComeOffInAnyOrder() throws {
        let days = ["2026-06-17", "2026-06-19", "2026-06-20", "2026-06-22", "2026-06-26"].map { "weekplan:\($0):am" }
        func gym(_ r: RecordBag) -> RecordBag { after(NoGym.plan(.nothing, last: "2026-06-22", day: Self.day, records: r, content: Self.content).outcome.writes, r) }
        func off(_ r: RecordBag) -> RecordBag { after(EaseOff.plan(.rundown, days: 6, day: Self.day, records: r, content: Self.content).writes, r) }
        func better(_ r: RecordBag) throws -> RecordBag { after(try XCTUnwrap(EaseOff.better(day: Self.day, records: r, content: Self.content)).writes, r) }
        func back(_ r: RecordBag) throws -> RecordBag { after(try XCTUnwrap(NoGym.over(day: Self.day, records: r, content: Self.content)).writes, r) }
        for (n, both) in [gym(off(Self.records)), off(gym(Self.records))].enumerated() {
            for (m, end) in [try back(better(both)), try better(back(both))].enumerated() {
                for k in days { XCTAssertEqual(end[k], Self.records[k], "\(k) begun \(n) ended \(m)") }
                XCTAssertNil(end[NoGym.key]); XCTAssertNil(end[EaseOff.key])
            }
            // One ended: the other still stands as it would alone.
            XCTAssertEqual(names(try better(both), "2026-06-17"), names(gym(Self.records), "2026-06-17"), "\(n)")
            XCTAssertNotNil(NoGym.spell(day: Self.day, records: try better(both)))
            XCTAssertNotNil(EaseOff.spell(day: Self.day, records: try back(both)))
            XCTAssertEqual(try back(both)[days[0]], off(Self.records)[days[0]], "\(n)")
        }
    }

    /// A session that lands on a no-gym day is made over and comes back; one that leaves is its gym self.
    func testSessionsThatMoveInAndOutOfTheSpell() throws {
        func put(_ w: [RecordWrite], _ r: RecordBag) -> RecordBag { after(NoGym.settled(w, day: Self.day, records: r, content: Self.content), r) }
        let a = after(NoGym.plan(.nothing, last: "2026-06-21", day: Self.day, records: Self.records, content: Self.content).outcome.writes, Self.records)
        let gym17 = names(Self.records, "2026-06-17"), gym22 = names(Self.records, "2026-06-22")
        XCTAssertEqual(names(a, "2026-06-22"), gym22)
        // The two days trade places.
        let x = a["weekplan:2026-06-17:am"], y = a["weekplan:2026-06-22:am"]
        let b = put([(key: "weekplan:2026-06-17:am", value: y), (key: "weekplan:2026-06-22:am", value: x)], a)
        XCTAssertEqual(names(b, "2026-06-22"), gym17, "past the spell: the gym session")
        for n in names(b, "2026-06-17") { XCTAssertTrue(NoGym.works(n, .nothing, Self.content), n) }
        // Undone: as it was.
        let u = put([(key: "weekplan:2026-06-17:am", value: x), (key: "weekplan:2026-06-22:am", value: y)], b)
        XCTAssertEqual(names(u, "2026-06-17"), names(a, "2026-06-17")); XCTAssertEqual(names(u, "2026-06-22"), gym22)
        for r in [b, u] {
            let end = after(try XCTUnwrap(NoGym.over(day: Self.day, records: r, content: Self.content)).writes, r)
            XCTAssertEqual(Set(names(end, "2026-06-17") + names(end, "2026-06-22")), Set(gym17 + gym22))
            XCTAssertFalse(end.object("weekplan:2026-06-17:am")?.object("details")?.bool(NoGym.mark) ?? false)
        }
        // Moved within the spell, it still comes back.
        let c = put([(key: "weekplan:2026-06-17:am", value: nil), (key: "weekplan:2026-06-18:am", value: x)], a)
        XCTAssertEqual(names(after(try XCTUnwrap(NoGym.over(day: Self.day, records: c, content: Self.content)).writes, c), "2026-06-18"), gym17)
        // One lift you put in yourself stays.
        var own = try XCTUnwrap(a.object("weekplan:2026-06-17:am")), d = try XCTUnwrap(own.object("details")), ex = try XCTUnwrap(d.objects("exercises"))
        ex[0]["name"] = .string("Back Squat"); d["exercises"] = .array(ex.map { .object($0) }); own["details"] = .object(d)
        XCTAssertTrue(names(put([(key: "weekplan:2026-06-17:am", value: .object(own))], a), "2026-06-17").contains("Back Squat"))
        // Cleared and made again while it lasts: nothing needs a gym, and the gym plan is there to go back to.
        var none = a
        for k in none.keys(prefix: "weekplan:") where k > "weekplan:2026-06-17" { none.set(k, nil) }
        let g = ProgramSetup(day: Self.day, records: none, content: Self.content).generate(day: Self.day, records: none, content: Self.content), n = after(g.writes, none)
        XCTAssertFalse(g.failed, g.message)
        let inside = n.keys(prefix: "weekplan:").filter { $0 >= "weekplan:2026-06-17" && $0 < "weekplan:2026-06-22" && n.object($0)?.string("type") == "strength" }
        XCTAssertFalse(inside.isEmpty)
        for k in inside { for l in names(n, String(k.split(separator: ":")[1])) { XCTAssertTrue(NoGym.works(l, .nothing, Self.content), "\(k) \(l)") } }
        let back = after(try XCTUnwrap(NoGym.over(day: Self.day, records: n, content: Self.content)).writes, n)
        XCTAssertTrue(inside.contains { k in names(back, String(k.split(separator: ":")[1])).contains { !NoGym.works($0, .nothing, Self.content) } })
    }

    /// Read again somewhere else, unreadable and foreign dates, help that isn't load, and names that only look alike.
    func testTheImportsOddCases() throws {
        let file = HistoryImport.demo(day: Self.day)
        let h = try HistoryImport(file, day: Self.day, records: RecordBag(), content: Self.content)
        XCTAssertEqual(h.count, 90)
        let r = after(h.save(day: Self.day, records: RecordBag(), content: Self.content).writes, RecordBag())
        for z in ["Europe/London", "America/New_York", "Pacific/Auckland", Self.day.timeZone.identifier] {
            let there = AppDay(today: Self.day.today, nowMs: Self.day.nowMs, timeZone: TimeZone(identifier: z)!)
            XCTAssertEqual(try HistoryImport(file, day: there, records: r, content: Self.content).count, 0, z)
        }
        let head = "title,start_time,end_time,exercise_title,set_type,weight_kg,reps\n"
        func read(_ rows: String) throws -> HistoryImport { try HistoryImport(head + rows, day: Self.day, records: Self.records, content: Self.content) }
        for d in ["28 mars 2024, 17:29", "28 Sept 2024, 17:29", "2024-03-28 5:29:11 PM", "28 ene 2024, 17:29"] { XCTAssertEqual(try read("A,\"\(d)\",,Deadlift (Barbell),normal,100,5\n").count, 1, d) }
        XCTAssertThrowsError(try read("A,sometime,,Deadlift (Barbell),normal,100,5\n")) { XCTAssertEqual($0 as? HistoryImport.Fault, .dates) }
        XCTAssertEqual(try read("A,sometime,,Deadlift (Barbell),normal,100,5\nB,2024-03-28 17:00:00,,Deadlift (Barbell),normal,100,5\n").undated, 1)
        let odd = try read("A,2024-03-28 17:00:00,,Squat (Bodyweight),normal,,20\nA,2024-03-28 17:00:00,,Pull Up (Assisted),normal,40,5\nA,2024-03-28 17:00:00,,Triceps Dip,normal,,8\nA,2024-03-28 17:00:00,,Push Up (Bodyweight),normal,,15\n")
        XCTAssertNil(odd.matched["Squat (Bodyweight)"]); XCTAssertNil(odd.matched["Pull Up (Assisted)"])
        XCTAssertEqual(odd.matched["Triceps Dip"], "Dip"); XCTAssertEqual(odd.matched["Push Up (Bodyweight)"], "Push-up")
        XCTAssertEqual(odd.sessions[0].lifts[1].sets[0].kg, 0)
        XCTAssertEqual(HistoryImport.minutes("1:05:00"), 65)
    }

    func testEveryLiftOfferedIsOneTheAppKnows() {
        for l in Array(NoGym.floor.values) + NoGym.extra.values.flatMap({ Array($0.values) }) {
            for n in l { XCTAssertTrue(n == "Floor Press" /* in the longer list, exercises.json */ || Self.content.libraryOrder.contains { Self.content.library[$0]?.name == n }, n) }
        }
        XCTAssertEqual(NoGym.ends(today: "2026-06-17").map(\.date), ["2026-06-19", "2026-06-21"])
        XCTAssertEqual(NoGym.ends(today: "2026-06-20").map(\.date), ["2026-06-21", "2026-06-28"])
        XCTAssertEqual(NoGym.ends(today: "2026-06-21").map(\.date), ["2026-06-26", "2026-06-28"])
    }

    // MARK: heat

    private func hot(_ d: String, _ f: (Int) -> Double) -> [HotRun.Hour] {
        var c = Calendar(identifier: .gregorian); c.timeZone = Self.day.timeZone
        let p = d.split(separator: "-").map { Int($0)! }, z = c.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!.timeIntervalSince1970 * 1000
        return (0..<24).map { .init(ms: z + Double($0) * 36e5, feels: f($0)) }
    }
    private func fri(_ h: Double) -> AppDay { AppDay(today: "2026-06-19", nowMs: hot("2026-06-19") { _ in 0 }[0].ms + h * 36e5, timeZone: Self.day.timeZone) }

    func testAHotRunIsOfferedASlowerPace() throws {
        let run = Self.records.object("weekplan:2026-06-19:am")!.object("details")!.number("targetPace")!
        let hours = hot("2026-06-19") { $0 >= 7 && $0 <= 19 ? 33 : 20 }
        let h = try XCTUnwrap(HotRun.find(day: fri(6), records: Self.records, hours: hours))
        XCTAssertTrue(h.kicker.hasPrefix("Feels like 33\u{00B0} at "), h.kicker)
        XCTAssertEqual(h.button, "Slow it to " + HealthMerge.pace(1, HotRun.slower(run, 0.08)))
        let r = after(h.slow(records: Self.records).writes, Self.records)
        XCTAssertEqual(r.object("weekplan:2026-06-19:am")!.object("details")!.number("targetPace")!, run * 1.08, accuracy: 0.05)
        XCTAssertNil(HotRun.find(day: fri(6), records: r, hours: hours), "asked once")
        XCTAssertNil(HotRun.find(day: fri(6), records: after(h.leave(records: Self.records).writes, Self.records), hours: hours))
        XCTAssertNil(HotRun.find(day: fri(6), records: Self.records, hours: hot("2026-06-19") { _ in 22 }))
        XCTAssertNil(HotRun.find(day: Self.day, records: Self.records, hours: hot("2026-06-17") { _ in 35 }), "no run today")
        XCTAssertEqual(HotRun.cooler([6: 20, 7: 21, 8: 28, 17: 33, 18: 30, 19: 25], now: 6, at: 17, feels: 33), "Cooler before 08:00")
        XCTAssertEqual(HotRun.cooler([12: 33, 17: 33, 18: 30, 19: 25], now: 12, at: 17, feels: 33), "Cooler after 19:00")
        XCTAssertEqual(HotRun.cooler([12: 33, 17: 33, 18: 30, 19: 29], now: 12, at: 17, feels: 33), "It stays hot all day")
    }

    // MARK: the week

    func testTheWeekIsSaidOnce() {
        let w = TrainWeek(day: Self.day, records: Self.records, content: Self.content), f = WeekFacts(w, day: Self.day, records: Self.records, content: Self.content)
        print(f)
        XCTAssertEqual(f.bars.count, 7)
        XCTAssertEqual(f.bars.map(\.letter).joined(), "MTWTFSS")
        XCTAssertEqual(f.done, w.workouts)
        XCTAssertEqual(f.bars.reduce(0) { $0 + $1.done }, Double(w.minutes), accuracy: 2)
        XCTAssertTrue(f.bars[4].planned > 0)
        XCTAssertTrue(f.line.hasSuffix(" left."), f.line)
        var none = RecordBag(); none.set("settings:units", nil)
        let e = WeekFacts(TrainWeek(day: Self.day, records: none, content: Self.content), day: Self.day, records: none, content: Self.content)
        XCTAssertEqual(e.line, "Nothing planned."); XCTAssertNil(e.last)
    }

    // MARK: history

    private func read(_ s: String, _ r: RecordBag = HolidayIdeasTests.records) throws -> HistoryImport { try HistoryImport(s, day: Self.day, records: r, content: Self.content) }

    func testHevysFileBecomesSessions() throws {
        var h = try read(HistoryImport.demo(day: Self.day))
        print(h.headline, h.span(today: Self.day.today, Self.day), h.matchLine, h.matched, h.near, h.unmatched)
        XCTAssertEqual(h.count, 90)
        XCTAssertEqual(h.unmatched, ["Pec Deck Thing"])
        XCTAssertEqual(h.matched["Bench Press (Barbell)"], "Bench Press")
        XCTAssertEqual(h.matched["Squat (Barbell)"], "Back Squat")
        h.match("Pec Deck Thing", to: "Pec Deck Fly")
        let o = h.save(day: Self.day, records: Self.records, content: Self.content), r = after(o.writes, Self.records)
        XCTAssertEqual(o.message, "90 sessions brought in")
        XCTAssertEqual(o.writes.filter { $0.key.hasPrefix("training:") }.count, 90)
        let s = try XCTUnwrap(o.writes.first?.value?.object)
        XCTAssertEqual(s.number("durationMin"), 55); XCTAssertEqual(s.string("workoutTag"), "push"); XCTAssertEqual(s.string("source"), "Hevy")
        let b = try XCTUnwrap(s.objects("exercises")?.first)
        XCTAssertEqual(b.number("weight"), 60); XCTAssertEqual(b.number("sets"), 3); XCTAssertEqual(b.string("exerciseId"), "bench_press"); XCTAssertEqual(b.number("volume"), 1440)
        XCTAssertNil(HealthWorkout.plan(key: "training:x", session: s, kg: 80), "never written to Apple Health again")
        // The same lift on two kinds of equipment stays two: their loads don't compare.
        let two = try read(HistoryImport.demo(day: Self.day) + "Pull,2026-05-01 17:30:00,2026-05-01 18:25:00,,\"Bicep Curl (Barbell)\",,,0,normal,30,10,,,\n")
        XCTAssertEqual(two.matched["Bicep Curl (Dumbbell)"], "Bicep Curl"); XCTAssertNil(two.matched["Bicep Curl (Barbell)"])
        // Twice is once; undo takes it all out again.
        XCTAssertEqual(try read(HistoryImport.demo(day: Self.day), r).count, 0)
        XCTAssertEqual(after(o.undo, r).keys, Self.records.keys)
    }
    func testStrongsFileAndItsOddRows() throws {
        let s = """
        Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE
        2025-03-04 18:00:00,"Upper, heavy",1h 5m,"Bench Press (Barbell)",W,20.0,10,0,0,"","",
        2025-03-04 18:00:00,"Upper, heavy",1h 5m,"Bench Press (Barbell)",1,80.0,5,0,0,"a ""good"" one\nand slow","",
        2025-03-04 18:00:00,"Upper, heavy",1h 5m,"Bench Press (Barbell)",F,"82,5",4,0,0,"","",
        2025-03-04 18:00:00,"Upper, heavy",1h 5m,"Bench Press (Barbell)",Rest Timer,0,0,0,90,"","",
        2025-03-04 18:00:00,"Upper, heavy",1h 5m,"Plank",1,0,0,0,45,"","",
        2025-03-04 18:00:00,"Upper, heavy",1h 5m,"Running (Treadmill)",1,0,0,3,1200,"","",
        2099-01-01 18:00:00,Later,10m,"Plank",1,0,0,0,45,"","",
        """
        let h = try read(s)
        XCTAssertEqual(h.source, .strong); XCTAssertEqual(h.count, 1); XCTAssertEqual(h.cardio, 1); XCTAssertTrue(h.unitGuessed)
        XCTAssertEqual(h.leftOut, "1 cardio entry is left out."); XCTAssertEqual(h.span(today: Self.day.today, Self.day), "March 2025.")
        let x = try XCTUnwrap(h.save(day: Self.day, records: Self.records, content: Self.content).writes.first?.value?.object)
        XCTAssertEqual(x.string("planName"), "Upper, heavy"); XCTAssertEqual(x.number("durationMin"), 65)
        let e = try XCTUnwrap(x.objects("exercises"))
        XCTAssertEqual(e[0].number("sets"), 2); XCTAssertEqual(e[0].number("weight"), 82.5); XCTAssertEqual(e[0].string("setTypes"), "nf")
        XCTAssertEqual(e[1].number("reps"), 45)
        // Pounds: your units when the file doesn't say, the file's when it does.
        var lb = Self.records; lb.set("settings:units", .object(JSONObject([("w", .string("lb"))])))
        XCTAssertEqual(try read(s, lb).sessions[0].lifts[0].sets[0].kg, 36.29, accuracy: 0.01)
        XCTAssertEqual(try read(s.replacingOccurrences(of: ",Weight,", with: ",Weight (kg),"), lb).sessions[0].lifts[0].sets[0].kg, 80)
        XCTAssertThrowsError(try read("a,b\n1,2")) { XCTAssertEqual($0 as? HistoryImport.Fault, .notOne) }
        XCTAssertThrowsError(try read("title,start_time,exercise_title\n")) { XCTAssertEqual($0 as? HistoryImport.Fault, .empty) }
        XCTAssertNotNil(HistoryImport.date("28 Apr 2024, 17:05", Self.day.timeZone)); XCTAssertEqual(HistoryImport.minutes("3900"), 65)
    }
    func testBroughtInSessionsGiveBestsAndStartingWeights() throws {
        let r = after(try read(HistoryImport.demo(day: Self.day), RecordBag()).save(day: Self.day, records: RecordBag(), content: Self.content).writes, RecordBag())
        let h = TrackHistory(day: Self.day, records: r, content: Self.content)
        XCTAssertGreaterThan(h.prs.count, 0); XCTAssertGreaterThan(h.workouts, 20)
        var plan = r
        plan.set("weekplan:2026-06-17:am", .object(JSONObject([("type", .string("strength")), ("details", .object(JSONObject([("workoutTag", .string("push")), ("exercises", .array([.object(JSONObject([("name", .string("Bench Press")), ("sets", .number(3)), ("repLow", .number(6)), ("repHigh", .number(8))]))]))])))])))
        let t = Today(day: Self.day, records: plan, content: Self.content)
        XCTAssertGreaterThan(t.suggestion(t.plannedExercises[0], focusKey: nil).history.count, 0)
    }
}
