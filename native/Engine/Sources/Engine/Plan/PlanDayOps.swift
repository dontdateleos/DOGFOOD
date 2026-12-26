import Foundation

/* The day's own changes (the old app's day menu, openDayActions, and Today's plan buttons): move a
   day onto another, clear it, mark it not training (dayoff:<date>), skip today's session, trim it to
   the main lifts, lift before the run, and swap a day for the best session the week still needs
   (swapDayForBest). Each one changes the store and says what it did, in the old app's words; Undo
   is the caller's (it keeps the records as they were). */
extension Plan.Planner {
    public struct DayOpResult: Equatable {
        public var ok: Bool
        public var message: String
    }

    static let weekDayShort = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// logDateWords: Today, Yesterday, else "Wed 24 Jun".
    public func logDateWords(_ ds: String) -> String {
        if ds == today { return "Today" }
        if ds == Day.shift(today, -1) { return "Yesterday" }
        let p = ds.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return ds }
        return "\(Self.weekDayShort[Day.weekdayMon0(ds)]) \(p[2]) \(Self.monthShort[p[1] - 1])"
    }

    /// sessionTitle: what a planned block is called.
    public func sessionTitle(_ b: Plan.V?) -> String {
        guard let b, b.truthy else { return "Today\u{2019}s plan" }
        let d = b["details"]
        // A coach's session goes by the coach's name for it.
        if d["planSessionId"].truthy, let n = d["planName"].str, !n.isEmpty { return String(n.prefix(60)) }
        switch b["type"].text {
        case "strength": return c("WORKOUT_TAG_LABELS")[d["workoutTag"].text].str ?? "Strength"
        case "run":
            if d["walkRun"].truthy { return "Walk-run" }
            return c("RUN_TYPE_LABELS")[d["runType"].text].str ?? "Run"
        case "mobility": return "Mobility"
        default: return "Today\u{2019}s plan"
        }
    }

    /// dayPlanWords: the day's sessions by name, " + " between two.
    func dayPlanWords(_ a: [String: Plan.V]) -> String {
        ["am", "pm"].compactMap { a[$0] }.map { sessionTitle($0) }.joined(separator: " + ")
    }

    /// Cardio other than a run fills no day: the day's planned session is still to do.
    func loggedDates() -> Set<String> { Set(allSessions().filter { $0["type"] != "cardio" }.map { $0["date"].text }) }
    public func dayOff(_ date: String) -> Bool { isDayOff(date) }
    public func deloadWeek(_ date: String) -> Bool { isDeloadWeek(date) }
    func setDayOff(_ date: String, _ on: Bool, nowMs: Double) {
        if on { sset("dayoff:\(date)", ["date": .str(date), "at": .num(nowMs.rounded())]) } else { sdel("dayoff:\(date)") }
    }

    /// moveDayPlan: the two days trade both slots and a not-training mark. Only today and the days
    /// ahead, never a day with a session logged on it.
    public func moveDay(_ from: String, to: String, nowMs: Double) -> DayOpResult {
        guard from != to else { return .init(ok: false, message: "") }
        if from < today || to < today { return .init(ok: false, message: "Only today and the days ahead can move") }
        let logged = loggedDates()
        if logged.contains(from) || logged.contains(to) {
            return .init(ok: false, message: "\(logDateWords(logged.contains(from) ? from : to)) already has a session logged")
        }
        var a: [String: Plan.V] = [:], b: [String: Plan.V] = [:]
        for s in ["am", "pm"] { if let v = sget("weekplan:\(from):\(s)") { a[s] = v }; if let v = sget("weekplan:\(to):\(s)") { b[s] = v } }
        let offA = isDayOff(from), offB = isDayOff(to)
        let none = a.isEmpty && b.isEmpty
        if none && offA == offB { return .init(ok: false, message: "Nothing on either day to move") }
        for s in ["am", "pm"] {
            if let v = a[s] { sset("weekplan:\(to):\(s)", v) } else { sdel("weekplan:\(to):\(s)") }
            if let v = b[s] { sset("weekplan:\(from):\(s)", v) } else { sdel("weekplan:\(from):\(s)") }
        }
        if offA != offB { setDayOff(from, offB, nowMs: nowMs); setDayOff(to, offA, nowMs: nowMs) }
        syncPlannedSessionMirror(from); syncPlannedSessionMirror(to)
        let aw = dayPlanWords(a), bw = dayPlanWords(b)
        let msg = !aw.isEmpty && !bw.isEmpty ? "\(logDateWords(from)) and \(logDateWords(to)) swapped"
            : !aw.isEmpty ? "\(aw) moved to \(logDateWords(to))"
            : "\(bw.isEmpty ? "The day" : bw) moved to \(logDateWords(from))"
        return .init(ok: true, message: msg)
    }

    /// The day menu's Clear the day, Not training this day and I can train this day.
    public func dayAct(_ act: String, date: String, nowMs: Double) -> DayOpResult {
        if act == "clear" || act == "off" {
            for s in ["am", "pm"] { sdel("weekplan:\(date):\(s)") }
            syncPlannedSessionMirror(date)
        }
        if act == "off" { setDayOff(date, true, nowMs: nowMs) }
        if act == "on" { setDayOff(date, false, nowMs: nowMs) }
        let msg = act == "clear" ? "\(logDateWords(date)) cleared"
            : act == "off" ? "Nothing will be planned for \(logDateWords(date))"
            : "\(logDateWords(date)) is available again"
        return .init(ok: true, message: msg)
    }

    /// Skip today (skipTodayWorkoutBtn): today's session of this kind goes.
    public func skipToday(slot: String) -> DayOpResult {
        guard sexists("weekplan:\(today):\(slot)") else { return .init(ok: false, message: "") }
        sdel("weekplan:\(today):\(slot)")
        syncPlannedSessionMirror(today)
        return .init(ok: true, message: "Skipped today \u{2014} undo is available in Weekly")
    }

    /// Main lifts only (chargeTrimBtn through mutateTodayStrengthPlan): the main lifts, the goal's
    /// named lift and skill work stay; with none of those, the first two.
    public func trimToday() -> DayOpResult {
        for slot in ["am", "pm"] {
            let k = "weekplan:\(today):\(slot)"
            guard var b = sget(k), b["type"] == "strength" else { continue }
            let list = b["details"]["exercises"].arr
            let keep = list.filter { $0["isMainLift"].truthy || $0["goalNamed"].truthy || $0["isSkillWork"].truthy }
            b["details"]["exercises"] = .arr(keep.isEmpty ? Array(list.prefix(2)) : keep)
            sset(k, b)
            syncPlannedSessionMirror(today)
            return .init(ok: true, message: "Trimmed to the main lifts")
        }
        return .init(ok: false, message: "")
    }

    /// Lift first (chargeSwapBtn): today's morning and evening trade places.
    public func liftFirst() -> DayOpResult {
        let am = sget("weekplan:\(today):am"), pm = sget("weekplan:\(today):pm")
        if let pm { sset("weekplan:\(today):am", pm) } else { sdel("weekplan:\(today):am") }
        if let am { sset("weekplan:\(today):pm", am) } else { sdel("weekplan:\(today):pm") }
        syncPlannedSessionMirror(today)
        return .init(ok: true, message: "Lift first, run after")
    }

    /// The run-before-the-lift case Today's charge note offers Lift first for: a run in the morning,
    /// a lift in the evening, a strength-led first goal, and the run not done yet.
    public func runBeforeLift() -> Bool {
        guard let am = sget("weekplan:\(today):am"), let pm = sget("weekplan:\(today):pm"),
              am["type"] == "run", pm["type"] == "strength" else { return false }
        if allSessions().contains(where: { $0["date"].text == today && $0["type"] == "run" }) { return false }
        let top = goalList(today).first?["type"].str
        return top == "strength" || top == "hypertrophy"
    }

    // MARK: swap for the best session

    static let tagNeutralAreas: Set<String> = ["core", "forearms", "neck"]

    /// chooseBestSessionFor: upper, lower or full body, by which covers the most of what the week is
    /// still short of; no heavy legs the day before a game; not the same as the day either side.
    func chooseBestSession(_ date: String, charge: Double?) -> (tag: String, label: String, legsOff: Bool, lowCharge: Bool) {
        let wk = weekDatesFrom(date)
        var sets: [String: Double] = [:]
        let split = c("VOLUME_SPLIT")
        func addEx(_ ex: PV) {
            let n = ex["sets"].number
            guard ex.truthy, n > 0 else { return }
            let two = ex["secondaryArea"].truthy
            let pri = two ? split["primary"].number : 1, sec = two ? split["secondary"].number : 0
            if ex["area"].truthy { sets[ex["area"].text, default: 0] += n * pri }
            if two { sets[ex["secondaryArea"].text, default: 0] += n * sec }
        }
        let logged = allSessions().filter { $0["type"] != "cardio" }
        let loggedDates = Set(logged.map { $0["date"].text })
        for sn in logged where sn["type"] == "strength" && wk.contains(sn["date"].text) { sn["exercises"].arr.forEach(addEx) }
        func norm(_ t: String) -> String? {
            if t == "lower" || t == "legs" { return "lower" }
            if t == "upper" || t == "push" || t == "pull" { return "upper" }
            return t == "full_body" ? "full" : nil
        }
        var tagOn: [String: String?] = [:]
        for d in wk {
            for sl in ["am", "pm"] {
                guard let b = sget("weekplan:\(d):\(sl)"), b["type"] == "strength", b["details"].truthy else { continue }
                tagOn[d] = norm(b["details"]["workoutTag"].text)
                if d != date && !loggedDates.contains(d) { b["details"]["exercises"].arr.forEach(addEx) }
            }
        }
        let legsOff = isGameEve(date, activeSports())
        let TTA = c("TAG_TO_AREAS"), VL = c("VOLUME_LANDMARKS")
        func areasOf(_ t: String) -> [String] { TTA[t == "full" ? "full_body" : t].strs.filter { !Self.tagNeutralAreas.contains($0) && VL.has($0) } }
        func need(_ t: String) -> Double { areasOf(t).reduce(0) { $0 + max(0, VL[$1]["mavLow"].number - (sets[$1] ?? 0)) } }
        let prev = tagOn[Day.shift(date, -1)] ?? nil, next = tagOn[Day.shift(date, 1)] ?? nil
        let cands = ["upper", "lower", "full"].filter { !(legsOff && ($0 == "lower" || $0 == "full")) }
        let scored = cands.map { t in (t: t, score: need(t) / (t == "full" ? 1.6 : 1) - (prev == t ? 30 : 0) - (next == t ? 30 : 0)) }
        // A stable sort, highest first (Array.prototype.sort).
        let best = scored.enumerated().sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }.first?.element.t ?? "upper"
        let lowCharge = date == today && charge.map { $0 < 35 } == true
        return (best == "full" ? "full_body" : best, best == "full" ? "full body" : best + " body", legsOff, lowCharge)
    }

    /// swapDayForBest: the day's sessions out, the best strength session for the week in (built by
    /// the generator, so it follows the block, focus, length, injuries and kit) and mobility beside
    /// it; on a low Charge today, mobility alone. Nothing changes when nothing could be built.
    public func swapDayForBest(_ date: String, charge: Double?, nowMs: Double) -> DayOpResult {
        let before = ["am", "pm"].compactMap { sget("weekplan:\(date):\($0)") }.map { sessionTitle($0) }
        let saved = ["am", "pm"].map { (k: "weekplan:\(date):\($0)", v: sget("weekplan:\(date):\($0)")) } + [(k: "dayoff:\(date)", v: sget("dayoff:\(date)"))]
        let pick = chooseBestSession(date, charge: charge)
        for s in ["am", "pm"] { sdel("weekplan:\(date):\(s)") }
        setDayOff(date, false, nowMs: nowMs)
        var placed = 0, words = ""
        if !pick.lowCharge {
            let goals = goalList(today)
            let deload = isDeloadWeek(date)
            let blockType = deload ? nil : getBlockTypeFor(date, goals)
            let phase: String? = deload ? "deload" : nil
            let focus = distributeSessionFocuses(goals, 1, phase, blockType)
            placed = generateStrengthProgram(1, "full_body", true, [date], nil, focus, [], [pick.tag], phase, blockType).placed
            words = pick.label
        }
        let m = generateMobilityProgram(1, [date], "development")
        if m > 0 { placed += m; words = words.isEmpty ? "mobility" : words + " and mobility" }
        if placed == 0 {
            for e in saved { if let v = e.v { sset(e.k, v) } else { sdel(e.k) } }
            syncPlannedSessionMirror(date)
            return .init(ok: false, message: "Could not build a session for that day, so it was left as it was")
        }
        syncPlannedSessionMirror(date)
        let tail = (pick.legsOff && !pick.lowCharge ? " (no heavy legs before your game)" : "") + (pick.lowCharge ? " (your Charge is low, so just mobility)" : "")
        return .init(ok: true, message: "\(before.isEmpty ? "The day" : before.joined(separator: " and ")) swapped for \(words)\(tail)")
    }
}
