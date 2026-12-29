import Foundation

/* The signal window (buildSignalWindowUncached in the app): every morning in a trailing span,
   each channel normalised against your own days, plus the training-derived channels (load,
   fitness minus fatigue, local fatigue, form). Read by the readiness score and the learning.

   Not ported yet, each marked where it would go:
   - HRV: HRV_ENABLED is false in the app, so the HRV channel is always empty (resolveHrvSource
     is not ported).
   - Local deloads in the performance skip list, and goal- or sport-typed block lengths. */

/// A morning as stored under entry:<date>. Only the fields the window reads.
public struct SignalEntry: Decodable {
    public var date: String = ""
    public var durationHrs: Double?
    public var wakeTimeOura: Double?, wakeTimeGarmin: Double?, awakeMin: Double?
    public var restingHR: Double?, respiratoryRate: Double?, temperatureDeviation: Double?, spo2: Double?
    public var hrvApple: Double?, hrvGarmin: Double?, hrvOura: Double?
    public var unwell: Double?, alcohol: Double?, tagStress: Double?, tagTravel: Double?, tagCaffeine: Double?
    public var steps: Double?, hrNadirFrac: Double?
    public var wakeClock: String?, bedClock: String?
    /// Runs and other workouts Apple Health recorded that morning's day (appleRuns, appleWorkouts).
    public var appleRuns: [HealthWorkout]?, appleWorkouts: [HealthWorkout]?
    /// The watch or ring the night came from.
    public var sleepSource: String?
    public init() {}
    enum K: String, CodingKey {
        case appleRuns, appleWorkouts, sleepSource
        case durationHrs, wakeTimeOura, wakeTimeGarmin, awakeMin, restingHR, respiratoryRate, temperatureDeviation, spo2
        case hrvApple, hrvGarmin, hrvOura, unwell, alcohol, tagStress, tagTravel, tagCaffeine, steps, hrNadirFrac, wakeClock, bedClock
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        durationHrs = c.num(.durationHrs); wakeTimeOura = c.num(.wakeTimeOura); wakeTimeGarmin = c.num(.wakeTimeGarmin); awakeMin = c.num(.awakeMin)
        restingHR = c.num(.restingHR); respiratoryRate = c.num(.respiratoryRate); temperatureDeviation = c.num(.temperatureDeviation); spo2 = c.num(.spo2)
        hrvApple = c.num(.hrvApple); hrvGarmin = c.num(.hrvGarmin); hrvOura = c.num(.hrvOura)
        unwell = c.num(.unwell); alcohol = c.num(.alcohol); tagStress = c.num(.tagStress); tagTravel = c.num(.tagTravel); tagCaffeine = c.num(.tagCaffeine)
        steps = c.num(.steps); hrNadirFrac = c.num(.hrNadirFrac)
        // typeof x === 'string' in the app: a number here is not a clock.
        wakeClock = try? c.decodeIfPresent(String.self, forKey: .wakeClock)
        bedClock = try? c.decodeIfPresent(String.self, forKey: .bedClock)
        sleepSource = c.str(.sleepSource)
        appleRuns = HealthWorkout.list(c, .appleRuns); appleWorkouts = HealthWorkout.list(c, .appleWorkouts)
    }
    /// awakeOf: the ring, then the watch, then Health's sleep stages.
    public var awake: Double? { wakeTimeOura ?? wakeTimeGarmin ?? awakeMin }
}

/// A run or workout Apple Health recorded (an item of appleRuns or appleWorkouts).
public struct HealthWorkout: Decodable {
    public var start: String?, end: String?, kind: String?, source: String?
    public var durationMin: Double?, distanceKm: Double?, avgHR: Double?, maxHR: Double?
    public init(start: String? = nil, durationMin: Double? = nil, distanceKm: Double? = nil, avgHR: Double? = nil) {
        self.start = start; self.durationMin = durationMin; self.distanceKm = distanceKm; self.avgHR = avgHR
    }
    enum K: String, CodingKey { case start, end, kind, source, durationMin, distanceKm, avgHR, maxHR }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        start = c.str(.start); end = c.str(.end); kind = c.str(.kind); source = c.str(.source)
        durationMin = c.num(.durationMin); distanceKm = c.num(.distanceKm); avgHR = c.num(.avgHR); maxHR = c.num(.maxHR)
    }
    /// Array.isArray(x) ? x : nil, with null or non-object items left out (the app skips them).
    static func list<K2: CodingKey>(_ c: KeyedDecodingContainer<K2>, _ k: K2) -> [HealthWorkout]? {
        guard let items = try? c.decodeIfPresent([HealthWorkoutItem].self, forKey: k) else { return nil }
        return items.compactMap(\.w)
    }
    /// Date.parse of an ISO time with its offset, in epoch ms; nil where it does not parse.
    public static func parseMs(_ s: String?) -> Double? {
        guard let s, !s.isEmpty else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d.timeIntervalSince1970 * 1000 }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s).map { $0.timeIntervalSince1970 * 1000 }
    }
    /// startMs: Date.parse(start).
    public var startMs: Double? { HealthWorkout.parseMs(start) }
}

struct HealthWorkoutItem: Decodable { var w: HealthWorkout?; init(from d: Decoder) { w = try? HealthWorkout(from: d) } }

/// A logged session with the extra fields the window reads (tissue damage, form, deloads).
public struct TrainingRecord: Decodable {
    public var session: Session
    public var deload = false
    public var exercises: [Exercise] = []

    public struct Exercise: Decodable {
        public var exerciseId: String?, name: String?, area: String?, secondaryArea: String?, movement: String?
        public var sets: Double?, reps: Double?, weight: Double?, volume: Double?
        public var primaryVolume: Double?, secondaryVolume: Double?
        public var repsPerSet: [Double]?
        public var weightPerSet: [Double?]?
        public var toFailure = false, repsPrefilled = false, weightTyped = false, wasReintroSet = false
        /// loggedRirOf: the RIR you logged (effort.source === 'logged'), not an estimate.
        public var loggedRir: Double?
        enum K: String, CodingKey {
            case exerciseId, name, area, secondaryArea, movement, sets, reps, weight, volume, primaryVolume, secondaryVolume
            case repsPerSet, weightPerSet, toFailure, repsPrefilled, weightTyped, wasReintroSet, effort
        }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            exerciseId = c.str(.exerciseId); name = c.str(.name); area = c.str(.area); secondaryArea = c.str(.secondaryArea); movement = c.str(.movement)
            sets = c.num(.sets); reps = c.num(.reps); weight = c.num(.weight); volume = c.num(.volume)
            primaryVolume = c.num(.primaryVolume); secondaryVolume = c.num(.secondaryVolume)
            repsPerSet = c.numList(.repsPerSet)
            if var u = try? c.nestedUnkeyedContainer(forKey: .weightPerSet) {
                var out: [Double?] = []
                while !u.isAtEnd {
                    // Each branch moves past its item (true, an object or an array too), so this ends.
                    let at = u.currentIndex
                    if let x = try? u.decode(Double.self) { out.append(x) }
                    else if let s = try? u.decode(String.self) { out.append(plainDecimal(s.trimmingCharacters(in: .whitespaces)) ?? .nan) }
                    else if (try? u.decodeNil()) == true { out.append(nil) }
                    else { _ = try? u.decode(Skip.self); out.append(nil) }
                    if u.currentIndex == at { break }
                }
                weightPerSet = out
            }
            toFailure = c.truthy(.toFailure); repsPrefilled = c.truthy(.repsPrefilled); weightTyped = c.truthy(.weightTyped); wasReintroSet = c.truthy(.wasReintroSet)
            if let e = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: .effort), e.str(AnyKey("source")) == "logged",
               let r = e.num(AnyKey("rir")), r.isFinite { loggedRir = r }
        }
    }
    enum K: String, CodingKey { case deload, deloadApplied, exercises }
    public init(session: Session) { self.session = session }
    public init(from d: Decoder) throws {
        session = try Session(from: d)
        let c = try d.container(keyedBy: K.self)
        deload = c.truthy(.deload) || c.truthy(.deloadApplied)
        exercises = (try? c.decodeIfPresent([Exercise].self, forKey: .exercises)) ?? []
    }
    public var date: String { session.date }
    public var type: String { session.type }

    /// trainingSortedRaw: by date, then slot, then time logged; ties keep their order.
    public static func chronological(_ list: [TrainingRecord]) -> [TrainingRecord] {
        list.enumerated().sorted { x, y in
            let a = x.element.session, b = y.element.session
            if a.date != b.date { return a.date < b.date }
            if (a.slot ?? "") != (b.slot ?? "") { return (a.slot ?? "") < (b.slot ?? "") }
            if (a.timestamp ?? 0) != (b.timestamp ?? 0) { return (a.timestamp ?? 0) < (b.timestamp ?? 0) }
            return x.offset < y.offset
        }.map(\.element)
    }
}

