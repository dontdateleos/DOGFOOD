import Foundation
import Engine
import StoreCore

/* Plan (Tab.build; the old app's Plan tab, panel-plan, in its Studio look): the sessions of the last four
   weeks as one big figure against the four before (stBuildHero), the last eight weeks as bars,
   and the rows Block, Program, Goals, Body and Weight with what is in each ("Build: real details under
   each row"). The pages behind the rows are below: the block's weeks, Plan the week (the
   training setup and Generate), Goals, Body. */
public struct BuildScreen {
    public struct Row: Equatable { public var title: String, sub: String }
    public struct BlockInfo: Equatable {
        public var type: String, name: String, week: Int, length: Int, title: String, focus: String
    }

    public let day: AppDay
    /// Sessions in each of the last eight 7-day windows ending today, oldest first.
    public let weeks: [Int]
    public let lastFour: Int
    public let fourBefore: Int
    public let block: BlockInfo?
    public let position: Plan.Planner.Position
    public let rows: [Row]
    /// settings:blockConfig as the planner left it after reading (the app's getBlockConfig
    /// writes the frozen block lengths and the anchor as it reads).
    public let writes: [(key: String, value: JSONValue?)]
    /// Plan's goals, block, muscles, bests and tests.
    public let board: PlanBoard

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        self.day = day
        board = PlanBoard(day: day, records: records, content: content)
        let t = day.today
        var sess: [String: Int] = [:]
        for k in records.keys(prefix: "training:") {
            let parts = k.split(separator: ":")
            guard parts.count >= 2, records.object(k) != nil else { continue }
            sess[String(parts[1]), default: 0] += 1
        }
        var wv: [Int] = []
        for w in stride(from: 7, through: 0, by: -1) {
            var n = 0
            for x in 0..<7 { n += sess[Day.shift(t, -(w * 7 + x))] ?? 0 }
            wv.append(n)
        }
        weeks = wv
        lastFour = wv.suffix(4).reduce(0, +)
        fourBefore = wv.prefix(4).reduce(0, +)

        let p = PlanBridge.planner(records, content: content, today: t)
        let pos = p.position(t)
        position = pos
        block = Self.blockInfo(p, records: records, date: t)
        writes = PlanBridge.changes(from: records, p).filter { $0.key == "settings:blockConfig" }

        var r: [Row] = []
        r.append(Row(title: "Block", sub: block?.title ?? (pos.weekInBlock > 0 ? "Week \(pos.weekInBlock) of \(pos.length)" : "Where this block starts and ends")))
        let setup = records.object("settings:trainingSetup")
        let split = Words.sentence(p.recommendedSplitLabel())
        if let s = setup {
            let n = s.strings("availableDays")?.count ?? 0
            let len = ProgramSetup.lengthWords(s)
            r.append(Row(title: "Program", sub: (["\(n) days", len, split.isEmpty ? nil : split] as [String?]).compactMap { $0 }.joined(separator: " \u{00B7} ")))
        } else {
            r.append(Row(title: "Program", sub: "Days, session length and split"))
        }
        let gl = p.goalList(t).prefix(3).map { g -> String in
            let lane = Goals.laneText(g)
            return Goals.short(g["type"].text) + (lane.isEmpty ? "" : " " + lane)
        }.joined(separator: " \u{00B7} ")
        r.append(Row(title: "Goals", sub: gl.isEmpty ? "What you are building towards" : gl))
        let sk = Body.skills(p, content: content, date: t).first.map { "\(Words.sentence($0.label)) L\($0.now)" }
        let inj = records.keys(prefix: "injury:").compactMap { records.object($0) }.filter { $0.bool("resolved") != true }
        let injT = inj.isEmpty ? nil : "\(inj.count) injur\(inj.count == 1 ? "y" : "ies")"
        let body = [injT, sk].compactMap { $0 }.joined(separator: " \u{00B7} ")
        r.append(Row(title: "Body", sub: body.isEmpty ? "Skills, injuries and tests" : body))
        r.append(Row(title: "Weight", sub: "Bodyweight and where it is heading"))
        rows = r
    }

    /// The figure's line under it (buildIns).
    public var insight: String {
        if fourBefore == 0 && lastFour > 0 { return "A good start." }
        if lastFour == fourBefore { return "The same as the 4 weeks before." }
        return "\(lastFour > fourBefore ? "Up" : "Down") from \(fourBefore) the 4 weeks before."
    }
    /// Nothing logged in eight weeks: the empty state (stEmpBuild) in place of the figure.
    public var isEmpty: Bool { lastFour == 0 && fourBefore == 0 }

    /// blockInfo(date): the block's name and week, named after the plan you are actually on
    /// when most of this week's planned lifts carry another focus.
    static func blockInfo(_ p: Plan.Planner, records: RecordBag, date: String) -> BlockInfo? {
        let pos = p.position(date)
        // On a coach's plan, the block is the coach's.
        if let c = PersonalSync.block(records, on: date) {
            return BlockInfo(type: "coach", name: c.title, week: c.week(date), length: c.weeks, title: "\(c.title) \u{00B7} Week \(c.week(date)) of \(c.weeks)", focus: c.focus)
        }
        guard pos.weekInBlock > 0 else { return nil }
        let type = p.blockType(date)
        var key = type ?? ""
        var T = type.map { p.blockTypeDef($0) } ?? .undef
        if T.truthy, T["liftFocus"].truthy || T["powerLead"].truthy {
            let ws = Day.weekStart(date)
            let wk = Set((0..<7).map { Day.shift(ws, $0) })
            var tally: [String: Int] = [:], order: [String] = [], lifts = 0
            for k in records.keys(prefix: "weekplan:") {
                let parts = k.split(separator: ":")
                guard parts.count >= 2, wk.contains(String(parts[1])), let b = records.object(k), b.string("type") == "strength",
                      let f = b.object("details")?.string("plannedFocus"), f != "general" else { continue }
                if tally[f] == nil { order.append(f) }
                tally[f, default: 0] += 1; lifts += 1
            }
            let top = order.max { (tally[$0] ?? 0) < (tally[$1] ?? 0) }
            let want = T["powerLead"].truthy ? "power" : T["liftFocus"].text
            let map = ["hypertrophy": "muscle", "strength": "strength", "power": "power"]
            if let top, lifts >= 2, Double(tally[top]!) / Double(lifts) > 0.5, top != want, let m = map[top], p.blockTypeDef(m).truthy {
                key = m; T = p.blockTypeDef(m)
            }
        }
        let label = T.truthy ? T["label"].text : ""
        var focus = T.truthy ? T["note"].text : ""
        if let r = focus.range(of: "\u{2014}") { focus = String(focus[r.upperBound...]).trimmingCharacters(in: .whitespaces) }
        if let f = focus.first { focus = f.uppercased() + focus.dropFirst() }
        return BlockInfo(type: key, name: label, week: pos.weekInBlock, length: pos.length,
                         title: (label.isEmpty ? "" : label + " \u{00B7} ") + "Week \(pos.weekInBlock) of \(pos.length)", focus: focus)
    }
}

