import SwiftUI
import AppCore
import Engine
import StoreCore

/* Plan's second group (docs/swift/FEATURES-2.md): a replan read before it is taken, and the rows
   Program gains for a length a day and a locked day. Words and rules are AppCore's (ReplanPreview,
   PlanLock, ProgramSetup). */

/// A replan waiting to be read. `use` is the page's own way of taking it (Program keeps its Undo);
/// without one the app writes it and offers Undo in its toast. `after` runs once it is settled.
struct ReplanOffer: Identifiable {
    enum Host { case plan, program, goals }
    let id = UUID()
    var host: Host
    var preview: ReplanPreview
    var writes: [(key: String, value: JSONValue?)]
    var use: (() -> Void)? = nil
    var after: (() -> Void)? = nil
}

extension View {
    /// Shows the replan this page asked for, over it.
    func replanCover(_ app: AppModel, host: ReplanOffer.Host) -> some View {
        fullScreenCover(isPresented: Binding(get: { app.replanOffer?.host == host },
                                             set: { on in if !on, app.replanOffer?.host == host { app.settleReplan(use: false) } })) {
            ReplanPreviewView().toastsOver(app).environment(app)
        }
    }
}

/// "3 days change. Nothing is saved yet.": each day from today, what it was and what it will be
/// (a day that stays is dimmer), what is kept, then Use this week or Keep what I have.
struct ReplanPreviewView: View {
    @Environment(AppModel.self) private var app
    /// The offer as it opened: the page keeps its rows while it closes.
    @State private var held: ReplanOffer? = nil

    var body: some View {
        let theme = app.theme
        let pv = (held ?? app.replanOffer)?.preview
        SheetPage(theme: theme, band: Tab.build.band, title: "Replan", back: { app.settleReplan(use: false) }) {
            if let pv { page(pv, theme) }
        }
        .onAppear { if held == nil { held = app.replanOffer } }
    }

    private func page(_ pv: ReplanPreview, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(pv.headline).studio(14, 500).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 20) {
                Text("WAS").kicker().frame(maxWidth: .infinity, alignment: .leading)
                Text("WILL BE").kicker().frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 26).padding(.bottom, 10).accessibilityHidden(true)
            ForEach(pv.rows, id: \.date) { row($0, theme) }
            Rule(theme: theme)
            keptLines(pv, theme)
            PillButton(title: "Use this week", theme: theme, size: .wide) { Haptics.play(.success); app.settleReplan(use: true) }
                .padding(.top, 24)
            OutlinePill(title: "Keep what I have", theme: theme) { Haptics.play(.tap); app.settleReplan(use: false) }
                .padding(.top, 10)
            if !pv.later.isEmpty { laterRows(pv, theme) }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, gutter)
    }

    @ViewBuilder private func keptLines(_ pv: ReplanPreview, _ theme: Theme) -> some View {
        ForEach(pv.kept, id: \.self) { line in
            Text(line).studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    /// The weeks after this one: only the days that change.
    private func laterRows(_ pv: ReplanPreview, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("AFTER THIS WEEK").kicker()
                Spacer()
                Text("\(pv.later.count) DAY\(pv.later.count == 1 ? "" : "S")").kicker()
            }
            .padding(.top, 40).padding(.bottom, 10)
            ForEach(pv.later, id: \.date) { row($0, theme) }
            Rule(theme: theme)
        }
    }

    private func row(_ r: ReplanPreview.Row, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(r.name).studio(11, 500, tracking: 1.32).opacity(0.7).padding(.top, 12)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(app.units.text(r.was)).studio(15, 500).strikethrough(r.changed).opacity(r.changed ? 0.55 : 1)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text(r.changed ? "\u{203A}" : " ").studio(15, 500).frame(width: 12)
                Text(app.units.text(r.willBe)).studio(15, 500).opacity(r.changed ? 1 : 0.45)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 4).padding(.bottom, 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.units.text(r.spoken))
    }
}

