import Foundation

/* What an injury flag does to one exercise (applyInjurySafety and the helpers it reads).
   A flag is { irritability, part, score? } keyed by movement, as getInjuryMovementFlags builds
   it. The swap band drops the lift, except a spine-neutral lift against a back flag, which
   stays and says so; the lighter band keeps the lift under its own name, marked
   injuryLighter. Building the flags from logged injuries is not ported yet. */
extension Plan.Planner {
    /// injuryBandOf: 'planned' | 'lighter' | 'swap'.
    func injuryBandOf(_ flag: PV) -> String {
        if !flag.truthy { return "planned" }
        if flag["score"].isNullish {
            return flag["irritability"] == "high" ? "swap" : flag["irritability"] == "moderate" ? "lighter" : "planned"
        }
        let b = c("INJURY_PAIN_BANDS"), s = flag["score"].number
        return s >= b["swapFrom"].number ? "swap" : s >= b["lighterFrom"].number ? "lighter" : "planned"
    }
    func injuryFlagStrength(_ f: PV) -> Double {
        let rank: [String: Double] = ["planned": 0, "lighter": 1, "swap": 2]
        let irr: [String: Double] = ["low": 1, "moderate": 2, "high": 3]
        let tail: Double = !f["score"].isNullish ? f["score"].number : (irr[f["irritability"].str ?? ""] ?? 1)
        return rank[injuryBandOf(f)]! * 100 + tail
    }
    /// injuryFlagFor: squat and lunge cover each other; the stricter flag decides.
    func injuryFlagFor(_ movement: String?, _ flags: PV) -> PV? {
        guard let movement, !movement.isEmpty, flags.truthy else { return nil }
        let fam = c("INJURY_MOVEMENT_FAMILY")[movement]
        let moves = fam.isArr ? fam.strs : [movement]
        return moves.map { flags[$0] }.filter { $0.truthy }.planSorted { injuryFlagStrength($1) - injuryFlagStrength($0) }.first
    }
    /// isolationInjuryFlag: isolation lifts have no movement to match, so the part is matched to the muscle.
    func isolationInjuryFlag(_ ex: PV, _ flags: PV) -> PV? {
        guard ex.truthy, ex["movement"] == "isolation", flags.truthy else { return nil }
        let table = c("INJURY_PART_ISO_AREAS").arr
        return flags.entries.map { $0.1 }.filter { f in
            f.truthy && f["part"].truthy && table.contains { row in
                PlanRX.test(row[0], f["part"].text.lowercased()) && row[1].strs.contains(ex["area"].text)
            }
        }.planSorted { injuryFlagStrength($1) - injuryFlagStrength($0) }.first
    }
    func isSpinePart(_ part: PV) -> Bool {
        PlanRX.test("back|spine|lumbar|thoracic|sacro|si joint", part.truthy ? part.text : "", i: true)
    }
    func applyInjurySafety(_ ex: PV, _ flags: PV) -> PV? {
        if !ex.truthy || !ex["movement"].truthy || !flags.truthy { return ex }
        guard let flag = injuryFlagFor(ex["movement"].text, flags) ?? isolationInjuryFlag(ex, flags) else { return ex }
        let band = injuryBandOf(flag)
        if band == "swap" {
            if ex["spineLoad"] == "low" && isSpinePart(flag["part"]) {
                return ex.with(["name": .str("\(ex["name"].text) (spine-neutral — \(flag["part"].text) flagged high)"), "injuryFlagged": true])
            }
            return nil
        }
        if band == "lighter" { return ex.with(["injuryFlagged": true, "injuryLighter": ["part": flag["part"]]]) }
        return ex
    }
}