extension Double { var nanToZero: Double { isNaN ? 0 : self } }

/// Everything the window reads from storage, already decoded.
public struct SignalInputs {
    /// entry:<date>, by date.
    public var entries: [String: SignalEntry] = [:]
    /// training:<…>, in the app's order (TrainingRecord.chronological).
    public var sessions: [TrainingRecord] = []
    /// weekplan:<date>:<slot>, keyed "<date>:<slot>".
    public var weekplan: [String: Block] = [:]
    /// settings:sleepNeed's h, when one has been learned.
    public var sleepNeedLearned: Double? = nil
    /// settings:birthYear.
    public var birthYear: Double? = nil
    /// The phone's time-zone offset in minutes by date (TZ_LOG_KEY).
    public var tzLog: [String: Double] = [:]
    /// weekmeta:<monday> records saved as a deload.
    public var deloadWeeks: Set<String> = []
    /// settings:blockConfig. Nil anchor: the Monday of the first session.
    public var blockAnchor: String? = nil
    public var blockAuto = true
    public var blockLength = Readiness.blockLengthDefault
    public var blockLengths: [Int] = []
    public var blockEarly: [String: Int] = [:]
    /// currentSeverity of each active injury (getActiveInjuries).
    public var injurySeverities: [Double] = []
    /// bodymetrics:<date> weigh-ins (bodyweightTimeline).
    public var weighIns = BodyweightLine([])
    /// The bodyweight trend on a date (bodyweightOn).
    public var bodyweight: (String) -> Double? { let w = weighIns; return { w.on($0) } }
    /// Each logged finisher or metcon (condresult:<date>:<key>), in the app's order (listCondResults),
    /// with what it costs Charge (Charge.condChargeCost).
    public var condCosts: [(date: String, cost: Double)] = []
    /// The phone's time zone, for the hour a session started.
    public var timeZone = TimeZone(identifier: "Australia/Brisbane")!
    /// guessTagsFromLibrary for a lift typed by name: its library id and primary area. Nil: no guess.
    public var guess: ((String) -> (exerciseId: String?, primary: String?)?)? = nil
    /// The same guess from the library itself.
    public mutating func useGuess(_ g: LibraryGuess) { guess = { n in g(n).map { ($0.exerciseId, $0.primary) } } }
    /// The calendar day the app thinks is today (todayStr), for an age from the birth year.
    public var today: String
    /// The app's own rules where they part from the web app's (the web's answers are still checked
    /// without them): a night with nothing recorded counts as your usual, not as perfect; a new
    /// watch is lined up with the old one; jet lag goes the short way round and wears off; cool skin
    /// or slow breathing is not strain; a very steady heart rate does not make one beat matter; small
    /// shifts in the strain check hold the score back less.
    public var ownRules = false
    /// The first day of each period, oldest first: only filled when the person has turned on a
    /// normal that follows the cycle (Cycle). Empty: one baseline, as before.
    public var cycleStarts: [String] = []
    public var library: ExerciseLibrary
    public init(today: String, library: ExerciseLibrary) { self.today = today; self.library = library }
}

/// One normalised channel. zSeries / zAcuteSeries hold a value per day of the window.
public struct SignalChannel {
    public var n = 0
    public var nEff = 0.0
    public var M = 0.0
    public var z = 0.0, zAcute = 0.0
    public var available = false
    public var zSeries: [Double?]? = nil
    public var zAcuteSeries: [Double?]? = nil
    static let off = SignalChannel()
}

public struct SignalWindow {
    public var dates: [String]
    public var entries: [SignalEntry?]
    public var channels: [String: SignalChannel]
    public var sleepNeed: Double
    public var formLevels: [Double?]
    public var ffLevels: [Double?]
    public var trainHour: Double?
    /// setHrRefs: resting and maximum heart rate, the refs every heart-rate effort reads.
    public var hrRefs: (rest: Double, max: Double)?
    public var wakeMinutes: [Double?]
    public var drinkMask: [Bool], unwellMask: [Bool], baselineMask: [Bool]
    public var planKind: String?
    public var planAreas: [String]
    public var drankLastNight: Bool
    public var observedNights: Int
    public var windowNights: Int
    public var completeness: Double
    /// Each day's training, every session in units of your typical one of its kind.
    public var loadByDate: [String: Double] = [:]
    public var ownRules = false

    /// The part the illness radar reads.
    public var illnessWindow: Illness.Window {
        Illness.Window(dates: dates, baselineMask: baselineMask, hrvSource: nil, hrvSourceSince: nil,
                       entries: entries.map { e in e.map { Illness.Reading(restingHR: $0.restingHR, respiratoryRate: $0.respiratoryRate,
                                                                             temperatureDeviation: $0.temperatureDeviation, spo2: $0.spo2,
                                                                             hrvApple: nil, hrvGarmin: nil, hrvOura: nil) } })
    }
}

public enum Signal {
    public static let tau = 7.0
    public static let alpha = 1 - exp(-1 / tau)      // SIG_ALPHA
    public static let baseDays = 60, maturityN = 40.0, clampZ = 3.0
    public static let formN = 5, formMin = 3, formHistoryDays = 90, formCausalDays = 60
    public static let hrvEnabled = false
    public static let loadTypicalDays = 60, loadTypicalMin = 3, loadTypicalSeed = 5
    public static let sleepNeedDefault = 8.0, sleepNeedMin = 7.0, sleepNeedMax = 9.0
    public static let lastNightScaleH = 1.25, lastNightMinZ = -3.0, lastNightMaxZ = 1.0
    public static let debtDays = 14, debtDecay = 0.9, debtRepay = 0.5, debtHPerZ = 6.0, debtMaxZ = 0.5
    public static let runAreas = ["quads_knees", "hamstrings", "calves", "glutes", "ankles"]
    public static let e1rmRirCap = 4.0, e1rmMaxReps = 10.0

    /// A time-zone difference in hours the short way round the world: 23 ahead is 1 behind.
    public static func shortWay(_ hours: Double) -> Double { hours > 12 ? hours - 24 : hours < -12 ? hours + 24 : hours }

    // MARK: small statistics, as the app writes them

