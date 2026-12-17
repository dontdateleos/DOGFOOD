import Foundation
import Engine
import StoreCore

/* Build › Body › Strength and Mobility (index.html renderSkillBoard, openSkillSheet,
   renderSkillPicker, skillProgressHtml, advanceSkillLevel). Every ladder as a lane, easiest to
   hardest; a lane opens its sheet with the whole ladder, the line under it, and the progress box
   whose "Advance to …" moves the saved level up one and celebrates it once. */
public struct SkillBoard {
    public struct Lane: Equatable {
        public var key: String, label: String, tier: String
        public var rungs: Int, done: Int, active: Bool, here: Bool
        /// The lane's spoken line, as the web's aria-label.
        public var spoken: String
    }
    public struct Rung: Equatable {
        /// "" for a gate (an entry condition, not a level).
        public var num: String, text: String, target: String?
        public var done: Bool, gate: Bool
    }
    public struct Progress: Equatable {
        /// "L3/5", or "not started".
        public var shown: String, fill: Double
        public var levelText: String, note: String
        /// The thin bar (time under stretch, or days on target) and its floor tick, both 0…100.
        public var subBar: Double?, subFloor: Double?, subNote: String?
        /// The rung "Advance to …" moves to, when the app says you are ready.
        public var advance: String?
    }
    public struct Sheet: Equatable {
        public var key: String, title: String, tier: String
        public var active: Bool, activeLabel: String
        public var rungs: [Rung]
        public var note: String, aside: String?
        public var deloadNote: String?
        public var progress: Progress?
    }

    public static let tiers = [1: "Easy", 2: "Medium", 3: "Hard", 4: "Elite"]
    public static let activeCap = 2
    public static let legend = [
        "exercise": "Pull-up, push-up, pistol, dip and handstand come from coaching consensus. Muscle-up is our own extension, marked with an asterisk.",
        "mobility": "Pike, bridge and the splits are verified against real studies. Pancake, deep squat and overhead squat are our own extensions, marked with an asterisk.",
    ]
    public static let deloadText = "Deload week for lifting \u{2014} mobility carries on as normal. ROM work isn\u{2019}t what accumulates the fatigue a deload exists to clear, and the freed-up time is well spent here."

    public let category: String
    public let lanes: [Lane]
    /// The section head when shut: "Deep Squat L3/5", or "none set".
    public let summary: String
    let day: AppDay, records: RecordBag, content: EngineContent
    let trees: Plan.V, saved: [String: WeekReview.SkillGoal], order: [String]

    public init(category: String, day: AppDay, records: RecordBag, content: EngineContent) {
        self.category = category; self.day = day; self.records = records; self.content = content
        let all = content.planLibraries["PROGRESSION_TREES"]
        trees = all[category]
        let keys = trees.keys
        var sv: [String: WeekReview.SkillGoal] = [:], seq: [String] = []
        for sg in Self.goals(records, today: day.today) where sg.category == category && keys.contains(sg.skill) {
            sv[sg.skill] = sg
            if !sg.isMaintenance { seq.append(sg.skill) }
        }
        saved = sv
        let byTier = keys.enumerated().sorted { a, b in
            let ta = Self.tier(all[category][a.element]), tb = Self.tier(all[category][b.element])
            return ta != tb ? ta < tb : a.offset < b.offset
        }.map(\.element)
        // The wheel's order: actives first in the order ticked, then the rest by tier.
        order = seq + byTier.filter { !seq.contains($0) }
        let here = order.first
        lanes = byTier.map { k in
            let t = all[category][k], gate = Self.gate(t)
            let rungs = max(0, t["levels"].count - gate)
            let sg = sv[k]
            let done = sg.map { max(0, min(rungs, $0.levelIndex + 1 - gate)) } ?? 0
            let rung = sg.flatMap { s in s.levelIndex < t["levels"].count ? t["levels"].arr[s.levelIndex].text : nil } ?? ""
            let tierWord = Self.tiers[Self.tier(t)] ?? ""
            let active = sg.map { !$0.isMaintenance } ?? false
            let spoken = "\(t["label"].text), \(active ? "training, " : "")\(tierWord.isEmpty ? "" : tierWord.lowercased() + ", ")\(done) of \(rungs)\(rung.isEmpty ? ", not started" : " \u{2014} " + rung)"
            return Lane(key: k, label: t["label"].text, tier: tierWord, rungs: rungs, done: done, active: active, here: k == here, spoken: spoken)
        }
        let parts = seq.map { k -> String in
            let t = all[category][k], lvl = sv[k]!.levelIndex + 1 - Self.gate(t)
            return t["label"].text + (lvl >= 1 ? " L\(lvl)/\(t["levels"].count - Self.gate(t))" : "")
        }
        summary = parts.isEmpty ? "none set" : parts.joined(separator: " \u{00B7} ")
    }

