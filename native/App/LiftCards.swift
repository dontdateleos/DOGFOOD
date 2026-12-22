import SwiftUI
import AppCore

/* Today's session as cards (Train › Today): the whole session on the first, in ink, then a card a
   lift, swiped sideways like the week's. A lift tapped on the first card goes to its own card; a
   lift's card opens How to. The largest text sizes keep the plain list (TrainView). */
struct LiftCards: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    @Environment(\.accessibilityReduceMotion) private var reduce
    let heading: String
    let rows: [TrainScreen.Row]
    let theme: Theme
    @State private var at: Int? = 0
    @State private var place: CGRect = .zero

    private static let top: CGFloat = 44, line: CGFloat = 54, gap: CGFloat = 12, sliver: CGFloat = 26
    /// Every card as tall as the whole session needs, and never squat.
    private var height: CGFloat { max(290, Self.top + CGFloat(rows.count) * Self.line + 12) }

    var body: some View {
        GeometryReader { geo in
            let w = max(200, geo.size.width - 2 * gutter - Self.sliver)
            ScrollView(.horizontal) {
                HStack(spacing: Self.gap) {
                    session.frame(width: w, height: height).background(theme.card(lead: true).ground).id(0)
                    ForEach(rows.indices, id: \.self) { i in
                        Button { app.sheet = .howTo(rows[i].name) } label: { lift(i).frame(width: w, height: height).background(theme.card(lead: false).ground).contentShape(Rectangle()) }
                            .buttonStyle(.studio)
                            .accessibilityLabel(voice("Lift \(i + 1) of \(rows.count)", rows[i].name, app.units.dose(rows[i].dose), rows[i].sub.map { app.units.dose($0) } ?? ""))
                            .accessibilityHint("Opens how to do it")
                            .accessibilityIdentifier("lift-card-\(i + 1)")
                            .id(i + 1)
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
        .frame(height: height)
        .dynamicTypeSize(.large)
        // The tab swipe keeps off the cards until the last one, where it carries on to the next tab.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; claim() }
        .onChange(of: peek) { claim() }
        .onChange(of: at) { claim() }
        .onDisappear { if !peek { app.liftSwipe = nil } }
        .task {
            #if DEBUG
            // -PMScreen trainlift: the first lift's card.
            if app.trainLiftDemo { try? await Task.sleep(for: .milliseconds(800)); at = 1 }
            #endif
        }
    }

    private func claim() {
        if !peek { app.liftSwipe = at == rows.count ? nil : place }
    }

    private var session: some View {
        let c = theme.card(lead: true)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(heading.uppercased()).studio(12, 500, tracking: 1.44)
                Spacer()
                Text("\(rows.count) LIFT\(rows.count == 1 ? "" : "S")").studio(12, 500, tracking: 1.44)
            }
            .frame(height: Self.top)
            ForEach(rows.indices, id: \.self) { i in
                let r = rows[i]
                Button {
                    Haptics.play(.tick)
                    if reduce { at = i + 1 } else { withAnimation(.easeOut(duration: 0.35)) { at = i + 1 } }
                } label: {
                    HStack(spacing: 12) {
                        Text(r.name).studio(18, 500).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(app.units.dose(r.dose)).studio(15, 500)
                            if let s = r.sub { Text(app.units.dose(s)).studio(11, 500).opacity(0.7) }
                        }
                        .fixedSize()
                    }
                    .frame(height: Self.line)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(c.words.opacity(0.22)).frame(height: 1) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel(voice(r.name, app.units.dose(r.dose), r.sub.map { app.units.dose($0) } ?? ""))
                .accessibilityHint("Goes to its card")
                .accessibilityIdentifier("lift-row-\(i + 1)")
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(c.words)
        .padding(.horizontal, 16)
    }

    private func lift(_ i: Int) -> some View {
        let c = theme.card(lead: false), r = rows[i]
        // "85 kg · lighter for injury": the weight beside the sets, the rest on its own line.
        let parts = (r.sub.map { app.units.dose($0) } ?? "").components(separatedBy: " \u{00B7} ")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(String(format: "%02d", i + 1)).studio(17, 500).padding(.top, 11)
                Spacer()
                Text("OF \(rows.count)").studio(12, 500, tracking: 1.44).padding(.top, 14)
            }
            .padding(.horizontal, 16)
            Text(r.name).studio(42, 300, tracking: -2).lineLimit(3).minimumScaleFactor(0.6).lineSpacing(-6)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.top, 18)
            Spacer(minLength: 8)
            HStack {
                Text(app.units.dose(r.dose)).studio(18, 500)
                Spacer()
                Text(parts[0]).studio(18, 500)
            }
            .padding(.horizontal, 16)
            Text(parts.count > 1 ? parts.dropFirst().joined(separator: " \u{00B7} ") : " ").studio(12, 500).opacity(0.7)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 12)
            Dashes().stroke(c.words.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
            HStack {
                Text("HOW TO").studio(12, 500, tracking: 1.44)
                Spacer()
                ForwardChevron().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 13, height: 13).frame(width: 24, height: 24)
                    .overlay(Circle().strokeBorder(c.words, lineWidth: 1.2))
            }
            .padding(.horizontal, 16).frame(height: 54)
        }
        .foregroundStyle(c.words)
    }
}
