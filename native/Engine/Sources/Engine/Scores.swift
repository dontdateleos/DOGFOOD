import Foundation

/* Target and Adaptive scores (scoresForEntry): the cold-start path of the score cascade and
   the one pure scorer. See spec/README.md, "Target and Adaptive, exactly". */
public enum Scores {
    public static let wakeTimePenalty = 1.5      // WAKE_TIME_PENALTY, points per minute awake
    public static let minTrailingN = 3.0         // a trailing average needs this many days
    /// HRV_ENABLED is false in the app, so HRV never reaches this scorer.
    public static let hrvEnabled = false

    public struct Entry: Decodable {
        public var durationHrs: Double?
        public var wakeTimeOura: Double?, wakeTimeGarmin: Double?, awakeMin: Double?
        public var hrvGarmin: Double?, hrvOura: Double?, hrvApple: Double?, hrvBaseline: Double?
        public init() {}
        enum K: String, CodingKey { case durationHrs, wakeTimeOura, wakeTimeGarmin, awakeMin, hrvGarmin, hrvOura, hrvApple, hrvBaseline }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            durationHrs = c.num(.durationHrs); wakeTimeOura = c.num(.wakeTimeOura); wakeTimeGarmin = c.num(.wakeTimeGarmin)
            awakeMin = c.num(.awakeMin); hrvGarmin = c.num(.hrvGarmin); hrvOura = c.num(.hrvOura); hrvApple = c.num(.hrvApple)
            hrvBaseline = c.num(.hrvBaseline)
        }
        /// awakeOf: minutes awake, the ring first, then the watch, then Health's sleep stages.
        public var awake: Double? { wakeTimeOura ?? wakeTimeGarmin ?? awakeMin }
        /// hrvOf: the watch over the ring, and nothing while HRV is switched off.
        public var hrv: Double? { hrvEnabled ? (hrvGarmin ?? hrvOura ?? hrvApple) : nil }
    }
    public struct Trailing: Decodable {
        public var durationN: Double?, avgDuration: Double?, wakeTimeN: Double?, avgWakeTime: Double?, hrvN: Double?, avgHRV: Double?
    }
    public struct Result: Equatable { public var targetScore: Double?; public var adaptiveScore: Double? }

    public static func forEntry(_ e: Entry, trailing t: Trailing?) -> Result {
        let duration = e.durationHrs, wake = e.awake, hrv = e.hrv, base = e.hrvBaseline
        let truthy: (Double?) -> Bool = { v in (v ?? 0) != 0 }
        var tp: [Double] = []
        if let d = duration { tp.append(JS.clamp(d / 8 * 100, 0, 100)) }
        if let w = wake { tp.append(JS.clamp(100 - w * wakeTimePenalty, 0, 100)) }
        if let h = hrv, let b = base, b != 0 { tp.append(JS.clamp(h / b * 100, 0, 100)) }
        let target = tp.isEmpty ? nil : JS.round(tp.reduce(0, +) / Double(tp.count))

        var ap: [Double] = []
        if let d = duration, let t, truthy(t.avgDuration), (t.durationN ?? 0) >= minTrailingN { ap.append(JS.clamp(d / t.avgDuration! * 100, 0, 100)) }
        else if let d = duration { ap.append(JS.clamp(d / 8 * 100, 0, 100)) }
        if let w = wake, let t, let aw = t.avgWakeTime, (t.wakeTimeN ?? 0) >= minTrailingN { ap.append(JS.clamp(100 - (w - aw) * wakeTimePenalty, 0, 100)) }
        else if let w = wake { ap.append(JS.clamp(100 - w * wakeTimePenalty, 0, 100)) }
        if let h = hrv, let t, truthy(t.avgHRV), (t.hrvN ?? 0) >= minTrailingN { ap.append(JS.clamp(h / t.avgHRV! * 100, 0, 100)) }
        else if let h = hrv, let b = base, b != 0 { ap.append(JS.clamp(h / b * 100, 0, 100)) }
        let adaptive = ap.isEmpty ? nil : JS.round(ap.reduce(0, +) / Double(ap.count))
        return Result(targetScore: target, adaptiveScore: adaptive)
    }
}
