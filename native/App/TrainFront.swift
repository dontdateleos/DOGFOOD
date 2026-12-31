import SwiftUI
import AppCore

/* TRAIN'S FIRST SCREEN (AppCore FrontPage), everything at a glance: one headline, a figure dark at the head and
   going to mist with four numbers beside it, each level with its yellow dot on the body, four more in a row under
   it, the day's session with its button, and the seven days. In White the page is white behind the figure and black
   from the row down (Wash.swift), so what is down there is drawn in `theme.low`. The figure is the man's or the
   woman's, from Settings › Body metrics; until that is answered it asks. The pictures (Resources/Body) are drawn by
   tools/body. Laid out to the point, so it stays at the default text size (VoiceOver reads it). */

/// The ground behind Train in Studio Black, as tall as the screen: it stays put while the page scrolls over it.
struct TrainGround: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Theme.trainTop, location: 0), .init(color: Color(hex: 0x111111), location: 0.45), .init(color: Color(hex: 0x0B0B0B), location: 1)],
                       startPoint: .top, endPoint: .bottom)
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
    @State private var shown = false
    /// The space the owner's drawing gives it, which everything here is placed on. The figure's foot fades out over the row.
    static let drawn = CGSize(width: 390, height: 467)
    /// Where each number beside the figure starts, down the drawing, and which side it is on.
    static let places: [(part: FrontPage.Part, y: CGFloat, right: Bool)] = [(.charge, 184, false), (.sleep, 121, true), (.sessions, 286, false), (.heart, 286, true)]

    private struct Art { var picture: CGRect, dots: [FrontPage.Part: CGPoint] }
    private static let man = Art(picture: CGRect(x: -57, y: 51, width: 491, height: 491),
                                 dots: [.charge: CGPoint(x: 192, y: 199), .sleep: CGPoint(x: 238, y: 136), .sessions: CGPoint(x: 140, y: 301), .heart: CGPoint(x: 228, y: 301)])
    private static let woman = Art(picture: CGRect(x: -34, y: 49, width: 443.5, height: 511),
                                   dots: [.charge: CGPoint(x: 192, y: 199), .sleep: CGPoint(x: 238, y: 133), .sessions: CGPoint(x: 152, y: 301), .heart: CGPoint(x: 230, y: 301)])

    var body: some View {
        let who = FrontPage.body(app.records), b = who == "female" ? Self.woman : Self.man
        let k = scale, left = (width - Self.drawn.width * k) / 2, words = min(1.1, max(0.85, k))
        ZStack(alignment: .topLeading) {
            Color.clear
            if let i = UIImage(named: "front-\(who ?? "male")-\(theme.mode.rawValue)") {
                Image(uiImage: i).resizable().frame(width: b.picture.width * k, height: b.picture.height * k)
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.56), .init(color: .clear, location: 0.82)], startPoint: .top, endPoint: .bottom) }
                    .offset(x: left + b.picture.minX * k, y: b.picture.minY * k)
                    // The picture is wider than the phone: held to it, or it would push what is on the right off the side.
                    .frame(width: width, height: Self.drawn.height * k, alignment: .topLeading)
                    .opacity(shown ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            // A line each: Text's own line spacing can't go under the font's.
            let rows = (page?.title ?? " ").components(separatedBy: "\n"), size = Self.size(rows)
            VStack(alignment: .leading, spacing: -8 * size / 42) {
                ForEach(rows, id: \.self) { Text($0).studio(size, 300, tracking: -0.045 * size).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(theme.ink).scaleEffect(words, anchor: .topLeading).offset(x: gutter, y: 53 * k)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
            .accessibilityLabel((page?.title ?? "").replacingOccurrences(of: "\n", with: " "))
            ForEach(Self.places, id: \.part) { p in
                if let n = page?.number(p.part) {
                    if let d = b.dots[p.part] { BodyDot().position(x: left + d.x * k, y: d.y * k).opacity(shown ? 1 : 0) }
                    FrontStat(number: n, theme: theme, size: 26, trailing: p.right)
                        .scaleEffect(words, anchor: p.right ? .topTrailing : .topLeading)
                        .frame(maxWidth: .infinity, alignment: p.right ? .trailing : .leading)
                        .padding(.horizontal, gutter + 2)
                        .offset(y: p.y * k)
                }
            }
        }
        .frame(width: width, height: Self.drawn.height * k, alignment: .topLeading)
        .onAppear { if reduce || MotionShots.still { shown = true } else { withAnimation(.easeOut(duration: 0.7)) { shown = true } } }
    }

    /// As large as leaves the back of the head clear: 42, less for a long word ("afternoon").
    private static func size(_ rows: [String]) -> CGFloat {
        guard let f = UIFont(name: "Inter-Light", size: 42) else { return 42 }
        let wide = rows.map { ($0 as NSString).size(withAttributes: [.font: f, .kern: -1.9]).width }.max() ?? 0
        return wide > 134 ? max(28, 42 * 134 / wide) : 42
    }
}

