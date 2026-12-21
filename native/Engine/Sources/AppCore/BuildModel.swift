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
            let len = s.string("sessionLength").flatMap { $0.isEmpty ? nil : "~\($0) min" }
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
    public var emptyCaption: String {
        (block.map { $0.title + ". " } ?? "") + "Fills in as you log sessions."
    }

    /// blockInfo(date): the block's name and week, named after the plan you are actually on
    /// when most of this week's planned lifts carry another focus.
    static func blockInfo(_ p: Plan.Planner, records: RecordBag, date: String) -> BlockInfo? {
        let pos = p.position(date)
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
    public var weeks: [Week]
    public var focus: String

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let pos = p.position(day.today)
        let type = p.blockType(day.today)
        let T = type.map { p.blockTypeDef($0) } ?? .undef
        let label = T.truthy ? T["label"].text : (type ?? "Block")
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
    public static let splits: [(value: String, label: String)] = [("full_body", "Full body"), ("upper_lower", "Upper / Lower"), ("ppl", "Push / Pull / Legs")]
    /// More options: the checkboxes and their setup fields, in the old app's order.
    public static let options: [(key: String, label: String, def: Bool)] = [
        ("bodyweightAll", "Bodyweight only \u{2014} all training", false),
        ("bodyweightMobility", "Bodyweight only \u{2014} mobility", false),
        ("includeMobility", "Mobility sessions", true),
        ("mobilityMorning", "Mobility in the morning", false),
        ("useSupersets", "Supersets when short on time", false),
        ("useDropSets", "Drop sets when short on time", false),
        ("finishers", "Optional finisher after lift days", true),
        ("runnerLift", "Short lift for runners", true),
        ("growth", "Grow every muscle when there is time", false),
    ]

    public var days: [String]
    public var sessionLength: String
    public var multiSessionOk: Bool
    public var flags: [String: Bool]
    public var split = "auto"
    public var weeks = 1
    public var deload: Bool
    /// "Full Body" for the Recommended option ("Full Body (auto)"); "" says "Auto".
    public var recommended: String
    public var goalsSummary: String
    public var sportSummary: String

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let s = records.object("settings:trainingSetup")
        days = s?.strings("availableDays") ?? []
        sessionLength = s?.string("sessionLength") ?? "60"
        multiSessionOk = s?.bool("multiSessionOk") ?? false
        var f: [String: Bool] = [:]
        for o in Self.options {
            switch o.key {
            case "includeMobility": f[o.key] = true
            case "mobilityMorning": f[o.key] = s?.string("mobilitySlot") == "am"
            default: f[o.key] = s?.bool(o.key) ?? o.def
            }
        }
        flags = f
        let p = PlanBridge.planner(records, content: content, today: day.today)
        recommended = Words.sentence(p.recommendedSplitLabel())
        let named = p.goalList().map { Goals.short($0["type"].text) }.filter { !$0.isEmpty }
        goalsSummary = named.isEmpty ? "none set" : named.joined(separator: " \u{00B7} ")
        sportSummary = p.sportSummary()
        deload = records.object("weekmeta:\(Day.weekStart(day.today))")?.bool("deload") ?? false
    }

    /// "4 days · ~60 min" (renderSettingsSummaries).
    public var summary: String {
        let n = days.count
        return ([n > 0 ? "\(n) day\(n == 1 ? "" : "s")" : "no days set", sessionLength.isEmpty ? nil : "~\(sessionLength) min",
                 flags["bodyweightAll"] == true ? "bodyweight" : nil] as [String?]).compactMap { $0 }.joined(separator: " \u{00B7} ")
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
        o.setBool("multiSessionOk", multiSessionOk)
        for k in ["bodyweightAll", "bodyweightMobility", "useSupersets", "useDropSets", "finishers", "runnerLift", "growth"] { o.setBool(k, flags[k] ?? false) }
        o.setString("mobilitySlot", flags["mobilityMorning"] == true ? "am" : "pm")
        return .object(o)
    }

    /// The setup saved as it is changed, without planning: settings:trainingSetup and this week's
    /// deload box (weekmeta), only what differs from the records. Generate then only replans.
    public func saveWrites(day: AppDay, records: RecordBag) -> [(key: String, value: JSONValue?)] {
        var w: [(key: String, value: JSONValue?)] = []
        let rec = setupRecord(records)
        if records["settings:trainingSetup"] != rec { w.append(("settings:trainingSetup", rec)) }
        let wk = "weekmeta:\(Day.weekStart(day.today))"
        var meta = records.object(wk) ?? JSONObject()
        if (meta.bool("deload") ?? false) != deload { meta.setBool("deload", deload); w.append((wk, .object(meta))) }
        return w
    }

    public struct Generated {
        public var writes: [(key: String, value: JSONValue?)]
        /// The toast ("1 week planned"), or why nothing was placed.
        public var message: String
        public var placed: Int
        public var failed: Bool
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
            let why = e.text == "no-setup" ? "Pick the days you can train first." : e.text == "no-goals" ? "Set a goal first." : "Generate stopped: \(e.text)."
            return Generated(writes: writes, message: why, placed: 0, failed: true)
        }
        let before = Set(records.keys(prefix: "weekplan:")), after = Set(p.stored.keys.filter { $0.hasPrefix("weekplan:") })
        let newWeeks = Set(after.subtracting(before).compactMap { k -> String? in
            let parts = k.split(separator: ":"); return parts.count >= 2 ? Day.weekStart(String(parts[1])) : nil })
        let placed = newWeeks.count
        if placed == 0 {
            let gone = Self.weekdays.enumerated().allSatisfy { i, d in !days.contains(d) || Day.shift(Day.weekStart(day.today), i) < day.today }
            return Generated(writes: writes, message: gone
                ? "Every training day you chose has already gone this week. Generate 4 or 8 weeks to plan ahead, or add a day you can still train."
                : "Generate only fills days that are empty. Clear a day, or clear the week.", placed: 0, failed: true)
        }
        let msg = placed == weeks ? "\(weeks) week\(weeks == 1 ? "" : "s") planned"
            : "\(placed) of \(weeks) week\(weeks == 1 ? "" : "s") planned \u{00B7} the rest were already full"
        return Generated(writes: writes, message: msg, placed: placed, failed: false)
    }
}