    static func clamp(_ v: Double) -> Double { max(-clampZ, min(clampZ, v)) }
    static func sum(_ a: [Double]) -> Double { a.reduce(0, +) }
    static func ewmaLast(_ s: [Double?]) -> Double? {
        var acc: Double? = nil
        for v in s { guard let v, !v.isNaN else { continue }; acc = acc.map { $0 + alpha * (v - $0) } ?? v }
        return acc
    }
    static func lag1Autocorr(_ a: [Double?]) -> Double {
        let v = a.compactMap { $0 }.filter { !$0.isNaN }
        if v.count < 4 { return 0.5 }
        let m = sum(v) / Double(v.count)
        var num = 0.0, den = 0.0
        for i in v.indices { let d = v[i] - m; den += d * d; if i > 0 { num += d * (v[i - 1] - m) } }
        if den == 0 { return 0.5 }
        return max(0, min(0.85, num / den))
    }
    static func effectiveN(_ n: Int, _ rho: Double) -> Double { Double(n) * (1 - rho) / (1 + rho) }
    /// Sample standard deviation with n - 1, as the app writes it inline.
    static func sd(_ v: [Double], _ m: Double) -> Double { (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot() }
    /// Number(s) for a clock part: blank is 0, anything unparseable NaN.
    static func jsNumber(_ s: Substring) -> Double {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? 0 : (plainDecimal(t) ?? .nan)
    }
    static func clockMinutes(_ s: String?) -> Double? {
        guard let s, !s.isEmpty else { return nil }
        let p = s.split(separator: ":", omittingEmptySubsequences: false)
        let h = jsNumber(p[0]), m = p.count > 1 ? jsNumber(p[1]) : .nan
        return (h.isNaN || m.isNaN) ? nil : h * 60 + m
    }

    // MARK: channels

    /// normaliseChannel.
    static func normalise(_ values: [Double?], log: Bool = false, mask: [Bool]? = nil, twoSided: Bool = false,
                          upperOnly: Bool = false, negativeOnly: Bool = false, invert: Bool = false, deadband: Double? = nil,
                          leastSpread: Double? = nil) -> SignalChannel {
        guard values.contains(where: { $0 != nil && !$0!.isNaN }) else { return .off }
        let t: [Double?] = values.map { v in v.flatMap { $0.isNaN ? nil : (log ? Foundation.log($0) : $0) } }
        let tObs = t.enumerated().compactMap { i, v in v != nil && !(mask?[i] ?? false) ? v : nil }
        let level = ewmaLast(t)
        let mu = JS.median(tObs)
        var sigma = JS.madSigma(tObs)
        if sigma == nil || sigma! == 0 || sigma!.isNaN || sigma! < 1e-9 {
            let m = sum(tObs) / Double(tObs.count)
            let s = (tObs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(1, tObs.count - 1))).squareRoot()
            sigma = (s == 0 || s.isNaN) ? nil : s
        }
        if let least = leastSpread { sigma = max(sigma ?? 0, least) }
        guard let sigma, let mu, !tObs.isEmpty else { var c = SignalChannel.off; c.n = tObs.count; return c }
        let last = t.last { $0 != nil }!!
        let rho = lag1Autocorr(tObs)
        let nEff = effectiveN(tObs.count, rho)
        let M = min(1, nEff / maturityN)
        var z = clamp((level! - mu) / sigma)
        var zAcute = clamp((last - mu) / sigma)
        var acc: Double? = nil
        var zs: [Double?] = [], za: [Double?] = []
        for v in t {
            guard let v else { zs.append(acc.map { clamp(($0 - mu) / sigma) }); za.append(nil); continue }
            acc = acc.map { $0 + alpha * (v - $0) } ?? v
            zs.append(clamp((acc! - mu) / sigma))
            za.append(clamp((v - mu) / sigma))
        }
        let dead = deadband ?? 0.5
        func shape(_ v: Double?) -> Double? {
            guard var out = v else { return nil }
            if twoSided { out = -max(0, abs(out) - dead) }
            if upperOnly { out = -max(0, out - dead) }
            if negativeOnly { out = min(0, out) }
            if invert { out = -out }
            return out
        }
        z = shape(z)!; zAcute = shape(zAcute)!
        return SignalChannel(n: tObs.count, nEff: nEff, M: M, z: z, zAcute: zAcute, available: true,
                             zSeries: zs.map(shape), zAcuteSeries: za.map(shape))
    }
    /// absoluteChannel: already on the score's scale; maturity from days with a reading.
    static func absolute(_ series: [Double?], matureAt: Double = 10) -> SignalChannel {
        let obs = series.compactMap { $0 }.filter { !$0.isNaN }
        guard !obs.isEmpty else { return .off }
        let last = series.last { $0 != nil && !$0!.isNaN }!!
        let M = min(1, Double(obs.count) / matureAt)
        return SignalChannel(n: obs.count, nEff: Double(obs.count), M: M, z: last, zAcute: last, available: true, zSeries: series, zAcuteSeries: series)
    }
    /// bandedChannel: anything inside the band reads zero; each `scale` beyond it one unit down.
    static func banded(_ values: [Double?], band: Double, scale: Double, mask: [Bool], centre: Double? = nil, upper: Bool = false) -> SignalChannel {
        let obs = values.enumerated().compactMap { i, v in v != nil && !v!.isNaN && !mask[i] ? v : nil }
        guard obs.count >= 5 else { var c = SignalChannel.off; c.n = obs.count; return c }
        let mu = centre ?? JS.median(obs)!
        let shaped: [Double?] = values.map { v in v.flatMap { $0.isNaN ? nil : max(-clampZ, -max(0, (upper ? $0 - mu : abs($0 - mu)) - band) / scale) } }
        let last = shaped.last { $0 != nil } ?? nil
        let M = min(1, Double(obs.count) / 14)
        return SignalChannel(n: obs.count, nEff: Double(obs.count), M: M, z: last ?? 0, zAcute: last ?? 0, available: true, zSeries: shaped, zAcuteSeries: shaped)
    }

    // MARK: sleep

    /// sleepNeed(): the learned need, else 8. Held to 6-10 h (SleepNeed's range; the web held it
    /// to 7-9, which sleepNeedMin and sleepNeedMax still record).
    public static func sleepNeed(_ learned: Double?) -> Double {
        if let v = learned, v > 0 { return max(SleepNeed.floorH, min(SleepNeed.ceilH, v)) }
        return sleepNeedDefault
    }
    static func lastNightZ(_ hrs: Double?, _ need: Double) -> Double? {
        guard let h = hrs, h.isFinite else { return nil }
        return max(lastNightMinZ, min(lastNightMaxZ, (h - need) / lastNightScaleH))
    }
    /// sleepDebtOf: `hrs` newest first.
    public static func sleepDebt(_ hrs: [Double?], _ need: Double) -> (debt: Double, n: Int, z: Double)? {
        var wSum = 0.0
        for i in 0..<debtDays { wSum += pow(debtDecay, Double(i)) }
        let scale = Double(debtDays) / wSum
        var debt = 0.0, n = 0
        for (i, h) in hrs.prefix(debtDays).enumerated() {
            guard let h, h.isFinite else { continue }
            n += 1
            let d = need - h
            debt += pow(debtDecay, Double(i)) * scale * (d > 0 ? d : d * debtRepay)
        }
        if n == 0 { return nil }
        return (debt, n, max(-3, min(debtMaxZ, -debt / debtHPerZ)))
    }

    // MARK: load