// MARK: - The block page

/* Block (buildBlockPage): "Strength · 5 weeks", a chip a week (a tick on weeks done, the easy
   week marked), and the block's focus. */
public struct BlockPage: Equatable {
    public struct Week: Equatable {
        public var label: String, start: String
        public var done: Bool, now: Bool, easy: Bool
        public var small: String?
    }
    public var heading: String
    /// The block's name: "Strength", or what the coach called it.
    public var name: String
    public var weeks: [Week]
    public var focus: String
    /// The block's sessions in order, for the ring.
    public var ring = BlockRing()
    /// What follows this block: its name, what it trains, the day it starts. Nil without goals.
    public struct Next: Equatable { public var label: String, focus: String, start: String, starts: String }
    public var next: Next? = nil

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let pos = p.position(day.today)
        let type = p.blockType(day.today)
        let T = type.map { p.blockTypeDef($0) } ?? .undef
        let label = T.truthy ? T["label"].text : (type ?? "Block")
        if let c = PersonalSync.block(records, on: day.today) {
            name = c.title
            heading = "\(c.title) \u{00B7} \(c.weeks) week\(c.weeks == 1 ? "" : "s")"
            focus = c.focus.isEmpty ? "Follows your coach\u{2019}s plan." : c.focus
            weeks = Self.weeks(c, day)
            ring = BlockRing(starts: weeks.map(\.start), day: day, records: records)
            next = PersonalSync.block(records, on: day.today, after: true).map { Self.next($0, day) }
            return
        }
        name = label
        heading = "\(label) \u{00B7} \(pos.length) weeks"
        var note = T.truthy ? T["note"].text : ""
        if let r = note.range(of: "^[^\u{2014}-]*[\u{2014}-]\\s*", options: .regularExpression) { note.removeSubrange(r) }
        if let f = note.first { note = f.uppercased() + note.dropFirst() }
        focus = note.isEmpty ? "Follows the plan for this block." : note
        let first = Day.shift(Day.weekStart(day.today), -(pos.weekInBlock - 1) * 7)
        // This week made easy by hand (weekmeta deload) reads Easy too, as Train's test card says.
        let easyNow = records.object("weekmeta:\(Day.weekStart(day.today))")?.bool("deload") == true || pos.isDeload
        weeks = (1...max(1, pos.length)).map { w in
            let dl = (w == pos.length && Double(pos.length) > p.K["BLOCK_CHAIN_MAX_WEEKS"].number) || (w == pos.weekInBlock && easyNow)
            let past = w < pos.weekInBlock
            return Week(label: (past ? "\u{2713} " : "") + "W\(w)", start: Day.shift(first, (w - 1) * 7), done: past,
                        now: w == pos.weekInBlock, easy: dl, small: dl ? "Easy" : nil)
        }
        ring = BlockRing(starts: weeks.map(\.start), day: day, records: records)
        let after = Day.shift(first, max(1, pos.length) * 7)
        if let c = PersonalSync.block(records, on: day.today, after: true) { next = Self.next(c, day) } else if let nt = p.blockType(after) {
            let N = p.blockTypeDef(nt)
            var nn = N.truthy ? N["note"].text : ""
            if let r = nn.range(of: "^[^\u{2014}-]*[\u{2014}-]\\s*", options: .regularExpression) { nn.removeSubrange(r) }
            if let f = nn.first { nn = f.uppercased() + nn.dropFirst() }
            let weeksOff = max(0, Day.between(Day.weekStart(day.today), after) / 7)
            next = Next(label: N.truthy ? N["label"].text : nt, focus: nn, start: after,
                        starts: weeksOff <= 1 ? "Starts next week" : "Starts in \(weeksOff) weeks")
        }
    }

    /// The coach's weeks, with the ones the coach made easy.
    private static func weeks(_ c: PersonalSync.Block, _ day: AppDay) -> [Week] {
        let now = c.week(day.today)
        return (1...c.weeks).map { w in
            Week(label: (w < now ? "\u{2713} " : "") + "W\(w)", start: Day.shift(c.start, (w - 1) * 7), done: w < now, now: w == now,
                 easy: c.easy.contains(w), small: c.easy.contains(w) ? "Easy" : nil)
        }
    }
    private static func next(_ c: PersonalSync.Block, _ day: AppDay) -> Next {
        let off = max(0, Day.between(Day.weekStart(day.today), c.start) / 7)
        return Next(label: c.title, focus: c.focus, start: c.start, starts: off <= 1 ? "Starts next week" : "Starts in \(off) weeks")
    }
}

