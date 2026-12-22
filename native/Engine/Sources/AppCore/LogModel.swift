import Foundation
import Engine
import StoreCore

/* The log sheet for today's session: its three stages (Warm-up, Lifts, Cooldown), the sets of
   each planned lift, and Save, which writes the training:<date>:<ms> record the old app writes
   (the logWeekSessionBtn handler). Sets in progress live in logdraft:<date>:<slot>, and
   logging:<date> marks the session as started, both as the old app keeps them. */
public struct LogSheet {
    public struct Drill: Equatable {
        public var stage: String, text: String, dose: String?, key: String, done: Bool, flagged = false
        /// What a tick credits: the area and, in the cool-down, the seconds under stretch.
        public var area: String? = nil, seconds: Double = 0
    }
    public struct Stage: Equatable {
        public var name: String
        public var drills: [Drill]
        /// "~6 min" from the printed doses (nil: no estimate, the stage counts drills instead).
        public var minutes: Double?
        public var doneCount: Int
        public var total: Int { drills.count }
        /// The big number and its unit: "5" "min left", or "3" "left".
        public var big: (value: String, unit: String) {
            let n = total, d = min(n, doneCount)
            if let m = minutes { return (n == 0 ? JS.str(m) : String(Int((m * Double(n - d) / Double(n)).rounded(.up))), "min left") }
            return (String(n - d), "left")
        }
        /// "6 min · 1 of 5"
        public var line: String { [minutes.map { "\(JS.str($0)) min" }, total > 0 ? "\(min(doneCount, total)) of \(total)" : nil].compactMap { $0 }.joined(separator: " \u{00B7} ") }
        /// Fifty ticks: a tall one ends each drill; ink up to the drills done.
        public var ticks: [(tall: Bool, on: Bool)] {
            let n = total, d = min(n, doneCount), on = n > 0 ? Int(JS.round(50 * Double(d) / Double(n))) : 0
            guard n > 0 else { return [] }
            return (0..<50).map { q in ((q + 1) * n / 50 > q * n / 50, q < on) }
        }
    }
    public struct SetRow: Equatable {
        public var reps: Double?
        public var weight: Double?
        public var done: Bool
        /// A warm-up set (Add warm-up sets, or the set type menu): not a work set, not saved.
        public var warm = false
        /// The set type: nil normal, "d" drop set, "f" to failure.
        public var type: String? = nil
        public init(reps: Double?, weight: Double?, done: Bool, warm: Bool = false, type: String? = nil) {
            self.reps = reps; self.weight = weight; self.done = done; self.warm = warm; self.type = type
        }
        /// What the set number shows: W, D, F, or the work set's number.
        public func badge(_ workIndex: Int) -> String { warm ? "W" : type == "d" ? "D" : type == "f" ? "F" : String(workIndex + 1) }
    }
    public struct Lift: Equatable {
        public var name: String
        public var exercise: JSONObject
        public var repLow: Double?, repHigh: Double?
        public var sets: [SetRow]
        /// Last time's reps and weight per set (lastSetsFor).
        public var lastReps: [Double], lastWeight: [Double]
        public var rir: Int?
        public var isBarbell: Bool
        /// The plan's name for this row (nil for a lift added on the sheet): a row still holding it
        /// saves with the plan's prescription (saveBlockPlanEdits' src).
        public var planName: String? = nil
        /// The draft's three boxes and the sets they were read back as: while the sets are as read,
        /// the boxes hold the draft's strings.
        public var draftBoxes: (sets: String, reps: String, weight: String)? = nil
        public var restoredSets: [SetRow]? = nil
        /// Today's weight for the lift (the progression's, else the plan's), for "today's target is up 2.5 kg".
        public var target: Double? = nil
        /// Last time's weight per set, when it was logged per set (else empty: lastWeight stands).
        public var lastSetKg: [Double] = []
        /// kg or lb, km or miles (settings:units): how this lift's lines read. Not compared.
        public var units: Units = .metric
        public var fromPlan: Bool { planName != nil && planName == name.trimmingCharacters(in: .whitespaces) }
        public static func == (a: Lift, b: Lift) -> Bool {
            a.name == b.name && a.exercise == b.exercise && a.repLow == b.repLow && a.repHigh == b.repHigh && a.sets == b.sets
                && a.lastReps == b.lastReps && a.lastWeight == b.lastWeight && a.rir == b.rir && a.isBarbell == b.isBarbell && a.planName == b.planName
                && a.target == b.target && a.lastSetKg == b.lastSetKg
        }

