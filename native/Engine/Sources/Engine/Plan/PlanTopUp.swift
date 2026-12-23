import Foundation

/* Build › Program › More: Top up (topUpSmallMuscleWork) and Rebalance week (its button's handler).
   Both change the planned weeks in place and say what they did. Undo is the caller's: it keeps
   the records as they were before. */
extension Plan.Planner {
    public struct TopUpResult: Equatable {
        public var added: [(date: String, name: String)]
        public var missed: [String]
        public static func == (a: Self, b: Self) -> Bool {
            a.missed == b.missed && a.added.map { $0.date + "|" + $0.name } == b.added.map { $0.date + "|" + $0.name }
        }
    }

    /// syncPlannedSessionMirror: planned_session:<date> mirrors the day's strength block, or goes.
    func syncPlannedSessionMirror(_ date: String) {
        var strength: PV? = nil
        for slot in ["am", "pm"] { if let b = sget("weekplan:\(date):\(slot)"), b["type"] == "strength" { strength = b; break } }
        let exercises = strength?["details"]["exercises"] ?? .undef
        if exercises.count > 0 {
            sset("planned_session:\(date)", ["date": .str(date), "exercises": exercises, "workoutTag": strength!["details"]["workoutTag"]])
        } else { sdel("planned_session:\(date)") }
    }

