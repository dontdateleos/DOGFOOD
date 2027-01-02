import SwiftUI
import AppCore

/* TRAIN'S FIRST SCREEN (AppCore FrontPage), how you are at a glance: one headline, a figure dark at the head and
   melting at the chest, and up to three numbers down the left, each with its symbol and a soft orange dot on the body (FrontMarks). Under it are the
   day's session, what is next and the week's line (TrainView, TrainDays). In White the page goes from white through
   violet to near black (Wash.swift), so what is down there is drawn in `theme.low`. The figure is the man's or the
   woman's, from Settings › Body metrics; until that is answered Train asks. The pictures (Resources/Body) are drawn by
   tools/body. Laid out to the point, so it stays at the default text size (VoiceOver reads it). */

/// The ground behind Train in Studio Black, as tall as the screen: it stays put while the page scrolls over it.
struct TrainGround: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Theme.trainTop, location: 0), .init(color: Color(hex: 0x111111), location: 0.45), .init(color: Color(hex: 0x0B0B0B), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .top) { Glow(color: Tab.train.band).frame(height: UIScreen.main.bounds.height * 0.84) }
    }
}

/// The top of the page's ground as a strip over it, so nothing scrolls under the clock and no edge shows. In White
/// it is the part of the wash that has come up there.
struct TrainGroundStrip: View {
    let mode: StudioMode, height: CGFloat, screen: CGFloat, scrolled: CGFloat
    var body: some View {
        if mode == .white { WashStrip(tab: .train, height: height, scrolled: scrolled) } else {
            Color.clear.frame(height: max(0, height)).frame(maxWidth: .infinity)
                .overlay(alignment: .top) { TrainGround().frame(height: screen) }.clipped()
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// How something is going: a plain dot, always beside the word for it.
extension Standing.Level {
    var color: Color {
        switch self {
        case .good: return Color(hex: 0x1FD36E)
        case .fair: return Color(hex: 0xFFB800)
        case .poor: return Color(hex: 0xFF3B30)
        }
    }
}
extension View {
    /// A thin white ring round a small dot, for a coloured ground.
    func dotRing(_ on: Bool) -> some View { background { if on { Circle().fill(.white).padding(-1.5) } } }
}
struct StandingWord: View {
    let standing: Standing
    var ring = false
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(standing.level.color).frame(width: 6, height: 6).dotRing(ring)
            Text(standing.word).studio(12, 500).lineLimit(1)
        }
    }
}

/// The headline, the figure, and what is beside it. The figure and the places on it grow and shrink with the
/// phone (`scale`); the words stay large enough to read.
struct TrainFigure: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let theme: Theme
    let page: FrontPage?
    let width: CGFloat, scale: CGFloat
    @Environment(\.tabOpen) private var tabOpen
    @Environment(\.scenePhase) private var phase
    @State private var shown = false
    /// The moving figure is up, in the still one's place; no film could be read; it is on the screen; Low Power Mode.
    @State private var live = false
    @State private var failed = false
    /// The film took too long to start: the still picture shows until it does.
    @State private var late = false
    @State private var seen = true
    @State private var low = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// The space the owner's drawing gives it, which everything here is placed on.
    static let drawn = CGSize(width: 390, height: 483)
    /// Where the numbers start, down the drawing: closed up and centred when there are fewer than three.
    static func places(_ n: Int) -> [CGFloat] { n > 2 ? [161, 261, 361] : n == 2 ? [201, 311] : [253] }

    private struct Art { var picture: CGRect, dots: [FrontPage.Part: CGPoint] }
    private static let picture = CGRect(x: 129, y: 84, width: 294, height: 516.6)
    private static let man = Art(picture: picture,
                                 dots: [.sleep: CGPoint(x: 300, y: 151), .charge: CGPoint(x: 208, y: 324), .heart: CGPoint(x: 282, y: 364)])
    private static let woman = Art(picture: picture,
                                   dots: [.sleep: CGPoint(x: 297, y: 155), .charge: CGPoint(x: 210, y: 325), .heart: CGPoint(x: 286, y: 364)])

