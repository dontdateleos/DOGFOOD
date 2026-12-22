import SwiftUI
import AppCore

/* SESSION DONE: the page right after a session is saved (the current app's #s2done.dn2). The
   whole screen is Train's bright pair (Theme.moment), swapped in Black. The
   headline in the banner with candy falling behind it, the session in big thin figures, hairline
   rows, what today moved, this week as seven dots, Share and Done fixed at the bottom.
   Motion as the web's: the page slides in from the right (400 ms), the title hops four times
   (1.7 s from 350 ms), the figures count up, the rows rise (480 ms, 40 ms apart, from 380 ms), a new
   best's row shakes (520 ms, 700 ms after), the success buzz as it opens. AppCore SessionDone has
   the facts, Motion the timings, Confetti the banner's pieces. */
struct SessionDoneView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let done: SessionDone
    let topInset: CGFloat
    @State private var start = Date()
    /// The intro is over (title hop, count-up, rows, the shake): the page stops redrawing every
    /// frame and only the candy in the banner keeps falling, on its own clock.
    @State private var introDone = false
    private var ink: Color { app.theme.moment(.train).words }
    private var light: Color { app.theme.moment(.train).ground }

    var body: some View {
        let tone = app.theme.moment(.train).ground
        TimelineView(.animation(minimumInterval: nil, paused: reduce || MotionShots.still || introDone)) { ctx in
            let ms = pageMs(ctx.date)
            ZStack(alignment: .bottom) {
                tone.ignoresSafeArea()
                // .st-celeb: the lines swell out again behind the page (seed 5, #111 at 30%), unless they are off.
                if app.records.string("studio:contours") != "off" {
                    ContourLayer(theme: app.theme, seed: 5, mode: "on", ink: ink, opacity: 0.3,
                                 drawIn: MotionTiming(1300, CubicBezier(0.2, 0.7, 0.2, 1)), staggerMs: 70)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        banner(ms)
                        content(ms).padding(.horizontal, gutter)
                        Spacer(minLength: 140)
                    }
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .top)
                buttons.padding(.horizontal, gutter).padding(.bottom, 24)
            }
        }
        .swipeBack { app.closeSessionDone() }
        .onAppear { start = Date(); Haptics.play(.success) }
        #if DEBUG
        // -PMScreen sharebest: the session's share card, as Share draws it.
        .overlay { if UserDefaults.standard.string(forKey: "PMScreen") == "sharebest" { ShareCardPreview(card: .done(done, today: app.day.today)) } }
        #endif
        .task {
            try? await Task.sleep(for: .seconds(Self.introSeconds))
            introDone = true
        }
    }

    /// Longer than every part of the intro (the rows rise to about 1.5 s, the hop ends at 2.05 s).
    static let introSeconds = 4.0
    /// The page's clock: the end state once the intro is over (or with Reduce Motion, or a still).
    private func pageMs(_ now: Date) -> Double {
        if MotionShots.still || reduce || introDone { return 1e9 }
        return now.timeIntervalSince(start) * 1000
    }

    // MARK: the banner: candy falling behind the headline

    private func banner(_ ms: Double) -> some View {
        let h = 206 + topInset
        let hop = reduce ? (dy: 0.0, sx: 1.0, sy: 1.0) : Motion.doneHopFrame((ms - Motion.doneHop.delayMs) / Motion.doneHop.ms)
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(done.headline.split(separator: "\n").enumerated()), id: \.offset) { _, l in
                    Text(String(l)).studio(64, 300, tracking: -3.84).fixedSize().frame(height: 60.8)
                }
            }
                .foregroundStyle(ink)
                .scaleEffect(x: hop.sx, y: hop.sy, anchor: .center)
                .offset(y: hop.dy)
                .padding(.leading, gutter).padding(.top, 56 + topInset)
        }
        .frame(maxWidth: .infinity, minHeight: h, maxHeight: h, alignment: .topLeading)
        // Its own clock: the candy keeps falling after the page has stopped redrawing. It falls
        // past the title and fades out behind the figures, never cut in a line.
        .background(alignment: .top) {
            TimelineView(.animation(minimumInterval: nil, paused: reduce || MotionShots.still)) { c in
                BannerCandy(seconds: candySeconds(c.date), still: reduce)
            }
            .frame(height: CGFloat(Confetti.bannerHeight))
        }
    }

    private func candySeconds(_ now: Date) -> Double {
        if MotionShots.still || reduce { return Motion.doneBannerHoldS }
        return now.timeIntervalSince(start)
    }

    // MARK: figures, rows, what today moved, the week

    @ViewBuilder private func content(_ ms: Double) -> some View {
        let sizes: [CGFloat] = [72, 56, 44], gaps: [CGFloat] = [40, 28, 22]
        let k = (ms - Motion.doneCountDelayMs) / Motion.countUpMs
        VStack(alignment: .leading, spacing: 0) {
            if let line = done.line {
                Text(line).studio(28, 300).foregroundStyle(ink).padding(.top, 6).padding(.bottom, 20)
            } else {
                HStack(alignment: .bottom, spacing: gaps[done.figSize]) {
                    ForEach(Array(done.figs.enumerated()), id: \.offset) { _, f in
                        VStack(alignment: .leading, spacing: 9) {
                            Text(f.counts ? Motion.countUp(f.value, min(1, max(0, k))) : f.value)
                                .studio(sizes[done.figSize], 300, tracking: -sizes[done.figSize] * 0.045)
                                .monospacedDigit()
                            Text(f.label.uppercased()).studio(10, 500, tracking: 1.4)
                        }
                        .foregroundStyle(ink)
                        // One element: the final figure and its label (not the count-up as it runs).
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(f.value + " " + f.label)
                    }
                }
                .padding(.top, 14).padding(.bottom, 24)
            }
            ForEach(Array(done.shown.rows.enumerated()), id: \.offset) { i, r in
                row(r).modifier(DoneRise(index: i, ms: ms, still: reduce || MotionShots.still))
                    .modifier(DoneShake(on: r.kind == .best, ms: ms, still: reduce || MotionShots.still))
            }
            ForEach(Array(done.shown.moved.enumerated()), id: \.offset) { i, m in
                moved(m, ms).modifier(DoneRise(index: done.shown.rows.count + i, ms: ms, still: reduce || MotionShots.still))
            }
            week.modifier(DoneRise(index: done.shown.rows.count + done.shown.moved.count, ms: ms, still: reduce || MotionShots.still))
        }
    }

    private func hairline() -> some View { Rectangle().fill(ink.opacity(0.28)).frame(height: 1) }

    private func row(_ r: SessionDone.Row) -> some View {
        VStack(spacing: 0) {
            hairline()
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(r.small.uppercased()).studio(10, 500, tracking: 1.4).opacity(0.86)
                    Text(r.text).studio(15, 400, tracking: -0.15).lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if let t = r.tag {
                    Text(t).studio(11, 500).foregroundStyle(light)
                        .padding(.horizontal, 11).padding(.vertical, 6).background(Capsule().fill(ink))
                }
                if let b = r.band {
                    Text(b).studio(11, 500).padding(.horizontal, 10).padding(.vertical, 5)
                        .overlay(Capsule().strokeBorder(ink, lineWidth: 1)).fixedSize()
                }
            }
            .foregroundStyle(ink)
            .padding(.vertical, 13).frame(minHeight: 56)
        }
    }

    private func moved(_ m: SessionDone.Moved, _ ms: Double) -> some View {
        let g = MotionShots.still || reduce ? 1 : Motion.doneBarGrow.progress(atMs: ms - Motion.doneRowsMs)
        return VStack(spacing: 0) {
            hairline()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.name).studio(15, 400)
                    Text(m.sub).studio(12, 400).opacity(0.86)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if m.hasBar {
                    ZStack(alignment: .leading) {
                        Capsule().fill(ink.opacity(0.18))
                        Capsule().fill(ink.opacity(0.45)).frame(width: 64 * m.base)
                        if m.ext > 0 {
                            Capsule().fill(ink).frame(width: 64 * m.ext).scaleEffect(x: g, y: 1, anchor: .leading).offset(x: 64 * m.base)
                        }
                    }
                    .frame(width: 64, height: 3)
                }
                if let d = m.delta {
                    Text(d).studio(11, 500).foregroundStyle(m.up ? light : ink)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(m.up ? ink : .clear))
                        .overlay(Capsule().strokeBorder(ink, lineWidth: 1)).fixedSize()
                }
            }
            .foregroundStyle(ink)
            .padding(.vertical, 12).frame(minHeight: 56)
        }
    }

    private var week: some View {
        VStack(spacing: 0) {
            hairline()
            HStack(spacing: 0) {
                ForEach(Array(done.week.enumerated()), id: \.offset) { _, d in
                    VStack(spacing: 9) {
                        Text(d.letter).studio(10, 500, tracking: 1.0)
                        ZStack {
                            if d.today { Circle().strokeBorder(ink, lineWidth: 1).frame(width: 20, height: 20) }
                            Circle().fill(d.done || d.today ? ink : .clear).frame(width: 12, height: 12)
                            Circle().strokeBorder(ink, lineWidth: 1).frame(width: 12, height: 12)
                        }
                        .frame(width: 20, height: 20)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(ink)
            .padding(.top, 16).padding(.bottom, 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(done.week.filter(\.done).count) of 7 days trained")
    }

    // MARK: Share and Done

    private var buttons: some View {
        HStack(spacing: 10) {
            // The card as a picture (stShareCard), through the share sheet.
            ShareLink(item: ShareCardItem(card: .done(done, today: app.day.today), app: app), preview: SharePreview(done.isBest ? "New best" : "Session done")) {
                Text("SHARE").studio(12, 500, tracking: 1.68).foregroundStyle(ink)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .overlay(Capsule().strokeBorder(ink, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.studioPill)
            .accessibilityLabel("Share")
            Button { app.closeSessionDone() } label: {
                Text("DONE").studio(12, 500, tracking: 1.68).foregroundStyle(Tab.train.onPop)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(Capsule().fill(Tab.train.pop))
            }
            .buttonStyle(.studioPill)
            .accessibilityLabel("Done")
        }
    }
}

/// The banner's candy: 18 pieces falling forever (s2fall), drawn at `seconds`.
private struct BannerCandy: View {
    let seconds: Double
    var still = false
    private static let pieces = Confetti.bannerPieces()
    var body: some View {
        Canvas { g, size in
            for p in Self.pieces {
                let f = still ? Confetti.bannerRest(p) : Confetti.bannerFrame(p, atS: seconds)
                let cx = p.left * size.width + p.width / 2 + f.x
                let cy = Confetti.restTop + p.height / 2 + f.y
                var l = g
                l.translateBy(x: cx, y: cy)
                l.rotate(by: .degrees(f.rotation))
                l.opacity = Confetti.bannerOpacity(f)
                let r = CGRect(x: -p.width / 2, y: -p.height / 2, width: p.width, height: p.height)
                l.fill(p.round ? Path(ellipseIn: r) : Path(roundedRect: r, cornerRadius: 2), with: .color(Color(hex: p.colour)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A row rising in (the page rise, 480 ms from 14 pt, 40 ms apart) 380 ms after the page opens.
private struct DoneRise: ViewModifier {
    let index: Int
    let ms: Double
    let still: Bool
    func body(content: Content) -> some View {
        let t = Motion.pageRise
        let p = still ? 1 : t.curve(min(1, max(0, (ms - Motion.doneRowsMs - Motion.pageRiseDelayMs(index)) / t.ms)))
        content.opacity(p).offset(y: Motion.pageRiseFrom * (1 - p))
    }
}

/// The new best's row shakes once.
private struct DoneShake: ViewModifier {
    let on: Bool
    let ms: Double
    let still: Bool
    func body(content: Content) -> some View {
        let f = on && !still ? Motion.doneShakeFrame((ms - Motion.doneShake.delayMs) / Motion.doneShake.ms) : (dx: 0.0, rotation: 0.0)
        content.offset(x: f.dx).rotationEffect(.degrees(f.rotation), anchor: .leading)
    }
}
