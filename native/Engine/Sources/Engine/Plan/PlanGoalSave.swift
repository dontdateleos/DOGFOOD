import Foundation

/* What saving the goals reads off the planner (index.html saveGoalsFromForm): the first target
   the app offers a goal that has none (benchmarkAndSuggestTarget), and where you stand against a
   goal now (getGoalCurrentValue), for its timeline. */
extension Plan.Planner {
    /// benchmarkAndSuggestTarget, for the goals save.
    public func suggestTarget(_ goalType: String) -> Plan.V? { benchmarkAndSuggestTarget(goalType) }

    /// getGoalCurrentValue: the heaviest logged weight of the target lift, the best projected time
    /// at the race distance in the last 60 days, or the longest run in the last 30.
    public func goalCurrentValue(_ g: Plan.V) -> (value: Double, unit: String)? {
        let type = g["type"].text
        let sessions = allSessions()
        if (type == "strength" || type == "hypertrophy") && g["targetExercise"].truthy && g["targetWeight"].truthy {
            let want = g["targetExercise"].text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var best: Double? = nil
            for s in sessions where s["type"] == "strength" {
                for e in s["exercises"].arr where e["name"].truthy && e["weight"].truthy {
                    if e["name"].text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == want && (best == nil || e["weight"].number > best!) { best = e["weight"].number }
                }
            }
            return best.map { ($0, "kg") }
        }
        func daysAgo(_ s: Plan.V) -> Int? { Day.number(s["date"].text).flatMap { d in Day.number(today).map { $0 - d } } }
        if type == "running" && g["targetDistance"].truthy && g["targetTime"].truthy {
            let target = g["targetDistance"].number
            var best: Double? = nil
            for s in sessions where s["type"] == "run" && s["distanceKm"].truthy && s["durationMin"].truthy {
                guard let ago = daysAgo(s), ago >= 0, ago <= 60, abs(s["distanceKm"].number - target) / target <= 0.15 else { continue }
                let t = s["durationMin"].number / s["distanceKm"].number * target
                if best == nil || t < best! { best = t }
            }
            return best.map { ($0, "min") }
        }
        if type == "running" && g["targetDistance"].truthy {
            var longest: Double? = nil
            for s in sessions where s["type"] == "run" && s["distanceKm"].truthy {
                guard let ago = daysAgo(s), ago >= 0, ago <= 30 else { continue }
                if longest == nil || s["distanceKm"].number > longest! { longest = s["distanceKm"].number }
            }
            return longest.map { ($0, "km") }
        }
        return nil
    }
}
