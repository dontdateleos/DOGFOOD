import XCTest
@testable import Engine

final class ProgressionTests: XCTestCase {
    func testGoldenProgression() {
        let g = Spec.json("golden-progression.json")
        let today = String((g["frozenAt"] as! String).prefix(10))
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let ex: PlannedExercise = Spec.decode(c["exercise"])!
            let hist: [Progression.Logged] = Spec.decode(c["history"]) ?? []
            let got = Progression.suggest(ex, focusKey: c["focus"] as? String, history: hist, context: .init(today: today), library: Spec.library)
            let o = c["out"] as! [String: Any]
            var bad: [String] = []
            if got.action != o["action"] as? String { bad.append("action \(got.action) vs \(o["action"]!)") }
            if got.weight != Spec.num(o["weight"]) { bad.append("weight \(String(describing: got.weight)) vs \(String(describing: o["weight"]))") }
            if got.fromWeight != Spec.num(o["fromWeight"]) { bad.append("fromWeight") }
            if got.note != o["note"] as? String { bad.append("note \"\(got.note ?? "nil")\" vs \"\(o["note"] as? String ?? "nil")\"") }
            if got.noteCaps != (o["noteCaps"] as? Bool ?? false) { bad.append("noteCaps") }
            if got.isReintro != (o["isReintro"] as? Bool ?? false) { bad.append("isReintro") }
            if got.bodyweight != (o["bodyweight"] as? Bool ?? false) { bad.append("bodyweight") }
            m.check(bad.isEmpty, "\(c["name"]!): \(bad.joined(separator: "; "))")
        }
        m.assertNone()
    }
    func testConstantsMatchSpec() {
        let c = Spec.constants
        let fi = c["SESSION_FOCUS_INFO"] as! [String: Any]
        for (k, f) in Progression.focus { XCTAssertEqual(Spec.decode(fi[k], as: Progression.Focus.self), f, k) }
        XCTAssertEqual(Set(c["LOWER_BODY_AREAS"] as! [String]), Progression.lowerBodyAreas)
        XCTAssertEqual(Set(c["SMALL_MUSCLE_AREAS"] as! [String]), Progression.smallMuscleAreas)
        for (k, v) in [("PROGRESSION_STALL_LIMIT", Progression.stallLimit), ("PLATEAU_MIN_EXPOSURES", Progression.plateauMinExposures),
                       ("PLATEAU_IGNORE_CHARGE_BELOW", Progression.plateauIgnoreChargeBelow), ("STALL_RESET_CUT", Progression.stallResetCut),
                       ("POWER_REP_MAX", Progression.powerRepMax), ("INCREMENT_LIGHT_UNDER_KG", Progression.incrementLightUnderKg),
                       ("INCREMENT_MAX_SHARE_OF_LOAD", Progression.incrementMaxShareOfLoad), ("RIR_CAP", Progression.rirCap),
                       ("RIR_FAST_LANE_MARGIN", Progression.rirFastLaneMargin), ("REINTRO_LOAD_CUT", Progression.reintroLoadCut),
                       ("REINTRO_LONG_BREAK_DAYS", Progression.reintroLongBreakDays),
                       ("REINTRO_LONG_BREAK_CUT", Progression.reintroLongBreakCut), ("REINTRO_EXTENDED_BREAK_DAYS", Progression.reintroExtendedBreakDays),
                       ("REINTRO_EXTENDED_BREAK_CUT", Progression.reintroExtendedBreakCut), ("REINTRO_VERY_LONG_BREAK_DAYS", Progression.reintroVeryLongBreakDays),
                       ("REINTRO_VERY_LONG_BREAK_CUT", Progression.reintroVeryLongBreakCut), ("REINTRO_ILLNESS_EXTRA_CUT", Progression.reintroIllnessExtraCut),
                       ("RETURN_REASON_VALID_DAYS", Progression.returnReasonValidDays),
                       ("REINTRO_TARGET_RIR", Double(Progression.reintroTargetRir))] {
            XCTAssertEqual(Spec.num(c[k]), v, k)
        }
        // The web cut the weight after 10 days without the lift. Strength holds for about three weeks, and a lift
        // done every 10 or 14 days was cut every time, so here a break is 21 days off all lifting.
        XCTAssertEqual(Spec.num(c["REINTRO_BREAK_DAYS"]), 10); XCTAssertEqual(Progression.reintroBreakDays, 21)
        XCTAssertEqual(c["INCREMENT_BY_EQUIPMENT"] as? [String: [String: Double]], Progression.incrementByEquipment)
        XCTAssertEqual(c["INCREMENT_EQUIPMENT_ORDER"] as? [String], Progression.incrementEquipmentOrder)
        XCTAssertEqual(c["RIR_TARGETS"] as? [String: [Double]], Progression.rirTargets)
        XCTAssertEqual(c["EFFORT_EASE_RANK"] as? [String: Int], Progression.effortEaseRank)
        let sm = c["SMALL_MUSCLE_REP_RANGE"] as! [String: Double]
        XCTAssertEqual(sm["repLow"], Progression.smallMuscleRepRange.repLow); XCTAssertEqual(sm["repHigh"], Progression.smallMuscleRepRange.repHigh)
        XCTAssertEqual((c["SMALL_SHOULDER_RE"] as? [String: String])?["regex"], Progression.smallShoulder.pattern)
    }

    // First week back with a lift lighter than one jump: never "0kg".
    func testReintroNeverSuggestsZero() throws {
        let ex = try JSONDecoder().decode(PlannedExercise.self, from: Data(#"{"name":"Made-up Squat","area":"quads_knees","sets":3,"repLow":10,"repHigh":15}"#.utf8))
        let hist = try JSONDecoder().decode([Progression.Logged].self, from: Data(#"[{"date":"2026-04-20","weight":1,"reps":12,"sets":3}]"#.utf8))
        let got = Progression.suggest(ex, focusKey: nil, history: hist, context: .init(today: "2026-06-17"), library: Spec.library)
        XCTAssertEqual(got.action, "reintroduce")
        XCTAssertEqual(got.weight, 1)
        XCTAssertFalse(got.note?.contains(" 0kg") ?? true, got.note ?? "")
    }
}
