import XCTest
@testable import AppCore
import Engine
import StoreCore

/* Quick log: the ways people write a set that it used to read wrongly without saying so, or
   refused. What has one sensible meaning is read; what hasn't is asked or offered. Made-up notes. */
final class QuickFormatTests: XCTestCase {
    func read(_ s: String) -> QuickLog { QuickLog(s, QuickLogTests.plain, names: QuickLogTests.names) }
    func sets(_ s: [LogSheet.SetRow]) -> String { s.map { ($0.weight.map(JS.str) ?? "bw") + "x" + JS.str($0.reps ?? 0) }.joined(separator: " ") }
    func check(_ note: String, _ lift: String, _ want: String, rir: Int? = nil, line: UInt = #line) {
        let q = read(note)
        XCTAssertEqual(q.entries.count, 1, note, line: line)
        guard let e = q.entries.first else { return }
        XCTAssertEqual(e.lift, lift, note, line: line)
        XCTAssertNil(e.problem, note, line: line)
        XCTAssertEqual(sets(e.sets), want, note, line: line)
        XCTAssertEqual(e.rir, rir, "\(note): in reserve", line: line)
    }
    let b = "80x8 80x8 80x8"

    func testEffort() {
        check("RDL 100kg 5x5 @8", "Romanian Deadlift", "100x5 100x5 100x5 100x5 100x5", rir: 2)
        check("Bench 80kg 3x8 @7", "Bench Press", b, rir: 3)
        check("Bench 80 8/8/8 @ 8", "Bench Press", b, rir: 2)
        check("Bench 80kg\n3x8 @8", "Bench Press", b, rir: 2)
        check("Bench 80x8 @8, 80x8 @9", "Bench Press", "80x8 80x8", rir: 1)
        check("Bench 80 3x8 1-2 RIR", "Bench Press", b, rir: 1)
        check("Bench 80 3x8 RPE 7-8", "Bench Press", b, rir: 2)
        // With no other weight it is the weight; above ten it always is.
        check("Lateral raises 3x12 @ 8", "Lateral Raise", "8x12 8x12 8x12")
        check("Lateral raises 3x12 @ 12", "Lateral Raise", "12x12 12x12 12x12")
        check("Bench 3x8 @ 80", "Bench Press", b)
        // A pull-up could be either: the other is offered.
        let e = read("Pull ups 3x8 @8").entries[0]
        XCTAssertEqual(sets(e.sets), "bwx8 bwx8 bwx8"); XCTAssertEqual(e.rir, 2)
        XCTAssertEqual(e.other.map(sets), "8x8 8x8 8x8")
    }

    func testSetsAndReps() {
        for n in ["Bench 80kg x 8 (3 sets)", "Bench 80kg 8 reps 3 sets", "Bench 80kg, 3 sets, 8 reps", "Bench 80kg 8 reps x 3 sets", "Bench 3 sets 80kg 8 reps", "Bench 80kg three sets of eight",
                  "Bench 80kg - 3x8", "Bench 80kg: 8,8,8", "Bench: 80kg - 8,8,8", "Bench 80kg x8 x8 x8", "Bench 80kg x8 x3", "Bench 80,80,80 x 8", "Bench 80kgx8 80kgx8 80kgx8", "Bench 80/8 80/8 80/8",
                  "Bench 80-8, 80-8, 80-8", "Bench 80kg 3x8, 90s rest", "Bench 80kg 3x8 rest 2 min", "Bench 80kg 3x8 (2-3 min rest)", "Bench 80kg 3x8 \u{1F4AA}", "Bench 80kg 3x8!", "Bench 80kg 3x8.", "Bench 80kg 3x8 \u{2705}",
                  "A1 Bench 80kg 3x8", "A1. Bench 80kg 3x8", "Superset: bench 80kg 3x8", "Day 1: Bench 80kg 3x8", "Bench Press (Barbell) 80kg 3x8", "Benhc 80kg 3x8",
                  "Bench 80kg 3x8\n45 min", "Bench 80kg 3x8\n6:30am", "Bench 80kg 3x8\n2min rest", "6:30-7:15am\nBench 80kg 3x8"] { check(n, "Bench Press", b) }
        check("Squat: 100/5 100/5 105/3", "Back Squat", "100x5 100x5 105x3")
        check("Bench 60-10, 70-8", "Bench Press", "60x10 70x8")
        check("Bench 60kgx10 70kgx8", "Bench Press", "60x10 70x8")
        check("Squat 100kgx5", "Back Squat", "100x5")
        check("Squat 100kg 5x3, 90s rest", "Back Squat", "100x3 100x3 100x3 100x3 100x3")
        check("Bench 80kg 8+8+7", "Bench Press", "80x8 80x8 80x7")
        check("Bench 80kg x8 x8 x7", "Bench Press", "80x8 80x8 80x7")
        check("Bench 80kg: 8,8,7", "Bench Press", "80x8 80x8 80x7")
        check("DB bench 2x20kg 3x10", "Dumbbell Bench Press", "20x10 20x10 20x10")
        check("Squat 60 80 100 3x5", "Back Squat", "60x5 80x5 100x5")
        check("Squat 102,5 3x5", "Back Squat", "102.5x5 102.5x5 102.5x5")
        check("Lateral raises 8 12 12 12", "Lateral Raise", "8x12 8x12 8x12")
        check("Dumbbell curls 10 12,12,10", "Bicep Curl", "10x12 10x12 10x10")
        check("Lunges 3x10 L/R 20kg", "Walking Lunge", "20x10 20x10 20x10")
        check("Pull ups 8,8,6 +5kg", "Pull-up", "5x8 5x8 5x6")
        check("Bench 80x8 felt heavy, 80x7", "Bench Press", "80x8 80x7")
        check("Sqaut 100kg 1x5", "Back Squat", "100x5")
        check("Incline DB bench 30kg 2x8", "Incline Dumbbell Press", "30x8 30x8")
        check("EZ bar curl 30kg 2x10", "Bicep Curl", "30x10 30x10")
    }

