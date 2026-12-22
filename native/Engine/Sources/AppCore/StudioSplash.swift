import Foundation

/* THE STUDIO INTRO: the Thinkswim opening, before the app's own launch curtain (LaunchCurtain,
   LaunchMotion). The launch image is ink with the lockup, and the curtain waits under this on that
   same picture, so the intro is drawn over it and gives way to it:

     0 – 300 ms       the ink drains off the bottom behind a wavy edge, leaving the studio's oat
     300 – 560        the waterline is drawn across, left to right
     300, 450, 600    the three heads come up through it (400 ms each, a little past and back), then bob
     850 – 1220       "thinkswim", then "EST. 2026 · BRISBANE", under the line
     1250 – 1400      one blink
     1650 – 2020      the heads dive, 60 ms apart
     1750 – 2300      the sea rises in ink from the foot of the screen to the top, over the words and
                      the line, and the curtain is there under it

   Everything is placed from a 390-pt-wide phone and scaled by the screen's width. The waterline
   sits at 60 % of the height, and always under the lockup, so the sea's ink never shows a part of
   it. Cold start only; never with Reduce Motion; Settings › Display › Appearance switches it off.
   A touch fades it out (skipFadeMs). The views are native/App/StudioSplash.swift. */
public enum StudioSplash {
    public static let drainMs: Double = 300
    public static let lineFromMs: Double = 300, lineToMs: Double = 560
    public static let riseAtMs: [Double] = [300, 450, 600]
    public static let riseMs: Double = 400
    public static let wordFromMs: Double = 850, wordToMs: Double = 1100
    public static let estFromMs: Double = 1000, estToMs: Double = 1220
    public static let blinkFromMs: Double = 1250, blinkToMs: Double = 1400
    public static let diveAtMs: [Double] = [1650, 1710, 1770]
    public static let diveMs: Double = 250
    public static let fillFromMs: Double = 1750, fillToMs: Double = 2300
    /// The intro is over: the sea is past the top.
    public static var endMs: Double { fillToMs }
    /// A touch: the intro fades out over this.
    public static let skipFadeMs: Double = 160
    /// A late frame counts as this much at most (as the curtain's clock).
    public static let frameCapMs: Double = 50
    /// Whatever happens, gone by this.
    public static let safetyMs: Double = 6000

    /// The reference width everything is placed from.
    public static let refW: Double = 390
    /// A head's 512 box is this wide on the reference phone.
    public static let headScale = 0.42
    /// Each head's left edge on the reference phone, and how far the middle one stands above the others.
    public static let headX: [Double] = [22, 92, 178]
    public static let headLift: [Double] = [0, 34, 0]
    /// The point a head rocks about, in its 512 box.
    public static let headPivot = (x: 107 / 0.42, y: 150 / 0.42)
    /// The words' baselines under the waterline, and their sizes, on the reference phone.
    public static let wordBaseline: Double = 89, wordSize: Double = 40
    public static let estBaseline: Double = 114, estSize: Double = 12
    public static let lineWidth: Double = 5

    public struct HeadPose: Equatable, Sendable {
        /// The head's box: its top left corner, in points.
        public var x: Double, y: Double
        /// Its lean, in degrees.
        public var angle: Double
    }
    public struct Drop: Equatable, Sendable { public var x: Double, y: Double, r: Double }

    /// One frame of the intro on a screen, in points.
    public struct Frame: Equatable, Sendable {
        /// The seconds the waves run on.
        public var seconds: Double
        /// The reference scale (the screen's width over 390).
        public var k: Double
        /// Where the heads surface.
        public var waterline: Double
        /// The edge's mean height: oat above it, and the heads are seen above it only. The draining
        /// ink's top, then the waterline, then the rising sea once it is past the waterline.
        public var seaY: Double
        /// The ink's top under the edge: oat between the two (the words sit there). The same as seaY
        /// while the ink drains and once the rising sea has reached the waterline.
        public var floorY: Double
        /// The waves' height.
        public var amp: Double
        /// How much of the waterline is drawn (from the left), and how strongly.
        public var lineTrim: Double, lineOpacity: Double
        public var heads: [HeadPose]
        /// The eyes' height (1 open, near 0 shut).
        public var eyeScale: Double
        public var wordOpacity: Double, wordDy: Double, estOpacity: Double
        public var drops: [Drop]
    }

