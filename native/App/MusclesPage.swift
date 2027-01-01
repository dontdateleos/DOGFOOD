import SwiftUI
import AppCore
import Engine

/* PROGRESS, MUSCLES (owner, 1 January 2027): the body is the page. How many muscles are on target, the app's own
   figure with each muscle as bright as its week's sets are near its range, three of them named beside it, and the
   one most behind. The body turns under a finger; a muscle tapped, on it or by name, opens in the picture's place
   with the lifts that made its sets. Under it "All muscles" opens the whole list (MusclesView) in place. The words
   come from AppCore's MusclesBody, the drawing from BodyTurner. Laid out to the point, so the picture's words stay
   at the default text size (VoiceOver reads them); the list follows the phone's. */
struct MusclesPage<Left: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let m: MusclesScreen
    let theme: Theme
    let topInset: CGFloat
    /// Brings the list up once it is open, or the top back.
    let scroll: (String) -> Void
    @ViewBuilder let left: () -> Left
    @State private var angle = BodyStand.start
    /// The muscle opened in the picture's place.
    @State private var open: String? = nil
    @State private var all = false

    private var tall: CGFloat { max(640 - app.tipRoom(.track), UIScreen.main.bounds.height - topInset - 66 - app.tipRoom(.track)) }
    /// The row at the foot of the first screen.
    private let rowHeight: CGFloat = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(theme: theme.on(.track), tab: .track, height: 46) { left() }
                if let o = open.flatMap({ m.opened($0) }) { one(o).transition(.opacity) } else { whole.transition(.opacity) }
            }
            .frame(maxWidth: .infinity, minHeight: tall - rowHeight, alignment: .topLeading)
            .dynamicTypeSize(.large)
            .tabBand(theme, .track, inset: topInset)
            allRow.id("muscles-all")
            if all {
                MusclesView(m: m).transition(.opacity)
                guideRow("Body guide", area: nil).padding(.top, 24)
            }
        }
        .onAppear {
            switch MotionShots.screen {
            case "musclesopen": open = m.beside.first { !$0.lifts.isEmpty }?.area ?? m.rows.first { !$0.lifts.isEmpty }?.area
            case "musclesshort": open = m.shortest?.row.area
            case "musclesall": all = true
            case "musclesback": angle = 180
            default: break
            }
        }
    }

    private func look(_ levels: [String: Double], frame: BodyStand.Frame = .whole, mark: String? = nil) -> BodyLook {
        BodyLook(woman: FrontPage.body(app.records) == "female", black: theme.mode == .black, frame: frame, levels: levels, mark: mark)
    }

    private func show(_ area: String?) {
        if reduce || MotionShots.still { open = area } else { withAnimation(Motion.collapse.calm) { open = area } }
        scroll("track-top")
    }

    // MARK: the whole body

    private var whole: some View {
        let rows = m.front.title.components(separatedBy: "\n")
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: -8) {
                ForEach(rows, id: \.self) { Text($0).studio(42, 300, tracking: -1.9).lineLimit(1) }
            }
            .foregroundStyle(theme.on(.track).ink).padding(.horizontal, gutter).padding(.top, 5)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
            .accessibilityLabel("Muscles, the last 7 days. " + rows.joined(separator: " "))
            .heroIntro(1)
            GeometryReader { g in stage(g.size) }
                .frame(maxHeight: .infinity).padding(.top, 8).heroIntro(2)
        }
        // A fixed height here: the body takes what the headline leaves.
        .frame(height: tall - rowHeight - 46, alignment: .top)
    }

    private func stage(_ s: CGSize) -> some View {
        // The picture is as wide as the body with its arms, held to the right of the words.
        let f = BodyStand.Frame.whole, high = s.height - 8, wide = high * CGFloat(f.width / f.height)
        // The three named beside it are buttons already.
        let named = Set(m.beside.map(\.area)), places = m.places.filter { !named.contains($0.area) }
        return ZStack(alignment: .topLeading) {
            words.frame(width: max(0, s.width - gutter), height: s.height - 12, alignment: .topLeading).padding(.leading, gutter + 2).padding(.top, 12)
            BodyTurner(look: look(m.levels), angle: $angle, places: places) { show($0) }
                .frame(width: wide, height: high)
                .offset(x: max(s.width * 0.40, s.width - wide * 0.94 - 4))
        }
        .frame(width: s.width, height: s.height, alignment: .topLeading)
    }

    /// Three muscles by name, the one most behind, and how the picture works.
    private var words: some View {
        let foot = m.foot
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(m.beside, id: \.area) { r in
                Button { show(r.area) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.sets).studio(30, 300, tracking: -0.9).lineLimit(1)
                        Text(MusclesScreen.plain(r.name)).urbanist(14).lineLimit(1)
                        if let range = MusclesScreen.range(r) { Text(range).studio(12, 500).opacity(0.78).lineLimit(1) }
                    }
                    .fixedSize().contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel(voice(MusclesScreen.plain(r.name), r.sets + (r.setsValue == 1 ? " set" : " sets"), MusclesScreen.range(r).map { "range " + $0 }))
                .accessibilityIdentifier("muscle-" + r.area)
                .padding(.bottom, 20)
            }
            Spacer(minLength: 0)
            if let a = foot.area {
                Button { show(a) } label: { footWords(foot.kicker, foot.title, foot.line) }
                    .buttonStyle(.studio)
                    .accessibilityLabel(voice(foot.kicker, foot.title, foot.line))
                    .accessibilityIdentifier("muscle-short")
            } else if m.beside.isEmpty {
                // Nothing logged: one plain line, the headline has said the rest.
                Text(foot.line).studio(15, 500).lineSpacing(3).fixedSize(horizontal: false, vertical: true).frame(width: 136, alignment: .leading)
            } else {
                footWords(foot.kicker, foot.title, foot.line).accessibilityElement(children: .combine)
            }
            Text("Drag to turn.\nTap a muscle.").studio(13, 500).opacity(0.78).fixedSize(horizontal: false, vertical: true)
                .frame(width: 110, alignment: .leading)
                .accessibilityHidden(true)
                .padding(.top, 20).padding(.bottom, 14)
        }
        .foregroundStyle(theme.ink)
    }

    private func footWords(_ kicker: String, _ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(kicker).studio(13, 500).opacity(0.78)
            Text(title).studio(32, 300, tracking: -1.2).lineLimit(1).minimumScaleFactor(0.7)
            Text(line).studio(13, 500).opacity(0.78).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 148, alignment: .leading).contentShape(Rectangle())
    }

    // MARK: one muscle

    private func one(_ o: MusclesScreen.Opened) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            oneTop(o)
            OneMuscleBody(look: look(m.levels.filter { $0.key == o.area }, frame: .close(o.area, across: 1.16), mark: o.area), area: o.area) { show($0) }
                .id(o.area)
                .frame(height: 290).frame(maxWidth: .infinity)
                .padding(.top, 14)
            if let b = o.band { RangeBar(theme: theme, band: b, mark: o.mark, low: o.low, high: o.high, spoken: o.spokenBar).padding(.horizontal, gutter + 2).padding(.top, 16) }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(o.lifts, id: \.key) { l in liftRow(l) }
                if o.lifts.isEmpty, let why = o.why {
                    Text(why).studio(14, 500).lineSpacing(3).foregroundStyle(theme.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, gutter + 2).padding(.bottom, 18)
                }
            }
            .padding(.top, 18)
            guideRow("How to train it", area: o.area)
        }
        .padding(.bottom, 10)
        .foregroundStyle(theme.ink)
    }

    private func oneTop(_ o: MusclesScreen.Opened) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(o.title).studio(42, 300, tracking: -1.9).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { show(nil) } label: { Text("BACK").studio(11, 500, tracking: 0.99).underline().padding(.leading, 20).tapArea(16) }
                    .buttonStyle(.studio).accessibilityLabel("Back")
            }
            Text(o.line).studio(14, 500).opacity(0.94).fixedSize(horizontal: false, vertical: true).padding(.leading, 2)
        }
        .foregroundStyle(theme.on(.track).ink).padding(.horizontal, gutter).padding(.top, 5)
    }

    /// A lift and the sets it gave; a tap opens the lift.
    private func liftRow(_ l: MusclesScreen.Lift) -> some View {
        Button { app.pushTrack("lift:\(l.key)|\(l.name)") } label: {
            HStack(spacing: 8) {
                Text(Words.sentence(l.name)).studio(16, 500).lineLimit(1)
                Spacer(minLength: 8)
                Text(l.sets).studio(14, 500).opacity(0.78)
                RowChevron(theme: theme).scaleEffect(0.8)
            }
            .foregroundStyle(theme.ink).frame(height: 47).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .overlay(alignment: .top) { hair }
        .padding(.horizontal, gutter + 2)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(l.name + ", " + l.sets).accessibilityHint("Opens the lift")
        .accessibilityAction { app.pushTrack("lift:\(l.key)|\(l.name)") }
    }

    private var hair: some View { Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1) }

    /// Plan's Body guide, at this muscle or at its list.
    private func guideRow(_ title: String, area: String?) -> some View {
        Button { app.guideArea = area; app.switchTab(.build); app.buildPage = .guide } label: {
            HStack(spacing: 8) {
                Text(title).studio(16, 500)
                Spacer(minLength: 8)
                RowChevron(theme: theme).scaleEffect(0.8)
            }
            .foregroundStyle(theme.ink).frame(minHeight: 47).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .overlay(alignment: .top) { hair }
        .padding(.horizontal, gutter + 2)
        .accessibilityLabel(title).accessibilityHint("Opens the Body guide")
    }

    // MARK: all of them

    private var allRow: some View {
        Button { toggleAll() } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("All muscles").studio(16, 500)
                    Text(m.allLine).studio(13, 500).opacity(0.72)
                }
                Spacer(minLength: 8)
                RowChevron(theme: theme).rotationEffect(.degrees(all ? -90 : 90))
            }
            .foregroundStyle(theme.ink).frame(minHeight: rowHeight - 1).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .overlay(alignment: .top) { hair }
        .padding(.horizontal, gutter + 2)
        .accessibilityLabel(voice("All muscles", m.allLine)).accessibilityValue(all ? "Open" : "Closed")
    }

    private func toggleAll() {
        let on = !all
        if reduce { all = on } else { withAnimation(Motion.collapse.calm) { all = on } }
        if on { Task { @MainActor in try? await Task.sleep(nanoseconds: 60_000_000); scroll("muscles-all") } }
    }
}

