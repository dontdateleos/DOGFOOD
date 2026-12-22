import SwiftUI
import AppCore

/* Sessions as cards: the week's, swiped side by side (Train › Week); the last three stacked
   (Progress › History); and the block as a ring of numbered sessions (Plan › Block). Plain
   tiles, the one that matters now in ink (Theme.card). */

/// One session of the week: its number in the corner, the day, a big light title, the figures, then
/// what a tap does under a dashed line.
private struct WeekCard: View {
    let card: TrainWeek.Session
    let number: Int
    let theme: Theme
    let lead: Bool
    static let size = CGSize(width: 250, height: 316)

    private var action: String {
        switch card.state {
        case .done: return "DONE"
        case .now: return "START"
        case .ahead: return "CHANGE"
        case .missed: return "MISSED"
        }
    }

    var body: some View {
        let c = theme.card(lead: lead)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(String(format: "%02d", number)).studio(17, 500).padding(.leading, 16).padding(.top, 11)
                Spacer()
                Text(card.day).studio(12, 500, tracking: 1.44).padding(.top, 13).padding(.trailing, 16)
            }
            Text(card.title).studio(42, 300, tracking: -2).lineLimit(3).minimumScaleFactor(0.6)
                .lineSpacing(-6).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.top, 20)
            Spacer(minLength: 8)
            HStack {
                Text(card.left).studio(15, 500)
                Spacer()
                Text(card.right).studio(15, 500)
            }
            .padding(.horizontal, 16).padding(.bottom, 16)
            Dashes().stroke(c.words.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
            HStack {
                Text(action).studio(12, 500, tracking: 1.44)
                Spacer()
                Group {
                    if card.state == .done { TickMark().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)) }
                    else { ForwardChevron().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)) }
                }
                .frame(width: 13, height: 13).frame(width: 24, height: 24)
                .overlay(Circle().strokeBorder(c.words, lineWidth: 1.2))
            }
            .padding(.horizontal, 16).frame(height: 54)
        }
        .foregroundStyle(c.words)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(c.ground)
        .contentShape(Rectangle())
    }
}

private struct Dashes: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

/// The week's cards: the open one in the middle, its neighbours a little smaller at the edges.
/// The tab swipe keeps off them (AppModel.weekSwipe).
struct WeekCards: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    @Environment(\.accessibilityReduceMotion) private var reduce
    let week: TrainWeek
    let theme: Theme
    @State private var place: CGRect = .zero

    var body: some View {
        GeometryReader { geo in
          ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(week.cards.indices, id: \.self) { i in
                        let c = week.cards[i]
                        Button { open(c) } label: { WeekCard(card: c, number: i + 1, theme: theme, lead: i == week.openCard) }
                            .buttonStyle(.studio)
                            .scrollTransition(.interactive, axis: .horizontal) { v, phase in
                                v.scaleEffect(reduce ? 1 : 1 - 0.12 * min(1, abs(phase.value)))
                            }
                            .accessibilityLabel(voice("Session \(i + 1) of \(week.cards.count)", c.day.capitalized, c.title, c.left, c.right, Self.spoken(c.state)))
                            .id(i)
                    }
                }
                .scrollTargetLayout()
            }
            // As content margins, not padding: a card snaps to the middle, not to the row's edge.
            .contentMargins(.horizontal, max(gutter, (geo.size.width - WeekCard.size.width) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            // Opens on today's card: once laid out, and again if a session is logged or moved.
            .task(id: week.openCard) {
                proxy.scrollTo(week.openCard, anchor: .center)
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(week.openCard, anchor: .center)
            }
          }
        }
        .frame(height: WeekCard.size.height)
        // Laid out to the point: stays at the default text size (VoiceOver reads it).
        .dynamicTypeSize(.large)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; if !peek { app.weekSwipe = $0 } }
        .onChange(of: peek) { app.weekSwipe = peek ? nil : place }
        .onDisappear { app.weekSwipe = nil }
    }

    private static func spoken(_ s: TrainWeek.Session.State) -> String {
        switch s {
        case .done: return "done, opens it"
        case .now: return "today, starts it"
        case .ahead: return "planned, change the day"
        case .missed: return "missed, change the day"
        }
    }

    private func open(_ c: TrainWeek.Session) {
        Haptics.play(.tap)
        switch c.state {
        case .done: if let t = c.timestamp { app.pushTrack("workout:\(c.date):\(t)") }
        case .now: if let s = c.slot { app.openLog(date: c.date, slot: s) }
        case .ahead, .missed: app.trainSheet = .dayOptions(c.date)
        }
    }
}

/// The three latest sessions as a stack: the newest in front, the two before it showing their tops.
struct SessionStack: View {
    @Environment(AppModel.self) private var app
    let recent: [TrackHistory.Workout]
    let prs: [TrackHistory.PR]
    let theme: Theme
    private let step: CGFloat = 38, tall: CGFloat = 216

