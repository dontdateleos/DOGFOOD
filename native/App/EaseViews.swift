import SwiftUI
import AppCore
import Engine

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
        // Race week: when it is and the pace to hold.
        if let r = RaceWeek(day: app.day, records: app.records) {
            NoteCard(kicker: r.kicker, headline: r.headline, theme: theme, id: "race-note") {
                NotePill(title: r.thisWeek ? "See the day" : "See the plan", theme: theme, filled: true) {
                    Haptics.play(.tap)
                    if r.thisWeek { withAnimation(Motion.collapse.animation) { app.showDay(r.date) } } else { app.tab = .build; app.buildPage = .goal }
                }
            }
        }
        // Apart from the rest: the way back is there whatever else today says.
        if let g = NoGym.spell(day: app.day, records: app.records) {
            NoteCard(kicker: g.kit.sessions, headline: g.headline, theme: theme, id: "nogym-note") {
                NotePill(title: "Back at the gym", theme: theme, filled: true) {
                    if let o = NoGym.over(day: app.day, records: app.records, content: app.content) { act(o) }
                }
                NotePill(title: "Change", theme: theme) { Haptics.play(.tap); app.trainSheet = .noGym }
            }
        }
        if let h = HeatReader.shared.run(app) {
            NoteCard(kicker: h.kicker, headline: h.headline, theme: theme, id: "heat-note") {
                if let b = h.button { NotePill(title: b, theme: theme, filled: true) { act(h.slow(records: app.records)) } }
                NotePill(title: "Leave it", theme: theme) { act(h.leave(records: app.records)) }
                AppleWeatherCredit(theme: theme)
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

    private func changes(_ lines: [String], _ theme: Theme) -> some View { WhatChanges(lines: lines, theme: theme) }
    private func tile(_ s: String, on: Bool, leading: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        ChoiceTile(title: s, on: on, theme: theme, leading: leading, tap: tap)
    }
}

/// The lit card that says what a choice does, before it is made.
struct WhatChanges: View {
    let lines: [String]
    let theme: Theme
    var body: some View {
        let c = theme.lit
        VStack(alignment: .leading, spacing: 8) {
            Text("WHAT CHANGES").kicker()
            ForEach(lines, id: \.self) { l in Text(l).studio(16, 400).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(c.words)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.ground))
        .accessibilityElement(children: .combine)
    }

}

/// One of a few choices in a sheet, lit when it is the one.
struct ChoiceTile: View {
    let title: String
    let on: Bool
    let theme: Theme
    var leading = false
    let tap: () -> Void
    var body: some View {
        let c = theme.card(lead: on)
        Button { Haptics.play(.tick); withAnimation(Motion.collapse.animation) { tap() } } label: {
            Text(title).studio(17, 400).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(c.words)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: leading ? .leading : .center)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(c.ground))
                .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// No gym?: what you have, until when, and what that changes before you say so.
struct NoGymSheet: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var kit: NoGym.Kit = .nothing
    @State private var bar = MotionShots.screen == "nogymbar"
    /// The last day without a gym; "" until the sheet is up.
    @State private var last = ""
    @State private var picking = false

    var body: some View {
        let theme = app.theme, t = app.day.today
        let ends = NoGym.ends(today: t)
        let end = last.isEmpty ? ends[0].date : last
        let p = NoGym.plan(kit, bar: bar, last: end, day: app.day, records: app.records, content: app.content)
        StudioSheetFrame(title: "No gym?", gap: 105, titleSize: 34, close: close) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("The same week, made from what you have.").studio(15, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                    Text("WHAT YOU HAVE").kicker().foregroundStyle(theme.ink).padding(.top, 24).padding(.bottom, 10)
                    HStack(spacing: 8) {
                        ForEach(NoGym.Kit.allCases, id: \.self) { k in ChoiceTile(title: k.label, on: kit == k, theme: theme) { kit = k } }
                    }
                    BarTick(on: bar, title: "And a pull-up bar", theme: theme) { bar.toggle() }.padding(.top, 14)
                    Text("UNTIL").kicker().foregroundStyle(theme.ink).padding(.top, 24).padding(.bottom, 10)
                    HStack(spacing: 8) {
                        ForEach(ends, id: \.date) { e in ChoiceTile(title: e.label, on: !picking && end == e.date, theme: theme) { picking = false; last = e.date } }
                        ChoiceTile(title: "Pick a day", on: picking, theme: theme) { last = end; picking = true }
                    }
                    if picking { dayRow(end, theme) }
                    WhatChanges(lines: p.lines, theme: theme).padding(.top, 20)
                    PillButton(title: "Change the week", theme: theme, size: .wide) {
                        Haptics.play(.tap)
                        close()
                        withAnimation(Motion.collapse.animation) { _ = app.applyDay(p.outcome) }
                    }
                    .padding(.top, 16).padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            guard last.isEmpty, let g = NoGym.spell(day: app.day, records: app.records) else { return }
            kit = g.kit; bar = g.bar; last = Day.shift(g.back, -1); picking = !ends.contains { $0.date == last }
        }
    }

    private func dayRow(_ end: String, _ theme: Theme) -> some View {
        let f = Self.days(app.day.timeZone)
        let first = f.date(from: app.day.today) ?? Date()
        let furthest = f.date(from: Day.shift(app.day.today, NoGym.most)) ?? first
        return HStack {
            Text("Last day without a gym").studio(15, 500).foregroundStyle(theme.ink).accessibilityHidden(true)
            Spacer(minLength: 8)
            DatePicker("Last day without a gym", selection: Binding(get: { f.date(from: end) ?? first }, set: { last = f.string(from: $0) }), in: first...furthest, displayedComponents: .date)
                .labelsHidden().tint(theme.ink).environment(\.timeZone, app.day.timeZone).environment(\.locale, Locale(identifier: "en_AU"))
        }
        .frame(minHeight: 50).padding(.top, 10)
    }
    private static func days(_ tz: TimeZone) -> DateFormatter {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.timeZone = tz; f.dateFormat = "yyyy-MM-dd"
        return f
    }
}
