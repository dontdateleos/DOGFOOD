import Foundation
import Engine
import StoreCore

/* A dated race on Plan: the countdown before it (RaceCountdown), the question the day after
   (RaceAsk), and next week's safe long run (LongRunPlan). The distances, the long run's ceiling
   and the easy weeks after a race are the planner's own (shapeRunWeek, longRunCeiling,
   raceRecoveryWeeks); nothing here plans by a rule of its own. */
public enum Race {
    /// "Half marathon", "10 km", "Marathon"; any other distance as "15 km race".
    public static func name(_ km: Double) -> String {
        if abs(km - 42.2) <= 0.3 { return "Marathon" }
        if abs(km - 21.1) <= 0.2 { return "Half marathon" }
        return [5, 10].contains(km) ? "\(JS.str(km)) km" : "\(JS.str(km)) km race"
    }
    /// The running goal the planner tapers for: the first in the list, when it has a distance and a day.
    static func goal(day: AppDay, records: RecordBag) -> (index: Int, goal: Goals.Goal, km: Double, date: String)? {
        let list = Goals.board(day: day, records: records)
        guard records.keys(prefix: "goals:").contains(where: { String($0.dropFirst(6)) <= day.today }),
              let i = list.firstIndex(where: { $0.type == "running" }), let km = list[i].targetDistance, km > 0,
              let d = list[i].targetDate, Day.number(d) != nil else { return nil }
        return (i, list[i], km, d)
    }
    static func sessions(_ records: RecordBag, upTo today: String) -> [JSONObject] {
        records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") != "" && ($0.string("date") ?? "") <= today }
    }
    /// "1:52" for an hour or more (to the minute), "24:30" under it.
    static func about(_ minutes: Double) -> String {
        if minutes < 60 { return Goals.timeText(minutes) }
        let m = Whole.int(JS.round(minutes))
        return String(format: "%d:%02d", m / 60, m % 60)
    }
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    /// "7 Feb".
    static func dayMonth(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 && (1...12).contains(p[1]) ? "\(p[2]) \(months[p[1] - 1])" : d
    }
    /// The run blocks planned in the week from `monday`, in `store` (records as the planner holds them).
    static func plannedRunKm(_ monday: String, _ get: (String) -> JSONObject?) -> (km: Double, any: Bool) {
        var km = 0.0, any = false
        for i in 0..<7 { for s in ["am", "pm"] {
            guard let b = get("weekplan:\(Day.shift(monday, i)):\(s)"), b.string("type") == "run" else { continue }
            any = true; km += b.object("details")?.number("distanceKm") ?? 0
        } }
        return (km, any)
    }
}

// MARK: - H. The countdown

/* While the running goal's race day is ahead, Plan's Overview leads with it: the race, the days to
   go, the day and what your last eight weeks say you would run it in. Under it the weeks from now
   to race week, each with the run distance planned for it: what is on the plan already, and for
   weeks not planned yet what the planner would place (it is run on a copy, nothing is written).
   The plan reaches eight weeks, so a race further off shows the next eight. */
public struct RaceCountdown: Equatable {
    public struct Week: Equatable {
        public var start: String
        /// "Now", "W2", "Easy", "Race".
        public var label: String
        public var km: Double
        public var now: Bool, easy: Bool, race: Bool
    }
    public var name: String
    public var date: String
    public var days: Int
    /// "7 Feb. On your last eight weeks: about 1:52."
    public var line: String
    public var weeks: [Week]

    /// "47", with "days" beside it; race day itself reads "Today".
    public var figure: String { days == 0 ? "Today" : "\(days)" }
    public var beside: String? { days == 0 ? nil : days == 1 ? "day" : "days" }
    /// The chart, said: "Planned running: 28 km this week, 31 next, …, 21 in race week."
    public var spoken: String {
        guard !weeks.isEmpty else { return "" }
        let parts = weeks.enumerated().map { i, w -> String in
            let km = TrackScreen.oneText(w.km) + " km"
            return w.race ? "\(km) in race week" : i == 0 ? "\(km) this week" : w.easy ? "\(km) in an easy week" : "\(km) in week \(i + 1)"
        }
        return "Planned running to the race. " + parts.joined(separator: ", ") + "."
    }

