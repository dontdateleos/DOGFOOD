import Foundation
import Engine
import StoreCore

/* Train, under the session card: the rows (the change made to today, Warm-up, Cooldown, Change
   today's plan), the card at the top of the stack, the daily injury check it opens, the day
   options sheet (openDayActions and its Studio wrapper: Trim, Move, Swap, Edit, Skip), the
   Charge line on the bedtime note (chargeAdjustFor) and the floating button with its strip.
   Words as the old app's. */
public enum TrainMore {
    public struct Row: Equatable {
        public var title: String, sub: String, meta: String
        /// A change the app made itself (autoAdjust): its rule, for the row's Undo.
        public var undoRule: String? = nil
        /// Nothing to put back (the easy week is the plan's own).
        public var canUndo = true
    }

    // MARK: rows

    static func nMoves(_ n: Int) -> String { n > 0 ? "\(n) move\(n == 1 ? "" : "s")" : "" }

    /// Warm-up and Cooldown: hidden on an empty day and once today's session of the kind is saved.
    public static func warmupRow(_ t: Today, _ l: LogSheet) -> Row? {
        guard t.block != nil, t.anyLoggedKey == nil, let w = l.warmup, w.total > 0 else { return nil }
        return Row(title: "Warm-up", sub: nMoves(w.total), meta: w.minutes.map { "~\(JS.str(JS.round($0))) min" } ?? "")
    }
    public static func cooldownRow(_ t: Today, _ l: LogSheet) -> Row? {
        guard t.block != nil, t.anyLoggedKey == nil, let c = l.cooldown, c.total > 0 else { return nil }
        let m = Warmup.cooldownMinutes(t.warmupDay(), content: t.content.warmup)
        return Row(title: "Cooldown", sub: nMoves(c.total), meta: m > 0 ? "~\(JS.str(JS.round(m))) min" : "")
    }

    /// The change made to today, said as a row: the deload week first, then a lever accepted from
    /// a card ("−1 set", On 4 lifts; the row undoes it). Gone once the session is saved.
    public static func alertRow(_ t: Today) -> Row? {
        guard t.anyLoggedKey == nil, let b = t.block, ["strength", "run"].contains(b.string("type") ?? "") else { return nil }
        // A change the app made itself comes first, with its own Undo.
        if let n = AutoAdjust.note(t) { return Row(title: n.title, sub: n.sub, meta: "", undoRule: n.rule) }
        if b.string("type") == "strength", PlanBridge.planner(t.records, content: t.content, today: t.day.today).deloadWeek(t.day.today) {
            let test = t.plannedExercises.contains { $0.bool("isTest") == true }
            return Row(title: "~50% volume", sub: test ? "Easy week \u{00B7} go hard on the test only" : "Easy week \u{00B7} stop 4-5 reps short of failure", meta: "", canUndo: false)
        }
        guard let a = t.records.object("todayAdjustment:\(t.day.today)"), let text = leverText(t.records, today: t.day.today) else { return nil }
        if let slot = a.string("slot"), slot != t.slot { return nil }
        return Row(title: text, sub: a.string("said").map(Units(t.records).text) ?? "You accepted this today", meta: "")
    }
    /// The lever accepted from a card today (todayAdjustment), said short: "−1 rep" (a true minus), "+5% weight".
    public static func leverText(_ records: RecordBag, today: String) -> String? {
        guard let a = records.object("todayAdjustment:\(today)"), let lever = a.string("lever"), let d = a.number("delta") else { return nil }
        let sign = d > 0 ? "+" : d < 0 ? "\u{2212}" : ""
        let ds = JS.str(abs(d))
        switch lever {
        case "reps": return "\(sign)\(ds) rep\(abs(d) == 1 ? "" : "s")"
        case "sets": return "\(sign)\(ds) set\(abs(d) == 1 ? "" : "s")"
        case "weight": return "\(sign)\(ds)% weight"
        case "distance": return "\(sign)\(ds)% distance"
        case "pace": return d > 0 ? "~\(ds)% slower pace" : "~\(JS.str(abs(d)))% faster pace"
        default: return nil
        }
    }
    /// revertTodayAdjustment: back to the plan as it was built, each field that still holds what the
    /// change wrote.
    public static func revertAdjustment(today: String, records: RecordBag) -> [RecordWrite] {
        var w = AutoAdjust.Work(bag: records, today: today, nowMs: 0)
        let changes = records.object("todayAdjustment:\(today)")?["changes"]?.array ?? []
        for ch in changes.reversed() {
            guard let key = ch["key"]?.string, let path = ch["path"]?.string, let b = w.bag[key], AutoAdjust.same(AutoAdjust.getPath(b, path), ch["to"]) else { continue }
            w.put(key, AutoAdjust.setPath(b, path.split(separator: ".").map(String.init)[...], ch["absent"] == .bool(true) ? nil : (ch["from"] ?? .null)))
        }
        if !changes.isEmpty { let m = LogSheet.mirror(today, records: w.bag, after: []); w.put(m.key, m.value) }
        w.put("todayAdjustment:\(today)", nil)
        return w.writes
    }

    /// One lever moved on today's block: the fields written, and what the row says about it. Sets as
    /// the app's own rule moves them (more only on the main lifts, never under one), reps on the
    /// range, weight on what each lift starts at today, a run's distance or pace. Nil: nothing moved.
    static func applyLever(_ lever: String, _ delta: Double, _ t: Today, _ w: inout AutoAdjust.Work) -> (changes: [JSONValue], said: String)? {
        guard let b = t.block, let d = b.object("details") else { return nil }
        let u = Units(t.records)
        var edits: [(String, JSONValue?)] = [], said = ""
        if b.string("type") == "strength" {
            let ex = t.plannedExercises
            let anyMain = ex.contains { $0.bool("isMainLift") == true }
            var n = 0
            for (i, e) in ex.enumerated() where e.bool("isSkillWork") != true && e.bool("isTest") != true {
                let at = "details.exercises.\(i)."
                switch lever {
                case "sets":
                    guard let s = e.number("sets") else { continue }
                    if delta > 0 && !(anyMain ? e.bool("isMainLift") == true : i == 0) { continue }
                    let to = max(1, s + delta)
                    if to != s { edits.append((at + "sets", .number(JSONNumber(to)))); n += 1 }
                case "reps":
                    guard let lo = e.number("repLow"), lo > 0 else { continue }
                    let to = max(1, lo + delta), hi = e.number("repHigh")
                    if to != lo { edits.append((at + "repLow", .number(JSONNumber(to)))) }
                    if let hi, hi > 0 { edits.append((at + "repHigh", .number(JSONNumber(max(to, hi + delta))))) }
                    if to != lo || hi.map({ $0 > 0 && max(to, $0 + delta) != $0 }) == true { n += 1 }
                default:
                    let s = t.suggestion(e, focusKey: d.string("plannedFocus"))
                    let lighter: Double? = s.injuryLighter ? s.pg.weight : nil
                    let last: Double? = s.history.first?.weight
                    guard let from = lighter ?? last ?? e.number("coachKg"), from > 0 else { continue }
                    let to: Double = u.lb ? u.liftKg(from * (1 + delta / 100)) : chargeWeight(from, adj: delta / 100)
                    if to > 0, abs(to - from) > 0.01 { edits.append((at + "todayKg", .number(JSONNumber(to)))); n += 1 }
                }
            }
            said = "On \(n) lift\(n == 1 ? "" : "s"), today only"
        } else if b.string("type") == "run", d.bool("walkRun") != true {
            if lever == "distance", let was = d.number("distanceKm"), was > 0 {
                let half = max(1, JS.round(was * (1 + delta / 100) * 2) / 2)
                let km = delta < 0 ? half : max(half, was + 0.5)
                guard delta < 0 ? km < was : km > was else { return nil }
                edits.append(("details.distanceKm", .number(JSONNumber(km))))
                if let n = d.object("reps")?.number("n"), n > 1 { edits.append(("details.reps.n", .number(JSONNumber(max(1, JS.round(n * km / was)))))) }
                said = "\(JS.str(km)) km, was \(JS.str(was)) km"
            } else if lever == "pace" {
                func slow(_ p: Double) -> Double { JS.round(p * (1 + delta / 100) * 60) / 60 }
                if let p = d.number("targetPace"), p > 0 {
                    edits.append(("details.targetPace", .number(JSONNumber(slow(p)))))
                    said = "\(HealthMerge.pace(1, slow(p))), was \(HealthMerge.pace(1, p))"
                }
                if let p = d.object("reps")?.number("onPace"), p > 0 {
                    edits.append(("details.reps.onPace", .number(JSONNumber(slow(p)))))
                    said = "\(HealthMerge.pace(1, slow(p))), was \(HealthMerge.pace(1, p))"
                }
            }
        }
        let ch = w.edit("weekplan:\(t.day.today):\(t.slot)", edits)
        return ch.isEmpty ? nil : (ch, said)
    }
    /// The session an accepted change is made to: the kind shown when it is a lift or a run still to
    /// do, else the day's first one that is.
    static func adjustable(_ t: Today) -> Today? {
        for k in [t.sessionType, "strength", "run"] where ["strength", "run"].contains(k) {
            let x = k == t.sessionType ? t : Today(day: t.day, records: t.records, content: t.content, sessionType: k)
            if x.block != nil, x.anyLoggedKey == nil { return x }
        }
        return nil
    }