/// A number, what it is, and a word for how it is going; a tap opens where it lives.
struct FrontStat: View {
    @Environment(AppModel.self) private var app
    let number: FrontPage.Number
    let theme: Theme
    let size: CGFloat
    var trailing = false
    var body: some View {
        let n = number
        Button { open(n.part) } label: {
            VStack(alignment: trailing ? .trailing : .leading, spacing: 3) {
                Text(n.figure).studio(size, 300, tracking: -0.03 * size).monospacedDigit().lineLimit(1)
                Text(n.label).studio(12, 500).foregroundStyle(theme.ink.opacity(0.72)).lineLimit(1)
                if let s = n.standing { StandingWord(standing: s).padding(.top, 5) }
            }
            .fixedSize()
            .foregroundStyle(theme.ink).tapArea(8)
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

/// The row under the figure: food, water and weight. Until male or female has been answered, that is asked here.
struct TrainNumbers: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    let page: FrontPage?
    /// Whether there is anything to give the room to.
    static func any(_ page: FrontPage?, _ app: AppModel) -> Bool { page == nil || FrontPage.body(app.records) == nil || !page!.row(FrontPage.under).isEmpty }

    var body: some View {
        if FrontPage.body(app.records) == nil { ask.frame(maxWidth: .infinity) } else {
            let all = page?.row(FrontPage.under) ?? []
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(all.enumerated()), id: \.element.part) { i, n in
                    if i > 0 { Spacer(minLength: 0) }
                    FrontStat(number: n, theme: theme, size: 21, trailing: i == all.count - 1 && i > 0)
                }
            }
            .padding(.horizontal, gutter + 2)
        }
    }

    /// Asked once: the answer is the one in Settings.
    private var ask: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach([("male", "Male"), ("female", "Female")], id: \.0) { v, word in
                    Button { Haptics.play(.tap); app.write([(FrontPage.bodyKey, .string(v))]) } label: {
                        Text(word).studio(13, 500).foregroundStyle(theme.paper).padding(.horizontal, 20).frame(height: 44).background(Capsule().fill(theme.ink))
                    }
                    .buttonStyle(.studioPill)
                }
            }
            Text("Sets this figure, your calories and your strength score.").studio(12, 500).foregroundStyle(theme.ink)
        }
    }
}

/// The contour lines behind Train's first screen: under the figure, gone by the row, and clear of every word.
struct TrainLines: View {
    @Environment(AppModel.self) private var app
    let theme: Theme, inset: CGFloat, width: CGFloat, scale: CGFloat
    var body: some View {
        let mode = ContourRules.mode(app.records.string("studio:contours")), tall = inset + TrainFigure.drawn.height * scale
        if mode != "off" {
            ContourLayer(theme: theme, seed: ContourRules.seed("train"), amp: app.contourAmp, mode: mode, opacity: mode == "subtle" ? 0.1 : 0.2)
                .frame(width: width, height: tall)
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                        .overlay(alignment: .topLeading) {
                            ZStack(alignment: .topLeading) {
                                hole(CGRect(x: 10, y: inset + 5, width: 120, height: 34))
                                hole(CGRect(x: 6, y: inset + 47 * scale, width: 160, height: 96))
                                ForEach(TrainFigure.places, id: \.part) { p in
                                    hole(CGRect(x: p.right ? width - 100 : 12, y: inset + p.y * scale + 2, width: 88, height: 64))
                                }
                            }
                            .blur(radius: 9).blendMode(.destinationOut)
                        }
                        .compositingGroup()
                }
                .launchIn(.lines)
                .offset(y: -inset)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    private func hole(_ r: CGRect) -> some View { RoundedRectangle(cornerRadius: 16).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
}

/// The dot on the body: one flat yellow, the same on every part. It says where, never how well. No glow:
/// over the dark body it went olive and blurred the dot.
struct BodyDot: View {
    var body: some View {
        Circle().fill(Color(hex: 0xFFD60A)).frame(width: 9, height: 9)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension AppModel {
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