        /// "4 sets · Aim 3–6 reps at 107.5 kg ↑ +2.5 vs last"
        public var aim: String {
            let wk = sets.first
            var delta = ""
            if let w = wk?.weight, let l0 = lastWeight.first {
                let d = JS.round((w - l0) * 100) / 100
                let dt = units.lb ? Units.round1(units.shownWeight(abs(d))) : JS.str(abs(d))
                delta = d > 0 ? " \u{2191} +\(dt) vs last" : d < 0 ? " \u{2193} -\(dt) vs last" : ""
            }
            var aimTxt = ""
            if let lo = repLow, lo > 0, let hi = repHigh, hi > 0 {
                let r = lo == hi ? JS.str(lo) : "\(JS.str(lo))\u{2013}\(JS.str(hi))"
                aimTxt = "Aim \(r) reps" + (wk?.weight != nil ? units.text(" at \(JS.str(wk!.weight!)) kg") + delta : (lastReps.isEmpty ? " \u{00B7} start light" : ""))
            }
            return [sets.isEmpty ? "" : "\(sets.count) set\(sets.count == 1 ? "" : "s")", aimTxt].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        }
        /// "3–6" — a set's aim.
        public var range: String? {
            guard let lo = repLow, lo > 0 else { return nil }
            if let hi = repHigh, hi > 0, hi != lo { return "\(JS.str(lo))\u{2013}\(JS.str(hi))" }
            return JS.str(lo)
        }
        /// "last 105 kg" for set i.
        public func last(_ i: Int) -> String? {
            if !lastWeight.isEmpty { return units.text("last \(JS.str(lastWeight[min(i, lastWeight.count - 1)])) kg") }
            if i < lastReps.count { return "last \(JS.str(lastReps[i])) reps" }
            return nil
        }
        /// "20 kg bar + 25 + 15 + 2.5 + 1.25 each side", for the next set (or the last).
        public func plates(min plate: Double) -> String? {
            guard isBarbell, let ref = (sets.first { !$0.done } ?? sets.last), let kg = ref.weight else { return nil }
            return units.plates(kg, minPlate: plate)
        }
        public var lastDone: Int? { sets.lastIndex { $0.done } }
        /// "Felt easy. +2.5 kg next time?": every set done, the last with 2 or more in reserve.
        public func feltEasy(jump: Double) -> String? {
            guard let r = rir, r >= 2, !sets.isEmpty, sets.allSatisfy(\.done), let w = sets.last?.weight, w > 0 else { return nil }
            return "Felt easy. +\(units.jump(jump)) next time?"
        }
    }

    public let today: Today
    public var title: String
    public var warmup: Stage?
    public var cooldown: Stage?
    public var lifts: [Lift]
    public var plateJump: Double
    /// kg or lb, km or miles (settings:units).
    public var units: Units = .metric
    /// The Apple Health workout this session was confirmed from (settings:watchLink), if any.
    public var watch: JSONObject? = nil

