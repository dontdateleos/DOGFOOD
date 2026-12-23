import Foundation
import StoreCore

/* MOTION: the current app's timings, curves and sequencing, in one place, so the SwiftUI app
   (native/App/Motion*.swift) moves as the web does and the numbers can be checked on Linux.
   Every value here is read off index.html (the Studio motion layer, "MOTION 7 · 8 · 13", the
   Studio hero intro and CELEBRATE); docs/swift/MOTION.md lists each one beside its source.

   The Studio look clamps its own scripted motion: any cubic-bezier with an overshoot (a y above 1)
   is replaced with (.2,.7,.2,1) and no scale goes past 1.06 (the wrapper around
   Element.prototype.animate, "Studio motion: calm and precise"). CSS animations are not clamped
   (the tab bar's pop keeps its overshoot). The values below are the ones that actually run. */

/// A CSS cubic-bezier timing function, solved as browsers do (Newton's method, then bisection).
public struct CubicBezier: Equatable, Sendable {
    public let x1: Double, y1: Double, x2: Double, y2: Double
    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2 }

    private var cx: Double { 3 * x1 }
    private var bx: Double { 3 * (x2 - x1) - cx }
    private var ax: Double { 1 - cx - bx }
    private var cy: Double { 3 * y1 }
    private var by: Double { 3 * (y2 - y1) - cy }
    private var ay: Double { 1 - cy - by }
    private func sampleX(_ t: Double) -> Double { ((ax * t + bx) * t + cx) * t }
    private func sampleY(_ t: Double) -> Double { ((ay * t + by) * t + cy) * t }
    private func slopeX(_ t: Double) -> Double { (3 * ax * t + 2 * bx) * t + cx }

    private func solveX(_ x: Double) -> Double {
        let eps = 1e-7
        var t = x
        for _ in 0..<8 {
            let e = sampleX(t) - x
            if abs(e) < eps { return t }
            let d = slopeX(t)
            if abs(d) < 1e-6 { break }
            t -= e / d
        }
        var lo = 0.0, hi = 1.0
        t = x
        if t < lo { return lo }
        if t > hi { return hi }
        while lo < hi {
            let v = sampleX(t)
            if abs(v - x) < eps { return t }
            if x > v { lo = t } else { hi = t }
            t = (hi - lo) / 2 + lo
            if hi - lo < 1e-12 { break }
        }
        return t
    }

    /// The eased progress at linear progress `x` (0…1).
    public func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        return sampleY(solveX(x))
    }

    public static let linear = CubicBezier(0, 0, 1, 1)
    public static let ease = CubicBezier(0.25, 0.1, 0.25, 1)
    public static let easeIn = CubicBezier(0.42, 0, 1, 1)
    public static let easeOut = CubicBezier(0, 0, 0.58, 1)
    public static let easeInOut = CubicBezier(0.42, 0, 0.58, 1)
    /// The Studio motion layer's EASE: page rise, opened pages and sections, sheet titles.
    public static let studio = CubicBezier(0.2, 0.8, 0.2, 1)
    /// The Studio clamp's replacement for any overshoot, and the hero intro and bars.
    public static let calm = CubicBezier(0.2, 0.7, 0.2, 1)
    /// The tab colour sweep, the Log set tick and the ticks row filling.
    public static let sweep = CubicBezier(0.3, 0.7, 0.2, 1)
    /// A sheet going back down.
    public static let sheetOut = CubicBezier(0.4, 0, 1, 1)
    /// The confetti's fall.
    public static let fall = CubicBezier(0.4, 0.1, 0.75, 0.9)
    /// The tab bar's pop (a CSS animation, so the Studio clamp leaves its overshoot alone).
    public static let navPop = CubicBezier(0.3, 1.6, 0.5, 1)
    /// uiPlay's default: collapsibles opening, the old panel slide.
    public static let ui = CubicBezier(0.3, 0.9, 0.3, 1)
    /// The 1 - (1 - k)³ the count-ups and the Charge gauge use (requestAnimationFrame, not CSS).
    public static func outCubic(_ k: Double) -> Double { let c = min(1, max(0, k)); return 1 - pow(1 - c, 3) }
}

