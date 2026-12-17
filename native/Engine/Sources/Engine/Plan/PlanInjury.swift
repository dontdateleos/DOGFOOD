import Foundation

/* What a newly logged injury changes in the plan (injuryPlanChanges / injurySafeStandIn): every
   planned strength block from today on goes through applyInjurySafety; a lift it removes gets the
   closest safe lift from the library (same muscle first, then the same kind of lift, never one
   already in that session), and a lift with no safe stand-in is left out. A lighter band keeps
   the lift and is listed. Today's session is skipped once it is under way. */
extension Plan.Planner {
    public struct InjurySwap: Equatable {
        public let from: String
        public let to: String?
        public let lighter: Bool
    }
    public struct InjuryChange {
        public let key: String
        public let date: String
        public let block: Plan.V
        public let swaps: [InjurySwap]
    }

    func injurySafeStandIn(_ ex: PV, _ flags: PV, _ taken: Set<String>) -> PV? {
        let exId = ex["exerciseId"].text
        let g: PV = ex["exerciseId"].truthy && lib[exId].truthy ? lib[exId] : (guessTags(ex["name"].or("").text).truthy ? guessTags(ex["name"].or("").text) : [:])
        let area = ex["area"].or(g["area"])
        var cat: PV = .null
        if ex["exerciseId"].truthy, lib[exId].truthy, lib[exId]["category"].truthy { cat = lib[exId]["category"] }
        else if g["exerciseId"].truthy, lib[g["exerciseId"].text].truthy, lib[g["exerciseId"].text]["category"].truthy { cat = lib[g["exerciseId"].text]["category"] }
        let lowerAreas = ["quads_knees", "hamstrings", "glutes", "calves", "hips", "adductors"]
        let lower = area.str.map { lowerAreas.contains($0) } ?? false
        let tier = c("HYPERTROPHY_TIER_RANK")
        let ids = libIds.filter { id in
            let e = lib[id]
            guard e.truthy, e["name"].truthy, !taken.contains(e["name"].text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) else { return false }
            if PlanRX.test("bodyweight", e["equipment"][0].or("").text) && cat != .str("bodyweight") { return false }
            let ea = e["area"].str
            let sameArea = e["area"] == area
            let sameSide = lower ? (ea.map { lowerAreas.contains($0) } ?? false) : !(ea.map { lowerAreas.contains($0) } ?? false)
            if !(sameArea || (sameSide && e["category"] == cat)) { return false }
            let safe = applyInjurySafety(["name": e["name"], "area": e["area"], "movement": e["movement"], "exerciseId": .str(id)], flags)
            return safe != nil && !safe!["injuryFlagged"].truthy
        }.planSorted { a, b in
            let la = lib[a], lb = lib[b]
            let r1 = (lb["area"] == area ? 1.0 : 0) - (la["area"] == area ? 1.0 : 0)
            if r1 != 0 { return r1 }
            let r2 = (lb["category"] == cat ? 1.0 : 0) - (la["category"] == cat ? 1.0 : 0)
            if r2 != 0 { return r2 }
            return tier[lb["hypertrophyTier"].text].n0 - tier[la["hypertrophyTier"].text].n0
        }
        guard let id = ids.first else { return nil }
        let e = lib[id]
        return ex.with(["name": e["name"], "exerciseId": .str(id), "area": e["area"], "secondaryArea": e["secondaryArea"].or(""),
                        "movement": e["movement"], "injurySwap": ex["name"]])
    }

    /// injuryPlanChanges: each planned strength block from today on that the injuries change.
    public func injuryPlanChanges() -> [InjuryChange] {
        let flags = injuryMovementFlags()
        guard flags.truthy, !flags.entries.isEmpty else { return [] }
        let key = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var out: [InjuryChange] = []
        for k in slist("weekplan:") where k.count >= 19 && String(k.dropFirst(9).prefix(10)) >= today {
            guard let blk = sget(k), blk.truthy, blk["type"] == "strength", case .arr(let list) = blk["details"]["exercises"] else { continue }
            let date = String(k.dropFirst(9).prefix(10))
            if date == today, let lg = sget("logging:\(today)"), lg["at"].truthy { continue }   // a session under way is yours
            var taken = Set(list.map { key($0["name"].or("").text) })
            var swaps: [InjurySwap] = [], next: [PV] = []
            for ex in list {
                if ex["isSkillWork"].truthy { next.append(ex); continue }
                let mv = ex["movement"].truthy ? ex["movement"] : .str(movementOfName(ex["name"].or("").text))
                if let safe = applyInjurySafety(ex.with(["movement": mv]), flags) {
                    next.append(ex)
                    if safe["injuryLighter"].truthy { swaps.append(.init(from: ex["name"].text, to: nil, lighter: true)) }
                    continue
                }
                if let alt = injurySafeStandIn(ex, flags, taken) {
                    taken.insert(key(alt["name"].text)); next.append(alt)
                    swaps.append(.init(from: ex["name"].text, to: alt["name"].text, lighter: false))
                } else { swaps.append(.init(from: ex["name"].text, to: nil, lighter: false)) }
            }
            if !swaps.isEmpty {
                out.append(.init(key: k, date: date, block: blk.with(["details": blk["details"].with(["exercises": .arr(next)])]), swaps: swaps))
            }
        }
        return out
    }
}