    /// setHrRefs: resting from the last 30 mornings, maximum from age (Tanaka) else 190.
    public static func hrRefs(_ entries: [SignalEntry?], birthYear: Double?, today: String) -> (rest: Double, max: Double)? {
        let rest = JS.median(entries.suffix(30).compactMap { e in e?.restingHR.flatMap { $0 > 30 ? $0 : nil } })
        var mx: Double? = nil
        if let y = birthYear, y > 1900 { let age = (Double(today.prefix(4)) ?? y) - y; if age > 10 && age < 100 { mx = 208 - 0.7 * age } }
        if mx == nil || mx == 0 {
            var seen = 0.0
            for e in entries { for w in e?.appleWorkouts ?? [] { if let m = w.maxHR, m > seen { seen = m } } }
            mx = seen > 150 ? seen : 190
        }
        guard let r = rest, r > 30, mx! > r + 40 else { return nil }
        return (r, mx!)
    }
    /// EXT_INTENSITY: effort by kind for a workout with no heart rate.
    public static let extIntensity: [String: Double] = ["conditioning": 1.6, "sport": 1.5, "swim": 1.3, "cycle": 1.2, "cardio": 1.2,
                                                        "strength": 1.2, "other": 1.0, "walk": 0.5, "mobility": 0.3]
    /// extRawLoad: minutes x effort, from heart rate when there is one. A short walk is not training.
    static func extRawLoad(_ w: HealthWorkout, _ refs: (rest: Double, max: Double)?) -> Double {
        guard let d = w.durationMin, d >= 5 else { return 0 }
        if w.kind == "walk" && d < 30 { return 0 }
        let hr = Charge.hrEffort(w.avgHR, rest: refs?.rest, max: refs?.max)
        return d * (hr ?? extIntensity[w.kind ?? ""] ?? 1)
    }
    /// outsideWorkouts: Health workouts that are not a logged session or a Health run recorded twice
    /// (overlapping more than half the shorter of the two).
    public static func outsideWorkouts(_ entries: [SignalEntry?], _ sessions: [TrainingRecord]) -> [(date: String, workout: HealthWorkout)] {
        func over(_ as_: Double, _ ae: Double, _ bs: Double, _ be: Double) -> Bool { min(ae, be) - max(as_, bs) > 0.5 * min(ae - as_, be - bs) }
        func endOf(_ start: Double, _ w: HealthWorkout) -> Double {
            if let e = HealthWorkout.parseMs(w.end), e != 0 { return e }
            return start + ((w.durationMin ?? 0).nanToZero) * 60000
        }
        var out: [(String, HealthWorkout)] = []
        for e in entries {
            guard let e, let ws = e.appleWorkouts else { continue }
            let copies = cardioCopies(ws, of: sessions.filter { $0.type == "cardio" && $0.date == e.date }.map(\.session))
            let runs: [(Double, Double)] = (e.appleRuns ?? []).compactMap { r in r.startMs.map { ($0, endOf($0, r)) } }
            for (k, w) in ws.enumerated() {
                var dup = copies.contains(k)
                if !dup, let s0 = w.startMs {
                    let e0 = endOf(s0, w)
                    dup = sessions.contains { sn in
                        guard sn.date == e.date, let se = sn.session.timestamp, se > 0 else { return false }
                        let ss = (sn.session.startedAt ?? 0) > 0 ? sn.session.startedAt! : se - ((sn.session.durationMin ?? 0) != 0 && !(sn.session.durationMin!.isNaN) ? sn.session.durationMin! : 45) * 60000
                        return over(ss, se, s0, e0)
                    } || runs.contains { $0.1 > $0.0 && over($0.0, $0.1, s0, e0) }
                }
                if !dup { out.append((e.date, w)) }
            }
        }
        return out
    }
    /* The watch's copy of each cardio session logged here, by index into the day's workouts. The clock
       decides where both have one and they overlap; a session written up hours later is matched by its
       length instead (within 10 minutes or a third) and by kind. Each session takes one workout. */
    public static func cardioCopies(_ ws: [HealthWorkout], of logged: [Session]) -> Set<Int> {
        var used = Set<Int>()
        for s in logged {
            let min = (s.durationMin ?? 0).nanToZero
            let end = s.timestamp ?? 0, start = (s.startedAt ?? 0) > 0 ? s.startedAt! : end - min * 60000
            let free = ws.indices.filter { !used.contains($0) && cardioWatchKinds.contains(ws[$0].kind ?? "") }
            func overlap(_ k: Int) -> Double {
                guard end > 0, let a = ws[k].startMs else { return 0 }
                let b = HealthWorkout.parseMs(ws[k].end) ?? a + (ws[k].durationMin ?? 0).nanToZero * 60000
                let shared = Swift.min(end, b) - Swift.max(start, a)
                return shared > 0.5 * Swift.min(end - start, b - a) ? shared : 0
            }
            func like(_ k: Int) -> Bool {
                guard let d = ws[k].durationMin, abs(d - min) <= Swift.max(10, min / 3) else { return false }
                return s.machine == nil || watchKind(s.machine!) == nil || ws[k].kind == watchKind(s.machine!) || ws[k].kind == "other"
            }
            if let k = free.max(by: { overlap($0) < overlap($1) }), overlap(k) > 0 { used.insert(k) }
            else if let k = free.filter(like).min(by: { abs(ws[$0].durationMin! - min) < abs(ws[$1].durationMin! - min) }) { used.insert(k) }
        }
        return used
    }
    static let cardioWatchKinds: Set<String> = ["cycle", "swim", "cardio", "conditioning", "walk", "other", "sport"]
    /// What Apple Health calls a machine logged here; nil: any kind.
    static func watchKind(_ machine: String) -> String? {
        ["bike": "cycle", "swim": "swim", "incline": "walk", "stairs": "cardio", "rower": "cardio", "elliptical": "cardio"][machine]
    }
    /// loadUnits: each item over the median of its type in the 60 days before it.
    static func loadUnits(_ items: [(date: String, type: String, raw: Double)]) -> [Double] {
        var units = Array(repeating: 1.0, count: items.count)
        var types: [String] = []
        for it in items where !types.contains(it.type) { types.append(it.type) }
        for t in types {
            let list = items.indices.filter { items[$0].type == t }.enumerated()
                .sorted { (items[$0.element].date, $0.offset) < (items[$1.element].date, $1.offset) }.map(\.element)
            let seedMed = JS.median(list.prefix(loadTypicalSeed).map { items[$0].raw })
            for k in list {
                let from = Day.shift(items[k].date, -loadTypicalDays)
                let prior = list.filter { items[$0].date < items[k].date && items[$0].date >= from }.map { items[$0].raw }
                let med = prior.count >= loadTypicalMin ? JS.median(prior) : seedMed
                units[k] = (med ?? 0) > 0 ? items[k].raw / med! : 1
            }
        }
        return units
    }

    // MARK: tissue

    public static let trHalfLifeGeneral = 36.0, trHalfLifeEccentric = 60.0, trFailureMult = 1.4
    public static let trRunAreas = ["quads_knees", "calves", "hamstrings", "glutes"]
    public static let trRunShare = 0.5, trRunHalfLifeGeneral = 36.0, trRunHalfLifeLong = 48.0
    public static let trRunLongTypes = ["long", "hills"]
    public static let trEccentricMovements = ["hinge", "lunge", "squat"]
    public static let trEccentricMult = 2.5, trNoveltyK = 0.35, trWindowDays = 90

    static func pct1RMFromReps(_ reps: Double?) -> Double {
        let r0 = (reps ?? 0) == 0 || reps!.isNaN ? 10 : reps!
        let r = max(1, min(30, r0))
        return 1 / (1 + r / 30)
    }
    /// tissueDamage: damage per muscle group, decayed to the morning of `asOf`.
    static func tissueDamage(_ sessions: [TrainingRecord], asOf: String, hrRefs: (rest: Double, max: Double)?) -> [String: Double] {
        let now = Day.lenientNumber(asOf) ?? 0
        var damage: [String: Double] = [:]
        var exposures: [String: Int] = [:]
        for s in sessions { for ex in s.exercises { guard let n = ex.name, !n.isEmpty else { continue }
            exposures[JS.trimLower(n), default: 0] += 1 } }
        func hours(_ s: TrainingRecord) -> Double? { Day.number(s.date).map { Double(now - $0) * 24 } }
        for s in sessions where s.type == "strength" {
            guard let dtH = hours(s), dtH >= 0, dtH <= Double(trWindowDays * 24) else { continue }
            for ex in s.exercises {
                let ecc = trEccentricMovements.contains(ex.movement ?? "")
                let half = (ecc ? trHalfLifeEccentric : trHalfLifeGeneral) * (ex.toFailure ? trFailureMult : 1)
                let decay = pow(0.5, dtH / half)
                let E = ecc ? trEccentricMult : 1
                let k = JS.trimLower(ex.name ?? "")
                let N = 1 + exp(-trNoveltyK * Double(max(0, (exposures[k] ?? 1) - 1)))
                let intensity = 0.5 + pct1RMFromReps(ex.reps)
                func add(_ area: String?, _ vol: Double?) {
                    guard let area, !area.isEmpty, let vol, vol != 0, !vol.isNaN else { return }
                    damage[area] = (damage[area] ?? 0) + vol * decay * E * N * intensity
                }
                add(ex.area, ex.primaryVolume ?? ex.volume)
                add(ex.secondaryArea, ex.secondaryVolume)
            }
        }
        let runs = sessions.filter { $0.type == "run" && !$0.date.isEmpty }
        if !runs.isEmpty {
            var per: [String: [Double]] = [:]
            for s in sessions where s.type == "strength" {
                var one: [String: Double] = [:]
                for ex in s.exercises {
                    let E = trEccentricMovements.contains(ex.movement ?? "") ? trEccentricMult : 1
                    let intensity = 0.5 + pct1RMFromReps(ex.reps)
                    for (a, v) in [(ex.area, ex.primaryVolume ?? ex.volume), (ex.secondaryArea, ex.secondaryVolume)] {
                        if let a, let v, v != 0, !v.isNaN, trRunAreas.contains(a) { one[a] = (one[a] ?? 0) + v * E * intensity }
                    }
                }
                for (a, v) in one { per[a, default: []].append(v) }
            }
            var ref: [String: Double] = [:]
            for (a, list) in per { ref[a] = JS.median(list) }
            let anyRef = JS.median(ref.values.filter { $0 > 0 })
            let runMed = JS.median(runs.map { runLoad($0, hrRefs) }.filter { $0 > 0 })
            for s in runs {
                guard let dtH = hours(s), dtH >= 0, dtH <= Double(trWindowDays * 24) else { continue }
                let raw = runLoad(s, hrRefs)
                guard raw > 0, let rm = runMed, rm > 0 else { continue }
                let half = trRunLongTypes.contains(s.session.runType ?? "") ? trRunHalfLifeLong : trRunHalfLifeGeneral
                let decay = pow(0.5, dtH / half)
                for a in trRunAreas {
                    let r = ref[a] ?? 0, base = r != 0 ? r : ((anyRef ?? 0) != 0 ? anyRef! : 1)
                    damage[a] = (damage[a] ?? 0) + trRunShare * base * (raw / rm) * decay
                }
            }
        }
        return damage
    }
    static func runLoad(_ s: TrainingRecord, _ refs: (rest: Double, max: Double)?) -> Double {
        Charge.runLoad(durationMin: s.session.durationMin, distanceKm: s.session.distanceKm, runType: s.session.runType, avgHR: s.session.avgHR, hrRefs: refs)
    }

