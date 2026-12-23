import Foundation

/* The rest of the card stack's inputs (generateRecommendations): coming back after a break, the
   two deload checks, the running flags, a hard run on a low morning, the main lifts due a
   rotation, and the three cards that look back (the week, the block, the mobility retest).
   Each returns the facts; the words are the card's (TrainMore.cards). */
extension Plan.Planner {
    public struct RunFlag: Equatable {
        public var mode: String, severity: String?
        public var distanceKm = 0.0, capKm = 0.0, thisWeek = 0.0, lastWeek = 0.0, increasePct = 0.0
    }
    public struct Rotation: Equatable { public var name: String, movement: String, streak: Int, variation: String }
    public struct Review: Equatable { public var title: String, signals: [String] }
    public struct CardFacts {
        public var returnBreak: (since: String, days: Int)? = nil
        public var deloadSignal: (reason: String, strength: String, lifts: Bool)? = nil
        public var deloadDue: Double? = nil
        public var runFlag: RunFlag? = nil
        public var jump: (longest: Double, distanceKm: Double, date: String, overPct: Double)? = nil
        public var share: Double? = nil
        public var readiness: (runType: String, slot: String, reasons: [String])? = nil
        public var rotations: [Rotation] = []
        public var week: Review? = nil
        public var block: Review? = nil
        public var retest: (signals: [String], age: Int)? = nil
    }

    /// Every input the stack reads beyond the readiness cards. `entry` is this morning's.
    public func cardFacts(entry: Plan.V, fmt: (Double, Int) -> String) -> CardFacts {
        var f = CardFacts()
        f.returnBreak = currentBreak()
        if let br = f.returnBreak, let known = sget(cn_str("RETURN_REASON_KEY")), known.truthy, known["since"] == .str(br.since) { f.returnBreak = nil }
        if let d = checkDeloadSignal() { f.deloadSignal = (d["reason"].text, d["strength"].text, d["lifts"].truthy) }
        f.deloadDue = checkDeloadDue()
        f.runFlag = checkReturnToRunFlag()
        f.jump = checkLongestRunJump()
        f.share = checkRunIntensityShare()
        f.readiness = checkHardSessionReadiness(entry, fmt: fmt)
        for m in ["squat", "push", "pull"] {
            guard let learned = preferredLift(m) else { continue }
            let v = checkVariationDue(learned["name"].text)
            if v.due { f.rotations.append(Rotation(name: learned["name"].text, movement: m, streak: v.streak, variation: v.variations[0].text)) }
        }
        f.week = weekReviewCard()
        f.block = blockReviewCard()
        f.retest = mobilityRetestCard()
        return f
    }

    /// currentBreak: the last strength session before today, when it was ten days or more ago.
    func currentBreak() -> (since: String, days: Int)? {
        let ss = allSessions().filter { $0["type"] == "strength" && $0["date"].text < today }.map { $0["date"].text }.sorted()
        guard let since = ss.last else { return nil }
        let days = Day.between(since, today)
        return Double(days) >= cn("REINTRO_BREAK_DAYS") ? (since, days) : nil
    }

    /// checkDeloadDue: five active weeks of the last eight, no drop of 30% or more between two of
    /// them, and last week at or above 90% of the finished weeks' average. Last week's volume.
    func checkDeloadDue() -> Double? {
        let all = allSessions()
        let totals: [Double] = (0...7).map { w in
            let dates = Set(shiftWeekBack(weekDates(), w))
            return all.filter { dates.contains($0["date"].text) && $0["type"] == "strength" }.reduce(0) { $0 + $1["totalVolume"].n0 }
        }
        if totals.filter({ $0 > 0 }).count < 5 { return nil }
        for i in 1...6 where totals[i + 1] > 0 {
            if (totals[i + 1] - totals[i]) / totals[i + 1] >= 0.3 { return nil }
        }
        let done = totals.dropFirst().filter { $0 > 0 }
        if done.count < 4 { return nil }
        let avg = done.reduce(0, +) / Double(done.count)
        return totals[1] >= avg * 0.9 ? totals[1] : nil
    }

