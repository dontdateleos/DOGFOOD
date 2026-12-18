import SwiftUI
import AppCore

/* THE LAUNCH CURTAIN and the launch-in (LaunchMotion has the times). It starts where the launch
   image leaves off, the same picture: Uptempo's mark over UPTEMPO on ink. They settle, push in,
   then split and leave left and right; as they go, AppModel.launchToken ticks and the band comes down, the
   contour lines draw in and the first screen's rows and the tab bar rise. A touch skips it. Not
   with Reduce Motion, nor in screenshots. */
struct LaunchCurtain: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date()
    @State private var tapped: Date? = nil
    @State private var gone = false

    var body: some View {
        if MotionShots.launchStill {
            // For the screenshot: settled (the letters are in by 840 ms), not yet pushed (940 ms).
            Canvas { gc, size in draw(&gc, size, 900) }.ignoresSafeArea().accessibilityHidden(true)
        } else if !gone && !reduce && !MotionShots.still {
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
        // Ink in both themes, as the launch image is.
        var g = gc
        g.opacity = LaunchMotion.ground(atMs: ms)
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: UptempoMark.ink)))

        // The lockup, 1000 of its units to 56 % of the width, centred, lifted 2 % of the height; pushed in to 118 %.
        let LW = LaunchMotion.lockupW, LH = LaunchMotion.lockupH
        let lw = LaunchMotion.lockupWidth(screenW: W)
        let w = lw * (1 + (LaunchMotion.pushScale - 1) * LaunchMotion.push.progress(atMs: ms))
        let s = w / LW
        var l = gc
        l.translateBy(x: W / 2 - w / 2, y: H / 2 - H * LaunchMotion.lift - w * LH / LW / 2)
        l.scaleBy(x: s, y: s)
        let farUnits = LaunchMotion.far(screenW: W, lockup: lw) * LW / (lw * LaunchMotion.pushScale)

        let settle = LaunchMotion.settle.progress(atMs: ms), split = LaunchMotion.split.progress(atMs: ms)
        let mb = LaunchMotion.markBox, v = UptempoMarkShape.viewBox, k = mb.w / v.width
        for i in UptempoMarkShape.leaves.indices {
            var p = l
            p.opacity = settle
            p.translateBy(x: LaunchMotion.leafSide(i) * farUnits * split, y: 0)
            p.translateBy(x: mb.x, y: mb.y); p.scaleBy(x: k, y: k); p.translateBy(x: -v.minX, y: -v.minY)
            let leaf = UptempoMarkShape.leaf(i), b = leaf.boundingRect, sc = 0.96 + 0.04 * settle
            p.translateBy(x: b.midX, y: b.midY); p.scaleBy(x: sc, y: sc); p.translateBy(x: -b.midX, y: -b.midY)
            p.fill(leaf, with: .color(Color(hex: UptempoMark.volt)))
        }
        let lin = LaunchMotion.letters.progress(atMs: ms), lout = LaunchMotion.splitLetters.progress(atMs: ms)
        for (i, piece) in CurtainArt.letters.enumerated() {
            var p = l
            p.opacity = lin
            p.translateBy(x: (Double(i) - 3) * 14 * (1 - lin) + LaunchMotion.letterSide(i) * farUnits * lout, y: 0)
            p.fill(piece, with: .color(Color(hex: UptempoMark.cream)))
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
