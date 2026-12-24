import SwiftUI
import UIKit
import AppCore

/* THE LAUNCH CURTAIN, "uptempo" (LaunchMotion has the times, CurtainClock the clock). It starts on
   the launch image's picture, UPTEMPO cream on ink with no mark yet (so the first frame is the
   launch image exactly). The mark is the icon's four tiles: they arrive one a beat, each sliding in one
   place round, each sooner than the last, with a light tick each (Settings › Haptics); once whole the lockup
   shoots off up and to the right and the ink opens behind it along a 15° lean, a volt edge
   leading; as it opens, AppModel.launchToken ticks and the band, the contour lines, the first
   screen's rows and the tab bar rise in. If the app is slow to draw, the tiles wait
   until it is ready. A touch skips it. Reduce Motion: the picture cross-fades to the app. Only at
   a cold start (the curtain lives once, in RootView, inside LaunchSequence). While `hold` is set
   (the studio intro is playing over it, StudioSplash.swift) it stands on its first frame, the
   launch image's picture, and its clock starts when it is let go. */
struct LaunchCurtain: View {
    /// Held on the first frame (the studio intro is over it).
    var hold = false
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var clock = ClockBox()
    @State private var start = Date()
    @State private var tapped: Date? = nil
    @State private var gone = false
    @State private var played = 0
    @State private var tick = UIImpactFeedbackGenerator(style: .light)

    init(hold: Bool = false) { self.hold = hold }