    /// checkReturnToRunRule: a first run back over the cap, or this week's running against the
    /// larger of last week and the four-week average (+10% soft, +30% hard).
    func checkReturnToRunFlag() -> RunFlag? {
        let sessions = allSessions()
        let runs = sessions.filter { $0["type"] == "run" && $0["distanceKm"].truthy }.planSorted { utcMs($0["date"].text) - utcMs($1["date"].text) }
        guard let recent = runs.last else { return nil }
        let prior = runs.dropLast().filter { let d = dayDiff($0["date"].text, recent["date"].text); return d > 0 && d <= 35 }
        if prior.isEmpty {
            let anyRecent = sessions.contains { let d = dayDiff($0["date"].text, recent["date"].text); return d > 0 && d <= 35 }
            if anyRecent { return nil }
            if dayDiff(recent["date"].text, today) > cn("LONGEST_RUN_FLAG_WINDOW_DAYS_FRESH") { return nil }
            let km = recent["distanceKm"].number
            return km > 1.2 ? RunFlag(mode: "restart", severity: nil, distanceKm: km, capKm: 1.2) : nil
        }
        var thisWeek = 0.0, lastWeek = 0.0, month = 0.0
        for s in runs {
            let ago = dayDiff(s["date"].text, today), km = s["distanceKm"].number
            if ago >= 0 && ago < 7 { thisWeek += km } else if ago >= 7 && ago < 14 { lastWeek += km }
            if ago >= 7 && ago < 35 { month += km }
        }
        if lastWeek == 0 || thisWeek == 0 { return nil }
        let base = max(lastWeek, month / 4)
        let inc = (thisWeek - base) / base
        if inc > 0.30 { return RunFlag(mode: "weekly", severity: "hard", thisWeek: thisWeek, lastWeek: lastWeek, increasePct: JS.round(inc * 100)) }
        if inc > 0.10 { return RunFlag(mode: "weekly", severity: "soft", thisWeek: thisWeek, lastWeek: lastWeek, increasePct: JS.round(inc * 100)) }
        return nil
    }

    /// checkLongestRunJump: a run in the last three days more than 10% over the longest of the month before it.
    func checkLongestRunJump() -> (longest: Double, distanceKm: Double, date: String, overPct: Double)? {
        let runs = allSessions().filter { $0["type"] == "run" && $0["distanceKm"].number > 0 }
            .planSorted { a, b in a["date"].text == b["date"].text ? 0 : (a["date"].text < b["date"].text ? -1 : 1) }
        guard runs.count >= 2, let last = runs.last else { return nil }
        let ld = last["date"].text
        if dayDiff(ld, today) > cn("LONGEST_RUN_FLAG_WINDOW_DAYS_FRESH") { return nil }
        let since = shift(ld, -JS.int(cn("LONGEST_RUN_LOOKBACK_DAYS")))
        let prior = runs.dropLast().filter { $0["date"].text >= since && $0["date"].text < ld }
        guard let longest = prior.map({ $0["distanceKm"].number }).max() else { return nil }
        let km = last["distanceKm"].number
        guard km > longest * (1 + cn("LONGEST_RUN_JUMP_PCT")) else { return nil }
        return (longest, km, ld, JS.round((km / longest - 1) * 100))
    }

    /// checkRunIntensityShare: hard running over 35% of the last two weeks' running time (three runs or more).
    func checkRunIntensityShare() -> Double? {
        let since = shift(today, -JS.int(cn("RUN_INTENSITY_WINDOW_DAYS")))
        let runs = allSessions().filter { $0["type"] == "run" && $0["date"].text >= since && $0["durationMin"].number > 0 }
        if Double(runs.count) < cn("RUN_INTENSITY_MIN_RUNS") { return nil }
        let hardTypes = c("VALIDATOR_QUALITY_RUN_TYPES").strs.filter { $0 != "long" }
        var hard = 0.0, total = 0.0
        for r in runs { let m = r["durationMin"].number; total += m; if hardTypes.contains(r["runType"].text) { hard += m } }
        let share = hard / total
        return share > cn("RUN_HARD_SHARE_MAX") ? JS.round(share * 100) : nil
    }

    /// isLowerBodyHeavySession: half or more of the session's volume on the legs.
    func isLowerBodyHeavy(_ s: PV) -> Bool {
        guard s["type"] == "strength", s["exercises"].count > 0 else { return false }
        var lower = 0.0, total = 0.0
        for e in s["exercises"].arr {
            let v = e["volume"].n0
            total += v
            if ["hips", "hamstrings", "quads_knees", "calves"].contains(e["area"].text) { lower += v }
        }
        return total > 0 && lower / total >= 0.5
    }