    // MARK: performance (the form channel and the learning's label)

    public struct Outcome { public var i: Int; public var date: String; public var kind: String; public var r: Double }

    static func e1RM(_ weight: Double, _ reps: Double, _ rir: Double?) -> Double? {
        if weight == 0 || weight.isNaN || reps == 0 || reps.isNaN { return nil }
        var n = reps
        if let rir, rir.isFinite, rir > 0, n < e1rmMaxReps { n = min(e1rmMaxReps, n + min(e1rmRirCap, rir)) }
        return n <= 1 ? weight : weight * (1 + n / 30)
    }
    static func loadFactor(_ ex: TrainingRecord.Exercise, _ inp: SignalInputs) -> Double {
        if let lf = inp.library[ex.exerciseId]?.loadFactor, lf != 0, !lf.isNaN { return lf }
        if let g = inp.guess?(ex.name ?? "")?.exerciseId, let lf = inp.library[g]?.loadFactor, !lf.isNaN { return lf }
        return 0
    }
    /// The weeks whose lifts are not tests (performanceSkipContext): deload weeks and the
    /// re-entry week that starts each block after the first.
    static func skipWeeks(_ sessions: [TrainingRecord], _ inp: SignalInputs) -> Set<String> {
        var weeks = Set<String>(), seen = Set<String>()
        let first = sessions.filter { !$0.date.isEmpty }.map(\.date).min()
        for sn in sessions where sn.type == "strength" && !sn.date.isEmpty {
            let w = Day.weekStart(sn.date)
            if !seen.insert(w).inserted { continue }
            if inp.deloadWeeks.contains(w) { weeks.insert(w); continue }
            let anchor = inp.blockAnchor.map(Day.weekStart) ?? Day.weekStart(first ?? inp.today)
            let started = inp.blockAnchor != nil || first != nil
            let pos = blockPosition(w, anchor: anchor, inp)
            if started && pos.weekInBlock == 1 && pos.blocksCompleted > 0 { weeks.insert(w) }
        }
        return weeks
    }
    /// blockTimeline / getBlockPosition, for blocks whose type no goal sets.
    public static func blockPosition(_ date: String, anchor: String, _ inp: SignalInputs) -> (weekInBlock: Int, blocksCompleted: Int) {
        let days = Day.between(anchor, Day.weekStart(date))
        var rest = max(0, JS.int((Double(days) / 7).rounded(.down)))
        var cum = 0, i = 0
        while true {
            let start = Day.shift(anchor, cum * 7)
            let weeks = inp.blockAuto ? (i < inp.blockLengths.count ? inp.blockLengths[i] : (inp.blockEarly[start] ?? blockLengthDefault))
                                      : (inp.blockEarly[start] ?? inp.blockLength)
            if rest < weeks || i > 400 { break }
            rest -= weeks; cum += weeks; i += 1
        }
        return (rest + 1, i)
    }
    static let blockLengthDefault = Readiness.blockLengthDefault

    /* LIKE WITH LIKE. A lift's best set is compared with sets of the same rep band (heavy 1-6, volume
       7-12), because an estimated max from 5 reps and one from 10 differ at the same strength; with
       fewer than three of its band nearby, with every session. Reps in reserve count only when today
       and most of those sessions logged them: tapped once in a while they moved the score, not you. */
    static let heavyRepMax = 6.0
    static let rirShare = 0.6
    struct LiftDay { var date: String
        /// Best estimated max by band (0 heavy, 1 volume), without and with the logged reserve.
        var plain: [Double?] = [nil, nil], rir: [Double?] = [nil, nil]
        var bestBand: Int { (plain[0] ?? 0) >= (plain[1] ?? 0) ? 0 : 1 }
        var bestPlain: Double { max(plain[0] ?? 0, plain[1] ?? 0) }
        var bestRir: Double? { rir[0] == nil && rir[1] == nil ? nil : max(rir[0] ?? 0, rir[1] ?? 0) }
    }
    /// How the lift went that day over its usual: 0.02 is 2% above. Nil: nothing to compare with.
    static func liftResult(_ day: LiftDay, _ all: [LiftDay], _ normalAt: ([(date: String, v: Double)]?, String) -> Double?) -> Double? {
        let lo = Day.shift(day.date, -60), hi = Day.shift(day.date, 60)
        let near = all.filter { $0.date != day.date && $0.date >= lo && $0.date <= hi }
        let b = day.bestBand
        let sameBand = near.filter { $0.plain[b] != nil }
        let (ref, band) = sameBand.count >= 3 ? (sameBand, Optional(b)) : (near, nil)
        func plain(_ d: LiftDay) -> Double { band.flatMap { d.plain[$0] } ?? d.bestPlain }
        func rir(_ d: LiftDay) -> Double? { band != nil ? d.rir[band!] : d.bestRir }
        let withRir = ref.filter { rir($0) != nil }
        let useRir = rir(day) != nil && withRir.count >= 3 && Double(withRir.count) >= rirShare * Double(ref.count)
        let pts = useRir ? withRir.map { (date: $0.date, v: rir($0)!) } : ref.map { (date: $0.date, v: plain($0)) }
        guard let n0 = normalAt(pts, day.date), n0 != 0, !n0.isNaN else { return nil }
        return (useRir ? rir(day)! : plain(day)) / n0 - 1
    }

