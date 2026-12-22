import Foundation

/* THE LAUNCH CURTAIN: "uptempo", drawn in. It starts on the launch image's picture: UPTEMPO, cream
   on ink, the mark not there yet. Then the mark draws itself, line by line, inner ring, middle ring,
   outer arc, top arc: each line traced from its start to its end over 300 ms, each starting sooner
   than the last (240, 180, 135 ms apart) with a light tick, so the strokes overlap and quicken. When
   the top arc is whole the lockup shoots off up and to the right and the ink opens behind it along
   a 15° lean, a volt edge leading, as the first screen rises in. About 1.5 s. A tap skips it;
   Reduce Motion cross-fades from the name to the app. If the app is slow to draw, the finished
   lines breathe in turn until it is ready (CurtainClock).
   (Until 2026.12.21 the launch image had the whole mark and the curtain redrew it with a travelling
   gap; on the phone that read as a jitter, so the launch image lost the mark and the lines draw in.)
   All times in ms from the curtain's first frame. */
public enum LaunchMotion {
    // MARK: the lockup, placed as the launch image places it

    /// The lockup (tools/art/uptempo-word.json): 1033.2 × 783.7 in its own units, 1000 of which are
    /// 56 % of the screen's width; centred across, its middle 2 % of the height above the screen's.
    /// The launch image (tools/build-launch.mjs) places it by the same rule.
    public static let unitsShare = 0.56, lift = 0.02
    public static let lockupW = 1033.2, lockupH = 783.7
    /// Where the mark's ink (UptempoMark.inkBounds) sits in the lockup, centred over the name, 1.7
    /// times the old mark's height so it holds its own over the heavy name; the letters are CurtainArt's.
    public static let markBox = (x: 223.85, y: 3.6, w: 585.5, h: 492.8)
    /// The lines' width on the launch, in the mark's 1024 box: a touch over the icon's 34
    /// (UptempoMark.strokeWidth) so they sit with the letters' weight.
    public static let markStroke = 46.0
    /// The lockup's width on a screen this wide, in points.
    public static func lockupWidth(screenW: Double) -> Double { screenW * unitsShare * lockupW / 1000 }

    // MARK: 1 · the beats: each line drawn in, sooner each time

    /// Line i (UptempoMark.lineNames: inner, middle, outer, top) starts drawing at beatMs(i): 140,
    /// 380, 560, 695. Each gap is three quarters of the one before: the tempo rising.
    public static let firstBeatMs: Double = 140
    public static let beatGapsMs: [Double] = [240, 180, 135, 100]
    /// One beat per line.
    public static var lineCount: Int { beatGapsMs.count }
    public static func beatMs(_ i: Int) -> Double {
        firstBeatMs + beatGapsMs.prefix(max(0, min(i, beatGapsMs.count))).reduce(0, +)
    }
    /// How long one line takes to draw.
    public static let drawMs: Double = 300
    public static let drawCurve = CubicBezier(0.3, 0, 0.2, 1)
    /// When the lockup leaves if the app is ready: the top arc whole, and a breath after.
    public static var exitMs: Double { beatMs(lineCount - 1) + drawMs + 60 }
    /// How much of line i is drawn `t` ms into the curtain, 0 (none) to 1 (whole), from its start.
    public static func drawn(line i: Int, atMs t: Double) -> Double {
        drawCurve(min(1, max(0, (t - beatMs(i)) / drawMs)))
    }
    /// The haptic on each line's beat and the exit (a light impact), a little stronger each time.
    public static let beatIntensity: [Double] = [0.5, 0.62, 0.74, 0.87, 1]
    /// CurtainClock's stages: 0…4 lines begun, then the exit, the ink opening (the launch-in), done.
    public static var exitStage: Int { lineCount + 1 }
    public static var inStage: Int { lineCount + 2 }
    public static var doneStage: Int { lineCount + 3 }
    /// The wipe's lean: its edge stands 15° right of upright.
    public static let slantDegrees = 15.0
    /// Up the edge, in screen axes (y down): (sin 15°, −cos 15°).
    public static var slant: (x: Double, y: Double) {
        let a = slantDegrees * .pi / 180
        return (sin(a), -cos(a))
    }

    // MARK: 2 · holding, when the app is slow

    /// After the last line's beat, while the app is not ready, the lines pulse in turn: each one 35 %
    /// thicker and back over 70 % of a 720 ms cycle, 10 % of a cycle after the one before (so the top
    /// arc comes to rest just as the cycle ends). The exit waits for a cycle's end (all four at rest),
    /// and goes after 4 cycles whatever happens.
    public static let holdCycleMs: Double = 720
    public static let holdWidth = 0.18
    public static let maxHoldCycles = 4
    public static func breath(line i: Int, holdMs t: Double) -> Double {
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
    /// letters 10 ms behind the lines above them, fading out over the first 45 % of their move.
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

    /// The ink opens from 70 ms after the exit, over 400 ms: its edge leans 15°, and runs across the
    /// screen behind the lockup with a 14 pt volt band leading it.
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
   beat instead of skipping it). It also decides when the lockup leaves: on the fifth beat if the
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

    /// How long the lines have been pulsing (0 while beating or once the exit starts).
    public var holdMs: Double {
        let end = exitAt ?? ms
        return max(0, min(ms, end) - LaunchMotion.exitMs)
    }
    /// ms since the exit started (negative before).
    public var sinceExit: Double { exitAt.map { ms - $0 } ?? -1 }
    /// 0 to 4: lines begun; 5 (exitStage): the exit started; 6 (inStage): the ink is opening (the
    /// launch-in); 7 (doneStage): done.
    public var stage: Int {
        if let e = exitAt {
            let t = ms - e
            if t >= LaunchMotion.exitTotalMs { return LaunchMotion.doneStage }
            if t >= LaunchMotion.launchInAtMs { return LaunchMotion.inStage }
            return LaunchMotion.exitStage
        }
        return (0..<LaunchMotion.lineCount).filter { ms >= LaunchMotion.beatMs($0) }.count
    }
    public var done: Bool { stage == LaunchMotion.doneStage }
}