/// One timed piece of motion: how long, after how long, on what curve.
public struct MotionTiming: Equatable, Sendable {
    public let ms: Double
    public let delayMs: Double
    public let curve: CubicBezier
    public init(_ ms: Double, delay: Double = 0, _ curve: CubicBezier) { self.ms = ms; self.delayMs = delay; self.curve = curve }
    public var seconds: Double { ms / 1000 }
    public var delay: Double { delayMs / 1000 }
    /// Eased progress `ms` after the start (delay included), 0 before it starts.
    public func progress(atMs t: Double) -> Double { curve(min(1, max(0, (t - delayMs) / ms))) }
}

public enum Motion {
    // MARK: tabs

    /// MOTION 7: the new tab's colour sweeps over the band from the side its tab sits on.
    public static let sweep = MotionTiming(340, .sweep)
    /// The soft-edged sweep layer: the gradient's feather is 35 % of the screen's width.
    public static let sweepFeather = 0.35
    /// The band's own layer fades in under the sweep.
    public static let bandFade = MotionTiming(240, .easeOut)
    /// body background-color (the tone) eases over 320 ms.
    public static let toneChange = MotionTiming(320, .ease)
    /// Tab order, left to right; a move to a later tab sweeps in from the right.
    public static let tabOrder = ["train", "fuel", "recover", "build", "track", "settings"]
    /// +1: the new colour comes from the right; -1: from the left. Unknown tabs come from the right.
    public static func sweepDirection(from a: String, to b: String) -> Int {
        guard let ia = tabOrder.firstIndex(of: a), let ib = tabOrder.firstIndex(of: b) else { return 1 }
        return ib > ia ? 1 : -1
    }
    /// The rows of a tab rise at once with the sweep: 300 ms each, 30 ms apart, the stagger stops
    /// at the sixth row; first nine rows only.
    public static let tabRise = MotionTiming(300, .studio)
    public static let tabRiseFrom: Double = 10
    public static func tabRiseDelayMs(_ row: Int) -> Double { Double(min(max(row, 0), 5)) * 30 }
    /// A page's rows rising when it is not a tab change (the first show, Session done): 480 ms,
    /// 40 ms apart, from 14 pt down.
    public static let pageRise = MotionTiming(480, .studio)
    public static let pageRiseFrom: Double = 14
    public static func pageRiseDelayMs(_ row: Int, base: Double = 0) -> Double { base + Double(max(row, 0)) * 40 }
    public static let riseRows = 9

    /// The tab bar: the dot glides to the new tab; the new tab's label pops.
    public static let navDot = MotionTiming(320, .studio)
    public static let navLabel = MotionTiming(140, .calm)
    public static let navPop = MotionTiming(450, .navPop)
    /// tfPop: scale .88, then 1.08 lifted 3 pt at 60 %, then rest.
    public static func navPopFrame(_ k: Double) -> (scale: Double, dy: Double) {
        let p = navPop.curve(min(1, max(0, k)))
        if p <= 0.6 { let f = p / 0.6; return (0.88 + (1.08 - 0.88) * f, -3 * f) }
        let f = (p - 0.6) / 0.4
        return (1.08 + (1 - 1.08) * f, -3 + 3 * f)
    }

    // MARK: the hero (label, figure, caption, gauge, bars) when a tab or view opens

    /// Each of the label, figure, caption, title, minutes and button rises from 6 pt down at
    /// 40 % opacity, 20 ms apart.
    public static let heroIntro = MotionTiming(260, .calm)
    public static let heroIntroFrom: Double = 6
    public static let heroIntroOpacity: Double = 0.4
    public static func heroIntroDelayMs(_ i: Int) -> Double { Double(max(i, 0)) * 20 }
    /// The hero figure counts up: 800 ms (600 on Track's hero), 1 - (1 - k)³.
    public static let countUpMs: Double = 800
    public static let trackCountUpMs: Double = 600
    /// The Charge gauge's ticks fill in step with its count-up.
    public static let gaugeMs: Double = 800
    public static func gaugeTicks(_ n: Int, atMs t: Double) -> Int { Whole.int((Double(n) * CubicBezier.outCubic(t / gaugeMs)).rounded(.down)) }
    /// Bars grow from the baseline: 560 ms, starting 200 ms in, min(18, 400 / count) ms apart.
    public static let bars = MotionTiming(560, .calm)
    public static func barDelayMs(_ i: Int, of n: Int) -> Double { 200 + Double(max(i, 0)) * min(18, 400 / Double(max(1, n))) }
    /// A chart's line draws in (Track sparklines and the trend chart), and the page charts.
    public static let sparkDraw = MotionTiming(700, .sweep)
    public static let chartDraw = MotionTiming(900, .easeOut)
    public static let chartDots = MotionTiming(350, delay: 850, .calm)

