import Foundation

/* Training load (computeLoad): mechanical (kg moved, bodyweight counted) and cardio (run
   minutes x intensity), each as a 7-day acute and 42-day chronic average, flagged against your
   own year of differences; and hard sets per muscle group, this week against the four before. */
public enum Load {
    public static let tauAcute = 7.0, tauChronic = 42.0, flagPercentile = 0.90
    public static let runIntensity: [String: Double] = ["easy": 1.0, "long": 1.1, "recovery": 0.8, "tempo": 1.6, "threshold": 1.6,
                                                        "interval": 1.9, "sprint": 1.9, "fartlek": 1.5, "hills": 1.7, "race": 2.0]

    public struct Channel: Equatable {
        public var available: Bool
        public var acute: Double? = nil, chronic: Double? = nil, delta: Double? = nil
        public var flagged: Bool? = nil
        public var cut: Double? = nil, low: Double? = nil
        public var histN: Int? = nil
    }
    public struct HardSets: Equatable { public var area: String; public var label: String; public var week: Double; public var typical: Double }
    public struct Result: Equatable { public var mechanical: Channel; public var cardio: Channel; public var hardSets: [HardSets] }

    public static func ewmaSeries(_ vals: [Double], tau: Double) -> [Double] {
        let alpha = 1 - exp(-1 / tau)
        var acc = 0.0
        return vals.map { acc = acc + alpha * ($0 - acc); return acc }
    }
    static func loadFactor(_ e: Session.LoggedExercise, _ L: ExerciseLibrary, guessId: ((String) -> String?)?) -> Double {
        if let lf = L[e.exerciseId]?.loadFactor, lf != 0 { return lf }
        if let g = guessId?(e.name ?? ""), let lf = L[g]?.loadFactor { return lf }
        return 0
    }
    /// exerciseLoad: reps x (bodyweight x the share of it the movement lifts + added weight).
    public static func exerciseLoad(_ e: Session.LoggedExercise, bodyweight bw: Double?, _ L: ExerciseLibrary, guessId: ((String) -> String?)? = nil) -> Double {
        let lf = loadFactor(e, L, guessId: guessId)
        guard lf != 0, let bw, bw > 0 else { return e.volume ?? 0 }
        let reps = (e.repsPerSet?.isEmpty == false) ? e.repsPerSet!.reduce(0, +) : (e.sets ?? 0) * (e.reps ?? 0)
        guard reps > 0 else { return e.volume ?? 0 }
        return reps * (bw * lf + (e.weight.flatMap { $0.isNaN ? nil : $0 } ?? 0))
    }
    public static func sessionLoad(_ s: Session, bodyweight: Double?, _ L: ExerciseLibrary, guessId: ((String) -> String?)? = nil) -> Double {
        guard let ex = s.exercises, !ex.isEmpty else { return s.totalVolume ?? 0 }
        return ex.reduce(0) { $0 + exerciseLoad($1, bodyweight: bodyweight, L, guessId: guessId) }
    }

    /// - sessions: every logged session, in the app's stored order.
    /// - bodyweight: the trend weight on a date, nil with no weigh-ins.
    /// - areaLabels: BODY_AREAS.
    public static func compute(asOf date: String, sessions: [Session], bodyweight: (String) -> Double?,
                               areaLabels: [String: String], library L: ExerciseLibrary, guessId: ((String) -> String?)? = nil) -> Result {
        let span = 365
        let dates = (0..<span).map { Day.shift(date, -(span - 1 - $0)) }
        var index: [String: Int] = [:]; for (i, d) in dates.enumerated() { index[d] = i }
        var mech = Array(repeating: 0.0, count: span), cardio = Array(repeating: 0.0, count: span)
        var hard = Array(repeating: [(String, Double)](), count: span)   // keeps first-seen order, like an object
        for s in sessions {
            guard let i = index[s.date] else { continue }
            if s.type == "strength" {
                mech[i] += sessionLoad(s, bodyweight: bodyweight(s.date), L, guessId: guessId)
                for ex in s.exercises ?? [] {
                    guard let a = ex.area, !a.isEmpty, let n = ex.sets, n != 0 else { continue }
                    if Progression.isPowerEffort(ex.asPlanned, reps: ex.reps, repsPerSet: ex.repsPerSet, L) { continue }
                    if let k = hard[i].firstIndex(where: { $0.0 == a }) { hard[i][k].1 += n } else { hard[i].append((a, n)) }
                }
            } else if s.type == "run" {
                cardio[i] += (s.durationMin ?? 0) * (runIntensity[s.runType ?? ""] ?? 1.0)
            } else if s.type == "cardio" {
                cardio[i] += (s.durationMin ?? 0) * (s.cardioEffort == "hard" ? 1.6 : 1.0)
            }
        }
        func channel(_ vals: [Double]) -> Channel {
            guard vals.contains(where: { $0 > 0 }) else { return Channel(available: false) }
            let acute = ewmaSeries(vals, tau: tauAcute), chronic = ewmaSeries(vals, tau: tauChronic)
            let delta = zip(acute, chronic).map { $0 - $1 }
            let first = vals.firstIndex { $0 > 0 }!
            let hist = Array(delta[max(0, first)..<(delta.count - 1)]).filter { $0.isFinite }
            let sorted = hist.sorted()
            let cut: Double? = sorted.isEmpty ? nil : sorted[min(sorted.count - 1, JS.int((flagPercentile * Double(sorted.count)).rounded(.down)))]
            let now = delta.last!
            return Channel(available: true, acute: JS.round(acute.last!), chronic: JS.round(chronic.last!), delta: JS.round(now),
                           flagged: cut != nil && hist.count >= 60 && now > cut! && now > 0,
                           cut: cut.map(JS.round), low: sorted.isEmpty ? nil : JS.round(sorted[JS.int((0.10 * Double(sorted.count)).rounded(.down))]),
                           histN: hist.count)
        }
        var week: [(String, Double)] = [], prior: [(String, Double)] = []
        func add(_ into: inout [(String, Double)], _ a: String, _ n: Double) {
            if let k = into.firstIndex(where: { $0.0 == a }) { into[k].1 += n } else { into.append((a, n)) }
        }
        for i in 0..<span {
            let back = span - 1 - i
            for (a, n) in hard[i] { if back < 7 { add(&week, a, n) } else if back < 35 { add(&prior, a, n) } }
        }
        var areas = week.map(\.0); for (a, _) in prior where !areas.contains(a) { areas.append(a) }
        let w = Dictionary(uniqueKeysWithValues: week), p = Dictionary(uniqueKeysWithValues: prior)
        let rows = areas.map { HardSets(area: $0, label: areaLabels[$0] ?? $0, week: w[$0] ?? 0, typical: JS.round((p[$0] ?? 0) / 4)) }
        let stable = rows.enumerated().sorted { ($1.element.week, $0.offset) < ($0.element.week, $1.offset) }.map(\.element)
        return Result(mechanical: channel(mech), cardio: channel(cardio), hardSets: stable)
    }
}