    public init?(day: AppDay, records: RecordBag, content: EngineContent) {
        let today = day.today
        guard !PlanBridge.webRules, let r = Race.goal(day: day, records: records), r.date >= today else { return nil }
        name = Race.name(r.km); date = r.date
        days = Day.between(today, r.date)
        // The estimate the goal's own line is built on: the best of the last eight weeks at this distance.
        let runs = PlanBoard.runList(Race.sessions(records, upTo: today)).filter { Day.between($0.date, today) < 56 }
        let est = PlanBoard.racePoints(runs, D: r.km).map(\.v).min()
        let when = days == 0 ? "Race day." : Race.dayMonth(r.date) + "."
        line = when + " " + (est.map { "On your last eight weeks: about \(Race.about($0))." }
            ?? "Log a timed run of \(JS.str(max(3, (r.km * 0.4).rounded()))) km or more for an estimate.")
        weeks = Self.weeks(to: r.date, day: day, records: records, content: content)
    }

    static func weeks(to raceDate: String, day: AppDay, records: RecordBag, content: EngineContent) -> [Week] {
        let today = day.today, monday = Day.weekStart(today)
        let reach = max(1, Int(content.planConstants["PROGRAM_WEEKS_MAX"].n0))
        let toRace = Day.between(monday, Day.weekStart(raceDate)) / 7
        let n = min(toRace + 1, reach)
        let have = (0..<n).map { Race.plannedRunKm(Day.shift(monday, 7 * $0)) { records.object($0) } }
        // Weeks with no run on the plan yet: what the planner would place, on a copy.
        let p = PlanBridge.planner(records, content: content, today: today)
        if have.contains(where: { !$0.any }) { _ = p.generateMultiWeekProgram(n, p.keptSplit(), p.keptOptions()) }
        let after = p.stored
        func planned(_ k: String) -> JSONObject? { after[k].flatMap { PlanBridge.json($0)?.object } }
        var out: [Week] = []
        for w in 0..<n {
            let ws = Day.shift(monday, 7 * w)
            var km = have[w].any ? have[w].km : Race.plannedRunKm(ws, planned).km
            if w == 0 {
                // This week: what is run already, and what is still planned from today.
                km = 0
                for i in 0..<7 {
                    let d = Day.shift(ws, i)
                    let done = records.keys(prefix: "training:\(d)").compactMap { records.object($0) }.filter { $0.string("type") == "run" }.reduce(0.0) { $0 + ($1.number("distanceKm") ?? 0) }
                    if done > 0 { km += done; continue }
                    if d >= today { for s in ["am", "pm"] { if let b = have[0].any ? records.object("weekplan:\(d):\(s)") : planned("weekplan:\(d):\(s)"), b.string("type") == "run" { km += b.object("details")?.number("distanceKm") ?? 0 } } }
                }
            }
            let race = w == toRace
            let easy = !race && (after["weekmeta:\(ws)"].map { $0["deload"].truthy } ?? false)
            out.append(Week(start: ws, label: race ? "Race" : w == 0 ? "Now" : easy ? "Easy" : "W\(w + 1)", km: JS.round(km * 10) / 10, now: w == 0, easy: easy, race: race))
        }
        return out.contains { $0.km > 0 } ? out : []
    }
}

// MARK: - A race too soon, and the week of one

/* Said once on Plan, when the longest run the plan can build to before the taper is well short of the race (under
   seven tenths of it). The reach is the planner's own ceiling (longRunCeiling): a tenth a week from your longest run.
   Someone not running yet has no run to grow from: then the weeks to go are the measure. "Keep it" is kept for this
   distance and day (settings:raceSoon); another race asks again. */
public struct RaceSoon: Equatable {
    public static let key = "settings:raceSoon"
    /// "Half marathon in 4 weeks".
    public var kicker: String
    /// In km: the view puts it in your unit.
    public var headline: String
    var km: Double, date: String

