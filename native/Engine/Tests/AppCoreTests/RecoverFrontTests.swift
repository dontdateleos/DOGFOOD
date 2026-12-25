import XCTest
import Engine
import StoreCore
@testable import AppCore

final class RecoverFrontTests: XCTestCase {
    func testWhyBarsKeepTwoAndTheRest() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        let why = ChargeWhy(s.readings)
        let bars = RecoverScreen.whyBars(why)
        XCTAssertLessThanOrEqual(bars.count, 3)
        if let first = bars.first { XCTAssertEqual(first.share, 1, accuracy: 1e-9) }
        for b in bars { XCTAssertTrue(b.pts.hasPrefix("\u{2212}")); XCTAssertTrue(b.share > 0 && b.share <= 1) }
        if bars.count == 3, why.down.count > 2 { XCTAssertEqual(bars[2].label, "The rest") }
    }

    func testSmallCardsAndWhatTheyOpen() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(s.smalls.map(\.key), ["tonight", "heart", "tomorrow"])
        for c in s.smalls {
            XCTAssertFalse(c.figure.isEmpty)
            let o = s.opened(c.key)
            XCTAssertFalse(o.headline.isEmpty)
            XCTAssertFalse(o.lines.contains { $0.isEmpty || $0.hasSuffix("..") })
        }
    }

    func testSleepCardAndWeek() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        if let c = s.sleepCard { XCTAssertFalse(c.score.isEmpty); XCTAssertTrue(c.spoken.hasPrefix("Sleep")) }
        XCTAssertFalse(s.weekSay.title.isEmpty)
        // The sample's week averages 19: never called a rested one.
        XCTAssertEqual(s.weekSay.title, "Charge ran low")
        XCTAssertFalse(s.weekSay.line.isEmpty)
    }
}

final class BedMovedTests: XCTestCase {
    func testDraggedBedtime() {
        let a = RecoverScreen.bedMoved("22:35", by: -30, wake: "06:30")
        XCTAssertEqual(a.bed, "22:05"); XCTAssertEqual(a.line, "8 h 25 in bed before 06:30")
        XCTAssertEqual(RecoverScreen.bedMoved("23:50", by: 30, wake: nil).bed, "00:20")
        XCTAssertEqual(RecoverScreen.bedMoved("23:00", by: 0, wake: "07:00").line, "8 h in bed before 07:00")
    }
}

final class FoodAmountTests: XCTestCase {
    func testMoreOrLessOfOneLine() {
        let line = FoodLine("2 eggs, toast", own: [])
        let base = line.meal?.cal ?? 0
        let toast = line.known.first { $0.typed.lowercased().contains("toast") }
        XCTAssertNotNil(toast)
        let more = line.scaled([toast?.typed ?? "": 2])
        XCTAssertEqual(more.meal?.cal ?? 0, base + JS.round(toast?.cal ?? 0), accuracy: 1.5)
        XCTAssertTrue(more.meal?.n.contains("\u{00D7}2") == true)
        XCTAssertEqual(FoodLine.step(0.5, up: false), 0.5); XCTAssertEqual(FoodLine.step(1, up: true), 1.5); XCTAssertEqual(FoodLine.step(5, up: true), 5)
        XCTAssertEqual(FoodLine.scaled(.init(n: "Oats", cal: 200, p: 7), 1.5).cal, 300)
    }
}

final class NightStagesTests: XCTestCase {
    func testTheNightByStage() {
        var e = JSONObject([("date", .string("2026-06-17")), ("durationHrs", .number(7.4)), ("bedClock", .string("22:55")), ("wakeClock", .string("06:27"))])
        XCTAssertTrue(RecoverScreen.nightBar(e, timing: nil)?.stages.isEmpty == true)
        func stage(_ at: Double, _ min: Double, _ s: Double) -> JSONValue { .object(JSONObject([("at", .number(at)), ("min", .number(min)), ("s", .number(s))])) }
        e["sleepStages"] = .array([stage(0, 30, 3), stage(30, 80, 4), stage(110, 45, 5)])
        let n = RecoverScreen.nightBar(e, timing: nil)
        XCTAssertEqual((n?.stages ?? []).map { $0.depth }, [1, 3, 2])
        XCTAssertEqual(n?.stagesNote, "Deep 1 h 20 \u{00B7} REM 45 min")
    }
}

