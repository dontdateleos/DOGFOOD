import Foundation

/* What an injury flag does to one exercise (applyInjurySafety and the helpers it reads).
   A flag is { irritability, part, score? } keyed by movement, as getInjuryMovementFlags builds
   it. The swap band drops the lift, except a spine-neutral lift against a back flag, which
   stays and says so; the lighter band keeps the lift under its own name, marked
   injuryLighter. getInjuryMovementFlags builds the flags from the logged injuries. */
extension Plan.Planner {
    /// Date.now() at the frozen clock: 07:30 Brisbane on `today`.
    var nowMs: Double { localMs(today) + 7.5 * 36e5 }
    /// injSeverityNow: half-life decay from the onset (never growth before it), floored at the check-in gate.
    func injSeverityNow(_ inj: PV) -> Double {
        if !inj.truthy || inj["resolved"].truthy { return 0 }
        let onset = inj["decayFrom"].or(inj["date"]).or(.str(today)).text
        let days = max(0, (nowMs - localMs(onset)) / 864e5)
        let cur = max(0, inj["initialSeverity"].number * pow(0.5, days / inj["halfLife"].number))
        var gate = 0.0
        for g in c("INJURY_CHECKIN_GATES").arr where inj["initialSeverity"].number >= g.number { gate = g.number; break }
        return max(cur, gate)
    }
    /// getActiveInjuries: unresolved, at or over the flag severity, worst first.
    func activeInjuries() -> [PV] {
        var list: [PV] = []
        for k in slist("injury:") {
            guard let inj = sget(k), inj.truthy else { continue }
            if inj["resolved"].truthy { continue }
            let sev = injSeverityNow(inj)
            if sev >= c("REC_THRESH")["injurySeverityFlag"].number { list.append(inj.with(["currentSeverity": PV(sev)])) }
        }
        return list.planSorted { $1["currentSeverity"].number - $0["currentSeverity"].number }
    }
    func injuryMovementOf(_ inj: PV) -> String {
        if inj["movement"].truthy { return inj["movement"].text }
        let part = inj["part"].or("").text
        return c("INJURY_PART_MOVEMENT").arr.first { PlanRX.test($0[0], part) }?[1].text ?? ""
    }
    /// getInjuryMovementFlags: the worst injury per movement, as { irritability, part, currentSeverity, score, band }.
    func injuryMovementFlags() -> PV {
        var flags: PV = [:]
        for inj in activeInjuries() {
            var m = injuryMovementOf(inj)
            // A calf, an ankle or a neck loads no big movement: kept by its part, for the small lifts matched by muscle.
            if m.isEmpty, !webRules, inj["part"].truthy { m = "part:" + inj["part"].text.lowercased() }
            if m.isEmpty { continue }
            let irr = inj["irritability"].or("low")
            let score = JS.round(inj["currentSeverity"].number) + c("INJURY_IRRITABILITY_SHIFT")[irr.text].n0
            let ex = flags[m]
            if !ex.truthy || score > ex["score"].number {
                flags[m] = ["irritability": irr, "part": inj["part"], "currentSeverity": inj["currentSeverity"], "score": PV(score)]
            }
        }
        for k in flags.keys { var f = flags[k]; f["band"] = .str(injuryBandOf(f)); flags[k] = f }
        return flags
    }
    /// matchInjuryToArea: area -> the worst injury whose part maps to it.
    func matchInjuryToArea(_ injuries: [PV]) -> [String: PV] {
        var hit: [String: PV] = [:]
        for inj in injuries {
            let p = inj["part"].or("").text.lowercased()
            guard let row = c("INJURY_PART_AREA").arr.first(where: { PlanRX.test($0[0], p) }) else { continue }
            let area = row[1].text
            if area.isEmpty { continue }
            if hit[area] == nil || inj["currentSeverity"].number > hit[area]!["currentSeverity"].number { hit[area] = inj }
        }
        return hit
    }
    /// findSpineNeutralAlt: a verified spine-neutral variant of the pattern, rotating across the week.
    func findSpineNeutralAlt(_ ex: PV, _ flags: PV, _ usedNames: Set<String>?) -> PV? {
        if !ex.truthy || !ex["movement"].truthy { return nil }
        let key = ex["movement"].text + "|" + ex["area"].or("").text
        let cands = c("SPINE_NEUTRAL_BY_PATTERN")[key].arr
        let unused = usedNames.map { u in cands.filter { !u.contains($0["name"].text) } } ?? cands
        let pool = unused.isEmpty ? cands : unused
        if pool.isEmpty { return nil }
        let r = spineAltRotation % pool.count
        for cand in Array(pool[r...]) + Array(pool[..<r]) + cands {
            if let checked = applyInjurySafety(cand, flags) { spineAltRotation += 1; return checked }
        }
        return nil
    }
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
    /// Whether an injury being carried rules this library lift out.
    public func injuryRulesOut(_ exerciseId: String) -> Bool { lib[exerciseId].truthy && applyInjurySafety(lib[exerciseId], injuryMovementFlags()) == nil }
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
