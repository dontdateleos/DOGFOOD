import Foundation

/* THE LAUNCH CURTAIN: "uptempo", the beat quickening. It starts on the launch image's picture (the
   mark over UPTEMPO on ink, same size and place). The three leaves pop in turn, left to right, each
   beat sooner than the last (300, 220, 160 ms apart), a light tick on each; on the fourth beat the
   lockup shoots off up and to the right, the way the mark rises, and the ink opens behind it along
   the leaves' slant, a volt edge leading, as the first screen rises in. About 1.3 s. A tap skips
   it; Reduce Motion cross-fades instead. If the app is slow to draw, the leaves breathe on the last
   beat until it is ready (CurtainClock). Deliberately not the web's curtain (PARITY.md).
   All times in ms from the curtain's first frame. */
public enum LaunchMotion {
    // MARK: the lockup, placed as the launch image places it

    /// The lockup (tools/art/uptempo-word.json): 1033.2 × 509.8 in its own units, 1000 of which are
    /// 56 % of the screen's width; centred across, its middle 2 % of the height above the screen's.
    /// The launch image (tools/build-launch.mjs) places it by the same rule.
    public static let unitsShare = 0.56, lift = 0.02
    public static let lockupW = 1033.2, lockupH = 509.8
    /// Where the mark's 706 × 330 viewBox sits in the lockup; the letters are CurtainArt's.
    public static let markBox = (x: 206.6, y: 0.0, w: 620.0, h: 289.8)
    /// The lockup's width on a screen this wide, in points.
    public static func lockupWidth(screenW: Double) -> Double { screenW * unitsShare * lockupW / 1000 }

    // MARK: 1 · the beats

    /// Leaf i pops at beatMs(i): 140, 440, 660; the exit is the fourth beat, at 820. Each gap is
    /// about three quarters of the one before (300, 220, 160): the tempo rising.
    public static let firstBeatMs: Double = 140
    public static let beatGapsMs: [Double] = [300, 220, 160]
    public static func beatMs(_ i: Int) -> Double {
        firstBeatMs + beatGapsMs.prefix(max(0, min(i, beatGapsMs.count))).reduce(0, +)
    }
    /// When the lockup leaves if the app is ready: the fourth beat.
    public static var exitMs: Double { beatMs(3) }
    /// One pop: up in 90 ms (fast out), back down past rest by 16 % in 150 ms, settled 130 ms later.
    public static let popUp = MotionTiming(90, CubicBezier(0.2, 0.8, 0.3, 1))
    public static let popDown = MotionTiming(150, CubicBezier(0.5, 0, 0.5, 1))
    public static let popSettle = MotionTiming(130, CubicBezier(0.4, 0, 0.4, 1))
    public static let popOvershoot = 0.16
    public static var popMs: Double { popUp.ms + popDown.ms + popSettle.ms }
    /// At the top of a pop a leaf is 18 % bigger and has moved 30 % of its height up its own slant.
    public static let popScale = 0.18, popLift = 0.30
    /// The leaves' slant: their sides lean 15° right of upright (skewX −34°, then −19°).
    public static let slantDegrees = 15.0
    /// Up the slant, in screen axes (y down): (sin 15°, −cos 15°).
    public static var slant: (x: Double, y: Double) {
        let a = slantDegrees * .pi / 180
        return (sin(a), -cos(a))
    }
    /// A pop's shape `t` ms after its beat: 0 at rest, 1 at the top, −0.16 at the bottom of the settle.
    public static func pop(atMs t: Double) -> Double {
        if t <= 0 { return 0 }
        let u = popUp.ms, d = popDown.ms, s = popSettle.ms
        if t < u { return popUp.curve(t / u) }
        if t < u + d { return 1 - (1 + popOvershoot) * popDown.curve((t - u) / d) }
        if t < u + d + s { return -popOvershoot * (1 - popSettle.curve((t - u - d) / s)) }
        return 0
    }
    /// The haptic on each beat and the exit (a light impact), a little stronger each time.
    public static let beatIntensity: [Double] = [0.55, 0.7, 0.85, 1]

    // MARK: 2 · holding, when the app is slow