    public init?(day: AppDay, records: RecordBag, content: EngineContent) {
        let today = day.today
        guard !PlanBridge.webRules, let r = Race.goal(day: day, records: records), r.date > today else { return nil }
        if let o = records.object(Self.key), o.string("date") == r.date, o.number("km") == r.km { return nil }
        let weeks = Day.between(Day.weekStart(today), Day.weekStart(r.date)) / 7
        let taper = content.planConstants["RUN_TAPER_BY_DISTANCE"][r.km >= 30 ? "marathon" : r.km >= 15 ? "half" : "short"].count
        let p = PlanBridge.planner(records, content: content, today: today)
        // Within the taper the building is done already: then it is the longest run of the last 30 days.
        let c = p.longRunCeiling(weeksAhead: max(0, weeks - taper))
        let name = Race.name(r.km)
        if let c, c.from >= 3 {
            guard c.held == "growth", c.km < r.km * 0.7 else { return nil }
            let reach = weeks < taper ? c.from : c.km
            headline = "The plan can build your long run to about \(TrackScreen.oneText(JS.round(reach))) km by then. The race is \(TrackScreen.oneText(r.km)) km."
        } else {
            guard c != nil || records.object("settings:runStartingPoint") != nil else { return nil }
            let usual = r.km <= 5 ? 8 : r.km <= 10 ? 12 : r.km <= 21.2 ? 20 : 30
            guard weeks < usual else { return nil }
            headline = "The plan builds to \(r.km <= 10 ? "a first \(name)" : "a first \(name.lowercased())") over about \(usual) weeks."
        }
        kicker = name + " " + (weeks <= 1 ? "in \(Day.between(today, r.date)) day\(Day.between(today, r.date) == 1 ? "" : "s")" : "in \(weeks) weeks")
        km = r.km; date = r.date
    }
    public var keep: [RecordWrite] { [(key: Self.key, value: .object(JSONObject([("date", .string(date)), ("km", .number(km))])))] }
}

/// Train, in the six days before a race: when it is, and the pace or time to expect. One card, one button.
public struct RaceWeek: Equatable {
    /// "Race Sunday", "Race tomorrow".
    public var kicker: String
    /// "Half marathon at 5:18/km".
    public var headline: String
    public var date: String
    /// The race's day is on this week's strip, so the button can show it.
    public var thisWeek: Bool
    public init?(day: AppDay, records: RecordBag) {
        let today = day.today
        guard !PlanBridge.webRules, let r = Race.goal(day: day, records: records), r.date > today, Day.between(today, r.date) <= 6 else { return nil }
        date = r.date; thisWeek = Day.weekStart(r.date) == Day.weekStart(today)
        kicker = "Race " + EaseOff.name(r.date, today: today)
        let name = Race.name(r.km)
        if let p = Units(records).pace(km: r.km, minutes: r.goal.targetTime) { headline = "\(name) at \(p)"; return }
        let runs = PlanBoard.runList(Race.sessions(records, upTo: today)).filter { Day.between($0.date, today) < 56 }
        let est = PlanBoard.racePoints(runs, D: r.km).map(\.v).min()
        headline = est.map { "\(name), about \(Race.about($0))" } ?? "\(name). This week is lighter for it"
    }
}

// MARK: - N. Next week's safe long run

/* "Long run: this week 14 km; next week, up to 15.5 km." The ceiling is the planner's
   (Plan.Planner.longRunCeiling): a tenth a week over the longest run of the last 30 days (or the
   starting point you gave), never past what the race needs or the minutes on your feet it allows. */
public struct LongRunPlan: Equatable {
    /// This week's long run in km: run already, or still planned. nil with neither.
    public var thisWeek: Double?
    public var done: Bool
    /// The most next week's may be.
    public var cap: Double
    public var caption: String
    /// The longest run of each of the last eight weeks, oldest first; the last is this week
    /// (what is planned stands in until it is run).
    public var weeks: [Double]

