import SwiftUI
import AppCore

/* The Studio contour lines (stContourSVG): eleven levels of a field of gaussian hills, traced by
   marching squares on a 5-pt grid, 300 wide and 1500 tall, drawn at the screen's width in ink at
   13%. A different landscape per tab (the seed); amp swells the main hill with the Charge. */
enum Contours {
    static let n = 11, mn = 0.08, mx = 2.3, H = 1500
    nonisolated(unsafe) private static var cache: [String: Path] = [:]
    /// The caches are filled off the main thread too (prewarm), so they are read and written under this.
    private static let lock = NSLock()

    static func field(_ seed: Double, _ amp: Double) -> (Double, Double) -> Double {
        let W = 300.0, H = 700.0
        func rnd(_ a: Double, _ b: Double, _ k: Double) -> Double {
            var v = sin(seed * 12.9898 + k * 78.233) * 43758.5453
            v -= floor(v)
            return a + v * (b - a)
        }
        let P: [[Double]] = [[W, 0, 170, 260, 2.3 * amp], [W * rnd(0.15, 0.45, 1), H * rnd(0.5, 0.65, 2), 130, 80, 0.55],
                             [W * rnd(0.6, 0.9, 3), H * rnd(0.7, 0.85, 4), 110, 90, 0.45], [rnd(0, W * 0.5, 5), rnd(60, H * 0.3, 6), 90, 120, 0.35],
                             [W * rnd(0.55, 1, 7), rnd(820, 980, 8), 140, 200, 1.3], [W * rnd(0, 0.4, 9), rnd(1050, 1200, 10), 150, 170, 1.0],
                             [W * rnd(0.5, 1, 11), rnd(1250, 1400, 12), 120, 160, 0.8]]
        return { x, y in
            var v = 0.0
            for p in P { let dx = (x - p[0]) / p[2], dy = (y - p[1]) / p[3]; v += p[4] * exp(-(dx * dx + dy * dy)) }
            return v
        }
    }

    nonisolated(unsafe) private static var levelCache: [String: [Path]] = [:]

    /// All eleven levels as one path in the 300-wide space.
    static func path(seed: Int, amp: Double = 1) -> Path {
        let key = "\(seed)|\(amp)"
        lock.lock(); let hit = cache[key]; lock.unlock()
        if let hit { return hit }
        var path = Path()
        for l in levels(seed: seed, amp: amp) { path.addPath(l) }
        lock.lock(); cache[key] = path; lock.unlock()
        return path
    }

    /// One path per level, lowest first. The draw-in delays them by the web's --i (11 - level), so the
    /// highest level comes first and the lowest last.
    /// `height` is the grid's depth in the 300-wide space (the share card samples 700, stGrid(f, 700)).
    static func levels(seed: Int, amp: Double = 1, height: Int = H) -> [Path] {
        let key = "\(seed)|\(amp)|\(height)"
        lock.lock(); let hit = levelCache[key]; lock.unlock()
        if let hit { return hit }
        let f = field(Double(seed), amp)
        let s = 5.0, cols = Int((300 / s).rounded(.up)) + 1, rows = Int((Double(height) / s).rounded(.up)) + 1
        var v = [Float](repeating: 0, count: cols * rows)
        for j in 0..<rows { for i in 0..<cols { v[j * cols + i] = Float(f(Double(i) * s, Double(j) * s)) } }
        var out: [Path] = []
        for li in 1...n {
            var path = Path()
            let lv = mn + (mx - mn) * Double(li) / Double(n + 1)
            for j in 0..<(rows - 1) { for c in 0..<(cols - 1) {
                let x = Double(c) * s, y = Double(j) * s
                let a = Double(v[j * cols + c]), b = Double(v[j * cols + c + 1]), cc = Double(v[(j + 1) * cols + c + 1]), dd = Double(v[(j + 1) * cols + c])
                let idx = (a > lv ? 8 : 0) | (b > lv ? 4 : 0) | (cc > lv ? 2 : 0) | (dd > lv ? 1 : 0)
                if idx == 0 || idx == 15 { continue }
                func l(_ p: Double, _ q: Double) -> Double { (lv - p) / (q - p) }
                let T = CGPoint(x: x + s * l(a, b), y: y), R = CGPoint(x: x + s, y: y + s * l(b, cc))
                let B = CGPoint(x: x + s * l(dd, cc), y: y + s), L = CGPoint(x: x, y: y + s * l(a, dd))
                let m: [CGPoint]
                switch idx {
                case 1, 14: m = [L, B]
                case 2, 13: m = [B, R]
                case 3, 12: m = [L, R]
                case 4, 11: m = [T, R]
                case 5: m = [T, L, B, R]
                case 6, 9: m = [T, B]
                case 7, 8: m = [T, L]
                default: m = [T, R, L, B]
                }
                for k in stride(from: 0, to: m.count, by: 2) { path.move(to: m[k]); path.addLine(to: m[k + 1]) }
            } }
            out.append(path)
        }
        lock.lock(); levelCache[key] = out; lock.unlock()
        return out
    }

