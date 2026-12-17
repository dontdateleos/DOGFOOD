import Foundation

/* How long a planned session takes (estimateSessionDuration) and the allowances around it.
   Constants are WORKOUT_TIME_ESTIMATE and its neighbours in spec/constants.json; a test checks
   every one of them against that file. */
public enum TimeEstimate {
    // WORKOUT_TIME_ESTIMATE.strength
    public static let defaultSetsByCategory: [String: Double] = ["main_strength": 4, "secondary_strength": 3, "isolation": 3, "calisthenics": 3, "default": 3]
    public static let workSecondsPerSetByFocus: [String: Double] = ["power": 18, "strength": 21, "hypertrophy": 45, "general": 45]
    public static let restSecondsHeavy = 240.0
    public static let restSecondsHypertrophyCompound = 120.0
    public static let restSecondsIsolation = 75.0
    public static let generalWarmupMin = 7.0
    public static let perCompoundExerciseRampUpMin = 2.0
    public static let cooldownMin = 3.0
    public static let transitionSeconds: [String: Double] = ["barbell": 45, "machine": 30, "default": 18]
    // WORKOUT_TIME_ESTIMATE.running
    public static let defaultPaceMinPerKm: [String: Double] = ["easy": 6.5, "tempo": 5.6, "interval": 5.25, "long": 6.75, "sprint": 7, "race": 5, "fartlek": 5.4, "hills": 6]
    public static let warmupCooldownMin = 20.0
    public static let intervalRecoveryBufferMin: [String: Double] = ["interval": 9, "tempo": 5, "sprint": 14, "easy": 0, "long": 0, "race": 0]
    public static let defaultDurationMin: [String: Double] = ["easy": 40, "tempo": 45, "interval": 42, "long": 75, "sprint": 36, "race": 40, "fartlek": 40, "hills": 35]
    // WORKOUT_TIME_ESTIMATE.mobility
    public static let mobilityRestSecondsBetweenSets = 35.0
    public static let mobilityTransitionSeconds = 15.0
    public static let mobilityGeneralWarmupMin = 2.5
    // Neighbours
    public static let warmupShare45 = 0.7, warmupShare30 = 0.45, warmupShare20 = 0.3
    public static let shortSessionMaxMin = 30.0
    public static let shortSessionHeavyRestSec = 150.0
    public static let shortSessionCompoundRestSec = 90.0
    public static let shortSessionIsolationRestSec = 60.0
    public static let supersetSharedRestFactor = 0.55
    public static let dropsetExtraSeconds = 35.0
    public static let restpauseExtraSeconds = 45.0
    public static let mobilitySecondsPerRep = 4.0
    public static let warmupTimeCap = 12.0
    public static let mobilityTimeCap = 15.0
    public static let runSelfWarming: Set<String> = ["easy", "recovery", "long"]

    /// Today's warm-up allowance for a session of this length (warmupAllowanceMin).
    public static func warmupAllowanceMin(_ sessionLength: Double?) -> Double {
        let full = generalWarmupMin + cooldownMin
        guard let len = sessionLength, len != 0, len < 60 else { return full }
        if len >= 45 { return JS.round(full * warmupShare45) }
        if len > 20 { return JS.round(full * warmupShare30) }
        return JS.round(full * warmupShare20)
    }
    /// The cool-down's budget (cooldownBudgetMin). Takes the setting as stored, a string or a number.
    public static func cooldownBudgetMin(_ sessionLength: Double?) -> Double {
        let len = sessionLength.map { $0.rounded(.towardZero) } ?? 0   // parseInt
        if len != 0 && len <= 30 { return JS.round(mobilityTimeCap * 0.45) }
        if len != 0 && len <= 45 { return JS.round(mobilityTimeCap * 0.7) }
        return mobilityTimeCap
    }
    /// The jog in, strides and jog down a run sets aside (runPrepMin).
    public static func runPrepMin(_ runType: String?) -> Double {
        runSelfWarming.contains(runType ?? "easy") ? 0 : warmupCooldownMin
    }

    static let unilateral = try! NSRegularExpression(pattern: "half-kneeling|single-leg|single leg|single-arm|one-arm|figure-4|pigeon|couch|lunge|split squat|side-lying|sleeper|cross-body|90/90|knee-to-wall|calf stretch|heel drop|copenhagen|cossack|lateral rock|thread the needle|open book|doorway|corner pec|kneeling hip|tibialis", options: .caseInsensitive)
    static let sidesWords = try! NSRegularExpression(pattern: "/side|each side|per side|each leg|each arm|both sides|a side\\b", options: .caseInsensitive)
    static func matches(_ re: NSRegularExpression, _ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }

    /// One side or two (stretchSides).
    public static func stretchSides(_ st: Stretch) -> Double {
        if st.perSide || matches(unilateral, st.name ?? "") { return 2 }
        let text = "\(st.doseText ?? "") \(st.name ?? "") \(st.prescription ?? "") \(st.hold ?? "")"
        return matches(sidesWords, text) ? 2 : 1
    }

    public static func estimate(_ block: Block?, personalPace: [String: Double]? = nil, personalSets: [String: Double]? = nil,
                                sessionLength: Double?, library: ExerciseLibrary) -> Double? {
        guard let block, let d = block.details else { return nil }
        switch block.type {
        case "strength":
            let exercises = d.exercises ?? []
            if exercises.isEmpty { return nil }
            if let metcon = d.metcon { return warmupAllowanceMin(sessionLength) + ((metcon.minutes ?? 0) != 0 ? metcon.minutes! : 20) }
            let focus = d.plannedFocus ?? "general"
            let workSec = workSecondsPerSetByFocus[focus] ?? workSecondsPerSetByFocus["general"]!
            var total = warmupAllowanceMin(sessionLength) * 60
            for ex in exercises {
                if ex.skippedForInjury { continue }
                let lib = library[ex.exerciseId]
                let category = lib?.category ?? "default"
                let isCompound = category == "main_strength" || category == "secondary_strength"
                let planned = ex.sets ?? 0
                var sets = planned > 0 ? planned : 0
                if sets == 0 { sets = personalSets?[category] ?? 0 }
                if sets == 0 { sets = defaultSetsByCategory[category] ?? defaultSetsByCategory["default"]! }
                let needsHeavy = (focus == "power" || focus == "strength") && isCompound
                let short = sessionLength != nil && sessionLength! <= shortSessionMaxMin
                var rest: Double
                if needsHeavy { rest = short ? min(restSecondsHeavy, shortSessionHeavyRestSec) : restSecondsHeavy }
                else { rest = category == "isolation" ? restSecondsIsolation : restSecondsHypertrophyCompound }
                if short && !needsHeavy { rest = min(rest, category == "isolation" ? shortSessionIsolationRestSec : shortSessionCompoundRestSec) }
                let effRest = ex.supersetGroup ? rest * supersetSharedRestFactor : rest
                total += sets * (workSec + effRest)
                if ex.dropSet { total += dropsetExtraSeconds }
                if ex.restPause { total += restpauseExtraSeconds }
                if isCompound { total += perCompoundExerciseRampUpMin * 60 }
                let eq = lib?.equipment ?? []
                total += eq.contains("barbell") ? transitionSeconds["barbell"]! : eq.contains("machine") ? transitionSeconds["machine"]! : transitionSeconds["default"]!
            }
            return JS.round(total / 60)
        case "run":
            let runType = d.runType ?? "easy"
            let mine = personalPace?[runType]
            let km = d.distanceKm ?? 0
            if let dm = d.durationMin, dm != 0, km == 0 { return JS.round(dm) }
            if let n = d.repsN, n != 0, let est = d.estMin, est > 0 { return JS.round(est) }
            if km != 0 {
                let pace = mine ?? defaultPaceMinPerKm[runType] ?? defaultPaceMinPerKm["easy"]!
                let recovery = mine != nil ? 0 : (intervalRecoveryBufferMin[runType] ?? 0)
                return JS.round(km * pace + runPrepMin(runType) + recovery)
            }
            return defaultDurationMin[runType] ?? defaultDurationMin["easy"]!
        case "mobility":
            let stretches = d.stretches ?? []
            if stretches.isEmpty { return nil }
            var total = mobilityGeneralWarmupMin * 60
            for st in stretches {
                let sets = st.sets ?? 2
                let work = st.reps != nil ? st.reps! * mobilitySecondsPerRep : (st.holdSeconds ?? 30)
                total += sets * stretchSides(st) * (work + mobilityRestSecondsBetweenSets) + mobilityTransitionSeconds
            }
            return JS.round(total / 60)
        default:
            return nil
        }
    }
}