    public var thisWords: String { thisWeek.map { "\(TrackScreen.oneText($0)) km" } ?? "None yet" }
    public var capWords: String { "\(TrackScreen.oneText(cap)) km" }
    /// "Long run: this week 14 km; next week, up to 15.5 km."
    public var line: String { "Long run: this week \(thisWeek == nil ? "none yet" : thisWords); next week, up to \(capWords)." }
    public var spoken: String {
        let past = weeks.dropLast().map { TrackScreen.oneText($0) }.joined(separator: ", ")
        return "Longest run of each of the last eight weeks, in kilometres: \(past), and \(thisWeek == nil ? "none yet" : thisWords) this week. Next week, up to \(capWords)."
    }

    public init?(day: AppDay, records: RecordBag, content: EngineContent) {
        let today = day.today, monday = Day.weekStart(today)
        guard !PlanBridge.webRules else { return nil }
        let runs = PlanBoard.runList(Race.sessions(records, upTo: today))
        let hasGoal = Goals.board(day: day, records: records).contains { $0.type == "running" } && records.keys(prefix: "goals:").contains { String($0.dropFirst(6)) <= today }
        let planned = Race.plannedRunKm(monday) { records.object($0) }.any
        // Only where running is part of the plan.
        guard hasGoal || planned else { return nil }
        let p = PlanBridge.planner(records, content: content, today: today)
        guard let c = p.longRunCeiling(weeksAhead: 1) else { return nil }
        cap = c.km
        let k = TrackScreen.oneText(c.from) + " km"
        switch c.held {
        case "race": caption = "A \(Race.name(c.raceKm ?? 0).lowercased()) needs no long run past \(TrackScreen.oneText(c.km)) km."
        case "time": caption = "Held to about \(JS.str(c.maxMinutes)) minutes on your feet, at your long run pace."
        default: caption = c.logged ? "No more than a tenth a week over your longest run of the last 30 days, \(k)."
            : "No more than a tenth a week over the longest run you said you do, \(k)."
        }
        var wk = Array(repeating: 0.0, count: 8)
        for r in runs {
            let back = Day.between(Day.weekStart(r.date), monday) / 7
            if (0..<8).contains(back) { wk[7 - back] = max(wk[7 - back], r.km) }
        }
        let ran = wk[7]
        // The long run still planned this week (from today on).
        var ahead = 0.0
        for i in 0..<7 where Day.shift(monday, i) >= today {
            for s in ["am", "pm"] {
                guard let b = records.object("weekplan:\(Day.shift(monday, i)):\(s)"), b.string("type") == "run", let x = b.object("details") else { continue }
                if x.string("runType") == "long" || x.string("runType") == "race" { ahead = max(ahead, x.number("distanceKm") ?? 0) }
            }
        }
        let top = max(ran, ahead)
        thisWeek = top > 0 ? top : nil
        done = ran > 0 && ran >= ahead
        wk[7] = top
        weeks = wk
    }
}

// MARK: - M. After the race

/* The day after a dated race, and for seven days or until it is answered, Plan asks how it went:
   your time (filled in from a run logged that day of about the distance) and one of Strong, Fine,
   Hard, Hurt. Saving keeps the result on the goal ("raceResult") and adds it to the goal's
   "reached" list, as a reached target is kept; the race day stays on the goal so the planner's
   easy weeks and the build back (a quarter a week at most) follow from it. Hard and Hurt add one
   more easy week (Plan.Planner.raceRecoveryWeeks). */
public struct RaceAsk: Equatable {
    public static let feels: [(key: String, label: String)] = [("strong", "Strong"), ("fine", "Fine"), ("hard", "Hard"), ("hurt", "Hurt")]
    public var name: String
    public var date: String
    public var km: Double
    /// "Half marathon · yesterday".
    public var label: String
    /// A run logged that day of about the distance, as "1:51:20".
    public var prefill: String?
    /// The easy weeks the planner gives after this race, before any extra.
    public var easyWeeks: Int