    public init(_ t: Today) {
        today = t
        title = t.title
        let day = t.warmupDay()
        let rec = t.records
        let ws = Warmup.warmupKeyed(day, content: t.content.warmup)
        func doneIds(_ list: String) -> [String] {
            guard let o = rec.object("drills:\(list)"), o.string("date") == t.day.today else { return [] }
            return o.strings("ids") ?? []
        }
        let wIds = doneIds("warmup")
        warmup = ws.isEmpty ? nil : Stage(name: "Warm-up", drills: ws.map { .init(stage: $0.drill.stage, text: $0.drill.text, dose: $0.drill.dose, key: $0.key, done: wIds.contains($0.key), flagged: $0.flagged, area: $0.area) },
                                         minutes: Warmup.warmupMinutes(day, content: t.content.warmup), doneCount: wIds.count)
        let cs = Warmup.cooldownKeyed(day, content: t.content.warmup)
        let cIds = doneIds("cooldown")
        cooldown = cs.isEmpty ? nil : Stage(name: "Cooldown", drills: cs.map { c in .init(stage: c.drill.stage, text: c.drill.text, dose: c.drill.dose, key: c.key, done: cIds.contains(c.key), area: c.area, seconds: c.seconds) },
                                            minutes: nil, doneCount: cIds.count)
        plateJump = rec.string("df_plates") == "home" ? 5 : 2.5
        let units = Units(rec)
        self.units = units

        // The draft, by lift name, over the session already saved in this slot (applyLoggedSession,
        // then applyLogDraft): going back into a saved session finds its numbers, and Save corrects
        // that record rather than writing the plan over it.
        let draft = Self.loggedRows(t) + (rec.object("logdraft:\(t.day.today):\(t.slot)")?.objects("rows") ?? [])
        let focus = t.details.string("plannedFocus")
        func list(_ s: String?) -> [Double] {
            (s ?? "").split(whereSeparator: { ",/ \u{2013}\u{2014}-".contains($0) }).compactMap { Double($0) }.filter { $0.isFinite }
        }
        // Only a lift is logged here: a run or a stretch session has its own form in the old app
        // (distance and time, guided stretching), not ported yet, so it gets no lift rows.
        lifts = (t.sessionType != "strength" ? [] : t.plannedExercises).map { e in
            let name = e.string("name") ?? ""
            let s = t.suggestion(e, focusKey: focus)
            let h = s.history.first
            var lr: [Double] = [], lw: [Double] = []
            if let h {
                let n = max(1, Int(h.sets ?? 1))
                lr = (h.repsPerSet?.isEmpty == false) ? h.repsPerSet! : (h.reps.map { Array(repeating: $0, count: n) } ?? [])
                lw = h.weight.map { Array(repeating: $0, count: max(lr.count, n)) } ?? []
            }
            let lo = e.number("repLow"), hi = e.number("repHigh")
            var sets: [SetRow] = []
            var rir: Int? = nil
            var draftBoxes: (sets: String, reps: String, weight: String)? = nil
            if let d = draft.last(where: { Today.histKey($0.string("name") ?? "") == Today.histKey(name) && !list($0.string("reps")).isEmpty }) {
                let back = Self.restored(d)
                sets = back.sets; rir = back.rir; draftBoxes = back.boxes
            } else {
                let n = Int(e.number("sets") ?? 0)
                let clamp = { (v: Double) -> Double in var v = v; if let lo, lo > 0, v < lo { v = lo }; if let hi, hi > 0, v > hi { v = hi }; return v }
                let aim = { (v: Double) -> Double in if let hi, hi > 0, v < hi { return v + 1 }; return v }
                if !lr.isEmpty {
                    // initSetTicks: a lift with history shows last time's weights (the ghost is
                    // last time, the reps one more up to the top of the range).
                    sets = (0..<(n > 0 ? n : lr.count)).map { i in SetRow(reps: clamp(aim(lr[min(i, lr.count - 1)])), weight: lw.isEmpty ? nil : lw[min(i, lw.count - 1)], done: false) }
                    // A test the plan added (TestDue) aims at its own weight, not last time's.
                    if e.bool("isTest") == true, let kg = e.number("coachKg") { for j in sets.indices { sets[j].weight = kg } }
                    // A lift Train shows "lighter for injury" starts at that lighter weight, as Train says.
                    else if s.injuryLighter, let kg = s.pg.weight { for j in sets.indices { sets[j].weight = kg } }
                } else if let lo {
                    // No history: the boxes as prefillPlanned fills them (plannedFillFor): the
                    // plan's coachKg, else the bare bar (startingLoadFor).
                    let w = e.number("coachKg") ?? Self.startingLoad(name, content: t.content)
                    sets = (0..<max(1, n)).map { _ in SetRow(reps: lo, weight: w, done: false) }
                }
                // In lb, what is planned goes on a weight the plates make.
                if units.lb { for j in sets.indices { sets[j].weight = sets[j].weight.map(units.liftKg) } }
            }
            let id = e.string("exerciseId") ?? t.content.guess(name)?.exerciseId
            let eq = t.content.library[id]?.equipment ?? []
            var lift = Lift(name: name, exercise: e, repLow: lo, repHigh: hi, sets: sets, lastReps: lr, lastWeight: lw, rir: rir,
                            isBarbell: eq.isEmpty || eq.contains("barbell"), planName: name, draftBoxes: draftBoxes, restoredSets: draftBoxes == nil ? nil : sets)
            lift.units = units
            lift.target = s.pg.weight ?? e.number("coachKg")
            if let hk = Self.history(name, t)?.weight, hk.count > 1, hk.count == lr.count, Set(hk).count > 1 { lift.lastSetKg = hk }
            return lift
        }
        // A lift in the saved session (or the draft) that the plan does not hold: its own row after
        // the plan's, so going back into the session finds every lift and Save keeps them all.
        var extra: [(name: String, row: JSONObject, saved: JSONObject?)] = []
        if t.sessionType == "strength" {
            var seen = Set(lifts.map { Today.histKey($0.name) })
            let saved = t.loggedKey.flatMap { rec.object($0)?.objects("exercises") } ?? []
            for d in draft.reversed() {
                let name = (d.string("name") ?? "").trimmingCharacters(in: .whitespaces), k = Today.histKey(name)
                guard !name.isEmpty, !seen.contains(k), !list(d.string("reps")).isEmpty else { continue }
                seen.insert(k)
                let ex = saved.last { Today.histKey($0.string("name") ?? "") == k }
                extra.insert((name, d, ex), at: 0)
            }
        }
        for x in extra { lifts.append(seededLift(x.name, row: x.row, saved: x.saved)) }
        // Confirmed from the watch: the session was done, so every set starts ticked and Save
        // writes it over the watch's times (WatchMatch). Not for a correction: that session is
        // already saved with its own times.
        watch = t.editKey == nil ? WatchMatch.link(for: t) : nil
        if watch != nil {
            for i in lifts.indices where lifts[i].draftBoxes == nil { for j in lifts[i].sets.indices { lifts[i].sets[j].done = true } }
        }
    }

    /// applyLoggedSession: a saved lift session's lifts as the boxes it puts back (sets, reps per
    /// set or reps, weight per set or weight), in the draft's shape.
    static func loggedRows(_ t: Today) -> [JSONObject] {
        guard t.sessionType == "strength", let k = t.loggedKey, let s = t.records.object(k) else { return [] }
        func truthy(_ v: JSONValue?) -> Bool { v?.jsTruthy ?? false }
        func text(_ v: JSONValue?) -> String { v.map { $0.lenientNumber.map(JS.str) ?? $0.string ?? "" } ?? "" }
        return (s.objects("exercises") ?? []).map { ex in
            let rps = ex["repsPerSet"]?.array ?? [], wps = ex["weightPerSet"]?.array ?? []
            let reps = !rps.isEmpty ? rps.map { text($0) }.joined(separator: ",") : (truthy(ex["reps"]) ? text(ex["reps"]) : "")
            let weight = truthy(ex["weight"]) || !wps.isEmpty ? (!wps.isEmpty ? wps.map { text($0) }.joined(separator: ",") : text(ex["weight"])) : ""
            var row = JSONObject([("name", .string(ex.string("name") ?? "")), ("sets", .string(truthy(ex["sets"]) ? text(ex["sets"]) : "")),
                                  ("reps", .string(reps)), ("weight", .string(weight))])
            // The effort's reps in reserve and the drop and failure sets, so a correction keeps them.
            if let r = ex.object("effort")?.number("rir") { row["rir"] = .string(JS.str(r)) }
            if let st = ex.string("setTypes"), !st.isEmpty { row["setTypes"] = .string(st) }
            return row
        }
    }

