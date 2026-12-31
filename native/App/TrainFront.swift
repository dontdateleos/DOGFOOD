import SwiftUI
import AppCore

/* TRAIN'S FIRST SCREEN (AppCore FrontPage): white, soft grey at the top. One headline, a figure dark at the
   head and going to mist, four numbers each with a dot on the part of the body it is about and a word for
   how it is going, the day's session with its button, and the seven days. The figure is the man's or the
   woman's, from Settings › Body metrics; until that is answered it asks. The pictures (Resources/Body) are
   drawn by tools/body. Laid out to the point, so it stays at the default text size (VoiceOver reads it). */

/// The ground behind Train, as tall as the screen: it stays put while the page scrolls over it.
struct TrainGround: View {
    let mode: StudioMode
    var body: some View {
        LinearGradient(stops: mode == .white
            ? [.init(color: Theme.trainTop(.white), location: 0), .init(color: Color(hex: 0xF6F6F5), location: 0.22), .init(color: Color(hex: 0xFDFDFC), location: 0.48)]
            : [.init(color: Theme.trainTop(.black), location: 0), .init(color: Color(hex: 0x111111), location: 0.45), .init(color: Color(hex: 0x0B0B0B), location: 1)],
            startPoint: .top, endPoint: .bottom)
    }
}

/// The top of that ground as a strip over the page, so nothing scrolls under the clock and no edge shows.
struct TrainGroundStrip: View {
    let mode: StudioMode, height: CGFloat, screen: CGFloat
    var body: some View {
        Color.clear.frame(height: max(0, height)).frame(maxWidth: .infinity)
            .overlay(alignment: .top) { TrainGround(mode: mode).frame(height: screen) }.clipped()
            .allowsHitTesting(false).accessibilityHidden(true)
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
struct StandingWord: View {
    let standing: Standing
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(standing.level.color).frame(width: 6, height: 6)
            Text(standing.word).studio(12, 500).lineLimit(1)
        }
    }
}

