import SwiftUI
import AppCore

/* Train › Today: Strength, Cardio and Mobility as cards (PlanCard.swift). A swipe changes kind and
   the button on the colour above follows; the card's button starts it, a tap turns it over to what
   is in it, where the lifts can be changed. The session is on the card only, never listed under it.
   The largest text sizes keep the pills and the plain list (TrainView). */
struct TodayPlan<Machines: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    /// One per kind, in order.
    let plans: [TodayCard]
    /// The kind on the colour above (Today.sessionType).
    let type: String
    let theme: Theme
    /// Cardio's run and machines: in its card when nothing is planned, else on its back.
    @ViewBuilder let machines: (Theme) -> Machines
    @State private var at: String?
    @State private var place: CGRect = .zero

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanCards(faces: plans.map(face), theme: theme, first: TodayCard.kind(type), at: $at, open: { _ in Haptics.play(.tap); app.openLog() }) { k in
                if k == "run" { machines(theme.planCardTheme(lit: (at ?? TodayCard.kind(type)) == k)) }
            }
            // The tab swipe keeps off the cards until the last kind, where it carries on to the next tab.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; claim() }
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
        let empty: String? = p.status == "Done" ? "Saved. Nice work." : "Log one and it counts."
        return PlanCardFace(id: p.kind, label: p.word, right: right, title: p.title, lines: p.lines, empty: empty,
                            setsDone: p.setsDone, setsTotal: p.setsTotal, action: p.action, foot: p.foot, lifts: p.kind == "strength",
                            flips: !p.lines.isEmpty, edits: p.edits,
                            spoken: voice(p.word, p.title, right, p.foot), hint: p.lines.isEmpty ? p.action : "Shows what is in it")
    }
}