    static func cl(_ x: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (x - a) / (b - a))) }
    static func easeOut(_ p: Double) -> Double { 1 - pow(1 - p, 3) }
    static func easeIn(_ p: Double) -> Double { p * p * p }
    static func easeInOut(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }
    /// Slow, quick, slow, more evenly than easeInOut (the sea coming up).
    static func swell(_ p: Double) -> Double { 0.5 - 0.5 * cos(.pi * p) }
    /// Past the end and back (the heads surfacing).
    static func back(_ p: Double) -> Double { let c = 2.2; return 1 + (c + 1) * pow(p - 1, 3) + c * pow(p - 1, 2) }

    /// Where the heads surface on a screen w × h whose launch lockup ends at `lockupBottom`:
    /// 60 % of the way down, and at least 16 pt (at the reference width) under the lockup.
    public static func waterline(w: Double, h: Double, lockupBottom: Double) -> Double {
        max(h * 0.6, lockupBottom + 16 * w / refW)
    }

    public static func frame(atMs t: Double, w: Double, h: Double, lockupBottom: Double) -> Frame {
        let k = w / refW, s = t / 1000
        let wl = waterline(w: w, h: h, lockupBottom: lockupBottom)
        let seaY: Double, floorY: Double, amp: Double
        if t < drainMs {
            seaY = -30 * k + easeInOut(cl(t, 0, drainMs)) * (h + 60 * k)
            floorY = seaY
            amp = 10 * k
        } else {
            // The ink comes back from under the screen to over its top.
            floorY = h + 40 * k - swell(cl(t, fillFromMs, fillToMs)) * (h + 100 * k)
            seaY = min(wl, floorY)
            amp = (5 + 10 * sin(.pi * cl(t, fillFromMs, fillToMs))) * k
        }
        var heads: [HeadPose] = []
        // No heads while the ink drains: they wait under the waterline, which is not there yet.
        for i in 0..<(t < drainMs ? 0 : headX.count) {
            let a = riseAtMs[i], d = diveAtMs[i], f = Double(i)
            let up = back(cl(t, a, a + riseMs))
            let bob = 6 * sin(s * 4.2 + f * 1.9) * cl(t, a + 300, a + 600)
            let down = easeIn(cl(t, d, d + diveMs))
            let y = wl + (-150 + (1 - up) * 260 + bob + down * 300 - headLift[i]) * k
            heads.append(HeadPose(x: headX[i] * k, y: y, angle: 3 * sin(s * 3 + f)))
        }
        var drops: [Drop] = []
        let dropFrom = diveAtMs[0] + 100, dropTo = fillToMs - 100
        if t > dropFrom && t < dropTo {
            let q = cl(t, dropFrom, dropTo)
            let at: [(Double, Double)] = [(70, -1), (150, 0.4), (240, 1.2), (110, 0.2), (205, -0.5)]
            for (i, p) in at.enumerated() {
                drops.append(Drop(x: (p.0 + p.1 * 40 * q) * k, y: seaY - 90 * k * sin(.pi * q) * (0.6 + 0.13 * Double(i)), r: (5 - 3 * q) * k))
            }
        }
        let word = easeOut(cl(t, wordFromMs, wordToMs))
        return Frame(seconds: s, k: k, waterline: wl, seaY: seaY, floorY: floorY, amp: amp,
                     lineTrim: easeOut(cl(t, lineFromMs, lineToMs)), lineOpacity: t < lineFromMs ? 0 : 1 - cl(t, fillToMs - 180, fillToMs),
                     heads: heads,
                     eyeScale: 1 - 0.92 * sin(.pi * cl(t, blinkFromMs, blinkToMs)),
                     wordOpacity: word, wordDy: (1 - word) * 16 * k,
                     estOpacity: cl(t, estFromMs, estToMs),
                     drops: drops)
    }

    /// The waves at x, over an edge's mean height: two of them.
    public static func wave(x: Double, _ f: Frame) -> Double {
        f.amp * sin(x / (38 * f.k) + f.seconds * 5) + f.amp * 0.5 * sin(x / (17 * f.k) - f.seconds * 3)
    }
    /// The edge's height at x.
    public static func edgeY(x: Double, _ f: Frame) -> Double { f.seaY + wave(x: x, f) }

    /// Whether this launch opens on the intro: switched on (the default), no Reduce Motion, and not
    /// a screenshot or test run (those ask for it by name).
    public static func plays(wanted: Bool, reduceMotion: Bool, testRun: Bool, asked: Bool) -> Bool {
        if testRun { return asked }
        return wanted && !reduceMotion
    }
}

/// The intro's clock: ms from its first frame, a late frame counted as 50 ms at most, so a hitch
/// while the app builds its first screen pauses the heads instead of skipping them.
public struct StudioSplashClock: Sendable {
    public private(set) var ms: Double = 0
    private var lastMs: Double? = nil
    public init() {}

    @discardableResult
    public mutating func tick(nowMs: Double) -> Double {
        guard let last = lastMs else { lastMs = nowMs; return ms }
        let dt = nowMs - last
        guard dt > 0 else { return ms }
        lastMs = nowMs
        ms += min(dt, StudioSplash.frameCapMs)
        return ms
    }
}
