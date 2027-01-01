import SwiftUI
import AppCore

/* THE STUDIO'S CREST, at the foot of Settings, and Uptempo's own head where the app waits (StudioArt has the
   drawings). The Thinkswim opening that played before the app's own is gone (owner, 1 January 2027). */
extension StudioArt.Head {
    /// The head in its 512 box: the outline in its ink, then the eyes (a wide eye is a bar, the rest dots).
    func draw(_ c: inout GraphicsContext, eye: Color, eyeScale: Double = 1, overprint: Bool) {
        var h = c
        if overprint { h.blendMode = .multiply }
        h.fill(outline, with: .color(Color(hex: colour)))
        for r in eyes {
            let wide = r.width > 1.6 * r.height
            let box = wide ? r : CGRect(x: r.midX - max(r.width, r.height) / 2, y: r.midY - max(r.width, r.height) / 2,
                                        width: max(r.width, r.height), height: max(r.width, r.height))
            let hgt = box.height * eyeScale
            let shut = CGRect(x: box.minX, y: box.midY - hgt / 2, width: box.width, height: hgt)
            c.fill(wide ? Path(roundedRect: shut, cornerRadius: hgt / 2) : Path(ellipseIn: shut), with: .color(eye))
        }
    }
}

/// The studio's crest: the three heads behind a shield that carries the year, in a 400 x 520 box.
/// On a white page the shield is the studio's ink and the heads overprint; on a black one the shield
/// takes the page's ink (cream) so it stands out.
struct StudioCrest: View {
    let theme: Theme
    private static let places: [CGPoint] = [CGPoint(x: -10, y: 78), CGPoint(x: 98, y: -6), CGPoint(x: 206, y: 62)]

    var body: some View {
        Canvas { gc, size in
            let k = size.width / 400
            var g = gc
            g.scaleBy(x: k, y: k)
            let dark = theme.mode == .black
            for (i, head) in StudioArt.heads.enumerated() where i < Self.places.count {
                var c = g
                c.translateBy(x: Self.places[i].x, y: Self.places[i].y)
                c.scaleBy(x: 0.44, y: 0.44)
                head.draw(&c, eye: theme.paper, overprint: !dark)
            }
            g.fill(StudioArt.shield, with: .color(dark ? theme.ink : Color(hex: StudioArt.ink)))
            var a = g
            a.translateBy(x: 200, y: 330)
            a.scaleBy(x: 0.46, y: 0.46)
            a.fill(StudioArt.crestEst, with: .color(theme.paper))
            var b = g
            b.translateBy(x: 200, y: 394)
            b.scaleBy(x: 0.64, y: 0.64)
            b.fill(StudioArt.crestYear, with: .color(theme.paper))
        }
        .aspectRatio(400.0 / 520.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The foot of Settings: the crest, who made the app, and the version.
struct StudioFoot: View {
    let theme: Theme
    let version: String

    var body: some View {
        VStack(spacing: 0) {
            StudioCrest(theme: theme).frame(width: 46)
            Text("Made by Thinkswim").studio(13, 600, tracking: -0.2).foregroundStyle(theme.ink).padding(.top, 12)
            Text("Brisbane \u{00B7} Est. 2026").studio(12, 500).foregroundStyle(theme.ink).opacity(0.55).padding(.top, 3)
            Text("Version " + version).studio(10, 500, tracking: 1.0).foregroundStyle(theme.ink).opacity(0.45).padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Uptempo's own head (the blue one of the studio's three), blinking now and then: where the app is
/// waiting or has nothing to show yet. Still with Reduce Motion and in screenshot runs.
struct BlinkHead: View {
    let theme: Theme
    var size: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// One blink (160 ms) every 2.6 s.
    static func eyeScale(at seconds: Double) -> Double {
        let t = seconds.truncatingRemainder(dividingBy: 2.6)
        let p = min(1, max(0, (t - 2.2) / 0.16))
        return 1 - 0.92 * sin(.pi * p)
    }

    var body: some View {
        Group {
            if reduce || MotionShots.still {
                Canvas { gc, s in Self.draw(&gc, s, theme, 1) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                    let e = Self.eyeScale(at: ctx.date.timeIntervalSinceReferenceDate)
                    Canvas { gc, s in Self.draw(&gc, s, theme, e) }
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func draw(_ gc: inout GraphicsContext, _ size: CGSize, _ theme: Theme, _ eye: Double) {
        guard let head = StudioArt.heads.last else { return }
        var c = gc
        c.scaleBy(x: size.width / 512, y: size.height / 512)
        head.draw(&c, eye: theme.paper, eyeScale: eye, overprint: false)
    }
}
