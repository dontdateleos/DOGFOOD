import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Quick log: notes in the ways people write them, what it asks about or leaves out, and the
   session it saves. Made-up data. */
final class QuickLogTests: XCTestCase {
    static let now = 1781645400000.0
    /// The sample with nothing planned today.
    static let empty: RecordBag = {
        var b = TrainTests.records
        for s in ["weekplan:2026-06-17:am", "weekplan:2026-06-17:pm", "planned_session:2026-06-17", "logging:2026-06-17", "logdraft:2026-06-17:am"] { b.set(s, nil) }
        return b
    }()
    static func today(_ r: RecordBag = empty) -> Today { QuickLog.session(day: TrainTests.day, records: r, content: TrainTests.content) }
    static let plain = today(), names = QuickNames(plain)
    func read(_ s: String) -> QuickLog { QuickLog(s, Self.plain, names: Self.names) }
    func sets(_ e: QuickLog.Entry) -> String { e.sets.map { ($0.weight.map(JS.str) ?? "bw") + "x" + JS.str($0.reps ?? 0) }.joined(separator: " ") }

    func testFormats() {
        let b = "80x8 80x8 80x8"
        for (note, want) in [
            ("Bench 80kg 3x8", b), ("Bench 80 3x8", b), ("bench press 3x8 80kg", b), ("Bench 3x8 80", b), ("Bench 3 x 8 @ 80kg", b), ("Bench: 3 sets of 8 at 80kg", b),
            ("3x8 bench 80kg", b), ("Bench 80kg 8 8 8", b), ("Bench 80 8 8 8", b), ("Bench 80 8,8,8", b), ("Bench 80kg 8/8/8", b), ("Bench 80kg 8-8-8", b), ("Bench 8/8/8 @ 80", b),
            ("Bench 80kg x 8 x 3", b), ("Bench 80x8x3", b), ("Bench 3x8x80kg", b), ("Bench 80\u{00D7}8, 80\u{00D7}8, 80\u{00D7}8", b), ("- Bench 80x8 80x8 80x8", b),
            ("Bench\n80x8\n80x8\n80x8", b), ("Bench 80kg\n8\n8\n8", b), ("Bench\n1. 80kg x 8\n2. 80kg x 8\n3. 80kg x 8", b), ("Bench\nSet 1: 80 x 8\nSet 2: 80 x 8\nSet 3: 80 x 8", b),
            ("Bench\n80 8\n80 8\n80 8", b), ("Bench 80kg 3x8 reps", b), ("Bench (80kg) 3x8", b),
            ("Bench 80x8, 80x8, 75x10", "80x8 80x8 75x10"), ("Bench 80kg x 8, 8, 6", "80x8 80x8 80x6"), ("Bench 80kg 3x8,8,6", "80x8 80x8 80x6"),
            ("Bench 80kg 2x8, 85kg 1x5", "80x8 80x8 85x5"), ("Bench 80/80/75 x 8/8/10", "80x8 80x8 75x10"), ("Bench 82,5kg 2x5", "82.5x5 82.5x5"), ("Bench 80x8", "80x8"), ("Bench 80kg for 8", "80x8"),
            ("Bench 176lbs 1x8", "79.832x8"),
        ] {
            let q = read(note)
            XCTAssertEqual(q.entries.count, 1, note)
            guard let e = q.entries.first else { continue }
            XCTAssertEqual(e.lift, "Bench Press", note)
            XCTAssertNil(e.problem, note)
            XCTAssertEqual(sets(e), want, note)
        }
        for (note, want) in [("Pull ups 3x8", "bwx8 bwx8 bwx8"), ("Pullups 10, 8, 6", "bwx10 bwx8 bwx6"), ("Pull-ups bw x 10, 8", "bwx10 bwx8"), ("Pull ups bw+20 3x5", "20x5 20x5 20x5"),
                             ("Pull ups +20kg 2x5", "20x5 20x5"), ("Plank 3x60s", "bwx60 bwx60 bwx60")] {
            let e = read(note).entries.first
            XCTAssertNil(e?.problem, note); XCTAssertNotNil(e?.lift, note)
            XCTAssertEqual(e.map(sets), want, note)
        }
    }

    func testNames() {
        for (typed, want) in [("bench", "Bench Press"), ("BP", "Bench Press"), ("bb bench", "Bench Press"), ("DB bench", "Dumbbell Bench Press"), ("OHP", "Overhead Press"), ("squats", "Back Squat"),
                              ("RDLs", "Romanian Deadlift"), ("Lat pulldown", "Lat Pulldown"), ("lat raises", "Lateral Raise"), ("incline db press", "Incline Dumbbell Press"), ("Pull-ups", "Pull-up"),
                              ("skullcrushers", "Skull Crusher"), ("Bulgarian split squats", "Bulgarian Split Squat"), ("leg ext", "Leg Extension"), ("hammer curls", "Hammer Curl"),
                              ("calf raises", "Calf Raise"), ("paused bench", "Bench Press"), ("chins", "Chin-Up"), ("hip thrusts", "Hip Thrust"), ("face pulls", "Face Pull"), ("dips", "Dip")] {
            XCTAssertEqual(Self.names.match(typed), .sure(want), typed)
        }
        // Near, not certain: asked. Not a lift: not guessed.
        guard case .maybe = Self.names.match("smith machine bench press") else { return XCTFail("not asked") }
        XCTAssertEqual(Self.names.match("cable thingy bobs"), .unknown)
        var r = Self.empty
        let w = QuickNames.remember("Cable thingy", as: "Cable Fly", records: r); r.set(w.key, w.value)
        XCTAssertEqual(QuickNames(Self.today(r)).match("cable thingys"), .sure("Cable Fly"))
    }

