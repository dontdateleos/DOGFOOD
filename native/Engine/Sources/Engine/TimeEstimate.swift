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

    // Short sessions (45 min and under). The Swift app diverges from the old app here on the
    // owner's request (2026-12-20): a shorter warm-up and cool-down, the cool-down counted inside
    // the session length, 1 min ramp-ups after the day's first compound, 180 s heavy rest at
    // 31-45 min. 60 min and up are as the old app.
    public static let shortSessionLongestMin = 45.0
    public static let shortWarmupMin: (at45: Double, at30: Double, at20: Double) = (5, 4, 3)
    public static let shortCooldownMin: (at45: Double, at30: Double, at20: Double) = (5, 4, 3)
    public static let shortHeavyRestSec45 = 180.0
    public static let shortLaterRampUpMin = 1.0

    // Leaner warm-ups and cool-downs (2026-12-21, on the owner's request after the workout audit):
    // a general warm-up adds little to lifting beyond the ramp-up sets, and a cool-down does not
    // speed recovery, so the time goes to lifts. General warm-up 2 min at 30 and under, 4 min
    // above; the cool-down counts 3 min above 30 and is outside the session length at 30 and under.
    // `webTimes` brings back the times before (the old app's at 60 and up) for tests against spec/.
    nonisolated(unsafe) public static var webTimes = false
    public static let leanWarmupMin: (short: Double, full: Double) = (2, 4)
    public static let leanCooldownCountedMin = 3.0
    /// Rests (2026-12-21): 3 min on heavy compounds at every length (was 4 above 45 min) and 60 s on
    /// isolation lifts (was 75), so a 60-minute day holds a sixth lift.
    public static let leanIsolationRestSec = 60.0
    /// The cool-down minutes counted inside a lifting session's length.
    public static func cooldownCountedMin(_ sessionLength: Double?) -> Double {
        if webTimes { return isShort(sessionLength) ? cooldownBudgetMin(sessionLength) : 0 }   // at 60 and up it sat inside the warm-up allowance
        return (sessionLength ?? 0) != 0 && sessionLength! <= shortSessionMaxMin ? 0 : leanCooldownCountedMin
    }

    /// 45 minutes or under, a length set (0 or none is not short).
    public static func isShort(_ sessionLength: Double?) -> Bool {
        guard let len = sessionLength, len > 0 else { return false }
        return len <= shortSessionLongestMin
    }

    /// Today's warm-up allowance for a session of this length (warmupAllowanceMin). At 60 min and
    /// up the old app's 10 min (warm-up and the 3 min cool-down it counted); at 45 and under the
    /// warm-up alone, as the cool-down is counted on its own (cooldownBudgetMin).
    public static func warmupAllowanceMin(_ sessionLength: Double?) -> Double {
        if !webTimes { return (sessionLength ?? 0) != 0 && sessionLength! <= shortSessionMaxMin ? leanWarmupMin.short : leanWarmupMin.full }
        let full = generalWarmupMin + cooldownMin
        guard let len = sessionLength, len != 0, len < 60 else { return full }
        if len > shortSessionLongestMin { return JS.round(full * warmupShare45) }   // between the settings: the old app's
        if len >= 45 { return shortWarmupMin.at45 }
        if len > 20 { return shortWarmupMin.at30 }
        return shortWarmupMin.at20
    }
    /// The cool-down's budget (cooldownBudgetMin). Takes the setting as stored, a string or a number.
    /// At 45 min and under it is counted inside the session length.
    public static func cooldownBudgetMin(_ sessionLength: Double?) -> Double {
        let len = sessionLength.map { $0.rounded(.towardZero) } ?? 0   // parseInt
        if len != 0 && len <= 20 { return shortCooldownMin.at20 }
        if len != 0 && len <= 30 { return shortCooldownMin.at30 }
        if len != 0 && len <= 45 { return webTimes ? shortCooldownMin.at45 : leanCooldownCountedMin }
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
            let shortLen = isShort(sessionLength)
            let cooldownInside = cooldownCountedMin(sessionLength)
            if let metcon = d.metcon { return warmupAllowanceMin(sessionLength) + cooldownInside + ((metcon.minutes ?? 0) != 0 ? metcon.minutes! : 20) }
            let focus = d.plannedFocus ?? "general"
            let workSec = workSecondsPerSetByFocus[focus] ?? workSecondsPerSetByFocus["general"]!
            var total = (warmupAllowanceMin(sessionLength) + cooldownInside) * 60
            var compoundsSoFar = 0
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
                if needsHeavy { rest = short ? min(restSecondsHeavy, shortSessionHeavyRestSec) : shortLen || !webTimes ? shortHeavyRestSec45 : restSecondsHeavy }
                else { rest = category == "isolation" ? (webTimes ? restSecondsIsolation : leanIsolationRestSec) : restSecondsHypertrophyCompound }
                if short && !needsHeavy { rest = min(rest, category == "isolation" ? shortSessionIsolationRestSec : shortSessionCompoundRestSec) }
                let effRest = ex.supersetGroup ? rest * supersetSharedRestFactor : rest
                total += sets * (workSec + effRest)
                if ex.dropSet { total += dropsetExtraSeconds }
                if ex.restPause { total += restpauseExtraSeconds }
                if isCompound {
                    total += ((shortLen || !webTimes) && compoundsSoFar > 0 ? shortLaterRampUpMin : perCompoundExerciseRampUpMin) * 60   // later lifts find the muscles warm
                    compoundsSoFar += 1
                }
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
