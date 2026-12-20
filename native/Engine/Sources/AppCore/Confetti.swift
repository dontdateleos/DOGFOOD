import Foundation
import Engine

/* CONFETTI: the current app's celebration rain (CELEBRATE in index.html), worked out piece by
   piece so the SwiftUI Canvas draws what the web draws.

   celebrate(): ~40 strips and dots (8 to 60) in the tab's colour, the app's yellow, ink, pink and
   lime in turn; every third piece a dot. Each starts 24 pt above the top edge at a random
   left, and falls past the bottom in 1.3 to 2.2 s, starting up to 0.38 s late, drifting up to
   45 pt sideways and turning 240 to 660 degrees either way, on cubic-bezier(.4,.1,.75,.9); it
   fades out over the last 15 % of its fall. Seeded by the clock (Park–Miller, as confettiRand),
   so a fixed clock gives the same rain on both sides. One rain at a time. Off with Reduce Motion
   (the toast and the haptic still say it).

   The Session done banner has its own endless fall (confettiPiecesHTML, seed 41, 18 pieces,
   5 to 10 s each), kept here as `bannerPieces`. */
public enum Confetti {
    /// The app's yellow, pink and lime (CELEBRATE_PALETTE).
    public static let yellow: UInt32 = 0xFFC24D, pink: UInt32 = 0xFF3E9E, lime: UInt32 = 0xC8F031
    /// The rain's colours: the tab's tone, yellow, ink, pink, lime (celebrateColours).
    public static func colours(tone: UInt32, ink: UInt32) -> [UInt32] { [tone, yellow, ink, pink, lime] }
    public static let defaultCount = 40
    public static let fall = CubicBezier.fall

    /// confettiRand: Park–Miller minimal standard, seeded as the web seeds it.
    public struct Random {
        private var s: Int64
        public init(seed: Double) { s = Int64(seed.rounded(.down)) % 2147483646 + 1 }
        public mutating func next() -> Double { s = (s * 16807) % 2147483647; return Double(s - 1) / 2147483646 }
    }

    public struct Piece: Equatable, Sendable {
        /// Left edge as a fraction of the width (the web's left %, kept to one decimal).
        public let left: Double
        public let width: Double, height: Double
        public let round: Bool
        public let colour: UInt32
        public let durationMs: Double, delayMs: Double
        public let dx: Double, rotation: Double
    }

    /// The rain's pieces (celebrate's loop, in its order of draws).
    public static func rain(count: Int = defaultCount, seed: Double, colours: [UInt32]) -> [Piece] {
        let n = max(8, min(60, count))
        var r = Random(seed: seed)
        var out: [Piece] = []
        for i in 0..<n {
            let sz = 7 + r.next() * 8, rd = i % 3 == 0
            let left = (r.next() * 100 * 10).rounded() / 10 / 100     // toFixed(1) of a percentage
            let w = (sz * 10).rounded() / 10, h = ((rd ? sz : sz * 1.6) * 10).rounded() / 10
            let dur = 1300 + r.next() * 900, del = r.next() * 380
            let dx = jsRound((r.next() - 0.5) * 90)
            let sign: Double = r.next() < 0.5 ? -1 : 1
            let rot = jsRound(sign * (240 + r.next() * 420))
            out.append(Piece(left: left, width: w, height: h, round: rd, colour: colours[i % colours.count],
                             durationMs: (dur).rounded(), delayMs: del.rounded(), dx: dx, rotation: rot))
        }
        return out
    }

    /// How long a rain lasts: its last piece out, plus the web's 120 ms before the layer goes.
    public static func lastMs(_ pieces: [Piece]) -> Double { (pieces.map { $0.durationMs + $0.delayMs }.max() ?? 0) + 120 }

    /// Where a piece is `t` ms after the rain started, on a screen `height` tall: the offset of
    /// its centre from where it sits at rest (left, 24 above the top), its turn in degrees and its
    /// opacity. Before its delay it waits at the first keyframe (fill: both).
    public struct Frame: Equatable { public let x: Double, y: Double, rotation: Double, opacity: Double }
    public static func frame(_ p: Piece, atMs t: Double, height: Double) -> Frame {
        let k = min(1, max(0, (t - p.delayMs) / p.durationMs))
        let e = fall(k)
        // keyframes: 0 → (0,-30,0); .5 → half; .85 → 85 %; 1 → (dx, H+40, rot), opacity 0
        let stops: [(Double, Double, Double, Double, Double)] = [
            (0, 0, -30, 0, 1),
            (0.5, jsRound(p.dx * 0.5), jsRound(height * 0.5), jsRound(p.rotation * 0.5), 1),
            (0.85, jsRound(p.dx * 0.85), jsRound(height * 0.85), jsRound(p.rotation * 0.85), 1),
            (1, p.dx, height + 40, p.rotation, 0),
        ]
        var i = 0
        while i < stops.count - 2, e > stops[i + 1].0 { i += 1 }
        let a = stops[i], b = stops[i + 1]
        let f = b.0 > a.0 ? (e - a.0) / (b.0 - a.0) : 0
        func mix(_ u: Double, _ v: Double) -> Double { u + (v - u) * f }
        return Frame(x: mix(a.1, b.1), y: mix(a.2, b.2), rotation: mix(a.3, b.3), opacity: mix(a.4, b.4))
    }

    /// The top of every piece at rest: 24 pt above the screen's top edge.
    public static let restTop: Double = -24