// MARK: - Plan the week

/* Plan the week (planWeekSheet): which days you can train, the session length, two a day, the
   more options, the goals and sport rows, the split and the deload box, Generate. Saving the
   setup writes settings:trainingSetup in the shape the old app writes; Generate runs the planner
   (generateMultiWeekProgram) and writes the weekplan blocks it placed. */
public struct ProgramSetup: Equatable {
    public static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    /// Three lengths, each "about" (2026-12-21; before: 15, 20, 30, 45, 60, 75, 90+). A length
    /// saved before that stays as it is until changed, and shows as "About N min".
    public static let lengths: [(value: String, label: String)] = [("30", "About 30 min"), ("60", "About 60 min"), ("90", "About 90 min")]
    public static func lengthLabel(_ v: String) -> String { lengths.first { $0.value == v }?.label ?? "About \(v) min" }
    public static let splits: [(value: String, label: String)] = [("full_body", "Full body"), ("upper_lower", "Upper / Lower"), ("upper_lower_full", "Upper / Lower / Full"), ("ppl", "Push / Pull / Legs")]
    /// More options: three checkboxes (2026-12-21; the old app had nine). Supersets, the runner's
    /// short lift and filling spare time are the planner's own call now; drop sets, morning
    /// mobility and bodyweight-only mobility are gone.
    public static let options: [(key: String, label: String, def: Bool)] = [
        ("bodyweightAll", "No gym \u{2014} bodyweight only", false),
        ("includeMobility", "Mobility sessions", true),
        ("finishers", "Optional finisher after lift days", true),
    ]