    public init?(day: AppDay, records: RecordBag, content: EngineContent) {
        let today = day.today
        guard !PlanBridge.webRules, let r = Race.goal(day: day, records: records), r.date < today, Day.between(r.date, today) <= 7,
              r.goal.rest["raceResult"]?.object?.string("date") != r.date else { return nil }
        name = Race.name(r.km); date = r.date; km = r.km
        let ago = Day.between(r.date, today)
        label = name + " \u{00B7} " + (ago == 1 ? "yesterday" : "\(ago) days ago")
        // A run logged that day, or one Health read (entry.appleRuns), of about the distance.
        let logged = Race.sessions(records, upTo: today).filter { $0.string("date") == r.date && $0.string("type") == "run" }
        let health = records.object("entry:\(r.date)")?.objects("appleRuns") ?? []
        let near = (logged + health).filter { s in
            guard let d = s.number("distanceKm"), let m = s.number("durationMin"), m > 0 else { return false }
            return abs(d - r.km) <= r.km * 0.1
        }.min { abs(($0.number("distanceKm") ?? 0) - r.km) < abs(($1.number("distanceKm") ?? 0) - r.km) }
        prefill = near?.number("durationMin").map { Goals.timeText($0) }
        easyWeeks = content.planConstants["RUN_RECOVERY_AFTER_RACE"][r.km <= 10 ? "short" : "long"].count
    }

    /// What follows, for the choice made: "Next: two easy weeks, then runs build back, no more than a quarter a week."
    public func next(_ felt: String) -> String {
        let n = easyWeeks + (felt == "hard" || felt == "hurt" ? 1 : 0)
        let words = ["no", "one", "two", "three", "four", "five"]
        let easy = "\(n < words.count ? words[n] : "\(n)") easy week\(n == 1 ? "" : "s")"
        if felt == "hurt" { return "Next: \(easy). Log the injury after saving and the plan works round it." }
        return "Next: \(easy), then runs build back, no more than a quarter a week."
    }

    public struct Saved {
        /// The goal with its result: written at once.
        public var goalWrites: [RecordWrite]
        /// The days ahead planned again from it: shown first (ReplanPreview), written if taken.
        public var planWrites: [RecordWrite]
        public var message: String
        public var refused: Bool
        /// Hurt: Log an injury opens next.
        public var logInjury: Bool
    }

    /// Save and plan. `time` as typed ("1:51:20", "1h51", or empty); `felt` one of `feels`, or nil
    /// for "did not race" (kept so the question is not asked again; nothing is planned from it).
    public static func save(time: String, felt: String?, day: AppDay, records: RecordBag, content: EngineContent) -> Saved {
        guard let r = Race.goal(day: day, records: records), r.date < day.today else {
            return Saved(goalWrites: [], planWrites: [], message: "No race to save a result for.", refused: true, logInjury: false)
        }
        let typed = time.trimmingCharacters(in: .whitespaces)
        var minutes: Double? = nil
        if felt != nil, !typed.isEmpty {
            guard let m = Goals.raceTime(typed, km: r.km) else {
                return Saved(goalWrites: [], planWrites: [], message: "That does not read as a time for \(JS.str(r.km)) km.", refused: true, logInjury: false)
            }
            minutes = m
        }
        var list = Goals.board(day: day, records: records)
        var g = r.goal
        var res = JSONObject([("date", .string(r.date)), ("km", .number(r.km)), ("savedOn", .string(day.today))])
        if let felt { res.setString("felt", felt) } else { res.setBool("skipped", true) }
        if let m = minutes { res["minutes"] = .number(m) }
        g.rest["raceResult"] = .object(res)
        if felt != nil {
            // Kept as a reached target is (GoalSave.nextTarget): what it was, and the day.
            var old = JSONObject([("targetDistance", .number(r.km)), ("reachedOn", .string(r.date)), ("movedOn", .string(day.today)), ("race", .bool(true))])
            if let t = g.targetTime { old["targetTime"] = .number(t) }
            if let m = minutes { old["resultMinutes"] = .number(m) }
            g.rest["reached"] = .array((g.rest["reached"]?.array ?? []) + [.object(old)])
        }
        list[r.index] = g
        let s = GoalSave.save(list, day: day, records: records, content: content)
        if s.refused { return Saved(goalWrites: [], planWrites: [], message: s.toasts.first ?? "", refused: true, logInjury: false) }
        var plan = s.planWrites
        if felt != nil, plan.isEmpty {
            // The result does not change the goal's shape, so the days ahead are planned again here.
            var recs = records
            for w in s.goalWrites { recs.set(w.key, w.value) }
            plan = GoalSave.rebuild(recs, day: day, content: content).writes.filter { !$0.key.hasPrefix("goals:") }
        }
        let said = felt == nil ? "Noted. Set the next race in Edit goals." : minutes.map { "\(Race.name(r.km)) in \(Goals.timeText($0)) saved" } ?? "Race result saved"
        return Saved(goalWrites: s.goalWrites, planWrites: plan, message: said, refused: false, logInjury: felt == "hurt")
    }
}