    /// Two ways to read it: the likelier first, the other a tap away.
    func testTwoWays() {
        let q = read("Curls 10x10")
        XCTAssertEqual(sets(q.entries[0]), "10x10")
        XCTAssertEqual(q.entries[0].other?.count, 10)
        let f = QuickLog("Curls 10x10", Self.plain, swapped: ["Curls 10x10"])
        XCTAssertEqual(f.entries[0].sets.count, 10)
        XCTAssertNil(read("Bench 80kg 3x8").entries[0].other)
        XCTAssertNil(read("Bench 80x8").entries[0].other)
    }

    func testLeavesOut() {
        let q = read("Monday 16 June\nPush day\nBench 80kg 3x8 felt good\nwarm up 40x10\nBench press 60\nRow 60kg 3x8-10\nRun 5km 25min\nDeadlift\n\nOHP 40 3x8 rpe 8")
        XCTAssertEqual(q.skipped, ["Monday 16 June", "Push day", "felt good", "warm up 40x10"])
        XCTAssertEqual(q.entries.map(\.typed), ["Bench", "Bench press", "Row", "Run", "Deadlift", "OHP"])
        XCTAssertEqual(q.entries.map { $0.problem == nil }, [true, false, false, false, false, true])
        XCTAssertEqual(q.entries.last?.rir, 2)
        XCTAssertEqual(q.button, "Save 2 of 6 lifts")
        XCTAssertTrue(read("").entries.isEmpty)
        XCTAssertNotNil(read("Pull ups bw x 10, 20kg x 5").entries[0].problem)
    }

    func testShortNotes() {
        XCTAssertEqual(sets(read("Push ups 30").entries[0]), "bwx30")
        XCTAssertEqual(read("Deadlift 140kg").entries[0].problem, "How many reps?")
        let n = read("Row 3x10")
        XCTAssertEqual(n.line(n.entries[0]), "3 \u{00D7} 10, no weight")
        XCTAssertEqual(sets(read("DB press 30s 2x10").entries[0]), "30x10 30x10")
        // The rest of the ways people write a day.
        let d = QuickLog(QuickLog.demo, Self.plain)
        XCTAssertEqual(d.entries.map(sets), ["80x8 80x8 80x8", "100x5 100x5 105x3", "10x10", "25x12 25x12 25x12", "40x8 40x8 40x6"])
        XCTAssertEqual(d.entries.filter { $0.lift == nil }.map(\.typed), ["Cable thingy"])
    }

    func testSave() {
        let q = read("Bench 80x8, 80x8, 75x10\nPull ups 3x8")
        XCTAssertEqual(q.line(q.entries[0]), "80 kg \u{00D7} 8, 8 \u{00B7} 75 kg \u{00D7} 10")
        XCTAssertEqual(q.line(q.entries[1]), "3 \u{00D7} 8, bodyweight")
        let r = CardioTests.adding(q.save(nowMs: Self.now), to: Self.empty)
        let sn = r.object("training:2026-06-17:1781645400000")!
        XCTAssertEqual(sn.string("type"), "strength")
        let ex = sn.objects("exercises")!
        XCTAssertEqual(ex.map { $0.string("name") }, ["Bench Press", "Pull-up"])
        XCTAssertEqual(ex[0]["weightPerSet"]?.array?.compactMap(\.lenientNumber), [80, 80, 75])
        XCTAssertEqual(ex[0].number("volume"), 80 * 16 + 750)
        XCTAssertEqual(ex[0].string("exerciseId"), "bench_press")
        // A second note adds to the session; the same lift again takes its place.
        let q2 = QuickLog("Bench 85x5\nCurls 15kg 2x12", Self.today(r))
        XCTAssertEqual(q2.entries.map(\.replaces), [true, false])
        let r2 = CardioTests.adding(q2.save(nowMs: Self.now + 5000), to: r)
        XCTAssertEqual(r2.keys(prefix: "training:2026-06-17").count, r.keys(prefix: "training:2026-06-17").count)
        let ex2 = r2.object("training:2026-06-17:1781645400000")!.objects("exercises")!
        XCTAssertEqual(ex2.map { $0.string("name") }, ["Bench Press", "Pull-up", "Bicep Curl"])
        XCTAssertEqual(ex2[0].number("weight"), 85)
        XCTAssertEqual(ex2[1].number("sets"), 3)
    }

    /// On a planned day only what was written down is logged; other kinds' plans are left alone.
    func testPlannedDay() {
        let t = QuickLog.session(day: TrainTests.day, records: TrainTests.records, content: TrainTests.content)
        let planned = Set(t.plannedExercises.compactMap { $0.string("name") })
        XCTAssertGreaterThan(planned.count, 1)
        let q = QuickLog("Squat 85 3x5", t)
        XCTAssertEqual(q.entries[0].lift, "Back Squat")
        let logged = Set(LogSheet(t).lifts.filter { $0.draftBoxes != nil }.map(\.name))
        let w = q.save(nowMs: Self.now)
        let sn = w.last { $0.key.hasPrefix("training:") }!.value!.object!
        XCTAssertEqual(Set(sn.objects("exercises")!.compactMap { $0.string("name") }), logged.union(["Back Squat"]))
        var r = Self.empty
        for s in ["am", "pm"] { r.set("weekplan:2026-06-17:\(s)", .object(JSONObject([("type", .string("run")), ("details", .object(JSONObject()))]))) }
        let both = QuickLog("Bench 80x8", Self.today(r)).save(nowMs: Self.now)
        XCTAssertFalse(both.contains { $0.key.hasPrefix("weekplan:") })
        XCTAssertTrue(both.contains { $0.key.hasPrefix("training:") })
    }
}
