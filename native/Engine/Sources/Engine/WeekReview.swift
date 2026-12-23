import Foundation

/* The week in review (buildWeekReview): planned against done, day by day; the week's stretching
   against the per-area target; where each skill goal stands; and the deload signal, which the
   planner works out (checkDeloadSignal) and is handed in. */
public enum WeekReview {
    public static let types: Set<String> = ["strength", "run", "mobility"]
    public static let stretchTarget = 600.0   // MOBILITY_WEEKLY_TARGET_SECONDS, per area

    public struct Day_: Equatable {
        public var date: String, dow: String
        public var planned: [String], logged: [String]
        public var future: Bool, state: String
    }
    public struct Review {
        public var dates: [String]
        public var days: [Day_]
        public var planned: Int, logged: Int
        public var entries: Int, entryDays: Int
    }

    /// Which week the review shows on `today`: Sunday shows this week, Monday last week, other days none.
    public static func reviewWeek(today: String) -> (dates: [String], label: String)? {
        let dow = Day.weekdayMon0(today)
        let monday = Day.weekStart(today)
        let week = { (start: String) in (0..<7).map { Day.shift(start, $0) } }
        if dow == 6 { return (week(monday), "this week") }
        if dow == 0 { return (week(Day.shift(monday, -7)), "last week") }
        return nil
    }

    /// - plannedTypes: the type of each stored block, per date, am then pm.
    /// - sessions: every logged session as (date, type).
    /// - entryDates: dates with a morning check-in.
    public static func build(dates: [String], today: String, plannedTypes: [String: [String]],
                             sessions: [(date: String, type: String)], entryDates: Set<String>) -> Review {
        var days: [Day_] = []
        var planned = 0, logged = 0
        for date in dates {
            let p = (plannedTypes[date] ?? []).filter { types.contains($0) }
            let l = sessions.filter { $0.date == date && types.contains($0.type) }.map(\.type)
            planned += p.count; logged += l.count
            let covered = p.filter { l.contains($0) }.count
            let future = date > today
            let state = future ? (p.isEmpty ? "rest" : "ahead")
                : p.isEmpty ? (l.isEmpty ? "rest" : "extra")
                : covered >= p.count ? "done" : covered > 0 ? "part" : "missed"
            days.append(Day_(date: date, dow: Day.names[Day.weekdayMon0(date)], planned: p, logged: l, future: future, state: state))
        }
        return Review(dates: dates, days: days, planned: planned, logged: logged,
                      entries: dates.filter { entryDates.contains($0) }.count,
                      entryDays: dates.filter { $0 <= today }.count)
    }

    // MARK: stretching

    public struct Stretching: Equatable { public var total: Double; public var areasAtTarget: Int; public var areasTouched: Int }
    /// The week's ledger (Warmup.weekStretchLedger) against each area's own target.
    /// - target: mobilityTargetSeconds(area).
    public static func stretching(_ ledger: [(area: String, seconds: Double)], target: (String) -> Double) -> Stretching {
        var out = Stretching(total: 0, areasAtTarget: 0, areasTouched: 0)
        for (a, secs) in ledger where secs != 0 && !secs.isNaN {
            out.areasTouched += 1; out.total += secs
            if secs >= target(a) { out.areasAtTarget += 1 }
        }
        return out
    }

    // MARK: skills

    public static let exerciseSkillSessionsToAdvance = 6
    public static let mobilityWeeklyProductiveSeconds = 300.0, mobilityMinWeeksAtDose = 2, mobilityAdvanceWindowDays = 21