// MARK: - What Plan reads

/// The three together, worked out once for the Overview and the goal's page.
public struct PlanRace: Equatable {
    public var ask: RaceAsk?
    public var countdown: RaceCountdown?
    public var longRun: LongRunPlan?
    public var soon: RaceSoon?
    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        ask = RaceAsk(day: day, records: records, content: content)
        countdown = ask == nil ? RaceCountdown(day: day, records: records, content: content) : nil
        longRun = LongRunPlan(day: day, records: records, content: content)
        soon = countdown == nil ? nil : RaceSoon(day: day, records: records, content: content)
    }
    /// A race leads the Overview (before it, or the question after it).
    public var leads: Bool { ask != nil || countdown != nil }
}

// MARK: - Screenshots

/* Made-up records for Plan's shots (debug builds). A runner with a half marathon 47 days off
   (-PMScreen racecountdown, longrun) or run yesterday (afterrace); a week with a locked day and a
   moved one, and the replan a change of days would make (lockedday, replanpreview); a length for
   each day (daylengths). */
public enum PlanDemo {
    /// The runner's long runs cut to 8 km: too little for a half marathon in three weeks (-PMScreen racesoon).
    public static func shortRuns(day: AppDay) -> [RecordWrite] {
        let sunday = Day.shift(Day.weekStart(day.today), -1)
        return (0..<8).map { wk in
            let d = Day.shift(sunday, -7 * wk)
            return ("training:\(d):demo0", .object(JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("run")), ("runType", .string("long")),
                ("distanceKm", .number(8)), ("durationMin", .number(45)), ("timestamp", .number(day.nowMs - Double(Day.between(d, day.today)) * 86_400_000))])))
        }
    }
    /// Eight weeks of three runs a week, the long one growing to 13 km, a half marathon as the main
    /// goal on `raceDay`, and the weeks ahead planned for it.
    public static func runner(raceIn days: Int, day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        let today = day.today, race = Day.shift(today, days)
        var bag = records
        var w: [RecordWrite] = []
        func put(_ k: String, _ v: JSONValue?) { bag.set(k, v); w.append((k, v)) }
        let goal = JSONObject([("type", .string("running")), ("role", .string("main")), ("targetDistance", .number(21.1)), ("targetTime", .number(112)), ("targetDate", .string(race))])
        // One write a key: a delete then a set of the same key in one batch loses the set in the store.
        let goalKey = "goals:\(Day.shift(today, -60))"
        for k in records.keys(prefix: "goals:") where k != goalKey { put(k, nil) }
        put(goalKey, .object(JSONObject([("date", .string(Day.shift(today, -60))), ("list", .array([.object(goal)])), ("skillGoals", .array([]))])))
        put("settings:trainingSetup", .object(JSONObject([("availableDays", .array(["Tue", "Thu", "Sat", "Sun"].map { .string($0) })), ("sessionLength", .string("60"))])))
        let sunday = Day.shift(Day.weekStart(today), -1)
        for wk in 0..<8 {
            let long = 13 - Double(wk) * 0.5, sun = Day.shift(sunday, -7 * wk)
            if days < 0 && wk == 0 { continue }   // race week: the race itself is below
            for (i, r) in [(0, long, "long", 5.5), (-4, 6.0, "easy", 5.6), (-2, 5.0, "tempo", 5.0)].enumerated() {
                let d = Day.shift(sun, r.0)
                put("training:\(d):demo\(i)", .object(JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("run")), ("runType", .string(r.2)),
                    ("distanceKm", .number(r.1)), ("durationMin", .number(JS.round(r.1 * r.3 * 10) / 10)), ("timestamp", .number(day.nowMs - Double(Day.between(d, today)) * 86_400_000))])))
            }
        }
        if days < 0 {
            put("training:\(race):demo", .object(JSONObject([("date", .string(race)), ("slot", .string("am")), ("type", .string("run")), ("runType", .string("race")),
                ("distanceKm", .number(21.1)), ("durationMin", .number(111.333)), ("timestamp", .number(day.nowMs - Double(Day.between(race, today)) * 86_400_000))])))
        }
        // The days ahead, planned afresh for the race.
        for k in records.keys(prefix: "weekplan:") { let p = k.split(separator: ":"); if p.count >= 2, String(p[1]) >= today { put(k, nil) } }
        for k in records.keys(prefix: "planned_session:") where String(k.dropFirst(16)) >= today { put(k, nil) }
        var s = ProgramSetup(day: day, records: bag, content: content); s.weeks = 8
        for x in s.generate(day: day, records: bag, content: content).writes { put(x.key, x.value) }
        return w
    }

    /// This week and the next planned, with one day ahead locked: what -PMScreen lockedday shows.
    public static func locked(day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        var bag = records
        var w: [RecordWrite] = []
        func put(_ x: [RecordWrite]) { for e in x { bag.set(e.key, e.value); w.append(e) } }
        var s = ProgramSetup(day: day, records: bag, content: content); s.weeks = 2
        put(s.generate(day: day, records: bag, content: content).writes)
        let week = PlannedWeek(day: day, records: bag).days.filter { $0.lockable && $0.date > day.today }
        for d in [week.first, week.count > 1 ? week.last : nil].compactMap({ $0 }) { put(PlanLock.toggle(d.date, day: day, records: bag).writes) }
        return w
    }

    /// The locked week, and the replan that training on other days would make of it (held, not written).
    public static func replan(day: AppDay, records: RecordBag, content: EngineContent) -> (now: [RecordWrite], held: [RecordWrite]) {
        var bag = records
        let now = locked(day: day, records: records, content: content)
        for e in now { bag.set(e.key, e.value) }
        var s = ProgramSetup(day: day, records: bag, content: content)
        let off = ProgramSetup.weekdays[Day.weekdayMon0(Day.shift(day.today, 1))]
        // Tomorrow swaps in or out of the days you train: the week has to move.
        s.days = s.days.contains(off) ? s.days.filter { $0 != off } : ProgramSetup.weekdays.filter { s.days.contains($0) || $0 == off }
        return (now, s.replan(day: day, records: bag, content: content).writes)
    }

    /// A length for each day switched on: 60, 30, 60 and 90 across the days you train.
    public static func lengths(day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        var s = ProgramSetup(day: day, records: records, content: content)
        if s.days.count < 3 { s.days = ["Mon", "Wed", "Fri", "Sat"] }
        s.setPerDay(true)
        for (i, d) in ProgramSetup.weekdays.filter({ s.days.contains($0) }).enumerated() { s.dayLengths[d] = ["60", "30", "60", "90"][i % 4] }
        return s.saveWrites(day: day, records: records)
    }
    /// A sport in season with its days, and two of the training days at home.
    public static func sport(day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        var s = ProgramSetup(day: day, records: records, content: content)
        if s.days.count < 3 { s.days = ["Mon", "Wed", "Fri", "Sun"] }
        s.homeDays = Array(ProgramSetup.weekdays.filter { s.days.contains($0) }.suffix(2))
        var sp = SportSetup(day: day, records: records, content: content)
        sp.pick("soccer", records: records); sp.inSeason = true
        sp.kinds = ["Tue": "train", "Thu": "train", "Sat": "play"]
        return s.saveWrites(day: day, records: records) + sp.saveWrites(records)
    }
}
