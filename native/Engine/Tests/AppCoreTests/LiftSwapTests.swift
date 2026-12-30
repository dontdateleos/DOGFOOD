import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Swap a lift in your plan, against the web's upcomingPlannedLifts, buildExSuggestIndex, the
   library's same-muscle list and swapPlannedLift on the sample (a probe of the running app on
   the frozen day). */
final class LiftSwapTests: XCTestCase {
    func testAgainstTheWeb() throws {
        let r = RecoverFuelTests.records, c = RecoverFuelTests.content, d = TrainTests.day
        let items = LiftSwap.upcoming(day: d, records: r)
        XCTAssertEqual(items.map { "\($0.date):\($0.slot):\($0.k):\($0.name)" }, ["2026-06-17:am:0:Back Squat", "2026-06-17:am:1:Medicine Ball Rotational Throw", "2026-06-17:am:2:Barbell Row", "2026-06-17:am:3:90/90 External Rotation", "2026-06-22:am:0:Back Squat", "2026-06-22:am:1:Medicine Ball Rotational Throw", "2026-06-22:am:2:Barbell Row", "2026-06-22:am:3:90/90 External Rotation", "2026-06-26:am:0:Deadlift", "2026-06-26:am:1:Back Squat", "2026-06-26:am:2:Lateral Bound", "2026-06-26:am:3:Eccentric Wrist Extension"])
        let idx = LiftSwap.index(records: r, content: c)
        XCTAssertEqual(idx.prefix(8).map { $0.name + "|" + $0.sub }, ["Back Squat|8 sessions", "Bench Press|7 sessions", "Overhead Press|7 sessions", "Romanian Deadlift|7 sessions", "Farmer Carry|1 session", "Front Squat|Quads/Knees", "Goblet Squat|Quads/Knees", "Box Squat|Quads/Knees"])
        let target = items.first { $0.date == "2026-06-22" && $0.name == "Barbell Row" }!
        // No search: the recommended lifts lead (a row for a row), marked so, then the rest for the muscle.
        let offered = LiftSwap.choices(idx, for: target, query: "", records: r, content: c)
        XCTAssertEqual(offered.prefix(5).map(\.name), ["Dumbbell Row", "Seated Cable Row", "Chest-Supported Row", "Inverted Row", "Pull-up"])
        XCTAssertEqual(offered.map { $0.sub.hasPrefix("Recommended") }.prefix(4), [true, true, true, false])
        XCTAssertTrue(offered.contains { $0.name == "Pendlay Row" }); XCTAssertFalse(offered.contains { $0.name == "Barbell Row" })
        // On a day at home the lifts that need no equipment come first.
        var atHome = r; atHome.set("settings:trainingSetup", try JSONParser.parse(#"{"availableDays":["Mon","Wed","Fri"],"sessionLength":"60","homeDays":["Mon"]}"#))
        XCTAssertEqual(LiftSwap.choices(idx, for: target, query: "", records: atHome, content: c).first?.name, "Wall slide with reach")
        XCTAssertEqual(LiftSwap.choices(idx, for: target, query: "Row", records: r, content: c).map(\.name), ["Barbell Row", "Dumbbell Row", "Seated Cable Row", "Medicine Ball Throw", "Chest-Supported Row", "Medicine Ball Rotational Throw", "Step-Behind Rotational Throw", "Explosive Inverted Row", "Pendlay Row", "Bench Throw", "Sled Push", "Inverted Row", "Medicine Ball Overhead Throw", "Rear-delt row"])
        let s = try XCTUnwrap(LiftSwap.swap(target, to: "Pendlay Row", records: r, content: c))
        XCTAssertEqual(s.say, "Barbell Row \u{2192} Pendlay Row")
        var bag = r
        for (k, v) in s.writes { bag.set(k, v) }
        XCTAssertEqual(bag["weekplan:2026-06-22:am"].map(JSONWriter.compact), #"{"type":"strength","details":{"exercises":[{"name":"Back Squat","area":"quads_knees","secondaryArea":"hips","movement":"squat","exerciseId":"back_squat","goalNamed":true,"injuryFlagged":true,"injuryLighter":{"part":"left knee"},"isMainLift":true,"sets":5,"repLow":3,"repHigh":6,"weekSetBump":true},{"name":"Medicine Ball Rotational Throw","area":"core","secondaryArea":"hips","movement":"core","exerciseId":"med_ball_rotational_throw","sportWork":"tennis","sportPrehab":false,"sportTrunk":false,"sets":3,"repLow":1,"repHigh":5},{"name":"Pendlay Row","area":"thoracic","secondaryArea":"biceps","movement":"pull","plannedPattern":true,"sets":3,"repLow":6,"repHigh":10,"exerciseId":"pendlay_row","weight":null},{"name":"90/90 External Rotation","area":"shoulders","secondaryArea":"rear_delts","movement":"isolation","exerciseId":"ninety_ninety_external_rotation","sportWork":"tennis","sportPrehab":true,"sportTrunk":false,"sets":3,"repLow":8,"repHigh":12}],"workoutTag":"full_body","plannedFocus":"strength","deloadApplied":false,"supersetPairs":0,"dropSetCount":0,"densityMultiplier":1,"blockType":"strength","finisher":null,"notes":"Auto-generated — adjust weights/reps freely, this is a starting structure — Week 4 of 5 — highest planned volume before deload. Back off if Today flags poor recovery. — planned focus: Strength (3-6 reps) — trimmed Squat Jump, Band External Rotation, Ab Wheel Rollout, Reverse Hyperextension, Preacher Curl, Cable Lateral Raise, Dumbbell Row, Dumbbell Bench Press to fit your 60min session length","cooldown":[{"name":"Unassisted deep squat","area":"","skill":"deepsquat","skillLabel":"Deep Squat","levelIndex":2,"levelCount":5,"sets":4,"holdSeconds":45,"reps":null,"perSide":false,"isReadinessTest":false,"evidence":"coaching_consensus","reducedNote":null,"category":"goal"},{"name":"Deep squat to overhead reach","area":"","category":"integrate","sets":1,"holdSeconds":null,"reps":8,"prescriptionType":"reps"}],"cooldownNote":"Complementary mobility — today's strength focus is full body, so mobility targets upper body"}}"#)
        XCTAssertEqual(bag["planned_session:2026-06-22"].map(JSONWriter.compact), #"{"date":"2026-06-22","exercises":[{"name":"Back Squat","area":"quads_knees","secondaryArea":"hips","movement":"squat","exerciseId":"back_squat","goalNamed":true,"injuryFlagged":true,"injuryLighter":{"part":"left knee"},"isMainLift":true,"sets":5,"repLow":3,"repHigh":6,"weekSetBump":true},{"name":"Medicine Ball Rotational Throw","area":"core","secondaryArea":"hips","movement":"core","exerciseId":"med_ball_rotational_throw","sportWork":"tennis","sportPrehab":false,"sportTrunk":false,"sets":3,"repLow":1,"repHigh":5},{"name":"Pendlay Row","area":"thoracic","secondaryArea":"biceps","movement":"pull","plannedPattern":true,"sets":3,"repLow":6,"repHigh":10,"exerciseId":"pendlay_row","weight":null},{"name":"90/90 External Rotation","area":"shoulders","secondaryArea":"rear_delts","movement":"isolation","exerciseId":"ninety_ninety_external_rotation","sportWork":"tennis","sportPrehab":true,"sportTrunk":false,"sets":3,"repLow":8,"repHigh":12}],"workoutTag":"full_body"}"#)
    }
}
