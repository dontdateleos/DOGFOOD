import XCTest
@testable import AppCore
import Engine
import StoreCore

/* Build › Body's Strength and Mobility boards on the made-up sample, against the web's lanes,
   sheets and progress box at the frozen moment of the reference shots. */
final class SkillBoardTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func board(_ c: String) -> SkillBoard { SkillBoard(category: c, day: Self.day, records: Self.records, content: Self.content) }

    func testMobility() {
        let b = board("mobility")
        XCTAssertEqual(b.summary, "Deep Squat L3/5")
        XCTAssertEqual(b.lanes.map(\.spoken), [
            "Pike Fold, easy, 0 of 5, not started", "Deep Squat, training, easy, 3 of 5 \u{2014} Unassisted deep squat",
            "Bridge, medium, 0 of 5, not started", "Pancake, medium, 0 of 5, not started", "Overhead Squat, medium, 0 of 5, not started",
            "Front Splits, hard, 0 of 5, not started", "Middle Split, hard, 0 of 5, not started",
        ])
        XCTAssertEqual(b.lanes.first { $0.here }?.key, "deepsquat")
        let s = b.sheet("deepsquat")!
        XCTAssertEqual(s.title, "Deep Squat"); XCTAssertEqual(s.tier, "Easy"); XCTAssertEqual(s.activeLabel, "Working on Deep Squat")
        XCTAssertEqual(s.rungs.map { "\($0.num) \($0.text) \($0.target ?? "")\($0.done ? " *" : "")" }, [
            "1 Ankle mobility + assisted hold 2-3 min ankle mobility work + 2x20-30s assisted hold *",
            "2 Goblet deep squat hold 2-3x30-45s goblet hold *", "3 Unassisted deep squat 2x30-45s *",
            "4 Deep squat, heels down 2x60s", "5 Active deep squat, loaded 2-3x20-30s",
        ])
        XCTAssertEqual(s.note, "Tick the hardest level you can do \u{00B7} 1 of 2 skills active")
        XCTAssertEqual(s.aside, "Your assessment: ankles 3/5")
        XCTAssertNil(s.deloadNote)
        let p = s.progress!
        XCTAssertEqual(p.shown, "L3/5"); XCTAssertEqual(p.fill, 0.6)
        XCTAssertEqual(p.levelText, "Unassisted deep squat")
        XCTAssertEqual(p.note, "0 of ~5 min/week \u{2014} under the useful dose")
        XCTAssertNil(p.subBar); XCTAssertNil(p.advance)
        let pike = b.sheet("pike")!
        XCTAssertEqual(pike.aside, "Your assessment: hamstrings 2/5")
        XCTAssertEqual(pike.activeLabel, "Work on Pike Fold"); XCTAssertNil(pike.progress)
        XCTAssertEqual(pike.rungs[1].text + " " + (pike.rungs[1].target ?? ""), "Standing toe touch 2x8-10 active straight-leg raises, or 2x20-30s seated pike compression")
    }

    func testStrength() {
        let b = board("exercise")
        XCTAssertEqual(b.summary, "none set")
        XCTAssertEqual(b.lanes.map { "\($0.key) \($0.tier) \($0.rungs)" }, [
            "pullup Easy 9", "pushup Easy 7", "dip Easy 6", "pistolsquat Medium 5", "handstand Medium 6", "lsit Medium 6",
            "nordiccurl Medium 5", "muscleup Hard 6", "handstand_pushup Hard 6", "frontlever Hard 6", "backlever Hard 8",
            "planche Elite 5", "onearmpullup Elite 6",
        ])
        let s = b.sheet("pullup")!
        XCTAssertEqual(s.activeLabel, "Work on Pull-up")
        XCTAssertEqual(s.note, "Tick the hardest level you can do \u{00B7} 0 of 2 skills active")
        XCTAssertNil(s.aside); XCTAssertNil(s.progress)
        XCTAssertEqual(s.rungs.last.map { $0.num + " " + $0.text + " " + ($0.target ?? "") }, "9 One-arm terminal goal")
        // Muscle-up opens with a gate: unnumbered, its condition named.
        let mu = b.sheet("muscleup")!
        XCTAssertEqual(mu.rungs.first?.gate, true); XCTAssertEqual(mu.rungs.first?.num, "")
        XCTAssertTrue(mu.rungs.first!.text.hasPrefix("First: "))
        XCTAssertEqual(mu.rungs[1].num, "1")
    }

    /// advanceSkillLevel: the standing goals record edited in place, and the celebration key.
    func testAdvance() {
        let a = SkillBoard.advance(skill: "deepsquat", category: "mobility", day: Self.day, records: Self.records)!
        let sg = a.write.value!["skillGoals"]!.array!.first { $0["skill"]?.string == "deepsquat" }!
        XCTAssertEqual(sg["levelIndex"], .number(3)); XCTAssertEqual(sg["advancedOn"], .string("2026-06-17"))
        XCTAssertEqual(a.celebrate, "skill:mobility:deepsquat:3")
        XCTAssertTrue(a.write.key.hasPrefix("goals:"))
        XCTAssertNil(SkillBoard.advance(skill: "pullup", category: "exercise", day: Self.day, records: Self.records))
    }
}