    /// Every tab's landscape (and Settings') at this swell, traced ahead (call it off the main
    /// thread): the swell moves with Charge after a save, and the first paint of each tab after
    /// that would otherwise trace eleven levels on the main thread as the tab opens.
    static func prewarm(amp: Double) {
        for t in Tab.allCases.map(\.rawValue) + ["settings"] { _ = levels(seed: ContourRules.seed(t), amp: amp) }
    }
}

/// The lines over the screen, as the old app's fixed #stContours layer: no taps, ink at 13%. Each
/// time it is painted (the first show, every tab) the levels draw in (stContourIn: from 82% size at
/// the top-right corner, 55 ms apart); on "on" it then breathes between 13% and 17% every 11 s.
/// "subtle" is 7% and still. Shots and Reduce Motion get the still lines.
struct ContourLayer: View {
    let theme: Theme
    var seed = 0
    var amp = 1.0
    var mode = "on"
    var ink: Color? = nil
    var opacity: Double? = nil
    var drawIn = ContourRules.drawIn
    var staggerMs = ContourRules.staggerMs
    /// Where the landscape sits: the scroll's parallax (y) and the tab swipe's drift (x).
    var shift: CGSize = .zero
    /// It draws in every time it shows (Session done), not only the first.
    var always = false
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.tabHidden) private var hidden
    /// The landscapes that have drawn in since the app opened: each does so once, the first time it is seen
    /// (owner, 1 January 2027), and from then on is simply there.
    private static var seen: Set<Int> = []
    @State private var start: Date? = nil
    /// Coming back to a landscape already seen, it fades up over the last one.
    @State private var up = 1.0
    @State private var breathe = false
    /// The slow drift (as the site's patterns): the drawn layer slides 26 pt across and 40 pt down and
    /// back over 80 s. Only the finished layer moves (an offset the render server animates), so the
    /// lines are not traced or redrawn for it.
    @State private var drift = false

    private var animated: Bool { !reduce && !MotionShots.still && mode == "on" }

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 300
            Group {
                if animated, let start {
                    TimelineView(.animation) { ctx in
                        lines(k: k, w: geo.size.width, ms: ctx.date.timeIntervalSince(start) * 1000)
                    }
                } else {
                    lines(k: k, w: geo.size.width, ms: .infinity)
                }
            }
            // Grown a touch so the edges never show as it slides.
            .scaleEffect(animated ? 1.07 : 1)
            .offset(x: animated ? (drift ? -13 : 13) : 0, y: animated ? (drift ? 20 : -20) : 0)
            .animation(animated && drift ? .easeInOut(duration: 40).repeatForever(autoreverses: true) : nil, value: drift)
        }
        .opacity(opacity ?? (animated && breathe ? 0.17 : ContourRules.opacity(mode)))
        .animation(animated && breathe ? .easeInOut(duration: 5.5).repeatForever(autoreverses: true).delay(1.8) : nil, value: breathe)
        .opacity(up)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
        .onAppear { paint(first: true) }
        .onChange(of: seed) { paint(first: false) }
        // A page built out of sight draws its lines when it is first shown, and the first one as the curtain opens.
        .onChange(of: hidden) { if !hidden, !Self.seen.contains(seed) { paint(first: true) } }
        .onChange(of: app.launchToken) { if !hidden { Self.seen.remove(seed); paint(first: true) } }
    }

    private func paint(first: Bool) {
        guard animated else { start = nil; return }
        if !first { Haptics.play(.tick) }
        if opacity == nil, !breathe { breathe = true }
        if !drift { drift = true }
        guard !hidden else { return }
        guard always || Self.seen.insert(seed).inserted else {
            start = nil
            guard !first else { return }
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { up = 0 }
            Task { @MainActor in withAnimation(.easeOut(duration: 0.3)) { up = 1 } }
            return
        }
        let now = Date()
        start = now
        // Once every level is in, the still lines again (no frame clock left running).
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(drawIn.ms + staggerMs * Double(Contours.n)) + 50))
            if start == now { start = nil }
        }
    }

    private func lines(k: CGFloat, w: CGFloat, ms: Double) -> some View {
        let ls = Contours.levels(seed: seed, amp: amp), color = ink ?? theme.ink
        let shift = shift
        return Canvas { base, _ in
            var gc = base
            if shift != .zero { gc.translateBy(x: shift.width, y: shift.height) }
            for (idx, l) in ls.enumerated() {
                let p = ms.isInfinite ? 1 : drawIn.progress(atMs: ms - Double(Contours.n - 1 - idx) * staggerMs)
                if p <= 0 { continue }
                var g = gc
                let sc = 0.82 + 0.18 * p
                g.opacity = p
                g.translateBy(x: w, y: 0); g.scaleBy(x: sc, y: sc); g.translateBy(x: -w, y: 0)
                g.stroke(l.applying(CGAffineTransform(scaleX: k, y: k)), with: .color(color), lineWidth: 1 / sc)
            }
        }
    }
}
