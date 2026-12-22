import Foundation

/* Systemic readiness (computeSystemicReadiness in the app): every input's reading for each day
   of the 60-day window, weighted (learned weights where there are enough sessions, priors
   otherwise), read against your own days so the middle day is 50, then held down by the
   illness, unwell and injury gates.

   Not ported: the confidence interval (ciLow/ciHigh), the HRV extras (saturated, variability,
   shift; HRV is off), termMed and the per-ten restatement of the calibration (display only),
   drinkNote, and recordScoreSample (a debugging log with no effect on the answer). */
public enum Readiness {
    /// SR_WEIGHTS, in the app's key order: every sum over the weights runs in this order.
    public static let weights: [(key: String, w: Double)] = [
        ("form", 0.200), ("fitFatigue", 0.160), ("hrvTrend", 0.136), ("rhrTrend", 0.085), ("rhrAcute", 0.035),
        ("sleepDebt", 0.120), ("sleep", 0.104), ("illnessCh", 0.064), ("hrvAcute", 0.056), ("regularity", 0.040),
        ("activity", 0.040), ("circadian", 0.050), ("localFatigue", 0.080), ("nadir", 0.030), ("bedtime", 0.030),
        ("jetLag", 0.040), ("hydration", 0.030),
    ]
    public static let keys = weights.map(\.key)
    public static let prior: [String: Double] = Dictionary(uniqueKeysWithValues: weights.map { ($0.key, $0.w) })
    public static let kindTilt: [String: [String: Double]] = [
        "lift": ["sleep": 0.75, "sleepDebt": 1.1, "localFatigue": 1.4, "activity": 0.8],
        "run": ["sleep": 1.3, "sleepDebt": 1.1, "localFatigue": 0.8, "activity": 1.3, "circadian": 0.8, "hydration": 1.5],
    ]
    public static let hrvAcuteDamp = 0.5, formInThresh = 0.75, tanhK = 0.8
    public static let minCompleteness = 0.40, minMaturity = 0.30
    public static let stdK = 0.25, stdMinDays = 8, stdPriorSig = 0.2, stdPriorN = 5.0, stdMinSig = 0.08
    public static let learnMinSessions = 12
    public static let injurySevereBlock = 5.0
    public static let blockLengthDefault = 4

    public typealias Parts = [String: Double]   // a component missing that day is absent
    static func has(_ p: Parts, _ k: String) -> Bool { p[k].map { !$0.isNaN } ?? false }

    /// kindPriors: the priors tilted for a lift or a run, renormalised to the same total.
    public static func kindPriors(_ kind: String) -> [String: Double] {
        guard let tilt = kindTilt[kind] else { return prior }
        var out: [String: Double] = [:]
        for (k, w) in weights { out[k] = w * (tilt[k] ?? 1) }
        let total = weights.reduce(0) { $0 + $1.w }
        let now = keys.reduce(0) { $0 + out[$1]! }
        for k in keys { out[k] = out[k]! * total / now }
        return out
    }

