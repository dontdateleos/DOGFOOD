import Foundation

/* purgeStalePlans: run once a few seconds after the app opens. Planned days after today keep
   their strength blocks, minus lifts a plan made under older rules would still carry:
     - a skill ladder's rung ("Pull-up: …") whose skill is not an active goal;
     - jumps, throws and sprints (library category power) while hypertrophy is the first goal;
     - lower-body accessories and sport prehab riding on an upper, push or pull day.
   A block that would be left with no lifts is left as it is, and so is a coach plan's session
   (details.planSessionId). Each touched day's mirror
   (planned_session) is worked out again. Returns how many lifts went. */
extension Plan.Planner {
    @discardableResult
    public func purgeStalePlans() -> Int {
        let goals = currentGoals()
        let topType = goals?["list"][0]["type"].str
        let trees = L["PROGRESSION_TREES"]["exercise"]
        var active = Set<String>()
        for sg in goals?["skillGoals"].arr ?? [] where sg["category"] == "exercise" && !sg["isMaintenance"].truthy {
            let label = trees[sg["skill"].text]["label"]
            if label.truthy { active.insert(label.text) }
        }
        let ladderLabels = trees.keys.map { trees[$0]["label"] }.filter(\.truthy).map(\.text)
        let lowerAreas: Set<String> = ["hamstrings", "calves", "quads_knees", "hips", "ankles", "glutes", "adductors"]
        var ridersLower = Set<String>()
        for e in L["BULLETPROOFING_LIBRARY"]["lower"].arr { ridersLower.insert(e["name"].text.lowercased()) }
        for id in libIds where lib[id]["runningRelevance"].truthy { ridersLower.insert(lib[id]["name"].text.lowercased()) }
        for id in ["hip_airplane", "nordic_hamstring_curl", "hill_sprint", "flying_sprint"] where lib.has(id) { ridersLower.insert(lib[id]["name"].text.lowercased()) }
        func libOf(_ ex: PV) -> PV? {
            var id = ex["exerciseId"].str
            if id == nil || id!.isEmpty || !lib.has(id!) { id = guessTags(ex["name"].truthy ? ex["name"].text : "")["exerciseId"].str }
            guard let id, !id.isEmpty, lib.has(id) else { return nil }
            return lib[id]
        }
        var removed = 0
        var touched: [String] = []
        for k in slist("weekplan:") {
            let parts = k.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 3, KeyShape.isDate(String(parts[1])), parts[2] == "am" || parts[2] == "pm" else { continue }
            let date = String(parts[1])
            if date <= today { continue }
            guard var b = sget(k), b.isObj, b["type"] == "strength", b["details"].isObj, b["details"]["exercises"].isArr else { continue }
            // A session the coach sent is the coach's: left exactly as it came.
            if b["details"]["planSessionId"].truthy { continue }
            let tag = b["details"]["workoutTag"].truthy ? b["details"]["workoutTag"].text : ""
            let all = b["details"]["exercises"].arr
            let keep = all.filter { ex in
                let nm = ex["name"].truthy ? ex["name"].text : ""
                if ex["sportWork"].truthy && ex["injuryFlagged"].truthy { return true }
                if let ladder = ladderLabels.first(where: { nm.hasPrefix($0 + ":") }), !active.contains(ladder) { return false }
                if topType == "hypertrophy", let l = libOf(ex), l["category"] == "power" { return false }
                if ["upper", "push", "pull"].contains(tag) && !ex["injuryFlagged"].truthy, let l = libOf(ex),
                   ridersLower.contains(nm.lowercased()), lowerAreas.contains(l["area"].text) { return false }
                return true
            }
            if keep.count != all.count && !keep.isEmpty {
                removed += all.count - keep.count
                b["details"]["exercises"] = .arr(keep)
                sset(k, b)
                if !touched.contains(date) { touched.append(date) }
            }
        }
        for d in touched { syncPlannedSessionMirror(d) }
        return removed
    }
}

enum KeyShape {
    static func isDate(_ s: String) -> Bool {
        let u = Array(s.utf8)
        guard u.count == 10, u[4] == 45, u[7] == 45 else { return false }
        return u.enumerated().allSatisfy { i, b in i == 4 || i == 7 || (b >= 48 && b <= 57) }
    }
}
