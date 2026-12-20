import Foundation

/* What to lift next time (suggestProgression). Double progression with a stall reset, power
   judged on speed, bodyweight work by reps, and re-entry after a break or a new block.

   Everything the app reads from storage is passed in: the lift's history (newest first), the
   block position, deload flags, the "+kg next time" tap, the return reason and active injuries. */
public enum Progression {
    public struct Focus: Decodable, Equatable {
        public var repLow: Double, repHigh: Double
        public var increment: Increment
        public struct Increment: Decodable, Equatable { public var lower: Double; public var upper: Double }
        public init(repLow: Double, repHigh: Double, increment: Increment) { self.repLow = repLow; self.repHigh = repHigh; self.increment = increment }
    }
    /// SESSION_FOCUS_INFO
    public static let focus: [String: Focus] = [
        "strength": Focus(repLow: 3, repHigh: 6, increment: .init(lower: 2.5, upper: 1.25)),
        "hypertrophy": Focus(repLow: 8, repHigh: 12, increment: .init(lower: 2.5, upper: 1.25)),
        "power": Focus(repLow: 1, repHigh: 5, increment: .init(lower: 2.5, upper: 1.25)),
        "general": Focus(repLow: 8, repHigh: 12, increment: .init(lower: 2.5, upper: 1.25)),
    ]
    public static let lowerBodyAreas: Set<String> = ["hips", "hamstrings", "quads_knees", "calves"]
    public static let smallMuscleAreas: Set<String> = ["biceps", "triceps", "calves", "forearms", "side_delts", "rear_delts"]
    public static let smallMuscleRepRange = (repLow: 12.0, repHigh: 20.0)
    static let smallShoulder = try! NSRegularExpression(pattern: "lateral raise|side raise|rear delt|reverse fly|reverse pec|face pull|y[- ]raise", options: .caseInsensitive)
    public static let powerRepMax = 6.0
    public static let stallLimit = 2.0                 // PROGRESSION_STALL_LIMIT
    public static let plateauMinExposures = 3.0
    public static let plateauIgnoreChargeBelow = 40.0
    public static let stallResetCut = 0.05
    public static let incrementByEquipment: [String: [String: Double]] = [
        "dumbbell": ["light": 1, "heavy": 2], "kettlebell": ["light": 2, "heavy": 4],
        "machine": ["lower": 5, "upper": 2.5], "cable": ["lower": 5, "upper": 2.5]]
    public static let incrementEquipmentOrder = ["barbell", "trap_bar", "machine", "cable", "dumbbell", "kettlebell"]
    public static let incrementLightUnderKg = 10.0
    public static let incrementMaxShareOfLoad = 0.20
    public static let rirCap = 4.0, rirFastLaneMargin = 1.0
    public static let rirTargets: [String: [Double]] = ["beginner_compound": [2, 4], "general_strength": [2, 3], "hypertrophy_compound": [1, 3], "isolation": [0, 2], "deload": [4, 5]]
    public static let effortEaseRank: [String: Int] = ["submaximal": 0, "moderate": 1, "near_failure": 2]
    // Re-entry
    public static let reintroLoadCut = 0.10, reintroBreakDays = 10.0
    public static let reintroLongBreakDays = 28.0, reintroLongBreakCut = 0.15
    public static let reintroExtendedBreakDays = 90.0, reintroExtendedBreakCut = 0.25
    public static let reintroVeryLongBreakDays = 180.0, reintroVeryLongBreakCut = 0.35
    public static let reintroIllnessExtraCut = 0.05, reintroInjuryExtraCut = 0.05
    public static let returnReasonValidDays = 60.0
    public static let reintroTargetRir = 3