    /// It may move at all: never with Reduce Motion or in Low Power Mode, and only in the two screenshots of it.
    private var moves: Bool {
        !reduce && !low && !failed && (!MotionShots.still || ["frontlive", "frontarrive"].contains(MotionShots.screen ?? ""))
    }
    /// Still to come in: nothing is shown until it does.
    private var awaited: Bool { moves && !app.figureArrived && app.tour == nil && !late }
    /// The curtain is out of the way (the screenshots have none).
    private var opened: Bool { app.launched || MotionShots.still }

    /// The dots as the films move them (tools/body/film): the shoulders and the chest rise with a breath.
    private static func swing(_ d: [FrontPage.Part: CGPoint], _ parts: [FrontPage.Part]) -> [FigureDot] {
        let how: [FrontPage.Part: (lift: CGFloat, widen: CGFloat)] = [.sleep: (0.9, 0), .charge: (4, 0.027), .heart: (3, 0.037)]
        return parts.compactMap { p in
            guard let at = d[p], let h = how[p] else { return nil }
            return FigureDot(at: at, lift: h.lift, widen: h.widen)
        }
    }

    private func film(_ who: String, _ b: Art, left: CGFloat) -> some View {
        LiveFigure(name: "\(who)-\(theme.mode.rawValue)", on: opened && tabOpen && seen && phase == .active && app.trainClear,
                   arriving: awaited, white: theme.isWhite, scale: scale, left: left, dots: Self.swing(b.dots, (page?.side ?? []).map(\.part)), breathed: { app.breaths += 1 }) { up in
            if up { app.figureArrived = true; live = true } else { failed = true; live = false }
        }
        .frame(width: width, height: Self.drawn.height * scale).clipped()
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    var body: some View {
        let who = FrontPage.body(app.records), b = who == "female" ? Self.woman : Self.man
        let k = scale, left = (width - Self.drawn.width * k) / 2, words = min(1.1, max(0.85, k))
        let side = page?.side ?? [], places = Self.places(side.count)
        ZStack(alignment: .topLeading) {
            Color.clear
            if theme.mode == .white { HeadLight().scaleEffect(k, anchor: .topLeading).offset(x: left).allowsHitTesting(false).accessibilityHidden(true) }
            if let i = UIImage(named: "front-\(who ?? "male")-\(theme.mode.rawValue)") {
                Image(uiImage: i).resizable().frame(width: b.picture.width * k, height: b.picture.height * k)
                    // The pictures already melt from the chest (tools/body/film/lit.py).
                    .offset(x: left + b.picture.minX * k, y: b.picture.minY * k)
                    // The picture is wider than the phone: held to it, or it would push what is on the right off the side.
                    .frame(width: width, height: Self.drawn.height * k, alignment: .topLeading)
                    .opacity(shown && !awaited && !(moves && live) ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            if moves { film(who ?? "male", b, left: left) }
            // A line each: Text's own line spacing can't go under the font's.
            let rows = (page?.title ?? " ").components(separatedBy: "\n"), size = Self.size(rows)
            VStack(alignment: .leading, spacing: -8 * size / 42) {
                ForEach(rows, id: \.self) { Text($0).studio(size, 300, tracking: -0.045 * size).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(theme.ink).scaleEffect(words, anchor: .topLeading).offset(x: gutter + 1, y: 53 * k)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
            .accessibilityLabel((page?.title ?? "").replacingOccurrences(of: "\n", with: " "))
            if let note = page?.note {
                Button { Haptics.play(.tap); app.settingsPath = ["devices"]; app.settingsShortcut = true; app.settingsOpen = true } label: {
                    Text(note).studio(14, 500).lineSpacing(3).multilineTextAlignment(.leading).foregroundStyle(theme.ink.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true).frame(width: 156, alignment: .leading).contentShape(Rectangle())
                }
                    .buttonStyle(.studio).accessibilityHint("Opens Devices")
                    .scaleEffect(words, anchor: .topLeading).offset(x: gutter + 2, y: 160 * k)
                    .accessibilityIdentifier("front-note")
            }
            ForEach(Array(side.enumerated()), id: \.element.part) { i, n in
                if let d = b.dots[n.part] { BodyDot(white: theme.isWhite).position(x: left + d.x * k, y: d.y * k).opacity(shown && !awaited && !(moves && live) ? 1 : 0) }
                FrontStat(number: n, theme: theme)
                    .scaleEffect(words, anchor: .topLeading).offset(x: gutter + 2, y: places[i] * k)
            }
        }
        .frame(width: width, height: Self.drawn.height * k, alignment: .topLeading)
        .onAppear { if reduce || MotionShots.still { shown = true } else { withAnimation(.easeOut(duration: 0.7)) { shown = true } } }
        // Scrolled away it holds still; the tour shows the page as it stands.
        .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY > 60 } action: { seen = $0 }
        .onChange(of: app.tour, initial: true) { if app.tour != nil { app.figureArrived = true } }
        .onChange(of: phase) { if phase == .active { failed = false } }
        .onChange(of: moves) { if !moves { live = false } }
        .task(id: opened) {
            guard opened, !live else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled, !live { withAnimation(.easeOut(duration: 0.4)) { late = true } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in low = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }

    /// As large as leaves the back of the head clear: 42, less for a long word ("afternoon").
    private static func size(_ rows: [String]) -> CGFloat {
        guard let f = UIFont(name: "Urbanist-Regular", size: 42) else { return 42 }
        let wide = rows.map { ($0 as NSString).size(withAttributes: [.font: f, .kern: -1.23]).width }.max() ?? 0
        return wide > 188 ? max(28, 42 * 188 / wide) : 42
    }
}

/// Studio White's page a little lighter behind the head, as if the light were there.
private struct HeadLight: View {
    private static let stops: [Gradient.Stop] = {
        var all: [Gradient.Stop] = []
        for i in 0...10 {
            let t: Double = Double(i) / 10, strong: Double = i == 10 ? 0 : 0.75 * exp(-4 * t * t)
            all.append(Gradient.Stop(color: Color.white.opacity(strong), location: CGFloat(t)))
        }
        return all
    }()
    var body: some View {
        RadialGradient(stops: Self.stops,
                       center: .center, startRadius: 0, endRadius: 300)
            .frame(width: 600, height: 600).scaleEffect(x: 1, y: 1.1).offset(x: 0, y: -112)
            .frame(width: 600, height: 403, alignment: .top)
            .mask { LinearGradient(stops: [.init(color: .black, location: 0.56), .init(color: .black.opacity(0.35), location: 0.78), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .frame(width: 390, height: 403, alignment: .leading)
    }
}

/// A number, what it is, and a quiet word for how it is going; a tap opens where it lives.
struct FrontStat: View {
    @Environment(AppModel.self) private var app
    let number: FrontPage.Number
    let theme: Theme
    var body: some View {
        let n = number
        Button { open(n.part) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(n.figure).studio(32, 300, tracking: -0.03 * 32).lineLimit(1)
                HStack(spacing: 8) {
                    Text(n.label).urbanist(14).lineLimit(1)
                    if MetricMark.has(n.part) { MetricMark(part: n.part, level: Double(n.figure) ?? 0, theme: theme).frame(height: 16) }
                }
                if let s = n.standing { Text(s.word).studio(12, 500).opacity(0.72).lineLimit(1).padding(.top, 3) }
            }
            .fixedSize()
            .foregroundStyle(theme.ink).tapArea(6)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(n.spoken, n.standing?.word))
        .accessibilityHint(hint)
        .accessibilityIdentifier("front-" + n.part.rawValue)
    }

    private var hint: String {
        switch number.part {
        case .charge, .sleep, .heart: return "Opens Recover"
        case .sessions: return "Opens this week and history"
        case .fuel, .protein, .water: return "Opens Fuel"
        case .weight: return "Opens Weight"
        }
    }
    private func open(_ p: FrontPage.Part) {
        Haptics.play(.tap)
        switch p {
        // The morning's Sleep screen where it is still to come.
        case .sleep: Task { if await !app.sleepMomentNow() { app.switchTab(.recover) } }
        case .charge, .heart: app.switchTab(.recover)
        case .sessions: app.switchTab(.track); app.pushTrack("week")
        case .fuel, .protein, .water: app.switchTab(.fuel)
        case .weight: app.pushTrack("metric:weight")
        }
    }
}

/// Whose figure it is, asked once in place of what is next: the answer is the one in Settings.
struct BodyAsk: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach([("male", "Male"), ("female", "Female")], id: \.0) { v, word in
                    Button { Haptics.play(.tap); app.write([(FrontPage.bodyKey, .string(v))]) } label: {
                        Text(word).studio(13, 500).foregroundStyle(theme.paper).padding(.horizontal, 20).frame(height: 44).background(Capsule().fill(theme.ink))
                    }
                    .buttonStyle(.studioPill)
                }
            }
            Text("Sets this figure, your calories and your strength score.").studio(12, 500).foregroundStyle(theme.ink.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The contour lines behind Train's first screen: very light, all the way down, under the figure and clear of the
/// words. One set of lines used as a stencil, dark on the light half and white on the dark.
struct TrainLines: View {
    @Environment(AppModel.self) private var app
    let theme: Theme, inset: CGFloat, width: CGFloat, scale: CGFloat
    /// How many numbers stand beside the figure, or the note in their place.
    let numbers: Int, note: Bool
    /// Breathing in: the lines swell a little with the figure, out from its chest.
    @State private var full = false
    var body: some View {
        let mode = ContourRules.mode(app.records.string("studio:contours")), tall = UIScreen.main.bounds.height
        if mode != "off" {
            let turn = (inset + TrainFigure.drawn.height * scale) / tall, half = mode == "subtle" ? 0.5 : 1, white = theme.mode == .white
            LinearGradient(stops: [.init(color: white ? Color(hex: 0x2A1454).opacity(0.1 * half) : .white.opacity(0.09 * half), location: turn * 0.72),
                                   .init(color: .white.opacity(0.09 * half), location: min(1, turn * 0.96))], startPoint: .top, endPoint: .bottom)
                .mask { ContourLayer(theme: theme, seed: ContourRules.seed("train"), amp: app.contourAmp, mode: mode, ink: .black, opacity: 1)
                    .scaleEffect(full ? 1.035 : 1, anchor: UnitPoint(x: 0.68, y: (inset + 330 * scale) / tall)) }
                .frame(width: width, height: tall)
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                        .overlay(alignment: .topLeading) {
                            ZStack(alignment: .topLeading) {
                                hole(CGRect(x: 10, y: inset + 5, width: 120, height: 34))
                                hole(CGRect(x: 6, y: inset + 47 * scale, width: 190, height: 96))
                                if note { hole(CGRect(x: 10, y: inset + 152 * scale, width: 176, height: 110)) }
                                ForEach(numbers > 0 ? TrainFigure.places(numbers) : [], id: \.self) { y in
                                    hole(CGRect(x: 12, y: inset + y * scale, width: 108, height: 78))
                                }
                            }
                            .blur(radius: 9).blendMode(.destinationOut)
                        }
                        .compositingGroup()
                }
                .onChange(of: app.breaths) {
                    withAnimation(.easeInOut(duration: FigureFilm.breath / 2)) { full = true }
                    Task {
                        try? await Task.sleep(for: .seconds(FigureFilm.breath / 2))
                        withAnimation(.easeInOut(duration: FigureFilm.breath / 2)) { full = false }
                    }
                }
                .launchIn(.lines)
                .offset(y: -inset)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    private func hole(_ r: CGRect) -> some View { RoundedRectangle(cornerRadius: 16).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
}

extension AppModel {
    /// Nothing over Train: its figure moves only while it can be seen.
    var trainClear: Bool {
        !logOpen && !settingsOpen && !reviewOpen && !flowOpen && sheet == nil && trainSheet == nil && moment == nil && sessionDone == nil && trackPage == nil && buildPage == nil
    }
    /// Worked out off the main thread.
    func readFront() async -> FrontPage {
        let input = momentInputs(), begun = todayCards.first { $0.status == "In progress" }
        return await Task.detached(priority: .userInitiated) {
            async let recover = AppModel.buildRecover(input)
            async let fuel = Sections.fuelOn(input.records) ? AppModel.buildFuel(input) : nil
            async let week = AppModel.buildTrainWeek(input)
            return await FrontPage(day: input.day, records: input.records, recover: recover, fuel: fuel, week: week, begun: begun)
        }.value
    }
    /// The morning's Sleep screen, when it is still to be seen today.
    func sleepMomentNow() async -> Bool {
        guard Moment.due(day: day, records: records) == .sleep else { return false }
        let input = momentInputs()
        guard let made = await Task.detached(priority: .userInitiated, operation: { Moment(sleep: Self.buildRecover(input)) }).value, tab == .train, moment == nil else { return false }
        write([Moment.seen(.sleep, day: day, records: records)], quiet: true)
        moment = made
        return true
    }
}