    /// sleepDebtZ, as it stood on day i (the last day when nil).
    static func sleepDebtZ(_ win: SignalWindow, _ i: Int? = nil) -> Double? {
        let end = i.map { $0 + 1 } ?? win.entries.count
        var hrs = win.entries[max(0, end - Signal.debtDays)..<end].reversed().map { $0?.durationHrs }
        if win.ownRules, hrs.contains(where: { $0 != nil }), let usual = JS.median(win.entries.compactMap { $0?.durationHrs }) {
            // Nights before the first one on record stay out.
            let first = win.entries.firstIndex { $0?.durationHrs != nil } ?? 0
            for k in hrs.indices where hrs[k] == nil && end - 1 - k > first { hrs[k] = usual }
        }
        return Signal.sleepDebt(Array(hrs), win.sleepNeed)?.z
    }
    public static func sleepDebtNow(_ win: SignalWindow) -> Double? { sleepDebtZ(win) }
    /// circadianZ: hours since waking at the hour you usually train.
    static func circadianZ(_ win: SignalWindow, _ i: Int) -> Double? {
        guard let th = win.trainHour, let wm = win.wakeMinutes[i] else { return nil }
        var h = th - wm / 60
        if h < -2 { h += 24 }
        if h <= 1 { return -1.2 }
        if h < 5 { return -1.2 * (5 - h) / 4 }
        if h <= 13 { return 0 }
        if h < 17 { return -0.6 * (h - 13) / 4 }
        return -0.6
    }
    /// srComponentsAt on day i with that day's sleep debt (for the week's drivers).
    public static func componentsOn(_ win: SignalWindow, _ i: Int) -> Parts { components(win, i, debt: sleepDebtZ(win, i)) }
    /// srComponentsAt: every input's reading on day i.
    static func components(_ win: SignalWindow, _ i: Int, debt: Double?) -> Parts {
        func at(_ name: String, acute: Bool) -> Double? {
            guard let ch = win.channels[name], ch.available, let arr = acute ? ch.zAcuteSeries : ch.zSeries, i < arr.count else { return nil }
            return arr[i]
        }
        var p: Parts = [:]
        p["load"] = at("load", acute: true)
        p["fitFatigue"] = at("fitFatigue", acute: true)
        p["activity"] = at("activity", acute: true)
        p["circadian"] = circadianZ(win, i)
        p["nadir"] = at("nadir", acute: true)
        p["bedtime"] = at("bedtime", acute: true)
        p["localFatigue"] = at("localFatigue", acute: true)
        p["jetLag"] = at("jetLag", acute: true)
        p["hydration"] = at("hydration", acute: true)
        p["form"] = at("form", acute: false)
        // HRV is off, so the saturation guard never fires and both HRV terms are absent.
        p["hrvTrend"] = at("hrv", acute: false)
        p["rhrTrend"] = at("rhr", acute: false)
        p["rhrAcute"] = at("rhr", acute: true)
        let dur = at("sleep", acute: true), frag = at("wake", acute: true)
        p["sleep"] = dur == nil ? frag : (frag == nil ? dur : dur! * 0.7 + frag! * 0.3)
        p["hrvAcute"] = at("hrv", acute: true).map { $0 * hrvAcuteDamp }
        p["sleepDebt"] = debt
        p["regularity"] = at("regularity", acute: false)
        let ill = ["resp", "temp"].compactMap { at($0, acute: true) }
        p["illnessCh"] = ill.isEmpty ? nil : ill.reduce(0, +) / Double(ill.count)
        return p
    }
    /// srRawFrom.
    static func rawFrom(_ parts: Parts, maturity: Double, _ W: [String: Double]?, budget: Double) -> (raw: Double, z: Double, present: Double, budget: Double) {
        var sum = 0.0, present = 0.0
        for (k, w) in weights {
            guard let v = parts[k], !v.isNaN else { continue }
            sum += (W?[k] ?? w) * v
            present += w
        }
        let B = budget > 0 ? budget : 1
        let z = (sum / B) * maturity
        return (50 + 50 * tanh(tanhK * z), z, present, B)
    }
    public struct Std { public var med: Double; public var sig: Double; public var n: Int }
    /// srStdFrom: the composite's middle and spread over the window, blended with a prior.
    static func stdFrom(_ zs: [Double?]) -> Std? {
        let o = zs.compactMap { $0 }.filter { !$0.isNaN }
        if o.count < stdMinDays { return nil }
        let med = JS.median(o)!
        var sig = JS.madSigma(o) ?? 0
        if sig == 0 || sig.isNaN || sig < 1e-9 {
            let m = Signal.sum(o) / Double(o.count)
            sig = (o.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(1, o.count - 1))).squareRoot()
            if sig.isNaN { sig = 0 }
        }
        let n = Double(o.count)
        sig = ((n * sig * sig + stdPriorN * stdPriorSig * stdPriorSig) / (n + stdPriorN)).squareRoot()
        return Std(med: med, sig: max(stdMinSig, sig), n: o.count)
    }
    static func stdRaw(_ z: Double, _ s: Std) -> Double {
        let zc = max(-4, min(4, (z - s.med) / s.sig))
        return 50 + 50 * tanh(stdK * zc)
    }
    static func pearson(_ xs: [Double], _ ys: [Double]) -> Double {
        let n = xs.count
        if n < 2 { return 0 }
        var mx = 0.0, my = 0.0
        for i in 0..<n { mx += xs[i]; my += ys[i] }
        mx /= Double(n); my /= Double(n)
        var num = 0.0, dx2 = 0.0, dy2 = 0.0
        for i in 0..<n { let dx = xs[i] - mx, dy = ys[i] - my; num += dx * dy; dx2 += dx * dx; dy2 += dy * dy }
        let denom = (dx2 * dy2).squareRoot()
        return denom == 0 ? 0 : num / denom
    }

    // MARK: learning

    public struct Calib { public var r: Double; public var n: Int; public var mx: Double?; public var mz: Double; public var zSlope: Double?
        /// How much better or worse than your normal sessions go per ten points of score (restated on
        /// the score's own scale by compute).
        public var per10: Double = 0 }
    public struct Learned {
        public var weights: [String: Double]
        public var byKind: [String: [String: Double]]
        public var calib: [String: Calib]
        public var n: Int
    }
    /// One session: how it went (spreads from its kind's mean, and as a fraction of your trend)
    /// and every input's reading that morning.
    typealias Pair = (y: Double, r: Double, kind: String, parts: Parts)
    /// fitWeights' starting belief: a session goes `priorEffect` spreads better per point of the
    /// weighted reading, each input's share known to within `priorSpread` of itself.
    static let priorEffect = 1.2, priorSpread = 1.0
    static let calibFolds = 5
    /// Before any sessions: 1% better or worse per ten points of score, known to within 1%.
    public static let per10Prior = 0.01, per10PriorSpread = 0.01

    /// The weights that best explain how your sessions went, starting from the priors and moving as
    /// far as the evidence carries them (a Bayesian linear fit; all inputs at once, so two that
    /// move together share the credit). None goes below 0; the total stays what it was.
    /// This replaced the web app's rule, which shrank every input it had data for unless that input
    /// alone lined up strongly with the sessions, and so favoured inputs with little data: on
    /// simulated people it followed the truth less well than not learning at all.
    static func fitWeights(_ pairs: [Pair], _ base: [String: Double]) -> [String: Double] {
        let ks = keys.filter { k in pairs.reduce(0) { $0 + (has($1.parts, k) ? 1 : 0) } >= learnMinSessions }
        let m = ks.count, total = ks.reduce(0) { $0 + base[$1]! }
        guard m > 0, total > 0 else { return base }
        let mid = ks.map { k -> Double in let v = pairs.compactMap { has($0.parts, k) ? $0.parts[k] : nil }; return Signal.sum(v) / Double(v.count) }
        // (X'X + prior precision) b = X'y + prior precision x prior mean, by Gauss-Jordan.
        var a = [[Double]](repeating: [Double](repeating: 0, count: m + 1), count: m)
        for i in 0..<m {
            let b0 = priorEffect * base[ks[i]]! / total, sd = max(1e-6, priorSpread * b0)
            a[i][i] = 1 / (sd * sd); a[i][m] = b0 / (sd * sd)
        }
        let my = pairs.reduce(0) { $0 + $1.y } / Double(pairs.count)
        for p in pairs {
            let x = ks.indices.map { has(p.parts, ks[$0]) ? p.parts[ks[$0]]! - mid[$0] : 0 }
            for i in 0..<m {
                for j in 0..<m { a[i][j] += x[i] * x[j] }
                a[i][m] += x[i] * (p.y - my)
            }
        }
        for i in 0..<m {
            let d = a[i][i]
            for j in i...m { a[i][j] /= d }
            for r in 0..<m where r != i {
                let f = a[r][i]
                if f != 0 { for j in i...m { a[r][j] -= f * a[i][j] } }
            }
        }
        let fit = a.map { max(0, $0[m]) }, sum = Signal.sum(fit)
        guard sum > 0, sum.isFinite else { return base }
        var out = base
        for i in 0..<m { out[ks[i]] = fit[i] * total / sum }
        return out
    }
    /// How sessions move with the score: the slope, started from per10Prior and moved by the
    /// evidence, never below 0. The score's own scale is stdK over the spread of `z`.
    static func calibrate(z zs: [Double], raw xs: [Double], y ys: [Double]) -> Calib? {
        let n = Double(ys.count)
        guard ys.count >= 3 else { return nil }
        let mx = Signal.sum(xs) / n, my = Signal.sum(ys) / n, mz = Signal.sum(zs) / n
        var szz = 0.0, szy = 0.0, syy = 0.0
        for i in ys.indices { let a = zs[i] - mz, b = ys[i] - my; szz += a * a; szy += a * b; syy += b * b }
        guard szz > 0 else { return nil }
        let seen = szy / szz, noise = max(1e-12, (syy - seen * szy) / (n - 2))
        let weight = szz / noise
        let perZ = 5 * stdK / (szz / n).squareRoot()      // tens of score points per unit of z
        let trust = 1 / ((per10PriorSpread * perZ) * (per10PriorSpread * perZ))
        let slope = max(0, (seen * weight + per10Prior * perZ * trust) / (weight + trust))
        return Calib(r: JS.round(pearson(zs, ys) * 100) / 100, n: ys.count, mx: JS.round(mx * 100) / 100, mz: mz, zSlope: slope,
                     per10: JS.round(slope / perZ * 10000) / 10000)
    }

    /// learnWeights: what the last year's sessions say each input is worth to you (fitWeights),
    /// and how much sessions move with the score. Nil (use the priors) when there is too little.
    public static func learnWeights(asOf date: String, _ inp: SignalInputs) -> Learned? { learnState(asOf: date, inp).learned }
    /// How each session of the last year went against the others of its kind (lift, run), in
    /// spreads from that kind's mean: the outcomes learnWeights reads, for SleepNeed's training test.
    public static func outcomeSeries(asOf date: String, _ inp: SignalInputs) -> [(date: String, y: Double)] {
        let win = Signal.build(asOf: date, span: 365, inp)
        var idxOf: [String: Int] = [:]; for (i, d) in win.dates.enumerated() { idxOf[d] = i }
        let raw = Signal.performanceOutcomes(inp.sessions, dates: win.dates, entry: { win.entries[$0] }, idxOf: idxOf,
                                             skipWeeks: Signal.skipWeeks(inp.sessions, inp), inp)
        var out: [(date: String, y: Double)] = []
        for kind in ["lift", "run"] {
            let these = raw.filter { $0.kind == kind }
            let v = these.map(\.r)
            guard v.count >= 4 else { continue }
            let m = Signal.sum(v) / Double(v.count), sd = Signal.sd(v, m)
            guard sd != 0, !sd.isNaN else { continue }
            for o in these { out.append((o.date, max(-3, min(3, (o.r - m) / sd)))) }
        }
        return out
    }
    /// Each scored session of the last year beside that morning's readings; none (and how many there
    /// were) while there are too few.
    static func pairs(asOf date: String, _ inp: SignalInputs) -> (pairs: [Pair], n: Int) {
        let sessions = inp.sessions
        let win = Signal.build(asOf: date, span: 365, inp)
        var idxOf: [String: Int] = [:]; for (i, d) in win.dates.enumerated() { idxOf[d] = i }
        let raw = Signal.performanceOutcomes(sessions, dates: win.dates, entry: { win.entries[$0] }, idxOf: idxOf,
                                             skipWeeks: Signal.skipWeeks(sessions, inp), inp)
        if raw.count < learnMinSessions { return ([], raw.count) }
        var outcomes: [(i: Int, kind: String, r: Double, y: Double)] = []
        for kind in ["lift", "run"] {
            let these = raw.filter { $0.kind == kind }
            let v = these.map(\.r)
            guard v.count >= 4 else { continue }
            let m = Signal.sum(v) / Double(v.count)
            let sd = Signal.sd(v, m)
            guard sd != 0, !sd.isNaN else { continue }
            for o in these { outcomes.append((o.i, kind, o.r, max(-3, min(3, (o.r - m) / sd)))) }
        }
        if outcomes.count < learnMinSessions { return ([], outcomes.count) }
        let paired: [Pair] = outcomes.map { o in (y: o.y, r: o.r, kind: o.kind, parts: components(win, o.i, debt: sleepDebtZ(win, o.i))) }
        return (paired, paired.count)
    }
    /// learnWeights and, when it gives nil, how many sessions it had (the "6 so far" the
    /// settings readout shows: _learnedCache.n; 0 where the app leaves it unset).
    public static func learnState(asOf date: String, _ inp: SignalInputs) -> (learned: Learned?, n: Int) {
        let (paired, n) = pairs(asOf: date, inp)
        if paired.count < learnMinSessions { return (nil, n) }
        let all = fitWeights(paired, prior)
        var byKind: [String: [String: Double]] = [:]
        for kind in ["lift", "run"] {
            let these = paired.filter { $0.kind == kind }
            if these.count >= learnMinSessions { byKind[kind] = fitWeights(these, kindPriors(kind)) }
        }
        let budget = keys.filter { k in paired.contains { has($0.parts, k) } }.reduce(0) { $0 + prior[$1]! }
        var calib: [String: Calib] = [:]
        for kind in ["lift", "run"] {
            let these = paired.filter { $0.kind == kind }
            if these.count < learnMinSessions || budget == 0 { continue }
            // Each session is scored with weights learned from the others only (five turns), so the
            // calibration never marks its own homework.
            var zs = [Double](repeating: 0, count: these.count), xs = zs
            for f in 0..<calibFolds {
                let rest = these.enumerated().filter { $0.offset % calibFolds != f }.map(\.element)
                let W = rest.count >= learnMinSessions ? fitWeights(rest, kindPriors(kind)) : kindPriors(kind)
                for i in stride(from: f, to: these.count, by: calibFolds) {
                    let q = rawFrom(these[i].parts, maturity: 1, W, budget: budget)
                    zs[i] = q.z; xs[i] = q.raw
                }
            }
            guard let c = calibrate(z: zs, raw: xs, y: these.map(\.r)) else { continue }
            calib[kind] = c
        }
        let l = Learned(weights: all, byKind: byKind, calib: calib, n: paired.count)
        return (l, l.n)
    }

    // MARK: the score

    public struct Result {
        public var available: Bool
        public var refused: Bool
        public var score: Double
        public var shown: Double
        public var raw: Double
        public var z: Double
        public var percentile: Double?
        public var gate: Double
        public var gateReason: String?
        public var illness: Illness.Radar
        public var learned: Learned?
        public var maturity: Double
        public var completeness: Double
        public var weightPresent: Double
        public var weightBudget: Double
        public var inForm: Bool
        public var formZ: Double?
        public var formDays: Int
        public var formDaysCapped: Bool
        public var shownSeries: [String: Double]
        public var parts: Parts
        public var std: Std?
        public var kind: String?
        public var win: SignalWindow
        /// The weights the score used (learned for today's kind where they exist; nil: the priors).
        public var weightsUsed: [String: Double]? = nil
        /// Each input's middle over the window (only on the standardised scale), for See why.
        public var termMed: [String: Double] = [:]
        /// The adaptive calibration's slope (1 until there are enough sessions).
        public var adaptS: Double = 1
    }

    public static func compute(asOf date: String, _ inp: SignalInputs) -> Result {
        compute(asOf: date, inp, learned: learnWeights(asOf: date, inp))
    }
    static func compute(asOf date: String, _ inp: SignalInputs, learned found: Learned?) -> Result {
        let win = Signal.build(asOf: date, inp)
        let n = win.dates.count
        let debtZ = sleepDebtZ(win)
        func chanFor(_ k: String) -> String? {
            switch k {
            case "hrvTrend", "hrvAcute": return "hrv"
            case "rhrTrend", "rhrAcute": return "rhr"
            case "sleepDebt": return nil
            default: return win.channels[k] != nil ? k : nil
            }
        }
        var learned = found
        let kind = win.planKind
        let W: [String: Double]? = {
            if let l = learned, let k = kind, let w = l.byKind[k] { return w }
            if let l = learned, kind == nil { return l.weights }
            if let k = kind { return learned?.byKind[k] ?? kindPriors(k) }
            return nil
        }()
        var partsSeries: [Parts?] = (0..<n).map { i in win.entries[i] == nil ? nil : components(win, i, debt: i == n - 1 ? debtZ : sleepDebtZ(win, i)) }
        var partsToday = partsSeries[n - 1] ?? components(win, n - 1, debt: debtZ)
        if win.ownRules {
            // Left out, a reading would count as a perfect one: it stands at your own middle instead.
            var mid: Parts = [:]
            for k in ["sleep", "rhrTrend", "rhrAcute", "illnessCh", "nadir", "bedtime", "activity"] {
                let v = partsSeries.compactMap { $0?[k] }.filter { !$0.isNaN }
                if v.count >= 7, let m = JS.median(v) { mid[k] = m }
            }
            func filled(_ p: Parts) -> Parts { var q = p; for (k, m) in mid where !has(p, k) { q[k] = m }; return q }
            partsSeries = partsSeries.map { $0.map(filled) }
            partsToday = filled(partsToday)
        }
        var budget = 0.0
        var measured: [String] = []
        for (k, w) in weights where partsSeries.contains(where: { $0.map { has($0, k) } ?? false }) { budget += w; measured.append(k) }
        let measuredOnly = measured.filter { $0 != "form" && $0 != "fitFatigue" }
        var chans: [String] = []
        for c in (measuredOnly.isEmpty ? measured : measuredOnly).compactMap(chanFor) where !chans.contains(c) { chans.append(c) }
        let maturity = chans.isEmpty ? 0 : chans.reduce(0.0) { $0 + win.channels[$1]!.M } / Double(chans.count)
        func zOf(_ p: Parts) -> Double { rawFrom(p, maturity: 1, W, budget: budget).z }
        func anyPresent(_ p: Parts) -> Bool { keys.contains { has(p, $0) } }
        let std = stdFrom(partsSeries.map { p in p.flatMap { anyPresent($0) ? zOf($0) : nil } })
        func rawOf(_ p: Parts) -> Double { std.map { stdRaw(zOf(p), $0) } ?? rawFrom(p, maturity: maturity, W, budget: budget).raw }
        let t = rawFrom(partsToday, maturity: std != nil ? 1 : maturity, W, budget: budget)
        let todayRaw = rawOf(partsToday)
        var termMed: [String: Double] = [:]
        if std != nil {
            for k in keys {
                let vs = partsSeries.compactMap { $0?[k] }.filter { !$0.isNaN }
                if let m = JS.median(vs) { termMed[k] = m }
            }
        }
        // The calibration's centre, restated on the scale being shown (srStdRaw of its mean z).
        if let s = std, var l = learned {
            for (k, c) in l.calib where c.zSlope != nil {
                var c2 = c; c2.mx = stdRaw(c.mz, s)
                c2.per10 = JS.round(c.zSlope! * s.sig / (50 * stdK) * 10 * 10000) / 10000
                l.calib[k] = c2
            }
            learned = l
        }
        let formZs = win.channels["form"]?.zSeries ?? []
        var formDays = 0
        for v in formZs.reversed() { guard let v, !v.isNaN, v >= formInThresh else { break }; formDays += 1 }

        let illness = Illness.radar(win.illnessWindow)
        let unwell = win.entries[n - 1].map { e in (e.unwell ?? 0).isNaN ? 0 : (e.unwell ?? 0) } ?? 0
        let gated = Illness.scoreGate(radarFiring: illness.firing, unwell: unwell, severeInjury: inp.injurySeverities.contains { $0 >= injurySevereBlock },
                                       mild: win.ownRules && Illness.isMild(win.illnessWindow, illness))
        let gate = gated.gate

        let adaptCal = kind.flatMap { learned?.calib[$0] }
        let adapt: (c: Double, s: Double) = {
            guard let a = adaptCal, let mx = a.mx, a.n >= 12 else { return (50, 1) }
            let w = Double(a.n) / Double(a.n + 20)
            let c = 50 + max(-10, min(10, w * (mx - 50)))
            let s0 = 0.75 + 0.25 * max(0, min(1, (a.r - 0.05) / 0.25))
            return (c, 1 - w * (1 - s0))
        }()
        func adaptRaw(_ raw: Double) -> Double { max(0, min(100, 50 + adapt.s * (raw - adapt.c))) }
        let series: [Double?] = partsSeries.map { p in p.flatMap { anyPresent($0) ? adaptRaw(rawOf($0)) : nil } }
        let observed = series.compactMap { $0 }
        var percentile: Double? = nil
        if observed.count >= 8 {
            let x = adaptRaw(todayRaw)
            percentile = JS.round(100 * Double(observed.filter { $0 < x }.count) / Double(observed.count))
        }
        var shownSeries: [String: Double] = [:]
        for (i, d) in win.dates.enumerated() { if let v = series[i] { shownSeries[d] = max(0, min(100, JS.round(v * (i == n - 1 ? gate : 1)))) } }
        let score = max(0, min(100, JS.round(adaptRaw(todayRaw) * gate)))
        let enough = win.completeness >= minCompleteness && maturity >= minMaturity
        let formToday = partsToday["form"]
        return Result(available: enough && t.present > 0, refused: !enough && t.present > 0, score: score, shown: score, raw: todayRaw, z: t.z,
                      percentile: percentile, gate: gate, gateReason: gated.reason, illness: illness, learned: learned,
                      maturity: maturity, completeness: win.completeness, weightPresent: t.present, weightBudget: t.budget,
                      inForm: (formToday ?? -.infinity) >= formInThresh, formZ: formToday, formDays: formDays, formDaysCapped: formDays >= n,
                      shownSeries: shownSeries, parts: partsToday, std: std, kind: kind, win: win,
                      weightsUsed: W, termMed: termMed, adaptS: adapt.s)
    }
}

