import SwiftUI
import AppCore

/* Train › Week: the week’s sessions as cards, swiped side by side, today’s in the middle. The
   days sit as a list under them (WeekList), which is where a day is changed or traded. */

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
        // An old record with no time has no page: its day's options.
        case .done: if let t = c.timestamp { app.pushTrack("workout:\(c.date):\(t)") } else { app.trainSheet = .dayOptions(c.date) }
        case .now: if let s = c.slot { app.openLog(date: c.date, slot: s) }
        case .ahead, .missed: app.trainSheet = .dayOptions(c.date)
        }
    }
}
