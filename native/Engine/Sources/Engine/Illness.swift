import Foundation

/* The illness check (SCORE 7 — ILLNESS RADAR in the app). A one-sided CUSUM per channel against
   a moving normal; it fires when two channels alarm on each of the last two days. */
public enum Illness {
    public static let cusumK = 0.5, cusumH = 4.0, cusumCap = 2.0
    public static let minChannels = 2, persistDays = 2
    public static let gate = 0.4         // ILLNESS_GATE: the score is held to 40%
    /// The app's own: two readings a little up at once, as in the second half of a menstrual cycle or a
    /// warm week, is not what being ill looks like (a fever adds most of a degree).
    public static let mildGate = 0.7
    static let mildLimits = ["resting HR": 5.0, "respiratory rate": 1.0, "skin temperature": 0.5]
    public static let unwellGate = 0.6   // UNWELL_GATE: you said unwell and the sensors do not agree
    public static let sigmaFloor: [String: Double] = ["rhr": 1, "hrv": 0.03, "resp": 0.3, "temp": 0.05, "spo2": 0.5]
    public static let minObservations = 10

    /// cusumAlarms: each day against the median of the 7 to 35 days before it (or `mu` while
    /// there are fewer than 7), the sum capped two sigma above the threshold.
    public static func cusumAlarms(_ series: [Double?], mu: Double?, sigma: Double, mask: [Bool]?) -> [Bool] {
        var out: [Bool] = []
        var S = 0.0
        for (i, v) in series.enumerated() {
            guard let v, sigma != 0, !sigma.isNaN else { out.append(false); continue }
            var base: [Double] = []
            var j = max(0, i - 35)
            while j <= i - 7 {
                if let b = series[j], !(mask?[j] ?? false) { base.append(b) }
                j += 1
            }
            guard let m = base.count >= 7 ? JS.median(base) : mu else { out.append(false); continue }
            S = min((cusumH + cusumCap) * sigma, max(0, S + (v - m - cusumK * sigma)))
            out.append(S > cusumH * sigma)
        }
        return out
    }

    public struct Reading: Decodable {
        public var restingHR: Double?, respiratoryRate: Double?, temperatureDeviation: Double?, spo2: Double?
        public var hrvApple: Double?, hrvGarmin: Double?, hrvOura: Double?
        func hrv(_ source: String) -> Double? { source == "hrvApple" ? hrvApple : source == "hrvGarmin" ? hrvGarmin : source == "hrvOura" ? hrvOura : nil }
    }
    /// The part of the signal window the radar reads.
    public struct Window: Decodable {
        public var dates: [String]
        public var baselineMask: [Bool]
        public var hrvSource: String?
        public var hrvSourceSince: String?
        public var entries: [Reading?]
    }
    public struct Radar: Equatable {
        public var available: Bool
        public var firing: Bool
        public var channels: [String]? = nil
        public var firingChannels: [String]? = nil
    }

    public static func radar(_ w: Window) -> Radar {
        var ch: [(name: String, alarms: [Bool])] = []
        func add(_ name: String, _ raw: [Double?], _ floor: Double) {
            let obs = raw.enumerated().compactMap { i, v in (v != nil && !w.baselineMask[i]) ? v : nil }
            guard obs.count >= minObservations else { return }
            let sigma = max(JS.madSigma(obs) ?? 0, floor)
            ch.append((name, cusumAlarms(raw, mu: JS.median(obs), sigma: sigma, mask: w.baselineMask)))
        }
        add("resting HR", w.entries.map { $0?.restingHR }, sigmaFloor["rhr"]!)
        add("HRV", w.entries.enumerated().map { i, e in
            guard let e, let src = w.hrvSource else { return nil }
            if let since = w.hrvSourceSince, w.dates[i] < since { return nil }
            return e.hrv(src).map { -log($0) }
        }, sigmaFloor["hrv"]!)
        add("respiratory rate", w.entries.map { $0?.respiratoryRate }, sigmaFloor["resp"]!)
        add("skin temperature", w.entries.map { $0?.temperatureDeviation }, sigmaFloor["temp"]!)
        add("blood oxygen", w.entries.map { e in e?.spo2.flatMap { $0 > 80 ? -$0 : nil } }, sigmaFloor["spo2"]!)
        if ch.count < minChannels { return Radar(available: false, firing: false) }

        let n = w.dates.count
        let countAt: (Int) -> Int = { i in ch.filter { $0.alarms[i] }.count }
        var firing = true
        for d in 0..<persistDays {
            let i = n - 1 - d
            if i < 0 || countAt(i) < minChannels { firing = false; break }
        }
        return Radar(available: true, firing: firing, channels: ch.map(\.name),
                     firingChannels: ch.filter { $0.alarms[n - 1] }.map(\.name))
    }

    /// Whether everything that alarmed today is only a little up: the last three readings against the
    /// week-old month before them.
    public static func isMild(_ w: Window, _ r: Radar) -> Bool {
        guard let firing = r.firingChannels, !firing.isEmpty else { return false }
        return firing.allSatisfy { name in
            guard let most = mildLimits[name] else { return false }
            let v: [Double?] = w.entries.map { e in name == "resting HR" ? e?.restingHR : name == "respiratory rate" ? e?.respiratoryRate : e?.temperatureDeviation }
            let last = v.suffix(7).compactMap { $0 }.suffix(3)
            let before = v.dropLast(7).suffix(28).enumerated().compactMap { $0.element }
            guard !last.isEmpty, before.count >= 7, let m = JS.median(before) else { return false }
            return last.reduce(0, +) / Double(last.count) - m < most
        }
    }

    /// The gate the score takes: the radar, then what you said, then a bad injury.
    public static func scoreGate(radarFiring: Bool, unwell: Double, severeInjury: Bool, mild: Bool = false) -> (gate: Double, reason: String?) {
        var g = 1.0, reason: String? = nil
        if radarFiring {
            g = mild ? mildGate : gate
            reason = "Something is disturbing your physiology. If you have been drinking or travelling that is probably it; otherwise consider that you may be getting ill. Either way this is not a training-load reading."
        }
        if unwell > 0 {
            g = min(g, radarFiring || unwell >= 2 ? gate : unwellGate)
            reason = reason ?? "You said you feel unwell. Keep today easy."
        }
        if severeInjury {
            g = min(g, 0.5)
            reason = reason ?? "An active injury is above the blocking threshold — this is not a training-load reading."
        }
        return (g, reason)
    }
}