    /// After the third beat, while the app is not ready, the leaves breathe in turn: each one 3 %
    /// bigger and back over 70 % of a 720 ms cycle, 10 % of a cycle after the one before. The exit
    /// waits for a cycle's end (all three at rest), and goes after 4 cycles whatever happens.
    public static let holdCycleMs: Double = 720
    public static let holdScale = 0.03
    public static let maxHoldCycles = 4
    public static func breath(leaf i: Int, holdMs t: Double) -> Double {
        guard t > 0 else { return 0 }
        let u = t.truncatingRemainder(dividingBy: holdCycleMs) / holdCycleMs - 0.1 * Double(i)
        guard u > 0, u < 0.7 else { return 0 }
        let v = sin(Double.pi * u / 0.7)
        return v * v
    }
    /// "Ready": this many frames in a row came within 34 ms of the one before. A longer gap counts
    /// as at most 50 ms of the curtain's clock, so a hitch pauses it instead of jumping it.
    public static let readyFrames = 6
    public static let smoothFrameMs: Double = 34
    public static let frameCapMs: Double = 50

    // MARK: 3 · the exit and the wipe (ms after the exit starts)

    /// The lockup leaves at 20° above the horizontal, 1.6 screen widths in 320 ms, speeding up all
    /// the way (ease-in), growing 12 %; the rightmost piece first, the leftmost 50 ms later; the
    /// letters 10 ms behind the leaves above them, fading out over the first 45 % of their move.
    public static let exit = MotionTiming(320, CubicBezier(0.6, 0, 0.9, 0.55))
    public static let exitDegrees = 20.0
    public static var exitDirection: (x: Double, y: Double) {
        let a = exitDegrees * .pi / 180
        return (cos(a), -sin(a))
    }
    public static let exitWidths = 1.6, exitGrow = 0.12
    public static let exitStaggerMs: Double = 50, letterLagMs: Double = 10, letterFade = 2.2
    /// A piece whose middle is at `x` in lockup units starts this long after the exit.
    public static func exitDelayMs(x: Double, letter: Bool) -> Double {
        exitStaggerMs * (1 - min(1, max(0, x / lockupW))) + (letter ? letterLagMs : 0)
    }
    /// How far through its move a piece is (eased), `t` ms after the exit started.
    public static func exitProgress(atMs t: Double, delayMs: Double) -> Double {
        exit.progress(atMs: t - delayMs)
    }
    /// A letter's opacity as it leaves.
    public static func letterOpacity(_ progress: Double) -> Double { 1 - min(1, max(0, progress * letterFade)) }

    /// The ink opens from 70 ms after the exit, over 400 ms: its edge leans with the leaves, and
    /// runs across the screen behind the lockup with a 14 pt volt band leading it.
    public static let wipe = MotionTiming(400, delay: 70, CubicBezier(0.65, 0, 0.3, 1))
    public static let wipePad: Double = 40, wipeBand: Double = 14
    /// Across the edge (the edge's normal), pointing the way the ink goes: (cos 15°, sin 15°).
    public static var wipeNormal: (x: Double, y: Double) {
        let a = slantDegrees * .pi / 180
        return (cos(a), sin(a))
    }
    /// Where the edge is, as n·p for points p on it: the ink covers n·p ≥ this; the volt band
    /// covers the 14 pt before it. From 40 pt before the screen to past its far corner.
    public static func wipeEdge(atMs t: Double, screenW: Double, screenH: Double) -> Double {
        let n = wipeNormal, far = n.x * screenW + n.y * screenH
        return -wipePad + (far + 2 * wipePad + wipeBand) * wipe.progress(atMs: t)
    }
    /// The curtain is gone this long after the exit starts.
    public static var exitTotalMs: Double { wipe.delayMs + wipe.ms + 10 }
    /// The first screen starts rising when the ink starts to open.
    public static var launchInAtMs: Double { wipe.delayMs }
    /// Whatever happens, gone after this long (a stall the clock never sees).
    public static let safetyMs: Double = 8000

    // MARK: taps and Reduce Motion

