import SwiftUI
import AppCore

/* THE STUDIO INTRO and the crest (AppCore StudioSplash has the times and the places, StudioArt the
   drawings). At a cold start the Thinkswim heads surface, blink and dive before the app's own launch
   curtain: the ink drains off the launch picture to the studio's oat, and the sea that rises at the
   end is the curtain's ink, so the lockup is there as it passes. LaunchSequence holds the curtain on
   its first frame under the intro and lets it go when the intro is done. Not with Reduce Motion, not
   in screenshot or test runs (-PMScreen splash holds one frame, -PMCurtainMs in; -PMSplash YES plays
   it in a run with the sample), and Settings › Display › Appearance switches it off (kept on this
   phone, not in the records). A touch fades it out. */
enum StudioIntro {
    /// UserDefaults: false when switched off in Appearance.
    static let key = "studioIntro"
    #if DEBUG
    private static let screen = UserDefaults.standard.string(forKey: "PMScreen")
    /// A screenshot or test run (as Launch.read's own rule, with the tab demo).
    private static let testRun = screen != nil || UserDefaults.standard.bool(forKey: "PMSample")
        || UserDefaults.standard.bool(forKey: "PMInMemory") || UserDefaults.standard.bool(forKey: "PMTabDemo")
    private static let asked = screen == "splash" || UserDefaults.standard.bool(forKey: "PMSplash")
    /// -PMScreen splash: the intro held on the frame -PMCurtainMs in.
    static let heldMs: Double? = screen == "splash" ? UserDefaults.standard.double(forKey: "PMCurtainMs") : nil
    /// -PMScreen settingsfoot: Settings scrolled to its foot.
    static let footShot = screen == "settingsfoot"
    #else
    private static let testRun = false, asked = false
    static let heldMs: Double? = nil
    static let footShot = false
    #endif

    static func plays(wanted: Bool, reduce: Bool) -> Bool {
        StudioSplash.plays(wanted: wanted, reduceMotion: reduce, testRun: testRun, asked: asked)
    }
}

/// The launch, in order: the studio intro (when it plays), then the app's curtain. Lives once, in RootView.
struct LaunchSequence: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(StudioIntro.key) private var wanted = true
    /// Decided on the first frame and kept (switching it in Settings does not play it mid-run); false once it has played.
    @State private var intro: Bool? = nil

    var body: some View {
        let on = intro ?? StudioIntro.plays(wanted: wanted, reduce: reduce)
        ZStack {
            LaunchCurtain(hold: on)
            if on { StudioSplashView { intro = false } }
        }
        .onAppear { if intro == nil { intro = on } }
    }
}

struct StudioSplashView: View {
    let done: () -> Void
    @State private var clock = SplashClockBox()
    @State private var tapped: Date? = nil
    @State private var finished = false

    var body: some View {
        if let ms = StudioIntro.heldMs {
            // For the screenshots: one frame, held.
            Canvas { gc, size in Self.draw(&gc, size, ms) }.ignoresSafeArea().accessibilityHidden(true).statusBarHidden(true)
        } else {
            TimelineView(.animation) { ctx in
                let ms = clock.tick(ctx.date)
                let fade = tapped.map { max(0, 1 - ctx.date.timeIntervalSince($0) * 1000 / StudioSplash.skipFadeMs) } ?? 1
                Canvas { gc, size in Self.draw(&gc, size, ms) }
                    .opacity(fade)
                    .onChange(of: ms >= StudioSplash.endMs || fade <= 0, initial: true) { _, end in if end { finish() } }
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if tapped == nil { tapped = Date() } })
            .statusBarHidden(true)
            .accessibilityHidden(true)
            .task {
                // Whatever happens (a stall the frames never show), gone in the end.
                try? await Task.sleep(for: .milliseconds(Int(StudioSplash.safetyMs)))
                finish()
            }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        done()
    }