    /// The count-up of a number at the start of a piece of text, as the web's countUp does it:
    /// the text's first number goes from 0 to its value; commas and decimals are kept; at 1 the
    /// text is exactly as given. Text without a number, or whose number is 0, does not count.
    public static func countUp(_ text: String, _ k: Double) -> String {
        guard let m = leadingNumber(text) else { return text }
        if k >= 1 { return text }
        let v = m.value * CubicBezier.outCubic(k)
        var s = fixed(v, m.decimals)
        if m.comma { s = commas(s) }
        return m.head + s + m.tail
    }
    /// Whether `countUp` would move this text at all.
    public static func counts(_ text: String) -> Bool { leadingNumber(text) != nil }

    private static func leadingNumber(_ text: String) -> (head: String, value: Double, decimals: Int, comma: Bool, tail: String)? {
        // /^(\D*?)(-?[\d,]*\.?\d+)(.*)$/
        let cs = Array(text)
        guard let first = cs.firstIndex(where: { $0.isASCII && $0.isNumber }) else { return nil }
        var start = first
        // The number may start with commas or a point before its first digit only as `[\d,]*\.?`:
        // walk back over a "." or "-" directly before the first digit.
        if start > 0, cs[start - 1] == "." { start -= 1 }
        if start > 0, cs[start - 1] == "-" { start -= 1 }
        var end = first
        while end < cs.count, (cs[end].isASCII && cs[end].isNumber) || cs[end] == "," { end += 1 }
        if end < cs.count - 1, cs[end] == ".", cs[end + 1].isASCII, cs[end + 1].isNumber, !cs[start..<end].contains(".") {
            end += 1
            while end < cs.count, cs[end].isASCII, cs[end].isNumber { end += 1 }
        }
        // the regex's number ends in a digit
        while end > start, !(cs[end - 1].isASCII && cs[end - 1].isNumber) { end -= 1 }
        let raw = String(cs[start..<end])
        guard let v = Double(raw.replacingOccurrences(of: ",", with: "")), v.isFinite, v != 0 else { return nil }
        let dec = raw.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first.map { $0.count } ?? 0
        return (String(cs[0..<start]), v, dec, raw.contains(","), String(cs[end...]))
    }
    private static func fixed(_ v: Double, _ d: Int) -> String {
        let p = pow(10, Double(d))
        let r = (abs(v) * p + 0.5).rounded(.down) / p * (v < 0 ? -1 : 1)
        return String(format: "%.\(d)f", r)
    }
    private static func commas(_ s: String) -> String {
        let neg = s.hasPrefix("-")
        let body = neg ? String(s.dropFirst()) : s
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        var whole = Array(parts[0]), out = ""
        while whole.count > 3 { out = "," + String(whole.suffix(3)) + out; whole.removeLast(3) }
        out = String(whole) + out
        if parts.count > 1 { out += "." + parts[1] }
        return (neg ? "-" : "") + out
    }

    // MARK: sheets and pages