/// One muscle close up, from the side it is best seen; it still turns, and another tapped on it opens that one.
private struct OneMuscleBody: View {
    let look: BodyLook
    let area: String
    let tap: (String) -> Void
    @State private var angle: Double
    init(look: BodyLook, area: String, tap: @escaping (String) -> Void) {
        self.look = look; self.area = area; self.tap = tap
        _angle = State(initialValue: BodyStand.side(area))
    }
    var body: some View {
        GeometryReader { g in
            // The body goes on past the picture: it melts there, at the foot, and at the top lower down the body.
            let f = look.frame, top = f.middle + f.height / 2 < 1, foot = f.middle - f.height / 2 > 0
            BodyTurner(look: look, angle: $angle) { if $0 != area { tap($0) } }
                .frame(width: g.size.height * CGFloat(f.width / f.height), height: g.size.height)
                .frame(maxWidth: .infinity)
                .mask {
                    LinearGradient(stops: [.init(color: top ? .clear : .black, location: 0), .init(color: .black, location: 0.16),
                                           .init(color: .black, location: 0.8), .init(color: foot ? .clear : .black, location: 1)], startPoint: .top, endPoint: .bottom)
                }
        }
    }
}

/// Where the week stands against its range: the range a darker stretch, now a line across it.
private struct RangeBar: View {
    let theme: Theme
    let band: ClosedRange<Double>, mark: Double
    let low: String, high: String
    let spoken: String
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, a = w * band.lowerBound, b = w * band.upperBound
            ZStack(alignment: .topLeading) {
                Capsule().fill(theme.ink.opacity(0.16)).frame(width: w, height: 6).offset(y: 8)
                Rectangle().fill(theme.ink.opacity(0.36)).frame(width: max(2, b - a), height: 6).offset(x: a, y: 8)
                Capsule().fill(theme.ink).frame(width: 3, height: 22).offset(x: min(w - 3, max(0, w * mark - 1.5)))
                Text(low).studio(12, 500).opacity(0.78).position(x: a, y: 34)
                Text(high).studio(12, 500).opacity(0.78).position(x: b, y: 34)
            }
            .foregroundStyle(theme.ink)
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
}