    static func tier(_ t: Plan.V) -> Int { t["tier"].isNullish ? 9 : Int(t["tier"].number) }
    static func gate(_ t: Plan.V) -> Int { t["prereq"]["levels"].isNullish ? 0 : Int(t["prereq"]["levels"].number) }

    /// getCurrentGoals(today)'s skillGoals: the latest goals record on or before today.
    static func goals(_ records: RecordBag, today: String) -> [WeekReview.SkillGoal] {
        guard let key = currentGoalsKey(records, today: today), let arr = records.object(key)?["skillGoals"]?.array else { return [] }
        return arr.compactMap { RecordBag.decode($0, as: WeekReview.SkillGoal.self) }
    }
    static func currentGoalsKey(_ records: RecordBag, today: String) -> String? {
        records.keys(prefix: "goals:").filter { String($0.dropFirst(6)) <= today }.sorted().last
    }

    /// The ladders as the advice reads them (label, levels, targets, gate, what the gate needs).
    func skillTrees(_ cat: String) -> [(key: String, tree: WeekReview.SkillTree)] {
        let all = content.planLibraries["PROGRESSION_TREES"], t = all[cat]
        return t.keys.map { k in
            let v = t[k]
            let needs = v["prereq"]["needs"].arr.map { n -> String in
                let t2 = all["exercise"][n["skill"].text]
                return t2.isNullish ? n["skill"].text : "\(t2["label"].text) to \(t2["levels"].arr[Int(n["minLevel"].number)].text)"
            }
            return (k, WeekReview.SkillTree(label: v["label"].text, levels: v["levels"].strs, targets: v["levelDetails"].arr.map { $0["holdOrRepTarget"].str },
                                            gateLevels: Self.gate(v), prereqNeeds: needs))
        }
    }

    /// The sheet for one lane.
    public func sheet(_ key: String) -> Sheet? {
        let t = trees[key]
        guard !t.isNullish else { return nil }
        let all = content.planLibraries["PROGRESSION_TREES"]
        let sg = saved[key], gate = Self.gate(t)
        let active = sg.map { !$0.isMaintenance } ?? false
        let label = t["label"].text
        let needs = t["prereq"]["needs"].arr
        let wants = needs.map { n -> String in let t2 = all[category][n["skill"].text]; return t2.isNullish ? n["skill"].text : t2["label"].text }.joined(separator: ", ")
        let met = !needs.isEmpty && needs.allSatisfy { n in saved[n["skill"].text].map { Double($0.levelIndex) >= n["minLevel"].number } ?? false }
        let levels = t["levels"].strs, details = t["levelDetails"].arr
        let rungs = levels.enumerated().map { i, name -> Rung in
            let target = i < details.count ? details[i]["holdOrRepTarget"].str.flatMap { $0.isEmpty ? nil : $0 } : nil
            if i < gate {
                let state = !wants.isEmpty ? (met ? "ticked on " + wants : "tick " + wants) : target
                let first = name.replacingOccurrences(of: "\\s*\\(prerequisite\\)$", with: "", options: .regularExpression)
                return Rung(num: "", text: "First: " + first, target: state, done: !wants.isEmpty && met, gate: true)
            }
            return Rung(num: String(i + 1 - gate), text: name, target: target, done: sg.map { i <= $0.levelIndex } ?? false, gate: false)
        }
        let activeCount = saved.values.filter { !$0.isMaintenance }.count
        let note = "Tick the hardest level you can do \u{00B7} \(activeCount) of \(Self.activeCap) skills active"
        let aside = [sameMovement(), assessment(key)].compactMap { $0 }.joined(separator: " \u{00B7} ")
        var deload: String? = nil
        var progress: Progress? = nil
        if let sg {
            let p = PlanBridge.planner(records, content: content, today: day.today)
            if category == "mobility" && p.position(day.today).isDeload { deload = Self.deloadText }
            progress = self.progress(sg, t)
        }
        return Sheet(key: key, title: label, tier: Self.tiers[Self.tier(t)] ?? "", active: active,
                     activeLabel: active ? "Working on \(label)" : "Work on \(label)", rungs: rungs,
                     note: note, aside: aside.isEmpty ? nil : aside, deloadNote: deload, progress: progress)
    }

    /// assessmentNote: the assessment's scores for the domains that measure this skill.
    func assessment(_ skill: String) -> String? {
        guard category == "mobility" else { return nil }
        let C = content.planConstants
        let areas = C["MOBILITY_SKILL_TARGET_AREAS"][skill]
        guard areas.isArr else { return nil }
        let domains = C["MOBILITY_DOMAINS"].strs.filter { areas.strs.contains(C["MOBILITY_DOMAIN_TO_AREA"][$0].text) }
        guard !domains.isEmpty else { return nil }
        var scores: JSONObject = JSONObject()
        if let a = records.object("settings:mobilityAssessment"), a.number("scaleVersion") == Warmup.mobilityScaleVersion, let sc = a.object("scores") { scores = sc }
        let rated = domains.filter { scores.number($0) != nil }
        if rated.isEmpty { return "not assessed yet" }
        let parts = rated.map { "\($0) \(JS.str(scores.number($0)!))/5" }.joined(separator: ", ")
        let topped = rated.allSatisfy { scores.number($0)! >= 5 }
        return "your assessment: \(parts)\(topped ? " \u{2014} already at the top of what the test measures" : "")"
    }