    var body: some View {
        let n = recent.count
        ZStack(alignment: .top) {
            ForEach(Array(recent.enumerated().reversed()), id: \.offset) { i, w in
                Button { app.pushTrack("workout:\(w.date):\(w.timestamp)") } label: { card(w, front: i == 0) }
                    .buttonStyle(.studio)
                    .padding(.horizontal, CGFloat(i) * 15)
                    .padding(.top, CGFloat(n - 1 - i) * step)
                    .accessibilityLabel(voice(w.name, w.sub))
                    .accessibilitySortPriority(Double(n - i))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .dynamicTypeSize(.large)
    }

    private func card(_ w: TrackHistory.Workout, front: Bool) -> some View {
        let c = theme.card(lead: front)
        let parts = w.sub.components(separatedBy: " \u{00B7} ")
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text((parts.first ?? "").uppercased()).studio(11, 500, tracking: 1.1)
                Spacer()
                Text((front ? w.type : w.name).uppercased()).studio(11, 500, tracking: 1.1).lineLimit(1)
            }
            .frame(height: step)
            if front {
                Text(w.name).studio(58, 300, tracking: -2.9).lineLimit(1).minimumScaleFactor(0.5).padding(.leading, -2).padding(.top, 14)
                Spacer(minLength: 4)
                Text(parts.dropFirst().joined(separator: " \u{00B7} ")).studio(14, 500)
                if let p = prs.first(where: { $0.date == w.date }), w.type == "strength" {
                    Text("New best: " + p.name).studio(14, 500).lineLimit(1).padding(.top, 5)
                }
            } else { Spacer(minLength: 0) }
        }
        .foregroundStyle(c.words)
        .padding(.horizontal, 18).padding(.bottom, front ? 20 : 0)
        .frame(maxWidth: .infinity).frame(height: front ? tall : 100, alignment: .top)
        .background {
            let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
            shape.fill(c.ground).overlay { if !front { shape.strokeBorder(theme.line, lineWidth: 1) } }
        }
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

/// The block's sessions round a ring: done filled, the next one outlined with a tick at the rim,
/// the rest faint; a dotted rim outside, the count in the middle.
struct BlockRingView: View {
    let ring: BlockRing
    let theme: Theme
    /// The page's ground, for the numbers on filled circles.
    let ground: Color

    var body: some View {
        let n = ring.marks.count
        ZStack {
            Canvas { g, size in
                let mid = CGPoint(x: size.width / 2, y: size.height / 2), R = size.width / 2
                func at(_ turn: Double, _ r: CGFloat) -> CGPoint {
                    CGPoint(x: mid.x + r * CGFloat(sin(turn * 2 * .pi)), y: mid.y - r * CGFloat(cos(turn * 2 * .pi)))
                }
                for k in 0..<64 {
                    let p = at(Double(k) / 64, R - 4)
                    g.fill(Path(ellipseIn: CGRect(x: p.x - 1.3, y: p.y - 1.3, width: 2.6, height: 2.6)), with: .color(theme.ink))
                }
                let track = R - 38
                // As big as fit side by side; too small for a number past about 30.
                let r = min(18, track * CGFloat(sin(.pi / Double(max(n, 4)))) * 0.86)
                for (k, m) in ring.marks.enumerated() {
                    let turn = Double(k) / Double(max(n, 1)), p = at(turn, track)
                    let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                    let words: Color
                    switch m {
                    case .done:
                        g.fill(dot, with: .color(theme.ink)); words = ground
                    case .next:
                        g.stroke(dot, with: .color(theme.ink), lineWidth: 2); words = theme.ink
                        var rim = Path(); rim.move(to: at(turn, R - 13)); rim.addLine(to: at(turn, R))
                        g.stroke(rim, with: .color(theme.ink), lineWidth: 3)
                    case .missed:
                        g.stroke(dot, with: .color(theme.ink.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [3, 3])); words = theme.ink.opacity(0.62)
                    case .ahead, .open:
                        g.stroke(dot, with: .color(theme.ink.opacity(0.45)), lineWidth: 1); words = theme.ink.opacity(0.62)
                    }
                    if r >= 11 {
                        g.draw(Text(String(format: "%02d", k + 1)).font(.custom("Inter-Medium", fixedSize: r * 0.7)).foregroundColor(words), at: p)
                    }
                }
            }
            VStack(spacing: 6) {
                Text("\(ring.done)/\(n)").studio(58, 300, tracking: -2.9).foregroundStyle(theme.ink)
                Text("SESSIONS DONE").studio(12, 500, tracking: 1.44).foregroundStyle(theme.ink)
            }
            .dynamicTypeSize(.large)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ring.done) of \(n) sessions of this block done")
    }
}
