import SwiftUI
import AppCore

/* Train › Today: a card each for Strength, Cardio and Mobility, today's planned one first and in
   ink, swiped sideways like the week's. A tap starts that session (or goes back into it, or opens
   it once logged). The card in front is the session on the colour above. The largest text sizes
   keep the pills and the plain list (TrainView). */
struct TodayCards: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let cards: [TodayCard]
    /// The kind on the colour above (Today.sessionType).
    let type: String
    let theme: Theme
    @State private var at: String?
    @State private var place: CGRect = .zero

    private static let gap: CGFloat = 12, sliver: CGFloat = 26, height: CGFloat = 304

    init(cards: [TodayCard], type: String, theme: Theme) {
        self.cards = cards; self.type = type; self.theme = theme
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(200, geo.size.width - 2 * gutter - Self.sliver)
            ScrollView(.horizontal) {
                HStack(spacing: Self.gap) {
                    ForEach(cards, id: \.kind) { c in
                        Button { start(c) } label: { card(c, lead: c.kind == cards.first?.kind).frame(width: w, height: Self.height).contentShape(Rectangle()) }
                            .buttonStyle(.studio)
                            .accessibilityLabel(voice(c.word, c.title, c.status, c.left, c.right))
                            .accessibilityHint(c.action.capitalized)
                            .accessibilityIdentifier("today-card-\(c.kind)")
                    }
                }
                .scrollTargetLayout()
            }
            // The margins leave the last card on the same edge as the first.
            .contentMargins(.leading, gutter, for: .scrollContent)
            .contentMargins(.trailing, gutter + Self.sliver, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $at, anchor: .leading)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .frame(height: Self.height)
        // Laid out to the point: stays at the default text size (VoiceOver reads it).
        .dynamicTypeSize(.large)
        // The tab swipe keeps off the cards until the last one, where it carries on to the next tab.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; claim() }
        .onChange(of: peek) { claim() }
        // Set once the cards are there: a place given before they are laid out is not scrolled to.
        .onAppear { if at == nil { at = TodayCard.kind(type) } }
        .onChange(of: at) { was, _ in claim(); if was != nil { front() } }
        .onChange(of: type) { let k = TodayCard.kind(type); if at != k { at = k } }
        .onDisappear { if !peek { app.todaySwipe = nil } }
    }

    private func claim() {
        if !peek { app.todaySwipe = at == cards.last?.kind ? nil : place }
    }

    /// What a kind logs as: Cardio is the run unless another machine is what today holds.
    private func logType(_ kind: String) -> String {
        kind == "run" ? Cardio.pillType(app.records, today: app.day.today) : kind
    }

    /// The card swiped to the front is the session on the colour.
    private func front() {
        guard !peek, let k = at, k != TodayCard.kind(type) else { return }
        app.trainType = logType(k)
        Haptics.play(.tick)
    }

    private func start(_ c: TodayCard) {
        Haptics.play(.tap)
        if TodayCard.kind(type) != c.kind { app.trainType = logType(c.kind) }
        if let n = TrainMore.bothTakenNote(app.today) { app.showToast(n) }
        app.openLog()
    }

    private func card(_ t: TodayCard, lead: Bool) -> some View {
        let c = theme.card(lead: lead)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t.word.uppercased()).studio(12, 500, tracking: 1.44)
                Spacer()
                Text(t.status.uppercased()).studio(12, 500, tracking: 1.44)
            }
            .padding(.top, 14)
            Text(t.title).studio(42, 300, tracking: -2).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 12)
            VStack(spacing: 7) {
                ForEach(Array(t.lines.enumerated()), id: \.offset) { _, l in
                    HStack(spacing: 10) {
                        Text(l.name).studio(14, 500).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 4)
                        Text(app.units.dose(l.dose)).studio(14, 500).fixedSize()
                    }
                }
            }
            .padding(.top, 12)
            Spacer(minLength: 6)
            HStack {
                Text(t.left).studio(15, 500)
                Spacer()
                Text(t.right).studio(15, 500)
            }
            .padding(.bottom, 14)
            Dashes().stroke(c.words.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1).padding(.horizontal, -16)
            HStack {
                Text(t.action.uppercased()).studio(12, 500, tracking: 1.44)
                Spacer()
                ForwardChevron().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 13, height: 13).frame(width: 24, height: 24)
                    .overlay(Circle().strokeBorder(c.words, lineWidth: 1.2))
            }
            .frame(height: 54)
        }
        .foregroundStyle(c.words)
        .padding(.horizontal, 16)
        .background(c.ground)
    }
}