    func testHolds() {
        check("Plank 1 min", "Plank", "bwx60")
        check("Plank 60s x 3", "Plank", "bwx60 bwx60 bwx60")
        check("Plank 1:00 x3", "Plank", "bwx60 bwx60 bwx60")
        check("Plank 3x1 min", "Plank", "bwx60 bwx60 bwx60")
        check("Plank\n1 min", "Plank", "bwx60")
    }

    /// Two lifts on a line, and the lines that are no lift.
    func testLines() {
        let q = read("Bench 80kg 3x8, Row 60kg 3x10")
        XCTAssertEqual(q.entries.map(\.lift), ["Bench Press", "Barbell Row"])
        XCTAssertEqual(q.entries.map { sets($0.sets) }, [b, "60x10 60x10 60x10"])
        XCTAssertEqual(q.entries.map(\.raw), ["Bench 80kg 3x8", "Row 60kg 3x10"])
        XCTAssertTrue(q.skipped.isEmpty)
        for n in ["Push - 17/06/26", "17/6 legs", "Wed 17 June - Push", "Week 2 Day 1", "45 min", "6:30am"] {
            let q = read(n); XCTAssertTrue(q.entries.isEmpty, n); XCTAssertEqual(q.skipped, [n])
        }
    }

    /// Never saved as something it does not say.
    func testAsks() {
        for (n, p) in [("Bench 80kg 3xAMRAP", "Write the reps you did on the max set"), ("Bench 80kg 2x8, 1 x max", "Write the reps you did on the max set"), ("Pull ups -20kg 3x8", "Assisted: write the reps without the weight"),
                       ("Squat 60 80 3x5", "Which weight for which set?"), ("Farmers carry 3x40m", "Metres: write the reps or seconds instead"),
                       ("Superset: bench / row\n80x8", "Two lifts on one line: write each on its own"), ("Row 60kg 3x8-10", "A range: write the reps you did")] {
            let e = read(n).entries.first
            XCTAssertEqual(e?.problem, p, n); XCTAssertEqual(e?.sets.count, 0, n)
        }
        // Plates on each side of a bar: the bar and both, with the weight as written beside it.
        let e = read("Bench 20kg each side 3x8").entries[0]
        XCTAssertEqual(sets(e.sets), "60x8 60x8 60x8"); XCTAssertEqual(e.other.map(sets), "20x8 20x8 20x8")
        check("Lunges 20kg each side 3x8", "Walking Lunge", "20x8 20x8 20x8")
    }

    func testSlips() {
        XCTAssertTrue(QuickNames.oneSlip("bench", "benhc")); XCTAssertTrue(QuickNames.oneSlip("squat", "sqat")); XCTAssertFalse(QuickNames.oneSlip("squat", "sqta"))
        XCTAssertEqual(QuickLogTests.names.match("Lateral Raise (Cable)"), .sure("Cable Lateral Raise"))
        // Not a lift it knows: asked, not taken for the nearest.
        for n in ["T-bar row", "Machine shoulder press", "Situps"] { if case .sure(let l) = QuickLogTests.names.match(n) { XCTFail("\(n) taken for \(l)") } }
    }
}
