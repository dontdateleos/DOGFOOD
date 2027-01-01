import Foundation
import Engine
import StoreCore

/* HOW A NUMBER IS GOING: good, middling or poor, for the dot beside it, and always a word as well, so the
   colour is never the only way to tell. Nothing here is a new judgement: Charge, sleep and food use the
   bands their own pages use. Nil where there is nothing to judge yet: the dot stays plain. */
public struct Standing: Equatable, Sendable {
    public enum Level: String, Sendable, CaseIterable { case good, fair, poor }
    public var level: Level, word: String
    public init(_ level: Level, _ word: String) { self.level = level; self.word = word }

    /// Charge, 0 to 100: `Band`'s own cuts.
    public static func charge(_ v: Double?, early: Bool = false) -> Standing? {
        guard let b = Band.of(v, early: early, target: false), b.k != "early" else { return nil }
        switch b.k {
        case "strong", "good": return Standing(.good, b.label)
        case "low": return Standing(.poor, b.label)
        // Beside a heart rate's green "Normal", a yellow one would read as two answers.
        case "normal": return Standing(.fair, "Middling")
        default: return Standing(.fair, b.label)
        }
    }
    /// A score out of 100 against a target: 85 is close enough, under 70 is short.
    public static func target(_ v: Double?, good: String, fair: String, poor: String) -> Standing? {
        guard let v, !v.isNaN else { return nil }
        return v >= 85 ? Standing(.good, good) : v >= 70 ? Standing(.fair, fair) : Standing(.poor, poor)
    }
    /// A night: its score, or before there is one the hours against the need.
    public static func sleep(score: Double?, hours: Double, need: Double) -> Standing? {
        guard hours > 0 else { return nil }
        return target(score ?? (need > 0 ? hours / need * 100 : nil), good: "Good", fair: "A bit short", poor: "Short")
    }
    /// Food or water against the pace by this hour. Past the target is worth a look, not a failure.
    public static func food(_ score: Double?, over: Bool = false) -> Standing? {
        if over, score != nil { return Standing(.fair, "Over") }
        return target(score, good: "On track", fair: "A bit behind", poor: "Behind")
    }
    /// Resting heart rate against your own usual, the middle of the four weeks before; nil under a week of readings.
    public static func heart(_ now: Double?, before: [Double]) -> Standing? {
        guard let now, let usual = usualHeart(before) else { return nil }
        let up = now - usual
        return up < 4 ? Standing(.good, "Normal") : up < 8 ? Standing(.fair, "A bit high") : Standing(.poor, "High")
    }
    public static func heart(records r: RecordBag, today: String, now: Double?) -> Standing? { heart(now, before: heartBefore(records: r, today: today)) }
    static func heartBefore(records r: RecordBag, today: String) -> [Double] {
        (1...28).compactMap { r.object("entry:\(Day.shift(today, -$0))")?.number("restingHR") }.filter { $0 > 0 }
    }
    static func usualHeart(_ before: [Double]) -> Double? {
        guard before.count >= 7 else { return nil }
        let s = before.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
    /// The week's sessions: one missed is worth a look, two is behind.
    public static func sessions(_ w: TrainWeek) -> Standing? {
        guard w.sessionsPlanned > 0 else { return nil }
        let missed = w.cards.filter { $0.state == .missed }.count
        if missed > 0 { return Standing(missed == 1 ? .fair : .poor, "\(missed) missed") }
        return Standing(.good, w.workouts >= w.sessionsPlanned ? "All done" : "On track")
    }
}