    /// One logged session of the lift.
    public struct Logged: Decodable {
        public var date: String?
        public var weight: Double?
        public var reps: Double?
        public var repsPerSet: [Double]?
        public var sets: Double?
        public var effort: Effort?
        public var result: Double?
        public var repsPrefilled = false
        public var morningScore: Double?
        public var wasReintroSet = false
        public struct Effort: Decodable { public var level: String?; public var rir: Double?; public var source: String?
            public init(from d: Decoder) throws { let c = try d.container(keyedBy: AnyKey.self)
                level = c.str(AnyKey("level")); rir = c.num(AnyKey("rir")); source = c.str(AnyKey("source")) } }
        enum K: String, CodingKey { case date, weight, reps, repsPerSet, sets, effort, result, repsPrefilled, morningScore, wasReintroSet }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            date = c.str(.date); weight = c.num(.weight); reps = c.num(.reps); repsPerSet = c.numList(.repsPerSet); sets = c.num(.sets)
            effort = try? c.decodeIfPresent(Effort.self, forKey: .effort); result = c.num(.result)
            repsPrefilled = c.truthy(.repsPrefilled); morningScore = c.num(.morningScore); wasReintroSet = c.truthy(.wasReintroSet)
        }
        var perSet: [Double]? { (repsPerSet?.isEmpty ?? true) ? nil : repsPerSet }
        var w: Double { weight ?? 0 }
    }

    /// What the app reads from storage around one suggestion.
    public struct Context {
        public var today: String
        public var weekInBlock = 1
        public var blocksCompleted = 0
        public var isDeloadWeek = false
        public var localDeload = false
        public var nextKg: (kg: Double, date: String)? = nil
        public var returnReason: (reason: String, since: String)? = nil
        public var injuredAreas: Set<String> = []
        public var experience: String? = nil
        public var variations: [String: [String]] = [:]
        /// guessTagsFromLibrary, for a lift typed by name. Not ported yet: nil means no guess.
        public var guessId: ((String) -> String?)? = nil
        public init(today: String) { self.today = today }
    }

    public struct Suggestion: Equatable {
        public var action: String
        public var weight: Double?
        public var fromWeight: Double? = nil
        public var note: String?
        public var noteCaps = false
        public var isReintro = false
        public var bodyweight = false
        public var localDeload = false
        public var fastLane = false
        public var result: Double? = nil
        public var unit: String? = nil
    }

    // MARK: helpers, named as in the app

    public static func addLoad(_ w: Double, _ delta: Double) -> Double { JS.round((w + delta) * 100) / 100 }

    static func isSmallMuscleIsolation(_ ex: PlannedExercise, _ lib: LibraryExercise?) -> Bool {
        let area = ex.area ?? lib?.area ?? ""
        if smallMuscleAreas.contains(area) { return true }
        let name = ex.name ?? ""
        return area == "shoulders" && smallShoulder.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
    }
    public static func repRange(_ ex: PlannedExercise, _ f: Focus?, _ L: ExerciseLibrary) -> (repLow: Double, repHigh: Double) {
        let lib = L[ex.exerciseId]
        let small = lib?.category == "isolation" && isSmallMuscleIsolation(ex, lib)
        let dLow = small ? smallMuscleRepRange.repLow : (f?.repLow ?? 8)
        let dHigh = small ? smallMuscleRepRange.repHigh : (f?.repHigh ?? 12)
        return (ex.repLow ?? dLow, ex.repHigh ?? dHigh)
    }
    static func equipment(_ ex: PlannedExercise, _ L: ExerciseLibrary) -> String? {
        let eq = L[ex.exerciseId]?.equipment ?? []
        return incrementEquipmentOrder.first { eq.contains($0) }
    }
    public static func increment(area: String?, focus f: Focus?, ex: PlannedExercise, weight: Double?, _ L: ExerciseLibrary) -> Double {
        let inc = f?.increment ?? .init(lower: 2.5, upper: 1.25)
        let lower = lowerBodyAreas.contains(area ?? "")
        let base = lower ? inc.lower : inc.upper
        var eq = equipment(ex, L)
        if let lib = L[ex.exerciseId], lib.category == "isolation", isSmallMuscleIsolation(ex, lib) {
            if lib.equipment.contains("dumbbell") { eq = "dumbbell" }
            else if eq == "cable" || eq == "machine" { return 1.25 }
        }
        guard let e = eq, let t = incrementByEquipment[e] else { return base }
        if e == "dumbbell", let w = weight, w >= incrementLightUnderKg, !(w == w.rounded() && Int(w) % 2 == 0),
           abs(w / 2.5 - JS.round(w / 2.5)) < 1e-6 { return 2.5 }
        if let light = t["light"] { return (weight != nil && weight! < incrementLightUnderKg) ? light : t["heavy"]! }
        return lower ? t["lower"]! : t["upper"]!
    }
    static func isPowerExercise(_ ex: PlannedExercise, _ L: ExerciseLibrary) -> Bool {
        if let lib = L[ex.exerciseId] { return lib.category == "power" }
        return L.powerNames.contains((ex.name ?? "").lowercased().trimmingCharacters(in: .whitespaces))
    }
    static func isPowerEffort(_ ex: PlannedExercise, reps: Double?, repsPerSet: [Double]?, _ L: ExerciseLibrary) -> Bool {
        guard isPowerExercise(ex, L) else { return false }
        let rs = (repsPerSet?.isEmpty == false) ? repsPerSet! : (reps.map { [$0] } ?? [])
        guard let lowest = rs.min() else { return false }
        return lowest >= 1 && lowest <= powerRepMax
    }
    static func resultUnit(_ ex: PlannedExercise, _ L: ExerciseLibrary, _ ctx: Context) -> String? {
        if let u = L[ex.exerciseId]?.resultUnit { return u }
        if let g = ctx.guessId?(ex.name ?? ""), let u = L[g]?.resultUnit { return u }
        return nil
    }
    static func repScore(_ h: Logged) -> Double {
        if let p = h.perSet { return p.reduce(0, +) }
        return (h.reps ?? 0) * ((h.sets ?? 0) != 0 ? h.sets! : 1)
    }
    static func sameWeightIsProgress(_ run: [Logged]) -> Bool {
        guard run.count >= 2 else { return false }
        let newest = run[0], oldest = run[run.count - 1]
        if repScore(newest) > repScore(oldest) { return true }
        guard let ne = newest.effort?.level.flatMap({ effortEaseRank[$0] }), let oe = oldest.effort?.level.flatMap({ effortEaseRank[$0] }) else { return false }
        return ne < oe && repScore(newest) >= repScore(oldest)
    }
    static func rirTarget(_ ex: PlannedExercise, focusKey: String?, experience: String?, _ L: ExerciseLibrary) -> [Double]? {
        if isPowerExercise(ex, L) { return nil }
        if L[ex.exerciseId]?.category == "isolation" { return rirTargets["isolation"] }
        if experience == "beginner" { return rirTargets["beginner_compound"] }
        if focusKey == "strength" { return rirTargets["general_strength"] }
        return rirTargets["hypertrophy_compound"]
    }
    static func reintroRecommendation(weight: Double, reps: Double, repHigh: Double?, effort: String?, back: Double?) -> (action: String, mult: Double, note: String)? {
        let target = repHigh ?? 12
        if weight == 0 || reps == 0 { return nil }
        let b = back ?? 1 / (1 - reintroLoadCut)
        let r = JS.str(reps)
        if effort == "near_failure" { return ("hold", 1, "Reintroduction week was already near failure at a reduced load — hold here and rebuild rather than adding.") }
        if reps >= target && effort == "submaximal" { return ("increase", b * 1.025, "Hit \(r) reps with reps in reserve — back to your previous working load plus a small step.") }
        if reps >= target { return ("increase", b, "Hit \(r) reps cleanly — back to your previous working load for this block.") }
        if reps >= target - 2 { return ("increase", b * 0.97, "\(r) reps at the reduced load — ramp most of the way back, not all.") }
        return ("hold", 1, "\(r) reps at a reduced load — stay here until it moves cleanly.")
    }

    // MARK: the suggestion

    /// `history` is the lift's logged sessions, newest first; the app reads 3, 8 or 12 of them
    /// for different steps, so pass at least 12 where they exist.
    public static func suggest(_ ex: PlannedExercise, focusKey: String?, history all: [Logged], context ctx: Context, library L: ExerciseLibrary) -> Suggestion {
        let f = focusKey.flatMap { focus[$0] }
        let history = Array(all.prefix(3))
        let last = history.first
        let s = JS.str
        let deload = rirTargets["deload"]!

        // Re-entry: a break inside a block, or the first week of a new block.
        let midGap = last?.date.map { Double(Day.between($0, ctx.today)) } ?? 0
        let midBreak = midGap >= reintroBreakDays
        if (midBreak || (ctx.weekInBlock == 1 && ctx.blocksCompleted > 0)), let last, last.w != 0 {
            let repHigh = repRange(ex, f, L).repHigh
            let inc = increment(area: ex.area, focus: f, ex: ex, weight: last.weight, L)
            let weekStart = Day.weekStart(ctx.today)
            let before = all.prefix(8).first { ($0.date ?? "") < weekStart && $0.w != 0 }
            let base = before?.weight ?? last.w
            let gap = midBreak ? midGap : (before?.date.map { Double(Day.between($0, weekStart)) } ?? 0)
            let cut = gap >= reintroVeryLongBreakDays ? reintroVeryLongBreakCut : gap >= reintroExtendedBreakDays ? reintroExtendedBreakCut
                : gap >= reintroLongBreakDays ? reintroLongBreakCut : (gap >= reintroBreakDays ? reintroLoadCut : 0)
            var total = cut
            if cut > 0 {
                if let rr = ctx.returnReason, rr.reason == "ill", rr.since >= (before?.date ?? last.date ?? ""),
                   Double(Day.between(rr.since, ctx.today)) <= returnReasonValidDays { total += reintroIllnessExtraCut }
                if let a = ex.area, ctx.injuredAreas.contains(a) { total += reintroInjuryExtraCut }
            }
            var reduced = total > 0 ? JS.round(base * (1 - total) / inc) * inc : base
            // A lift lighter than one jump would round down to nothing: keep the last weight.
            if base > 0 && reduced <= 0 { reduced = base }
            return Suggestion(action: "reintroduce", weight: reduced,
                note: cut > 0 ? "First week back after a break — \(s(reduced))kg, ~\(s(repHigh)) reps, \(reintroTargetRir) short of failure"
                              : "First week of the block — your working \(s(reduced))kg, ~\(s(repHigh)) reps, \(reintroTargetRir) short of failure",
                isReintro: true)
        }
        let unit = resultUnit(ex, L, ctx)
        if let last, last.w > 0, ctx.localDeload {
            return Suggestion(action: "hold", weight: last.weight, note: "Easing this lift only — same weight, fewer sets, \(s(deload[0]))-\(s(deload[1])) reps short of failure. Your other lifts carry on.", noteCaps: true, localDeload: true)
        }
        if let last, last.w > 0 {
            if ctx.isDeloadWeek { return Suggestion(action: "hold", weight: last.weight, note: "Deload week — same weight, fewer sets, \(s(deload[0]))-\(s(deload[1])) reps short of failure", noteCaps: true) }
            if let nk = ctx.nextKg, nk.kg > 0, nk.date == last.date, nk.date < ctx.today {
                return Suggestion(action: "add_weight", weight: nk.kg, fromWeight: last.weight, note: "You asked for \(s(nk.kg)) kg after last time")
            }
        }
        // Bodyweight work progresses by reps.
        if let last, !(last.w > 0), last.result == nil, unit == nil, ((last.reps ?? 0) != 0 || (last.repsPerSet?.count ?? 0) > 0) {
            let repHigh = repRange(ex, f, L).repHigh
            let minBw = last.perSet?.min() ?? (last.reps ?? 0)
            if minBw >= repHigh { return Suggestion(action: "progress_variation", weight: nil, note: "Hit \(s(repHigh)) on every set — add load or a harder version", noteCaps: true, bodyweight: true) }
            return Suggestion(action: "add_reps", weight: nil, note: "Add reps toward \(s(repHigh))", noteCaps: true, bodyweight: true)
        }
        guard let last, !(last.w == 0 && last.result == nil && unit == nil) else {
            return Suggestion(action: "baseline", weight: nil, note: nil)
        }
        let repHigh = repRange(ex, f, L).repHigh
        // The last session was this block's test set: recalibrate from it.
        if ctx.weekInBlock > 1, last.wasReintroSet, last.w != 0 {
            let minR = last.perSet?.min() ?? (last.reps ?? 0)
            var back = 1.0
            if let d = last.date {
                let ws = Day.weekStart(d)
                if let pre = all.prefix(8).first(where: { ($0.date ?? "") < ws && $0.w != 0 }), pre.w > last.w { back = pre.w / last.w }
            }
            if let rec = reintroRecommendation(weight: last.w, reps: minR, repHigh: repHigh, effort: last.effort?.level, back: back) {
                let inc = increment(area: ex.area, focus: f, ex: ex, weight: last.weight, L)
                return Suggestion(action: rec.action, weight: JS.round(last.w * rec.mult / inc) * inc, fromWeight: last.weight, note: rec.note)
            }
        }
        let perSet = last.perSet
        let minReps = perSet?.min() ?? (last.reps ?? .nan)
        let hitTop = minReps >= repHigh
        let inc = increment(area: ex.area, focus: f, ex: ex, weight: last.weight, L)
        let effort = last.effort
        let lowDay: (Logged) -> Bool = { $0.morningScore != nil && $0.morningScore! < plateauIgnoreChargeBelow }
        let same = history.filter { $0.weight == last.weight && !$0.repsPrefilled && !lowDay($0) }
        let run = Double(same.count)
        let stalled = !hitTop && run >= max(stallLimit + 1, plateauMinExposures) && !sameWeightIsProgress(same)

        // Power progresses on speed, not reps.
        if isPowerExercise(ex, L) && isPowerEffort(ex, reps: last.reps, repsPerSet: last.repsPerSet, L) {
            let repLow = ex.repLow ?? f?.repLow ?? 1
            let completed = !minReps.isNaN && minReps >= repLow
            if let unit {
                let results = history.compactMap { $0.result }.filter { !$0.isNaN && $0 > 0 }
                guard let best = results.max() else { return Suggestion(action: "baseline", weight: nil, note: "Record your best in \(unit) to start tracking this", noteCaps: true) }
                let lastResult = results[0]
                if lastResult >= best { return Suggestion(action: "add_result", weight: nil, note: "Beat \(s(best))\(unit) — your best so far", noteCaps: true, result: best, unit: unit) }
                return Suggestion(action: "hold", weight: nil, note: "\(s(lastResult))\(unit) last time — best is \(s(best))\(unit)", noteCaps: true, result: best, unit: unit)
            }
            if effort?.level == "near_failure" {
                return Suggestion(action: "reduce", weight: max(inc, addLoad(last.w, -inc)), fromWeight: last.weight, note: "-\(s(inc))kg — reps fell away, too heavy to stay fast", noteCaps: true)
            }
            if effort?.level == "moderate" { return Suggestion(action: "hold", weight: last.weight, note: "Repeat — speed held, but only just", noteCaps: true) }
            if !completed { return Suggestion(action: "hold", weight: last.weight, note: "Repeat — \(s(repLow)) clean reps a set before adding", noteCaps: true) }
            return Suggestion(action: "add_weight", weight: addLoad(last.w, inc), fromWeight: last.weight, note: "+\(s(inc))kg — every rep stayed fast", noteCaps: true)
        }

        // The load is wrong for this rep range: restate it from the estimated max.
        if last.w > 0 && !last.repsPrefilled && minReps > 0 {
            let repLowR = repRange(ex, f, L).repLow
            let bestReps = perSet?.max() ?? (last.reps ?? 0)
            if bestReps <= repLowR - 2 {
                let want = last.w * (1 + bestReps / 30) / (1 + (repLowR + 1) / 30)
                let capped = max(last.w * 0.8, min(last.w * 0.95, want))
                let step = max(inc, last.w >= 40 ? 2.5 : inc)
                let down = max(step, (capped / step).rounded(.down) * step)
                if down < last.w { return Suggestion(action: "reduce", weight: down, fromWeight: last.weight, note: "\(s(down))kg \u{2014} \(s(bestReps)) reps was under the \(s(repLowR))-\(s(repHigh)) range", noteCaps: true) }
            }
            if minReps >= repHigh + 3 {
                let want = last.w * (1 + minReps / 30) / (1 + repHigh / 30)
                let step = max(inc, last.w >= 40 ? 2.5 : inc)
                let up = (min(last.w * 1.10, want) / step).rounded(.down) * step
                if up >= last.w + 2 * inc { return Suggestion(action: "add_weight", weight: up, fromWeight: last.weight, note: "\(s(up))kg \u{2014} \(s(minReps)) reps a set was well over the \(s(repHigh)) this range tops out at", noteCaps: true) }
            }
        }
        if hitTop && last.w > 0 && inc > last.w * incrementMaxShareOfLoad {
            return Suggestion(action: "add_reps", weight: last.weight, note: "Next jump (+\(s(inc))kg) is too big at this load — add reps past \(s(repHigh)) first", noteCaps: true)
        }
        if hitTop {
            return Suggestion(action: "add_weight", weight: addLoad(last.w, inc), fromWeight: last.weight, note: "+\(s(inc))kg — hit \(s(repHigh)) on every set", noteCaps: true)
        }
        // RIR fast lane: a main lift logged well past its RIR target was too light.
        if let e = effort, e.source == "logged", let rir = e.rir, last.w > 0, !last.repsPrefilled {
            let gid = L[ex.exerciseId] == nil ? ctx.guessId?(ex.name ?? "") : nil
            let libF = L[ex.exerciseId] ?? L[gid]
            let isMain = ex.isMainLift || libF?.category == "main_strength"
            var exF = ex; if libF != nil, exF.exerciseId == nil { exF.exerciseId = gid }
            let tgt = isMain ? rirTarget(libF != nil ? exF : ex, focusKey: focusKey, experience: ctx.experience, L) : nil
            let repLowF = repRange(ex, f, L).repLow
            let maxReps = perSet?.max() ?? (last.reps ?? 0)
            if let tgt, rir >= tgt[1] + rirFastLaneMargin, minReps >= repLowF, maxReps <= repHigh, inc <= last.w * incrementMaxShareOfLoad {
                return Suggestion(action: "add_weight", weight: addLoad(last.w, inc), fromWeight: last.weight,
                                  note: "+\(s(inc))kg — \(rir >= rirCap ? s(rirCap) + "+" : s(rir)) reps left last time", noteCaps: true, fastLane: true)
            }
        }
        if effort?.level == "submaximal" {
            return Suggestion(action: "push_reps", weight: last.weight, note: "Reps in reserve — push toward \(s(repHigh))", noteCaps: true)
        }
        if stalled && last.w > 0 {
            let older = Array(all.prefix(12).dropFirst(same.count))
            let beenHere: Bool = {
                guard let dip = older.firstIndex(where: { $0.w != 0 && $0.w < last.w * 0.97 }) else { return false }
                return older[(dip + 1)...].contains { $0.w != 0 && $0.w >= last.w }
            }()
            if beenHere {
                let alts = ctx.variations[(ex.name ?? "").trimmingCharacters(in: .whitespaces).lowercased()] ?? []
                return Suggestion(action: "stalled", weight: last.weight, note: alts.isEmpty ? "Stuck here twice — swap the variation" : "Stuck here twice — swap to \(alts[0])", noteCaps: true)
            }
            let reset = JS.round(last.w * (1 - stallResetCut) / inc) * inc
            if reset > 0 && reset < last.w {
                return Suggestion(action: "reset", weight: reset, fromWeight: last.weight, note: "Stalled \(s(run)) sessions — reset to \(s(reset))kg, build back", noteCaps: true)
            }
        }
        if stalled { return Suggestion(action: "stalled", weight: last.weight, note: "Stalled \(s(run)) sessions — hold or swap variation", noteCaps: true) }
        if effort?.level == "near_failure" { return Suggestion(action: "hold", weight: last.weight, note: "Near failure last time — repeat", noteCaps: true) }
        return Suggestion(action: "add_reps", weight: last.weight, note: "Add reps toward \(s(repHigh))", noteCaps: true)
    }
}