    /// A draft row (or a saved lift as loggedRows reads it) as ticked sets, its reps in reserve and
    /// the three boxes it held.
    static func restored(_ d: JSONObject) -> (sets: [SetRow], rir: Int?, boxes: (sets: String, reps: String, weight: String)) {
        func list(_ s: String?) -> [Double] {
            (s ?? "").split(whereSeparator: { ",/ \u{2013}\u{2014}-".contains($0) }).compactMap { Double($0) }.filter { $0.isFinite }
        }
        let r = list(d.string("reps")), w = list(d.string("weight"))
        let n = max(r.count, Int(d.string("sets") ?? "") ?? 0)
        // "n,n,f" as the sheet writes it, or "nnf" as older saves hold it.
        let rawTypes = d.string("setTypes") ?? ""
        let types: [String] = rawTypes.contains(",") ? rawTypes.split(separator: ",").map(String.init) : rawTypes.map { String($0) }
        let sets: [SetRow] = (0..<max(1, n)).map { i in
            let ty: String? = i < types.count && (types[i] == "d" || types[i] == "f") ? types[i] : nil
            return SetRow(reps: r.isEmpty ? nil : r[min(i, r.count - 1)], weight: w.isEmpty ? nil : w[min(i, w.count - 1)], done: true, type: ty)
        }
        return (sets, d.string("rir").flatMap { Int($0) }, (d.string("sets") ?? "", d.string("reps") ?? "", d.string("weight") ?? ""))
    }

    /// A lift the plan does not hold, from its saved or draft row: the saved lift's own tags and
    /// id, its sets ticked as saved, last time from the sessions before.
    func seededLift(_ name: String, row d: JSONObject, saved: JSONObject?) -> Lift {
        var l = newLift(name)
        let back = Self.restored(d)
        if let ex = saved {
            // The saved lift's own area, movement and id (a lift renamed or tagged by hand keeps them).
            for k in ["exerciseId", "area", "secondaryArea", "movement"] { if let v = ex[k], !v.isNull, v.lenientString != "" { l.exercise[k] = v } }
            if let id = ex.string("exerciseId"), let eq = today.content.library[id]?.equipment { l.isBarbell = eq.isEmpty || eq.contains("barbell") }
        }
        let reps = back.sets.compactMap(\.reps)
        if let lo = reps.min(), let hi = reps.max(), lo > 0 { l.repLow = lo; l.repHigh = hi }
        l.sets = back.sets; l.rir = back.rir
        l.draftBoxes = back.boxes; l.restoredSets = back.sets
        return l
    }

    /// BARE_IMPLEMENT_KG: what the empty implement weighs.
    static let bareImplementKg: [String: Double] = ["barbell": 20, "trap_bar": 25, "ez_bar": 10]
    /// startingLoadFor with no history: the bare bar of the lift's first listed implement that has one.
    public static func startingLoad(_ name: String, content: EngineContent) -> Double? {
        guard let id = content.guess(name)?.exerciseId, let eq = content.library[id]?.equipment else { return nil }
        for k in eq { if let kg = bareImplementKg[k] { return kg } }
        return nil
    }

    // MARK: the lift's own actions (the old app's "+ Add set" and its ⋯ menu)

    /// + Add set: another set like the last, not done.
    public mutating func addSet(lift li: Int) {
        guard lifts.indices.contains(li), let last = lifts[li].sets.last else { return }
        lifts[li].sets.append(SetRow(reps: last.reps, weight: last.weight, done: false))
    }
    /// Same as set 1: every set not yet done takes set 1's reps and weight.
    public mutating func sameAsFirst(lift li: Int) {
        guard lifts.indices.contains(li), let first = lifts[li].sets.first else { return }
        for j in lifts[li].sets.indices.dropFirst() where !lifts[li].sets[j].done {
            lifts[li].sets[j].reps = first.reps; lifts[li].sets[j].weight = first.weight
        }
    }
    /// Hold to log (logTodayAsPlanned): every work set as it stands, done.
    public mutating func allDone() {
        for i in lifts.indices { for j in lifts[i].sets.indices where !lifts[i].sets[j].warm { lifts[i].sets[j].done = true } }
    }

    // MARK: the lift's ⋯ menu