struct TrainFigure: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let theme: Theme
    let page: FrontPage?
    @State private var shown = false
    /// The space the owner's drawing gives it, which everything here is placed on.
    static let drawn = CGSize(width: 390, height: 440)

    private struct Place { var right: Bool, y: CGFloat }
    private static let places: [FrontPage.Part: Place] = [
        .charge: Place(right: false, y: 179), .sleep: Place(right: true, y: 111),
        .sessions: Place(right: false, y: 363), .heart: Place(right: true, y: 363)]
    private struct Art { var picture: CGRect, dots: [FrontPage.Part: CGPoint] }
    private static let man = Art(picture: CGRect(x: -85, y: 75, width: 546, height: 546),
                                  dots: [.sleep: CGPoint(x: 237, y: 171), .heart: CGPoint(x: 241, y: 331), .sessions: CGPoint(x: 123, y: 319)])
    private static let woman = Art(picture: CGRect(x: -68, y: 69, width: 504, height: 581),
                                    dots: [.sleep: CGPoint(x: 238, y: 159), .heart: CGPoint(x: 236, y: 325), .sessions: CGPoint(x: 142, y: 309)])

    /// Food stands in where there is no heart rate to show (Recover is off, or nothing worn).
    private var numbers: [(n: FrontPage.Number, at: Place)] {
        (page?.numbers ?? []).compactMap { n in
            let slot = n.part == .fuel && page?.number(.heart) == nil ? .heart : n.part
            return Self.places[slot].map { (n: n, at: $0) }
        }
    }

    var body: some View {
        let who = FrontPage.body(app.records), b = who == "female" ? Self.woman : Self.man
        ZStack(alignment: .topLeading) {
            if let i = UIImage(named: "front-\(who ?? "male")-\(theme.mode.rawValue)") {
                Image(uiImage: i).resizable().frame(width: b.picture.width, height: b.picture.height).offset(x: b.picture.minX, y: b.picture.minY)
                    .opacity(shown ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            // A line each: Text's own line spacing can't go under the font's.
            VStack(alignment: .leading, spacing: -8) {
                ForEach(headline, id: \.self) { Text($0).studio(headline.count > 1 ? 42 : 38, 300, tracking: -1.9).lineLimit(1) }
            }
            .foregroundStyle(theme.ink).offset(x: gutter + 2, y: 53)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
            .accessibilityLabel((page?.title ?? "").replacingOccurrences(of: "\n", with: " "))
            ForEach(numbers, id: \.n.part) { n, p in
                if let d = b.dots[n.part] { BodyDot().position(d).opacity(shown ? 1 : 0) }
                number(n, p)
            }
            if who == nil { ask.frame(width: Self.drawn.width).offset(y: 440) }
        }
        .frame(width: Self.drawn.width, height: Self.drawn.height, alignment: .topLeading)
        .onAppear { if reduce || MotionShots.still { shown = true } else { withAnimation(.easeOut(duration: 0.7)) { shown = true } } }
    }

    /// Two rows beside the head; one over it when the second would run into it ("Good afternoon").
    private var headline: [String] {
        let rows = (page?.title ?? " ").components(separatedBy: "\n")
        guard rows.count > 1, let f = UIFont(name: "Inter-Light", size: 42) else { return rows }
        let wide = (rows[1] as NSString).size(withAttributes: [.font: f, .kern: -1.9]).width
        return wide > 128 ? [rows.joined(separator: " ")] : rows
    }

    private func number(_ n: FrontPage.Number, _ p: Place) -> some View {
        Button { open(n.part) } label: {
            VStack(alignment: p.right ? .trailing : .leading, spacing: 3) {
                Text(n.figure).studio(26, 300, tracking: -0.8).monospacedDigit()
                Text(n.label).studio(12, 500).foregroundStyle(theme.ink.opacity(0.72))
                if let s = n.standing { StandingWord(standing: s).padding(.top, 5) }
            }
            .foregroundStyle(theme.ink).tapArea(8)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(n.spoken, n.standing?.word))
        .accessibilityHint(n.part == .sessions ? "Opens this week and history" : n.part == .fuel ? "Opens Fuel" : "Opens Recover")
        .accessibilityIdentifier("front-" + n.part.rawValue)
        .frame(width: Self.drawn.width - (gutter + 4) * 2, alignment: p.right ? .trailing : .leading)
        .offset(x: gutter + 4, y: p.y)
    }

    private func open(_ p: FrontPage.Part) {
        Haptics.play(.tap)
        switch p {
        // The morning's Sleep screen where it is still to come.
        case .sleep: Task { if await !app.sleepMomentNow() { app.switchTab(.recover) } }
        case .charge, .heart: app.switchTab(.recover)
        case .sessions: app.switchTab(.track); app.pushTrack("week")
        case .fuel: app.switchTab(.fuel)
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

/// The dot on the body: a small soft yellow light, the same on every part. It says where, never how well.
struct BodyDot: View {
    private static let base = Color(hex: 0xF2D400), core = Color(hex: 0xFFF25C)
    private static func fade(_ c: Color, _ s: [(CGFloat, Double)]) -> Gradient { Gradient(stops: s.map { .init(color: c.opacity($0.1), location: $0.0) }) }
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(gradient: Self.fade(Self.base, [(0, 0.85), (0.25, 0.72), (0.45, 0.42), (0.65, 0.17), (0.82, 0.05), (1, 0)]),
                                         center: .center, startRadius: 0, endRadius: 12)).frame(width: 24, height: 24)
            Circle().fill(RadialGradient(gradient: Self.fade(Self.core, [(0, 1), (0.3, 0.95), (0.55, 0.6), (0.78, 0.2), (1, 0)]),
                                         center: .center, startRadius: 0, endRadius: 6.4)).frame(width: 12.8, height: 12.8)
        }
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
