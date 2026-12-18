import Foundation

/* YOUR SLEEP NEED, FROM THE SIGNS OF DEBT. Nothing outside a sleep lab measures the hours a person
   needs, so this does not look for an ideal number. It starts from what you already sleep and asks
   whether that is enough, moving the need up only while signs of debt show:

   1. Catch-up. Someone held short on most nights sleeps much longer when a night is free, so the
      nights lean long (the long quarter sits further above the middle than the short quarter sits
      below it). Someone who sleeps enough and has the odd short night leans the other way. The
      lean, past a quarter hour of noise, counts at 0.15, up to half an hour: free nights already
      lift the mean most of the way (simulated sleepers held 0.75 to 1.5 h short on weekdays came
      out 0.1 to 0.4 h over their need; at 0.3, 0.4 to 1 h over).
   2. Body. If mornings after longer three-night stretches still read clearly better (HRV, resting
      heart rate), more sleep is still paying: a quarter hour up.
   3. Training. The same test on how sessions went: a quarter hour up.

   No sign: the need is what you sleep (the larger of the mean and the middle night, so the odd
   short night does not drag it down). Below 7 h the consensus for adults says to doubt it, so the
   need goes under 7 only when the nights vary enough to have shown a sign, a test had the data to
   run, and nothing showed; never under 6 or over 10.

   The old way (the hours before the best quarter of Charge mornings) fed on itself: Charge is
   partly last night's hours against this very need. */
public enum SleepNeed {
    public static let floorH = 6.0, doubtBelowH = 7.0, ceilH = 10.0
    public static let windowDays = 42, minNights = 21, settledNights = 28
    public static let leanNoiseH = 0.25, leanRate = 0.15, catchUpMaxH = 0.5
    public static let voteH = 0.25, voteT = 2.0, votePairs = 14, voteSpreadH = 0.25
    public static let confirmSpreadH = 0.4
    public static let stepH = 0.25, everyDays = 7

    public struct Estimate: Equatable {
        /// Where the need should be, to the quarter hour.
        public var target: Double
        /// What you sleep: the larger of the mean and the middle night.
        public var base: Double
        public var catchUp: Double
        /// nil: too little to test. true: more sleep still pays.
        public var body: Bool?
        public var training: Bool?
        /// Under 7 h allowed (the nights vary, a test ran, nothing showed).
        public var confirmed: Bool
        public var nights: Int
    }

    /// `nights`: measured main sleeps by the morning's date. `body`: that morning's reading, higher
    /// better. `outcomes`: how a session went that day, higher better.
    /// `stretchNights`: the nights the two tests may read (further back than `nights` for old sessions); `nights` when nil.
    public static func estimate(nights: [String: Double], stretchNights: [String: Double]? = nil, body: [String: Double], outcomes: [(date: String, y: Double)]) -> Estimate? {
        let all = stretchNights ?? nights
        let raw = nights.values.filter { $0 >= 3 && $0 <= 14 }
        guard raw.count >= minNights, let med = JS.median(raw) else { return nil }
        let hs = raw.map { max(med - 3, min(med + 3, $0)) }.sorted()
        let n = hs.count, mean = hs.reduce(0, +) / Double(n)
        let q = max(2, n / 4)
        let lo = hs.prefix(q).reduce(0, +) / Double(q), hi = hs.suffix(q).reduce(0, +) / Double(q)
        let lean = (hi - med) - (med - lo)
        let catchUp = max(0, min(catchUpMaxH, leanRate * (lean - leanNoiseH)))
        let base = max(mean, med)

        // The three nights ending on each morning, when at least two were measured.
        func stretch(_ d: String) -> Double? {
            let v = (0..<3).compactMap { all[Day.shift(d, -$0)] }.filter { $0 >= 3 && $0 <= 14 }
            return v.count >= 2 ? v.reduce(0, +) / Double(v.count) : nil
        }
        let bodyVote = pays(body.compactMap { d, y in stretch(d).map { ($0, y) } })
        let trainVote = pays(outcomes.compactMap { o in stretch(o.date).map { ($0, o.y) } })

        let up = min(1.0, catchUp + (bodyVote == true ? voteH : 0) + (trainVote == true ? voteH : 0))
        let spread = (hs.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(n)).squareRoot()
        let confirmed = n >= settledNights && spread >= confirmSpreadH && up == 0 && (bodyVote != nil || trainVote != nil)
        let floor = confirmed ? floorH : doubtBelowH
        let target = (max(floor, min(ceilH, base + up)) * 4).rounded() / 4
        return Estimate(target: target, base: base, catchUp: catchUp, body: bodyVote, training: trainVote, confirmed: confirmed, nights: n)
    }

    /// Does more sleep still pay? (hours, result) pairs: nil with too few or too little spread in
    /// the hours; true when the result climbs with the hours beyond chance (t of 2 or more).
    static func pays(_ pairs: [(x: Double, y: Double)]) -> Bool? {
        let n = Double(pairs.count)
        guard pairs.count >= votePairs else { return nil }
        let mx = pairs.reduce(0) { $0 + $1.x } / n, my = pairs.reduce(0) { $0 + $1.y } / n
        var sxx = 0.0, syy = 0.0, sxy = 0.0
        for p in pairs { sxx += (p.x - mx) * (p.x - mx); syy += (p.y - my) * (p.y - my); sxy += (p.x - mx) * (p.y - my) }
        guard (sxx / n).squareRoot() >= voteSpreadH, syy > 0 else { return nil }
        let r = sxy / (sxx * syy).squareRoot()
        if r >= 1 { return true }
        return r > 0 && r * ((n - 2) / (1 - r * r)).squareRoot() >= voteT
    }

    public struct Stored: Equatable {
        public var h: Double
        public var at: String
        /// "learning" or "settled".
        public var state: String
        public init(h: Double, at: String, state: String) { self.h = h; self.at = at; self.state = state }
    }

    /// The need to keep after a look today. Nil: leave what is stored (looked within the week, or
    /// too few nights). The first look takes the target; later ones move a quarter hour a week.
    public static func next(today: String, stored: Stored?, estimate: Estimate?) -> Stored? {
        if let s = stored, Day.number(s.at) != nil, (0..<everyDays).contains(Day.between(s.at, today)) { return nil }
        guard let e = estimate else { return nil }
        guard let s = stored else { return Stored(h: e.target, at: today, state: "learning") }
        let h = s.h + max(-stepH, min(stepH, e.target - s.h))
        let settled = e.nights >= settledNights && abs(e.target - s.h) <= stepH
        return Stored(h: h, at: today, state: settled ? "settled" : "learning")
    }
}