    /// RAMP_UP_SETS by the work they lead into, lightest first (rampUpSets).
    public static func rampUpSets(_ workKg: Double, reps: Double?, jump: Double) -> [(kg: Double, reps: Double)] {
        let r = (reps ?? 0) > 0 ? reps! : 8
        let plan: [(Double, Double)] = r >= 8 ? [(0.5, 8), (0.75, 4)] : r <= 5 ? [(0.4, 5), (0.6, 3), (0.8, 2), (0.9, 1)] : [(0.4, 8), (0.6, 5), (0.8, 3)]
        return plan.map { (max(20, JS.round(workKg * $0.0 / jump) * jump), $0.1) }
    }
    /// Add warm-up sets is offered on the first lift, before any set is done, with a set at 40 kg or more.
    public func canWarm(lift li: Int) -> Bool {
        guard li == 0, lifts.indices.contains(li) else { return false }
        let s = lifts[li].sets
        return !s.contains { $0.warm } && !s.contains { $0.done } && s.contains { ($0.weight ?? 0) >= 40 }
    }
    public mutating func addWarmupSets(lift li: Int) {
        guard canWarm(lift: li), let first = lifts[li].sets.first(where: { !$0.warm }), let w = first.weight else { return }
        let ramp = Self.rampUpSets(w, reps: first.reps, jump: plateJump).map { SetRow(reps: $0.reps, weight: units.liftKg($0.kg), done: false, warm: true) }
        lifts[li].sets.insert(contentsOf: ramp, at: 0)
    }
    /// The set type menu: n Normal, w Warm-up, d Drop set, f Failure.
    public mutating func setType(lift li: Int, set si: Int, _ t: String) {
        guard lifts.indices.contains(li), lifts[li].sets.indices.contains(si) else { return }
        lifts[li].sets[si].warm = t == "w"
        lifts[li].sets[si].type = t == "d" || t == "f" ? t : nil
    }
    /// The work-set number of each row (-1 for a warm-up set).
    public func workIndex(lift li: Int) -> [Int] {
        var n = 0
        return lifts[li].sets.map { $0.warm ? -1 : { defer { n += 1 }; return n }() }
    }
    /// Superset with next / Unpair superset (lfPairs): after a set of the first, the next set is
    /// the second's; the rest comes after the second.
    public var pairs: [String: (to: String, role: String)] = [:]
    public func pairOf(lift li: Int) -> String? { lifts.indices.contains(li) ? pairs[lifts[li].name]?.to : nil }
    public func canPair(lift li: Int) -> Bool { li + 1 < lifts.count }
    /// Gives the toast, when there is one.
    public mutating func toggleSuperset(lift li: Int) -> String? {
        guard lifts.indices.contains(li) else { return nil }
        let me = lifts[li].name
        if let o = pairs[me]?.to { pairs[me] = nil; pairs[o] = nil; return nil }
        guard canPair(lift: li) else { return nil }
        let nx = lifts[li + 1].name
        pairs[me] = (nx, "a"); pairs[nx] = (me, "b")
        return "Paired with \(nx)"
    }
    /// After a set of lift `li`: where the next set is, by the superset pairing.
    public func nextAfter(lift li: Int) -> (lift: Int, set: Int)? {
        if let p = pairs[lifts[li].name], let j = lifts.firstIndex(where: { $0.name == p.to }),
           let s = lifts[j].sets.firstIndex(where: { !$0.done }) { return (j, s) }
        return next
    }
    /// Rest after a set of `li`: none between the two halves of a superset (after the first).
    public func restsAfter(lift li: Int) -> Bool { pairs[lifts[li].name]?.role != "a" }
    /// Remove lift. Gives back the lift and where it was, for Undo.
    public mutating func removeLift(_ li: Int) -> Lift? {
        guard lifts.indices.contains(li) else { return nil }
        let l = lifts.remove(at: li)
        if let o = pairs[l.name]?.to { pairs[l.name] = nil; pairs[o] = nil }
        return l
    }
    public mutating func insertLift(_ l: Lift, at i: Int) { lifts.insert(l, at: min(i, lifts.count)) }
    /// A lift by name, the way a new row opens: last time's sets, else the bare bar at the plan's reps.
    public func newLift(_ name: String, like old: Lift? = nil) -> Lift {
        let id = today.content.guess(name)?.exerciseId
        let lib = today.content.library[id]
        var e = JSONObject([("name", .string(name))])
        if let id { e["exerciseId"] = .string(id) }
        if let a = lib?.area { e["area"] = .string(a) }
        if let a = lib?.secondaryArea { e["secondaryArea"] = .string(a) }
        if let m = lib?.movement { e["movement"] = .string(m) }
        let n = old.map { max(1, $0.sets.filter { !$0.warm }.count) } ?? 3
        let lo = old?.repLow ?? 8, hi = old?.repHigh ?? 12
        e["sets"] = .number(Double(n)); e["repLow"] = .number(lo); e["repHigh"] = .number(hi)
        let h = Self.history(name, today)
        let sets: [SetRow] = (0..<n).map { i in
            if let h { return SetRow(reps: h.reps[min(i, h.reps.count - 1)], weight: h.weight.isEmpty ? nil : h.weight[min(i, h.weight.count - 1)], done: false) }
            return SetRow(reps: lo, weight: Self.startingLoad(name, content: today.content), done: false)
        }
        let eq = lib?.equipment ?? []
        var l = Lift(name: name, exercise: e, repLow: lo, repHigh: hi, sets: units.lb ? sets.map { var x = $0; x.weight = x.weight.map(units.liftKg); return x } : sets,
                     lastReps: h?.reps ?? [], lastWeight: h?.weight ?? [], rir: nil, isBarbell: eq.isEmpty || eq.contains("barbell"))
        l.units = units
        return l
    }
    /// Last time's sets of a lift by name, from the logged sessions.
    static func history(_ name: String, _ t: Today) -> (reps: [Double], weight: [Double])? {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        let list = t.records.keys(prefix: "training:").compactMap { t.records.object($0) }
            .filter { $0.string("type") == "strength" && ($0.string("date") ?? "") < t.day.today }
            .sorted { ($0.string("date") ?? "", $0.number("timestamp") ?? 0) > ($1.string("date") ?? "", $1.number("timestamp") ?? 0) }
        for s in list {
            guard let e = s.objects("exercises")?.first(where: { ($0.string("name") ?? "").trimmingCharacters(in: .whitespaces).lowercased() == key }) else { continue }
            let n = max(1, Int(e.number("sets") ?? 1))
            let reps = e["repsPerSet"]?.array?.compactMap(\.lenientNumber) ?? Array(repeating: e.number("reps") ?? 0, count: n)
            let w = e["weightPerSet"]?.array?.compactMap(\.lenientNumber) ?? (e.number("weight").map { Array(repeating: $0, count: n) } ?? [])
            return (reps.isEmpty ? [0] : reps, w)
        }
        return nil
    }
    /// Swap lift's list (__s3swap): up to eight library exercises for the same area, main lifts for
    /// a main lift, otherwise anything but the main, power, drill and progression kinds; the same
    /// movement, a higher hypertrophy tier and a pin rank first.
    public struct Alternative: Equatable { public var id: String, name: String, sub: String }
    public func alternatives(lift li: Int) -> (lead: String, list: [Alternative]) {
        guard lifts.indices.contains(li) else { return ("", []) }
        let C = today.content
        let lib = C.planLibraries["EXERCISE_LIBRARY"]
        let name = lifts[li].name
        let cur = C.guess(name)?.exerciseId
        let ce = cur.map { lib[$0] }
        let area = lifts[li].exercise.string("area") ?? ce?["area"].str ?? ""
        let excl = ["main_strength", "power", "running_drill"]
        let mainLike = ce.map { excl.contains($0["category"].text) } ?? false
        let pinned = Set(today.records["settings:pinnedExercises"]?.array?.compactMap(\.string) ?? [])
        let rank = ["S": 4, "A": 3, "B": 2, "C": 1]
        func score(_ id: String) -> Int {
            let e = lib[id]
            return (ce != nil && e["movement"].text == ce!["movement"].text ? 2 : 0) + (rank[e["hypertrophyTier"].text] ?? 0) + (pinned.contains(id) ? 5 : 0)
        }
        var ids = C.libraryOrder.filter { id in
            let e = lib[id]
            if id == cur || e["area"].text != area { return false }
            return mainLike ? e["category"].text == ce!["category"].text : (!excl.contains(e["category"].text) && e["category"].text != "calisthenics_progression")
        }
        ids = stableSortDesc(ids, score)
        let areaName = C.planConstants["BODY_AREAS"][area].str ?? C.planLibraries["BODY_AREAS"][area].str ?? area
        let lead = ce != nil ? "Instead of \(ce!["name"].text) (\(areaName))." : "Pick another exercise for this slot."
        return (lead, ids.prefix(8).map { id in
            let e = lib[id]
            let eq = e["equipment"].arr.map { $0.text }.joined(separator: ", ").replacingOccurrences(of: "_", with: " ")
            let sg = e["subGroups"].arr.map { $0.text }
            return Alternative(id: id, name: e["name"].text, sub: eq + (sg.isEmpty ? "" : " \u{00B7} " + sg.joined(separator: ", ")))
        })
    }
    func stableSortDesc(_ a: [String], _ f: (String) -> Int) -> [String] {
        a.enumerated().sorted { let x = f($0.element), y = f($1.element); return x != y ? x > y : $0.offset < $1.offset }.map(\.element)
    }
    /// Add a lift's list: every library lift, by name.
    public var liftNames: [String] {
        let lib = today.content.planLibraries["EXERCISE_LIBRARY"]
        return today.content.libraryOrder.map { lib[$0]["name"].text }.filter { !$0.isEmpty }
    }
    public mutating func addLift(_ name: String) { lifts.append(newLift(name)) }