    /// sameMovementNote: two active strength skills of one movement pattern.
    func sameMovement() -> String? {
        guard category == "exercise" else { return nil }
        let actives = trees.keys.filter { saved[$0].map { !$0.isMaintenance } ?? false }
        guard actives.count >= 2 else { return nil }
        let moves = actives.compactMap { trees[$0]["movement"].str }
        guard moves.count >= 2, Set(moves).count == 1 else { return nil }
        return "both are \(moves[0]) work, so they land on the same days \u{2014} the second trains tired tissue"
    }

    /// renderMobilityProgression / renderExerciseProgression, through skillProgressHtml.
    func progress(_ sg: WeekReview.SkillGoal, _ t: Plan.V) -> Progress? {
        let sessions = records.keys(prefix: "training:").compactMap { records.decode($0, as: WeekReview.SkillSession.self) }
        let C = content.planConstants
        let levels = t["levels"].strs
        if category == "mobility" {
            guard let adv = WeekReview.mobilityAdvance(sg, trees: skillTrees("mobility"), sessions: sessions, today: day.today) else { return nil }
            let target = C["MOBILITY_WEEKLY_TARGET_SECONDS"].isNullish ? 600 : C["MOBILITY_WEEKLY_TARGET_SECONDS"].number
            let floor = C["MOBILITY_WEEKLY_FLOOR_SECONDS"].isNullish ? 300 : C["MOBILITY_WEEKLY_FLOOR_SECONDS"].number
            var subBar: Double? = nil, subNote: String? = nil
            if let secs = adv.weeklySeconds, secs > 0 {
                let wk = Int((secs / 60).rounded(.down)), tgt = JS.str(JS.round(target / 60)), fl = JS.str(JS.round(floor / 60))
                subBar = secs / target * 100
                let whereNow = secs >= target ? "at the point gains stop improving"
                    : secs >= floor ? "in the productive band \u{2014} \(fl)\u{2013}\(tgt) min is where range actually moves"
                    : "under the \(fl) min a week it takes to move range at all"
                let atDose = adv.weeksAtDose ?? 0
                subNote = "\(wk) min/week under stretch, \(whereNow).\(atDose > 0 ? " \(atDose) week\(atDose == 1 ? "" : "s") at the full dose." : "")"
            }
            return box(sg.levelIndex, levels.count, levels[min(sg.levelIndex, levels.count - 1)], adv, subBar: subBar, subFloor: floor / target * 100, subNote: subNote)
        }
        guard let adv = WeekReview.exerciseAdvance(sg, trees: skillTrees("exercise"), sessions: sessions) else { return nil }
        let gate = Self.gate(t)
        let need = Double(WeekReview.exerciseSkillSessionsToAdvance)
        let sub = adv.action != "top" ? adv.atLevel.flatMap { $0 > 0 ? Double($0) / need * 100 : nil } : nil
        return box(sg.levelIndex - gate, levels.count - gate, levels[min(sg.levelIndex, levels.count - 1)], adv, subBar: sub, subFloor: nil, subNote: nil)
    }

    func box(_ li: Int, _ count: Int, _ text: String, _ adv: WeekReview.SkillAdvice, subBar: Double?, subFloor: Double?, subNote: String?) -> Progress {
        let shown = li + 1
        return Progress(shown: shown < 1 ? "not started" : "L\(shown)/\(count)", fill: max(0, JS.round(Double(shown) / Double(count) * 100)) / 100,
                        levelText: text, note: adv.note, subBar: subBar.map { min(100, $0) }, subFloor: subBar == nil ? nil : subFloor,
                        subNote: subNote, advance: adv.action == "advance" ? adv.nextLevel : nil)
    }

    /// advanceSkillLevel: the goals record standing today, edited in place (a new dated record
    /// could sit behind an earlier one), with the level up one and when. Nil when there is none.
    public static func advance(skill: String, category: String, day: AppDay, records: RecordBag)
        -> (write: (key: String, value: JSONValue?), celebrate: String)? {
        guard let key = currentGoalsKey(records, today: day.today), var o = records.object(key),
              var arr = o["skillGoals"]?.array else { return nil }
        guard let i = arr.firstIndex(where: { $0["category"]?.string == category && $0["skill"]?.string == skill }),
              var sg = arr[i].object else { return nil }
        let next = Int(sg.number("levelIndex") ?? 0) + 1
        sg["levelIndex"] = .number(next)
        sg["advancedOn"] = .string(day.today)
        arr[i] = .object(sg)
        o["skillGoals"] = .array(arr)
        return ((key, .object(o)), "skill:\(category):\(skill):\(next)")
    }
}
