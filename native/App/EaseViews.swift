import SwiftUI
import AppCore

/* On Train today: a missed session and the day it fits on, a spell off and the way out of it, and the
   sheet that starts one (Not feeling 100%). */

/// A plain card under today's: a small line, what it says, and its buttons.
struct NoteCard<Buttons: View>: View {
    let kicker: String, headline: String
    let theme: Theme
    let id: String
    @ViewBuilder let buttons: () -> Buttons
    var body: some View {
        let c = theme.card(lead: false)
        VStack(alignment: .leading, spacing: 0) {
            Text(kicker.uppercased()).studio(11, 500, tracking: 0.6)
            Text(headline).studio(22, 300, tracking: -0.6).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                .accessibilityIdentifier(id)
            ChipFlow(spacing: 8) { buttons() }.padding(.top, 14)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(c.words)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.ground).aboveLines(corner: 22))
    }
}

/// A button on such a card: ink for the one that does it, outlined for the other.
struct NotePill: View {
    let title: String
    let theme: Theme
    var filled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1).foregroundStyle(filled ? theme.paper : theme.ink)
                .padding(.horizontal, 16).lineBox(36)
                .background { if filled { Capsule().fill(theme.ink) } }
                .overlay { if !filled { Capsule().strokeBorder(theme.ink.opacity(0.55), lineWidth: 1) } }
                .tapArea(4)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
    }
}

extension AppModel {
    /// Something still planned today.
    var isPlannedToday: Bool { !WeekCount([day.today], today: day.today, records: records).left(on: day.today).isEmpty }
}

/// A spell running, else unwell this morning, else a session missed.
struct TodayNotes: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    var body: some View {
        if let s = EaseOff.spell(day: app.day, records: app.records) {
            NoteCard(kicker: s.kicker, headline: s.headline, theme: theme, id: "ease-note") {
                NotePill(title: s.button, theme: theme, filled: true) {
                    if let o = EaseOff.better(day: app.day, records: app.records, content: app.content) { act(o) }
                }
                NotePill(title: s.more, theme: theme) {
                    if let o = EaseOff.longer(day: app.day, records: app.records, content: app.content) { act(o) }
                }
            }
        } else if (app.records.object("entry:\(app.day.today)")?.number("unwell") ?? 0) > 0, app.isPlannedToday {
            // Said in the morning check-in: not asked for twice.
            NoteCard(kicker: "This morning\u{2019}s check-in", headline: "You\u{2019}re unwell", theme: theme, id: "unwell-note") {
                NotePill(title: "Ease the plan", theme: theme, filled: true) { Haptics.play(.tap); app.trainSheet = .ease }
            }
        } else if let m = MissedSession.find(day: app.day, records: app.records) {
            NoteCard(kicker: m.kicker, headline: m.headline, theme: theme, id: "missed-note") {
                NotePill(title: "Move it", theme: theme, filled: true) { act(m.move(records: app.records)) }
                NotePill(title: "Let it go", theme: theme) { act(m.leave(records: app.records)) }
            }
        }
    }
    private func act(_ o: ProgramMore.Outcome) {
        Haptics.play(.tap)
        withAnimation(Motion.collapse.animation) { _ = app.applyDay(o) }
    }
}

/// Not feeling 100%?: what it is, for how long, and what that changes before you say so.
struct EaseSheet: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var why: EaseOff.Reason = .unwell
    @State private var days = 4

    var body: some View {
        let theme = app.theme
        let p = EaseOff.plan(why, days: days, day: app.day, records: app.records, content: app.content)
        StudioSheetFrame(title: "Not feeling 100%?", gap: 105, titleSize: 34, close: close) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let two = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                    LazyVGrid(columns: two, spacing: 8) {
                        ForEach(EaseOff.Reason.allCases, id: \.self) { r in
                            tile(r.label, on: why == r, leading: true, theme) { why = r }
                        }
                    }
                    if why != .hurts {
                        Text("FOR ABOUT").kicker().foregroundStyle(theme.ink).padding(.top, 26).padding(.bottom, 10)
                        HStack(spacing: 8) {
                            ForEach(EaseOff.lengths, id: \.days) { l in
                                tile(l.label, on: days == l.days, leading: false, theme) { days = l.days }
                            }
                        }
                    }
                    changes(p.lines, theme).padding(.top, 20)
                    PillButton(title: why == .hurts ? "Say where" : "Ease the plan", theme: theme, size: .wide) {
                        Haptics.play(.tap)
                        if why == .hurts { app.trainSheet = .injuryLog; return }
                        close()
                        withAnimation(Motion.collapse.animation) { _ = app.applyDay(p.outcome) }
                    }
                    .padding(.top, 16).padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func changes(_ lines: [String], _ theme: Theme) -> some View {
        let c = theme.lit
        return VStack(alignment: .leading, spacing: 8) {
            Text("WHAT CHANGES").kicker()
            ForEach(lines, id: \.self) { l in Text(l).studio(16, 400).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(c.words)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.ground))
        .accessibilityElement(children: .combine)
    }

    private func tile(_ s: String, on: Bool, leading: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        let c = theme.card(lead: on)
        return Button { Haptics.play(.tick); withAnimation(Motion.collapse.animation) { tap() } } label: {
            Text(s).studio(17, 400).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(c.words)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: leading ? .leading : .center)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(c.ground))
                .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(s)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}