/* An injury as stored under injury:<id>, and how bad it is now (injSeverityNow): the rating
   halving every halfLife days from the onset (or the last re-rating), never under the check-in
   gate the rating last crossed (5, then 3). */
public struct InjuryRecord: Decodable {
    public var id: String?
    public var part: String
    public var type: String?
    public var date: String?
    public var decayFrom: String?
    public var initialSeverity: Double
    public var movement: String?
    public var irritability: String?
    public var halfLife: Double?
    public var resolved = false
    public init(part: String, date: String?, initialSeverity: Double, halfLife: Double?, movement: String? = nil, irritability: String? = nil) {
        self.part = part; self.date = date; self.initialSeverity = initialSeverity; self.halfLife = halfLife; self.movement = movement; self.irritability = irritability
    }
    enum K: String, CodingKey { case id, part, type, date, decayFrom, initialSeverity, movement, irritability, halfLife, resolved }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        id = c.str(.id); part = c.str(.part) ?? ""; type = c.str(.type); date = c.str(.date); decayFrom = c.str(.decayFrom)
        initialSeverity = c.num(.initialSeverity) ?? .nan; movement = c.str(.movement); irritability = c.str(.irritability)
        halfLife = c.num(.halfLife); resolved = c.truthy(.resolved)
    }
    public static let checkinGates = [5.0, 3.0]
    public static let severityFlag = 3.0
    static func gateFloor(_ rated: Double) -> Double { checkinGates.first { rated >= $0 } ?? 0 }
    /// injSeverityNow, read at `nowMs` (epoch ms) on the phone's clock.
    public func severityNow(today: String, nowMs: Double, timeZone: TimeZone) -> Double {
        if resolved { return 0 }
        let onset = (decayFrom?.isEmpty == false ? decayFrom : nil) ?? (date?.isEmpty == false ? date : nil) ?? today
        let utcMidnight = Double(Day.lenientNumber(onset) ?? Day.lenientNumber(today) ?? 0) * 86_400_000
        // Local midnight: the offset in force at that local midnight, not at UTC midnight (they
        // differ on the two days a year a zone with daylight saving changes its clocks).
        func offset(_ ms: Double) -> Double { Double(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: ms / 1000))) * 1000 }
        let guess = utcMidnight - offset(utcMidnight)
        let localMidnight = utcMidnight - offset(guess)
        let days = max(0, (nowMs - localMidnight) / 86_400_000)
        let current = initialSeverity * pow(0.5, days / (halfLife ?? .nan))
        return Swift.max(Swift.max(0, current), Self.gateFloor(initialSeverity))
    }
    /// getActiveInjuries: unresolved, at 3 or more now, worst first (ties keep storage order).
    /// - records: injury:<id> records in storage (key) order.
    public static func active(_ records: [InjuryRecord], today: String, nowMs: Double, timeZone: TimeZone) -> [(injury: InjuryRecord, currentSeverity: Double)] {
        let list = records.filter { !$0.resolved }.map { ($0, $0.severityNow(today: today, nowMs: nowMs, timeZone: timeZone)) }.filter { $0.1 >= severityFlag }
        return list.enumerated().sorted { ($1.element.1, $0.offset) < ($0.element.1, $1.offset) }.map { (injury: $0.element.0, currentSeverity: $0.element.1) }
    }
}