    static func draw(_ gc: inout GraphicsContext, _ size: CGSize, _ ms: Double) {
        let W = Double(size.width), H = Double(size.height)
        let lockW = LaunchMotion.lockupWidth(screenW: W)
        let lockBottom = H / 2 - H * LaunchMotion.lift + lockW * LaunchMotion.lockupH / LaunchMotion.lockupW / 2
        let f = StudioSplash.frame(atMs: ms, w: W, h: H, lockupBottom: lockBottom)
        let k = f.k
        let oat = Color(hex: StudioArt.oat), ink = Color(hex: StudioArt.ink)

        // The edge across the screen and the ink's top under it, and the oat above the edge and between the two.
        var pts: [CGPoint] = [], floor: [CGPoint] = []
        var x = -10.0
        while x <= W + 10 {
            let wave = StudioSplash.wave(x: x, f)
            pts.append(CGPoint(x: x, y: f.seaY + wave))
            floor.append(CGPoint(x: x, y: f.floorY + wave))
            x += 6
        }
        var sky = Path()
        sky.move(to: CGPoint(x: -10, y: -400))
        sky.addLine(to: CGPoint(x: W + 10, y: -400))
        for p in pts.reversed() { sky.addLine(to: p) }
        sky.closeSubpath()
        gc.fill(sky, with: .color(oat))
        var under = Path()
        if f.floorY - f.seaY > 0.5 {
            under.addLines(pts)
            for p in floor.reversed() { under.addLine(to: p) }
            under.closeSubpath()
            gc.fill(under, with: .color(oat))
        }

        // The words under the line, on the oat there (the rising ink covers them).
        var deep = gc
        deep.clip(to: under)
        if f.wordOpacity > 0 {
            var c = deep
            c.opacity = f.wordOpacity
            c.translateBy(x: W / 2, y: f.waterline + StudioSplash.wordBaseline * k + f.wordDy)
            c.scaleBy(x: StudioSplash.wordSize / 100 * k, y: StudioSplash.wordSize / 100 * k)
            c.fill(StudioArt.word, with: .color(ink))
        }
        if f.estOpacity > 0 {
            var c = deep
            c.opacity = f.estOpacity
            c.translateBy(x: W / 2, y: f.waterline + StudioSplash.estBaseline * k)
            c.scaleBy(x: StudioSplash.estSize / 100 * k, y: StudioSplash.estSize / 100 * k)
            c.fill(StudioArt.est, with: .color(ink))
        }

        // The heads, seen above the edge only, their inks overprinting.
        var air = gc
        air.clip(to: sky)
        let s = StudioSplash.headScale * k
        for (i, pose) in f.heads.enumerated() where i < StudioArt.heads.count {
            var c = air
            c.translateBy(x: pose.x, y: pose.y)
            c.scaleBy(x: s, y: s)
            c.translateBy(x: StudioSplash.headPivot.x, y: StudioSplash.headPivot.y)
            c.rotate(by: .degrees(pose.angle))
            c.translateBy(x: -StudioSplash.headPivot.x, y: -StudioSplash.headPivot.y)
            StudioArt.heads[i].draw(&c, eye: oat, eyeScale: f.eyeScale, overprint: true)
        }

        // The waterline and the splashes.
        if f.lineOpacity > 0, f.lineTrim > 0 {
            var line = Path()
            line.addLines(pts)
            gc.stroke(line.trimmedPath(from: 0, to: f.lineTrim), with: .color(ink.opacity(f.lineOpacity)),
                      style: StrokeStyle(lineWidth: StudioSplash.lineWidth * k, lineCap: .round, lineJoin: .round))
        }
        for d in f.drops {
            gc.fill(Path(ellipseIn: CGRect(x: d.x - d.r, y: d.y - d.r, width: d.r * 2, height: d.r * 2)), with: .color(ink))
        }
    }
}

extension StudioArt.Head {
    /// The head in its 512 box: the outline in its ink, then the eyes (a wide eye is a bar, the rest dots).
    func draw(_ c: inout GraphicsContext, eye: Color, eyeScale: Double = 1, overprint: Bool, ink: Color? = nil) {
        var h = c
        if overprint { h.blendMode = .multiply }
        h.fill(outline, with: .color(ink ?? Color(hex: colour)))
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

/// The intro's clock, kept across redraws without causing them (TimelineView drives the frames).
private final class SplashClockBox {
    private var clock = StudioSplashClock()
    func tick(_ date: Date) -> Double { clock.tick(nowMs: date.timeIntervalSinceReferenceDate * 1000) }
}

/// The studio's crest: the three heads behind a shield that carries the year, in a 400 x 520 box,
/// all in one ink with orange eyes (the owner's call, 2026-12-22): the studio's ink on a white page,
/// the page's ink (cream) on a black one so it stands out.
struct StudioCrest: View {
    let theme: Theme
    private static let places: [CGPoint] = [CGPoint(x: -10, y: 78), CGPoint(x: 98, y: -6), CGPoint(x: 206, y: 62)]

    var body: some View {
        Canvas { gc, size in
            let k = size.width / 400
            var g = gc
            g.scaleBy(x: k, y: k)
            let one = theme.mode == .black ? theme.ink : Color(hex: StudioArt.ink)
            for (i, head) in StudioArt.heads.enumerated() where i < Self.places.count {
                var c = g
                c.translateBy(x: Self.places[i].x, y: Self.places[i].y)
                c.scaleBy(x: 0.44, y: 0.44)
                head.draw(&c, eye: Color(hex: StudioArt.heads[0].colour), overprint: false, ink: one)
            }
            g.fill(StudioArt.shield, with: .color(one))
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
