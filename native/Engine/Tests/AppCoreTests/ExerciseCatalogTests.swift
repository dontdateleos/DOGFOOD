import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The exercises for logging and looking up (ExerciseCatalog), from the app's own file, on top of the
   plan's library. */
final class ExerciseCatalogTests: XCTestCase {
    static let content: EngineContent = {
        func file(_ p: String) -> Data { try! Data(contentsOf: TrainTests.root.appendingPathComponent(p)) }
        return try! EngineContent(librariesJSON: file("spec/libraries.json"), constantsJSON: file("spec/constants.json"),
                                  exercisesJSON: file("native/App/Resources/exercises.json"))
    }()

    func testTheFileReads() {
        let c = Self.content
        XCTAssertGreaterThanOrEqual(c.catalog.items.count, 200)
        for x in c.catalog.items {
            XCTAssertEqual(x.cues.count, 3, x.name); XCTAssertFalse(x.bad.isEmpty, x.name)
            XCTAssertNotNil(c.planConstants["BODY_AREAS"][x.area].str, x.name)
        }
    }

    func testThePlannerNeverSeesThem() {
        XCTAssertEqual(Self.content.libraryOrder, TrainTests.content.libraryOrder)
        XCTAssertEqual(Self.content.library.byId, TrainTests.content.library.byId)
        XCTAssertNil(Self.content.libraryOrder.first { Self.content.library[$0]?.name == "Machine Row" })
    }

    func testFoundByAnyOfItsNames() {
        let c = Self.content
        XCTAssertEqual(c.catalog["t bar row"]?.name, "T-Bar Row")
        XCTAssertEqual(c.catalog["  T-BAR ROW "]?.name, "T-Bar Row")
        XCTAssertEqual(c.catalog["TGU"]?.name, "Turkish Get-up")
        XCTAssertNil(c.catalog["row"])
        XCTAssertTrue(ExerciseCatalog.matches("Dumbbell Romanian Deadlift db rdl", "rdl db"))
        XCTAssertFalse(ExerciseCatalog.matches("Dumbbell Row", "ow"))
        XCTAssertFalse(ExerciseCatalog.matches("Dumbbell Row", " "))
    }

    func testItsOwnMuscleNotTheNearestLifts() {
        // "Sumo Deadlift" reads as Deadlift (hamstrings) to the library's guess.
        XCTAssertEqual(Self.content.guess("Sumo Deadlift")?.primary, "hamstrings")
        XCTAssertEqual(Self.content.about("Sumo Deadlift")?.area, "glutes")
        XCTAssertEqual(Self.content.about("Back Squat")?.area, "quads_knees")
        var l = LogSheet(Today(day: TrainTests.day, records: TrainTests.records, content: Self.content))
        l.addLift("Sumo Deadlift"); l.addLift("Machine Row")
        XCTAssertEqual(l.lifts[l.lifts.count - 2].exercise.string("area"), "glutes")
        XCTAssertEqual(l.lifts.last?.exercise.string("area"), "thoracic")
        XCTAssertEqual(l.lifts.last?.isBarbell, false)
        XCTAssertEqual(l.tags(l.lifts.last!).area, "thoracic")
    }

    func testHowTo() {
        let m = HowTo(name: "Machine Row", content: Self.content), x = Self.content.catalog["Machine Row"]!
        XCTAssertEqual(m.cueTexts, x.cues)
        XCTAssertEqual(m.bad, x.bad)
        XCTAssertNil(m.wordsId); XCTAssertEqual(m.fault.joint, "")
        XCTAssertEqual(m.phaseLabels.count, 3); XCTAssertEqual(m.held.count, 3); XCTAssertEqual(m.breath.count, 3)
        // A library lift keeps the library's words.
        XCTAssertEqual(HowTo(name: "Deadlift", content: Self.content), HowTo(name: "Deadlift", content: TrainTests.content))
        for i in Self.content.catalog.items { XCTAssertEqual(HowTo(name: i.name, content: Self.content).cueTexts, i.cues, i.name) }
    }

    func testSearchedButNeverSuggested() throws {
        let c = Self.content, r = RecoverFuelTests.records
        let rows = LiftSwap.index(records: r, content: c)
        XCTAssertEqual(rows.first?.name, "Back Squat")
        XCTAssertEqual(rows.count, Set(rows.map(\.key)).count)
        let t = try XCTUnwrap(LiftSwap.upcoming(day: TrainTests.day, records: r).first { $0.name == "Barbell Row" })
        XCTAssertFalse(LiftSwap.choices(rows, for: t, query: "", records: r, content: c).contains { $0.more })
        XCTAssertEqual(LiftSwap.choices(rows, for: t, query: "tbar", records: r, content: c).map(\.name), ["T-Bar Row"])
    }

    func testWhichTypedNamesAreWorthAskingFor() {
        func want(_ s: String) -> String? { LiftWanted.name(for: s, content: Self.content) }
        XCTAssertEqual(want("Viking Press"), "viking press")
        XCTAssertEqual(want("  viking-press 3x10 40kg"), "viking press")
        XCTAssertNil(want("Machine Row")); XCTAssertNil(want("db rdl")); XCTAssertNil(want("Back Squat"))
        XCTAssertNil(want("Sam's special squat")); XCTAssertNil(want("my shoulder rehab")); XCTAssertNil(want("sore knee thing"))
        XCTAssertNil(want("ab")); XCTAssertNil(want("")); XCTAssertNil(want("one two three four five six"))
    }
}
