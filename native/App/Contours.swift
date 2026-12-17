import SwiftUI

/* The Studio contour lines (stContourSVG): eleven levels of a field of gaussian hills, traced by
   marching squares on a 5-pt grid, 300 wide and 1500 tall, drawn at the screen's width in ink at
   13%. A different landscape per tab (the seed); amp swells the main hill with the Charge. */
enum Contours {
    static let n = 11, mn = 0.08, mx = 2.3, H = 1500
    nonisolated(unsafe) private static var cache: [String: Path] = [:]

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

    /// All eleven levels as one path in the 300-wide space.
    static func path(seed: Int, amp: Double = 1) -> Path {
        let key = "\(seed)|\(amp)"
        if let p = cache[key] { return p }
        let f = field(Double(seed), amp)
        let s = 5.0, cols = Int((300 / s).rounded(.up)) + 1, rows = Int((Double(H) / s).rounded(.up)) + 1
        var v = [Float](repeating: 0, count: cols * rows)
        for j in 0..<rows { for i in 0..<cols { v[j * cols + i] = Float(f(Double(i) * s, Double(j) * s)) } }
        var path = Path()
        for li in 1...n {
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
        }
        cache[key] = path
        return path
    }
}

/// The lines over the screen, as the old app's fixed #stContours layer: no taps, ink at 13%.
struct ContourLayer: View {
    let theme: Theme
    var seed = 0
    var amp = 1.0
    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 300
            Contours.path(seed: seed, amp: amp)
                .applying(CGAffineTransform(scaleX: k, y: k))
                .stroke(theme.ink, lineWidth: 1)
                .opacity(0.13)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