    /// checkHardSessionReadiness: a hard run today with two of: resting HR 5 over the week's
    /// baseline, HRV down three days running, under six hours' sleep, a heavy leg day or a
    /// condensed session yesterday.
    func checkHardSessionReadiness(_ entry: PV, fmt: (Double, Int) -> String) -> (runType: String, slot: String, reasons: [String])? {
        if recoveryOff { return nil }
        var type: String? = nil, slot = ""
        let hard = c("HARD_RUN_TYPES").strs
        for sl in ["am", "pm"] {
            guard let b = sget("weekplan:\(today):\(sl)"), b["type"] == "run", b["details"].truthy else { continue }
            let rt = b["details"]["runType"].text
            if hard.contains(rt) && rt != "race" { type = rt; slot = sl }
        }
        guard let type else { return nil }
        var reasons: [String] = []
        let since = shift(today, -7)
        let dates = slist("entry:").map { String($0.dropFirst(6)) }.filter { $0 < today && $0 >= since }.sorted().reversed().prefix(7)
        var sum = 0.0, n = 0
        for d in dates { if let e = sget("entry:\(d)"), !e["restingHR"].isNullish { sum += e["restingHR"].number; n += 1 } }
        let base: Double? = n >= 3 ? sum / Double(n) : nil
        if !entry["restingHR"].isNullish, let base, entry["restingHR"].number > base + 5 {
            reasons.append("Resting HR \(entry["restingHR"].text) is \(fmt(entry["restingHR"].number - base, 1))bpm above your 7-day baseline (\(fmt(base, 1)))")
        }
        // checkHRVDecline3Day never fires while HRV_ENABLED is off.
        if !entry["durationHrs"].isNullish, entry["durationHrs"].number < 6 {
            reasons.append("Sleep \(entry["durationHrs"].text)h \u{2014} under 6h last night")
        }
        let yest = shift(today, -1)
        let heavy = allSessions().contains { $0["date"].text == yest && isLowerBodyHeavy($0) }
        if heavy {
            reasons.append("Heavy lower-body strength session yesterday \u{2014} resistance training itself suppresses HRV/recovery markers, plausibly contributing to today's readiness independent of running load")
        }
        if !heavy, let label = condensedSessionLabel(yest) {
            reasons.append("Condensed session yesterday (\(label)) \u{2014} supersets and drop sets raise internal load and perceived effort for the same volume, so recovery may lag a straight-set day")
        }
        return reasons.count >= 2 ? (type, slot, reasons) : nil
    }

    /// getCondensedSessionOnDate: the label of a strength block planned denser than straight sets.
    func condensedSessionLabel(_ date: String) -> String? {
        for sl in ["am", "pm"] {
            guard let b = sget("weekplan:\(date):\(sl)"), b["type"] == "strength" else { continue }
            let d = b["details"]
            let dm = d["densityMultiplier"].truthy ? d["densityMultiplier"].number : 1
            if dm <= 1 { continue }
            var bits: [String] = []
            if d["supersetPairs"].truthy { let n = d["supersetPairs"].number; bits.append("\(JS.str(n)) superset\(n == 1 ? "" : "s")") }
            if d["dropSetCount"].truthy { let n = d["dropSetCount"].number; bits.append("\(JS.str(n)) drop set\(n == 1 ? "" : "s")") }
            return bits.isEmpty ? "condensed" : bits.joined(separator: " \u{00B7} ")
        }
        return nil
    }