    /// MOTION 8: a sheet comes up on a spring (damping .78, 7 / .78 rad over the run, about 2 %
    /// past the line at 55 %), and goes back down quickly.
    public static let sheetInMs: Double = 440
    public static let sheetOut = MotionTiming(200, .sheetOut)
    public static let sheetDamping = 0.78
    /// The web's spring as `linear()` points: 33 samples over the 440 ms.
    public static func sheetSpring(_ t: Double) -> Double {
        if t >= 1 { return 1 }
        let z = sheetDamping, w = 7 / z, wd = w * (1 - z * z).squareRoot()
        return 1 - exp(-z * w * t) * (cos(wd * t) + (z * w / wd) * sin(wd * t))
    }
    /// The same spring for SwiftUI's interpolatingSpring (mass 1): natural frequency 7 / .78 per
    /// 440 ms.
    public static var sheetStiffness: Double { let w = (7 / sheetDamping) / (sheetInMs / 1000); return w * w }
    public static var sheetSpringDamping: Double { let w = (7 / sheetDamping) / (sheetInMs / 1000); return 2 * sheetDamping * w }
    /// The scrim: dims in over 240 ms, out over 180 ms (with a 6 pt blur, none behind the log sheet).
    public static let scrimIn = MotionTiming(240, .easeOut)
    public static let scrimOut = MotionTiming(180, .easeIn)
    public static let scrimOpacity = 0.35
    /// The sheet's title rises 8 pt in after the panel, 140 ms in.
    public static let sheetTitle = MotionTiming(300, delay: 140, .studio)
    /// Pages that open on top (a score's page, Session done) slide in from the right.
    public static let pageSlide = MotionTiming(400, .studio)
    /// Sections opened inside Build and Settings slide 44 pt in from the side they open to.
    public static let sectionSlide = MotionTiming(340, .studio)
    public static let sectionSlideFrom: Double = 44
    /// A collapsible section opens to its height (and fades in).
    public static let collapse = MotionTiming(260, .ui)
    /// The back button and title on an opened page pop in (scale .3 → 1, a slight turn).
    public static let pageTitlePop = MotionTiming(420, .calm)

    // MARK: presses

    /// Buttons press down under the finger: scale .97, opacity .82, 140 ms.
    public static let press = MotionTiming(140, .calm)
    public static let pressScale = 0.97, pressOpacity = 0.82
    /// The tab bar's buttons press to .92.
    public static let navPressScale = 0.92
    /// Pills and the big buttons (.st-btn, .go, chips): scale .95, opacity .86, 120 ms ease.
    public static let pillPress = MotionTiming(120, .ease)
    public static let pillPressScale = 0.95, pillPressOpacity = 0.86

    // MARK: toasts

    /// The toast: opacity in two steps over 100 ms, the move in three over 120 ms, from 22 pt
    /// below (or above, when the last tap was in the top half). Gone after 1.8 s (3 s for a
    /// celebration's line).
    public static let toastOpacityMs: Double = 100, toastOpacitySteps = 2
    public static let toastMoveMs: Double = 120, toastMoveSteps = 3
    public static let toastFrom: Double = 22
    public static let toastMs: Double = 1800, toastLongMs: Double = 3000
    /// CSS steps(n, end): the value jumps at the end of each of n equal parts.
    public static func steps(_ k: Double, _ n: Int) -> Double {
        if k >= 1 { return 1 }
        if k <= 0 { return 0 }
        return (k * Double(n)).rounded(.down) / Double(n)
    }
    /// Which way the toast comes from: up from below for a tap low on the screen, down from
    /// above for a tap high on it.
    public static func toastOffset(lastTapY: Double?, screenHeight: Double) -> Double {
        guard let y = lastTapY else { return 20 }
        return y < screenHeight * 0.5 ? -toastFrom : toastFrom
    }

    // MARK: the log sheet and the rest countdown