    /// performanceOutcomes. `entry(i)` is the morning on record for day i of `dates`, nil for none.
    static func performanceOutcomes(_ sessions: [TrainingRecord], dates: [String], entry: (Int) -> SignalEntry?,
                                    idxOf: [String: Int], skipWeeks: Set<String>?, _ inp: SignalInputs) -> [Outcome] {
        func present(_ i: Int) -> Bool { entry(i) != nil }
        var out: [Outcome] = []
        func normalAt(_ list: [(date: String, v: Double)]?, _ date: String) -> Double? {
            guard let list else { return nil }
            let lo = Day.shift(date, -60), hi = Day.shift(date, 60)
            let pts = list.filter { $0.date != date && $0.date >= lo && $0.date <= hi }
            if pts.count < 3 { return nil }
            let vals = pts.map(\.v)
            let med = JS.median(vals)!
            let x = pts.map { Double(Day.between(date, $0.date)) }
            if pts.count < 4 || (x.max()! - x.min()!) < 21 { return med }
            let mx = sum(x) / Double(x.count), my = sum(vals) / Double(vals.count)
            var sxy = 0.0, sxx = 0.0
            for (k, xi) in x.enumerated() { sxy += (xi - mx) * (vals[k] - my); sxx += (xi - mx) * (xi - mx) }
            if sxx == 0 { return med }
            let at0 = my - (sxy / sxx) * mx
            return max(vals.min()! * 0.95, min(vals.max()! * 1.08, at0))
        }
        func push(_ date: String, _ kind: String, _ r: Double) {
            if let i = idxOf[date], present(i), r.isFinite { out.append(Outcome(i: i, date: date, kind: kind, r: max(-0.3, min(0.3, r)))) }
        }
        var lifts: [String: [LiftDay]] = [:]
        var liftSessions: [(date: String, names: [(String, LiftDay)])] = []
        var paceByType: [String: [(date: String, v: Double)]] = [:]
        // Speed per heartbeat by kind of run: a tempo is not an easy run done well. "" is a run only
        // Health saw, whose kind nobody knows; those are compared with each other.
        var eff: [String: [(date: String, v: Double)]] = [:]
        var runMeas: [(date: String, effV: Double?, type: String?, paceV: Double?)] = []
        var loggedRunDates = Set<String>()
        func hrFor(_ date: String, _ durMin: Double) -> HealthWorkout? {
            guard let i = idxOf[date], let e = entry(i) else { return nil }
            return (e.appleRuns ?? []).first { r in
                guard let hr = r.avgHR, hr != 0, !hr.isNaN, let d = r.durationMin, d != 0, !d.isNaN else { return false }
                return durMin == 0 || abs(d - durMin) <= max(5, durMin * 0.2)
            }
        }
        // A result needs only what was done within 60 days of its day: a long history before that is not read.
        let floor = dates.first.map { Day.shift($0, -60) } ?? ""
        for sn in sessions where !sn.date.isEmpty && sn.date >= floor {
            if sn.type == "strength" {
                var names: [(String, LiftDay)] = []
                for ex in sn.exercises {
                    if ex.repsPrefilled && !ex.weightTyped { continue }
                    // performanceSkipped (local deloads not ported)
                    if sn.deload || ex.wasReintroSet { continue }
                    if let sw = skipWeeks, sw.contains(Day.weekStart(sn.date)) { continue }
                    let ws: [Double?] = (ex.weightPerSet?.isEmpty == false) ? ex.weightPerSet! : [ex.weight]
                    let reps: [Double?] = (ex.repsPerSet?.isEmpty == false) ? ex.repsPerSet!.map { $0 } : [ex.reps]
                    var best = LiftDay(date: sn.date)
                    let lf = loadFactor(ex, inp)
                    let bw = lf != 0 ? inp.bodyweight(sn.date) : nil
                    for (k, rp) in reps.enumerated() {
                        let pick = k < ws.count && ws[k] != nil ? ws[k] : ws[0]
                        let added = (pick ?? 0).isNaN ? 0 : (pick ?? 0), n = rp ?? 0
                        let w = lf != 0 ? ((bw ?? 0) > 0 ? bw! * lf + added : 0) : added
                        if !(w > 0) || !(n >= 1 && n <= 12) { continue }
                        let band = n <= heavyRepMax ? 0 : 1
                        if let v = e1RM(w, n, nil), v != 0 { best.plain[band] = max(best.plain[band] ?? 0, v) }
                        if let r = ex.loggedRir, let v = e1RM(w, n, r), v != 0 { best.rir[band] = max(best.rir[band] ?? 0, v) }
                    }
                    guard best.bestPlain > 0 else { continue }
                    let name = JS.trimLower(ex.name ?? "")
                    lifts[name, default: []].append(best)
                    names.append((name, best))
                }
                if !names.isEmpty { liftSessions.append((sn.date, names)) }
            } else if sn.type == "run", let km = sn.session.distanceKm, km > 0, let mins = sn.session.durationMin, mins > 0 {
                loggedRunDates.insert(sn.date)
                var effV: Double? = nil
                let type = (sn.session.runType ?? "").isEmpty ? "run" : sn.session.runType!
                if let hr = hrFor(sn.date, mins) { effV = (km / mins) / hr.avgHR!; eff[type, default: []].append((sn.date, effV!)) }
                let paceV = mins / km
                paceByType[type, default: []].append((sn.date, paceV))
                runMeas.append((sn.date, effV, type, paceV))
            }
        }
        // Runs only Health saw: speed per heartbeat alone.
        for (i, d) in dates.enumerated() {
            guard let e = entry(i), !loggedRunDates.contains(d), let runs = e.appleRuns else { continue }
            for r in runs {
                guard let km = r.distanceKm, km > 0, let mins = r.durationMin, mins > 0, let hr = r.avgHR, hr > 0 else { continue }
                let v = (km / mins) / hr
                eff["", default: []].append((d, v)); runMeas.append((d, v, nil, nil))
            }
        }
        for ls in liftSessions {
            guard let i = idxOf[ls.date], present(i) else { continue }      // push would drop it
            var rs: [Double] = []
            for (name, v) in ls.names { if let r = liftResult(v, lifts[name] ?? [], normalAt) { rs.append(r) } }
            if !rs.isEmpty { push(ls.date, "lift", sum(rs) / Double(rs.count)) }
        }
        for m in runMeas {
            if let v = m.effV, let n0 = normalAt(eff[m.type ?? ""], m.date), n0 != 0, !n0.isNaN { push(m.date, "run", v / n0 - 1); continue }
            if let p = m.paceV, let t = m.type, let n0 = normalAt(paceByType[t], m.date), n0 != 0, !n0.isNaN { push(m.date, "run", n0 / p - 1) }
        }
        return out
    }

    /// Nights from another watch or ring moved by the gap between the two devices' middles, so a new
    /// one that reads four beats higher is not four beats of strain.
    static func oneDevice(_ entries: [SignalEntry?]) -> [SignalEntry?] {
        guard let now = entries.last(where: { $0?.sleepSource != nil })??.sleepSource else { return entries }
        let others = Set(entries.compactMap { $0?.sleepSource }).subtracting([now])
        guard !others.isEmpty else { return entries }
        var out = entries
        func line(_ f: WritableKeyPath<SignalEntry, Double?>) {
            let mine = entries.compactMap { e in e?.sleepSource == now ? e?[keyPath: f] : nil }
            guard let m = JS.median(mine) else { return }
            for o in others {
                let theirs = entries.compactMap { e in e?.sleepSource == o ? e?[keyPath: f] : nil }
                guard theirs.count >= 3, let t = JS.median(theirs) else { continue }
                for i in out.indices where out[i]?.sleepSource == o { out[i]![keyPath: f] = out[i]![keyPath: f].map { $0 + m - t } }
            }
        }
        line(\.restingHR); line(\.respiratoryRate); line(\.spo2)
        return out
    }

    // MARK: the window

    /// The window's days and the morning on record for each, as everything below reads them.
    static func mornings(asOf: String, span: Int, _ inp: SignalInputs) -> (dates: [String], entries: [SignalEntry?]) {
        let dates = (0..<span).map { Day.shift(asOf, -(span - 1 - $0)) }
        var entries: [SignalEntry?] = dates.map { d in inp.entries[d].map { var e = $0; e.date = d; return e } }
        if inp.ownRules { entries = oneDevice(entries) }
        // A normal that follows the cycle: each half compared with the same half (off without start dates).
        if inp.ownRules, let cycle = Cycle.model(inp.cycleStarts) { entries = Cycle.aligned(entries, dates: dates, cycle) }
        return (dates, entries)
    }

