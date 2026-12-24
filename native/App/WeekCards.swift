import SwiftUI
import AppCore

/* Train › Week: the week’s sessions as cards (PlanCard.swift), swiped side by side, today’s in the
   middle: the workout’s name, and a tap turns it over to what is in it, or what you did. The days sit as a list under them (WeekList), which is where a day is changed or traded.
   The tab swipe keeps off the cards (AppModel.weekSwipe). */
struct WeekCards: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let week: TrainWeek
    let theme: Theme
    @State private var at: String?
    @State private var place: CGRect = .zero

    private var opens: String? { week.cards.indices.contains(week.openCard) ? String(week.openCard) : nil }

    var body: some View {
        PlanCards(faces: faces, theme: theme, centred: true, first: opens, at: $at, open: open) { _ in EmptyView() }
            // Back to today's card if a session is logged or moved.
            .onChange(of: week.openCard) { at = opens }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; if !peek { app.weekSwipe = $0 } }
            .onChange(of: peek) { app.weekSwipe = peek ? nil : place }
            .onDisappear { app.weekSwipe = nil }
    }

    private var faces: [PlanCardFace] {
        let today = app.day.today, n = week.cards.count
        return week.cards.enumerated().map { i, c in
            let now: TodayCard? = todays(c)
            let begun: TodayCard? = now?.status == "In progress" ? now : nil
            let foot: String = begun?.foot ?? c.right
            let state: String = begun == nil ? Self.spoken(c.state) : "in progress"
            let said: String = voice("Session \(i + 1) of \(n)", c.day.capitalized, c.title, c.left, foot, state)
            let lines: [TodayCard.Line] = now?.lines ?? c.lines
            // Done by Apple Health's word alone: nothing was logged, so its back is the plan.
            let asPlanned: Bool = c.state == .done && c.timestamp == nil
            return PlanCardFace(id: String(i), label: Self.label(c, today: today), right: c.left, title: c.title,
                                lines: lines, setsDone: begun?.setsDone ?? 0, setsTotal: begun?.setsTotal ?? 0,
                                action: begun?.action ?? Self.action(c.state), foot: foot, lifts: c.kind == "strength",
                                flips: !lines.isEmpty, edits: now?.edits ?? false, backNote: asPlanned ? "As planned" : "",
                                spoken: said, hint: c.state == .done && !asPlanned ? "Shows what you did" : "Shows what is in it")
        }
    }

    /// Today's session as Today's card has it, so this one says Resume, counts its sets and changes its
    /// lifts as that does. Two of a kind on one day can't be told apart from here: they keep Start.
    private func todays(_ c: TrainWeek.Session) -> TodayCard? {
        guard c.state == .now, week.cards.filter({ $0.state == .now && TodayCard.kind($0.kind) == TodayCard.kind(c.kind) }).count == 1 else { return nil }
        return app.todayCards.first { $0.kind == TodayCard.kind(c.kind) && ($0.status == "In progress" || $0.status == "Today") && !$0.lines.isEmpty }
    }

    /// "TODAY · WED", "MON · DONE", "FRI".
    private static func label(_ c: TrainWeek.Session, today: String) -> String {
        if c.state == .done { return c.day + " \u{00B7} Done" }
        if c.state == .missed { return c.day + " \u{00B7} Missed" }
        return c.date == today ? "Today \u{00B7} " + c.day : c.day
    }

    private static func action(_ s: TrainWeek.Session.State) -> String {
        switch s {
        case .done: return "Open"
        case .now: return "Start"
        case .ahead: return "Change"
        case .missed: return "Change"
        }
    }

    private static func spoken(_ s: TrainWeek.Session.State) -> String {
        switch s {
        case .done: return "done"
        case .now: return "today"
        case .ahead: return "planned"
        case .missed: return "missed"
        }
    }

    private func open(_ id: String) {
        guard let i = Int(id), week.cards.indices.contains(i) else { return }
        let c = week.cards[i]
        Haptics.play(.tap)
        switch c.state {
        // An old record with no time has no page: its day's options.
        case .done: if let t = c.timestamp { app.pushTrack("workout:\(c.date):\(t)") } else { app.trainSheet = .dayOptions(c.date) }
        case .now: if let s = c.slot { app.openLog(date: c.date, slot: s) }
        case .ahead, .missed: app.trainSheet = .dayOptions(c.date)
        }
    }
}