    /// Swap lift: the new lift takes the old one's place and its number of sets.
    public mutating func swapLift(_ li: Int, to name: String) {
        guard lifts.indices.contains(li) else { return }
        let old = lifts[li]
        lifts[li] = newLift(name, like: old)
        lifts[li].planName = old.planName
        if let o = pairs[old.name] { pairs[old.name] = nil; pairs[name] = o; pairs[o.to] = (name, o.role == "a" ? "b" : "a") }
    }

    /// A row swiped away (never the last set). Gives back the set, for Undo.
    public mutating func deleteSet(lift li: Int, set si: Int) -> SetRow? {
        guard lifts.indices.contains(li), lifts[li].sets.count > 1, lifts[li].sets.indices.contains(si) else { return nil }
        return lifts[li].sets.remove(at: si)
    }
    public mutating func insertSet(_ x: SetRow, lift li: Int, at si: Int) {
        guard lifts.indices.contains(li) else { return }
        lifts[li].sets.insert(x, at: min(si, lifts[li].sets.count))
    }
    /// lfRound: to the plate jump, never under the 20 kg bar.
    /// In lb: to the nearest 5 lb, never under the 45 lb bar.
    public func roundKg(_ kg: Double) -> Double {
        units.lb ? max(units.kg(45), units.liftKg(kg)) : max(20, (kg / plateJump).rounded() * plateJump)
    }
    /// "Felt easy. +2.5 kg next time?" → Yes: nextkg:<lift>, read by the lift's next session.
    public func nextKg(lift li: Int, today: String) -> (key: String, value: JSONValue?, kg: Double)? {
        guard lifts.indices.contains(li), lifts[li].feltEasy(jump: plateJump) != nil, let w = lifts[li].sets.last?.weight else { return nil }
        let kg = roundKg(w + units.jumpKg(plateJump))
        let key = "nextkg:" + lifts[li].name.trimmingCharacters(in: .whitespaces).lowercased()
        return (key, .object(JSONObject([("kg", .number(JSONNumber(kg))), ("date", .string(today))])), kg)
    }