    /// buildWeekReviewCard: Sunday only. Planned against logged, the sets, what was missed.
    func weekReviewCard() -> Review? {
        if Day.weekdayMon0(today) != 6 { return nil }
        let dates = weekDates()
        let status = getWeekCompletionStatus(dates)
        let sessions = allSessions().filter { dates.contains($0["date"].text) }
        let loggedKey = Set(sessions.map { "\($0["date"].text):\($0["type"].text)" })
        let plannedDone = status.completed + status.remaining.filter { loggedKey.contains("\($0.date):\($0.type)") }.count
        if status.planned.isEmpty && sessions.isEmpty { return nil }
        var sets = 0.0, volume = 0.0
        var days = Set<String>()
        for s in sessions {
            for e in s["exercises"].arr { sets += e["sets"].n0 }
            volume += s["totalVolume"].n0
            days.insert(s["date"].text)
        }
        var plannedSets = 0.0
        for d in dates { if let r = sget("planned_session:\(d)") { for e in r["exercises"].arr { plannedSets += e["sets"].n0 } } }
        func s(_ n: Double) -> String { n == 1 ? "" : "s" }
        var out: [String] = []
        let total = Double(status.planned.count), logged = Double(sessions.count), nd = Double(days.count)
        let across = ", across <b>\(JS.str(nd)) day\(s(nd))</b>."
        if !(total > 0) {
            out.append("<b>\(JS.str(logged)) session\(s(logged))</b> logged\(logged > 0 ? across : ".")")
        } else {
            let done = min(Double(plannedDone), total), extra = max(0, logged - done)
            out.append("<b>\(JS.str(done)) of \(JS.str(total))</b> planned session\(s(total)) logged\(extra > 0 ? " and <b>\(JS.str(extra))</b> more" : "")\(logged > 0 ? across : ".")")
        }
        if sets > 0 || plannedSets > 0 {
            out.append("<b>\(JS.str(sets)) set\(s(sets))</b>\(plannedSets > 0 ? " against \(JS.str(plannedSets)) planned" : "")\(volume > 0 ? " \u{00B7} <b>\(JS.str(JS.round(volume / 1000)))k kg</b> moved" : "").")
        }
        let labels = c("WEEK_DAY_LABELS").strs
        let missed = Array(Set(status.missed.map(\.date))).sorted()
        if !missed.isEmpty {
            let names = missed.map { d in dates.firstIndex(of: d).flatMap { $0 < labels.count ? labels[$0] : nil } ?? d }
            out.append("Missed: <b>\(names.joined(separator: ", "))</b>. Not carried forward \u{2014} next week is planned from what is still necessary, not from what was skipped.")
        } else if !status.evaluable.isEmpty {
            out.append("Nothing missed.")
        }
        let pos = getBlockPosition(dates[0])
        let title = isDeloadPosition(pos.weekInBlock, pos)
            ? "Deload week closed \u{00B7} block \(pos.blocksCompleted + 1)"
            : "Week \(pos.weekInBlock) of \(pos.length) closed \u{00B7} block \(pos.blocksCompleted + 1)"
        return Review(title: title, signals: out)
    }