    public var days: [String]
    public var sessionLength: String
    /// "Different length each day": off unless switched on. Each chosen day then has its own
    /// length (`dayLengths`, by weekday); a day without one takes `sessionLength`.
    public var perDay = false
    public var dayLengths: [String: String] = [:]
    /// The chosen days planned with no equipment ("Some days at home"), by weekday.
    public var homeDays: [String] = []
    /// A pull-up bar where there is no gym: at home, or every day with "No gym".
    public var bar = false
    /// Whether any day is trained without a gym, so the bar is worth asking about.
    public var anyHome: Bool { flags["bodyweightAll"] == true || homeCount > 0 }
    public var multiSessionOk: Bool
    public var flags: [String: Bool]
    public var split = "auto"
    public var weeks = 1
    public var deload: Bool
    /// "Full Body" for the Recommended option ("Full Body (auto)"); "" says "Auto".
    public var recommended: String
    public var goalsSummary: String
    public var sportSummary: String
    /// "Lifts a week" and "Runs a week" set by hand (nil: the planner's own count), and what a full
    /// week gets as the setup stands (a count set by hand, fitted to the days).
    public var lifts: Int? = nil
    public var runs: Int? = nil
    public var planLifts = 0
    public var planRuns = 0

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let s = records.object("settings:trainingSetup")
        days = s?.strings("availableDays") ?? []
        sessionLength = s?.string("sessionLength") ?? "60"
        perDay = s?.bool("perDayLength") ?? false
        for d in Self.weekdays { if let v = s?.object("dayLengths")?.string(d), !v.isEmpty { dayLengths[d] = v } }
        homeDays = s?.strings("homeDays") ?? []
        bar = s?.bool("pullupBar") ?? false
        multiSessionOk = s?.bool("multiSessionOk") ?? false
        var f: [String: Bool] = [:]
        for o in Self.options {
            f[o.key] = s?.bool(o.key) ?? o.def
        }
        flags = f
        split = s?.string("split") ?? "auto"
        let p = PlanBridge.planner(records, content: content, today: day.today)
        recommended = Words.sentence(p.recommendedSplitLabel())
        let named = p.goalList().filter { !$0["stayFitSecond"].truthy && !$0["implied"].truthy }.map { $0["stayFit"].truthy ? Goals.short("general_fitness") : Goals.short($0["type"].text) }.filter { !$0.isEmpty }
        goalsSummary = named.isEmpty ? "none set" : named.joined(separator: " \u{00B7} ")
        sportSummary = p.sportSummary()
        lifts = s?.number("liftsPerWeek").map { Int($0) }
        runs = s?.number("runsPerWeek").map { Int($0) }
        if let c = p.weekCounts() { planLifts = c.lifts; planRuns = c.runs }
        deload = records.object("weekmeta:\(Day.weekStart(day.today))")?.bool("deload") ?? false
    }

    /// This week's deload box, as the records have it.
    public static func deload(_ records: RecordBag, today: String) -> Bool { records.object("weekmeta:\(Day.weekStart(today))")?.bool("deload") ?? false }

    /// The counts and the goal words read again, after a change to the setup has been saved.
    public mutating func refresh(day: AppDay, records: RecordBag, content: EngineContent) {
        let n = ProgramSetup(day: day, records: records, content: content)
        planLifts = n.planLifts; planRuns = n.planRuns; recommended = n.recommended; goalsSummary = n.goalsSummary; sportSummary = n.sportSummary
    }
    /// One more or one fewer lift (or run) a week, from what the week has now: 0 to the days chosen.
    public mutating func step(lifts by: Int) { lifts = max(0, min(days.count, planLifts + by)) }
    public mutating func step(runs by: Int) { runs = max(0, min(days.count, planRuns + by)) }

    /// When: "Mon, Wed, Fri, Sat" over "About 60 min · 2 at home".
    /// "4 days, about 60 minutes each.": under Plan my week.
    public var weekLine: String {
        guard !days.isEmpty else { return "Pick the days you can train." }
        let n = "\(days.count) day\(days.count == 1 ? "" : "s")"
        return perDay ? n + ", each its own length." : n + ", about \(sessionLength.isEmpty ? "60" : sessionLength) minutes\(days.count == 1 ? "" : " each")."
    }
    public var whenTitle: String { days.isEmpty ? "No days yet" : Self.weekdays.filter { days.contains($0) }.joined(separator: ", ") }
    public var whenSub: String {
        ([lengthSummary.map { $0.hasPrefix("~") ? "About " + $0.dropFirst() : $0 },
          flags["bodyweightAll"] == true ? (bar ? "bodyweight and a bar" : "bodyweight only") : homeCount > 0 ? "\(homeCount) at home" : nil] as [String?]).compactMap { $0 }.joined(separator: " \u{00B7} ")
    }
    /// What: "3 lifts and 1 run" over "Strength · Running · mobility on top".
    public var whatTitle: String {
        let l = planLifts == 0 ? nil : "\(planLifts) lift\(planLifts == 1 ? "" : "s")", r = planRuns == 0 ? nil : "\(planRuns) run\(planRuns == 1 ? "" : "s")"
        let both = [l, r].compactMap { $0 }.joined(separator: " and ")
        return both.isEmpty ? (goalsSummary == "none set" ? "Set a goal first" : "Nothing yet") : both
    }
    public var whatSub: String {
        // The planner starts a new lifter at three: said, with where to change it.
        ([goalsSummary == "none set" ? nil : goalsSummary, lifts == nil && planRuns == 0 && planLifts > 0 && planLifts < min(days.count, 6) ? "\(planLifts) to start, add more here" : nil, flags["includeMobility"] ?? true ? "mobility on top" : nil] as [String?]).compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    /// "4 days · ~60 min" (renderSettingsSummaries).
    public var summary: String {
        let n = days.count
        return ([n > 0 ? "\(n) day\(n == 1 ? "" : "s")" : "no days set", lengthSummary,
                 flags["bodyweightAll"] == true ? "bodyweight" : homeCount > 0 ? "\(homeCount) at home" : nil] as [String?]).compactMap { $0 }.joined(separator: " \u{00B7} ")
    }
    /// How many of the chosen days are at home.
    public var homeCount: Int { days.filter { homeDays.contains($0) }.count }
    /// The length a day's session is planned to: its own when each day has one.
    public func length(for weekday: String) -> String { perDay ? (dayLengths[weekday] ?? sessionLength) : sessionLength }
    /// "~60 min", or "30 to 90 min" when the chosen days differ.
    public var lengthSummary: String? {
        let all = Self.weekdays.filter { days.contains($0) }.compactMap { Int(length(for: $0)) }
        if perDay, let lo = all.min(), let hi = all.max(), lo != hi { return "\(lo) to \(hi) min" }
        if perDay, let one = all.first { return "~\(one) min" }
        return sessionLength.isEmpty ? nil : "~\(sessionLength) min"
    }
    /// The same from the stored setup.
    public static func lengthWords(_ s: JSONObject) -> String? {
        let one = s.string("sessionLength") ?? ""
        if s.bool("perDayLength") == true, !PlanBridge.webRules {
            let all = (s.strings("availableDays") ?? []).compactMap { Int(s.object("dayLengths")?.string($0) ?? one) }
            if let lo = all.min(), let hi = all.max() { return lo == hi ? "~\(lo) min" : "\(lo) to \(hi) min" }
        }
        return one.isEmpty ? nil : "~\(one) min"
    }
    /// The chosen days, each with its length, for the rows shown when each day has its own.
    public var dayRows: [(day: String, length: String)] { Self.weekdays.filter { days.contains($0) }.map { ($0, length(for: $0)) } }
    /// Switches "Different length each day": on, every chosen day starts at the one length.
    public mutating func setPerDay(_ on: Bool) {
        perDay = on
        if on { for d in Self.weekdays where days.contains(d) && dayLengths[d] == nil { dayLengths[d] = sessionLength } }
    }
    public var splitLabel: String {
        if split == "auto" { return recommended.isEmpty ? "Auto" : "\(recommended) (auto)" }
        return Self.splits.first { $0.value == split }?.label ?? split
    }

    /// settings:trainingSetup after this setup is saved: the fields the old app's form writes,
    /// every other field kept.
    public func setupRecord(_ records: RecordBag) -> JSONValue {
        var o = records.object("settings:trainingSetup") ?? JSONObject()
        o.setStrings("availableDays", Self.weekdays.filter { days.contains($0) })
        o.setString("sessionLength", sessionLength)
        // Each day's own length: written once it has been switched on, and kept when switched off
        // again so the choices are there next time.
        if perDay || o["perDayLength"] != nil { o.setBool("perDayLength", perDay) }
        if perDay {
            var m = JSONObject()
            for d in Self.weekdays { if let v = dayLengths[d] ?? (days.contains(d) ? sessionLength : nil) { m.setString(d, v) } }
            o["dayLengths"] = .object(m)
        }
        // Written once a day has been marked, and kept (empty) after, so the record says none.
        if !homeDays.isEmpty || o["homeDays"] != nil { o.setStrings("homeDays", Self.weekdays.filter { homeDays.contains($0) }) }
        if bar || o["pullupBar"] != nil { o.setBool("pullupBar", bar) }
        o.setBool("multiSessionOk", multiSessionOk)
        for k in ["bodyweightAll", "finishers"] { o.setBool(k, flags[k] ?? false) }
        // Kept with the setup since 2026-12-22, so every replan uses them; not written while they
        // are the planner's own choice.
        if split != "auto" || o["split"] != nil { o.setString("split", split) }
        if flags["includeMobility"] == false || o["includeMobility"] != nil { o.setBool("includeMobility", flags["includeMobility"] ?? true) }
        // Only there while set by hand: without them the planner shares the days out itself.
        o["liftsPerWeek"] = lifts.map { .number(Double($0)) }
        o["runsPerWeek"] = runs.map { .number(Double($0)) }
        return .object(o)
    }

    /// The setup saved as it is changed, without planning: settings:trainingSetup and this week's
    /// deload box (weekmeta), only what differs from the records. Generate then only replans.
    public func saveWrites(day: AppDay, records: RecordBag, content: EngineContent? = nil) -> [(key: String, value: JSONValue?)] {
        var w: [(key: String, value: JSONValue?)] = []
        let rec = setupRecord(records)
        if records["settings:trainingSetup"] != rec { w.append(("settings:trainingSetup", rec)) }
        let wk = "weekmeta:\(Day.weekStart(day.today))"
        var meta = records.object(wk) ?? JSONObject()
        if (meta.bool("deload") ?? false) != deload { meta.setBool("deload", deload); if content != nil { meta["manual"] = deload ? .bool(true) : nil }; w.append((wk, .object(meta)))
            // The week's open sessions come down with the box, and go back with it.
            if let content { w += EasyWeek.writes(on: deload, day: day, records: records, content: content) }
        }
        return w
    }

    public struct Generated {
        public var writes: [(key: String, value: JSONValue?)]
        /// The toast ("1 week planned"), or why nothing was placed.
        public var message: String
        public var placed: Int
        public var failed: Bool
        /// Nothing placed because the days are planned already: a replan is offered.
        public var full = false
    }

    /// The writes of a plan without this week's days.
    public static func nextWeekOnly(_ w: [(key: String, value: JSONValue?)], today: String) -> [(key: String, value: JSONValue?)] {
        let next = Day.shift(Day.weekStart(today), 7)
        return w.filter { x in
            let p = x.key.split(separator: ":")
            guard p.count >= 2, ["weekplan", "planned_session"].contains(String(p[0])) else { return true }
            return String(p[1]) >= next
        }
    }

    /// Open sessions from today to the end of the week on days no longer picked: Generate would only add to them.
    public func oldDays(day: AppDay, records: RecordBag) -> Bool {
        let monday = Day.weekStart(day.today)
        return PlanKeep.openDates((0..<7).map { Day.shift(monday, $0) }, today: day.today, records: records).contains { d in
            guard !days.contains(Self.weekdays[Day.weekdayMon0(d)]) else { return false }
            return ["am", "pm"].contains { slot in
                guard let s = records.object("weekplan:\(d):\(slot)"), !PlanKeep.kept(s) else { return false }
                return ["strength", "run"].contains(s.string("type") ?? "")
            }
        }
    }
    /// Different days, lengths or kit from `o`.
    public func asksOther(than o: ProgramSetup) -> Bool {
        days != o.days || ((anyHome || o.anyHome) && bar != o.bar) || flags["bodyweightAll"] ?? false != o.flags["bodyweightAll"] ?? false || days.contains { length(for: $0) != o.length(for: $0) }
    }

    /// The days ahead planned again from this setup. What is logged, a coach's, or moved or
    /// swapped by you stays.
    public func replan(day: AppDay, records: RecordBag, content: EngineContent) -> Generated {
        var recs = records
        recs.set("settings:trainingSetup", setupRecord(records))
        let r = GoalSave.rebuild(recs, day: day, content: content)
        guard r.generated else { return Generated(writes: [], message: "Everything ahead is logged, a coach\u{2019}s or yours, so it stays.", placed: 0, failed: true) }
        var w = r.writes
        if records["settings:trainingSetup"] != recs["settings:trainingSetup"], !w.contains(where: { $0.key == "settings:trainingSetup" }) { w.append(("settings:trainingSetup", recs["settings:trainingSetup"])) }
        return Generated(writes: NoGym.settled(w, day: day, records: records, content: content), message: "\(r.cleared) session\(r.cleared == 1 ? "" : "s") replanned", placed: r.cleared, failed: false)
    }

    /// Saves the setup, then runs Generate for `weeks` weeks with the chosen split.
    public func generate(day: AppDay, records: RecordBag, content: EngineContent) -> Generated {
        var recs = records
        recs.set("settings:trainingSetup", setupRecord(records))
        let p = PlanBridge.planner(recs, content: content, today: day.today)
        var opt = Plan.Planner.Options()
        opt.includeMobility = flags["includeMobility"] ?? true
        let res = p.generateMultiWeekProgram(weeks, split, opt)
        var writes = PlanBridge.changes(from: records, p)
        if let w = writes.firstIndex(where: { $0.key == "settings:trainingSetup" }) { writes[w].value = recs["settings:trainingSetup"] }
        else if records["settings:trainingSetup"] != recs["settings:trainingSetup"] { writes.append(("settings:trainingSetup", recs["settings:trainingSetup"])) }
        let first = res.first { !$0.result["weekPassed"].truthy } ?? res.first
        if let e = first?.result["error"], e.truthy {
            let why = e.text == "no-setup" ? "Pick the days you can train first." : e.text == "no-goals" ? "Set a goal first." : "The week was not made: \(e.text)."
            return Generated(writes: writes, message: why, placed: 0, failed: true)
        }
        let before = Set(records.keys(prefix: "weekplan:")), after = Set(p.stored.keys.filter { $0.hasPrefix("weekplan:") })
        let newWeeks = Set(after.subtracting(before).compactMap { k -> String? in
            let parts = k.split(separator: ":"); return parts.count >= 2 ? Day.weekStart(String(parts[1])) : nil })
        let placed = newWeeks.count
        let passed = res.first?.result["weekPassed"].truthy == true
        if placed == 0 {
            let gone = Self.weekdays.enumerated().allSatisfy { i, d in !days.contains(d) || Day.shift(Day.weekStart(day.today), i) < day.today }
            // Late in the week with no day left in it: the next one is what is wanted.
            if gone, weeks == 1 {
                var s = self; s.weeks = 2
                var g = s.generate(day: day, records: records, content: content)
                if !g.failed { g.message = "Next week planned" }
                return g
            }
            return Generated(writes: writes, message: gone
                ? "Every training day you chose has already gone this week. Plan 4 or 8 weeks to go further ahead, or add a day you can still train."
                : "Your days are already planned.", placed: 0, failed: true, full: !gone)
        }
        let msg = placed == weeks ? "\(weeks) week\(weeks == 1 ? "" : "s") planned"
            : "\(placed) of \(weeks) week\(weeks == 1 ? "" : "s") planned \u{00B7} " + (passed && placed == weeks - 1 ? "this week\u{2019}s days have gone" : "the rest were already full")
        return Generated(writes: NoGym.settled(writes, day: day, records: records, content: content), message: msg, placed: placed, failed: false)
    }
}