    public var totalSets: Int { lifts.reduce(0) { $0 + $1.sets.filter { !$0.warm }.count } }
    public var doneSets: Int { lifts.reduce(0) { $0 + $1.sets.filter { $0.done && !$0.warm }.count } }
    /// The next set to log: the first lift with a set not done.
    public func nextSet(lift li: Int) -> Int? { lifts.indices.contains(li) ? lifts[li].sets.firstIndex { !$0.done } : nil }
    /// The card after a finished lift: the next lift with a set to do, then an earlier one left
    /// open, else the whole session's (one past the last).
    public func liftAfter(_ li: Int) -> Int {
        let open = lifts.indices.filter { $0 != li && nextSet(lift: $0) != nil }
        return open.first { $0 > li } ?? open.first ?? lifts.count
    }
    public var next: (lift: Int, set: Int)? {
        for (i, l) in lifts.enumerated() { if let s = l.sets.firstIndex(where: { !$0.done }) { return (i, s) } }
        return nil
    }
    /// "4 of 13 sets · Medicine Ball Rotational Throw"
    public var progressLine: String {
        "\(doneSets) of \(totalSets) sets" + (next.map { " \u{00B7} " + lifts[$0.lift].name } ?? "")
    }

    // MARK: changes, as records to write

    /// A tick on a warm-up or cool-down row (setDrillsDone + writeDrillLog): drills:<list> keeps
    /// today's ticked keys with the area and seconds each credits, and warmupLog:<date> or
    /// postMobilityLog:<date> says which areas were worked; the cool-down counts its seconds.
    public static func toggleDrill(_ d: Drill, list: String, stage: Stage, records: RecordBag, today: String) -> [RecordWrite] {
        var o = records.object("drills:\(list)") ?? JSONObject()
        if o.string("date") != today { o = JSONObject() }
        var ids = o.strings("ids") ?? []
        if let i = ids.firstIndex(of: d.key) { ids.remove(at: i) } else { ids.append(d.key) }
        var areas = o.object("areas") ?? JSONObject(), secs = o.object("secs") ?? JSONObject()
        for x in stage.drills {
            if let a = x.area, !a.isEmpty { areas[x.key] = .string(a) }
            secs[x.key] = .number(x.seconds)
        }
        o["date"] = .string(today)
        o["ids"] = .array(ids.map { .string($0) })
        o["areas"] = .object(areas)
        o["secs"] = .object(secs)
        let count = list == "cooldown"
        var worked: [String] = [], byArea = JSONObject()
        for k in ids {
            guard let a = areas.string(k), !a.isEmpty else { continue }
            if !worked.contains(a) { worked.append(a); byArea[a] = .number(0) }
            if count { byArea[a] = .number((byArea.number(a) ?? 0) + (secs.number(k) ?? 0)) }
        }
        let logKey = (list == "cooldown" ? "postMobilityLog:" : "warmupLog:") + today
        return [("drills:\(list)", .object(o)),
                (logKey, .object(JSONObject([("date", .string(today)), ("areas", .array(worked.map { .string($0) })), ("secondsByArea", .object(byArea))])))]
    }

}

/* The card after a lift's last set (lfLiftSummary): which lift of how many, sets, what was moved
   (reps for a lift with no weight) and the change on last time, one bar a set with last time's
   set as a dashed line, and the next lift. It goes by itself after 4.5 s, or on a tap. */
public struct LiftSummary: Equatable {
    public struct Bar: Equatable { public var value: Double, last: Double?, label: String }
    public var kicker: String
    public var name: String
    public var sets: String
    public var moved: String
    public var movedLabel: String
    public var vsLast: String
    public var bars: [Bar]
    public var top: Double
    public var caption: String?
    public var button: String
    /// The one line the finished lift's card keeps ("4×5 · +2.5 kg vs last").
    public var line: String