    // MARK: the floating button

    /// logFab's word: Edit once a session of the kind is saved today, Resume while one is under way,
    /// Log with nothing of the kind planned, else Start. Always the kind Train shows.
    public static func fabWord(_ t: Today) -> String {
        t.anyLoggedKey != nil ? "Edit" : t.underWay ? "Resume" : t.block == nil ? "Log" : "Start"
    }
    /// Hold to log and As planned: a lift planned of the kind shown, nothing saved or started.
    public static func holdArmed(_ t: Today) -> Bool {
        t.anyLoggedKey == nil && !t.underWay && t.block?.string("type") == "strength"
    }

    // MARK: Charge and the weights (chargeAdjustFor)

    public static let loadCap = 0.05, loadPrior = Readiness.per10Prior
    /// Under a tenth of a percent per ten points, Charge does not move your sessions: leave the weights.
    public static let loadFlat = 0.001
    public struct ChargeAdjust: Equatable { public var charge: Double, adj: Double, flat: Bool, learned: Bool }
    public static func chargeAdjust(_ kind: String, charge: Double?, learned: Readiness.Learned?) -> ChargeAdjust? {
        guard let C = charge else { return nil }
        var per10 = loadPrior, flat = false, isLearned = false
        if let c = learned?.calib[kind] {
            isLearned = true
            if !(c.per10 >= loadFlat) { per10 = 0; flat = true } else { per10 = c.per10 }
        }
        let adj = max(-loadCap, min(loadCap, per10 * (C - 50) / 10))
        return ChargeAdjust(charge: C, adj: adj, flat: flat, learned: isLearned)
    }
    /// chargeWeight: the weight at today's Charge, to the plate step.
    public static func chargeWeight(_ w: Double, adj: Double) -> Double {
        guard w > 0, adj != 0 else { return w }
        let step = w >= 40 ? 2.5 : w >= 10 ? 1 : 0.5
        return JS.round(w * (1 + adj) / step) * step
    }
    /// The bedtime note's last line: what that night buys tomorrow.
    public static func bedtimeNext(kind: String, pred: Double?, learned: Readiness.Learned?) -> String? {
        guard let p = pred, let a = chargeAdjust(kind == "run" ? "run" : "lift", charge: p, learned: learned), !a.flat else { return nil }
        if kind == "run" { return p >= 70 ? "Wake near \(JS.str(p)) and tomorrow\u{2019}s run gets strides." : nil }
        let pct = JS.round(abs(a.adj) * 1000) / 10
        return pct >= 1 ? "Wake near \(JS.str(p)) and tomorrow\u{2019}s weights go \(a.adj > 0 ? "up" : "down") \(JS.str(pct))%." : nil
    }

    // MARK: the card stack

    public struct Card: Equatable {
        public var type: String, title: String, signals: [String]
        /// What Accept keeps with the decision (taxonomy and signalCount for a prescription).
        public var meta: JSONObject = JSONObject()
        /// The card ends with "These limits are yours …" and a Change it link (to the effort setting).
        public var profileLink: Bool = false
        public init(type: String, title: String, signals: [String], meta: JSONObject = JSONObject(), profileLink: Bool = false) {
            self.type = type; self.title = title; self.signals = signals; self.meta = meta; self.profileLink = profileLink
        }
        /// The week and block reviews report rather than advise: one Done button, nothing kept.
        public var isReview: Bool { type == "week_review" || type == "block_review" }
    }

    static let hardRunTypes = ["tempo", "interval", "fartlek", "hills", "sprint", "race"]
    static let lowerBodyAreas = ["hips", "hamstrings", "quads_knees", "calves"]

    /// currentGoalThresholds: the effort setting's cut-offs (GOAL_PROFILES).
    public static func goalThresholds(_ records: RecordBag) -> (key: String, label: String, rankDeep: Double, rankLow: Double, rankHigh: Double) {
        let profiles: [String: (Double, Double)] = ["perform": (35, 65), "balanced": (40, 70), "longevity": (45, 75)]
        let labels = ["perform": "Perform", "balanced": "Balanced", "longevity": "Longevity"]
        let raw = records.string("settings:goalProfile") ?? "balanced"
        let key = profiles[raw] != nil ? raw : "balanced"
        let p = profiles[key]!
        return (key, labels[key]!, p.0 - 20, p.0, p.1)
    }

    /// buildPrescription: the readiness card (Take today down, Trim today rather than skip it,
    /// Room to push today), or nil on an ordinary day. Room to push waits while a muscle group is down.
    public static func prescription(_ t: Today, sr: Readiness.Result?) -> Card? {
        let g = goalThresholds(t.records)
        let p = (sr?.available == true) ? sr?.percentile : nil
        let gated = sr?.gateReason != nil
        let strengthToday = ["am", "pm"].contains { t.records.object("weekplan:\(t.day.today):\($0)")?.string("type") == "strength" }
        var kind: String? = nil, title = "", lines: [String] = []
        if gated || (p.map { $0 < g.rankDeep } ?? false) {
            kind = "reduce"
            title = gated ? "Hold the plan \u{2014} this is not a training-load reading" : "Take today down"
            lines = ["Aerobic work or rest. Nothing novel, nothing maximal.", "Lifting: technique work only, four or more reps in reserve."]
        } else if let p, p < g.rankLow {
            kind = "reduce"
            title = "Trim today rather than skip it"
            lines = ["One fewer hard set per muscle group, and drop the last accessory.", "Lifting: add one rep in reserve to every working set.",
                     "Running: hold threshold work a little easier than planned."]
        } else if let p, p >= g.rankHigh, strengthToday, let sr {
            // A muscle group still down (local readiness under 40) withholds it.
            let sessions = TrainingRecord.chronological(t.records.keys(prefix: "training:").compactMap { t.records.decode($0) })
            if Signal.tissueReadiness(sessions, asOf: t.day.today, hrRefs: sr.win.hrRefs).limited.isEmpty {
                kind = "add"
                title = "Room to push today"
                lines = ["+1 hard set per muscle on your lifts."]
            }
        }
        guard let kind else { return nil }
        let deep = gated || (p.map { $0 < g.rankDeep } ?? false)
        let meta = JSONObject([("taxonomy", .string(kind == "reduce" ? "Reduce" : "Add")), ("signalCount", .number(Double(kind == "add" ? 2 : deep ? 4 : 3)))])
        let driven = !gated && p != nil && (p! < g.rankLow || p! >= g.rankHigh)
        return Card(type: "prescription_" + kind, title: title, signals: lines, meta: meta, profileLink: driven)
    }

