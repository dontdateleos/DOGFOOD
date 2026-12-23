import SwiftUI
import AppCore

/* CELEBRATE: the confetti rain over the whole screen (AppCore's Confetti works out every piece,
   as the web's celebrate() does), and the tab colour sweep over the band (MOTION 7). Both are
   drawn with Canvas in a TimelineView, touch nothing under them and stand still with Reduce
   Motion. */
struct ConfettiRain: View {
    struct Run: Equatable {
        let pieces: [Confetti.Piece]
        let start: Date
        /// Screenshots: the rain held at this many ms in.
        var frozenMs: Double? = nil
        init(seed: Double, theme: Theme, frozenMs: Double? = nil) {
            pieces = Confetti.rain(seed: seed, colours: Confetti.colours(ink: theme.mode == .white ? 0x111111 : 0xEFEDE8))
            start = Date(); self.frozenMs = frozenMs
        }
        var lastMs: Double { Confetti.lastMs(pieces) }
    }
    let run: Run
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        // Reduce Motion: no rain at all (the buzz and the line still come); screenshots still show it.
        if reduce && run.frozenMs == nil {
            Color.clear.allowsHitTesting(false).accessibilityHidden(true).task(id: run.start) { done() }
        } else {
            rain
        }
    }

    private var rain: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: nil, paused: run.frozenMs != nil)) { ctx in
                Canvas { g, size in
                    let t = run.frozenMs ?? ctx.date.timeIntervalSince(run.start) * 1000
                    for p in run.pieces {
                        let f = Confetti.frame(p, atMs: t, height: size.height)
                        guard f.opacity > 0 else { continue }
                        // At rest the piece's top-left sits at (left %, -24); it moves and turns about its centre.
                        let cx = p.left * size.width + p.width / 2 + f.x
                        let cy = Confetti.restTop + p.height / 2 + f.y
                        var l = g
                        l.opacity = f.opacity
                        l.translateBy(x: cx, y: cy)
                        l.rotate(by: .degrees(f.rotation))
                        let r = CGRect(x: -p.width / 2, y: -p.height / 2, width: p.width, height: p.height)
                        let shape = p.round ? Path(ellipseIn: r) : Path(roundedRect: r, cornerRadius: 2)
                        l.fill(shape, with: .color(Color(hex: p.colour)))
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: run.start) {
            guard run.frozenMs == nil else { return }
            try? await Task.sleep(for: .milliseconds(Int(run.lastMs)))
            done()
        }
    }
}

extension View {
    /// The rain over this view while one falls (RootView, and the log sheet, which covers it).
    func celebrationLayer(_ app: AppModel) -> some View {
        overlay {
            if let r = app.rain { ConfettiRain(run: r) { if app.rain == r { app.rain = nil } } }
        }
    }
}

/// A tab change: the old tab's colour on the band, the new one sweeping over it from the side
/// its tab sits on, soft-edged (35 % of the width), 340 ms. Underneath, the band is already the
/// new colour, so nothing changes when the sweep goes.
struct BandSweep: Equatable {
    let from: Tab
    let to: Tab
    let dir: Int
    let start: Date
    var live: Bool { Date().timeIntervalSince(start) * 1000 < Motion.sweep.ms }
}

struct BandSweepLayer: View {
    /// The status bar's height (env(safe-area-inset-top)): the layer is drawn from the screen's top edge.
    static var statusBar: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets.top ?? 0
    }
    let sweep: BandSweep
    let theme: Theme
    /// The band it covers: the page under it, solid down to `solidEnd`, faded out by `height`.
    let paper: Color
    let solidEnd: CGFloat
    let height: CGFloat
    /// -PMScreen sweep: held here, for a picture of it half way.
    static var heldMs: Double? {
        #if DEBUG
        if FoodStore.shot == "sweep" { return 90 }
        #endif
        return nil
    }

    var body: some View {
        TimelineView(.animation) { ctx in
            Canvas { g, size in
                let ms = Self.heldMs ?? ctx.date.timeIntervalSince(sweep.start) * 1000
                guard ms < Motion.sweep.ms else { return }
                let e = Motion.sweep.progress(atMs: ms)
                let W = size.width, F = (W * Motion.sweepFeather).rounded(), H = height
                // As BandBackground draws it: the colour, then its fade on the paper.
                func band(_ t: Tab, _ into: GraphicsContext, _ r: CGRect) {
                    let c = theme.band(t), quick = t == .build && theme.mode == .black
                    into.fill(Path(r), with: .color(paper))
                    into.fill(Path(CGRect(x: r.minX, y: 0, width: r.width, height: solidEnd)), with: .color(c))
                    into.fill(Path(CGRect(x: r.minX, y: solidEnd, width: r.width, height: H - solidEnd)),
                              with: .linearGradient(Gradient(stops: BandBackground.fade(c, quick: quick)),
                                                    startPoint: CGPoint(x: 0, y: solidEnd), endPoint: CGPoint(x: 0, y: H)))
                }
                band(sweep.from, g, CGRect(x: 0, y: 0, width: W, height: H))
                // The new colour's layer, W + F wide, its soft edge leading, moved from off screen to 0.
                let tx = Double(sweep.dir) * (W + F) * (1 - e)
                let x0 = (sweep.dir > 0 ? -F : 0) + tx
                var l = g
                l.clip(to: Path(CGRect(x: 0, y: 0, width: W, height: H)))
                let rect = CGRect(x: x0, y: 0, width: W + F, height: H)
                let maskStops: [Gradient.Stop] = sweep.dir > 0
                    ? [.init(color: .clear, location: 0), .init(color: .black, location: F / (W + F))]
                    : [.init(color: .black, location: W / (W + F)), .init(color: .clear, location: 1)]
                l.drawLayer { m in
                    band(sweep.to, m, rect)
                    m.blendMode = .destinationIn
                    m.fill(Path(rect), with: .linearGradient(Gradient(stops: maskStops), startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
                }
                // The status bar's strip (body::before) is the new colour already and fades up over
                // the sweep in 240 ms, ease-out, so the colour there turns rather than slides.
                let top = Self.statusBar
                if top > 0 { g.fill(Path(CGRect(x: 0, y: 0, width: W, height: top)), with: .color(theme.band(sweep.to).opacity(Motion.bandFade.progress(atMs: ms)))) }
            }
        }
        .frame(height: height)
        .allowsHitTesting(false)
    }
}