    /// Nil until every set of the lift is done.
    public init?(_ sheet: LogSheet, lift li: Int) {
        let l = sheet.lifts[li]
        guard !l.sets.isEmpty, l.sets.allSatisfy(\.done) else { return nil }
        let work = l.sets
        let byReps = !work.contains { ($0.weight ?? 0) > 0 }
        func amt(_ w: Double?, _ r: Double?) -> Double { byReps ? (r ?? 0) : (w ?? 0) * (r ?? 0) }
        let vol = work.reduce(0) { $0 + amt($1.weight, $1.reps) }
        func lastAt(_ i: Int) -> Double? {
            let r = i < l.lastReps.count ? l.lastReps[i] : nil
            let w = l.lastWeight.isEmpty ? nil : l.lastWeight[min(i, l.lastWeight.count - 1)]
            guard let r, byReps || w != nil else { return nil }
            return amt(w, r)
        }
        let pv = work.indices.reduce(0) { $0 + (lastAt($1) ?? 0) }
        let dv: Double? = pv != 0 ? vol - pv : nil
        bars = work.enumerated().map { i, x in
            Bar(value: amt(x.weight, x.reps), last: lastAt(i),
                label: (!byReps && x.weight != nil ? sheet.units.weightNumber(x.weight!) + "\u{00D7}" : "") + JS.str(x.reps ?? 0))
        }
        top = max(1, bars.map { max($0.value, $0.last ?? 0) }.max() ?? 1) * 1.08
        kicker = "Lift \(li + 1) of \(sheet.lifts.count) done"
        name = l.name
        sets = String(work.count)
        // The volume in your unit (kg or lb × reps); the line is written in kg and read in yours.
        let u = sheet.units, inW = { (v: Double) -> Double in byReps ? v : u.shownWeight(v) }
        moved = groupedNumber(JS.round(inW(vol)))
        movedLabel = u.text(byReps ? "Reps" : "Kg moved")
        let vsKg = dv.map { ($0 >= 0 ? "+" : "\u{2212}") + groupedNumber(abs(JS.round($0))) } ?? "\u{2013}"
        vsLast = dv.map { ($0 >= 0 ? "+" : "\u{2212}") + groupedNumber(abs(JS.round(inW($0)))) } ?? "\u{2013}"
        caption = bars.contains { $0.last != nil } ? "One bar per set. The dashed line is last time." : nil
        let nextName = sheet.lifts[(li + 1)...].first { $0.sets.contains { !$0.done } }?.name
        button = nextName.map { "Next \u{00B7} " + $0 } ?? "Done"
        line = u.text(Self.resultLine(l, byReps: byReps, volumeDelta: dv, vsLast: vsKg))
    }
}

extension LiftSummary {
    /// "4×5 · +2.5 kg vs last": the sets (sets × reps when every set has the same reps), then the
    /// top weight against last time's; without a weight change, the volume's; with no last time,
    /// the top weight.
    static func resultLine(_ l: LogSheet.Lift, byReps: Bool, volumeDelta: Double?, vsLast: String) -> String {
        let work = l.sets
        let reps = work.compactMap(\.reps)
        var shape = "\(work.count) sets"
        if reps.count == work.count, let r0 = reps.first, reps.allSatisfy({ $0 == r0 }) { shape = "\(work.count)\u{00D7}\(JS.str(r0))" }
        let top = work.compactMap(\.weight).max() ?? 0
        let lastTop = l.lastWeight.max() ?? 0
        var delta: String? = nil
        if !byReps, lastTop > 0, top > 0, top != lastTop {
            let d = top - lastTop
            delta = (d > 0 ? "+" : "\u{2212}") + JS.str(JS.round(abs(d) * 100) / 100) + " kg vs last"
        }
        if delta == nil, let dv = volumeDelta {
            delta = dv == 0 ? "same as last" : vsLast + (byReps ? " reps vs last" : " kg moved vs last")
        }
        if delta == nil, !byReps, top > 0 { delta = JS.str(JS.round(top * 100) / 100) + " kg" }
        return [shape, delta].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }
}

extension LogSheet {
    /// A lift whose done sets beat its best before `day` (keeps the full card after its last set).
    public static func liftSetBest(_ l: Lift, records: RecordBag, before day: String) -> Bool {
        let best = bestKg(l.name, records: records, before: day)
        return l.sets.contains { $0.done && !$0.warm && isNewBest(weight: $0.weight, best: best) }
    }
    /// Changing one set's kg or reps fills every later set of the lift not yet ticked (warm-up
    /// sets keep their own).
    public mutating func setValue(lift li: Int, set si: Int, field: String, _ v: Double?) {
        guard lifts.indices.contains(li), lifts[li].sets.indices.contains(si) else { return }
        let isKg = field == "kg"
        let warm = lifts[li].sets[si].warm
        for j in lifts[li].sets.indices where j == si || (j > si && !lifts[li].sets[j].done && lifts[li].sets[j].warm == warm) {
            if isKg { lifts[li].sets[j].weight = v } else { lifts[li].sets[j].reps = v }
        }
    }
    /// The kg wheel for a lift: by the plate jump, from 0 to well past the heaviest set.
    public func kgWheel(lift li: Int) -> Wheel {
        let weights = lifts.indices.contains(li) ? lifts[li].sets.compactMap(\.weight) : []
        return units.liftWheel(weightsKg: weights, plateJump: plateJump)
    }

    /// The best load logged for a lift before `day` (loadExerciseHistory's bestBefore carried to
    /// the last session: the heaviest exercise weight in any earlier strength session), 0 when
    /// there is none. Names match as the web's exHistKey does: trimmed, lower case.
    public static func bestKg(_ name: String, records: RecordBag, before day: String) -> Double {
        let k = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !k.isEmpty else { return 0 }
        var best = 0.0
        for s in Readings.sessions(records) where s.type == "strength" && s.date < day {
            for ex in s.exercises ?? [] where (ex.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == k {
                guard (ex.weight ?? 0) != 0 || (ex.reps ?? 0) != 0 || !(ex.repsPerSet ?? []).isEmpty else { continue }
                best = max(best, ex.weight ?? 0)
            }
        }
        return best
    }
    /// A set just ticked is a new best when there is a best to beat and its weight is over it.
    public static func isNewBest(weight: Double?, best: Double) -> Bool { best > 0 && (weight ?? 0) > best }
}
