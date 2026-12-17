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

        /// "4 sets · Aim 3–6 reps at 107.5 kg ↑ +2.5 vs last"
        public var aim: String {
            let wk = sets.first
            var delta = ""
            if let w = wk?.weight, let l0 = lastWeight.first {
                let d = JS.round((w - l0) * 100) / 100
                delta = d > 0 ? " \u{2191} +\(JS.str(d)) vs last" : d < 0 ? " \u{2193} \(JS.str(d)) vs last" : ""
            }
            var aimTxt = ""
            if let lo = repLow, lo > 0, let hi = repHigh, hi > 0 {
                let r = lo == hi ? JS.str(lo) : "\(JS.str(lo))\u{2013}\(JS.str(hi))"
                aimTxt = "Aim \(r) reps" + (wk?.weight != nil ? " at \(JS.str(wk!.weight!)) kg\(delta)" : (lastReps.isEmpty ? " \u{00B7} start light" : ""))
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
            if !lastWeight.isEmpty { return "last \(JS.str(lastWeight[min(i, lastWeight.count - 1)])) kg" }
            if i < lastReps.count { return "last \(JS.str(lastReps[i])) reps" }
            return nil
        }
        /// "20 kg bar + 25 + 15 + 2.5 + 1.25 each side", for the next set (or the last).
        public func plates(min plate: Double) -> String? {
            guard isBarbell, let ref = (sets.first { !$0.done } ?? sets.last), let kg = ref.weight else { return nil }
            var side = (kg - 20) / 2, out: [String] = []
            if side > 0 { for p in [25, 20, 15, 10, 5, 2.5, 1.25] where p >= plate { while side >= p - 1e-9 { out.append(JS.str(p)); side -= p } } }
            return out.isEmpty ? (kg > 0 && kg <= 20 ? "Bar only" : nil) : "20 kg bar + " + out.joined(separator: " + ") + " each side"
        }
        public var lastDone: Int? { sets.lastIndex { $0.done } }
        /// "Felt easy. +2.5 kg next time?": every set done, the last with 2 or more in reserve.
        public func feltEasy(jump: Double) -> String? {
            guard let r = rir, r >= 2, !sets.isEmpty, sets.allSatisfy(\.done), let w = sets.last?.weight, w > 0 else { return nil }
            return "Felt easy. +\(JS.str(jump)) kg next time?"
        }
    }

    public let today: Today
    public var title: String
    public var warmup: Stage?
    public var cooldown: Stage?
    public var lifts: [Lift]
    public var plateJump: Double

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

        // The draft, by lift name.
        let draft = rec.object("logdraft:\(t.day.today):\(t.slot)")?.objects("rows") ?? []
        let focus = t.details.string("plannedFocus")
        func list(_ s: String?) -> [Double] {
            (s ?? "").split(whereSeparator: { ",/ \u{2013}\u{2014}-".contains($0) }).compactMap { Double($0) }.filter { $0.isFinite }
        }
        lifts = t.plannedExercises.map { e in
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
            if let d = draft.first(where: { $0.string("name") == name }), !list(d.string("reps")).isEmpty {
                let r = list(d.string("reps")), w = list(d.string("weight"))
                let n = max(r.count, Int(d.string("sets") ?? "") ?? 0)
                sets = (0..<max(1, n)).map { i in SetRow(reps: r[min(i, r.count - 1)], weight: w.isEmpty ? nil : w[min(i, w.count - 1)], done: true) }
                rir = d.string("rir").flatMap { Int($0) }
            } else {
                let n = Int(e.number("sets") ?? 0)
                let clamp = { (v: Double) -> Double in var v = v; if let lo, lo > 0, v < lo { v = lo }; if let hi, hi > 0, v > hi { v = hi }; return v }
                let aim = { (v: Double) -> Double in if let hi, hi > 0, v < hi { return v + 1 }; return v }
                if !lr.isEmpty {
                    // initSetTicks: a lift with history shows last time's weights (the ghost is
                    // last time, the reps one more up to the top of the range).
                    sets = (0..<(n > 0 ? n : lr.count)).map { i in SetRow(reps: clamp(aim(lr[min(i, lr.count - 1)])), weight: lw.isEmpty ? nil : lw[min(i, lw.count - 1)], done: false) }
                } else if let lo {
                    // No history: the boxes as prefillPlanned fills them (plannedFillFor): the
                    // plan's coachKg, else the bare bar (startingLoadFor).
                    let w = e.number("coachKg") ?? Self.startingLoad(name, content: t.content)
                    sets = (0..<max(1, n)).map { _ in SetRow(reps: lo, weight: w, done: false) }
                }
            }
            let id = e.string("exerciseId") ?? t.content.guess(name)?.exerciseId
            let eq = t.content.library[id]?.equipment ?? []
            return Lift(name: name, exercise: e, repLow: lo, repHigh: hi, sets: sets, lastReps: lr, lastWeight: lw, rir: rir,
                        isBarbell: eq.isEmpty || eq.contains("barbell"))
        }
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
    public func roundKg(_ kg: Double) -> Double { max(20, (kg / plateJump).rounded() * plateJump) }
    /// "Felt easy. +2.5 kg next time?" → Yes: nextkg:<lift>, read by the lift's next session.
    public func nextKg(lift li: Int, today: String) -> (key: String, value: JSONValue?, kg: Double)? {
        guard lifts.indices.contains(li), lifts[li].feltEasy(jump: plateJump) != nil, let w = lifts[li].sets.last?.weight else { return nil }
        let kg = roundKg(w + plateJump)
        let key = "nextkg:" + lifts[li].name.trimmingCharacters(in: .whitespaces).lowercased()
        return (key, .object(JSONObject([("kg", .number(JSONNumber(kg))), ("date", .string(today))])), kg)
    }

    public var totalSets: Int { lifts.reduce(0) { $0 + $1.sets.count } }
    public var doneSets: Int { lifts.reduce(0) { $0 + $1.sets.filter(\.done).count } }
    /// The next set to log: the first lift with a set not done.
    public var next: (lift: Int, set: Int)? {
        for (i, l) in lifts.enumerated() { if let s = l.sets.firstIndex(where: { !$0.done }) { return (i, s) } }
        return nil
    }
    /// "4 of 13 sets · Medicine Ball Rotational Throw"
    public var progressLine: String {
        "\(doneSets) of \(totalSets) sets" + (next.map { " \u{00B7} " + lifts[$0.lift].name } ?? "")
    }

    // MARK: changes, as records to write

    /// logging:<date> on the first set, and the draft with the lifts as they stand.
    public func draftRecords(nowMs: Double) -> [(key: String, value: JSONValue?)] {
        let t = today.day.today
        var out: [(String, JSONValue?)] = []
        if today.startedAtMs == nil { out.append(("logging:\(t)", .object(JSONObject([("at", .number(nowMs))])))) }
        let rows: [JSONValue] = lifts.compactMap { l in
            let done = l.sets.filter(\.done)
            guard !done.isEmpty else { return nil }
            let reps = done.map { JS.str($0.reps ?? 0) }.joined(separator: ",")
            let w = done.allSatisfy { $0.weight == nil } ? "" : done.map { JS.str($0.weight ?? 0) }.joined(separator: ",")
            return .object(JSONObject([("name", .string(l.name)), ("sets", .string(String(done.count))), ("reps", .string(reps)),
                                       ("weight", .string(w)), ("fail", .string("")), ("rir", .string(l.rir.map(String.init) ?? ""))]))
        }
        out.append(("logdraft:\(t):\(today.slot)", .object(JSONObject([("rows", .array(rows)), ("runMin", .string(""))]))))
        return out
    }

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

    /// Save: the training record (nil when no set was done), and the day's draft and start cleared.
    /// `morningScore`: the score this morning carried (sr.shown), kept with the session.
    public func saveRecords(nowMs: Double, morningScore: Double? = nil) -> [(key: String, value: JSONValue?)] {
        let t = today.day.today
        let clear: [(String, JSONValue?)] = [("logging:\(t)", nil), ("logdraft:\(t):\(today.slot)", nil)]
        var exercises: [JSONValue] = []
        var total = 0.0
        let split = (primary: 1.0, secondary: 0.5)   // VOLUME_SPLIT
        for l in lifts {
            let done = l.sets.filter(\.done)
            guard !done.isEmpty else { continue }
            let reps = done.map { $0.reps ?? 0 }, ws = done.compactMap(\.weight)
            let repsPerSet: [Double]? = reps.count > 1 ? reps : nil
            let repsAvg = reps.count > 1 ? JS.round(reps.reduce(0, +) / Double(reps.count) * 10) / 10 : reps[0]
            let e = l.exercise
            // A RESULT IS NOT A WEIGHT: a jump or a throw keeps its number as `result` and moves no tonnage.
            let id = e.string("exerciseId") ?? today.content.guess(l.name)?.exerciseId
            let resultUnit = today.content.library[id]?.resultUnit
            let weightPerSet: [Double]? = resultUnit == nil && ws.count > 1 && Set(ws).count > 1 ? ws : nil
            let weight = ws.max() ?? 0
            let volume: Double = resultUnit != nil ? 0 : weightPerSet != nil
                ? zip(reps, weightPerSet!).reduce(0) { $0 + $1.0 * $1.1 }
                : reps.reduce(0, +) * weight
            let secondary = e.string("secondaryArea") ?? ""
            var effort: JSONValue = .null
            if let r = repsPerSet, let f = r.first, f > 0 {
                let drop = (f - r.last!) / f
                let lv = drop >= 0.25 ? ("near_failure", "close to failure") : drop >= 0.1 ? ("moderate", "moderate effort") : ("submaximal", "well short of failure")
                effort = .object(JSONObject([("level", .string(lv.0)), ("label", .string(lv.1)), ("dropPct", .number(JS.round(drop * 100))),
                                             ("sets", .number(r.count)), ("assumesConstantLoad", .bool(true))]))
            }
            if let rir = l.rir {
                var o = effort.object ?? JSONObject()
                o["rir"] = .number(rir)
                o["level"] = .string(rir <= 1 ? "near_failure" : rir <= 2 ? "moderate" : "submaximal")
                o["label"] = .string(rir >= 4 ? "4+ reps left" : "\(rir) rep\(rir == 1 ? "" : "s") left")
                o["source"] = .string("logged")
                effort = .object(o)
            }
            func nums(_ a: [Double]?) -> JSONValue { a.map { .array($0.map { .number($0) }) } ?? .null }
            let weightValue: JSONValue = resultUnit != nil ? .null : .number(weight)
            var pairs: [(String, JSONValue)] = [
                ("name", .string(l.name)), ("sets", .number(done.count)), ("reps", .number(repsAvg)), ("repsPerSet", nums(repsPerSet)),
                ("effort", effort), ("weight", weightValue), ("weightPerSet", nums(weightPerSet)),
                ("area", .string(e.string("area") ?? "")), ("secondaryArea", .string(secondary)), ("movement", .string(e.string("movement") ?? "")),
                ("volume", .number(volume)), ("primaryVolume", .number(secondary.isEmpty ? volume : volume * split.primary)),
                ("secondaryVolume", .number(secondary.isEmpty ? 0 : volume * split.secondary)),
                ("exerciseId", e.string("exerciseId").map(JSONValue.string) ?? .null), ("toFailure", .bool(false)), ("wasReintroSet", .bool(false)),
            ]
            if let u = resultUnit { pairs.append(("result", weight > 0 ? .number(weight) : .null)); pairs.append(("resultUnit", .string(u))) }
            exercises.append(.object(JSONObject(pairs)))
            total += volume
        }
        guard !exercises.isEmpty else { return clear }
        let d = today.details
        var s = JSONObject([("date", .string(t)), ("slot", .string(today.slot)), ("type", .string("strength")), ("timestamp", .number(nowMs)),
                            ("morningScore", morningScore.map { .number($0) } ?? .null), ("workoutTag", .string(d.string("workoutTag") ?? "")), ("focus", .string(d.string("plannedFocus") ?? ""))])
        if d.bool("deloadApplied") == true { s["deload"] = .bool(true) }
        s["notes"] = .string("")
        s["exercises"] = .array(exercises)
        s["totalVolume"] = .number(total)
        if let st = today.startedAtMs {
            let mins = JS.round((nowMs - st) / 60000)
            if mins >= 4 && mins <= 240 { s["durationMin"] = .number(mins) }
            s["startedAt"] = .number(st)
        }
        let key = today.loggedKey ?? "training:\(t):\(JS.str(nowMs))"
        return [(key, .object(s))] + clear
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
                label: (!byReps && x.weight != nil ? JS.str(JS.round(x.weight! * 100) / 100) + "\u{00D7}" : "") + JS.str(x.reps ?? 0))
        }
        top = max(1, bars.map { max($0.value, $0.last ?? 0) }.max() ?? 1) * 1.08
        kicker = "Lift \(li + 1) of \(sheet.lifts.count) done"
        name = l.name
        sets = String(work.count)
        moved = groupedNumber(JS.round(vol))
        movedLabel = byReps ? "Reps" : "Kg moved"
        vsLast = dv.map { ($0 >= 0 ? "+" : "\u{2212}") + groupedNumber(abs(JS.round($0))) } ?? "\u{2013}"
        caption = bars.contains { $0.last != nil } ? "One bar per set. The dashed line is last time." : nil
        let nextName = sheet.lifts[(li + 1)...].first { $0.sets.contains { !$0.done } }?.name
        button = nextName.map { "Next \u{00B7} " + $0 } ?? "Done"
    }
}

extension LogSheet {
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