/// The week as planned: a line a day, Monday to Sunday (the Week grid's days).
public struct PlannedWeek: Equatable {
    public struct Day: Equatable { public var date: String, name: String, sessions: [String]; public var today: Bool }
    public var days: [Day]
    public init(day: AppDay, records: RecordBag, weekStart: String? = nil) {
        let ws = weekStart ?? Engine.Day.weekStart(day.today)
        days = (0..<7).map { i in
            let d = Engine.Day.shift(ws, i)
            let s = ["am", "pm"].compactMap { records.object("weekplan:\(d):\($0)") }.map { PlannedWeek.title($0) }
            return Day(date: d, name: ProgramSetup.weekdays[i], sessions: s, today: d == day.today)
        }
    }
    /// sessionTitle for a planned block.
    public static func title(_ b: JSONObject) -> String {
        let d = b.object("details") ?? JSONObject()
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
                                                               ("running", "Running performance"), ("hyrox", "Hyrox")]
    public static func short(_ t: String) -> String {
        ["strength": "Strength", "hypertrophy": "Muscle", "running": "Running", "hyrox": "Hyrox"][t] ?? (types.first { $0.key == t }?.label ?? t)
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
    /// goalTimeText: minutes as m:ss or h:mm:ss.
    public static func timeText(_ min: Double) -> String {
        let s = Int(JS.round(min * 60)), h = s / 3600, m = (s % 3600) / 60, ss = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, ss) : String(format: "%d:%02d", m, ss)
    }

    /// GOAL_ROLES and GOAL_ROLE_LABEL: the main one, also training it, or just keeping it.
    public static let roles: [(key: String, label: String, ask: String)] = [
        ("main", "Main", "The main thing \u{2014} build the week round it"),
        ("also", "Also", "Also training it"),
        ("maintenance", "Keeping", "Just keeping it \u{2014} don\u{2019}t let it compete")]
    /// The Type select's choices (the old app's form offers these three).
    public static var formTypes: [(key: String, label: String)] { Array(types.prefix(3)) }
    /// GOAL_TYPE_FIELDS: what the form shows for each type (exercise and weight stay hidden in the
    /// Studio form, kept as they were; a race has a day).
    public static func fields(_ type: String) -> [String] {
        ["strength": ["power"], "hypertrophy": [], "running": ["distance", "time", "date"]][type] ?? []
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
            return Skill(label: tree["label"].text, category: sg["category"].text, now: Int(sg["levelIndex"].n0) + 1, of: tree["levels"].count)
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
