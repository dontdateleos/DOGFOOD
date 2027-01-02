import SwiftUI
import AppCore

/* The small drawings on Train's first screen (owner, 2 January 2027): the striped symbol beside each number, the soft
   orange dots on the body, and the printed orange square beside a session. Orange is the body and the training;
   the lime is the button. */

enum FrontInk {
    /// `white`: the page is Studio White's, its dark foot too.
    static func orange(_ white: Bool) -> UIColor { white ? UIColor(red: 1, green: 98 / 255, blue: 20 / 255, alpha: 1) : UIColor(red: 1, green: 130 / 255, blue: 40 / 255, alpha: 1) }
}
extension Theme {
    /// Studio White's page, on its dark foot as well.
    var isWhite: Bool { mode == .white || deep }
}

/// The dot on the body: a soft orange light, the same on every part. It says where, never how well.
struct BodyDot: View {
    let white: Bool
    static let size: CGFloat = 26
    var body: some View {
        Image(uiImage: Self.picture(white)).resizable().frame(width: Self.size, height: Self.size)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    static func picture(_ white: Bool) -> UIImage { white ? onWhite : onBlack }
    private static let onWhite = draw(FrontInk.orange(true)), onBlack = draw(FrontInk.orange(false))

    /// The colour over a wide soft edge, paler at its heart.
    private static func draw(_ c: UIColor) -> UIImage {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: nil)
        let steps = 32, half = size / 2
        var parts: [CGFloat] = [], at: [CGFloat] = []
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps), d = t * half
            let wide: CGFloat = 0.92 * exp(-pow(d / 5.25, 2.2)), heart: CGFloat = 0.55 * exp(-pow(d / 2.5, 2))
            let all: CGFloat = 1 - (1 - wide) * (1 - heart)
            for v in [r, g, b] {
                let pale: CGFloat = v * 0.4 + 0.6, mixed: CGFloat = v * wide * (1 - heart) + pale * heart
                parts.append(all > 0.0001 ? mixed / all : v)
            }
            parts.append(i == steps ? 0 : all); at.append(t)
        }
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { x in
            guard let s = CGColorSpace(name: CGColorSpace.sRGB), let grad = CGGradient(colorSpace: s, colorComponents: parts, locations: at, count: at.count) else { return }
            let m = CGPoint(x: half, y: half)
            x.cgContext.drawRadialGradient(grad, startCenter: m, startRadius: 0, endCenter: m, endRadius: half, options: [])
        }
    }
}

/// The symbol beside a number: sleep a sun going down, Charge one that fills to the real number, the heart; each cut by lines.
struct MetricMark: View {
    let part: FrontPage.Part
    /// Charge's reading, 0 to 100.
    var level: Double = 0
    let theme: Theme
    static func has(_ p: FrontPage.Part) -> Bool { [.sleep, .charge, .heart].contains(p) }
    var body: some View {
        MarkShape(part: part, level: level)
            .fill(part == .charge ? Color(uiColor: FrontInk.orange(theme.isWhite)) : theme.ink)
            .frame(width: 18, height: 18)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct MarkShape: Shape {
    let part: FrontPage.Part
    let level: Double
    /// Drawn on a square of 24, from its middle; lines as (how far down, half how thick).
    func path(in rect: CGRect) -> Path {
        let disc = Path(ellipseIn: CGRect(x: -10.8, y: -10.8, width: 21.6, height: 21.6))
        var whole = disc, lines: [(Double, Double)] = []
        switch part {
        case .heart: whole = Self.heart; lines = [(-2.9, 0.55), (0.7, 0.8), (4.5, 1.05)]
        case .charge:
            let full: Double = min(1, max(0, level / 100)), top: Double = 10.8 - 21.6 * full
            for i in 0..<7 {
                let n = Double(i), y: Double = top - 0.5 - 3.5 * n, thick: Double = min(0.5 + 0.17 * n, 1.1)
                if y > -9.6 { lines.append((y, thick)) }
            }
        default: lines = [(0.2, 0.55), (3.9, 0.8), (7.6, 1.05)]
        }
        var cuts = Path()
        for (y, h) in lines { cuts.addRect(CGRect(x: -13, y: y - h, width: 26, height: h * 2)) }
        let k = min(rect.width, rect.height) / 24
        return (lines.isEmpty ? whole : whole.subtracting(cuts)).applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: k, y: k))
    }
    private static let heart: Path = {
        var p = Path()
        p.addLines((0..<96).map { (i: Int) -> CGPoint in
            let t: Double = Double(i) / 96 * 2 * Double.pi, across: Double = 16 * pow(sin(t), 3)
            let high: Double = 13 * cos(t) - 5 * cos(2 * t), low: Double = 2 * cos(3 * t) + cos(4 * t), up: Double = high - low
            return CGPoint(x: across * 0.66, y: -up * 0.66 - 0.5)
        })
        p.closeSubpath()
        return p
    }()
}

/// A session's printed square: the figure is a hole in it, so the page shows through. The man's or the woman's, as the large one.
struct SessionStamp: View {
    @Environment(AppModel.self) private var app
    enum Size: Int { case large = 48, small = 28 }
    let stamp: Stamp
    let size: Size
    let theme: Theme
    var body: some View {
        let side = CGFloat(size.rawValue)
        if let i = UIImage(named: "stamp-\(stamp.rawValue)-\(FrontPage.body(app.records) ?? "male")-\(size.rawValue)") {
            Image(uiImage: i).renderingMode(.template).resizable().frame(width: side, height: side)
                .foregroundStyle(Color(uiColor: FrontInk.orange(theme.isWhite)))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
