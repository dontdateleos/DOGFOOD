import Foundation

/* A NORMAL THAT FOLLOWS THE CYCLE (the app's own rule, off unless the person turns it on).
   Resting heart rate, skin temperature and breathing rate run a little higher in the second half
   of a menstrual cycle, so against one flat baseline every second half reads as mild strain.
   With cycle start dates to go by, each morning is compared with the same half of earlier cycles:
   the two halves are lined up on their own medians before the baseline is taken (Cycle.aligned).

   - A cycle starts on a day with flow that has none in the nine days before it, fifteen days or
     more after the start before (spotting mid-cycle is not a start).
   - The usual length is the median of the last three to six full cycles (two are enough to
     begin); lengths outside 15 to 60 days are a period not logged, and do not count.
   - The halves split at estimated ovulation: the cycle's length less 14 days. A finished cycle
     of 21 to 45 days uses its own length, the one under way the usual length.
   - More than a week past the usual length with no new start, the phase is not known and the
     morning is left as it is. With fewer than two full cycles nothing is changed at all. */
public enum Cycle {
    public static let minCycles = 2, maxCycles = 6, lutealDays = 14
    public static let shortest = 15, longest = 60, startGapDays = 10, overdueDays = 7, minPerPhase = 5

    public struct Model: Equatable {
        public var starts: [String]
        /// The usual length in days, and how many full cycles it is the median of.
        public var length: Int
        public var cycles: Int
    }

    /// The first day of each period, from the days that had flow.
    public static func starts(flowDays: [String]) -> [String] {
        let days = Array(Set(flowDays.filter { Day.number($0) != nil })).sorted()
        var out: [String] = [], last: String? = nil
        for d in days {
            // Spotting mid-cycle is not a new cycle: a start is also fifteen days or more after the one before.
            if last.map({ Day.between($0, d) >= startGapDays }) ?? true, out.last.map({ Day.between($0, d) >= shortest }) ?? true { out.append(d) }
            last = d
        }
        return out
    }

    /// Nil with fewer than two full cycles: still learning.
    public static func model(_ starts: [String]) -> Model? {
        let s = Array(Set(starts.filter { Day.number($0) != nil })).sorted()
        guard s.count >= 2 else { return nil }
        let lengths = zip(s, s.dropFirst()).map { Day.between($0, $1) }.filter { $0 >= shortest && $0 <= longest }.suffix(maxCycles)
        guard lengths.count >= minCycles, let m = JS.median(lengths.map(Double.init)) else { return nil }
        return Model(starts: s, length: JS.int(JS.round(m)), cycles: lengths.count)
    }

    /// The half of the cycle a day falls in: 1 before estimated ovulation, 2 after. Nil when not known.
    public static func phase(_ date: String, _ m: Model) -> Int? {
        guard let s = m.starts.last(where: { $0 <= date }) else { return nil }
        let k = Day.between(s, date)
        var len = m.length
        if let next = m.starts.first(where: { $0 > date }) {
            let own = Day.between(s, next)
            if own >= 21 && own <= 45 { len = own } else if k >= m.length + overdueDays { return nil }
        } else if k >= m.length + overdueDays { return nil }
        return k < max(5, len - lutealDays) ? 1 : 2
    }

    /// The mornings with each half lined up on its own median (and both set on the median of all
    /// of them), for resting heart rate, breathing rate and temperature. A reading that needs both
    /// halves to have five mornings; otherwise it is left as it is.
    static func aligned(_ entries: [SignalEntry?], dates: [String], _ m: Model) -> [SignalEntry?] {
        let phases = dates.map { phase($0, m) }
        var out = entries
        /// `centre`: where both halves are set. Nil: on the median of all the mornings, so the level stays yours.
        func line(_ f: WritableKeyPath<SignalEntry, Double?>, centre: Double? = nil) {
            func vals(_ p: Int) -> [Double] { out.indices.compactMap { i in phases[i] == p ? out[i]?[keyPath: f] : nil }.filter { !$0.isNaN } }
            let a = vals(1), b = vals(2)
            guard a.count >= minPerPhase, b.count >= minPerPhase, let ma = JS.median(a), let mb = JS.median(b), let all = centre ?? JS.median(a + b) else { return }
            for i in out.indices {
                guard let p = phases[i], let v = out[i]?[keyPath: f] else { continue }
                out[i]![keyPath: f] = v - (p == 1 ? ma : mb) + all
            }
        }
        // Temperature is already a difference from your own nights, read against zero: each half's own middle is its zero.
        line(\.restingHR); line(\.respiratoryRate); line(\.temperatureDeviation, centre: 0)
        return out
    }
}