/// The week as planned: a line a day, Monday to Sunday (the Week grid's days).
public struct PlannedWeek: Equatable {
    public struct Day: Equatable {
        public var date: String, name: String, sessions: [String]; public var today: Bool
        public var done = false, off = false
        /// Locked by you (held in Program's This week): a replan, Rebalance and Clear leave it.
        public var locked = false
        /// Whether holding it can lock it: something planned, from today on, not done.
        public var lockable: Bool { !sessions.isEmpty && !done }
        /// "Full body · done", "Day off", "Rest".
        public var words: String {
            if sessions.isEmpty { return done ? "Done" : off ? "Day off" : "Rest" }
            return sessions.joined(separator: " \u{00B7} ") + (done ? " \u{00B7} done" : "")
        }
    }
    public var days: [Day]
    public init(day: AppDay, records: RecordBag, weekStart: String? = nil) {
        let ws = weekStart ?? Engine.Day.weekStart(day.today)
        let count = WeekCount((0..<7).map { Engine.Day.shift(ws, $0) }, today: day.today, records: records)
        days = (0..<7).map { i in
            let d = Engine.Day.shift(ws, i)
            let s = ["am", "pm"].compactMap { records.object("weekplan:\(d):\($0)") }.map { PlannedWeek.title($0) }
            let done = count.planned.contains { $0.date == d } ? count.left(on: d).isEmpty : !count.logged(on: d).isEmpty
            let locked = ["am", "pm"].contains { PlanKeep.locked(records.object("weekplan:\(d):\($0)")) }
            var out = Day(date: d, name: ProgramSetup.weekdays[i], sessions: s, today: d == day.today, done: done, off: records["dayoff:\(d)"] != nil)
            out.locked = locked && !done && d >= day.today
            return out
        }
    }
    /// The title with a run's distance: "Easy run 6 km" (in kilometres; Units puts it in miles).
    public static func titleFar(_ b: JSONObject) -> String {
        let t = title(b)
        guard b.string("type") == "run", let km = b.object("details")?.number("distanceKm"), km > 0 else { return t }
        return "\(t) \(JS.str(km)) km"
    }
    /// sessionTitle for a planned block.
    public static func title(_ b: JSONObject) -> String {
        let d = b.object("details") ?? JSONObject()
        if let n = PersonalSync.name(d) { return n }
        switch b.string("type") {
        case "strength":
            return ["full_body": "Full body", "upper": "Upper body", "lower": "Lower body", "push": "Push", "pull": "Pull",
                    "legs": "Legs", "metcon": "Metcon"][d.string("workoutTag") ?? ""] ?? "Strength"
        case "run":
            if d.bool("walkRun") == true { return "Walk-run" }
            return ["easy": "Easy run", "tempo": "Tempo run", "long": "Long run", "interval": "Intervals", "sprint": "Sprints",
                    "race": "Race", "fartlek": "Fartlek", "hills": "Hills"][d.string("runType") ?? ""] ?? "Run"
        case "mobility": return "Mobility"
        case "sport": return (d.string("sportLabel") ?? d.string("label") ?? "Sport")
        default: return b.string("type")?.capitalized ?? "Session"
        }
    }
}

