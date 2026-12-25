import XCTest
import Engine
import StoreCore
@testable import AppCore

/* Progress's group of four: a muscle's lifts, the Weight page, the Running page, and the first
   screen's units (docs/swift/PROGRESS-AUDIT.md). Made-up records only. */
final class ProgressGroupTests: XCTestCase {
    static let content = PlanTabTests.content, day = PlanTabTests.day     // Wednesday 17 June 2026
    static func bag(_ l: [(String, String)]) -> RecordBag { PlanTabTests.bag(Dictionary(uniqueKeysWithValues: l)) }
    static func weigh(_ d: String, _ kg: Double, _ more: String = "") -> (String, String) {
        ("bodymetrics:\(d)", "{\"date\":\"\(d)\",\"height\":180,\"weight\":\(kg),\"bodyFat\":null\(more)}")
    }
    static func run(_ ago: Int, km: Double, min: Double, hr: Double? = nil, type: String = "easy") -> (String, String) {
        let d = Day.shift(day.today, -ago)
        return ("training:\(d):\(1000 - ago)", "{\"date\":\"\(d)\",\"timestamp\":\(1000 - ago),\"type\":\"run\",\"runType\":\"\(type)\",\"distanceKm\":\(km),\"durationMin\":\(min)\(hr.map { ",\"avgHR\":\($0)" } ?? "")}")
    }

    // MARK: G, a muscle's lifts

    func testAMusclesLiftsAddUpToItsTotal() {
        func ex(_ n: String, _ w: String, _ r: String) -> String { ProgressTabTests.ex(n, w, r) }
        func lift(_ d: String, _ ts: Int, _ exs: String) -> (String, String) { ProgressTabTests.lift(d, ts, exs) }
        let b = Self.bag([
            lift("2026-06-15", 1, [ex("Bench Press", "80,80,80", "5,5,5"), ex("Incline Dumbbell Press", "24,24,24", "8,8,8"), ex("Overhead Press", "40,40", "6,6")].joined(separator: ",")),
            lift("2026-06-17", 2, [ex("Bench Press", "80,80,80", "5,5,5"), ex("Dips", "0,0,0", "8,8,8"), ex("Barbell Row", "60,60,60", "8,8,8")].joined(separator: ",")),
            // Outside the seven days: counted as trained, not in the week.
            lift("2026-06-01", 3, ex("Push Up", "0,0", "12,12"))])
        let m = MusclesScreen(day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(m.rows.isEmpty)
        for r in m.rows {
            XCTAssertEqual(r.lifts.reduce(0) { $0 + $1.setsValue }, r.setsValue, accuracy: 1e-9, r.area)
            XCTAssertEqual(r.lifts.map(\.setsValue), r.lifts.map(\.setsValue).sorted(by: >), r.area)
            XCTAssertFalse(r.lifts.contains { $0.name == "Push Up" })
        }
        let chest = m.rows.first { $0.area == "chest" }!
        XCTAssertEqual(chest.lifts.first?.name, "Bench Press")
        XCTAssertEqual(chest.lifts.first?.sets, "6 sets")
        XCTAssertEqual(chest.lifts.first?.key, TrackSessions.liftKey("Bench Press"))
        // Half a set for a helper, a quarter for a small one, shown as the total shows it.
        let all: [MusclesScreen.Lift] = m.rows.flatMap { $0.lifts }
        let halves = all.filter { $0.setsValue != $0.setsValue.rounded() }
        XCTAssertFalse(halves.isEmpty)
        for h in halves { XCTAssertTrue([".5 sets", ".25 sets", ".75 sets"].contains { h.sets.hasSuffix($0) }, h.sets) }
    }

    func testOneSetIsASet() {
        let b = Self.bag([ProgressTabTests.lift("2026-06-16", 1, ProgressTabTests.ex("Bench Press", "100", "1"))])
        let chest = MusclesScreen(day: Self.day, records: b, content: Self.content).rows.first { $0.area == "chest" }!
        XCTAssertEqual(chest.lifts.map(\.sets), ["1 set"])
    }

    // MARK: F, the Weight page

    func testTheSevenDayAverageHasOneDefinition() {
        let pts: [WeightTrend.Point] = [("2026-06-01", 80), ("2026-06-05", 79), ("2026-06-07", 78), ("2026-06-08", 77), ("2026-06-16", 76)]
        let roll = WeightTrend.rolling(pts)
        XCTAssertEqual(roll.map(\.date), pts.map(\.date))
        for (i, p) in pts.enumerated() { XCTAssertEqual(roll[i].weight, WeightTrend.average(pts, on: p.date)!, accuracy: 1e-9) }
        XCTAssertEqual(roll[2].weight, 79, accuracy: 1e-9)          // 1, 5 and 7 June
        XCTAssertEqual(roll[3].weight, 78, accuracy: 1e-9)          // 5, 7 and 8 June: the 1st is eight days back
        XCTAssertEqual(roll[4].weight, 76, accuracy: 1e-9)
        XCTAssertNil(WeightTrend.average(pts, on: "2026-06-15"))
        let n = WeightTrend.now(pts, on: "2026-06-15")!
        XCTAssertEqual(n.value, 78, accuracy: 1e-9); XCTAssertFalse(n.thisWeek); XCTAssertEqual(n.date, "2026-06-08")
        XCTAssertNil(WeightTrend.now(pts, on: "2026-05-31"))
    }

    static let month: [(String, String)] = (0..<30).filter { $0 % 3 != 1 }.map { weigh(Day.shift(day.today, -$0), 78.0 + Double($0) * 0.05) }

    func testWeightPageLeadsWithThisWeeksAverageAndPlansTileSaysTheSame() {
        let b = Self.bag(Self.month)
        let p = WeightPage(day: Self.day, records: b, content: Self.content, range: .m3)
        // Days 0, 2, 3, 5, 6 back: 78 + 0.05 × 3.2.
        XCTAssertEqual(p.figure, "78.2"); XCTAssertEqual(p.unit, "kg")
        XCTAssertEqual(p.line, "Your average this week. Down 0.3 a week.")
        func planTile(_ r: RecordBag) -> PlanTiles.Tile { PlanTiles.weightTile(Pillars.weighIns(r), units: Units(r), today: Self.day.today) }
        let tile = planTile(b)
        XCTAssertEqual(tile.label, "Weight trend"); XCTAssertEqual(tile.value, p.figure)
        // The slope is WeightGuidance's.
        XCTAssertEqual(WeightGuidance(day: Self.day, records: b, content: Self.content).perWeek!, -0.35, accuracy: 0.01)
        // In pounds too.
        var lb = b; lb.set("settings:units", try! JSONParser.parse(#"{"w":"lb","d":"km"}"#))
        let pl = WeightPage(day: Self.day, records: lb, content: Self.content, range: .m3)
        XCTAssertEqual(pl.figure, planTile(lb).value)
        XCTAssertEqual(pl.unit, "lb"); XCTAssertEqual(pl.line, "Your average this week. Down 0.8 a week.")
        XCTAssertTrue(pl.rows[0].value.hasSuffix(" lb"))
    }

    func testWeightPageRangesDotsAndRows() {
        var list = Self.month
        list.append(Self.weigh("2026-03-01", 82)); list.append(Self.weigh("2025-05-01", 85))
        let b = Self.bag(list)
        func page(_ r: WeightPage.Range) -> WeightPage { WeightPage(day: Self.day, records: b, content: Self.content, range: r) }
        XCTAssertEqual(page(.m1).points.count, 20); XCTAssertEqual(page(.m3).points.count, 20)
        XCTAssertEqual(page(.y1).points.count, 21); XCTAssertEqual(page(.all).points.count, 22)
        let p = page(.all)
        // Newest first, today named, another year dated.
        XCTAssertEqual(p.rows.first?.label, "Today"); XCTAssertEqual(p.rows.first?.value, "78.0 kg"); XCTAssertEqual(p.rows.first?.key, "bodymetrics:2026-06-17")
        XCTAssertEqual(p.rows[1].label, "Mon 15 Jun")
        XCTAssertEqual(p.rows.last?.label, "Thu 1 May 2025")
        // The chart: one dot and one point of the line a weigh-in, left to right, inside the box.
        XCTAssertEqual(p.dots.count, 22); XCTAssertEqual(p.smooth.count, 22)
        XCTAssertEqual(p.dots.first?.x, 0); XCTAssertEqual(p.dots.last?.x, 1)
        XCTAssertEqual(p.dots.map(\.x), p.dots.map(\.x).sorted())
        XCTAssertTrue((p.dots + p.smooth).allSatisfy { (0...1).contains($0.y) && (0...1).contains($0.x) })
        // The line is the seven-day average on each day.
        let m1 = page(.m1), last = m1.points.last!
        XCTAssertEqual(last.average, 78.16, accuracy: 1e-9); XCTAssertEqual(last.value, 78)
        XCTAssertEqual(last.tip, "17 Jun \u{00B7} 78.0 kg")
        XCTAssertEqual(p.points.first?.tip, "1 May 2025 \u{00B7} 85.0 kg")
        XCTAssertEqual(m1.labels.count, 3); XCTAssertEqual(m1.labels.last, "17 Jun")
        // A tap finds the nearest weigh-in.
        XCTAssertEqual(m1.nearest(1.2), 19); XCTAssertEqual(m1.nearest(-1), 0)
        XCTAssertEqual(m1.nearest(m1.dots[7].x + 0.001), 7)
        XCTAssertTrue(m1.spoken.hasPrefix("Weight, 19 May to 17 Jun, 20 weigh-ins."))
    }

    func testWeightPageWithLittleOrNothing() {
        let none = WeightPage(day: Self.day, records: Self.bag([]), content: Self.content, range: .m3)
        XCTAssertNil(none.figure); XCTAssertNotNil(none.empty); XCTAssertTrue(none.rows.isEmpty); XCTAssertNil(none.nearest(0.5))
        let old = WeightPage(day: Self.day, records: Self.bag([Self.weigh("2026-01-05", 80)]), content: Self.content, range: .m1)
        XCTAssertEqual(old.figure, "80.0"); XCTAssertEqual(old.line, "Your last average, from 5 Jan.")
        XCTAssertEqual(old.empty, "No weigh-ins in this range."); XCTAssertTrue(old.dots.isEmpty)
        let one = WeightPage(day: Self.day, records: Self.bag([Self.weigh("2026-06-17", 80)]), content: Self.content, range: .m1)
        XCTAssertEqual(one.dots.count, 1); XCTAssertEqual(one.nearest(0), 0); XCTAssertEqual(one.line, "Your average this week.")
        XCTAssertEqual(one.labels, ["17 Jun"])
    }

    func testRemovingAWeighInKeepsTheRestAndHealthLeavesItAlone() {
        let key = "bodymetrics:2026-06-16"
        let b = Self.bag([Self.weigh("2026-06-10", 80), ("bodymetrics:2026-06-16", #"{"date":"2026-06-16","height":180,"weight":79.4,"bodyFat":18.2,"source":"Apple Health"}"#)])
        let w = WeightPage.removing(key, records: b)!
        var after = b; after.set(w.key, w.value)
        XCTAssertEqual(Pillars.weighIns(after).points.map(\.date), ["2026-06-10"])
        XCTAssertEqual(after.object(key)?.number("bodyFat"), 18.2); XCTAssertEqual(after.object(key)?.number("height"), 180)
        XCTAssertEqual(WeightPage(day: Self.day, records: after, content: Self.content, range: .m3).rows.map(\.date), ["2026-06-10"])
        // Apple Health still has the reading: it does not come back.
        let health = [try! JSONParser.parse(#"{"date":"2026-06-16","weightKg":79.4}"#).object!]
        let m = HealthMerge.merge(days: health, records: after, day: Self.day)
        XCTAssertFalse(m.writes.contains { $0.key == key })
        // Before it was removed it would have been taken.
        var fresh = b; fresh.set(key, nil)
        XCTAssertTrue(HealthMerge.merge(days: health, records: fresh, day: Self.day).writes.contains { $0.key == key })
        // Undo is the record as it was.
        var undone = after; undone.set(key, b[key])
        XCTAssertEqual(Pillars.weighIns(undone).points.count, 2)
        // Saving your height that day keeps it removed; weighing in again that day is a weigh-in.
        var today = Self.bag([Self.weigh("2026-06-17", 79)])
        let t = WeightPage.removing("bodymetrics:2026-06-17", records: today)!; today.set(t.key, t.value)
        let h = BodyMetrics.save(height: "181", bodyFat: "", records: today, today: "2026-06-17")!
        XCTAssertEqual(h.value?.object?.bool(WeightPage.removedFlag), true)
        let again = WeightGuidance.save(78.8, day: Self.day, records: today)
        XCTAssertNil(again.value.object?.bool(WeightPage.removedFlag))
        XCTAssertNil(WeightPage.removing("training:2026-06-17:1", records: today))
    }

    // MARK: S, the Running page

    func testEasyPaceAtTheSameHeartRate() {
        // Eight runs at 140 getting 2 s a km quicker each: 360 down to 346.
        var list = (0..<8).map { i in Self.run(49 - i * 7, km: 5, min: Double(360 - i * 2) * 5 / 60, hr: 140) }
        // A tempo run does not count.
        list.append(Self.run(10, km: 6, min: 27, hr: 170, type: "tempo"))
        let p = RunningPage(day: Self.day, records: Self.bag(list))
        XCTAssertEqual(p.mode, .heartRate); XCTAssertEqual(p.atHeartRate, 140)
        XCTAssertEqual(p.dots.count, 8)
        XCTAssertEqual(p.figure, "5:46"); XCTAssertEqual(p.unit, "/ km")
        XCTAssertEqual(p.change, -14)
        XCTAssertEqual(p.line, "Same heart rate, 14 s quicker in 7 weeks.")
        XCTAssertEqual(p.fit.count, 2); XCTAssertLessThan(p.fit[0].y, p.fit[1].y)      // quicker is lower
        XCTAssertTrue((p.dots + p.fit).allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        XCTAssertEqual(p.labels, ["23 Apr", "17 Jun"])
    }

    func testAHarderRunIsBroughtBackToTheReferenceHeartRate() {
        XCTAssertEqual(RunningPage.paceAt(140, pace: 330, heartRate: 154), 363, accuracy: 1e-9)
        // The same fitness run easy and less easy: the same pace at 140, so the line is level.
        let list = [Self.run(40, km: 5, min: 30, hr: 140), Self.run(30, km: 5, min: 28, hr: 150), Self.run(20, km: 5, min: 30, hr: 140),
                    Self.run(10, km: 5, min: 28, hr: 150), Self.run(1, km: 5, min: 30, hr: 140)]
        let p = RunningPage(day: Self.day, records: Self.bag(list))
        XCTAssertEqual(p.mode, .heartRate); XCTAssertEqual(p.atHeartRate, 140)
        XCTAssertEqual(p.figure, "6:00"); XCTAssertEqual(p.change, 0)
        XCTAssertEqual(p.line, "Same heart rate, level over 6 weeks.")
    }

    func testRunningFallsBackAndSaysSo() {
        // Three runs, one with heart rate: plain pace.
        let plain = RunningPage(day: Self.day, records: Self.bag([Self.run(30, km: 5, min: 30), Self.run(16, km: 5, min: 29.5, hr: 140), Self.run(2, km: 5, min: 29)]))
        XCTAssertEqual(plain.mode, .plain); XCTAssertNil(plain.atHeartRate)
        XCTAssertEqual(plain.figure, "5:54")
        XCTAssertEqual(plain.line, "Your average easy pace, 12 s quicker in 4 weeks. 4 runs with heart rate compare like with like (1 so far).")
        XCTAssertEqual(plain.dots.count, 3)
        // Two runs: the empty state. Runs over eight weeks old and hard ones do not count.
        let two = RunningPage(day: Self.day, records: Self.bag([Self.run(30, km: 5, min: 30), Self.run(2, km: 5, min: 29), Self.run(60, km: 5, min: 31), Self.run(5, km: 5, min: 22, type: "interval")]))
        XCTAssertEqual(two.mode, .empty); XCTAssertNil(two.figure); XCTAssertTrue(two.dots.isEmpty)
        XCTAssertEqual(two.line, "2 easy runs in eight weeks. Three give it a line.")
        XCTAssertEqual(RunningPage(day: Self.day, records: Self.bag([])).mode, .empty)
        // Miles.
        var mi = Self.bag([Self.run(30, km: 5, min: 30), Self.run(16, km: 5, min: 30), Self.run(2, km: 5, min: 30)])
        mi.set("settings:units", try! JSONParser.parse(#"{"w":"kg","d":"mi"}"#))
        let pm = RunningPage(day: Self.day, records: mi)
        XCTAssertEqual(pm.unit, "/ mi"); XCTAssertEqual(pm.figure, "9:39")
    }

    func testRaceEstimatesArePlansOwn() {
        let list = [Self.run(30, km: 5, min: 30), Self.run(16, km: 10, min: 56), Self.run(2, km: 5, min: 27.5)]
        let b = Self.bag(list)
        let p = RunningPage(day: Self.day, records: b)
        XCTAssertEqual(p.races.map(\.name), ["5 km", "10 km", "Half marathon"])
        let sessions = b.keys(prefix: "training:").compactMap { b.object($0) }
        for (i, km) in [5.0, 10, 21.0975].enumerated() {
            let e = PlanBoard.raceNow(sessions, today: Self.day.today, km: km)!
            XCTAssertEqual(p.races[i].time, Goals.timeText(e.now))
        }
        XCTAssertEqual(p.races[0].time, "26:52")             // the 10 km at 56:00 is worth more than the 27:30
        XCTAssertEqual(p.racesNote, "From your best run of the last eight weeks. Easy runs only, so race day should be faster.")
        // The goal on Plan reads the same figure.
        var g = Goals.Goal(type: "running", role: "main"); g.targetDistance = 10; g.targetTime = 50
        XCTAssertEqual(PlanBoard.running(g, role: "main", today: Self.day.today, sessions: sessions).figure, p.races[1].time)
        // No run long enough for the half: it says what it needs. A tempo run changes the note.
        let short = RunningPage(day: Self.day, records: Self.bag([Self.run(3, km: 5, min: 25, type: "tempo")]))
        XCTAssertEqual(short.races[0].time, "25:00"); XCTAssertNil(short.races[2].time)
        XCTAssertEqual(short.races[2].needs, "Needs a timed run of 8 km or more")
        XCTAssertEqual(short.racesNote, "From your best run of the last eight weeks.")
        XCTAssertNil(RunningPage(day: Self.day, records: Self.bag([])).racesNote)
    }

    func testDemoDataDrawsBothPages() {
        var b = RecordBag()
        for w in ProgressDemo.weighIns(day: Self.day) + ProgressDemo.runs(day: Self.day) { b.set(w.key, w.value) }
        let w = WeightPage(day: Self.day, records: b, content: Self.content, range: .m3)
        XCTAssertGreaterThan(w.points.count, 40); XCTAssertTrue(w.line.contains("Down"))
        let r = RunningPage(day: Self.day, records: b)
        XCTAssertEqual(r.mode, .heartRate); XCTAssertEqual(r.dots.count, 15)
        XCTAssertTrue(r.line.contains("quicker"), r.line)
        XCTAssertTrue(r.races.allSatisfy { $0.time != nil })
    }

    // MARK: T, the first screen

    func testWeightsInStartsFromTheRegionAndIsSavedWithTheFirstWeek() {
        let empty = RecordBag()
        XCTAssertTrue(Onboarding.presetLb(usMeasure: true, records: empty))
        XCTAssertFalse(Onboarding.presetLb(usMeasure: false, records: empty))
        // A unit already saved wins over the region.
        let kg = Self.bag([("settings:units", #"{"w":"kg","d":"mi"}"#)])
        XCTAssertFalse(Onboarding.presetLb(usMeasure: true, records: kg))
        // The write is Settings' own record, and leaves miles alone.
        XCTAssertEqual(Units(RecordBag([(key: "settings:units", value: Onboarding.unitsWrite(lb: true, records: empty).value)])), Units(lb: true, mi: false))
        XCTAssertEqual(Units(RecordBag([(key: "settings:units", value: Onboarding.unitsWrite(lb: true, records: kg).value)])), Units(lb: true, mi: true))
        // Nothing is written before the week is built, so the phone still counts as empty.
        var o = Onboarding()
        o.lb = true
        XCTAssertTrue(SampleData.offered(empty))
        o.pick("strength", today: Self.day.today); o.pick("none", today: Self.day.today); o.pick("3", today: Self.day.today); o.next(); o.pick("60", today: Self.day.today)
        o.weight = Units(lb: true).kg(fromInput: "176")
        let b = o.build(day: Self.day, records: empty, content: Self.content)
        XCTAssertFalse(b.failed)
        var after = empty
        for w in b.writes { after.set(w.key, w.value) }
        XCTAssertTrue(Units(after).lb); XCTAssertFalse(Units(after).mi)
        XCTAssertEqual(after.object("bodymetrics:\(Self.day.today)")!.number("weight")!, 79.8, accuracy: 0.05)
        XCTAssertTrue(Onboarding.isSetUp(after))
        // Never shown (an old path): no units record is made up.
        var plain = Onboarding()
        plain.pick("strength", today: Self.day.today); plain.pick("none", today: Self.day.today); plain.pick("3", today: Self.day.today); plain.next(); plain.pick("60", today: Self.day.today)
        XCTAssertFalse(plain.build(day: Self.day, records: empty, content: Self.content).writes.contains { $0.key == "settings:units" })
    }
}