/* Weigh-ins (bodyweightTimeline) and the trend weight on a date (bodyweightOn): each weigh-in
   moves an exponentially smoothed trend by a share set by the days since the last one (seven-day
   time constant). Carried forward from the last weigh-in and backward from the first; a tenth of
   a kilo. */
public struct BodyweightLine {
    public static let trendTauDays = 7.0
    /// bodymetrics:<date> records with a weight above zero, in date order.
    public private(set) var points: [(date: String, weight: Double)]
    private var trend: [Double] = []
    public init(_ points: [(date: String, weight: Double)]) {
        self.points = points.enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element)
        var t: Double? = nil, last = ""
        for r in self.points {
            if let t0 = t {
                let gap = max(1, Double(Day.between(last, r.date)))
                let a = 1 - exp(-gap / Self.trendTauDays)
                t = t0 + a * (r.weight - t0)
            } else { t = r.weight }
            last = r.date
            trend.append(t!)
        }
    }
    public var isEmpty: Bool { points.isEmpty }
    /// bodyweightOn(timeline, date).
    public func on(_ date: String) -> Double? {
        guard !points.isEmpty else { return nil }
        let k = points.lastIndex { $0.date <= date }
        return k.map { JS.round(trend[$0] * 10) / 10 } ?? points[0].weight
    }
    /// The weigh-ins strictly before a date, as their own timeline.
    public func before(_ date: String) -> BodyweightLine { BodyweightLine(points.filter { $0.date < date }) }
}

/* guessTagsFromLibrary: the library entry whose longest alias appears in a typed name, hyphens,
   quotes, brackets and extra spaces ignored on both sides. Ties go to the first in library order. */
public struct LibraryGuess {
    public struct Hit: Equatable { public var exerciseId: String; public var primary: String?; public var secondary: String?; public var movement: String? }
    let aliases: [(a: String, len: Int, id: String)]
    let library: ExerciseLibrary
    /// Answers by name as given: the same few names are asked for over and over.
    final class Memo: @unchecked Sendable { var hits: [String: Hit?] = [:]; let lock = NSLock() }
    let memo = Memo()
    /// - order: the library's ids in its own key order.
    public init(order: [String], library: ExerciseLibrary) {
        self.library = library
        var out: [(String, Int, String)] = []
        for id in order { for a in library[id]?.aliases ?? [] { let n = Self.norm(a); out.append((n, n.utf16.count, id)) } }
        aliases = out
    }
    static let dash = try! NSRegularExpression(pattern: "[\\u2010-\\u2015\\-]")
    static let punct = try! NSRegularExpression(pattern: "[\\u2018\\u2019'()\\[\\],.]")
    static let space = try! NSRegularExpression(pattern: "\\s+")
    public static func norm(_ t: String) -> String {
        func rep(_ re: NSRegularExpression, _ s: String, _ w: String) -> String { re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: w) }
        var s = t.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        s = rep(dash, s, " "); s = rep(punct, s, ""); s = rep(space, s, " ")
        return s
    }
    public func callAsFunction(_ name: String) -> Hit? {
        memo.lock.lock(); let kept = memo.hits[name]; memo.lock.unlock()
        if let kept { return kept }
        let hit = guess(name)
        memo.lock.lock(); memo.hits[name] = .some(hit); memo.lock.unlock()
        return hit
    }
    func guess(_ name: String) -> Hit? {
        let n = Self.norm(name)
        var best: Hit? = nil, bestLen = 0
        for e in aliases where e.len > bestLen && n.contains(e.a) {
            bestLen = e.len
            let ex = library[e.id]
            best = Hit(exerciseId: e.id, primary: ex?.area, secondary: ex?.secondaryArea, movement: ex?.movement)
        }
        return best
    }
}