// MARK: - Goals

/* Goals (the goal board in planGoalsSheet): up to three, the main one first; each a lane with
   its role, type and target. Save writes goals:<today> in the old app's record shape. */
public enum Goals {
    public static let types: [(key: String, label: String)] = [("strength", "Strength"), ("hypertrophy", "Hypertrophy / muscle gain"),
                                                               ("running", "Running performance"), ("hyrox", "Hyrox"),
                                                               // No target: a mix of lifting, cardio and mobility, the planner's general_fitness.
                                                               ("general_fitness", "Just stay fit")]
    public static func short(_ t: String) -> String {
        ["strength": "Strength", "hypertrophy": "Muscle", "running": "Running", "hyrox": "Hyrox", "general_fitness": "Stay fit"][t] ?? (types.first { $0.key == t }?.label ?? t)
    }
    /// goalLaneText: "Back squat 120 kg", "10 km in 60:00".
    public static func laneText(_ g: Plan.V) -> String {
        if g["type"] == "running" {
            let km = g["targetDistance"].num.map { JS.str($0) + " km" } ?? ""
            let t = g["targetTime"].num.flatMap { $0 > 0 ? timeText($0) : nil } ?? ""
            return [km, t].filter { !$0.isEmpty }.joined(separator: " in ")
        }
        return [Words.sentence(g["targetExercise"].str ?? ""), g["targetWeight"].num.flatMap { $0 != 0 ? JS.str($0) + " kg" : nil } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
    /// parseRaceTime: "h:mm:ss", "m:ss" or minutes, to minutes (to the thousandth); nil if not a time.
    public static func minutes(_ v: String) -> Double? {
        let t = v.trimmingCharacters(in: .whitespaces)
        let p = t.split(whereSeparator: { $0 == ":" || $0 == "." }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !p.isEmpty, p.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }) else { return nil }
        let n = p.compactMap { Double($0) }
        let m = n.count >= 3 ? n[0] * 60 + n[1] + n[2] / 60 : n.count == 2 ? n[0] + n[1] / 60 : n[0]
        return m > 0 ? JS.round(m * 1000) / 1000 : nil
    }
    /// What was typed for a race time, read with the distance: "1:45:30", "25:20", "1:45" (an hour
    /// and three quarters for a half, not under two minutes), "1h45", "50". nil when it is not a
    /// time, or not one anybody runs `km` in (2.5 to 15 minutes a kilometre).
    public static func raceTime(_ v: String, km: Double?) -> Double? {
        var t = v.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: " ", with: "")
        var hours = false
        if let h = t.firstIndex(of: "h") {
            hours = true
            let after = t[t.index(after: h)...].trimmingCharacters(in: CharacterSet(charactersIn: "m:"))
            t = t[..<h] + ":" + (after.isEmpty ? "00" : after)
        }
        for u in ["minutes", "mins", "min", "m"] where t.hasSuffix(u) { t.removeLast(u.count); break }
        let p = t.split(whereSeparator: { $0 == ":" || $0 == "." }).map(String.init)
        guard !p.isEmpty, p.count <= 3, p.allSatisfy({ !$0.isEmpty && $0.count <= 3 && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let n = p.compactMap(Double.init)
        guard n.dropFirst().allSatisfy({ $0 < 60 }), p.dropFirst().allSatisfy({ $0.count == 2 }) || t.contains(".") && p.count == 2 && p[1].count == 1 else { return nil }
        func sane(_ m: Double) -> Bool { m > 0 && (km.map { $0 > 0 ? (2.5...15).contains(m / $0) : true } ?? (m <= 1440)) }
        var ways: [Double]
        switch n.count {
        case 3: ways = [n[0] * 60 + n[1] + n[2] / 60]
        case 2 where p[1].count == 1: ways = [n[0] + n[1] / 10]     // "4.5"
        case 2: ways = hours ? [n[0] * 60 + n[1]] : [n[0] + n[1] / 60, n[0] * 60 + n[1]]
        default: ways = [n[0]]
        }
        if km == nil && ways.count > 1 { ways = [ways[0]] }
        return ways.first(where: sane).map { JS.round($0 * 1000) / 1000 }
    }
    /// goalTimeText: minutes as m:ss or h:mm:ss.
    public static func timeText(_ min: Double) -> String {
        let s = Whole.int(JS.round(min * 60)), h = s / 3600, m = (s % 3600) / 60, ss = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, ss) : String(format: "%d:%02d", m, ss)
    }

    /// GOAL_ROLES and GOAL_ROLE_LABEL: the main one, also training it, or just keeping it.
    public static let roles: [(key: String, label: String, ask: String)] = [
        ("main", "Main", "Build the week round it"),
        ("also", "Also", "Also training it"),
        ("maintenance", "Keeping", "Just keep it going")]
    /// What the goal form offers (2026-12-21): the main thing, or just keeping it. A goal that is
    /// neither (one that was main until another took its place) reads "Also" on the board.
    public static var formRoles: [(key: String, label: String, ask: String)] { roles.filter { $0.key != "also" } }
    /// The Type select's choices: the old app's three, and Just stay fit.
    public static var formTypes: [(key: String, label: String)] { types.filter { $0.key != "hyrox" } }
    /// Step one of changing a goal: what you want, in plain words, and what the app then asks.
    public static var wants: [(key: String, title: String, line: String)] {
        [("strength", "Get stronger", "Pick a lift and a number to reach."),
         ("hypertrophy", "Build muscle", "No number needed."),
         ("running", "Run faster or further", "A distance, a time, or a race day."),
         ("general_fitness", "Just stay fit", "A mix of lifting, cardio and mobility.")]
    }
    /// The lifts a strength goal can name: the four the app follows, and the one named already.
    public static func lifts(_ now: String) -> [String] {
        let four = ["Back Squat", "Bench Press", "Deadlift", "Overhead Press"]
        return now.isEmpty || four.contains(now) ? four : [now] + four
    }
    /// GOAL_TYPE_FIELDS: what the form shows for each type (a race has a day).
    public static func fields(_ type: String) -> [String] {
        ["strength": ["lift", "power"], "hypertrophy": [], "running": ["distance", "time", "date"]][type] ?? []
    }

    public struct Goal: Equatable, Identifiable {
        public var id = UUID()
        public var type: String
        public var role: String
        public var targetExercise = ""
        public var targetWeight: Double? = nil
        public var targetDistance: Double? = nil
        public var targetTime: Double? = nil
        public var targetDate: String? = nil
        /// Train it explosively (a strength goal only).
        public var power = false
        /// Another kind of goal: the old kind's target would be kept unseen, so it goes.
        public mutating func changeType(_ t: String) {
            type = t
            targetExercise = ""; targetWeight = nil; targetDistance = nil; targetTime = nil; targetDate = nil; power = false
            for k in ["timeline", "timelineUnit", "autoBenchmarked", "detail"] { rest[k] = nil }
        }
        /// Fields the form does not show, kept as they were.
        public var rest = JSONObject()
        public init(type: String, role: String) { self.type = type; self.role = role }
        public var roleLabel: String { Goals.roles.first { $0.key == role }?.label ?? "Also" }
        public var lane: String { Goals.laneText(PlanBridge.value(json)) }
        public var json: JSONValue {
            var o = rest
            o.setString("type", type); o.setString("role", role)
            o["detail"] = o["detail"] ?? .string("")
            o["targetExercise"] = .string(targetExercise)
            o["targetWeight"] = targetWeight.map { .number($0) } ?? .null
            o["targetDistance"] = targetDistance.map { .number($0) } ?? .null
            o["targetTime"] = targetTime.map { .number($0) } ?? .null
            o["targetDate"] = targetDate.map { .string($0) } ?? .null
            // isMaintenance is written from the role (goalDraftList); power only on a strength goal.
            o["isMaintenance"] = .bool(role == "maintenance")
            o["power"] = .bool(type == "strength" && power)
            return .object(o)
        }
    }

    /// The board as the sheet opens it: the current goals, the main one first, or one Strength
    /// goal to start from.
    public static func board(day: AppDay, records: RecordBag) -> [Goal] {
        let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= day.today }.sorted()
        let list = dates.last.flatMap { records.object("goals:\($0)")?.objects("list") } ?? []
        var out = list.enumerated().map { i, o -> Goal in
            // goalRoleOf: a saved role, else maintenance if flagged, else main for the first.
            let saved = o.string("role").flatMap { r in roles.contains { $0.key == r } ? r : nil }
            var g = Goal(type: o.string("type") ?? "strength", role: saved ?? ((o.bool("isMaintenance") ?? false) ? "maintenance" : (i == 0 ? "main" : "also")))
            g.power = o.bool("power") ?? false
            g.targetExercise = o.string("targetExercise") ?? ""
            g.targetWeight = o.number("targetWeight"); g.targetDistance = o.number("targetDistance")
            g.targetTime = o.number("targetTime"); g.targetDate = o.string("targetDate")
            g.rest = o
            return g
        }
        if out.isEmpty { out = [Goal(type: "strength", role: "main")] }
        return sorted(normalised(out))
    }

