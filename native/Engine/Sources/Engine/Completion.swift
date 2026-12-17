import Foundation

/* Planned against done, for lifting and running (getWeekCompletionStatus), the pattern across
   several finished weeks (detectCompletionPattern), and what to keep when a session was missed
   earlier in the week (getRemainingWeekDemand): the remaining work is re-ranked by the goals,
   and nothing is crammed back in. */
extension Plan.Planner {
    struct PlannedSession { var date: String; var slot: String; var type: String }
    struct WeekCompletion {
        var planned: [PlannedSession]; var evaluable: [PlannedSession]; var missed: [PlannedSession]; var remaining: [PlannedSession]
        var completed: Int
        var completionRatio: Double? { evaluable.isEmpty ? nil : Double(completed) / Double(evaluable.count) }
    }
    func getWeekCompletionStatus(_ dates: [String]) -> WeekCompletion {
        var logged: [String: Int] = [:]
        for s in allSessions() where s["type"] == "strength" || s["type"] == "run" { logged["\(s["date"].text):\(s["type"].text)", default: 0] += 1 }
        var planned: [PlannedSession] = []
        for date in dates {
            for slot in ["am", "pm"] {
                guard let b = sget("weekplan:\(date):\(slot)"), b.truthy, b["type"] == "strength" || b["type"] == "run" else { continue }
                planned.append(PlannedSession(date: date, slot: slot, type: b["type"].text))
            }
        }
        let evaluable = planned.filter { $0.date < today }   // only past days can be missed
        let remaining = planned.filter { $0.date >= today }
        let missed = evaluable.filter { logged["\($0.date):\($0.type)"] == nil }
        return WeekCompletion(planned: planned, evaluable: evaluable, missed: missed, remaining: remaining, completed: evaluable.count - missed.count)
    }

    /// detectCompletionPattern: only whole past weeks count, and one miss is not a pattern.
    func detectCompletionPattern(_ weeksBackIn: Int = 3) -> PV {
        let weeksBack = weeksBackIn == 0 ? 3 : weeksBackIn
        let thisWeek = weekDates()
        var ratios: [Double] = []
        for w in 1...weeksBack {
            let st = getWeekCompletionStatus(shiftWeekBack(thisWeek, w))
            if !st.evaluable.isEmpty { ratios.append(st.completionRatio!) }
        }
        if ratios.count < 2 { return ["pattern": "insufficient_data", "weeksChecked": PV(ratios.count)] }
        let avg = ratios.reduce(0, +) / Double(ratios.count)
        if avg < 0.6 && ratios.allSatisfy({ $0 < 0.8 }) {
            return ["pattern": "under_completing", "avgRatio": PV(JS.round(avg * 100) / 100), "weeksChecked": PV(ratios.count)]
        }
        var weeksWithExtra = 0
        for w in 1...weeksBack {
            let dates = shiftWeekBack(thisWeek, w)
            let loggedCount = allSessions().filter { ($0["type"] == "strength" || $0["type"] == "run") && dates.contains($0["date"].text) }.count
            let st = getWeekCompletionStatus(dates)
            if !st.planned.isEmpty && loggedCount > st.planned.count { weeksWithExtra += 1 }
        }
        if Double(weeksWithExtra) >= (Double(weeksBack) * 0.66).rounded(.up) {
            return ["pattern": "over_completing", "weeksChecked": PV(weeksBack), "weeksWithExtra": PV(weeksWithExtra)]
        }
        return ["pattern": "on_track", "avgRatio": PV(JS.round(avg * 100) / 100), "weeksChecked": PV(ratios.count)]
    }

    /// The roles part of getAthleteState: primary (the first two), secondary or maintain, per discipline.
    func athleteRoles(_ goalList: [PV]) -> [String: String] {
        var roles: [String: String] = [:]
        var primaries = 0
        let D = c("GOAL_DOMAIN")
        for g in goalList {
            let d = D[g["type"].text].truthy ? D[g["type"].text].text : g["type"].text
            if roles[d] != nil { continue }
            if g["isMaintenance"].truthy { roles[d] = "maintain" }
            else if primaries < 2 { primaries += 1; roles[d] = "primary" }
            else { roles[d] = "secondary" }
        }
        return roles
    }

    /// getRemainingWeekDemand. `dates` stands in for getWeekDates() (the week, Monday first).
    func getRemainingWeekDemand(_ datesIn: [String]? = nil) -> PV? {
        let st = getWeekCompletionStatus(datesIn ?? weekDates())
        if st.missed.isEmpty { return nil }
        guard let goals = currentGoals(today), goals["list"].count > 0 else { return nil }
        let list = goals["list"].arr
        let topGoal = list[0]
        func tally(_ xs: [PlannedSession]) -> [(String, Int)] {
            var out: [(String, Int)] = []
            for x in xs { if let i = out.firstIndex(where: { $0.0 == x.type }) { out[i].1 += 1 } else { out.append((x.type, 1)) } }
            return out
        }
        let remainingByType = tally(st.remaining), missedByType = tally(st.missed)
        func describe(_ o: [(String, Int)]) -> String { o.map { "\($0.1) \($0.0) session\($0.1 > 1 ? "s" : "")" }.joined(separator: " and ") }
        if remainingByType.isEmpty {
            return ["missedCount": PV(st.missed.count),
                    "reason": .str("\(describe(missedByType)) missed earlier this week, and nothing's left scheduled to adjust — no need to cram anything into what's left, there isn't anything left. Worth just picking back up next week rather than trying to make it up.")]
        }
        let roles = athleteRoles(list)
        func roleOf(_ type: String) -> String { topGoal["type"] == "hyrox" ? "primary" : (roles[type == "strength" ? "lift" : "run"] ?? "secondary") }
        let rank: [String: Double] = ["primary": 0, "secondary": 1, "maintain": 2]
        let keep = st.remaining.planSorted { a, b in
            let r = rank[roleOf(a.type)]! - rank[roleOf(b.type)]!
            return r != 0 ? r : (a.date < b.date ? -1 : 1)
        }.map { r -> (PlannedSession, String) in (r, roleOf(r.type)) }
        let missedPrimary = st.missed.contains { roleOf($0.type) == "primary" }
        let keepPrimary = keep.filter { $0.1 == "primary" }
        let names = ["strength": "lifting", "run": "running"]
        let dropText = cn_str("MISSED_SESSION_DROP_ORDER_TEXT")
        let note: String
        if !keepPrimary.isEmpty {
            var seen: [String] = []
            for k in keepPrimary { let n = names[k.0.type] ?? "undefined"; if !seen.contains(n) { seen.append(n) } }
            note = "prioritize the remaining \(seen.joined(separator: " and ")) at full — that is your main focus\(missedPrimary ? ", and the miss does not change what it needs" : ""). \(dropText)"
        } else {
            note = "still scheduled: \(describe(remainingByType)) — keep them as planned. \(dropText)"
        }
        return ["missedCount": PV(st.missed.count),
                "keep": .arr(keep.map { ["date": .str($0.0.date), "slot": .str($0.0.slot), "type": .str($0.0.type), "role": .str($0.1)] }),
                "dropFirst": c("MISSED_SESSION_DROP_ORDER"),
                "reason": .str("\(describe(missedByType)) missed earlier this week. Rather than trying to fit those in on top of what's already planned, \(note)")]
    }
}