    /// A tap skips it: the curtain fades over 160 ms.
    public static let tapFadeMs: Double = 160
    /// Reduce Motion: the launch picture holds 200 ms, then cross-fades to the app over 300 ms.
    public static let reducedHoldMs: Double = 200
    public static let reducedFade = MotionTiming(300, delay: 200, .easeInOut)

    // The launch-in, from the moment the ink starts to open (LaunchCurtain ticks launchToken).

    /// tfWash: the band comes down 70 pt and in (950 ms).
    public static let wash = MotionTiming(950, CubicBezier(0.2, 0.7, 0.2, 1))
    public static let washFrom: Double = -70
    /// tfLines: the contour lines from nothing and 106 % (1.3 s, ease-out).
    public static let lines = MotionTiming(1300, .easeOut)
    public static let linesFrom = 1.06
    /// tfUp: the first screen's rows from 55 % and 6 pt down (550 ms; 240, 300, 360, 420, then 480 ms in).
    public static let rowUp = MotionTiming(550, CubicBezier(0.2, 0.7, 0.2, 1))
    public static func rowDelayMs(_ i: Int) -> Double { 240 + Double(min(max(i, 0), 4)) * 60 }
    public static let rowFromOpacity = 0.55, rowFrom: Double = 6
    /// The tab bar the same way, 500 ms from 200.
    public static let navUp = MotionTiming(500, delay: 200, CubicBezier(0.2, 0.7, 0.2, 1))
    public static let inMs: Double = 1900
}

/* The curtain's own clock. Fed each frame's time, it runs in ms from the first frame, but a frame
   that comes late counts as at most 50 ms (a hitch while the app builds its first screen pauses the
   beat instead of skipping it). It also decides when the lockup leaves: on the fourth beat if the
   last 6 frames came on time, else at the end of the first breathing cycle that finds them so (at
   most 4 cycles). `stage` counts what has happened, for the haptics and the launch-in. */
public struct CurtainClock: Sendable {
    public private(set) var ms: Double = 0
    /// When the exit starts (curtain ms), once decided.
    public private(set) var exitAt: Double? = nil
    private var lastMs: Double? = nil
    private var smooth = 0
    private var nextChance = LaunchMotion.exitMs
    private let frozen: Bool

    public init() { frozen = false }
    /// A clock that stands at `ms`, the app taken as ready (the screenshot of one frame).
    public init(fixedAt ms: Double) {
        frozen = true
        self.ms = ms
        exitAt = ms >= LaunchMotion.exitMs ? LaunchMotion.exitMs : nil
    }

    /// One frame at `nowMs` (any clock in ms); returns the curtain's ms.
    @discardableResult
    public mutating func tick(nowMs: Double) -> Double {
        guard !frozen else { return ms }
        guard let last = lastMs else { lastMs = nowMs; return ms }
        let dt = nowMs - last
        guard dt > 0 else { return ms }
        lastMs = nowMs
        ms += min(dt, LaunchMotion.frameCapMs)
        smooth = dt <= LaunchMotion.smoothFrameMs ? smooth + 1 : 0
        while exitAt == nil, ms >= nextChance {
            let held = (nextChance - LaunchMotion.exitMs) / LaunchMotion.holdCycleMs
            if smooth >= LaunchMotion.readyFrames || held >= Double(LaunchMotion.maxHoldCycles) {
                exitAt = nextChance
            } else {
                nextChance += LaunchMotion.holdCycleMs
            }
        }
        return ms
    }

    /// How long the leaves have been breathing (0 while beating or once the exit starts).
    public var holdMs: Double {
        let end = exitAt ?? ms
        return max(0, min(ms, end) - LaunchMotion.exitMs)
    }
    /// ms since the exit started (negative before).
    public var sinceExit: Double { exitAt.map { ms - $0 } ?? -1 }
    /// 0 to 3: beats played; 4: the exit started; 5: the ink is opening (the launch-in); 6: done.
    public var stage: Int {
        if let e = exitAt {
            let t = ms - e
            if t >= LaunchMotion.exitTotalMs { return 6 }
            if t >= LaunchMotion.launchInAtMs { return 5 }
            return 4
        }
        return (0..<3).filter { ms >= LaunchMotion.beatMs($0) }.count
    }
    public var done: Bool { stage == 6 }
}
