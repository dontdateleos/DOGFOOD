import SwiftUI

/* The Studio pieces the screens share: the mark, the settings button, the session-type icons,
   the black pill button, a hairline rule. Drawn from the current app's own SVGs. */

/// The Pacemade mark (two stacked waves), viewBox 799 × 482.
struct LogoMark: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 799, sy = r.height / 482
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        for (dx, dy) in [(CGFloat(0), CGFloat(0)), (-145, 260)] {
            func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { p(x + dx, y + dy) }
            path.move(to: q(161, 222))
            path.addQuadCurve(to: q(152.9, 208.1), control: q(145, 222))
            path.addLine(to: q(242.5, 48.8))
            path.addQuadCurve(to: q(326, 0), control: q(270, 0))
            path.addLine(to: q(783, 0))
            path.addQuadCurve(to: q(791.1, 13.9), control: q(799, 0))
            path.addLine(to: q(682.8, 206.3))
            path.addQuadCurve(to: q(660.3, 210.3), control: q(674, 222))
            path.addLine(to: q(583.3, 144.5))
            path.addQuadCurve(to: q(572.7, 144.5), control: q(578, 140))
            path.addLine(to: q(498.7, 207.7))
            path.addQuadCurve(to: q(465.3, 207.7), control: q(482, 222))
            path.addLine(to: q(391.3, 144.5))
            path.addQuadCurve(to: q(380.7, 144.5), control: q(386, 140))
            path.addLine(to: q(306.7, 207.7))
            path.addQuadCurve(to: q(268, 222), control: q(290, 222))
            path.closeSubpath()
        }
        return path
    }
}

/// The settings button's sliders, viewBox 24 × 24.
struct SlidersIcon: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: r.minX + x * s, y: r.minY + y * s, width: w * s, height: h * s) }
        var p = Path()
        for y in [5, 10.8, 16.6] as [CGFloat] { p.addRoundedRect(in: rr(2, y, 20, 2.4), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s)) }
        for (x, y) in [(8, 6.2), (16, 12), (9, 17.8)] as [(CGFloat, CGFloat)] { p.addEllipse(in: rr(x - 3.2, y - 3.2, 6.4, 6.4)) }
        return p
    }
}

/// The session-type icons on the Strength / Run / Mobility pills, viewBox 24 × 24.
struct TypeIcon: View {
    let type: String
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 24
            func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rad: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x * s, y: y * s, width: w * s, height: h * s), cornerRadius: rad * s)
            }
            let shade = GraphicsContext.Shading.foreground
            switch type {
            case "strength":
                for p in [rr(6, 10.4, 12, 3.2, 1.6), rr(6.6, 4.6, 3.6, 14.8, 1.8), rr(13.8, 4.6, 3.6, 14.8, 1.8), rr(1.8, 8, 3, 8, 1.5), rr(19.2, 8, 3, 8, 1.5)] {
                    ctx.fill(p, with: shade)
                }
            case "kettlebell":
                // The Studio look's workout glyph (DF_GLYPHS.strength under .studio): a bell and its handle.
                func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
                var h = Path()
                h.move(to: pt(4.8, 12.8)); h.addLine(to: pt(4.8, 7.2))
                h.addArc(center: pt(7.8, 7.2), radius: 3 * s, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
                h.addLine(to: pt(16.2, 4.2))
                h.addArc(center: pt(16.2, 7.2), radius: 3 * s, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
                h.addLine(to: pt(19.2, 12.8)); h.addLine(to: pt(16.7, 12.8)); h.addLine(to: pt(16.7, 7.4))
                h.addArc(center: pt(16, 7.4), radius: 0.7 * s, startAngle: .degrees(0), endAngle: .degrees(-90), clockwise: true)
                h.addLine(to: pt(8, 6.7))
                h.addArc(center: pt(8, 7.4), radius: 0.7 * s, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
                h.addLine(to: pt(7.3, 12.8)); h.closeSubpath()
                ctx.fill(h, with: shade)
                ctx.fill(Path(ellipseIn: CGRect(x: 4.8 * s, y: 8.2 * s, width: 14.4 * s, height: 14.4 * s)), with: shade)
            case "run":
                var p = Path()
                for x0 in [5, 12.5] as [CGFloat] {
                    p.move(to: CGPoint(x: x0 * s, y: 5 * s)); p.addLine(to: CGPoint(x: (x0 + 7) * s, y: 12 * s)); p.addLine(to: CGPoint(x: x0 * s, y: 19 * s))
                }
                ctx.stroke(p, with: shade, style: StrokeStyle(lineWidth: 3.4 * s, lineCap: .round, lineJoin: .round))
            default:
                var p = Path()
                p.move(to: CGPoint(x: 4.5 * s, y: 19.5 * s))
                p.addArc(center: CGPoint(x: 19.5 * s, y: 19.5 * s), radius: 15 * s, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
                ctx.stroke(p, with: shade, style: StrokeStyle(lineWidth: 3.6 * s, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: 1.7 * s, y: 16.7 * s, width: 5.6 * s, height: 5.6 * s)), with: shade)
            }
        }
    }
}

/// A tick, viewBox 24 × 24 ("M5 12l5 5 9-10").
struct TickMark: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 5 * s, y: r.minY + 12 * s))
        p.addLine(to: CGPoint(x: r.minX + 10 * s, y: r.minY + 17 * s))
        p.addLine(to: CGPoint(x: r.minX + 19 * s, y: r.minY + 7 * s))
        return p
    }
}

/// The back chevron, viewBox 24 × 24 ("m15 5-7 7 7 7").
struct BackChevron: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 15 * s, y: r.minY + 5 * s))
        p.addLine(to: CGPoint(x: r.minX + 8 * s, y: r.minY + 12 * s))
        p.addLine(to: CGPoint(x: r.minX + 15 * s, y: r.minY + 19 * s))
        return p
    }
}

/// A full-width hairline in the theme's line colour.
struct Rule: View {
    let theme: Theme
    var body: some View { Rectangle().fill(theme.line).frame(height: 1) }
}

/// The black pill: ink with paper words (paper with ink words in Black), capitals, letter-spaced.
struct PillButton: View {
    let title: String
    let theme: Theme
    var height: CGFloat = 42
    var padding: CGFloat = 22
    var size: CGFloat = 11
    var tracking: CGFloat = 0.99
    var fullWidth = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .studio(size, 500, tracking: tracking)
                .foregroundStyle(theme.paper)
                .padding(.horizontal, padding)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .background(Capsule().fill(theme.ink))
        }
        .buttonStyle(.studioPill)
    }
}
