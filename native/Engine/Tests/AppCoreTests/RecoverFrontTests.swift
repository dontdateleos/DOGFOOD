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
        // Squats count for quads and hips, not glutes: only its own lifts count here.
        let glutes = MusclesScreen.counting("glutes", content: c)
        XCTAssertTrue(glutes.contains("Hip Thrust")); XCTAssertFalse(glutes.contains("Back Squat"))
        let m = MusclesScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: c)
        for r in m.rows where r.setsValue == 0 { XCTAssertNotNil(r.why, r.name) }
        for n in m.idle { XCTAssertFalse((m.idleWhy[n] ?? "").isEmpty, n) }
        XCTAssertEqual(m.export.object?.string("rule"), MusclesScreen.rule)
        XCTAssertEqual(m.export.object?.objects("areas")?.count, m.rows.count)
    }
}