    /// MOTION 13: Log set closes up into a tick at its right end and opens back out.
    public static let logMorph = MotionTiming(480, .sweep)
    /// The pill's clip at progress p (eased): 0 = the whole pill, 1 = the dot at its right end.
    /// Keyframes: fade in by 8 %, closed by 30 %, held to 88 %, open and gone at 100 %.
    public static func logMorphFrame(_ k: Double) -> (closed: Double, tickOpacity: Double, pillOpacity: Double) {
        let p = logMorph.curve(min(1, max(0, k)))
        let closed: Double, op: Double, pill: Double
        switch p {
        case ..<0.08: closed = 0; op = p / 0.08
        case ..<0.3: closed = (p - 0.08) / 0.22; op = 1
        case ..<0.88: closed = 1; op = 1
        default: let f = (p - 0.88) / 0.12; closed = 1 - f; op = 1 - f
        }
        switch p {
        case ..<0.08: pill = 1 - p / 0.08
        case ..<0.9: pill = 0
        default: pill = (p - 0.9) / 0.1
        }
        return (closed, op, pill)
    }
    /// The tick inside it draws in 90 ms after the tap, over 120 ms.
    public static let logTickDraw = MotionTiming(120, delay: 90, .easeOut)
    /// The set's mark in the ticks row fills left to right.
    public static let stickFill = MotionTiming(280, .sweep)
    /// A ticked row's circle fills (scale 0 → 1) and the tick fades in after it.
    public static let rowTick = MotionTiming(320, .studio)
    /// A ticked drill (warm-up or cool-down row) pops: .82, then 1.06 at 55 % (the Studio clamp
    /// of 1.18), then rest, 380 ms.
    public static let drillPop = MotionTiming(380, .calm)
    public static func drillPopScale(_ k: Double) -> Double {
        let p = drillPop.curve(min(1, max(0, k)))
        return p <= 0.55 ? 0.82 + (1.06 - 0.82) * (p / 0.55) : 1.06 + (1 - 1.06) * ((p - 0.55) / 0.45)
    }
    /// The rest countdown rises in (24 pt, 260 ms ease-out), held until 320 ms after the tap
    /// that started it, so the tick lands first.
    public static let restIn = MotionTiming(260, .easeOut)
    public static let restInFrom: Double = 24
    public static let restWaitMs: Double = 320
    public static func restDelayMs(sinceTapMs: Double) -> Double { max(0, restWaitMs - sinceTapMs) }
    /// The countdown's ticks dim over 250 ms as time passes.
    public static let restTicks = MotionTiming(250, .ease)
    /// The log sheet's clock dot breathes: scale .5 and 40 % at the middle of 2.4 s.
    public static let timerBreathMs: Double = 2400
    /// The lift summary slides up (400 ms) and its bars grow (600 ms); it goes by itself after 4.5 s.
    public static let liftSummaryIn = MotionTiming(400, .studio)
    public static let liftSummaryBars = MotionTiming(600, .studio)
    public static let liftSummaryAutoMs: Double = 4500

    // MARK: the morning check-in's streak

    /// Done on the check-in: the card swells to 1.03 at 40 % (520 ms); the day count swaps at
    /// half of 500 ms and pops (.7 → 1.06 at 55 %, 520 ms from 200 ms); the check-in saves 950 ms in.
    public static let streakCard = MotionTiming(520, .linear)
    public static let streakNumber = MotionTiming(520, delay: 200, .calm)
    public static let streakSwapMs: Double = 250
    public static let streakSaveMs: Double = 950

    // MARK: Session done (#s2done, MOTION "6 + 10" and the title hop)

    /// The page slides in from the right edge (400 ms) as the log sheet goes.
    public static let doneSlide = MotionTiming(400, .studio)
    /// The page comes up 500 ms after the save (setTimeout(show, 500)).
    public static let doneShowMs: Double = 500
    /// The title hops four times over 1.7 s, 350 ms in (ease-out over the whole run).
    public static let doneHop = MotionTiming(1700, delay: 350, .easeOut)
    /// The hop at linear progress k: a squash (1.04, .95) at each quarter's 2 %, up 14 pt and
    /// stretched (.98, 1.04) at 13 %, back at 24 %.
    public static func doneHopFrame(_ k: Double) -> (dy: Double, sx: Double, sy: Double) {
        var keys: [(Double, Double, Double, Double)] = [(0, 0, 1, 1)]
        for i in 0..<4 {
            let o = Double(i) / 4
            keys.append((o + 0.02, 0, 1.04, 0.95)); keys.append((o + 0.13, -14, 0.98, 1.04)); keys.append((o + 0.24, 0, 1, 1))
        }
        keys.append((1, 0, 1, 1))
        let p = doneHop.curve(min(1, max(0, k)))
        var j = 0
        while j < keys.count - 2 && p > keys[j + 1].0 { j += 1 }
        let a = keys[j], b = keys[j + 1]
        let f = b.0 > a.0 ? min(1, max(0, (p - a.0) / (b.0 - a.0))) : 1
        return (a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f, a.3 + (b.3 - a.3) * f)
    }
    /// The rows under the figures rise (the page rise: 480 ms, 40 ms apart, from 14 pt), 380 ms in.
    public static let doneRowsMs: Double = 380
    /// The new best's row shakes 700 ms after the rows start (520 ms, linear keyframes).
    public static let doneShake = MotionTiming(520, delay: 1080, .linear)
    public static func doneShakeFrame(_ k: Double) -> (dx: Double, rotation: Double) {
        let keys: [(Double, Double, Double)] = [(0, 0, 0), (0.2, -8, -1.5), (0.4, 8, 1.5), (0.6, -4, 0), (0.8, 3, 0), (1, 0, 0)]
        let p = min(1, max(0, k))
        var j = 0
        while j < keys.count - 2 && p > keys[j + 1].0 { j += 1 }
        let a = keys[j], b = keys[j + 1], f = (p - a.0) / (b.0 - a.0)
        return (a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f)
    }
    /// The part of a bar past the old best grows from its left (psGrow, 700 ms).
    public static let doneBarGrow = MotionTiming(700, CubicBezier(0.22, 0.9, 0.24, 1))
    /// The figures count up 300 ms after the page opens.
    public static let doneCountDelayMs: Double = 300
    /// Screenshots hold the banner's endless fall this far in, on both sides.
    public static let doneBannerHoldS: Double = 2
}

