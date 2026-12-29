import Foundation

/* SESSION PERFORMANCE (sessionPerformance, performanceForDates, planPerformance): how a session
   went on the same scale as Charge. 50 is a typical session of that kind for you, 100 your best,
   0 your worst. The measurement the score learns from (performanceOutcomes) as a percentile of
   your own sessions of the kind; fewer than eight of them and a 3% spread is assumed. A lift with
   no trend yet is judged against what the plan asked of it that day. */
public enum Performance {
    public struct Score: Equatable {
        public var kind: String
        public var score: Int
        public var pct: Double
        public var early: Bool
        public var vsPlan = false
        public init(kind: String, score: Int, pct: Double, early: Bool, vsPlan: Bool = false) {
            self.kind = kind; self.score = score; self.pct = pct; self.early = early; self.vsPlan = vsPlan
        }
    }
    /// A planned lift as planPerformance reads it: the first planned weight and reps.
    public struct PlannedLift { public var name: String; public var weight: Double; public var reps: Double
        public init(name: String, weight: Double, reps: Double) { self.name = name; self.weight = weight; self.reps = reps } }
    /// The plan for a day and slot: its type and its lifts (nil: nothing planned there).
    public typealias PlanLookup = (_ date: String, _ slot: String) -> (type: String, lifts: [PlannedLift])?

    /// normalCdf (Abramowitz and Stegun 26.2.17).
    public static func normalCdf(_ z: Double) -> Double {
        let t = 1 / (1 + 0.2316419 * abs(z))
        let d = 0.3989423 * exp(-z * z / 2)
        let p = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))))
        return z > 0 ? 1 - p : p
    }

    static func skipped(_ sn: TrainingRecord, _ weeks: Set<String>) -> Bool {
        sn.deload || (!sn.date.isEmpty && weeks.contains(Day.weekStart(sn.date)))
    }

    /// planPerformance: each lift's best set (estimated max, reps 1-12) against the planned weight
    /// for the planned reps; hitting the plan is 50.
    public static func planPerformance(_ sn: TrainingRecord, plan: PlanLookup) -> Score? {
        guard sn.type == "strength" else { return nil }
        var lifts: [PlannedLift]? = nil
        for sl in [sn.session.slot, "am", "pm"].compactMap({ $0 }).filter({ !$0.isEmpty }) {
            if let b = plan(sn.date, sl), b.type == "strength" { lifts = b.lifts; break }
        }
        let planned = lifts ?? []
        var ratios: [Double] = []
        for ex in sn.exercises {
            if ex.repsPrefilled { continue }
            let name = JS.trimLower(ex.name ?? "")
            guard let pl = planned.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == name }) else { continue }
            let pw = pl.weight, pr = pl.reps
            guard pw > 0, pr >= 1, pr <= 12 else { continue }
            let ws: [Double?] = (ex.weightPerSet?.isEmpty == false) ? ex.weightPerSet! : [ex.weight]
            let reps: [Double?] = (ex.repsPerSet?.isEmpty == false) ? ex.repsPerSet!.map { $0 } : [ex.reps]
            var best: Double? = nil
            for (k, rp) in reps.enumerated() {
                let pick = k < ws.count && ws[k] != nil ? ws[k] : ws[0]
                let w = (pick ?? 0).isNaN ? 0 : (pick ?? 0), n = rp ?? 0
                if w > 0, n >= 1, n <= 12, let v = Signal.e1RM(w, n, nil), v != 0, best == nil || v > best! { best = v }
            }
            if let b = best, let target = Signal.e1RM(pw, pr, nil), target != 0 { ratios.append(max(-0.3, min(0.3, b / target - 1))) }
        }
        if ratios.isEmpty { return nil }
        let r = Signal.sum(ratios) / Double(ratios.count)
        return Score(kind: "lift", score: max(1, min(99, JS.int(JS.round(100 * normalCdf(r / 0.03))))), pct: r, early: true, vsPlan: true)
    }

    static func scored(_ o: Signal.Outcome, _ outs: [Signal.Outcome], date: String) -> Score {
        let others = outs.filter { $0.kind == o.kind && $0.date != date }.map(\.r)
        var mean = 0.0, sd = 0.03, early = true
        if others.count >= 8 {
            mean = Signal.sum(others) / Double(others.count)
            var ss = 0.0
            for x in others { ss += (x - mean) * (x - mean) }
            let s = (ss / Double(others.count - 1)).squareRoot()
            sd = max(0.03, (s == 0 || s.isNaN) ? 0.03 : s)
            early = false
        }
        let score = max(1, min(99, JS.int(JS.round(100 * normalCdf((o.r - mean) / sd)))))
        return Score(kind: o.kind, score: score, pct: o.r, early: early)
    }

    static func outcomes(asOf date: String, _ inp: SignalInputs) -> (outs: [Signal.Outcome], weeks: Set<String>) {
        // Only the days and their mornings are read: the rest of the window is not worked out.
        let win = Signal.mornings(asOf: date, span: 365, inp)
        var idxOf: [String: Int] = [:]; for (i, d) in win.dates.enumerated() { idxOf[d] = i }
        let weeks = Signal.skipWeeks(inp.sessions, inp)
        let outs = Signal.performanceOutcomes(inp.sessions, dates: win.dates, entry: { win.entries[$0] }, idxOf: idxOf, skipWeeks: weeks, inp)
        return (outs, weeks)
    }

    /// sessionPerformance(date): each session that day, on a window that ends that day.
    public static func session(_ date: String, _ inp: SignalInputs, plan: PlanLookup) -> [Score] {
        let (outs, weeks) = outcomes(asOf: date, inp)
        let trend = outs.filter { $0.date == date }
        let liftsThatDay = inp.sessions.filter { $0.date == date && $0.type == "strength" && !skipped($0, weeks) }
        var extra: [Score] = []
        let haveLift = trend.filter { $0.kind == "lift" }.count
        if haveLift < liftsThatDay.count {
            for sn in liftsThatDay.dropFirst(haveLift) { if let p = planPerformance(sn, plan: plan) { extra.append(p) } }
        }
        return trend.map { scored($0, outs, date: date) } + extra
    }

    /// performanceForDates: the scores for each day up to today with a lift or run, on today's
    /// window (an empty list where nothing could be scored).
    public static func forDates(_ dates: [String], _ inp: SignalInputs, plan: PlanLookup) -> [String: [Score]] {
        let want = dates.filter { d in d <= inp.today && inp.sessions.contains { $0.date == d && ($0.type == "strength" || $0.type == "run") } }
        if want.isEmpty { return [:] }
        let (outs, _) = outcomes(asOf: inp.today, inp)
        var out: [String: [Score]] = [:]
        for date in want {
            var list = outs.filter { $0.date == date }.map { scored($0, outs, date: date) }
            let lifts = inp.sessions.filter { $0.date == date && $0.type == "strength" }
            let have = list.filter { $0.kind == "lift" }.count
            for sn in lifts.dropFirst(have) { if let p = planPerformance(sn, plan: plan) { list.append(p) } }
            out[date] = list
        }
        return out
    }
}
