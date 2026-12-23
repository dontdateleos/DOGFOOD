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
    /// A light weight whose next jump is too big: reps a set that earn it anyway. Estimates past 30 reps say little.
    public static let lightJumpReps = 30.0
    public static let rirCap = 4.0, rirFastLaneMargin = 1.0
    /// The buttons stop at 3, so a tapped 3 means 3 or more.
    public static let rirOpenEnded = 3.0
    public static let rirTargets: [String: [Double]] = ["beginner_compound": [2, 4], "general_strength": [2, 3], "hypertrophy_compound": [1, 3], "isolation": [0, 2], "deload": [4, 5]]
    public static let effortEaseRank: [String: Int] = ["submaximal": 0, "moderate": 1, "near_failure": 2]
    // Re-entry
    /* A break is time off all lifting, and cuts begin at three weeks: strength holds for about that
       long (meta-analysis, PubMed 23529287). The web app cut from 10 days, per lift. The sizes are
       careful guesses; the quick way back below puts them right within a few sessions. */
    public static let reintroLoadCut = 0.10, reintroBreakDays = 21.0
    public static let reintroLongBreakDays = 28.0, reintroLongBreakCut = 0.15
    public static let reintroExtendedBreakDays = 90.0, reintroExtendedBreakCut = 0.25
    public static let reintroVeryLongBreakDays = 180.0, reintroVeryLongBreakCut = 0.35
    public static let reintroIllnessExtraCut = 0.05
    public static let returnReasonValidDays = 60.0
    public static let reintroTargetRir = 3
    /// One lift left alone while the others went on: a small cut for being out of practice.
    public static let unseenDays = 28.0, unseenCut = 0.05, unseenLongDays = 90.0, unseenLongCut = 0.10
    /* The way back to the weight from before a break: 20% a session when the top of the range came
       with 3 or more in reserve, 10% when only one of the two is known. Never above the old weight. */
    public static let comebackStep = 0.20, comebackHalfStep = 0.10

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
        /// The date of every lifting session, any order. Empty: only this lift's own dates are known.
        public var liftDates: [String] = []
        /// The smallest step a bar can take, both sides together, in kg (the plate setting). Nil: the plan's own steps.
        public var barStep: Double? = nil
        /// Weights are loaded in lb, so jumps are worked out in lb (still given in kg).
        public var lb = false
        public var weekInBlock = 1
        public var blocksCompleted = 0
        public var isDeloadWeek = false
        public var nextKg: (kg: Double, date: String)? = nil
        public var returnReason: (reason: String, since: String)? = nil
        /// guessTagsFromLibrary, for a lift typed by name. Not ported yet: nil means no guess.
        public var guessId: ((String) -> String?)? = nil
        /// Back from a break and asked for the weights from before it, for this session (Train's
        /// Welcome back, "As planned"): no cut for the break; the lift holds its working weight.
        public var asBeforeBreak = false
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
        public var fastLane = false
        public var result: Double? = nil
        public var unit: String? = nil
        /// Where the weight came from, for the line under the lift (AppCore's WhyLine words it).
        public var why: Why? = nil
    }

    /// Why today's weight is what it is: one case for each way `suggest` answers, with the numbers
    /// its line needs (kg as stored). Set where the weight is chosen, never worked out again.
    public enum Why: Equatable {
        /// Never logged.
        case first
        /// Every set reached the top of the range.
        case top(reps: Double, by: Double)
        /// Reps in reserve were well past the aim.
        case spare(by: Double)
        /// Far more reps than the range: restated higher.
        case over(reps: Double, to: Double)
        /// Too few reps for the range: restated lower.
        case under(reps: Double, by: Double)
        /// The jump is too big for this weight: more reps first.
        case repsFirst(need: Double)
        /// Same weight, more reps (`toward` the top of the range).
        case addReps(toward: Double)
        /// Same weight: reps were left in reserve.
        case pushReps
        case nearFailure
        /// "+kg next time", asked for on the day.
        case asked(kg: Double)
        /// A break from all lifting: `was` × `reps` before it.
        case afterBreak(was: Double, reps: Double?)
        /// Back from a break at the weight from before it, as asked.
        case asBefore
        /// Only this lift was left alone.
        case unseen(weeks: Double)
        case newBlock
        /// On the way back to `old`; `by` nil: holding until reps are logged.
        case wayBack(old: Double, by: Double?)
        case backAt(old: Double)
        case easyWeek
        case stuck(sessions: Double, reset: Bool)
        /// Power: judged on speed.
        case fast(by: Double), slow(by: Double), speedHeld, cleanReps(need: Double)
        /// Reps the plan filled in say nothing: log them to move.
        case logReps
        /// A jump or a throw: the best so far.
        case beat(best: Double, unit: String), best(last: Double, best: Double, unit: String), record
        /// Bodyweight: reps toward the top, or every set there.
        case bodyReps(toward: Double), bodyTop(reps: Double)
        /// Laid on after the rule (Today.suggestion): today only (a card accepted on Train), lighter
        /// for an injury, the coach's weight.
        case today(lower: Bool), injury, coach, test
    }
    /// The cut for `off` days without any lifting (0 under three weeks).
    public static func breakCut(daysOff off: Double) -> Double {
        off >= reintroVeryLongBreakDays ? reintroVeryLongBreakCut : off >= reintroExtendedBreakDays ? reintroExtendedBreakCut
            : off >= reintroLongBreakDays ? reintroLongBreakCut : off >= reintroBreakDays ? reintroLoadCut : 0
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
        if e == "dumbbell", let w = weight, w >= incrementLightUnderKg, !(w == w.rounded() && JS.int(w) % 2 == 0),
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
    static func rirTarget(_ ex: PlannedExercise, focusKey: String?, _ L: ExerciseLibrary) -> [Double]? {
        if isPowerExercise(ex, L) { return nil }
        if L[ex.exerciseId]?.category == "isolation" { return rirTargets["isolation"] }
        if focusKey == "strength" { return rirTargets["general_strength"] }
        return rirTargets["hypertrophy_compound"]
    }
    // MARK: jumps you can load

    /// The next jump for this lift in kg: `increment`, or what your plates and unit allow.
    static func jump(_ ex: PlannedExercise, focus f: Focus?, weight: Double?, _ ctx: Context, _ L: ExerciseLibrary) -> Double {
        let kg = increment(area: ex.area, focus: f, ex: ex, weight: weight, L)
        let eq = equipment(ex, L), bar = eq == "barbell" || eq == "trap_bar"
        guard ctx.lb else { return bar ? max(kg, ctx.barStep ?? 0) : kg }
        let lbNow = (weight ?? 0) / kgPerLb, lower = lowerBodyAreas.contains(ex.area ?? "")
        let lb: Double
        switch eq {
        case "dumbbell": lb = lbNow < 9.9 ? 2.5 : 5
        case "kettlebell": lb = lbNow < 25 ? 5 : 10
        case "machine", "cable": lb = lower && kg >= 5 ? 10 : 5
        default: lb = bar && (ctx.barStep ?? 0) >= 5 ? 10 : 5
        }
        return kg3(lb * kgPerLb)
    }
    static let kgPerLb = 0.45359237
    static func kg3(_ v: Double) -> Double { JS.round(v * 1000) / 1000 }
    /// `w` and one jump, landing on a weight you can load.
    static func add(_ w: Double, _ inc: Double, _ ex: PlannedExercise, _ ctx: Context, _ L: ExerciseLibrary) -> Double {
        let eq = equipment(ex, L)
        guard ctx.lb || (ctx.barStep != nil && (eq == "barbell" || eq == "trap_bar")) else { return addLoad(w, inc) }
        // A weight kept to 0.01 kg can sit a hair under its lb step.
        let to = ((w + inc) / inc + 0.02).rounded(.down) * inc
        return kg3(to > w * 1.005 ? to : w + inc)
    }

    // MARK: breaks and the way back

    /// The weight you were on before a break, while the last session was still lighter than it on the way back.
    static func comebackTarget(_ all: [Logged]) -> Double? {
        guard let last = all.first, last.wasReintroSet, last.w > 0,
              let old = all.dropFirst().first(where: { !$0.wasReintroSet && $0.w > 0 })?.w, old > last.w * 1.001 else { return nil }
        return old
    }
    /// The newest weight that was not itself a comeback weight.
    static func workingWeight(_ list: ArraySlice<Logged>) -> Double? {
        let a = Array(list)
        for (i, h) in a.enumerated() where h.w > 0 && comebackTarget(Array(a[i...])) == nil { return h.w }
        return nil
    }
    /// The longest stretch without any lifting since this lift was last done.
    static func daysOffLifting(since last: String, _ ctx: Context) -> Double {
        let days = [last] + Set(ctx.liftDates.filter { $0 > last && $0 < ctx.today }).sorted() + [ctx.today]
        return Double(zip(days, days.dropFirst()).map { Day.between($0, $1) }.max() ?? 0)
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

        // Re-entry: a break from lifting, a lift left alone for weeks, or the first week of a new block.
        let unseen = last?.date.map { Double(Day.between($0, ctx.today)) } ?? 0
        let off = last?.date.map { daysOffLifting(since: $0, ctx) } ?? 0
        let comeback = comebackTarget(all)
        let breakCut = Self.breakCut(daysOff: off)
        // A monthly lift alternates: lighter, then back up, so it still climbs.
        let unseenLift = breakCut == 0 && comeback == nil && unseen >= unseenDays
        let cut = unseenLift ? (unseen >= unseenLongDays ? unseenLongCut : unseenCut) : breakCut
        let newBlock = ctx.weekInBlock == 1 && ctx.blocksCompleted > 0 && comeback == nil
        if cut > 0 || newBlock, let last, last.w != 0 {
            let repHigh = repRange(ex, f, L).repHigh
            let inc = jump(ex, focus: f, weight: last.weight, ctx, L)
            var base = workingWeight(all.prefix(12)) ?? last.w, total = cut
            // Asked for the weights from before the break: the working weight, held.
            if ctx.asBeforeBreak && breakCut > 0 {
                return Suggestion(action: "hold", weight: base, note: "Your \(s(base))kg from before the break, as you asked", noteCaps: true, why: .asBefore)
            }
            if cut == 0 {
                // The block's first week stays on the weight you came in with.
                let weekStart = Day.weekStart(ctx.today)
                base = workingWeight(all.prefix(8).drop { ($0.date ?? "") >= weekStart }) ?? last.w
            } else {
                if let rr = ctx.returnReason, rr.reason == "ill", rr.since >= (last.date ?? ""),
                   Double(Day.between(rr.since, ctx.today)) <= returnReasonValidDays { total += reintroIllnessExtraCut }
            }
            var reduced = total > 0 ? JS.round(base * (1 - total) / inc) * inc : base
            if ctx.lb && total > 0 { reduced = kg3(reduced) }
            // Off again part-way back: no heavier than the last session.
            if comeback != nil { reduced = min(reduced, last.w) }
            // A lift lighter than one jump would round down to nothing: keep the last weight.
            if base > 0 && reduced <= 0 { reduced = base }
            let said = all.prefix(12).first { $0.w == base } ?? last
            let reason: Why = cut == 0 ? .newBlock : unseenLift ? .unseen(weeks: (unseen / 7).rounded(.down)) : .afterBreak(was: base, reps: said.perSet?.max() ?? said.reps)
            let why = unseenLift ? "Not done for \(s((unseen / 7).rounded(.down))) weeks" : "First week back after a break"
            return Suggestion(action: "reintroduce", weight: reduced,
                note: cut > 0 ? "\(why) — \(s(reduced))kg, ~\(s(repHigh)) reps, \(reintroTargetRir) short of failure"
                              : "First week of the block — your working \(s(reduced))kg, ~\(s(repHigh)) reps, \(reintroTargetRir) short of failure",
                isReintro: true, why: reason)
        }
        let unit = resultUnit(ex, L, ctx)
        if let last, last.w > 0 {
            if ctx.isDeloadWeek { return Suggestion(action: "hold", weight: last.weight, note: "Deload week — same weight, fewer sets, \(s(deload[0]))-\(s(deload[1])) reps short of failure", noteCaps: true, isReintro: comeback != nil, why: .easyWeek) }
            if let nk = ctx.nextKg, nk.kg > 0, nk.date == last.date, nk.date < ctx.today {
                return Suggestion(action: "add_weight", weight: nk.kg, fromWeight: last.weight, note: "You asked for \(s(nk.kg)) kg after last time", why: .asked(kg: nk.kg))
            }
        }
        // Bodyweight work progresses by reps.
        if let last, !(last.w > 0), last.result == nil, unit == nil, ((last.reps ?? 0) != 0 || (last.repsPerSet?.count ?? 0) > 0) {
            let repHigh = repRange(ex, f, L).repHigh
            let minBw = last.perSet?.min() ?? (last.reps ?? 0)
            if minBw >= repHigh { return Suggestion(action: "progress_variation", weight: nil, note: "Hit \(s(repHigh)) on every set — add load or a harder version", noteCaps: true, bodyweight: true, why: .bodyTop(reps: repHigh)) }
            return Suggestion(action: "add_reps", weight: nil, note: "Add reps toward \(s(repHigh))", noteCaps: true, bodyweight: true, why: .bodyReps(toward: repHigh))
        }
        guard let last, !(last.w == 0 && last.result == nil && unit == nil) else {
            return Suggestion(action: "baseline", weight: nil, note: nil, why: .first)
        }
        let repHigh = repRange(ex, f, L).repHigh
        let perSet = last.perSet
        let minReps = perSet?.min() ?? (last.reps ?? .nan)
        let hitTop = minReps >= repHigh
        let inc = jump(ex, focus: f, weight: last.weight, ctx, L)
        let effort = last.effort
        let loggedRir = effort?.source == "logged" ? effort?.rir : nil
        let next = last.w > 0 ? add(last.w, inc, ex, ctx, L) : 0
        let plus = s(ctx.lb ? kg3(next - last.w) : JS.round((next - last.w) * 100) / 100)

        /* On the way back from a break: up in big steps while the reps and what was left say so, never
           past the old weight. The first session that does not earn a step ends it, and the ordinary
           rules go on from there. */
        if let old = comeback {
            if last.repsPrefilled { return Suggestion(action: "hold", weight: last.weight, note: "On the way back to \(s(old))kg — log your reps to move up", noteCaps: true, isReintro: true, why: .wayBack(old: old, by: nil)) }
            let spare = loggedRir.map { $0 >= rirOpenEnded }
            let step = hitTop && spare == true ? comebackStep : (hitTop && spare == nil) || (minReps >= repHigh - 2 && spare == true) ? comebackHalfStep : 0
            if step > 0 {
                let big = (last.w * (1 + step) / inc + 0.02).rounded(.down) * inc
                let to = min(old, max(next, ctx.lb ? kg3(big) : big))
                return Suggestion(action: "add_weight", weight: to, fromWeight: last.weight,
                                  note: to >= old ? "Back to the \(s(old))kg from before your break" : "\(s(to))kg — on the way back to \(s(old))kg", noteCaps: true, isReintro: to < old,
                                  why: to >= old ? .backAt(old: old) : .wayBack(old: old, by: to - last.w))
            }
        }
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
                guard let best = results.max() else { return Suggestion(action: "baseline", weight: nil, note: "Record your best in \(unit) to start tracking this", noteCaps: true, why: .record) }
                let lastResult = results[0]
                if lastResult >= best { return Suggestion(action: "add_result", weight: nil, note: "Beat \(s(best))\(unit) — your best so far", noteCaps: true, result: best, unit: unit, why: .beat(best: best, unit: unit)) }
                return Suggestion(action: "hold", weight: nil, note: "\(s(lastResult))\(unit) last time — best is \(s(best))\(unit)", noteCaps: true, result: best, unit: unit, why: .best(last: lastResult, best: best, unit: unit))
            }
            // Reps nobody touched say nothing about speed.
            if last.repsPrefilled { return Suggestion(action: "hold", weight: last.weight, note: "Repeat — log your reps to move up", noteCaps: true, why: .logReps) }
            if effort?.level == "near_failure" {
                return Suggestion(action: "reduce", weight: max(inc, addLoad(last.w, -inc)), fromWeight: last.weight, note: "-\(s(inc))kg — reps fell away, too heavy to stay fast", noteCaps: true, why: .slow(by: last.w - max(inc, addLoad(last.w, -inc))))
            }
            if effort?.level == "moderate" { return Suggestion(action: "hold", weight: last.weight, note: "Repeat — speed held, but only just", noteCaps: true, why: .speedHeld) }
            if !completed { return Suggestion(action: "hold", weight: last.weight, note: "Repeat — \(s(repLow)) clean reps a set before adding", noteCaps: true, why: .cleanReps(need: repLow)) }
            return Suggestion(action: "add_weight", weight: next, fromWeight: last.weight, note: "+\(plus)kg — every rep stayed fast", noteCaps: true, why: .fast(by: next - last.w))
        }

        // The load is wrong for this rep range: restate it from the estimated max.
        if last.w > 0 && !last.repsPrefilled && minReps > 0 {
            let repLowR = repRange(ex, f, L).repLow
            let bestReps = perSet?.max() ?? (last.reps ?? 0)
            // Reps left in reserve were there to do: stopping short as told is not too heavy.
            let couldDo = bestReps + max(0, loggedRir ?? 0)
            if couldDo <= repLowR - 2 {
                let want = last.w * (1 + couldDo / 30) / (1 + (repLowR + 1) / 30)
                let capped = max(last.w * 0.8, min(last.w * 0.95, want))
                let step = ctx.lb ? inc : max(inc, last.w >= 40 ? 2.5 : inc)
                let down = max(step, (capped / step).rounded(.down) * step)
                if down < last.w { return Suggestion(action: "reduce", weight: down, fromWeight: last.weight, note: "\(s(down))kg \u{2014} \(s(bestReps)) reps was under the \(s(repLowR))-\(s(repHigh)) range", noteCaps: true, why: .under(reps: bestReps, by: last.w - down)) }
            }
            if minReps >= repHigh + 3 {
                let want = last.w * (1 + minReps / 30) / (1 + repHigh / 30)
                let step = ctx.lb ? inc : max(inc, last.w >= 40 ? 2.5 : inc)
                let up = (min(last.w * 1.10, want) / step).rounded(.down) * step
                if up >= last.w + 2 * inc { return Suggestion(action: "add_weight", weight: up, fromWeight: last.weight, note: "\(s(up))kg \u{2014} \(s(minReps)) reps a set was well over the \(s(repHigh)) this range tops out at", noteCaps: true, why: .over(reps: minReps, to: up)) }
            }
        }
        // A big jump on a light weight: once your reps say the new weight can be done for the bottom of the range.
        if hitTop && last.w > 0 && inc > last.w * incrementMaxShareOfLoad {
            let need = min(lightJumpReps, max(repHigh + 1, (30 * (next / last.w * (1 + repRange(ex, f, L).repLow / 30) - 1)).rounded(.up)))
            if minReps < need {
                return Suggestion(action: "add_reps", weight: last.weight, note: "Next jump (+\(plus)kg) is big at this load — get \(s(need)) reps on every set first", noteCaps: true, why: .repsFirst(need: need))
            }
        }
        if hitTop {
            return Suggestion(action: "add_weight", weight: next, fromWeight: last.weight, note: "+\(plus)kg — hit \(s(repHigh)) on every set", noteCaps: true, why: .top(reps: repHigh, by: next - last.w))
        }
        // RIR fast lane: a main lift logged well past its RIR target was too light.
        if let tapped = loggedRir, last.w > 0, !last.repsPrefilled, !last.wasReintroSet {   // a first week back is told to stop 3 short
            let rir = tapped >= rirOpenEnded ? rirCap : tapped
            let gid = L[ex.exerciseId] == nil ? ctx.guessId?(ex.name ?? "") : nil
            let libF = L[ex.exerciseId] ?? L[gid]
            let isMain = ex.isMainLift || libF?.category == "main_strength"
            var exF = ex; if libF != nil, exF.exerciseId == nil { exF.exerciseId = gid }
            let tgt = isMain ? rirTarget(libF != nil ? exF : ex, focusKey: focusKey, L) : nil
            let repLowF = repRange(ex, f, L).repLow
            let maxReps = perSet?.max() ?? (last.reps ?? 0)
            if let tgt, rir >= min(rirCap, tgt[1] + rirFastLaneMargin), minReps >= repLowF, maxReps <= repHigh, inc <= last.w * incrementMaxShareOfLoad {
                return Suggestion(action: "add_weight", weight: next, fromWeight: last.weight,
                                  note: "+\(plus)kg — \(rir >= rirCap ? s(rirOpenEnded) + "+" : s(rir)) reps left last time", noteCaps: true, fastLane: true, why: .spare(by: next - last.w))
            }
        }
        if effort?.level == "submaximal" {
            return Suggestion(action: "push_reps", weight: last.weight, note: "Reps in reserve — push toward \(s(repHigh))", noteCaps: true, why: .pushReps)
        }
        if stalled && last.w > 0 {
            let older = Array(all.prefix(12).dropFirst(same.count))
            let beenHere: Bool = {
                guard let dip = older.firstIndex(where: { $0.w != 0 && $0.w < last.w * 0.97 }) else { return false }
                return older[(dip + 1)...].contains { $0.w != 0 && $0.w >= last.w }
            }()
            if beenHere {
                return Suggestion(action: "stalled", weight: last.weight, note: "Stuck here twice — swap the variation", noteCaps: true, why: .stuck(sessions: run, reset: false))
            }
            let reset = JS.round(last.w * (1 - stallResetCut) / inc) * inc
            if reset > 0 && reset < last.w {
                return Suggestion(action: "reset", weight: reset, fromWeight: last.weight, note: "Stalled \(s(run)) sessions — reset to \(s(reset))kg, build back", noteCaps: true, why: .stuck(sessions: run, reset: true))
            }
        }
        if stalled { return Suggestion(action: "stalled", weight: last.weight, note: "Stalled \(s(run)) sessions — hold or swap variation", noteCaps: true, why: .stuck(sessions: run, reset: false)) }
        if effort?.level == "near_failure" { return Suggestion(action: "hold", weight: last.weight, note: "Near failure last time — repeat", noteCaps: true, why: .nearFailure) }
        return Suggestion(action: "add_reps", weight: last.weight, note: "Add reps toward \(s(repHigh))", noteCaps: true, why: .addReps(toward: repHigh))
    }
}