    /// buildBlockReviewCard: the Sunday that ends a block's deload week. What the block held, and the lifts whose top load rose.
    func blockReviewCard() -> Review? {
        if Day.weekdayMon0(today) != 6 { return nil }
        let pos = getBlockPosition(today)
        if !isDeloadPosition(pos.weekInBlock, pos) { return nil }
        let weeks = (-(pos.length - 1)...0).map { weekDatesForOffset($0) }
        let inBlock = Set(weeks.flatMap { $0 })
        let all = allSessions()
        let sessions = all.filter { inBlock.contains($0["date"].text) }
        if sessions.isEmpty { return nil }
        var sets = 0.0, volume = 0.0
        var days = Set<String>()
        var topIn: [String: Double] = [:], inOrder: [String] = [], topBefore: [String: Double] = [:]
        func key(_ e: PV) -> String { (e["name"].isNullish ? "" : e["name"].text).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        for sn in sessions {
            days.insert(sn["date"].text)
            for ex in sn["exercises"].arr {
                sets += ex["sets"].n0; volume += ex["volume"].n0
                let k = key(ex)
                if !k.isEmpty && ex["weight"].truthy {
                    if topIn[k] == nil { inOrder.append(k) }
                    topIn[k] = max(topIn[k] ?? 0, ex["weight"].number)
                }
            }
        }
        if volume == 0 { volume = sessions.reduce(0) { $0 + $1["totalVolume"].n0 } }
        for sn in all where !inBlock.contains(sn["date"].text) && sn["date"].text < weeks[0][0] {
            for ex in sn["exercises"].arr { let k = key(ex); if !k.isEmpty && ex["weight"].truthy { topBefore[k] = max(topBefore[k] ?? 0, ex["weight"].number) } }
        }
        let risen = inOrder.filter { (topBefore[$0] ?? 0) != 0 && topIn[$0]! > topBefore[$0]! }
            .planSorted { (topIn[$1]! - topBefore[$1]!) - (topIn[$0]! - topBefore[$0]!) }.prefix(4)
        func s(_ n: Double) -> String { n == 1 ? "" : "s" }
        let n = Double(sessions.count), nd = Double(days.count)
        var out = ["\(JS.str(n)) session\(s(n)) over \(pos.length) weeks, across \(JS.str(nd)) day\(s(nd)).",
                   "\(JS.str(sets)) set\(s(sets))\(volume > 0 ? " \u{00B7} \(JS.str(JS.round(volume / 1000)))k kg moved" : "")."]
        if !risen.isEmpty {
            let names = risen.map { k -> String in
                let label = sessions.flatMap { $0["exercises"].arr }.first { key($0) == k }?["name"].text ?? k
                return "\(label) \(JS.str(topBefore[k]!))\u{2192}\(JS.str(topIn[k]!))kg"
            }
            out.append("Top load up: " + names.joined(separator: " \u{00B7} ") + ".")
        } else {
            out.append("No lift set a new top load this block \u{2014} which is what a block spent building volume looks like.")
        }
        out.append("Block \(pos.blocksCompleted + 2) starts tomorrow. Loads reintroduce about 10% down; that is the plan working, not lost ground.")
        return Review(title: "Block \(pos.blocksCompleted + 1) closed \u{00B7} \(pos.length) weeks", signals: out)
    }

    /// buildMobilityRetestCard: four weeks or more since the screen, on the last day of a deload
    /// or just after a mobility skill moved a level. (An injury crossing under the flag since
    /// yesterday is the third reason; the check-in gates hold every rated injury at or over the
    /// flag, so it cannot happen and is left out.)
    func mobilityRetestCard() -> (signals: [String], age: Int)? {
        guard let a = sget("settings:mobilityAssessment"), a.truthy, a["lastUpdated"].truthy else { return nil }
        let last = a["lastUpdated"].text
        guard Day.number(last) != nil else { return nil }
        let age = Day.between(last, today)
        if age < 0 || Double(age) < cn("MOBILITY_RETEST_FLOOR_DAYS") { return nil }
        var reasons: [String] = []
        let pos = getBlockPosition(today)
        if Day.weekdayMon0(today) == 6 && isDeloadPosition(pos.weekInBlock, pos) {
            reasons.append("Last day of a deload \u{2014} rested, and on the \(pos.length)-week rhythm the block already runs.")
        }
        let moved = (currentGoals(today)?["skillGoals"].arr ?? []).filter { sg in
            sg["category"] == "mobility" && sg["advancedOn"].truthy && Day.number(sg["advancedOn"].text).map { _ in dayDiff(sg["advancedOn"].text, today) <= 2 } == true
        }
        if !moved.isEmpty {
            let trees = L["PROGRESSION_TREES"]["mobility"]
            let names = moved.map { sg in trees[sg["skill"].text]["label"].truthy ? trees[sg["skill"].text]["label"].text : sg["skill"].text }
            reasons.append("\(names.joined(separator: " and ")) moved a level \u{2014} the joints behind it have changed since the last reading.")
        }
        if reasons.isEmpty { return nil }
        let months = c("STAMP_MONTHS").strs
        let parts = last.split(separator: "-")
        let stamp = parts.count == 3 ? "\(parts[2]) \(months[(Int(parts[1]) ?? 1) - 1])" : ""
        reasons.append("Last rated \(stamp), \(age) days ago. Test at the same time of day as last time, and not within two hours of waking if you are rating your spine \u{2014} a reading taken under different conditions is a different reading.")
        return (reasons, age)
    }

    /// autoApplyAdvice's deload step: whether the deload card goes (this or next week is
    /// already a deload, the block's auto deload was applied or undone, or the block ends next
    /// week anyway), or the week it would pull the deload forward to. `settled(start)` says
    /// whether autoAdjust:deload:<start> already holds the rule.
    public func autoDeloadStep(settled: (String) -> Bool) -> (drop: Bool, pull: Int?, start: String) {
        let pos = getBlockPosition(today)
        let nextMon = shift(weekStartFor(today), 7)
        if isDeloadWeek(today) || isDeloadWeek(nextMon) || (pos.started && settled(pos.start)) { return (true, nil, pos.start) }
        let early = pos.started && getBlockConfig().early[pos.start].truthy
        guard pos.started && !early else { return (false, nil, pos.start) }
        let n = pos.weekInBlock + 1
        if n == pos.length && isDeloadPosition(pos.length, pos) { return (true, nil, pos.start) }
        if Double(n) >= cn("BLOCK_LENGTH_MIN") && n < pos.length { return (false, n, pos.start) }
        return (false, nil, pos.start)
    }
    /// pullDeloadForward(pos, n, { auto: true }). Not ported: rebuilding the planned weeks after this one.
    public func pullDeloadAuto(_ n: Int) -> Bool { pullDeloadForward(getBlockPosition(today), n, ["auto": true]) }
    /// The early-deload log's key (EARLY_DELOAD_KEY).
    public var earlyDeloadKey: String { cn_str("EARLY_DELOAD_KEY") }
    /// endBlockAtThisWeek(true), for an accepted deload card.
    public func endBlockNow() -> Bool { endBlockAtThisWeek(true) }
}