    /// TOP UP: THE FLOOR, WITHOUT REGENERATING. Adds the direct small-muscle work (the arm floor,
    /// or your priority muscles) a planned week is short of into the strength days it already has,
    /// from today on and never on a day already lifted. A day takes an addition only if it still
    /// fits its session length (five minutes of give); the day with the most time to spare first.
    public func topUpSmallMuscleWork() -> TopUpResult {
        let st = setup() ?? .undef
        let sl = parseIntJS(st["sessionLength"])
        let sessionLength = sl.isNaN || sl == 0 ? 60 : sl
        let goals = currentGoals(today)
        let goalType: String? = { let g = goals?["list"][0] ?? .undef; return g.truthy ? g["type"].str : nil }()
        let loggedDates = Set(allSessions().filter { $0["type"] == "strength" }.map { $0["date"].text })
        let personalSets = personalSetsByCategory()
        let equipment = equipmentPrefs()
        let flags = injuryMovementFlags()
        let priorities = priorityMuscles()
        let TTA = c("TAG_TO_AREAS")
        let thisWeek = weekStartFor(today)
        var byWeek: [String: [(key: String, date: String, block: PV)]] = [:]
        for k in slist("weekplan:") {
            let parts = k.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3, parts[1].count == 10, ["am", "pm"].contains(parts[2]), Day.number(parts[1]) != nil else { continue }
            let date = parts[1]
            if date < thisWeek { continue }
            guard let block = sget(k), block["type"] == "strength", block["details"]["exercises"].isArr else { continue }
            byWeek[weekStartFor(date), default: []].append((k, date, block))
        }
        var added: [(date: String, name: String)] = [], missed: [String] = []
        func areaOf(_ ex: PV) -> String {
            if ex["area"].truthy { return ex["area"].text }
            let g = guessTags(ex["name"].or("").text)
            return g.truthy && g["primary"].truthy ? g["primary"].text : ""
        }
        for wk in byWeek.keys.sorted() {
            var days = byWeek[wk]!
            let isDeload = isDeloadWeek(wk)
            let floor = smallMuscleFloor(goalType, isDeload, lengthsByDay ? days.reduce(0.0) { $0 + lengthOn($1.date, sessionLength) } : Double(days.count) * sessionLength, priorities)
            var usedNames = Set<String>()
            for d in days { for ex in d.block["details"]["exercises"].arr {
                let le = ex["exerciseId"].truthy ? libEx(ex["exerciseId"].text) : .undef
                markMovementUsed(le.truthy ? le : ex, &usedNames)
            } }
            var directPicksByArea: [String: Int] = [:]
            let weekRotationIndex = rotationIndexFor(wk)
            var changed: [Int] = []
            for (area, want) in floor {
                func have() -> Double {
                    days.reduce(0) { a, d in a + d.block["details"]["exercises"].arr.reduce(0) { b, ex in b + (areaOf(ex) == area ? ex["sets"].n0 : 0) } }
                }
                var guardN = 0
                while guardN < 4 && have() < want {
                    guardN += 1
                    func slack(_ i: Int) -> Double {
                        let d = days[i]
                        let sessionLength = lengthOn(d.date, sessionLength)
                        return sessionLength - (strengthMinutes(d.block["details"]["exercises"].arr, d.block["details"]["plannedFocus"].str, personalSets, sessionLength) ?? 0)
                    }
                    func hasArea(_ i: Int) -> Double { days[i].block["details"]["exercises"].arr.contains { areaOf($0) == area } ? 1 : 0 }
                    let open = days.indices.filter { i in
                        let d = days[i]
                        let tagAreas = TTA[d.block["details"]["workoutTag"].text]
                        // A coach plan's session (planSessionId) counts towards the week but takes nothing.
                        return d.date >= today && !loggedDates.contains(d.date) && !d.block["details"]["planSessionId"].truthy
                            && (tagAreas.truthy ? tagAreas : TTA["full_body"]).strs.contains(area)
                    }.planSorted { a, b in
                        let h = hasArea(a) - hasArea(b)
                        return h != 0 ? h : slack(b) - slack(a)
                    }
                    var placed = false
                    for i in open {
                        let args = GapArgs(tag: "full_body", onlyArea: area, weekSetsByArea: [area: 0], daysRemaining: 1, goalType: goalType,
                                           maxPicks: 1, emphasisAreas: [area], blockPhase: "accumulation", bodyweightOnly: equipment.bodyweightAll,
                                           weekRotationIndex: weekRotationIndex, blockProgressionFactor: 0, growthBlock: false, flags: flags)
                        let picks = selectVolumeGapAccessories(args, usedNames: &usedNames, directPicksByArea: &directPicksByArea)
                        guard var pk = picks.first else { break }
                        let focus = days[i].block["details"]["plannedFocus"].str
                        assignPrescription(&pk, focus, personalSets)
                        if isDeload { pk["sets"] = .num(max(2, ((pk["sets"].truthy ? pk["sets"].number : 3) * cn("DELOAD_CUT")).rounded(.up))) }
                        pk["armFloor"] = .bool(true)
                        let trial = days[i].block["details"]["exercises"].arr + [pk]
                        let sessionLength = lengthOn(days[i].date, sessionLength)
                        let est = strengthMinutes(trial, focus, personalSets, sessionLength) ?? 0
                        if est > sessionLength + 5 { usedNames.remove(pk["name"].text); continue }
                        days[i].block["details"]["exercises"].append(pk)
                        if !changed.contains(i) { changed.append(i) }
                        added.append((days[i].date, pk["name"].text))
                        placed = true
                        break
                    }
                    if !placed { let n = c("BODY_AREAS")[area]; missed.append(n.truthy ? n.text : area); break }
                }
            }
            for i in changed {
                sset(days[i].key, days[i].block)
                syncPlannedSessionMirror(days[i].date)
            }
        }
        var seen = Set<String>()
        return TopUpResult(added: added, missed: missed.filter { seen.insert($0).inserted })
    }

    public struct RebalanceResult: Equatable { public var ok: Bool; public var message: String }