    /// A ladder from PROGRESSION_TREES.
    public struct SkillTree {
        public var label: String
        public var levels: [String]
        /// levelDetails[i].holdOrRepTarget.
        public var targets: [String?]
        /// prereq.levels: rungs that are an entry condition, not a level.
        public var gateLevels: Int
        /// prereq.needs, with the label and level names of each.
        public var prereqNeeds: [String]
        public init(label: String, levels: [String], targets: [String?], gateLevels: Int = 0, prereqNeeds: [String] = []) {
            self.label = label; self.levels = levels; self.targets = targets; self.gateLevels = gateLevels; self.prereqNeeds = prereqNeeds
        }
    }
    /// A skill goal from goals:<date>.skillGoals.
    public struct SkillGoal: Decodable {
        public var category: String, skill: String, levelIndex: Int, isMaintenance: Bool, advancedOn: String?
        enum K: String, CodingKey { case category, skill, levelIndex, isMaintenance, advancedOn }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            category = c.str(.category) ?? ""; skill = c.str(.skill) ?? ""; levelIndex = JS.int(c.num(.levelIndex) ?? 0)
            isMaintenance = c.truthy(.isMaintenance); advancedOn = c.str(.advancedOn)
        }
    }
    public struct SkillAdvice: Equatable {
        public var label: String; public var action: String; public var note: String
        /// The progress box's extras (skillProgressHtml): the rung an advance goes to, the days on
        /// target at this level (strength), the weekly stretch seconds and weeks at the dose (mobility).
        public var nextLevel: String? = nil, atLevel: Int? = nil, weeklySeconds: Double? = nil, weeksAtDose: Int? = nil
        /// The review compares what it prints: the label, the action and the note.
        public static func == (a: SkillAdvice, b: SkillAdvice) -> Bool { a.label == b.label && a.action == b.action && a.note == b.note }
    }

    /// A logged session, the parts the skill progress reads.
    public struct SkillSession: Decodable {
        public var date: String, type: String
        public var exercises: [Ex]
        public var stretches: [St]
        public struct Ex: Decodable {
            public var name: String?
            public var values: [Double]   // repsPerSet, reps, holdSeconds, seconds: whatever is above zero
            enum K: String, CodingKey { case name, repsPerSet, reps, holdSeconds, seconds }
            public init(from d: Decoder) throws {
                let c = try d.container(keyedBy: K.self)
                name = c.str(.name)
                values = ((c.numList(.repsPerSet) ?? []) + [c.num(.reps), c.num(.holdSeconds), c.num(.seconds)].compactMap { $0 }).filter { $0.isFinite && $0 > 0 }
            }
        }
        public struct St: Decodable {
            public var stretch: Warmup.PlannedStretch?
            public var skill: String?, levelIndex: Double?, isReadinessTest: Bool, passed: Bool
            enum K: String, CodingKey { case skill, levelIndex, isReadinessTest, passed }
            public init(from d: Decoder) throws {
                stretch = try? Warmup.PlannedStretch(from: d)
                let c = try d.container(keyedBy: K.self)
                skill = c.str(.skill); levelIndex = c.num(.levelIndex); isReadinessTest = c.truthy(.isReadinessTest)
                passed = (try? c.decodeIfPresent(Bool.self, forKey: .passed)) == true
            }
        }
        enum K: String, CodingKey { case date, type, exercises, stretches }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            date = c.str(.date) ?? ""; type = c.str(.type) ?? ""
            exercises = (try? c.decodeIfPresent([Ex].self, forKey: .exercises)) ?? []
            stretches = (try? c.decodeIfPresent([St].self, forKey: .stretches)) ?? []
        }
    }

    static let targetSkip = try! NSRegularExpression(pattern: "work toward|terminal|n/a|sessions/week|bodyweight|build", options: .caseInsensitive)
    static let targetRx = try! NSRegularExpression(pattern: "(?:(\\d+)(?:-\\d+)?\\s*x\\s*)?(\\d+)(?:\\s*-\\s*\\d+)?\\s*(s\\b|sec|reps?|/side)?", options: .caseInsensitive)
    /// skillLevelTarget: the per-set number a level asks for, nil when it names none.
    static func levelTarget(_ tree: SkillTree, _ i: Int) -> Double? {
        guard i >= 0, i < tree.targets.count, let t = tree.targets[i], !t.isEmpty else { return nil }
        let r = NSRange(location: 0, length: (t as NSString).length)
        if targetSkip.firstMatch(in: t, range: r) != nil { return nil }
        guard let m = targetRx.firstMatch(in: t, range: r), m.range(at: 2).location != NSNotFound else { return nil }
        return Double((t as NSString).substring(with: m.range(at: 2)))
    }
    /// skillWorkFromName: "Label: level" resolved to its tree (first label that fits, in tree order) and level.
    static func skillWork(_ name: String, _ trees: [(key: String, tree: SkillTree)]) -> (skill: String, levelIndex: Int?)? {
        guard name.contains(": ") else { return nil }
        for (key, tree) in trees {
            let prefix = tree.label + ": "
            guard !tree.label.isEmpty, name.hasPrefix(prefix) else { continue }
            let rest = String(name.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if rest.isEmpty { continue }
            let li = tree.levels.firstIndex(of: rest) ?? tree.levels.firstIndex { !$0.isEmpty && (rest.hasPrefix($0) || $0.hasPrefix(rest)) }
            return (key, li)
        }
        return nil
    }
    /// skillForecast's window: the last eight weeks of practice set the rate.
    public static let skillForecastWindowWeeks = 8
    public struct SkillForecast: Equatable {
        public var weeks: Int, rungsLeft: Int, perWeek: Double, top: String
        /// "Muscle-up in about 12 weeks" and its dim tail "at 1.5 sessions a week, the rate of the last 8".
        public var lead: String { "\(top) in about \(weeks) week\(weeks == 1 ? "" : "s")" }
        public var tail: String { "at \(JS.str(JS.round(perWeek * 10) / 10)) sessions a week, the rate of the last \(skillForecastWindowWeeks)" }
    }
    /// skillForecast: rungs left at the rate this skill was practised over the last eight weeks.
    /// Credit counts only against the rung you are on; nothing when the rate is zero.
    public static func skillForecast(skill: String, levelIndex: Int, trees: [(key: String, tree: SkillTree)], sessions: [SkillSession], today: String) -> SkillForecast? {
        guard let tree = trees.first(where: { $0.key == skill })?.tree else { return nil }
        let rungsLeft = tree.levels.count - 1 - levelIndex
        guard rungsLeft > 0 else { return nil }
        let atThis = max(0, exerciseSkillSessionsToAdvance - levelProgress(skill, levelIndex, tree, trees, sessions).atLevel)
        let sessionsLeft = max(1, atThis + (rungsLeft - 1) * exerciseSkillSessionsToAdvance)
        let cutoff = Day.shift(today, -skillForecastWindowWeeks * 7)
        var days = Set<String>()
        for s in sessions where s.type == "strength" && !s.date.isEmpty && s.date >= cutoff {
            if s.exercises.contains(where: { skillWork($0.name ?? "", trees)?.skill == skill }) { days.insert(s.date) }
        }
        let perWeek = Double(days.count) / Double(skillForecastWindowWeeks)
        guard perWeek > 0 else { return nil }
        let weeks = JS.int((Double(sessionsLeft) / perWeek).rounded(.up))
        guard weeks > 0, weeks <= 260 else { return nil }
        return SkillForecast(weeks: weeks, rungsLeft: rungsLeft, perWeek: perWeek, top: tree.levels.last ?? "")
    }
    /// getExerciseSkillProgress: distinct days on target at this level, and days logged at it.
    static func levelProgress(_ skill: String, _ levelIndex: Int, _ tree: SkillTree, _ trees: [(key: String, tree: SkillTree)], _ sessions: [SkillSession]) -> (atLevel: Int, logged: Int) {
        var levelDays = Set<String>(), loggedDays = Set<String>()
        let tg = levelTarget(tree, levelIndex)
        for s in sessions where s.type == "strength" && !s.date.isEmpty {
            let here = s.exercises.filter { e in skillWork(e.name ?? "", trees).map { $0.skill == skill && $0.levelIndex == levelIndex } ?? false }
            if !here.isEmpty { loggedDays.insert(s.date) }
            if here.contains(where: { e in tg.map { t in e.values.contains { $0 >= t } } ?? true }) { levelDays.insert(s.date) }
        }
        return (levelDays.count, loggedDays.count)
    }
    /// suggestExerciseAdvance, from getExerciseSkillProgress over every logged lift.
    public static func exerciseAdvance(_ sg: SkillGoal, trees: [(key: String, tree: SkillTree)], sessions: [SkillSession]) -> SkillAdvice? {
        guard let tree = trees.first(where: { $0.key == sg.skill })?.tree else { return nil }
        let lp = levelProgress(sg.skill, sg.levelIndex, tree, trees, sessions)
        let atLevel = lp.atLevel, logged = lp.logged
        let lvl = sg.levelIndex + 1 - tree.gateLevels, total = tree.levels.count - tree.gateLevels
        if lvl < 1 {
            let wants = tree.prereqNeeds.joined(separator: " and ")
            let first = (tree.levels.first ?? "").replacingOccurrences(of: "\\s*\\(prerequisite\\)$", with: "", options: .regularExpression)
            return SkillAdvice(label: tree.label, action: "hold", note: "Not started — needs \(wants.isEmpty ? first : wants)")
        }
        if sg.levelIndex >= tree.levels.count - 1 { return SkillAdvice(label: tree.label, action: "top", note: "Level \(lvl) of \(total) — top of the ladder, keep it in rotation") }
        if sg.isMaintenance { return SkillAdvice(label: tree.label, action: "hold", note: "On maintenance — held at level \(lvl) while you focus elsewhere.") }
        let tgt = (sg.levelIndex < tree.targets.count ? tree.targets[sg.levelIndex] : nil) ?? ""
        if atLevel == 0 {
            return SkillAdvice(label: tree.label, action: "hold", note: logged > 0 ? "Not on target yet\(tgt.isEmpty ? "" : " — aim for \(tgt)")" : "Not logged yet — placed up to 3\u{00d7} a week")
        }
        if atLevel < exerciseSkillSessionsToAdvance {
            return SkillAdvice(label: tree.label, action: "hold", note: "\(atLevel) of \(exerciseSkillSessionsToAdvance) sessions on target at level \(lvl)", atLevel: atLevel)
        }
        return SkillAdvice(label: tree.label, action: "advance", note: "\(atLevel) sessions on target at level \(lvl). Ready for \(tree.levels[sg.levelIndex + 1]).",
                           nextLevel: tree.levels[sg.levelIndex + 1], atLevel: atLevel)
    }
    /// suggestMobilityAdvance, from getMobilitySkillProgress over the last three weeks of mobility sessions.
    public static func mobilityAdvance(_ sg: SkillGoal, trees: [(key: String, tree: SkillTree)], sessions: [SkillSession], today: String) -> SkillAdvice? {
        guard let tree = trees.first(where: { $0.key == sg.skill })?.tree else { return nil }
        if sg.levelIndex >= tree.levels.count - 1 {
            return SkillAdvice(label: tree.label, action: "top", note: "Level \(sg.levelIndex + 1) of \(tree.levels.count) — top of the ladder, maintain")
        }
        // Inside the window: a day's midnight not before now less 21 days, read at the frozen morning.
        var hits: [(date: String, st: SkillSession.St)] = []
        for s in sessions where s.type == "mobility" && !s.date.isEmpty {
            if Day.between(s.date, today) > mobilityAdvanceWindowDays - 1 { continue }
            if let since = sg.advancedOn, !since.isEmpty, s.date < since { continue }
            for st in s.stretches where st.skill == sg.skill && st.levelIndex == Double(sg.levelIndex) { hits.append((s.date, st)) }
        }
        var sessionsN = 0, tests = 0, testsPassed = 0, weeklySeconds = 0.0, weeksAtDose = 0
        if !hits.isEmpty {
            let working = hits.filter { !$0.st.isReadinessTest }, testHits = hits.filter { $0.st.isReadinessTest }
            var byDate: [(String, Double)] = []
            for h in working {
                let secs = h.st.stretch.map { p in var q = p; if (q.skill ?? "").isEmpty { q.skill = "true" }; return Warmup.romSeconds(q) } ?? 0
                if let k = byDate.firstIndex(where: { $0.0 == h.date }) { byDate[k].1 = min(Warmup.mobilitySessionCapSeconds, byDate[k].1 + secs) }
                else { byDate.append((h.date, min(Warmup.mobilitySessionCapSeconds, secs))) }
            }
            let total = byDate.reduce(0) { $0 + $1.1 }
            var byWeek: [(String, Double)] = []
            for (d, secs) in byDate {
                let w = Day.weekStart(d)
                if let k = byWeek.firstIndex(where: { $0.0 == w }) { byWeek[k].1 += secs } else { byWeek.append((w, secs)) }
            }
            weeksAtDose = byWeek.filter { $0.1 >= mobilityWeeklyProductiveSeconds }.count
            sessionsN = working.count; tests = testHits.count; testsPassed = testHits.filter { $0.st.passed }.count
            let maxW = Double(mobilityAdvanceWindowDays) / 7
            let spanned: Double = {
                guard let first = byDate.map(\.0).min() else { return maxW }
                let days = Double(Day.between(first, today)) + 1
                return max(1, min(maxW, (days / 7).rounded(.up)))
            }()
            weeklySeconds = JS.round(total / spanned)
        }
        let productiveMin = JS.str(JS.round(mobilityWeeklyProductiveSeconds / 60))
        func out(_ action: String, _ note: String) -> SkillAdvice {
            SkillAdvice(label: tree.label, action: action, note: note, nextLevel: action == "advance" ? tree.levels[sg.levelIndex + 1] : nil,
                        weeklySeconds: weeklySeconds, weeksAtDose: weeksAtDose)
        }
        if weeklySeconds < mobilityWeeklyProductiveSeconds {
            return out("hold", "\(JS.str(JS.round(weeklySeconds / 60))) of ~\(productiveMin) min/week — under the useful dose")
        }
        if weeksAtDose < mobilityMinWeeksAtDose {
            return out("hold", "~\(productiveMin) min/week for \(weeksAtDose)wk — \(mobilityMinWeeksAtDose) before moving up")
        }
        if testsPassed >= 2 { return out("advance", "\(sessionsN) sessions, \(testsPassed) tests held — ready for the next level") }
        if tests == 0 { return out("test", "\(sessionsN) sessions in — log the readiness test when it appears") }
        return out("hold", "\(sessionsN) sessions logged, next level held \(testsPassed) time\(testsPassed == 1 ? "" : "s"). Two clean holds moves you up.")
    }
    /// The skills section: each skill goal not on maintenance, in the order saved.
    public static func skills(_ goals: [SkillGoal], exerciseTrees: [(key: String, tree: SkillTree)], mobilityTrees: [(key: String, tree: SkillTree)],
                              sessions: [SkillSession], today: String) -> [SkillAdvice] {
        goals.filter { !$0.isMaintenance }.compactMap { sg in
            sg.category == "exercise" ? exerciseAdvance(sg, trees: exerciseTrees, sessions: sessions)
                : mobilityAdvance(sg, trees: mobilityTrees, sessions: sessions, today: today)
        }
    }

    // MARK: the deload signal

    /// checkDeloadSignal's answer, as the review shows it.
    public struct Deload: Equatable { public var strength: String; public var lifts: [String]?; public var reason: String
        public init(strength: String, lifts: [String]?, reason: String) { self.strength = strength; self.lifts = lifts; self.reason = reason } }
    static func deload(_ v: Plan.V?) -> Deload? {
        guard let v, v.truthy else { return nil }
        return Deload(strength: v["strength"].text, lifts: v["lifts"].isArr ? v["lifts"].strs : nil, reason: v["reason"].text)
    }
}

extension Plan.Planner {
    /// The review's deload line (checkDeloadSignal), read on the planner's frozen day.
    func weekReviewDeload() -> WeekReview.Deload? { WeekReview.deload(checkDeloadSignal()) }
}