    /// checkCrossModalSpacing and checkHardDaySpacing: two hard days under 48 h apart in the last week.
    static func spacingCards(_ t: Today) -> [Card] {
        let today = t.day.today
        let all = t.records.keys(prefix: "training:").compactMap { t.records.object($0) }
            .sorted { ($0.string("date") ?? "") < ($1.string("date") ?? "") }
        func hours(_ a: String, _ b: String) -> Int { Day.between(a, b) * 24 }
        var out: [Card] = []
        let hard = all.filter { $0.string("type") == "run" && hardRunTypes.contains($0.string("runType") ?? "") }
        for i in hard.indices.dropFirst() {
            let a = hard[i - 1], b = hard[i], da = a.string("date") ?? "", db = b.string("date") ?? ""
            let ago = Day.between(db, today)
            if hours(da, db) < 48 && ago >= 0 && ago <= 7 {
                out.append(Card(type: "modify", title: "Hard runs too close together", signals: [
                    "\(a.string("runType") ?? "") on \(da) and \(b.string("runType") ?? "") on \(db) \u{2014} \(hours(da, db))h apart",
                    "Recreational/intermediate runners generally need a minimum of 48h between tempo/interval sessions \u{2014} moderate-confidence inference, not a dedicated dose-response study"]))
                break
            }
        }
        func lowerHeavy(_ s: JSONObject) -> Bool {
            guard s.string("type") == "strength", let ex = s.objects("exercises"), !ex.isEmpty else { return false }
            var lower = 0.0, total = 0.0
            for e in ex { let v = e.number("volume") ?? 0; total += v; if lowerBodyAreas.contains(e.string("area") ?? "") { lower += v } }
            return total > 0 && lower / total >= 0.5
        }
        var marks: [(date: String, kind: String, lift: Bool)] = all.filter(lowerHeavy).map { ($0.string("date") ?? "", "lower-body strength", true) }
        marks += all.filter { $0.string("type") == "run" && (hardRunTypes + ["long"]).contains($0.string("runType") ?? "") }
            .map { ($0.string("date") ?? "", "\($0.string("runType") ?? "") run", false) }
        // A stable sort by date: on one day the lift comes before the run, as the old app's does.
        marks = marks.enumerated().sorted { $0.element.date != $1.element.date ? $0.element.date < $1.element.date : $0.offset < $1.offset }.map(\.element)
        for i in marks.indices.dropFirst() where marks[i].lift != marks[i - 1].lift {
            let a = marks[i - 1], b = marks[i]
            let ago = Day.between(b.date, today)
            if hours(a.date, b.date) < 48 && ago >= 0 && ago <= 7 {
                out.append(Card(type: "modify", title: "A heavy leg day is close to a hard run", signals: [
                    "\(a.kind) on \(a.date) and \(b.kind) on \(b.date) \u{2014} \(hours(a.date, b.date))h apart",
                    "Heavy squat/deadlift/lunge work and hard running compete for the same recovery budget (quads/hamstrings/glutes/calves) \u{2014} \u{2265}48h spacing where the schedule allows is standard practice, extrapolated from muscle-damage/glycogen recovery timelines rather than a directly-tested weekly cadence"]))
                break
            }
        }
        return out
    }

    /// The cards, in the old app's order (generateRecommendations): the prescription, back after
    /// a break, the readiness verdict, deload, Modify around, the running flags, the spacing
    /// cards, a hard run on a low morning, the deload that is due, lifts due a rotation; what the
    /// app applies itself leaves the stack (autoApplyAdvice), then holds and, on a rest day, the
    /// cards that change today's session; the block, week, retest and injury cards go in front.
    /// A card answered today stays answered (dropDecidedCards).
    public static func cards(_ t: Today) -> [Card] { inUnits(stack(t).cards, t) }

    /// Both at once (the stack is built once): the cards, and what the app applies itself.
    public static func stackAndAuto(_ t: Today) -> (cards: [Card], writes: [RecordWrite], fresh: [AutoAdjust.Fresh]) {
        let s = stack(t)
        return (inUnits(s.cards, t), s.auto?.writes ?? [], inUnits(s.auto?.fresh ?? [], t))
    }
    /// The cards' words in your units (they are written in kg and km).
    static func inUnits(_ cards: [Card], _ t: Today) -> [Card] {
        let u = Units(t.records)
        guard !u.isMetric else { return cards }
        return cards.map { c in var c = c; c.title = u.text(c.title); c.signals = c.signals.map(u.text); return c }
    }
    static func inUnits(_ fresh: [AutoAdjust.Fresh], _ t: Today) -> [AutoAdjust.Fresh] {
        let u = Units(t.records)
        return fresh.map { f in var f = f; f.notice = u.text(f.notice); return f }
    }

    /// A card's buttons: "Check in" / "Not now" on the injury check, "Yes, I was ill" / "No" after a
    /// break, else "Accept" / "Dismiss".
    public static func cardButtons(_ type: String) -> (yes: String, no: String) {
        switch type {
        case "injury_check": return ("Check in", "Not now")
        case "return_break": return ("Yes, I was ill", "No")
        default: return ("Accept", "Dismiss")
        }
    }

    /// The toast after a card's answer: what the button meant. `changed`: the session was changed.
    public static func decidedToast(_ c: Card, accepted: Bool, changed: Bool) -> String {
        let moves = ["reduce", "add", "prescription_reduce", "prescription_add"].contains(c.type) && c.meta.bool("noAdjust") != true
        switch c.type {
        case "injury_check": return "Skipped for today"
        case "return_break": return accepted ? "Noted. Starting lighter." : "Noted"
        case "deload_suggest": return accepted ? "This week is easy" : "Dismissed"
        default: return !accepted ? "Dismissed" : changed ? "Today\u{2019}s session changed" : moves ? "Noted. No session left to change." : "Noted"
        }
    }