/* Which figures move (the figure loop's tick in index.html): of the figures on screen, the three
   nearest the middle, each 400 ms behind the one before; the rest stand still at the end of the
   move. */
public enum FigureStage {
    public static let liveCount = 3
    public static let staggerS = 0.4
    /// Each figure's place among the moving ones (0 nearest the middle), from its top and bottom
    /// on screen; figures off screen or past the third are left out.
    public static func live(_ frames: [Int: (top: Double, bottom: Double)], screenHeight vh: Double) -> [Int: Int] {
        let mid = vh / 2
        var vis: [(id: Int, d: Double)] = []
        for (id, f) in frames where f.bottom >= 0 && f.top <= vh {
            let centre: Double = (f.top + f.bottom) / 2
            vis.append((id: id, d: abs(centre - mid)))
        }
        vis.sort { a, b in a.d != b.d ? a.d < b.d : a.id < b.id }
        var out: [Int: Int] = [:]
        for (i, v) in vis.prefix(liveCount).enumerated() { out[v.id] = i }
        return out
    }
}

/* SWIPE BETWEEN TABS (the web's tab swipe): nothing is decided until the finger has moved 10 pt;
   mostly down is the page's; sideways, the page follows the finger (a quarter of it past the first
   and last tab). Let go past a third of the width (32 %), or flicked faster than 0.35 pt/ms the
   same way, and it goes to the next tab; otherwise it springs back. A tick as it crosses the line
   and another on the change. With Reduce Motion nothing moves: a 56 pt swipe changes the tab. */
public enum TabSwipe {
    public static let lockPt = 10.0, slope = 1.2, commitFrac = 0.32, flick = 0.35, reducedPt = 56.0
    public static let settle = CubicBezier(0.18, 0.8, 0.25, 1)

    /// nil while undecided; true when the drag is ours (sideways), false when it is the page's.
    public static func lock(dx: Double, dy: Double) -> Bool? {
        if abs(dx) < lockPt && abs(dy) < lockPt { return nil }
        return abs(dx) >= abs(dy) * slope
    }
    /// Where the page is drawn for a drag of dx from tab `at` of `count`.
    public static func offset(dx: Double, at: Int, count: Int) -> Double {
        let atEdge = (dx > 0 && at == 0) || (dx < 0 && at == count - 1)
        return atEdge ? dx * 0.25 : dx
    }
    /// Past the line (the tick), when there is a tab that way.
    public static func over(dx: Double, at: Int, count: Int, width: Double) -> Bool {
        let next = at + (dx < 0 ? 1 : -1)
        return next >= 0 && next < count && abs(dx) > width * commitFrac
    }
    /// The tab to go to on release (velocity in pt per ms), or nil to spring back.
    public static func target(dx: Double, velocity v: Double, at: Int, count: Int, width: Double, reduced: Bool) -> Int? {
        let next = at + (dx < 0 ? 1 : -1)
        guard next >= 0 && next < count else { return nil }
        if reduced { return abs(dx) >= reducedPt ? next : nil }
        let commit = abs(dx) > width * commitFrac || (abs(v) > flick && (v < 0) == (dx < 0))
        return commit ? next : nil
    }
    /// How long the page takes to finish: the distance left at the release speed, 170 to 340 ms.
    public static func settleMs(left: Double, velocity v: Double) -> Double {
        (max(170, min(340, left / max(abs(v), 1.1)))).rounded()
    }
}
