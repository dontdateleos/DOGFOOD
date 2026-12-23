import Foundation
import Engine
import StoreCore

/* Build › Body guide (the old app's s3guide): every muscle group with its exercises and
   sub-groups and which sub-group the plan is on this week, the weeks per rotation, and a page
   per muscle with what the research says (EXREF): the exercises for this block's goal first,
   the other goals folded, then range of motion, mobility and warm-up, and the sources. */
public struct BodyGuide {
    public struct AreaRow: Equatable { public var area: String, name: String, sub: String }
    public struct Exercise: Equatable {
        public var name: String, meta: String, rx: String, grade: String, note: String, libId: String?
    }
    public struct GoalGroup: Equatable { public var goal: String, title: String, current: Bool, exercises: [Exercise] }
    public struct AreaPage: Equatable {
        public var title: String, subtitle: String, subs: [String], turn: String?
        public var groups: [GoalGroup]
        public var notes: [(title: String, lines: [String])]
        public var drills: [(name: String, text: String)]
        public var general: String?
        public var sources: [String]
        public static func == (a: AreaPage, b: AreaPage) -> Bool { a.title == b.title && a.groups == b.groups }
    }

    static let order = MusclesScreen.order
    static let goals = ["strength", "hypertrophy", "power", "endurance", "joint_support"]
    let C: Plan.V
    let lib: Plan.V
    let today: String
    public let rotationWeeks: Int
    let blockType: String?
    public let pinned: Set<String>

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        C = content.planConstants
        lib = content.planLibraries["EXERCISE_LIBRARY"]
        today = day.today
        let w = records["settings:rotationWeeks"]?.lenientNumber.map { $0.rounded(.towardZero) } ?? 3
        rotationWeeks = (w >= 1 && w <= 4) ? Int(w) : 3
        let p = PlanBridge.planner(records, content: content, today: day.today)
        blockType = p.blockType(day.today)
        pinned = Set(records["settings:pinnedExercises"]?.array?.compactMap(\.lenientString) ?? [])
    }

    func name(_ a: String) -> String { C["BODY_AREAS"][a].str ?? a }
    /// subGroupsOfArea: the sub-groups the library gives the area's exercises, sorted.
    public func subGroups(_ area: String) -> [String] {
        Array(Set(lib.entries.filter { $0.1["area"].str == area }.flatMap { $0.1["subGroups"].strs })).sorted()
    }
    /// turnFor: the sub-group the plan is on this week.
    public func turn(_ area: String) -> String? {
        let subs = subGroups(area)
        guard subs.count >= 2, let n = Day.number(Day.weekStart(today)) else { return nil }
        let idx = Whole.int((Double(n) / 7).rounded(.down))
        return subs[Whole.int((Double(idx) / Double(max(1, rotationWeeks))).rounded(.down)) % subs.count]
    }
    func rows(_ area: String) -> [(ref: Plan.V, t: Plan.V)] {
        C["EXREF"]["ex"].arr.flatMap { ref in ref["t"].arr.filter { $0[1].str == area }.map { (ref, $0) } }
    }

    public var areas: [AreaRow] {
        Self.order.filter { !C["BODY_AREAS"][$0].isNullish }.compactMap { a in
            let r = rows(a), subs = subGroups(a), t = turn(a)
            if r.isEmpty && subs.isEmpty { return nil }
            let n = Set(r.map { $0.ref["id"].text }).count
            return AreaRow(area: a, name: name(a), sub: "\(n) exercise\(n == 1 ? "" : "s")" + (subs.count >= 2 ? " \u{00B7} \(subs.count) sub-groups" : "") + (t.map { " \u{00B7} now: \($0)" } ?? ""))
        }
    }

    var blockGoal: String {
        guard let bt = blockType else { return "hypertrophy" }
        let b = C["BLOCK_TYPES"][bt]
        if b.isNullish { return "hypertrophy" }
        return b["powerLead"].truthy ? "power" : (b["liftFocus"].str == "strength" ? "strength" : "hypertrophy")
    }
    static func rng(_ a: Plan.V, _ u: String) -> String {
        let v = a.arr
        guard v.count == 2 else { return "" }
        return (v[0] == v[1] ? v[0].text : "\(v[0].text)\u{2013}\(v[1].text)") + u
    }

    public func page(_ a: String) -> AreaPage {
        let r = rows(a), subs = subGroups(a), t = turn(a)
        let bg = blockGoal
        var groups: [GoalGroup] = []
        for goal in [bg] + Self.goals.filter({ $0 != bg }) {
            var seen: [String: Int] = [:]
            var gr: [(ref: Plan.V, t: Plan.V, subs: [String])] = []
            for row in r where row.t[3].str == goal {
                let lid = libId(row.ref)
                let k = lid ?? row.ref["n"].text.lowercased().replacingOccurrences(of: #"^(flat|standard|barbell|dumbbell)\s+"#, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                let sub = row.t[2].str
                if let i = seen[k] {
                    if let sub, !gr[i].subs.contains(sub) { gr[i].subs.append(sub) }
                    if !gr[i].t[5].truthy && row.t[5].truthy { gr[i].t = row.t }
                } else { seen[k] = gr.count; gr.append((row.ref, row.t, sub.map { [$0] } ?? [])) }
            }
            if gr.isEmpty { continue }
            let cur = goal == bg
            let rank = C["REF_GRADE_RANK"]
            let sorted = gr.enumerated().sorted { x, y in
                let a = rank[x.element.t[4].text].number, b = rank[y.element.t[4].text].number
                return a != b ? a > b : x.offset < y.offset
            }.map(\.element)
            let ex: [Exercise] = sorted.map { e in
                let d = ["b": "Beginner", "i": "Intermediate", "a": "Advanced"][e.ref["d"].text] ?? ""
                let eq = e.ref["eq"].strs.joined(separator: ", ").replacingOccurrences(of: "_", with: " ")
                let reps = cur && goal == "hypertrophy" ? "8\u{2013}12 reps" : Self.rng(e.t[6], " reps")
                let rx = [Self.rng(e.t[5], " sets a week"), reps, e.t[7].truthy ? Self.rng(e.t[7], " reps left") : "", Self.rng(e.t[8], " s rest")].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
                let home = e.ref["home"].str.flatMap { $0.range(of: "^same", options: [.regularExpression, .caseInsensitive]) == nil ? $0 : nil }
                let note = (e.t[9].str ?? "") + (home.map { " At home: \($0)." } ?? "")
                return Exercise(name: e.ref["n"].text, meta: "\(d) \u{00B7} \(eq)" + (e.subs.isEmpty ? "" : " \u{00B7} " + e.subs.joined(separator: ", ")),
                                rx: rx, grade: grade(e.ref, goal, e.t[4].text), note: note.trimmingCharacters(in: .whitespaces), libId: libId(e.ref))
            }
            groups.append(GoalGroup(goal: goal, title: (cur ? "This block \u{00B7} " : "") + C["REF_GOAL_NAME"][goal].text, current: cur, exercises: ex))
        }
        let E = C["EXREF"]
        let gs = E["tax"].entries.filter { $0.1[0].str == a }.map(\.0)
        let notesG = gs.filter { !E["notes"][$0].isNullish }
        let notes = notesG.map { g -> (String, [String]) in
            let n = E["notes"][g]
            return (g.capitalized, ["Range of motion: " + n["rom"].text, "Mobility: " + n["mob"].text, "Warm-up: " + n["wu"].text, "What the evidence cannot say: " + n["lim"].text])
        }
        let drills = E["drills"].arr.filter { gs.contains($0["g"].text) }.map { ($0["n"].text, $0["t"].text) }
        let gm = E["gm"]
        let general = (notes.isEmpty && drills.isEmpty) ? nil : "Stretching in general: \(gm["static"].text); dynamic: \(gm["dynamic"].text). \(gm["evidence"].text)."
        var srcIdx: [Int] = []
        for row in r { let i = Int(row.t[10].number); if !srcIdx.contains(i) { srcIdx.append(i) } }
        for g in notesG { let i = Int(E["notes"][g]["s"].number); if !srcIdx.contains(i) { srcIdx.append(i) } }
        let sources = srcIdx.compactMap { E["src"][$0].str }
        return AreaPage(title: name(a), subtitle: t.map { "In your plan right now: \($0)" } ?? "", subs: subs, turn: t, groups: groups,
                        notes: notes, drills: drills, general: general, sources: sources)
    }
    static let evidence = ["meta_analysis": "Meta-analysis", "systematic_review": "Review", "rct": "RCT", "coaching_consensus": "Consensus"]
    /// oldBadge + newBadge: the library's evidence type, then the grade for this goal.
    func grade(_ ref: Plan.V, _ goal: String, _ rowGrade: String) -> String {
        var out: [String] = []
        var g = rowGrade
        if let id = libId(ref) {
            let ex = lib[id]
            if let e = ex["evidenceConfidence"].str, !ex["fromReference"].truthy, let l = Self.evidence[e] { out.append(l) }
            let gr = ex["refGrades"]
            if gr.isNullish { g = "" }
            else if !gr[goal].isNullish { g = gr[goal].text }
            else { g = gr.entries.map { $0.1.text }.enumerated().sorted { a, b in
                let x = C["REF_GRADE_RANK"][a.element].number, y = C["REF_GRADE_RANK"][b.element].number
                return x != y ? x > y : a.offset < b.offset }.first?.element ?? "" }
        }
        if !g.isEmpty { out.append(C["REF_GRADE_NAME"][g].text) }
        return out.joined(separator: " \u{00B7} ")
    }
    func libId(_ ref: Plan.V) -> String? {
        if let l = ref["lib"].str, !lib[l].isNullish { return l }
        let id = ref["id"].text
        return lib[id].isNullish ? nil : id
    }

    public struct Hit: Equatable { public var name: String, area: String, areaName: String }
    /// Search exercises: every EXREF exercise whose name has the words, under each muscle it trains.
    public func search(_ q: String) -> [Hit] {
        let words = q.lowercased().split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
        guard !words.isEmpty else { return [] }
        var out: [Hit] = []
        for ref in C["EXREF"]["ex"].arr {
            let n = ref["n"].text
            let hay = n.lowercased().replacingOccurrences(of: "-", with: " ")
            guard words.allSatisfy({ hay.contains($0) }) else { continue }
            var areas: [String] = []
            for t in ref["t"].arr { if let a = t[1].str, !areas.contains(a) { areas.append(a) } }
            for a in areas where !C["BODY_AREAS"][a].isNullish { out.append(Hit(name: n, area: a, areaName: name(a))) }
        }
        return out
    }

    /// settings:rotationWeeks, 1 to 4.
    public static func setRotation(_ n: Int) -> RecordWrite { ("settings:rotationWeeks", .number(max(1, min(4, n)))) }
    /// togglePinnedExercise.
    public func togglePin(_ id: String, records: RecordBag) -> RecordWrite {
        var list = records["settings:pinnedExercises"]?.array?.compactMap(\.lenientString) ?? []
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
        return ("settings:pinnedExercises", .array(list.map { .string($0) }))
    }
}