final class MusclesWhyTests: XCTestCase {
    func testWhyAMuscleHasNoSets() {
        let c = RecoverFuelTests.content
        // A full set for glutes: deadlifts and hip thrusts. A squat gives them half.
        let glutes = MusclesScreen.counting("glutes", content: c)
        XCTAssertTrue(glutes.contains("Deadlift")); XCTAssertFalse(glutes.contains("Back Squat"))
        func part(_ n: String, _ a: String) -> Double { MuscleCredit.shares(name: n, area: "", second: "").first { $0.area == a }?.part ?? 0 }
        XCTAssertEqual(part("Back Squat", "glutes"), 0.5); XCTAssertEqual(part("Back Squat", "hamstrings"), 0)
        XCTAssertEqual(part("Romanian Deadlift", "glutes"), 1); XCTAssertEqual(part("Leg Press", "adductors"), 0.25)
        XCTAssertEqual(part("Overhead Press", "side_delts"), 0.5); XCTAssertEqual(part("Barbell Row", "rear_delts"), 0.5)
        XCTAssertEqual(part("Leg Curl", "hamstrings"), 1); XCTAssertEqual(part("Leg Curl", "biceps"), 0)
        XCTAssertEqual(part("Bulgarian Split Squat", "glutes"), 1); XCTAssertEqual(part("Leg Extension", "triceps"), 0)
        // A name no rule knows falls back to the list's main and second muscle.
        XCTAssertEqual(MuscleCredit.shares(name: "Calf Raise", area: "calves", second: "").map(\.part), [1])
        let m = MusclesScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: c)
        for r in m.rows where r.setsValue == 0 { XCTAssertNotNil(r.why, r.name) }
        for n in m.idle { XCTAssertFalse((m.idleWhy[n] ?? "").isEmpty, n) }
        XCTAssertEqual(m.export.object?.string("rule"), MusclesScreen.rule)
        XCTAssertEqual(m.export.object?.objects("areas")?.count, m.rows.count)
    }
}

final class MuscleCreditDumpTests: XCTestCase {
    /// Every lift in both lists, with what a set of it gives (read when the rule changes).
    func testEveryLiftHasShares() {
        let c = RecoverFuelTests.content
        var lines: [String] = []
        for e in c.library.byId.values.sorted(by: { $0.name < $1.name }) {
            let s = MuscleCredit.shares(name: e.name, area: e.area ?? "", second: e.secondaryArea ?? "")
            XCTAssertFalse(s.isEmpty, e.name)
            XCTAssertEqual(Set(s.map(\.area)).count, s.count, e.name)
            lines.append("\(e.movement ?? "")|\(e.name)|\(e.area ?? "")/\(e.secondaryArea ?? "")|" + s.map { "\($0.area) \($0.part)" }.joined(separator: ", "))
        }
        if let p = ProcessInfo.processInfo.environment["CREDIT_DUMP"] { try? lines.joined(separator: "\n").write(toFile: p, atomically: true, encoding: .utf8) }
    }
}

final class TakenAmountTests: XCTestCase {
    /// Removing one picked food keeps every other food's amount, a typed "apple" with them.
    func testRemovingKeepsTheRest() {
        let k = FoodLine.takenKey
        let was = ["apple": 2.0, k(0): 1.5, k(1): 3, k(2): 0.5]
        XCTAssertEqual(FoodLine.removing(1, of: 3, from: was), ["apple": 2, k(0): 1.5, k(1): 0.5])
        XCTAssertEqual(FoodLine.removing(0, of: 1, from: ["apple": 2, k(0): 1.5]), ["apple": 2])
    }
}