/// Program's Session length: the one picker, or with "Different length each day" ticked a row of
/// 30, 60 and 90 for each day you train. The tick is off until you tap it.
struct SessionLengthRows<One: View>: View {
    let setup: ProgramSetup
    let theme: Theme
    let edit: ((inout ProgramSetup) -> Void) -> Void
    @ViewBuilder let picker: () -> One

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if setup.perDay { days } else {
                picker()
                Text("One lift with its warm-up, or one run. Mobility is short and comes on top.")
                    .studio(13, 500).foregroundStyle(theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            Button { Haptics.play(.tick); edit { $0.setPerDay(!$0.perDay) } } label: {
                HStack(spacing: 14) {
                    TickCircle(on: setup.perDay, theme: theme)
                    Text("Different length each day").studio(13, 500).foregroundStyle(theme.ink)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 28).tapArea(8)
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Different length each day")
            .accessibilityAddTraits(setup.perDay ? [.isSelected] : [])
            .padding(.top, 20)
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("SESSION LENGTH").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.bottom, 12)
            ForEach(setup.dayRows, id: \.day) { r in
                Rule(theme: theme)
                HStack(spacing: 8) {
                    Text(r.day).studio(16, 500).foregroundStyle(theme.ink)
                    Spacer(minLength: 8)
                    ForEach(ProgramSetup.lengths, id: \.value) { l in chip(r.day, l.value, on: r.length == l.value) }
                }
                .frame(minHeight: 60)
            }
            Rule(theme: theme)
            Text(setup.dayRows.isEmpty ? "Pick the days you train above, then a length for each." : "One lift with its warm-up, or one run. Short days keep the main lifts.")
                .studio(13, 500).foregroundStyle(theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    private func chip(_ day: String, _ value: String, on: Bool) -> some View {
        Button { Haptics.play(.tick); edit { $0.dayLengths[day] = value } } label: {
            ChipLabel(label: value, on: on, theme: theme, fill: true, pad: 0).frame(width: 58)
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(day), about \(value) minutes")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// "No gym, bodyweight only": on Plan my week and under When, for a holiday or good. It stays on until unticked.
struct NoGymRow: View {
    let setup: ProgramSetup
    let theme: Theme
    let flip: () -> Void

    var body: some View {
        let on = setup.flags["bodyweightAll"] == true
        Button { Haptics.play(.tick); flip() } label: {
            HStack(spacing: 14) {
                TickCircle(on: on, theme: theme)
                Text("No gym, bodyweight only").studio(13, 500).foregroundStyle(theme.ink)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 28).tapArea(8)
        }
        .buttonStyle(.studio)
        .accessibilityLabel("No gym, bodyweight only")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// The pull-up bar, wherever there is no gym: without it nothing that hangs is planned.
struct BarTick: View {
    let on: Bool
    var title = "There\u{2019}s a pull-up bar"
    let theme: Theme
    let flip: () -> Void

    var body: some View {
        Button { Haptics.play(.tick); flip() } label: {
            HStack(spacing: 14) {
                TickCircle(on: on, theme: theme)
                Text(title).studio(13, 500).foregroundStyle(theme.ink)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 28).tapArea(8)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
        .accessibilityIdentifier("pullup-bar")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// Program's "Some days at home": a tick, and with it on a Gym or Home choice for each day you
/// train. A home day is planned with no equipment. Unticking puts every day back at the gym.
struct HomeDayRows: View {
    let setup: ProgramSetup
    let theme: Theme
    @Binding var open: Bool
    let edit: ((inout ProgramSetup) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { Haptics.play(.tick); open.toggle(); if !open { edit { $0.homeDays = [] } } } label: {
                HStack(spacing: 14) {
                    TickCircle(on: open, theme: theme)
                    Text("Some days at home").studio(13, 500).foregroundStyle(theme.ink)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 28).tapArea(8)
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Some days at home")
            .accessibilityAddTraits(open ? [.isSelected] : [])
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(ProgramSetup.weekdays.filter { setup.days.contains($0) }, id: \.self) { d in
                        Rule(theme: theme)
                        HStack(spacing: 8) {
                            Text(d).studio(16, 500).foregroundStyle(theme.ink)
                            Spacer(minLength: 8)
                            chip(d, "Gym", home: false)
                            chip(d, "Home", home: true)
                        }
                        .frame(minHeight: 60)
                    }
                    Rule(theme: theme)
                    Text(setup.days.isEmpty ? "Pick the days you train above, then where each one is." : "A home day uses no equipment.")
                        .studio(13, 500).foregroundStyle(theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    if setup.homeCount > 0 { BarTick(on: setup.bar, theme: theme) { edit { $0.bar.toggle() } }.padding(.top, 14) }
                }
                .padding(.top, 14)
            }
        }
    }

    private func chip(_ day: String, _ label: String, home: Bool) -> some View {
        let on = setup.homeDays.contains(day) == home
        return Button { Haptics.play(.tick); edit { s in s.homeDays.removeAll { $0 == day }; if home { s.homeDays.append(day) } } } label: {
            ChipLabel(label: label, on: on, theme: theme, fill: true, pad: 0).frame(width: 76)
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(day), \(home ? "at home" : "at the gym")")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// Program's Sport, opened in place: the sport, whether it is in season, and for each day of the
/// week whether you train or play. Each tap saves; Generate then plans around those days.
struct SportRows: View {
    let sport: SportSetup
    let theme: Theme
    let edit: ((inout SportSetup) -> Void) -> Void
    private var game: String { sport.choices.first { $0.id == sport.key }?.game ?? "Game" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                Text("SPORT").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
                Menu {
                    Button("None") { edit { $0.pick(nil, records: app.records) } }
                    ForEach(sport.choices) { c in Button(c.label) { edit { $0.pick(c.id, records: app.records) } } }
                } label: {
                    VStack(spacing: 0) {
                        HStack {
                            Text(sport.label).studio(16, 400).foregroundStyle(theme.ink)
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.ink).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 12).frame(height: 40)
                        Rectangle().fill(theme.ink.opacity(0.45)).frame(height: 1)
                    }
                    .frame(width: 190).contentShape(Rectangle())
                }
                .accessibilityLabel("Sport, \(sport.label)")
            }
            if sport.key != nil {
                HStack(spacing: 8) {
                    season("Off season", on: !sport.inSeason) { $0.inSeason = false }
                    season("In season", on: sport.inSeason) { $0.inSeason = true }
                }
                .padding(.top, 18)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(ProgramSetup.weekdays, id: \.self) { d in
                        Rule(theme: theme)
                        HStack(spacing: 8) {
                            Text(d).studio(16, 500).foregroundStyle(theme.ink)
                            Spacer(minLength: 8)
                            chip(d, "Train", "train")
                            chip(d, game, "play")
                        }
                        .frame(minHeight: 60)
                    }
                    Rule(theme: theme)
                    Text("Tap the days you train and the days you play. Tap again to clear one. Heavy leg work is kept off the day before you play.")
                        .studio(13, 500).foregroundStyle(theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                }
                .padding(.top, 18)
            }
        }
    }
    @Environment(AppModel.self) private var app

    private func season(_ label: String, on: Bool, _ f: @escaping (inout SportSetup) -> Void) -> some View {
        Button { Haptics.play(.tick); edit(f) } label: { ChipLabel(label: label, on: on, theme: theme, fill: true, pad: 0).frame(width: 128) }
            .buttonStyle(.studio)
            .accessibilityAddTraits(on ? [.isSelected] : [])
    }
    private func chip(_ day: String, _ label: String, _ kind: String) -> some View {
        let on = sport.kinds[day] == kind
        return Button { Haptics.play(.tick); edit { $0.tap(day, kind) } } label: {
            ChipLabel(label: label, on: on, theme: theme, fill: true, pad: 0).frame(width: 76)
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(day), \(kind == "train" ? "train" : label.lowercased())")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// The small filled tag on a locked day.
struct LockedTag: View {
    let theme: Theme
    var body: some View {
        Text("LOCKED").studio(10, 500, tracking: 1).foregroundStyle(theme.paper)
            .padding(.horizontal, 10).frame(height: 22)
            .background(Capsule().fill(theme.ink))
            .accessibilityLabel("Locked")
    }
}

// MARK: - The race: weeks to it, the question after it, the long run

/// "To the race": the run distance planned for each week from now to race week. This week in the
/// tab's colour, an easy week lighter.
struct RaceWeeksChart: View {
    @Environment(AppModel.self) private var app
    let rc: RaceCountdown
    let theme: Theme

    var body: some View {
        let hi = max(1, rc.weeks.map(\.km).max() ?? 1), H: CGFloat = 92
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("TO THE RACE").studio(11, 500, tracking: 1.32)
                Spacer()
                Text("\(app.units.d) a week").studio(12, 500).opacity(0.7)
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(rc.weeks.indices, id: \.self) { i in
                    let w = rc.weeks[i]
                    VStack(spacing: 6) {
                        Text(number(w.km)).studio(11, 500).lineLimit(1).minimumScaleFactor(0.7)
                        Rectangle().fill(theme.bar(.build, now: w.now)).opacity(w.easy ? 0.4 : 1)
                            .frame(height: max(3, CGFloat(w.km / hi) * H))
                            .growBar(i, of: rc.weeks.count * 2)
                        Text(w.label).studio(11, 500).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: H + 44, alignment: .bottom).padding(.top, 10)
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.units.text(rc.spoken))
    }

    /// Whole kilometres (or miles) over a bar.
    private func number(_ km: Double) -> String { JS.str(JS.round(app.units.mi ? km / Units.kmPerMi : km)) }
}

/// The week after a race, on the band: "Done", and a way out for a race that was not run.
struct RaceAskHero: View {
    @Environment(AppModel.self) private var app
    let ask: RaceAsk
    let theme: Theme
    var body: some View {
        BandHero(theme: theme, label: ask.label, figure: "Done", words: true, line: "How did it go? One line sets up what comes next.") {
            OutlinePill(title: "Did not race", theme: theme) {
                let r = RaceAsk.save(time: "", felt: nil, day: app.day, records: app.records, content: app.content)
                if r.refused { Haptics.play(.error) } else { Haptics.play(.tap); app.write(r.goalWrites) }
                app.showToast(r.message)
            }
        }
    }
}

/// Your time (filled in from a run logged that day) and how it felt, then Save and plan: the
/// result goes on the goal, the days ahead are planned again (read first), and Hurt opens Log an injury.
struct RaceAskForm: View {
    @Environment(AppModel.self) private var app
    let ask: RaceAsk
    let theme: Theme
    @State private var time: String
    @State private var felt = "fine"

    init(ask: RaceAsk, theme: Theme) {
        self.ask = ask; self.theme = theme
        _time = State(initialValue: ask.prefill ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("YOUR TIME").studio(11, 500, tracking: 1.32)
            TextField("1:52:00", text: $time).font(Inter.font(40, 300)).keyboardType(.numbersAndPunctuation)
                .frame(height: 56).padding(.top, 4)
                .accessibilityLabel("Your time")
            Rule(theme: theme)
            Text("HOW IT FELT").studio(11, 500, tracking: 1.32).padding(.top, 24)
            HStack(spacing: 6) {
                ForEach(RaceAsk.feels, id: \.key) { f in
                    ChipButton(label: f.label, on: felt == f.key, theme: theme, fill: true) { Haptics.play(.tick); felt = f.key }
                }
            }
            .padding(.top, 10)
            Text(ask.next(felt)).studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
            PillButton(title: "Save and plan", theme: theme, size: .wide) { save() }.padding(.top, 20)
        }
        .foregroundStyle(theme.ink)
    }

    private func save() {
        let r = RaceAsk.save(time: time, felt: felt, day: app.day, records: app.records, content: app.content)
        if r.refused { Haptics.play(.error); app.showToast(r.message); return }
        hideKeyboard()
        Haptics.play(.success)
        app.write(r.goalWrites)
        app.showToast(r.message)
        let injury = r.logInjury
        let after: (() -> Void)? = injury ? { app.trainSheet = .injuryLog } : nil
        // The days ahead: read first when they change; a race that hurt goes on to Log an injury.
        if !r.planWrites.isEmpty, app.offerReplan(r.planWrites, host: .plan, after: after) { return }
        after?()
    }
}

/// The goal page's Long run: this week's, the most next week's should be (the planner's own
/// ceiling), and the longest run of each of the last eight weeks with that ceiling dashed.
struct LongRunSection: View {
    @Environment(AppModel.self) private var app
    let lr: LongRunPlan
    let theme: Theme

    /// -PMScreen longrun scrolls the goal's page to it.
    static var shotScroll: String? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "PMScreen") == "longrun" { return "longrun" }
        #endif
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("LONG RUN").studio(11, 500, tracking: 1.32).padding(.top, 44).padding(.bottom, 13)
                .accessibilityAddTraits(.isHeader)
            row("This week", lr.thisWords, sub: lr.thisWeek == nil ? nil : lr.done ? "Done" : "Planned")
            row("Next week, up to", lr.capWords, sub: nil)
            Rule(theme: theme)
            Text(app.units.text(lr.caption)).studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            Text("LONGEST RUN \u{00B7} 8 WEEKS").studio(11, 500, tracking: 1.32).opacity(0.7).padding(.top, 30)
            bars.padding(.top, 12)
            Text("The dashed bar is the most next week\u{2019}s long run should be.").studio(13, 500).opacity(0.75)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        .foregroundStyle(theme.ink)
    }

    private func row(_ title: String, _ value: String, sub: String?) -> some View {
        VStack(spacing: 0) {
            Rule(theme: theme)
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).studio(16, 500)
                    if let sub { Text(sub).studio(12, 500).opacity(0.7) }
                }
                Spacer(minLength: 8)
                Text(app.units.text(value)).studio(28, 300, tracking: -0.6)
            }
            .frame(minHeight: 64)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.units.text(voice(title, value, sub)))
    }

    private var bars: some View {
        let hi = max(lr.cap, lr.weeks.max() ?? 1, 1) * 1.04, H: CGFloat = 110
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(lr.weeks.indices, id: \.self) { i in
                Rectangle().fill(theme.bar(.build, now: i == lr.weeks.count - 1))
                    .frame(height: max(lr.weeks[i] > 0 ? 3 : 1, CGFloat(lr.weeks[i] / hi) * H))
                    .frame(maxWidth: .infinity)
                    .growBar(i, of: 18)
            }
            Rectangle().strokeBorder(theme.ink, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(height: max(3, CGFloat(lr.cap / hi) * H))
                .frame(maxWidth: .infinity)
        }
        .frame(height: H, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.units.text(lr.spoken))
    }
}

/// A row that says what is set in one sentence and opens in place (Plan the week: When, What, Sport).
struct SummaryRow: View {
    let theme: Theme
    let label: String
    let title: String
    let sub: String
    let open: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(label.uppercased()).studio(11, 500, tracking: 1.32)
                    Text(title).studio(20, 500).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if !sub.isEmpty {
                        Text(sub).studio(14, 500).opacity(0.62).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                ForwardChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 18, height: 18).rotationEffect(.degrees(open ? 270 : 90)).padding(.top, 8)
            }
            .foregroundStyle(theme.ink).padding(.vertical, 16).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel([label, title, sub].filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityValue(open ? "Open" : "Closed")
    }
}

/// "Lifts a week  − 3 +": a count stepped by one. Once stepped it is yours, and a small line
/// hands it back to the planner.
struct CountRow: View {
    let theme: Theme
    let label: String
    let value: Int
    let byHand: Bool
    let most: Int
    let step: (Int) -> Void
    let auto: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).studio(16, 500).foregroundStyle(theme.ink)
                if byHand {
                    Button { Haptics.play(.tick); auto() } label: {
                        Text("Let the app choose").studio(12, 500).underline().foregroundStyle(theme.ink)
                            .padding(.vertical, 8).contentShape(Rectangle()).padding(.vertical, -8)
                    }
                    .buttonStyle(.studio)
                }
            }
            Spacer(minLength: 8)
            round("\u{2212}", "One fewer", on: value > 0) { step(-1) }
            Text("\(value)").studio(18, 500).foregroundStyle(theme.ink).frame(width: 34)
                .accessibilityLabel("\(label): \(value)")
            round("+", "One more", on: value < most) { step(1) }
        }
        .frame(minHeight: 64)
    }

    private func round(_ mark: String, _ says: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tick); action() } label: {
            Text(mark).studio(20, 500).foregroundStyle(theme.ink)
                .frame(width: 44, height: 44).overlay(Circle().strokeBorder(theme.ink.opacity(0.45), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.studio).disabled(!on).opacity(on ? 1 : 0.35)
        .accessibilityLabel("\(says): \(label)")
    }
}