    /// goalDraftSorted: main, also, keeping; same-role goals in the order they were added.
    public static func sorted(_ goals: [Goal]) -> [Goal] {
        let rank = ["main": 0, "also": 1, "maintenance": 2]
        return goals.enumerated().sorted { a, b in
            let d = (rank[a.element.role] ?? 1) - (rank[b.element.role] ?? 1)
            return d != 0 ? d < 0 : a.offset < b.offset
        }.map(\.element)
    }
    /// normaliseGoalRoles: a main whenever there is anything that can be one.
    public static func normalised(_ goals: [Goal]) -> [Goal] {
        var l = goals
        if l.contains(where: { $0.role == "main" }) { return l }
        if let i = l.firstIndex(where: { $0.role != "maintenance" }) { l[i].role = "main" }
        return l
    }
    /// setGoalRole: picking main demotes the one that was main.
    public static func setRole(_ goals: [Goal], _ id: UUID, _ role: String) -> [Goal] {
        var l = goals.map { g -> Goal in var g = g; if role == "main", g.id != id, g.role == "main" { g.role = "also" }; return g }
        if let i = l.firstIndex(where: { $0.id == id }) { l[i].role = role }
        return normalised(l)
    }
    /// addGoalRow: a Strength goal, "also" unless it is the first.
    public static func adding(_ goals: [Goal]) -> [Goal] {
        guard goals.count < 3 else { return goals }
        return normalised(goals + [Goal(type: "strength", role: goals.isEmpty ? "main" : "also")])
    }
    /// The same goals, whatever their ids on screen.
    public static func same(_ a: [Goal], _ b: [Goal]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { x, y in var z = y; z.id = x.id; return x == z }
    }
    /// The Remove button: never the last goal.
    public static func removing(_ goals: [Goal], _ id: UUID) -> [Goal] {
        guard goals.count > 1 else { return goals }
        return normalised(goals.filter { $0.id != id })
    }