    public static func build(asOf: String, span: Int = baseDays, _ inp: SignalInputs) -> SignalWindow {
        let need = sleepNeed(inp.sleepNeedLearned)
        let (dates, entries) = mornings(asOf: asOf, span: span, inp)
        let n = dates.count
        let presentCount = entries.filter { $0 != nil }.count
        func pick(_ f: (SignalEntry) -> Double?) -> [Double?] { entries.map { $0.flatMap(f) } }
        let rhrSeries = pick { $0.restingHR }
        let sessions = inp.sessions

        // Load, each session in units of your typical one of its kind.
        var loadByDate: [String: Double] = [:]
        // Runs Apple Health recorded that were not logged in the app (a Garmin run is still a run).
        var healthRuns: [TrainingRecord] = []
        for e in entries {
            guard let e, let runs = e.appleRuns, !runs.isEmpty else { continue }
            if sessions.contains(where: { $0.type == "run" && $0.date == e.date }) { continue }
            for r in runs where (r.durationMin ?? 0) > 0 || (r.distanceKm ?? 0) > 0 {
                healthRuns.append(TrainingRecord(session: Session(healthRun: e.date, durationMin: (r.durationMin ?? 0).nanToZero, distanceKm: (r.distanceKm ?? 0).nanToZero)))
            }
        }
        let refs = hrRefs(entries, birthYear: inp.birthYear, today: inp.today)
        let liftHr = sessions.filter { $0.type == "strength" && ($0.session.avgHR ?? 0) > 0 }
            .compactMap { Charge.hrEffort($0.session.avgHR, rest: refs?.rest, max: refs?.max) }
        let liftHrMed = liftHr.count >= 3 ? JS.median(liftHr) : nil
        let guessId: ((String) -> String?)? = inp.guess.map { g in { g($0)?.exerciseId } }
        var items: [(date: String, type: String, raw: Double)] = []
        for sn in sessions where !sn.date.isEmpty && (sn.type == "run" || sn.type == "strength") {
            var raw = sn.type == "run" ? runLoad(sn, refs) : Load.sessionLoad(sn.session, bodyweight: inp.bodyweight(sn.date), inp.library, guessId: guessId)
            if sn.type == "strength", let med = liftHrMed, med != 0, (sn.session.avgHR ?? 0) > 0,
               let f = Charge.hrEffort(sn.session.avgHR, rest: refs?.rest, max: refs?.max) { raw *= max(0.7, min(1.4, f / med)) }
            if raw > 0 { items.append((sn.date, sn.type, raw)) }
        }
        for r in healthRuns { let raw = runLoad(r, refs); if raw > 0 { items.append((r.date, "run", raw)) } }
        // Cardio logged here, minutes x effort as Charge counts it, in the same pool as the watch's rides
        // and classes so it does not matter which of the two recorded it. (The web app left it out.)
        for sn in sessions where !sn.date.isEmpty && sn.type == "cardio" {
            let raw = Charge.cardioLoad(sn.session, hrRefs: refs)
            if raw > 0 { items.append((sn.date, "ext", raw)) }
        }
        // Rides, classes, strength and sport a watch or ring recorded, that you did not log here.
        for w in outsideWorkouts(entries, sessions) { let raw = extRawLoad(w.workout, refs); if raw > 0 { items.append((w.date, "ext", raw)) } }
        for (it, u) in zip(items, loadUnits(items)) { loadByDate[it.date] = (loadByDate[it.date] ?? 0) + u }
        // A logged finisher or metcon: its Charge cost against a typical session's.
        for c in inp.condCosts where c.cost > 0 { loadByDate[c.date] = (loadByDate[c.date] ?? 0) + c.cost / Charge.sessionTypical }
        let decayK = [0.6, 0.3, 0.1]
        let loadSeries: [Double?] = (0..<n).map { i in
            if i < decayK.count { return nil }
            var acute = 0.0
            for (back, k) in decayK.enumerated() { acute += k * (loadByDate[dates[i - 1 - back]] ?? 0) }
            return acute
        }
        // Fitness minus fatigue (42 and 7 day means), from the first day with load.
        var ffSeries = [Double?](repeating: nil, count: n)
        let banDates = loadByDate.keys.filter { loadByDate[$0]! > 0 }.sorted()
        if let first = banDates.first {
            let aFit = 1 - exp(-1.0 / 42), aFat = 1 - exp(-1.0 / 7)
            var wanted: [String: Int] = [:]; for (i, d) in dates.enumerated() { wanted[d] = i }
            var ctl = 0.0, atl = 0.0, d = first
            let end = dates[n - 1], ready = Day.shift(first, 42)
            var guardN = 0
            while d <= end && guardN < 4000 {
                if let i = wanted[d], d >= ready { ffSeries[i] = ctl - atl }
                let L = loadByDate[d] ?? 0
                ctl += aFit * (L - ctl); atl += aFat * (L - atl)
                d = Day.shift(d, 1); guardN += 1
            }
        }
        var runMinByDate: [String: Double] = [:]
        for sn in sessions where sn.type == "run" && !sn.date.isEmpty {
            if let m = sn.session.durationMin, m != 0, !m.isNaN { runMinByDate[sn.date] = (runMinByDate[sn.date] ?? 0) + m }
        }
        for r in healthRuns { if let m = r.session.durationMin, m != 0 { runMinByDate[r.date] = (runMinByDate[r.date] ?? 0) + m } }
        let activitySeries: [Double?] = (0..<n).map { i in
            if i == 0 { return nil }
            guard let y = entries[i - 1], let steps = y.steps, !steps.isNaN else { return nil }
            return max(0, steps - 160 * (runMinByDate[dates[i - 1]] ?? 0))
        }
        // When you train: the hour you usually start, from sessions that recorded it and runs Health recorded.
        var startHours: [Double] = []
        func localHours(_ ms: Double) -> Double {
            let secs = ms / 1000
            let off = Double(inp.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: secs)))
            let local = secs + off
            let inDay = local - (local / 86400).rounded(.down) * 86400
            let h = (inDay / 3600).rounded(.down), m = ((inDay - h * 3600) / 60).rounded(.down)
            return h + m / 60
        }
        for sn in sessions { if let t = sn.session.startedAt, t != 0, !t.isNaN { startHours.append(localHours(t)) } }
        for e in entries { for r in e?.appleRuns ?? [] { if let t = r.startMs { startHours.append(localHours(t)) } } }
        let trainHour: Double? = startHours.count >= 5 ? JS.median(Array(startHours.suffix(30))) : nil
        // Lighter than your trend this morning: more than 1% under it costs a point per further 1%.
        let hydrationSeries: [Double?] = dates.map { d in
            guard let today = inp.weighIns.points.first(where: { $0.date == d }) else { return nil }
            let before = inp.weighIns.before(d)
            if before.points.count < 5 { return nil }
            guard let trend = before.on(Day.shift(d, -1)), trend > 0 else { return nil }
            let under = (trend - today.weight) / trend * 100
            return under > 1 ? max(-clampZ, -(under - 1)) : 0
        }
        let nadirSeries = pick { e in e.hrNadirFrac.flatMap { $0.isNaN ? nil : -$0 } }
        let bedRaw = pick { clockMinutes($0.bedClock) }
        let bedMedian = JS.median(bedRaw.compactMap { $0 }.map { $0 < 720 ? $0 + 1440 : $0 })
        let bedSeries: [Double?] = bedRaw.map { v in
            guard let v, let bm = bedMedian else { return nil }
            let x = v < 720 ? v + 1440 : v
            var d = x - bm
            if d > 720 { d -= 1440 } else if d < -720 { d += 1440 }
            return -(bm + d)
        }

        // Which muscles today asks for, and what is left in them.
        func areasOf(_ list: [(name: String?, area: String?)]) -> [String] {
            var out: [String] = []
            for ex in list {
                guard let name = ex.name, !name.isEmpty else { continue }
                let a = (ex.area ?? "").isEmpty ? inp.guess?(name)?.primary : ex.area
                if let a, !a.isEmpty, a != "full_body", !out.contains(a) { out.append(a) }
            }
            return out
        }
        let asOfDay = dates[n - 1]
        var planKind: String? = nil, planAreas: [String] = []
        for slot in ["am", "pm"] {
            guard let b = inp.weekplan["\(asOfDay):\(slot)"], !b.type.isEmpty else { continue }
            if b.type == "strength" && planKind == nil {
                planKind = "lift"
                planAreas = areasOf((b.details?.exercises ?? []).map { ($0.name, $0.area) })
            } else if b.type == "run" && planKind == nil {
                planKind = "run"; planAreas = runAreas
            }
        }
        let tissueSessions = sessions.filter { ($0.type == "strength" || $0.type == "run") && !$0.date.isEmpty } + healthRuns
        var areasByDate: [String: [String]] = [:]
        for sn in sessions where !sn.date.isEmpty {
            let a = sn.type == "run" ? runAreas : areasOf(sn.exercises.map { ($0.name, $0.area) })
            var cur = areasByDate[sn.date] ?? []
            for x in a where !cur.contains(x) { cur.append(x) }
            areasByDate[sn.date] = cur
        }
        for e in entries where !(e?.appleRuns ?? []).isEmpty {
            var cur = areasByDate[e!.date] ?? []
            for x in runAreas where !cur.contains(x) { cur.append(x) }
            areasByDate[e!.date] = cur
        }
        if !planAreas.isEmpty && areasByDate[asOfDay] == nil { areasByDate[asOfDay] = planAreas }
        var damageMemo: [String: [String: Double]] = [:]
        func damageBefore(_ d: String) -> [String: Double] {
            if let m = damageMemo[d] { return m }
            let m = tissueDamage(tissueSessions.filter { $0.date < d }, asOf: d, hrRefs: refs)
            damageMemo[d] = m
            return m
        }
        var capOf: [String: Double] = [:]
        if !tissueSessions.isEmpty {
            var hist: [String: [Double]] = [:]
            var k = min(90, n) - 1
            while k >= 0 {
                for (a, v) in damageBefore(dates[n - 1 - k]) { hist[a, default: []].append(v) }
                k -= 3
            }
            for (a, list) in hist {
                let v = list.filter { $0 > 0 }.sorted()
                if v.count >= 5 { capOf[a] = v[min(v.count - 1, JS.int((0.9 * Double(v.count)).rounded(.down)))] }
            }
        }
        let localSeries: [Double?] = dates.map { d in
            let want = (areasByDate[d] ?? []).filter { (capOf[$0] ?? 0) > 0 }
            if want.isEmpty { return nil }
            let dm = damageBefore(d)
            let spent = want.reduce(0.0) { $0 + (1 - exp(-(dm[$1] ?? 0) / capOf[$1]!)) } / Double(want.count)
            return max(-clampZ, -2.5 * spent)
        }
        // Jet lag: the hours of a time-zone shift in the last fortnight not yet caught up.
        let jetSeries: [Double?] = dates.map { d in
            let from = Day.shift(d, -14)
            let known = inp.tzLog.keys.filter { $0 <= d && $0 >= from }.sorted()
            if known.count < 2 { return nil }
            var change: (at: String, h: Double)? = nil
            for k in 1..<known.count where inp.tzLog[known[k]] != inp.tzLog[known[k - 1]] {
                change = (known[k], abs(inp.tzLog[known[k]]! - inp.tzLog[known[k - 1]]!) / 60)
                if inp.ownRules {
                    // The short way round. The clock moves about an hour a day after flying east,
                    // an hour and a half after flying west (Eastman and Burgess 2009).
                    let by = shortWay((inp.tzLog[known[k]]! - inp.tzLog[known[k - 1]]!) / 60)
                    let days = Double(Day.between(known[k], d)), left = max(0, abs(by) - days * (by > 0 ? 1 : 1.5))
                    change = (d, left)
                }
            }
            guard let c = change else { return nil }
            let left = max(0, c.h - Double(Day.between(c.at, d)))
            return left > 0 ? -min(1.5, left / 3) : nil
        }

        // Form: how well the last few sessions went against your own trend, judged only on
        // what was known the morning before each day.
        var formSeries = [Double?](repeating: nil, count: n)
        let perf = sessions.filter { !$0.date.isEmpty && ($0.type == "strength" || $0.type == "run") }
        let sDates = Array(Set(perf.map(\.date) + healthRuns.map(\.date))).sorted()
        var inWin: [String: SignalEntry] = [:]; for (i, d) in dates.enumerated() { if let e = entries[i] { inWin[d] = e } }
        if sDates.count >= formMin {
            let firstDay = dates[max(0, n - formCausalDays)]
            var pDates: [String] = []
            var d = Day.shift(firstDay, -formHistoryDays), g = 0
            while d <= dates[n - 1] && g < 4000 { pDates.append(d); d = Day.shift(d, 1); g += 1 }
            var pIdx: [String: Int] = [:]; for (i, x) in pDates.enumerated() { pIdx[x] = i }
            func levelBefore(_ day: String) -> Double? {
                let from = Day.shift(day, -formHistoryDays)
                let these = perf.filter { $0.date < day && $0.date >= from }
                let outs = performanceOutcomes(these, dates: pDates, entry: { pDates[$0] < day ? (inWin[pDates[$0]] ?? SignalEntry()) : nil }, idxOf: pIdx, skipWeeks: nil, inp)
                    .enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element)
                guard outs.count >= formMin else { return nil }
                var spread: [String: Double] = [:]
                for k in ["lift", "run"] {
                    let v = outs.filter { $0.kind == k }.map(\.r)
                    if v.count < 4 { continue }
                    let m = sum(v) / Double(v.count)
                    let s = Signal.sd(v, m)
                    if s > 1e-6 { spread[k] = s }
                }
                let ys = outs.filter { spread[$0.kind] != nil }.suffix(formN).map { $0.r / spread[$0.kind]! }
                return ys.count >= formMin ? sum(Array(ys)) / Double(ys.count) : nil
            }
            var last: Double? = nil, lastKey: String? = nil
            for (i, d) in dates.enumerated() where d >= firstDay {
                guard let key = sDates.last(where: { $0 < d }) else { continue }
                if key != lastKey { last = levelBefore(Day.shift(key, 1)); lastKey = key }
                formSeries[i] = last
            }
        }

        // Wake time, unwrapped around its median, and its fortnightly spread.
        let wakeMin = pick { clockMinutes($0.wakeClock) }
        let wakeMedian = JS.median(wakeMin.compactMap { $0 })
        let unwrapped: [Double?] = wakeMin.map { v in
            guard let v, let wm = wakeMedian else { return nil }
            var d = v - wm
            if d > 720 { d -= 1440 } else if d < -720 { d += 1440 }
            return wm + d
        }
        let regMid = 50.0, regScale = 25.0
        let regSeries: [Double?] = unwrapped.indices.map { i in
            let back = unwrapped[max(0, i - 13)...i].compactMap { $0 }
            if back.count < 4 { return nil }
            let m = sum(back) / Double(back.count)
            return max(-clampZ, min(clampZ, (regMid - Signal.sd(back, m)) / regScale))
        }
        let drinkMask = entries.map { e in (e?.alcohol ?? 0) > 0 }
        let unwellMask = entries.map { e in (e?.unwell ?? 0) > 0 }
        let tagMask = entries.map { e in (e?.tagStress ?? 0) > 0 || (e?.tagTravel ?? 0) > 0 || (e?.tagCaffeine ?? 0) > 0 }
        let mask = (0..<n).map { drinkMask[$0] || unwellMask[$0] || tagMask[$0] }
        let hrv = SignalChannel.off   // HRV_ENABLED is false: no source, no series.
        let regularity: SignalChannel = {
            let obs = regSeries.compactMap { $0 }
            guard !obs.isEmpty else { return .off }
            let last = regSeries.last { $0 != nil }!!
            let M = min(1, Double(obs.count) / 14)
            return SignalChannel(n: obs.count, nEff: Double(obs.count), M: M, z: last, zAcute: last, available: true, zSeries: regSeries, zAcuteSeries: regSeries)
        }()
        let channels: [String: SignalChannel] = [
            "hrv": hrv,
            "rhr": hrv.available ? normalise(rhrSeries, mask: mask, twoSided: true) : normalise(rhrSeries, mask: mask, upperOnly: true, leastSpread: inp.ownRules ? 1.5 : nil),
            "load": normalise(loadSeries, mask: mask, invert: true),
            "fitFatigue": normalise(ffSeries, mask: mask),
            "activity": normalise(activitySeries, mask: mask, invert: true),
            "nadir": normalise(nadirSeries, mask: mask, negativeOnly: true),
            "bedtime": normalise(bedSeries, mask: mask, negativeOnly: true),
            "localFatigue": absolute(localSeries),
            "jetLag": absolute(jetSeries),
            "hydration": absolute(hydrationSeries),
            "form": normalise(formSeries, mask: mask),
            "sleep": absolute(pick { lastNightZ($0.durationHrs, need) }),
            "wake": normalise(pick { $0.awake }, invert: true),
            "resp": banded(pick { $0.respiratoryRate }, band: 1.0, scale: 1.0, mask: mask, upper: inp.ownRules),
            "temp": banded(pick { $0.temperatureDeviation }, band: 0.20, scale: 0.30, mask: mask, centre: 0, upper: inp.ownRules),
            "regularity": regularity,
        ]
        let firstIdx = entries.firstIndex { $0 != nil }
        let possible = firstIdx == nil ? span : min(span, max(1, n - firstIdx!))
        return SignalWindow(dates: dates, entries: entries, channels: channels, sleepNeed: need, formLevels: formSeries, ffLevels: ffSeries,
                            trainHour: trainHour, hrRefs: refs, wakeMinutes: wakeMin, drinkMask: drinkMask, unwellMask: unwellMask, baselineMask: mask,
                            planKind: planKind, planAreas: planAreas, drankLastNight: drinkMask[n - 1],
                            observedNights: presentCount, windowNights: possible,
                            completeness: min(1, Double(presentCount) / Double(possible)), loadByDate: loadByDate, ownRules: inp.ownRules)
    }
}