    var body: some View {
        if hold {
            // Under the studio intro: the launch image's picture, still. Touches go to the intro.
            Canvas { gc, size in Self.draw(&gc, size, CurtainClock(fixedAt: 0)) }.ignoresSafeArea().accessibilityHidden(true)
                .allowsHitTesting(false).statusBarHidden(true)
        } else if MotionShots.launchStill {
            // For the screenshots: one frame, held (-PMCurtainMs, 0 by default: the launch image).
            let c = CurtainClock(fixedAt: MotionShots.curtainMs)
            // No clock over the ink, as at a real launch (dark text would vanish on it in White).
            Canvas { gc, size in Self.draw(&gc, size, c) }.ignoresSafeArea().accessibilityHidden(true)
                .statusBarHidden(MotionShots.curtainMs < 1)
        } else if !gone && !MotionShots.still {
            Group {
                if reduce { reduced } else { full }
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in skip() })
            // Takes touches only while the lockup is on its beats: from the exit (when the ink
            // starts to open), after a skip, and all through the Reduce Motion fade, every touch
            // goes to the app; once it is done the curtain leaves the view tree altogether.
            .allowsHitTesting(!reduce && tapped == nil && played < LaunchMotion.exitStage)
            // No clock or battery over the ink (dark text there): back as the wipe shows the app.
            .statusBarHidden(tapped == nil && played < LaunchMotion.inStage)
            .accessibilityHidden(true)
            .task {
                start = Date()
                tick.prepare()
                // Whatever happens (a stall the frames never show), gone in the end.
                try? await Task.sleep(for: .milliseconds(Int(LaunchMotion.safetyMs)))
                gone = true
            }
        }
    }

    private var full: some View {
        TimelineView(.animation) { ctx in
            let c = clock.tick(ctx.date)
            let fade = tapped.map { max(0, 1 - ctx.date.timeIntervalSince($0) * 1000 / LaunchMotion.tapFadeMs) } ?? 1
            Canvas { gc, size in Self.draw(&gc, size, c) }
                .opacity(fade)
                .onChange(of: c.stage, initial: true) { _, s in advance(to: s) }
        }
    }

    private var reduced: some View {
        TimelineView(.animation) { ctx in
            let ms = ctx.date.timeIntervalSince(start) * 1000
            let fade = tapped.map { max(0, 1 - ctx.date.timeIntervalSince($0) * 1000 / LaunchMotion.tapFadeMs) } ?? 1
            Canvas { gc, size in Self.draw(&gc, size, CurtainClock(fixedAt: 0)) }
                .opacity(min(fade, 1 - LaunchMotion.reducedFade.progress(atMs: ms)))
                .onChange(of: ms >= LaunchMotion.reducedFade.delayMs + LaunchMotion.reducedFade.ms) { _, end in if end { gone = true; app.launched = true } }
        }
    }

    /// What each stage brings: a tick on each line's beat and on the exit, the launch-in as the ink opens.
    private func advance(to stage: Int) {
        guard tapped == nil else { return }
        if stage > played, stage >= 1, stage <= LaunchMotion.exitStage, Haptics.enabled {
            tick.impactOccurred(intensity: LaunchMotion.beatIntensity[stage - 1])
            tick.prepare()
        }
        if stage >= LaunchMotion.inStage, played < LaunchMotion.inStage { app.launchToken += 1 }
        if stage >= LaunchMotion.inStage { app.launched = true }
        if stage >= LaunchMotion.doneStage { gone = true }
        played = max(played, stage)
    }

    private func skip() {
        guard tapped == nil else { return }
        tapped = Date()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(LaunchMotion.tapFadeMs) + 10))
            gone = true; app.launched = true
        }
    }

    /// The letters' middles across the lockup, for who leaves first.
    private static let letterX: [Double] = CurtainArt.letters.map { Double($0.boundingRect.midX) }
    /// The icon's tiles, s wide, from the top left round: quarter-round, square, quarter-round, square.
    private static func tile(_ i: Int, _ s: Double) -> Path {
        if i == 1 || i == 3 { return Path(CGRect(x: 0, y: 0, width: s, height: s)) }
        var q = Path()
        if i == 0 {
            q.move(to: .zero)
            q.addLine(to: CGPoint(x: s, y: 0))
            q.addArc(center: .zero, radius: s, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        } else {
            q.move(to: CGPoint(x: s, y: s))
            q.addLine(to: CGPoint(x: 0, y: s))
            q.addArc(center: CGPoint(x: s, y: s), radius: s, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        q.closeSubpath()
        return q
    }

    private static func draw(_ gc: inout GraphicsContext, _ size: CGSize, _ c: CurtainClock) {
        let W = Double(size.width), H = Double(size.height)
        let volt = Color(hex: UptempoMark.volt), ink = Color(hex: UptempoMark.ink), cream = Color(hex: UptempoMark.cream)
        let t = c.sinceExit

        // The ink (in both themes, as the launch image), opening along the lean behind a volt edge.
        if t < 0 {
            gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ink))
        } else {
            let edge = LaunchMotion.wipeEdge(atMs: t, screenW: W, screenH: H)
            gc.fill(halfPlane(edge - LaunchMotion.wipeBand, W, H), with: .color(volt))
            gc.fill(halfPlane(edge, W, H), with: .color(ink))
        }

        // The lockup: 1000 of its units to 56 % of the width, centred, lifted 2 % of the height.
        let LW = LaunchMotion.lockupW, LH = LaunchMotion.lockupH
        let w = LaunchMotion.lockupWidth(screenW: W), s = w / LW
        var l = gc
        l.translateBy(x: W / 2 - w / 2, y: H / 2 - H * LaunchMotion.lift - w * LH / LW / 2)
        l.scaleBy(x: s, y: s)
        let dir = LaunchMotion.exitDirection, far = LaunchMotion.exitWidths * W / s

        // The mark: the icon's four tiles in a square in markBox (the owner's pick, 2026-12-24; the contour
        // lines before). Each tile arrives on its beat, sliding in one place round, and leaves with the name.
        let mb = LaunchMotion.markBox
        let side = mb.h, ts = side * 318 / 660, tu = side * 342 / 660
        let ox = mb.x + (mb.w - side) / 2, oy = mb.y
        let place: [(Double, Double)] = [(0, 0), (1, 0), (1, 1), (0, 1)]
        let from: [(Double, Double)] = [(0, 1), (-1, 0), (0, -1), (1, 0)]
        for i in 0..<min(LaunchMotion.lineCount, 4) {
            // None before its beat, in place once it has arrived or the exit began.
            let d = t >= 0 ? 1 : LaunchMotion.drawn(line: i, atMs: c.ms)
            if d <= 0 { continue }
            let tx = ox + place[i].0 * tu, ty = oy + place[i].1 * tu
            let e = t < 0 ? 0 : LaunchMotion.exitProgress(atMs: t, delayMs: LaunchMotion.exitDelayMs(x: tx + ts / 2, letter: false))
            let sc = 1 + LaunchMotion.exitGrow * e
            var p = l
            p.translateBy(x: dir.x * far * e, y: dir.y * far * e)
            p.translateBy(x: tx + from[i].0 * tu * (1 - d), y: ty + from[i].1 * tu * (1 - d))
            p.translateBy(x: ts / 2, y: ts / 2)
            p.scaleBy(x: sc, y: sc)
            p.translateBy(x: -ts / 2, y: -ts / 2)
            p.opacity = min(1, d * 4)
            p.fill(tile(i, ts), with: .color(cream))
        }
        for (i, piece) in CurtainArt.letters.enumerated() {
            let e = t < 0 ? 0 : LaunchMotion.exitProgress(atMs: t, delayMs: LaunchMotion.exitDelayMs(x: letterX[i], letter: true))
            var p = l
            p.opacity = LaunchMotion.letterOpacity(e)
            p.translateBy(x: dir.x * far * e, y: dir.y * far * e)
            p.fill(piece, with: .color(cream))
        }
    }

    /// The points p with n·p ≥ edge (n: LaunchMotion.wipeNormal), as a polygon past the screen.
    private static func halfPlane(_ edge: Double, _ W: Double, _ H: Double) -> Path {
        let n = LaunchMotion.wipeNormal, sl = LaunchMotion.slant, big = 4 * (W + H)
        let a = CGPoint(x: n.x * edge, y: n.y * edge)
        var p = Path()
        p.move(to: CGPoint(x: a.x + sl.x * big, y: a.y + sl.y * big))
        p.addLine(to: CGPoint(x: a.x - sl.x * big, y: a.y - sl.y * big))
        p.addLine(to: CGPoint(x: a.x - sl.x * big + n.x * big, y: a.y - sl.y * big + n.y * big))
        p.addLine(to: CGPoint(x: a.x + sl.x * big + n.x * big, y: a.y + sl.y * big + n.y * big))
        p.closeSubpath()
        return p
    }
}

/// The curtain's clock, kept across redraws without causing them (TimelineView drives the frames).
private final class ClockBox {
    private var clock = CurtainClock()
    func tick(_ date: Date) -> CurtainClock {
        clock.tick(nowMs: date.timeIntervalSinceReferenceDate * 1000)
        return clock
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
