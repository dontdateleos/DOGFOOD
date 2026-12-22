import Foundation
import Engine
import StoreCore

/* THE TARGET CORRECTS ITSELF. A formula knows what people your size burn on average; your own
   scale and meals say what you burn. Over the last six weeks: calories eaten, less what the
   change in weight stored or gave up (7,700 kcal a kg), is what you really used. The gap between
   that and the formula moves the target.

   Careful by design: it needs two weeks of meals and weigh-ins, trusts the formula until the
   evidence outweighs it (water moves the scale by a kilo on its own), moves on Mondays only, by at
   most 100 a week, and never goes further than 500 from the formula. Stop logging and it walks back. Meals you forget to
   log about as often every week come out in the wash: the target is in the calories you log.
   Nothing is stored; it is read from the records each time. docs/swift/FUEL-AUDIT.md has the test
   on made-up people. */
extension Pillars {
    public struct Learned: Equatable {
        /// Calories a day to add to the formula's (negative: take off).
        public var adj: Double
        /// Days of meals and weigh-ins it was read from.
        public var days: Int, weighIns: Int
        /// What the scale did, kg a week.
        public var kgWeek: Double
    }
    static let learnWindow = 42, learnMinDays = 14, learnMinWeighs = 6, learnMinSpan = 14
    static let learnMax = 500.0, learnStep = 100.0, learnWeeks = 10
    static let kcalPerKgBody = 7700.0
    /// How far the formula is usually out (kcal a day), the scale's day-to-day noise (kg), and the
    /// slow water shift a month can hide (kg).
    static let formulaSd = 250.0, scaleSd = 0.5, waterSd = 0.4
    /// Under half of what the day should need: a day only partly logged, left out.
    static let partDay = 0.5

    /// The correction for a day, as of that week's Monday; nil until there is enough to go on.
    public func learned(_ d: String) -> Learned? {
        let monday = Day.weekStart(d)
        return learnMemo.get(monday) {
            // Week by week up to this Monday, a step at a time.
            let line = Self.weighIns(records)
            guard line.points.contains(where: { $0.date < monday }) else { return nil }
            var gaps: [String: Double?] = [:], out: Learned? = nil
            for k in (0..<Self.learnWeeks).reversed() {
                let now = learn(asOf: Day.shift(monday, -7 * k), line, &gaps), was = out?.adj ?? 0
                if now == nil && out == nil { continue }
                var l = now ?? out!
                l.adj = max(was - Self.learnStep, min(was + Self.learnStep, now?.adj ?? 0))
                out = now == nil && l.adj == 0 ? nil : l
            }
            return out
        }
    }

    func learn(asOf t: String, _ line: BodyweightLine, _ seenGaps: inout [String: Double?]) -> Learned? {
        let from = Day.shift(t, -Self.learnWindow)
        let pts = line.points.filter { $0.date >= from && $0.date < t }
        guard pts.count >= Self.learnMinWeighs, let a = Day.number(pts[0].date), let z = Day.number(pts[pts.count - 1].date),
              z - a >= Self.learnMinSpan else { return nil }
        // Eaten against the formula, on the days logged in full.
        let facts = bodyFacts(t)
        var gaps: [Double] = []
        for i in 1...Self.learnWindow {
            let dd = Day.shift(t, -i)
            if seenGaps[dd] == nil {
                var g: Double? = nil
                if let e = fullDay(dd), let w = line.on(dd), w > 0 {
                    let need = resting(w, facts).cal + sessionKcal(dd, w)
                    if e.cal >= need * Self.partDay { g = e.cal - need }
                }
                seenGaps[dd] = .some(g)
            }
            if let g = seenGaps[dd] ?? nil { gaps.append(g) }
        }
        guard gaps.count >= Self.learnMinDays else { return nil }
        // The scale's slope, and how sure it is.
        let xs = pts.map { Double((Day.number($0.date) ?? a) - a) }, ys = pts.map(\.weight), n = Double(pts.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return nil }
        let slope = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
        let rss = zip(xs, ys).reduce(0) { r, p in let e = p.1 - my - slope * (p.0 - mx); return r + e * e }
        let noise = max(Self.scaleSd, (rss / max(1, n - 2)).squareRoot())
        let slopeVar = noise * noise / sxx + pow(Self.waterSd / Double(z - a), 2)
        let m = Double(gaps.count), gap = gaps.reduce(0, +) / m
        let gapVar = gaps.reduce(0) { $0 + ($1 - gap) * ($1 - gap) } / max(1, m - 1) / m
        let seen = gap - Self.kcalPerKgBody * slope
        let v = gapVar + Self.kcalPerKgBody * Self.kcalPerKgBody * slopeVar, prior = Self.formulaSd * Self.formulaSd
        let adj = Self.clamp(seen * prior / (prior + v), -Self.learnMax, Self.learnMax)
        return Learned(adj: adj, days: gaps.count, weighIns: pts.count, kgWeek: slope * 7)
    }

    /// A day whose food looks logged in full: Health's, or two meals or more, and 800 calories.
    func fullDay(_ d: String) -> Effective? {
        let e = eaten(d)
        return (e.fromHealth || e.mealCount >= 2) && e.cal >= 800 ? e : nil
    }
}

/// Values worked out the first time each is asked for, by key (thread-safe).
final class KeyMemo<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [String: T] = [:]
    func get(_ k: String, _ make: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        if let v = kept[k] { return v }
        let n = make(); kept[k] = n; return n
    }
}