    /// Rebalance week: this week's sessions from today on, spread evenly over the days you train
    /// (two seats a day when two a day is fine), in their order.
    public func rebalanceWeek() -> RebalanceResult {
        if !webRules { return spreadWeek() }
        let multi = setup()?["multiSessionOk"].truthy ?? false
        let dates = trainableDatesIn(weekDates().filter { $0 >= today })
        var seats: [(date: String, slot: String)] = []
        for d in dates { seats.append((d, "am")); if multi { seats.append((d, "pm")) } }
        var blocks: [(date: String, slot: String, value: PV)] = []
        for d in weekDates() { for s in ["am", "pm"] { if let v = sget("weekplan:\(d):\(s)"), d >= today { blocks.append((d, s, v)) } } }
        // A coach plan's session (planSessionId) stays on its day; the rest spread over the seats left.
        let fixed = blocks.filter { $0.value["details"]["planSessionId"].truthy }
        if !fixed.isEmpty {
            seats.removeAll { s in fixed.contains { $0.date == s.date && $0.slot == s.slot } }
            blocks.removeAll { $0.value["details"]["planSessionId"].truthy }
            if blocks.isEmpty { return RebalanceResult(ok: false, message: "Coach sessions stay on their days") }
        }
        if blocks.isEmpty || seats.count < blocks.count { return RebalanceResult(ok: false, message: "Not enough open days to rebalance") }
        for b in blocks { sdel("weekplan:\(b.date):\(b.slot)") }
        for (i, b) in blocks.enumerated() {
            let seat = seats[JS.int(JS.round(Double(i * (seats.count - 1)) / Double(max(1, blocks.count - 1))))]
            sset("weekplan:\(seat.date):\(seat.slot)", b.value)
            syncPlannedSessionMirror(seat.date)
        }
        return RebalanceResult(ok: true, message: "Upcoming sessions rebalanced")
    }

    /// The lifts and runs still ahead, spread over the open days in their order, mornings first.
    /// A day with something logged or under way is finished; mobility, sport and coach sessions
    /// stay where they are; one session left has nothing to spread from.
    func spreadWeek() -> RebalanceResult {
        let logged = loggedDates()
        func closed(_ d: String) -> Bool { logged.contains(d) || (sget("logging:\(d)")?["at"].truthy ?? false) }
        let open = weekDates().filter { $0 >= today && !closed($0) }
        var blocks: [(date: String, slot: String, value: PV)] = [], fixed = Set<String>(), coach = false
        for d in open {
            for s in ["am", "pm"] {
                guard let v = sget("weekplan:\(d):\(s)") else { continue }
                let moves = (v["type"] == "strength" || v["type"] == "run") && !v["details"]["planSessionId"].truthy && !v["details"]["locked"].truthy
                    && !v["details"]["sport"].truthy && !v["details"]["race"].truthy
                if v["details"]["planSessionId"].truthy { coach = true }
                if moves { blocks.append((d, s, v)) } else { fixed.insert("\(d):\(s)") }
            }
        }
        if blocks.isEmpty { return RebalanceResult(ok: false, message: coach ? "Coach sessions stay on their days" : "Nothing left to move this week") }
        if blocks.count == 1 { return RebalanceResult(ok: false, message: "One session left, so nothing to spread") }
        let days = trainableDatesIn(open)
        var seats = days.filter { !fixed.contains("\($0):am") }.map { (date: $0, slot: "am") }
        if setup()?["multiSessionOk"].truthy ?? false {
            for d in days where seats.count < blocks.count && !fixed.contains("\(d):pm") { seats.append((d, "pm")) }
            seats.sort { ($0.date, $0.slot) < ($1.date, $1.slot) }
        }
        if seats.count < blocks.count { return RebalanceResult(ok: false, message: "Not enough open days to rebalance") }
        for b in blocks { sdel("weekplan:\(b.date):\(b.slot)") }
        for (i, b) in blocks.enumerated() {
            let seat = seats[JS.int(JS.round(Double(i * (seats.count - 1)) / Double(blocks.count - 1)))]
            sset("weekplan:\(seat.date):\(seat.slot)", b.value)
        }
        for d in Set(blocks.map(\.date) + seats.map(\.date)) { syncPlannedSessionMirror(d) }
        return RebalanceResult(ok: true, message: "Upcoming sessions rebalanced")
    }
}
