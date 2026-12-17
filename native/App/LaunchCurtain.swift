import SwiftUI
import AppCore

/* THE LAUNCH CURTAIN and the launch-in (LaunchMotion has the times). It starts where the launch
   image leaves off, the same ground and rings: the logo and "pacemade" settle, push in, then split
   and leave left and right; as they go, AppModel.launchToken ticks and the band comes down, the
   contour lines draw in and the first screen's rows and the tab bar rise. A touch skips it. Not
   with Reduce Motion, nor in screenshots. */
struct LaunchCurtain: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date()
    @State private var tapped: Date? = nil
    @State private var gone = false

    var body: some View {
        if !gone && !reduce && !MotionShots.still {
            TimelineView(.animation) { ctx in
                let ms = ctx.date.timeIntervalSince(start) * 1000
                let fade = tapped.map { max(0, 1 - ctx.date.timeIntervalSince($0) * 1000 / LaunchMotion.tapFadeMs) } ?? 1
                Canvas { gc, size in draw(&gc, size, ms) }
                    .opacity(fade)
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in skip() })
            .accessibilityHidden(true)
            .task {
                start = Date()
                try? await Task.sleep(for: .milliseconds(Int(LaunchMotion.splitAt)))
                if tapped == nil { app.launchToken += 1 }
                try? await Task.sleep(for: .milliseconds(Int(LaunchMotion.endMs - LaunchMotion.splitAt)))
                gone = true
            }
        }
    }

    private func skip() {
        guard tapped == nil else { return }
        tapped = Date()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(LaunchMotion.tapFadeMs) + 10))
            gone = true
        }
    }

    private func draw(_ gc: inout GraphicsContext, _ size: CGSize, _ ms: Double) {
        let W = size.width, H = size.height
        let dark = app.theme.mode == .black
        let paper = dark ? Color(hex: 0x0B0B0B) : Color(hex: 0xE9E7E2), ink = dark ? Color(hex: 0xEFEDE8) : Color(hex: 0x111111)

        // The ground: paper and the launch image's rings, centred top right of a 2732 square.
        var g = gc
        g.opacity = LaunchMotion.ground(atMs: ms)
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paper))
        let sc0 = max(W, H) / 2732, ox0 = (W - 2732 * sc0) / 2, oy0 = (H - 2732 * sc0) / 2
        var rings = Path()
        for k in 1...16 {
            let rx = 224 * CGFloat(k) * sc0, ry = 187 * CGFloat(k) * sc0
            rings.addEllipse(in: CGRect(x: ox0 + 2397 * sc0 - rx, y: oy0 + 418 * sc0 - ry, width: rx * 2, height: ry * 2))
        }
        g.stroke(rings, with: .color(ink.opacity(dark ? 0.07 : 0.05)), lineWidth: max(0.8, 2 * sc0))

        // The lockup, 24 % of the height wide, centred; pushed in to 118 %.
        let lw = H * LaunchMotion.lockupShare
        let w = lw * (1 + (LaunchMotion.pushScale - 1) * LaunchMotion.push.progress(atMs: ms))
        let s = w / LaunchMotion.lockupW
        var l = gc
        l.translateBy(x: W / 2 - w / 2, y: H / 2 - w * LaunchMotion.lockupH / LaunchMotion.lockupW / 2)
        l.scaleBy(x: s, y: s)
        let farUnits = LaunchMotion.far(screenW: W, lockup: lw) * LaunchMotion.lockupW / (lw * LaunchMotion.pushScale)

        let settle = LaunchMotion.settle.progress(atMs: ms), split = LaunchMotion.split.progress(atMs: ms)
        for (piece, dir) in [(CurtainArt.slabA, 1.0), (CurtainArt.slabB, -1.0)] {
            var p = l
            let b = piece.boundingRect, sc = 0.96 + 0.04 * settle
            p.opacity = settle
            p.translateBy(x: dir * farUnits * split, y: 0)
            p.translateBy(x: b.midX, y: b.midY); p.scaleBy(x: sc, y: sc); p.translateBy(x: -b.midX, y: -b.midY)
            p.fill(piece, with: .color(ink))
        }
        let lin = LaunchMotion.letters.progress(atMs: ms), lout = LaunchMotion.splitLetters.progress(atMs: ms)
        for (i, piece) in CurtainArt.letters.enumerated() {
            var p = l
            p.opacity = lin
            let x = (Double(i) - 3.5) * 14 * (1 - lin) + (i < 4 ? -1 : 1) * farUnits * lout
            p.translateBy(x: x, y: 0)
            p.fill(piece, with: .color(ink))
        }
    }
}

// MARK: the launch-in

private struct LaunchValue { var opacity = 1.0; var scale = 1.0; var y = 0.0 }

/// What the launch-in does to a piece of the first screen once the curtain splits.
struct LaunchIn: ViewModifier {
    enum Kind { case row(Int), nav, wash, lines }
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let kind: Kind
    @State private var trigger = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: LaunchValue(), trigger: trigger) { c, v in
                c.opacity(v.opacity).scaleEffect(v.scale).offset(y: v.y)
            } keyframes: { _ in
                let (t, from, op, sc, d): (MotionTiming, Double, Double, Double, Double) = switch kind {
                case .row(let i): (LaunchMotion.rowUp, LaunchMotion.rowFrom, LaunchMotion.rowFromOpacity, 1, LaunchMotion.rowDelayMs(i) / 1000)
                case .nav: (LaunchMotion.navUp, LaunchMotion.rowFrom, LaunchMotion.rowFromOpacity, 1, LaunchMotion.navUp.delayMs / 1000)
                case .wash: (LaunchMotion.wash, LaunchMotion.washFrom, 0, 1, 0)
                case .lines: (LaunchMotion.lines, 0, 0, LaunchMotion.linesFrom, 0)
                }
                let dur = t.ms / 1000
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(op); LinearKeyframe(op, duration: d); LinearKeyframe(1, duration: dur, timingCurve: t.curve.unitCurve)
                }
                KeyframeTrack(\.y) {
                    MoveKeyframe(from); LinearKeyframe(from, duration: d); LinearKeyframe(0, duration: dur, timingCurve: t.curve.unitCurve)
                }
                KeyframeTrack(\.scale) {
                    MoveKeyframe(sc); LinearKeyframe(sc, duration: d); LinearKeyframe(1, duration: dur, timingCurve: t.curve.unitCurve)
                }
            }
            .onChange(of: app.launchToken) { if !reduce { trigger += 1 } }
    }
}

extension View {
    func launchIn(_ kind: LaunchIn.Kind) -> some View { modifier(LaunchIn(kind: kind)) }
}