    /// goals:<today> after Save: the list, and the skill goals of the record standing today.
    public static func record(_ goals: [Goal], day: AppDay, records: RecordBag) -> (key: String, value: JSONValue) {
        let key = "goals:\(day.today)"
        let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= day.today }.sorted()
        var o = records.object(key) ?? JSONObject()
        o.setString("date", day.today)
        o["list"] = .array(sorted(normalised(goals)).prefix(3).map(\.json))
        if o["skillGoals"] == nil { o["skillGoals"] = dates.last.flatMap { records.object("goals:\($0)")?["skillGoals"] } ?? .array([]) }
        return (key, .object(o))
    }
}

// MARK: - Body

/* Body (panel-injuries in its Studio menu): Strength and Mobility with the top skill's level and
   a bar, Daily practice, Injuries. */
public enum Body {
    public struct Skill: Equatable { public var label: String, category: String; public var now: Int, of: Int }
    public struct Big: Equatable { public var title: String, level: String; public var fill: Double? }

    /// The skill goals standing today, with their level (progressSummary's skills).
    public static func skills(_ p: Plan.Planner, content: EngineContent, date: String) -> [Skill] {
        let sgs = p.goalsRecord(date)?["skillGoals"].arr ?? []
        return sgs.compactMap { sg in
            let cat = sg["category"] == "exercise" ? "exercise" : "mobility"
            let tree = content.planLibraries["PROGRESSION_TREES"][cat][sg["skill"].text]
            guard tree.truthy else { return nil }
            return Skill(label: tree["label"].text, category: sg["category"].text, now: Whole.int(sg["levelIndex"].n0, 0...1000) + 1, of: tree["levels"].count)
        }
    }

    public static func page(day: AppDay, records: RecordBag, content: EngineContent) -> [Big] {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let sk = skills(p, content: content, date: day.today)
        func big(_ t: String, _ list: [Skill]) -> Big {
            guard let top = list.max(by: { Double($0.now) / Double($0.of) < Double($1.now) / Double($1.of) }) else { return Big(title: t, level: "None set", fill: nil) }
            return Big(title: t, level: "L\(top.now)/\(top.of)", fill: Double(top.now) / Double(top.of))
        }
        return [big("Strength", sk.filter { $0.category == "exercise" }), big("Mobility", sk.filter { $0.category != "exercise" })]
    }
}
