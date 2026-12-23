import SwiftUI
import AppCore

/* Train › Today: Strength, Cardio and Mobility as cards (PlanCard.swift). A swipe changes kind and
   the button on the colour above follows; a tap on the card starts it, a lift's name opens How to.
   Under the card: today's weights and where they came from, and any lifts it had no room for.
   The largest text sizes keep the pills and the plain list (TrainView). */
struct TodayPlan<Machines: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    /// One per kind, in order.
    let plans: [TodayCard]
    /// The kind on the colour above (Today.sessionType).
    let type: String
    let theme: Theme
    /// Cardio's run and machines: in its card when nothing is planned, else under it.
    @ViewBuilder let machines: (Theme) -> Machines
    @State private var at: String?
    @State private var place: CGRect = .zero

    private var kind: String { at ?? TodayCard.kind(type) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanCards(faces: plans.map(face), theme: theme, first: TodayCard.kind(type), at: $at, open: { _ in Haptics.play(.tap); app.openLog() }) { k in
                if k == "run" { machines(theme.planCardTheme(lit: kind == k)) }
            }
            // The tab swipe keeps off the cards until the last kind, where it carries on to the next tab.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; claim() }
            if let p = plans.first(where: { $0.kind == kind }) { under(p).padding(.horizontal, gutter) }
        }
        .onChange(of: peek) { if peek { app.todaySwipe = nil } else { claim() } }
        .onChange(of: at) { was, _ in claim(); if was != nil { front() } }
        .onChange(of: type) { let k = TodayCard.kind(type); if at != k { at = k } }
        .onDisappear { if !peek { app.todaySwipe = nil } }
    }

    private func claim() {
        if !peek { app.todaySwipe = at == plans.last?.kind ? nil : place }
    }

    /// What a kind logs as: Cardio is the run unless another machine is what today holds.
    private func logType(_ kind: String) -> String {
        kind == "run" ? Cardio.pillType(app.records, today: app.day.today) : kind
    }

    /// The kind on the page is the session on the colour.
    private func front() {
        guard !peek, let k = at, k != TodayCard.kind(type) else { return }
        app.trainType = logType(k)
        Haptics.play(.tick)
    }

    private func face(_ p: TodayCard) -> PlanCardFace {
        let right: String = p.left.isEmpty ? p.status : p.left
        let empty: String? = p.status == "Done" ? "Saved. Nice work." : "Nothing planned. Log one and it counts."
        return PlanCardFace(id: p.kind, label: p.word, right: right, title: p.title, lines: p.lines, empty: empty,
                            setsDone: p.setsDone, setsTotal: p.setsTotal, action: p.action, foot: p.foot, lifts: p.kind == "strength",
                            spoken: voice(p.word, p.title, right, p.foot), hint: p.action)
    }

    /// Under the card: a lift's weight today and why, and the lines past the card's room.
    @ViewBuilder private func under(_ p: TodayCard) -> some View {
        let rest: [TodayCard.Line] = p.lines.enumerated().filter { $0.offset >= PlanCardFace.room || $0.element.weight != nil || $0.element.why != nil }.map(\.element)
        VStack(alignment: .leading, spacing: 0) {
            if p.kind == "run", !p.lines.isEmpty { machines(theme).padding(.top, 22) }
            if !rest.isEmpty {
                ForEach(Array(rest.enumerated()), id: \.offset) { _, l in
                    Rule(theme: theme)
                    if p.kind == "strength" {
                        Button { app.sheet = .howTo(l.name) } label: { row(l) }
                            .buttonStyle(.studio)
                            .accessibilityLabel(voice(l.name, l.dose, l.weight, l.why)).accessibilityHint("Opens how to do it")
                    } else { row(l).accessibilityElement(children: .combine) }
                }
                Rule(theme: theme)
            }
        }
        .padding(.top, rest.isEmpty ? 0 : 30)
        .foregroundStyle(theme.ink)
    }

    private func row(_ l: TodayCard.Line) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Text(l.name).studio(15, 500).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                Text(doseWords(l)).studio(15, 500).fixedSize()
            }
            // Where today's weight came from (AppCore WhyLine).
            if let w = l.why {
                Text("Why: " + w).studio(13, 500).opacity(0.6).lineLimit(2).minimumScaleFactor(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, l.why == nil ? 0 : 11)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }

    /// "3 × 5 · 85 kg": the sets and reps, then today's weight.
    private func doseWords(_ l: TodayCard.Line) -> String {
        let dose: String = app.units.dose(l.dose)
        guard let w = l.weight else { return dose }
        return dose.isEmpty ? w : dose + " \u{00B7} " + w
    }
}