    // MARK: the Session done banner's endless fall

    public struct BannerPiece: Equatable, Sendable {
        public let left: Double, width: Double, height: Double, round: Bool, colour: UInt32
        public let durationS: Double, delayS: Double, dx: Double, rotation: Double, y0: Double
    }
    /// The banner's colours: white, ink, yellow, pink.
    public static let bannerColours: [UInt32] = [0xFFFFFF, 0x151515, 0xFFC24D, 0xFF3E9E]
    public static func bannerPieces(count: Int = 18, seed: Double = 41, colours: [UInt32] = bannerColours) -> [BannerPiece] {
        var r = Random(seed: seed - 1)
        var out: [BannerPiece] = []
        for i in 0..<count {
            let sz = 7 + r.next() * 8, rd = i % 3 == 0
            let left = (r.next() * 100 * 10).rounded() / 10 / 100
            let d = ((5 + r.next() * 5) * 100).rounded() / 100, del = ((-r.next() * 9) * 100).rounded() / 100
            let dx = jsRound((r.next() - 0.5) * 70)
            let sign: Double = r.next() < 0.5 ? -1 : 1
            let rot = jsRound(sign * (240 + r.next() * 420)), y0 = jsRound(r.next() * 200)
            out.append(BannerPiece(left: left, width: (sz * 10).rounded() / 10, height: ((rd ? sz : sz * 1.6) * 10).rounded() / 10, round: rd,
                                   colour: colours[i % colours.count], durationS: d, delayS: del, dx: dx, rotation: rot, y0: y0))
        }
        return out
    }
    /// s2fall, linear and looping: (0,-30,0) → (dx/2, 130, rot/2) at half → (dx, 290, rot).
    public static func bannerFrame(_ p: BannerPiece, atS t: Double) -> Frame {
        var k = (t - p.delayS) / p.durationS
        k -= k.rounded(.down)
        if k < 0.5 { let f = k / 0.5; return Frame(x: p.dx * 0.5 * f, y: -30 + 160 * f, rotation: p.rotation * 0.5 * f, opacity: 1) }
        let f = (k - 0.5) / 0.5
        return Frame(x: p.dx * 0.5 + p.dx * 0.5 * f, y: 130 + 160 * f, rotation: p.rotation * 0.5 * (1 + f), opacity: 1)
    }

    /// With Reduce Motion the banner's pieces stand still where their fall starts (translate(0, y0)).
    public static func bannerRest(_ p: BannerPiece) -> Frame { Frame(x: 0, y: p.y0, rotation: 0, opacity: 1) }

    /// JavaScript's Math.round: halves go up (toward +∞).
    static func jsRound(_ v: Double) -> Double { (v + 0.5).rounded(.down) }
}

/// What earns the rain (CELEBRATE): each real milestone once, by a `celebrated:<key>` record so a
/// relaunch never says it again. The keys are the web's, so a moment said in one app is not said
/// again in the other after a backup moves across.
public enum Celebration {
    /// A new best, the moment the set that beats it is logged (once per lift per day).
    public static func bestKey(lift: String, day: String) -> String { "pr:\(day):\(lift.trimmingCharacters(in: .whitespaces).lowercased())" }
    public static func bestLine(lift: String, kg: Double, reps: Int, units: Units = .metric) -> String {
        "New best \u{00b7} \(lift) \(units.lb ? units.weight(kg) : JS.str(kg) + " kg") \u{00d7} \(reps)"
    }
    /// Every session planned this week done (once per week).
    public static func weekKey(monday: String) -> String { "week:\(monday)" }
    /// The day's Fuel target hit (once per day).
    public static func fuelKey(day: String) -> String { "fuel:\(day)" }
    /// A green Charge (Good or Strong) on the morning summary (once per day).
    public static func chargeKey(day: String) -> String { "morning-green:\(day)" }
    /// A check-in streak reaching a milestone length (once each).
    public static func streakKey(_ n: Int) -> String { "streak:\(n)" }
    public static let streakMilestones = [7, 14, 30, 50, 100, 200, 365]
    public static func storageKey(_ key: String) -> String { "celebrated:" + key }

    /// The day's Fuel target: within 10 % of the calories, and the protein too when protein is
    /// being logged (fuelTargetHit).
    public static func fuelTargetHit(cal: Double, protein: Double, hasProtein: Bool, targetCal: Double, targetProtein: Double) -> Bool {
        guard targetCal > 0, cal > 0 else { return false }
        if cal < targetCal * 0.9 || cal > targetCal * 1.1 { return false }
        return !(targetProtein > 0 && hasProtein && protein < targetProtein)
    }
    /// Every planned day of the week has a session on it, and the last of them is today or
    /// yesterday (said when it happens, not weeks later).
    public static func weekAllPlannedDone(planned: Set<String>, done: Set<String>, today: String, yesterday: String) -> Bool {
        !planned.isEmpty && planned.allSatisfy { done.contains($0) } && (done.contains(today) || done.contains(yesterday))
    }
    /// A goal is celebrated when it goes from seen-not-reached to reached; one already reached the
    /// first time it is seen is noted, not celebrated (goalCelebrationStep).
    public static func goalStep(prev: String?, done: Bool) -> (next: String, celebrate: Bool) {
        if done { return ("done", prev == "open") }
        return (prev == "done" ? "done" : "open", false)
    }
}