    /// "left knee" → "Left knee".
    static func sentenceStart(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    /// The lines a card shows. The injury check's (kept as the old app wrote them, for parity) are
    /// said short: "Left knee: 4/10, 30 days ago." then "Same today? One tap."
    public static func shownLines(_ c: Card) -> [String] {
        guard c.type == "injury_check" else { return c.signals }
        let re = try? NSRegularExpression(pattern: #"^(.+): last rated (\S+) out of 10(?:,)? (yesterday|\d+ days ago)\.$"#)
        var out: [String] = []
        for s in c.signals {
            if s.hasPrefix("Check opens on that number") { out.append("Same today? One tap."); continue }
            let ns = s as NSString
            if let m = re?.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
                out.append(sentenceStart(ns.substring(with: m.range(at: 1))) + ": " + ns.substring(with: m.range(at: 2)) + "/10, " + ns.substring(with: m.range(at: 3)) + ".")
            } else { out.append(s) }
        }
        return out
    }

    static func stack(_ t: Today) -> (cards: [Card], auto: AutoAdjust.Result?) {
        var out: [Card] = []
        let today = t.day.today
        // No check-in this morning: the old app's stack has nothing to say yet.
        // With Recover off there is no check-in to wait for, and nothing of the morning is read.
        let noRecover = !Sections.recoverOn(t.records)
        guard let entry = noRecover ? JSONObject() : t.records.object("entry:\(today)") else { return ([], nil) }
        let sr = t.readiness
        var stale: [(part: String, days: Int, said: Double)] = []
        for k in t.records.keys(prefix: "injury:") {
            guard let o = t.records.object(k), o.bool("resolved") != true, let date = o.string("date"),
                  let said = o.number("initialSeverity") else { continue }
            let since = o.string("confirmedOn") ?? date
            let days = Day.between(since, today)
            if days < 1 { continue }
            stale.append((o.string("part") ?? "", days, said))
        }
        var injuryCard: Card? = nil
        if !stale.isEmpty {
            var s = stale.map { "\(Words.sentence($0.part)): last rated \(JS.str($0.said)) out of 10\($0.days == 1 ? " yesterday" : ", \($0.days) days ago")." }
            s.append("Check opens on that number. If nothing changed it is one tap.")
            injuryCard = Card(type: "injury_check", title: stale.count == 1 ? "How is the \(stale[0].part) today?" : "How are your \(stale.count) injuries today?", signals: s,
                              meta: JSONObject([("parts", .array(stale.map { .string($0.part) }))]))
        }
        let planner = PlanBridge.planner(t.records, content: t.content, today: today)
        let facts = planner.cardFacts(entry: PlanBridge.value(.object(entry)), fmt: { toFixed($0, $1) })

        // The readiness cards: the prescription, then what the signals corroborate. The old
        // scores' fallback (no Charge yet) is not ported.
        let g = goalThresholds(t.records)
        var reduce: [String] = [], add: [String] = []
        var profileFired = false
        if let sr, sr.available {
            if let r = sr.percentile, r < g.rankDeep { reduce.append("Charge \(JS.str(sr.shown)), one of your lowest days"); profileFired = true }
            else if let r = sr.percentile, r < g.rankLow { reduce.append("Charge \(JS.str(sr.shown)), below your usual"); profileFired = true }
            if let why = sr.gateReason { reduce.append(LowChargeMorning.gateWords(why)) }
        }
        let sessions = t.records.keys(prefix: "training:").compactMap { t.records.object($0) }
        if sessions.contains(where: { s in
            guard s.string("type") == "run", ["tempo", "interval", "long"].contains(s.string("runType") ?? ""), let d = s.string("date") else { return false }
            let ago = Day.between(d, today); return ago >= 0 && ago <= 2 }) {
            reduce.append("You ran hard in the last 2 days, which also tires your legs for lifting")
        }
        if let sr, sr.available, let r = sr.percentile, r >= g.rankHigh, sr.gateReason == nil { add.append("Charge \(JS.str(sr.shown)), one of your best days"); profileFired = true }
        if let st = entry.string("trainingStatus"), ["productive", "maintaining"].contains(st) { add.append("Your training is \(st)") }
        let rx = prescription(t, sr: sr)
        if let rx { out.append(rx) }
        if let br = facts.returnBreak {
            out.append(Card(type: "return_break", title: "Back after \(br.days) days \u{2014} were you ill?", signals: [
                "Yes if illness kept you out: your first lifts back start a little lighter than after a plain break.",
                "No if it was just time away or something else. If something hurts, use Hurt something."],
                meta: JSONObject([("since", .string(br.since))])))
        }
        let blockOn = { (d: String) in ["am", "pm"].contains { t.records.object("weekplan:\(d):\($0)") != nil } }
        let strengthToday = ["am", "pm"].contains { t.records.object("weekplan:\(today):\($0)")?.string("type") == "strength" }
        let severe = t.activeInjuries.contains { $0.currentSeverity >= Readiness.injurySevereBlock }
        if reduce.count >= 2 && add.count >= 2 {
            out.append(Card(type: "hold", title: "Mixed signals today. Your call", signals: []))
        } else if reduce.count >= 2 {
            let loadOnly = !reduce.contains { $0.range(of: #"target score|adaptive score|^charge "#, options: [.regularExpression, .caseInsensitive]) != nil }
            let rest = loadOnly ? [1, 2].map { Day.shift(today, $0) }.first { !blockOn($0) } : nil
            if rest != nil { out.append(Card(type: "hold", title: "Stick to the plan. A rest day is coming", signals: reduce)) }
            else {
                out.append(Card(type: "reduce", title: "Take it easier: do fewer sets",
                                signals: reduce + ["Reducing volume (sets) before intensity preserves the strength stimulus while cutting cumulative tissue stress (Bell et al., deload practice review)"],
                                meta: JSONObject([("signals", .array(reduce.map { .string($0) }))])))
            }
        } else if add.count >= 2 && !severe && strengthToday {
            out.append(Card(type: "add", title: "Good day to push a little harder", signals: add, meta: JSONObject([("signals", .array(add.map { .string($0) }))])))
        } else {
            out.append(Card(type: "hold", title: "Stick to the plan", signals: []))
        }
        // Today's devices disagreed: said on the first card.
        if let dis = entry.objects("disagreements"), !dis.isEmpty, !out.isEmpty {
            let label = ["sleepScore": "sleep score", "wakeTime": "wake time", "hrv": "HRV"]
            let parts = dis.map { "\(label[$0.string("metric") ?? ""] ?? ($0.string("metric") ?? "")) (Oura \($0.string("ouraValue") ?? "") vs Garmin \($0.string("garminValue") ?? ""))" }
            out[0].signals.append("Today's devices disagreed on \(parts.joined(separator: ", ")) \u{2014} treat today's score with a bit more caution than usual.")
        }
        // The card says whose cut-off it was.
        if (profileFired || rx?.profileLink == true), !out.isEmpty,
           out[0].type.range(of: #"^(reduce|add|hold|prescription_)"#, options: .regularExpression) != nil, out[0].type != "prescription_add" {
            out[0].signals.append("These limits are yours. Your effort setting is \(g.label).")
            out[0].profileLink = true
        } else if !out.isEmpty, out[0].type.hasPrefix("prescription_") { out[0].profileLink = false }
        let deloadTitle = "Consider a deload week"
        if let d = facts.deloadSignal { out.append(Card(type: "deload_suggest", title: deloadTitle, signals: [d.reason])) }
        // The completion pattern and what the week still needs are holds, which the stack drops.

        var areas: [String: [String]] = [:]
        for e in t.plannedExercises { if let a = e.string("area") { areas[a, default: []].append(e.string("name") ?? "") } }
        let lib = t.content.planLibraries["INJURY_PROTOCOLS"], tendon = t.content.planConstants["TENDINOPATHY_PROTOCOL"]
        for (inj, sev) in t.activeInjuries {
            let p = inj.part.lowercased()
            let area: String? = p.contains("calf") ? "calves" : p.contains("ankle") ? "ankles" : p.contains("knee") ? "quads_knees"
                : p.contains("hip") ? "hips" : p.contains("hamstring") ? "hamstrings" : p.contains("shoulder") ? "shoulders"
                : p.contains("back") ? "lower_back" : (p.contains("neck") || p.contains("thoracic")) ? "thoracic" : nil
            let tier = sev >= 6 ? "high" : sev >= 3 ? "mid" : "low"
            var s = ["Current severity \(toFixed(sev, 1)) (onset \(inj.date ?? ""))", "Avoid movements loading this area directly today"]
            if let a = area, let names = areas[a], !names.isEmpty {
                s.append("Planned exercises affected: \(names.joined(separator: ", ")) \u{2014} consider reducing load/volume or substituting")
            }
            if inj.type == "tendinopathy" {
                let label = area == "calves" ? "(Achilles)" : area == "quads_knees" ? "(patellar)" : ""
                s.append("Tendinopathy protocol \(label): \(tendon[tier].str ?? "")")
            } else if let a = area, let line = lib[a][tier].str {
                s.append(line)
            }
            var c = Card(type: "modify", title: "Modify around: \(inj.part)", signals: s)
            c.meta = JSONObject([("injuryId", .string(inj.id ?? "")), ("part", .string(inj.part))])
            out.append(c)
        }
        let jumpTitle = "Your running jumped too much"
        if let f = facts.runFlag {
            if f.mode == "restart" {
                out.append(Card(type: "modify", title: "First run back after a break", signals: [
                    "This run: \(toFixed(f.distanceKm, 2))km (above the \(JS.str(f.capKm))km provisional cap)",
                    "Cap sourced from Brigham & Women's Hospital return-to-running protocol \u{2014} one clinic's upper bound, not a personalized threshold"]))
            } else if f.severity == "hard" {
                out.append(Card(type: "reduce", title: jumpTitle, signals: [
                    "This week: \(toFixed(f.thisWeek, 1))km vs last week: \(toFixed(f.lastWeek, 1))km (+\(JS.str(f.increasePct))%)",
                    "Nielsen et al. 2014: increases above 30% week-over-week showed the clearest injury association \u{2014} this is the ceiling to actively avoid, not just a soft target"],
                    meta: JSONObject([("noAdjust", .bool(true))])))
            } else if f.severity == "soft" {
                out.append(Card(type: "modify", title: "Your running is rising quickly", signals: [
                    "This week: \(toFixed(f.thisWeek, 1))km vs last week: \(toFixed(f.lastWeek, 1))km (+\(JS.str(f.increasePct))%)",
                    "10% functions as a soft reference rather than a hard rule (Nielsen et al.) \u{2014} worth noting, not urgent on its own"]))
            }
        }
        if let j = facts.jump {
            out.append(Card(type: "modify", title: "That run was longer than your recent longest", signals: [
                "\(toFixed(j.distanceKm, 1))km on \(j.date) vs \(toFixed(j.longest, 1))km longest in the month before (+\(JS.str(j.overPct))%)",
                "A warning, not a block: adding more than about 10% to your longest run at once is where a lot of running niggles start"]))
        }
        if let sh = facts.share {
            out.append(Card(type: "modify", title: "Most of your running is hard", signals: [
                "\(JS.str(sh))% of your running time over the last two weeks was tempo, intervals or other hard work",
                "Most of your running time, around 80%, is meant to be easy, so the hard sessions can be hard. Keep one or two quality runs and ease the rest"]))
        }
        out += spacingCards(t)
        var readinessCard: Card? = nil
        if let r = facts.readiness {
            let c = Card(type: "modify", title: "Consider downgrading today's \(r.runType) run",
                         signals: r.reasons + ["Downgrade rather than cancel \u{2014} shorten tempo duration, cut interval reps, or convert to easy"])
            out.append(c); readinessCard = c
        }
        if let wk = facts.deloadDue, facts.deloadSignal == nil {
            out.append(Card(type: "deload_suggest", title: deloadTitle, signals: [
                "No deload-sized volume drop (\u{2265}30% week-over-week) detected in the past 6 weeks",
                "Last week's strength volume: \(groupedNumber(JS.round(wk)))kg, at or above your 8-week average",
                "Evidence-consistent approach: ~40-60% volume cut for 5-7 days at maintained-to-slightly-reduced intensity"]))
        }
        for r in facts.rotations {
            out.append(Card(type: "modify", title: "Consider rotating: \(r.name)", signals: [
                "Used \(r.streak)+ consecutive weeks as your main \(r.movement) lift",
                "Suggested variation: \(r.variation)",
                "Design choice, not a validated protocol \u{2014} real rationale (joint-path variety, bilateral-asymmetry correction) but no cited rotation cadence behind the 6-week threshold"]))
        }
        let weekCard = facts.week.map { Card(type: "week_review", title: $0.title, signals: $0.signals) }
        let blockCard = facts.block.map { Card(type: "block_review", title: $0.title, signals: $0.signals) }
        let retestCard = facts.retest.map { Card(type: "mobility_retest", title: "Good day to re-run the mobility screen", signals: $0.signals,
                                                 meta: JSONObject([("retestAge", .number($0.age))])) }

        // autoApplyAdvice: what the app does itself leaves the stack.
        var ctx = AutoAdjust.Ctx()
        ctx.chargeReal = sr.map { $0.available && !$0.refused } ?? false
        ctx.rxType = rx?.type
        ctx.rxDeep = (rx?.meta.number("signalCount") ?? 0) >= 4
        ctx.hasReduce = out.contains { $0.type == "reduce" && $0.title == "Take it easier: do fewer sets" }
        ctx.readinessSlot = facts.readiness?.slot
        ctx.deloadSignal = facts.deloadSignal != nil
        ctx.deloadLifts = facts.deloadSignal?.lifts ?? false
        ctx.deloadInfo = facts.deloadDue != nil
        let auto = AutoAdjust.run(t, ctx)
        let isCharge = { (c: Card) in (rx != nil && c.type == rx!.type && c.title == rx!.title) || (c.type == "reduce" && c.title == "Take it easier: do fewer sets") || (c.type == "add" && c.title == "Good day to push a little harder") }
        if auto.dropReadiness, let rc = readinessCard { out.removeAll { $0 == rc } }
        if auto.dropRunJump { out.removeAll { $0.title == jumpTitle } }
        if auto.dropCharge { out.removeAll(where: isCharge) }
        if auto.dropDeload { out.removeAll { $0.type == "deload_suggest" || $0.title == deloadTitle } }
        out.removeAll { $0.type == "hold" }
        // A rest day has no session for these to change.
        if !blockOn(today) { out.removeAll { ["add", "reduce", "modify", "prescription_add", "prescription_reduce", "prescription_modify"].contains($0.type) } }
        for c in [injuryCard, retestCard, weekCard, blockCard] { if let c { out.insert(c, at: 0) } }

        // dropDecidedCards
        var byTitle = Set<String>(), byType = Set<String>()
        for k in t.records.keys(prefix: "rec:\(today):") {
            guard let r = t.records.object(k), let ty = r.string("type") else { continue }
            if let ti = r.string("title") { byTitle.insert(ty + "|" + ti) } else { byType.insert(ty) }
        }
        return (out.filter { !byTitle.contains($0.type + "|" + $0.title) && !byType.contains($0.type) }, auto)
    }

    /// logRecDecision: the answer, kept for today.
    /// Accepting a reduce or an add (or the prescription's) moves one lever on today's session:
    /// reps, sets or weight by how many signals agreed, distance or pace on a run. With `on`, the
    /// block itself is changed and todayAdjustment keeps what it replaced; a session with nothing
    /// that lever moves takes the next one, and with no session left to change nothing is kept.
    /// Back after a break: Yes or No is kept as the return reason (settings:returnReason), which
    /// sets how light the first lifts back start. Accepting a deload marks this week and ends the
    /// block on it (endBlockAtThisWeek), which needs `records` and `content`.
    public static func decide(_ c: Card, accepted: Bool, today: String, nowMs: Double, sessionType: String = "strength",
                              records: RecordBag? = nil, content: EngineContent? = nil, on t: Today? = nil) -> [RecordWrite] {
        let target = t.flatMap(adjustable)
        let sessionType = target?.sessionType ?? sessionType
        let id = JS.str(nowMs.rounded())
        var out: [RecordWrite] = [("rec:\(today):\(id)", .object(JSONObject([
            ("date", .string(today)), ("type", .string(c.type)), ("title", .string(c.title)), ("meta", .object(c.meta)),
            ("decision", .string(accepted ? "accepted" : "dismissed")), ("timestamp", .number(JSONNumber(nowMs.rounded())))])))]
        if c.type == "return_break", let since = c.meta["since"], since != .null {
            out.append(("settings:returnReason", .object(JSONObject([("since", since), ("reason", .string(accepted ? "ill" : "none")), ("date", .string(today))]))))
        }
        if c.type == "deload_suggest", accepted, let records, let content {
            var bag = records
            bag.set("weekmeta:\(Day.weekStart(today))", .object(JSONObject([("deload", .bool(true)), ("manual", .bool(true))])))
            let p = PlanBridge.planner(bag, content: content, today: today)
            out.append(("weekmeta:\(Day.weekStart(today))", bag["weekmeta:\(Day.weekStart(today))"]))
            if p.endBlockNow() { out += PlanBridge.changes(from: bag, p).map { (key: $0.key, value: $0.value) } }
            // The sessions still open this week come down with it.
            let touched = Set(out.map(\.key))
            out += EasyWeek.writes(on: true, day: AppDay(today: today, nowMs: nowMs, timeZone: .current), records: records, content: content).filter { !touched.contains($0.key) }
        }
        let dir: String? = c.type == "reduce" || c.type == "prescription_reduce" ? "reduce" : c.type == "add" || c.type == "prescription_add" ? "add" : nil
        if accepted, let dir, c.meta.bool("noAdjust") != true {
            let n = c.meta.number("signalCount") ?? c.meta["signals"]?.array.map { Double($0.count) } ?? 2
            let tier = n >= 4 ? "strong" : n >= 3 ? "medium" : "weak"
            let lever = sessionType == "run" ? (tier == "strong" ? "pace" : "distance") : tier == "weak" ? "reps" : tier == "medium" ? "sets" : "weight"
            func by(_ lever: String) -> Double {
                switch lever {
                case "distance": return (dir == "reduce" ? -10 : 8) * (tier == "medium" ? 2 : 1)
                case "reps": return dir == "reduce" ? -2 : 2
                case "sets": return dir == "reduce" ? -1 : 1
                case "weight": return dir == "reduce" ? -10 : 5
                default: return dir == "reduce" ? 8 : -5
                }
            }
            func adjustment(_ lever: String) -> JSONObject { JSONObject([("date", .string(today)), ("lever", .string(lever)), ("delta", .number(JSONNumber(by(lever))))]) }
            if t == nil { out.append(("todayAdjustment:\(today)", .object(adjustment(lever)))) }
            else if let target {
                // One already accepted today is put back first, so two never add up.
                let back = target.records.object("todayAdjustment:\(today)") != nil ? revertAdjustment(today: today, records: target.records) : []
                var bag = target.records
                for x in back { bag.set(x.key, x.value) }
                let fresh = Today(day: target.day, records: bag, content: target.content, sessionType: target.sessionType)
                var w = AutoAdjust.Work(bag: bag, today: today, nowMs: nowMs)
                let order = [lever] + (sessionType == "run" ? ["distance", "pace"] : ["sets", "weight", "reps"]).filter { $0 != lever }
                for l in order {
                    guard let did = applyLever(l, by(l), fresh, &w) else { continue }
                    var a = adjustment(l)
                    a["slot"] = .string(target.slot); a["said"] = .string(did.said); a["changes"] = .array(did.changes)
                    w.put("todayAdjustment:\(today)", .object(a))
                    let m = LogSheet.mirror(today, records: w.bag, after: []); w.put(m.key, m.value)
                    break
                }
                if !w.writes.isEmpty { out += back + w.writes }
            }
        }
        return out
    }

    // MARK: the daily injury check (openInjuryCheckSheet)

    public struct Chip: Equatable { public var key: String, label: String, on: Bool }
    public struct InjuryItem: Equatable {
        public var id: String, part: String, last: Int, chips: [Chip]
        public var question: String { "How is the \(part.lowercased()) today?" }
        public var hint: String { "Starts on your last rating, \(last). 0 means gone." }
    }
    static let redFlagChips: [(k: String, label: String, say: String, re: [String]?)] = [
        ("pop", "Popped, then swelled", "A pop with swelling", nil),
        ("weight", "Can\u{2019}t put weight on it", "Can\u{2019}t bear weight", ["knee", "ankle", "foot", "heel", "leg", "hip", "calf", "shin", "achilles", "toe"]),
        ("numb", "Numb or weak", "Numbness or weakness", nil),
        ("night", "Hurts at night or rest", "Pain at night or rest", nil),
        ("saddle", "Bladder or groin numb", "Bladder or groin changes", ["back", "spine", "lumbar", "sacro", "hip", "glute"]),
        ("calf", "Calf hot and swollen", "A hot, swollen calf", ["calf", "leg", "shin", "achilles", "knee", "ankle"]),
    ]
    /// The warning signs, as Injury check asks them, for Log an injury's link.
    public static var warningSigns: [String] { redFlagChips.map(\.label) }
    public static let warningSay = "Any of these: see a physio or doctor."
    public static func injuryItems(_ records: RecordBag) -> [InjuryItem] {
        records.keys(prefix: "injury:").compactMap { k in
            guard let o = records.object(k), o.bool("resolved") != true, let sev = o.number("initialSeverity") else { return nil }
            let part = o.string("part") ?? "injury"
            let flags = o.strings("redFlags") ?? []
            let chips = redFlagChips.filter { c in c.re.map { $0.contains { part.lowercased().contains($0) } } ?? true }
                .map { Chip(key: $0.k, label: $0.label, on: flags.contains($0.k)) }
            return InjuryItem(id: o.string("id") ?? String(k.dropFirst(7)), part: part, last: max(1, min(10, Whole.int(JS.round(sev)))), chips: chips)
        }
    }
    /// The button says what saving will mean.
    public static func injuryButton(_ items: [InjuryItem], picks: [Int]) -> String {
        let moved = zip(items, picks).map { $1 - $0.last }
        if items.count == 1, let v = picks.first {
            return v == 0 ? "Gone \u{00B7} mark it healed" : moved[0] == 0 ? "Same as last time" : "\(moved[0] < 0 ? "Better" : "Worse") \u{00B7} save \(v)/10"
        }
        return moved.allSatisfy { $0 == 0 } ? "Same as last time" : "Save"
    }
    /// applyInjuryCheckin for each, and the toast.
    public static func saveInjuryCheck(_ items: [InjuryItem], picks: [Int], flags: [[String]], records: RecordBag, day: AppDay) -> (writes: [RecordWrite], toast: String) {
        var writes: [RecordWrite] = []
        var flagged = false, healed = 0
        let today = day.today
        for (i, it) in items.enumerated() {
            let key = "injury:\(it.id)"
            guard var o = records.object(key), let rec = records.decode(key, as: InjuryRecord.self) else { continue }
            let v = Double(picks[i])
            if o["onsetSeverity"] == nil || o["onsetSeverity"] == .null { o["onsetSeverity"] = o["initialSeverity"] ?? .null }
            o["prevSeverity"] = .number(JSONNumber(rec.severityNow(today: today, nowMs: day.nowMs, timeZone: day.timeZone)))
            var ck = (o.objects("checkins") ?? []).filter { $0.string("d") != today }
            ck.append(JSONObject([("d", .string(today)), ("v", .number(JSONNumber(v)))]))
            o["checkins"] = .array(ck.suffix(60).map { .object($0) })
            o["redFlags"] = .array(flags[i].map { .string($0) })
            o["confirmedOn"] = .string(today)
            if v <= 0 {
                o["resolved"] = .bool(true); o["resolvedOn"] = .string(today); healed += 1
            } else {
                o["initialSeverity"] = .number(JSONNumber(v)); o["decayFrom"] = .string(today)
                if redFlag(o, today: today) != nil { flagged = true }
            }
            writes.append((key, .object(o)))
        }
        return (writes, flagged ? "Saved \u{00B7} see a physio or doctor" : healed > 0 ? "Saved \u{00B7} marked healed" : "Injury check saved")
    }
    /// injuryRedFlag: when to see someone, only from your own answers.
    public static func redFlag(_ o: JSONObject, today: String) -> String? {
        if o.bool("resolved") == true { return nil }
        let flags = o.strings("redFlags") ?? []
        if let c = redFlagChips.first(where: { flags.contains($0.k) }) { return c.say }
        let sev = o.number("initialSeverity") ?? 0
        if sev >= 8, o.string("confirmedOn") != nil { return "Rated \(Whole.int(JS.round(sev))) of 10" }
        let ck = (o.objects("checkins") ?? []).map { $0.number("v") ?? 0 }
        if ck.count > 3 {
            let tail = Array(ck.suffix(4))
            if (1..<tail.count).allSatisfy({ tail[$0] > tail[$0 - 1] }) { return "Worse three check-ins running" }
        }
        let win = ["tendinopathy": 42, "sprain_strain": 14][o.string("type") ?? ""] ?? 14
        let age = o.string("date").map { Day.between($0, today) } ?? 0
        if age >= win, o.string("confirmedOn") != nil {
            let cutoff = Day.shift(today, -win)
            let then = (o.objects("checkins") ?? []).filter { ($0.string("d") ?? "") <= cutoff }.last
            let before = then?.number("v") ?? o.number("onsetSeverity") ?? sev
            if sev >= 3, sev >= before { return "No better in \(win >= 42 ? "6 weeks" : "2 weeks")" }
        }
        return nil
    }

    // MARK: day options (openDayActions, Studio)

    public static let dayFull = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    public static let dayShort = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public struct DayOptions: Equatable {
        public enum Act: String, Equatable { case trim, best, liftFirst, edit, add, skip, clear, off, on }
        public struct Sub: Equatable { public var label: String, act: Act, slot: String? = nil }
        public struct OptRow: Equatable {
            public var key: String, title: String, sub: String, tag: String?
            public var subs: [Sub]
        }
        public struct Cell: Equatable { public var date: String, wd: String, dn: String, marks: [String], isSelf: Bool, disabled: Bool }
        public struct Now: Equatable { public var kind: String?; public var title: String; public var slot: String? }
        public var date: String
        public var title: String
        public var now: [Now]
        public var note: String?
        public var rows: [OptRow]
        public var strip: [Cell]
        public var locked: Bool
        public var tip: String
        public var startAsPlanned: Bool
    }

    public static func dayOptions(_ date: String, day: AppDay, records: RecordBag, content: EngineContent, charge: Double?) -> DayOptions {
        let today = day.today
        let p = PlanBridge.planner(records, content: content, today: today)
        let mon = Day.weekStart(date)
        let dates = (0..<7).map { Day.shift(mon, $0) }
        let parts = date.split(separator: "-").compactMap { Int($0) }
        let at = Day.weekdayMon0(date)
        let title = "\(dayFull[at]) \(parts[2]) \(monthShort[parts[1] - 1])\(date == today ? " \u{00B7} today" : "")"
        let blocks = ["am", "pm"].compactMap { s in records.object("weekplan:\(date):\(s)").map { (slot: s, block: $0) } }
        let off = records["dayoff:\(date)"] != nil
        let logged = Set(records.keys(prefix: "training:").compactMap { records.object($0) }.filter { !isCardio($0) }.compactMap { $0.string("date") })
        // One of two sessions logged leaves the other free to change; all of them, or a past day, does not.
        let openBlocks = openBlocks(date, day: day, records: records)
        let part = date >= today && logged.contains(date) && !openBlocks.isEmpty
        let locked = date < today || (logged.contains(date) && !part)
        func titleOf(_ b: JSONObject) -> String { p.sessionTitle(PlanBridge.value(.object(b))) }
        let now: [DayOptions.Now] = off ? [.init(kind: nil, title: "Not training", slot: nil)]
            : blocks.isEmpty ? [.init(kind: nil, title: "Nothing planned", slot: nil)]
            : blocks.map { .init(kind: $0.block.string("type"), title: titleOf($0.block), slot: blocks.count > 1 ? ($0.slot == "am" ? "AM" : "PM") : nil) }
        var strip: [DayOptions.Cell] = []
        if !locked {
            // With under three other days left this week, next week's come too.
            let ahead = dates.filter { $0 >= today }
            let choices = ahead.filter { $0 != date }.count >= 3 ? ahead : ahead + (0..<(7 - ahead.count)).map { Day.shift(mon, 7 + $0) }
            for o in choices {
                var marks: [String] = []
                if records["dayoff:\(o)"] != nil { marks = ["\u{00D7}"] }
                else { for s in ["am", "pm"] { if let b = records.object("weekplan:\(o):\(s)") { marks.append(b.string("type") ?? "") } } }
                let me = o == date
                strip.append(.init(date: o, wd: dayShort[Day.weekdayMon0(o)], dn: String(Int(o.suffix(2)) ?? 0), marks: marks, isSelf: me, disabled: me || logged.contains(o)))
            }
        }
        let isToday = date == today
        // Today's charge note and its offers (renderTodayWorkoutSummary's charge-note).
        var note: String? = nil, trim = false, runFirst = false
        let todayBlock = blocks.first { $0.block.string("type") == "strength" }
        if isToday, let ch = charge, todayBlock != nil,
           !records.keys(prefix: "training:\(today):").contains(where: { records.object($0)?.string("type") == "strength" }) {
            runFirst = p.runBeforeLift()
            var say = ""
            if ch < 35 { say = "Charge is \(JS.str(ch)), low for a lifting session. Keep the main lifts and drop the rest, or move it to a fresher day."; trim = true }
            if runFirst { say = (say.isEmpty ? "" : say + " ") + "Today\u{2019}s run is planned before the lift. Lifting first costs the run less than running first costs the lift." }
            note = say.isEmpty ? nil : say
        }
        let hasBlocks = !blocks.isEmpty
        var rows: [DayOptions.OptRow] = []
        if !locked {
            if trim { rows.append(.init(key: "trim", title: "Trim it", sub: "Main lifts only, same weights", tag: "Suggested", subs: [.init(label: "Trim it", act: .trim)])) }
            if hasBlocks || off { rows.append(.init(key: "move", title: "Swap days", sub: strip.contains { $0.date > dates[6] } ? "Another day" : "Another day this week", tag: nil, subs: [])) }
            if !part {
                let sport = blocks.contains { $0.block.object("details")?.string("sport") != nil || $0.block.string("type") == "sport" }
                var swap: [DayOptions.Sub] = runFirst ? [.init(label: "Lift first, run after", act: .liftFirst)] : []
                swap.append(.init(label: sport ? "Rained off? Swap for the best session" : "The best session", act: .best))
                rows.append(.init(key: "swap", title: "Different session", sub: "The best one for this day", tag: nil, subs: swap))
            }
        }
        var edit: [DayOptions.Sub] = blocks.map { .init(label: "Edit \(titleOf($0.block))", act: .edit, slot: $0.slot) }
        if !locked && !off && blocks.count < 2 {
            edit.append(.init(label: hasBlocks ? "Add a second session" : "Add a session", act: .add, slot: blocks.contains { $0.slot == "am" } ? "pm" : "am"))
        }
        if !edit.isEmpty { rows.append(.init(key: "edit", title: "Edit", sub: !hasBlocks ? "Add a session" : edit.contains { $0.act == .add } ? "Change or add a session" : "Change a session", tag: nil, subs: edit)) }
        if !locked {
            // Today's sessions are skipped one by one, each by name when there are two.
            var skip: [DayOptions.Sub] = []
            if isToday || part {
                let two = blocks.count > 1
                for b in openBlocks { skip.append(.init(label: "Remove \(titleOf(b.block))", act: .skip, slot: b.slot)) }
            } else if hasBlocks { skip.append(.init(label: "Clear the day", act: .clear)) }
            if !part { skip.append(off ? .init(label: "I can train this day", act: .on) : .init(label: "Not training this day", act: .off)) }
            rows.append(.init(key: "skip", title: "Remove", sub: off ? "Or say you can train" : part ? "Leave the other one out" : "Take it out, or the whole day off", tag: nil, subs: skip))
        }
        let tip = locked ? (date < today ? "This day has been and gone, so it stays where it is." : "A session is logged on this day, so it stays where it is.") : ""
        return DayOptions(date: date, title: title, now: now, note: note, rows: rows, strip: strip, locked: locked, tip: tip,
                          startAsPlanned: isToday && hasBlocks && !logged.contains(date))
    }

    /// What a day option does: the records to write, the records as they were (Undo) and the toast.
    /// `sessionType`: the kind Train's card shows (todaySessionType), whose slot Skip today clears.
    public static func dayAction(_ act: DayOptions.Act, date: String, slot: String? = nil, sessionType: String? = nil, day: AppDay, records: RecordBag, content: EngineContent, charge: Double?) -> ProgramMore.Outcome? {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let r: Plan.Planner.DayOpResult
        switch act {
        case .trim: r = p.trimToday()
        case .liftFirst: r = p.liftFirst()
        case .best: r = p.swapDayForBest(date, charge: date == day.today ? charge : nil, nowMs: day.nowMs)
        case .skip:
            // The session named; with none named, the kind Train shows, else the day's one still to do.
            let t = Today(day: day, records: records, content: content, sessionType: sessionType)
            guard let sl = slot ?? (t.block != nil ? t.slot : openBlocks(date, day: day, records: records).first?.slot),
                  let b = records.object("weekplan:\(date):\(sl)") else { return nil }
            let done = p.skipToday(slot: sl)
            return ProgramMore.outcome(records, p, "\(p.sessionTitle(PlanBridge.value(.object(b)))) removed from today", error: !done.ok)
        case .clear, .off, .on: r = p.dayAct(act.rawValue, date: date, nowMs: day.nowMs)
        case .edit, .add: return nil
        }
        return yours(ProgramMore.outcome(records, p, r.message, error: !r.ok))
    }
    /// A day you changed yourself: a later replan leaves its sessions alone (PlanKeep).
    static func yours(_ o: ProgramMore.Outcome) -> ProgramMore.Outcome {
        var o = o
        o.writes = PlanKeep.marking(o.writes)
        return o
    }
    /// The toast after placing a session: its kind in words ("Run scheduled"), not the stored key.
    public static func scheduledToast(_ type: String) -> String {
        let name = ["strength": "Strength", "run": "Run", "mobility": "Mobility"][type] ?? type.capitalized
        return name + " scheduled"
    }
    /// placeBlock: "Add a session" puts an empty block of the picked type in the slot.
    public static func placeBlock(date: String, slot: String, type: String) -> RecordWrite {
        var details = JSONObject()
        switch type {
        case "strength": details["exercises"] = .array([])
        case "run": details["distanceKm"] = .null; details["notes"] = .string("")
        default: details["stretches"] = .array([])
        }
        var b = JSONObject(); b["type"] = .string(type); b["details"] = .object(details)
        return (key: "weekplan:\(date):\(slot)", value: .object(b))
    }
    /// The day's planned sessions no logged one answers (WeekCount).
    static func openBlocks(_ date: String, day: AppDay, records: RecordBag) -> [(slot: String, block: JSONObject)] {
        let mon = Day.weekStart(date)
        return WeekCount((0..<7).map { Day.shift(mon, $0) }, today: day.today, records: records).left(on: date).map { ($0.slot, $0.block) }
    }
    /// moveDayPlan: the two days trade everything. A day with a session logged keeps it, and only
    /// what is still to do moves, into a free slot of the other day.
    public static func moveDay(_ from: String, to: String, day: AppDay, records: RecordBag, content: EngineContent) -> ProgramMore.Outcome {
        let doneThere = records.keys(prefix: "training:\(from)").contains { records.object($0).map { !isCardio($0) && $0.string("date") == from } ?? false }
        let toDo = doneThere ? openBlocks(from, day: day, records: records) : []
        if !toDo.isEmpty, from != to, from >= day.today, to >= day.today {
            var bag = records
            var w: [RecordWrite] = []
            func put(_ k: String, _ v: JSONValue?) { bag.set(k, v); w.append((k, v)) }
            for b in toDo {
                guard let free = ([b.slot] + ["am", "pm"]).first(where: { bag["weekplan:\(to):\($0)"] == nil }) else {
                    return .init(writes: [], undo: [], message: "\(dayFull[Day.weekdayMon0(to)]) already has two sessions", isError: true)
                }
                put("weekplan:\(to):\(free)", .object(b.block)); put("weekplan:\(from):\(b.slot)", nil)
            }
            let all = LogSheet.withMirrors(PlanKeep.marking(w), records: records)
            let name = toDo.map { SessionPlan.title($0.block) }.joined(separator: " and ")
            return .init(writes: all, undo: all.map { ($0.key, records[$0.key]) }, message: "\(name) moved to \(dayFull[Day.weekdayMon0(to)])", isError: false)
        }
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let r = p.moveDay(from, to: to, nowMs: day.nowMs)
        return yours(ProgramMore.outcome(records, p, r.message, error: !r.ok))
    }
}
