import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The setup options cut on 2026-12-21 (the owner's request): three checkboxes under More, the
   goal form's two roles, the first run's three running answers; and a value saved before for a
   cut option no longer steers the plan. Made-up data only. */
final class SetupCutsTests: XCTestCase {
    func testThreeCheckboxes() {
        XCTAssertEqual(ProgramSetup.options.map(\.key), ["bodyweightAll", "includeMobility", "finishers"])
        let s = ProgramSetup(day: TrainTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(Set(s.flags.keys), ["bodyweightAll", "includeMobility", "finishers"])
    }

    /// Saving the setup leaves a cut option's stored value alone (nothing reads it any more).
    func testSavingKeepsOldFields() {
        var recs = RecoverFuelTests.records
        var o = recs.object("settings:trainingSetup") ?? JSONObject()
        o.setBool("useDropSets", true); o.setString("mobilitySlot", "am")
        recs.set("settings:trainingSetup", .object(o))
        var s = ProgramSetup(day: TrainTests.day, records: recs, content: RecoverFuelTests.content)
        s.flags["finishers"] = false
        recs.set("settings:trainingSetup", s.setupRecord(recs))
        let saved = recs.object("settings:trainingSetup")
        XCTAssertEqual(saved?.bool("finishers"), false)
        XCTAssertEqual(saved?.bool("useDropSets"), true)
        XCTAssertEqual(saved?.string("mobilitySlot"), "am")
    }

    func testGoalFormRoles() {
        XCTAssertEqual(Goals.formRoles.map(\.key), ["main", "maintenance"])
        XCTAssertEqual(Goals.roles.count, 3)   // "also" is still a role a goal can hold
    }

    func testRunAnswers() {
        XCTAssertEqual(Onboarding.answers[.runfar]?.map(\.value), ["0", "5", "10"])
    }
}
