import SwiftUI
import AppCore
import Engine

/* Train's page: the week as seven days on the colour (WeekStrip), and the sessions of the day you are
   on as cards under it (DayPlan, DayCard in PlanCard.swift). Tap a day and its card shows; Swap asks
   which day to trade with, on the days themselves; a day held and dragged onto another trades too. */

extension AppModel {
    /// The day Train is on: the one tapped, while it is in this week, else today.
    var shownDay: String {
        guard let d = trainDay, day.weekDates.contains(d) else { return day.today }
        return d
    }
    func showDay(_ d: String) {
        trainDay = d == day.today ? nil : d
        trainSwap = []
        markFresh()
    }
    func isDayOff(_ d: String) -> Bool { records["dayoff:\(d)"] != nil }

    /// A change to a day, with Undo on the toast. False when it could not be made.
    @discardableResult func applyDay(_ out: ProgramMore.Outcome) -> Bool {
        if out.isError { if !out.message.isEmpty { showToast(out.message) }; return false }
        write(out.writes)
        let undo = out.undo
        showToast(out.message, undo: { [self] in write(LogSheet.restoreWeek(undo, records: records)) })
        return true
    }
    /// Swap: the days it can trade with light up; with none left this week, the day's options (next week's are there).
    func startSwap(_ d: String) {
        let to = TrainMore.swapDays(d, day: day, records: records, content: content)
        Haptics.play(.tap)
        if to.isEmpty { trainSheet = .dayOptions(d) } else { withAnimation(Motion.collapse.animation) { trainSwap = to } }
    }
    /// The two days trade, and Train follows the session to its new day.
    @discardableResult func tradeDays(_ from: String, with to: String) -> Bool {
        trainSwap = []
        guard from != to else { return false }
        let moved = !trainWeekModel.sessions(on: from).isEmpty
        guard applyDay(TrainMore.moveDay(from, to: to, day: day, records: records, content: content)) else { return false }
        Haptics.play(.thud)
        showDay(moved ? to : from)
        return true
    }
}

/// The seven days: each with its sessions' short names, a tick once done, a dot on today.
struct WeekStrip: View {
    @Environment(AppModel.self) private var app
    let week: TrainWeek
    /// The band's.
    let on: Theme
    @State private var over: String? = nil

    var body: some View {
        // Two sessions on any day: every day keeps room for two names.
        let names = week.days.map { min(2, week.sessions(on: $0.date).count) }.max() ?? 1
        HStack(spacing: 2) {
            ForEach(week.days, id: \.date) { d in cell(d, rows: max(1, names)) }
        }
        .padding(.horizontal, gutter - 8)
        // Laid out to the point: stays at the default text size (VoiceOver reads it; the card grows).
        .dynamicTypeSize(.large)
    }

    private func cell(_ d: TrainWeek.Day, rows: Int) -> some View {
        let list = week.sessions(on: d.date), off = app.isDayOff(d.date)
        let me = d.date == app.shownDay, swapping = !app.trainSwap.isEmpty, can = app.trainSwap.contains(d.date)
        let lit = app.theme.lit
        let did = list.filter { $0.state == .done }.count, done = !list.isEmpty && did == list.count, missed = list.contains { $0.state == .missed }
        let names: [String] = list.isEmpty ? [off ? "Off" : "Rest"] : list.prefix(2).map(\.short)
        return Button { tap(d.date) } label: {
            VStack(spacing: 0) {
                Text(d.name.capitalized).studio(11.5, 500).opacity(0.85)
                VStack(spacing: 2) {
                    ForEach(Array(names.enumerated()), id: \.offset) { _, n in
                        Text(n).studio(11.5, 500, tracking: -0.25).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .opacity(list.isEmpty ? 0.72 : 1)
                .frame(height: rows > 1 ? 34 : 16).padding(.top, 5)
                ZStack {
                    if done { TickMark().stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 11) }
                    else if missed { Text(did > 0 ? "\(did) of \(list.count)" : "Missed").studio(10, 500).lineLimit(1).minimumScaleFactor(0.7) }
                    else if d.today { Circle().fill(me ? lit.button : Tab.train.pop).frame(width: 6, height: 6) }
                }
                .frame(height: 16).padding(.top, 4)
            }
            .foregroundStyle(me ? lit.words : on.ink)
            .padding(.vertical, 10).padding(.horizontal, 1)
            .frame(maxWidth: .infinity)
            .background { if me { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(lit.ground).aboveLines(corner: 14) } }
            .overlay {
                if can || over == d.date { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on.ink.opacity(0.75), lineWidth: 1.5) }
            }
            .opacity(swapping && !me && !can ? 0.4 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .disabled(swapping && !me && !can)
        .accessibilityLabel((swapping && can ? "Swap with " : "") + TrainView.spokenDay(d, list, off: off))
        .accessibilityHint(swapping ? "" : "Shows this day")
        .accessibilityAddTraits(me ? .isSelected : [])
        .accessibilityIdentifier("day-\(d.name.lowercased())")
        // Hold a day and drag it onto another: the two trade.
        .draggable(d.date) { Text(d.name.capitalized).studio(12, 500).padding(10).background(Capsule().fill(app.theme.paper)) }
        .dropDestination(for: String.self) { items, _ in
            guard let from = items.first, week.days.contains(where: { $0.date == from }) else { return false }
            return app.tradeDays(from, with: d.date)
        } isTargeted: { hit in if hit { over = d.date } else if over == d.date { over = nil } }
    }

    private func tap(_ d: String) {
        Haptics.play(.tap)
        let from = app.shownDay
        if app.trainSwap.contains(d) { withAnimation(Motion.collapse.animation) { _ = app.tradeDays(from, with: d) } }
        else { withAnimation(Motion.collapse.animation) { app.showDay(d) } }
    }
}

/// The day's cards, and Add under them.
struct DayPlan: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let week: TrainWeek
    let theme: Theme
    /// Under Start on today's card: the floating button shows once it has scrolled away.
    let logAsPlanned: () -> Void
    /// The card opened to its lifts (-PMScreen trainback, trainwhy, weekdone: open from the start).
    @State private var open: String? = DayPlan.shot ? "0" : nil
    @State private var adding = MotionShots.screen == "trainadd"

    private static var shot: Bool { ["trainback", "trainbackmore", "trainwhy", "weekdone"].contains(MotionShots.screen ?? "") }

    var body: some View {
        let date = app.shownDay, list = week.sessions(on: date), more = extras(date, list)
        VStack(alignment: .leading, spacing: 12) {
            if list.isEmpty && more.isEmpty { restCard(date) }
            ForEach(Array(list.enumerated()), id: \.offset) { i, c in card(String(i), c) }
            ForEach(more, id: \.kind) { p in extra(p) }
            if date == app.day.today, app.trainSwap.isEmpty { TodayNotes(theme: theme) }
            if app.trainSwap.isEmpty, date >= app.day.today {
                VStack(spacing: 0) {
                    add(date, list)
                    if WatchRuns.shared.supported, list.contains(where: { $0.kind == "run" && ($0.state == .now || $0.state == .ahead) }), Day.between(app.day.today, date) < 7 { WatchRunRow(date: date, theme: theme) }
                    if date == app.day.today, EaseOff.spell(day: app.day, records: app.records) == nil { easeRow }
                    if date == app.day.today, NoGym.offered(day: app.day, records: app.records) { noGymRow }
                    if HeatReader.shared.offered, list.contains(where: { $0.kind == "run" && $0.state == .now }) { HeatRow(theme: theme) }
                }
            }
        }
        .padding(.horizontal, gutter)
        .onChange(of: date) { open = nil; adding = false }
    }

    // MARK: a planned or logged session

    private func card(_ id: String, _ c: TrainWeek.Session) -> some View {
        let now: TodayCard? = todays(c)
        let begun: TodayCard? = now?.status == "In progress" ? now : nil
        let asPlanned: Bool = c.state == .done && c.timestamp == nil
        let score: Int? = c.state == .done && week.sessions(on: c.date).last { $0.state == .done } == c ? week.days.first { $0.date == c.date }?.score : nil
        let right: String = [begun == nil ? c.left : begun!.left, begun?.foot ?? c.right, score.map { "Score \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        let lines: [TodayCard.Line] = now?.lines ?? c.lines
        let face = DayFace(id: id, label: label(c), right: right, title: c.title, lines: lines,
                           setsDone: begun?.setsDone ?? 0, setsTotal: begun?.setsTotal ?? 0,
                           lifts: c.kind == "strength", edits: now?.edits ?? false, note: asPlanned ? "As planned" : "", said: c.note,
                           spoken: voice(week.days.first { $0.date == c.date }?.name.capitalized ?? "", c.title, right, begun == nil ? Self.spoken(c.state) : "in progress"),
                           hint: c.state == .done && !asPlanned ? "Shows what you did" : "Shows what is in it")
        return DayCard(face: face, theme: theme, open: open == id, tap: { toggle(id, c) },
                       planned: now != nil && begun == nil && TrainMore.holdArmed(app.liftToday) && c.kind == "strength" ? logAsPlanned : nil) {
            if !app.trainSwap.isEmpty { cancel }
            else {
                switch c.state {
                case .done: CardPill(title: "Open", spoken: voice("Open", c.title), theme: theme, filled: true) { logged(c) }
                case .now:
                    // Mobility the planner placed starts as a guided flow. One under way, a match or a coach's session keeps its own page.
                    CardPill(title: begun?.action ?? "Start", spoken: voice(begun?.action ?? "Start", c.title), theme: theme, filled: true) {
                        if c.flows && begun == nil { Haptics.play(.tap); app.flowOpen = true } else { start(c) }
                    }
                        .background(buttonFoot)
                    if c.kind == "strength" { CardPill(title: "Quick log", theme: theme) { app.trainSheet = .quickLog } }
                    // Swapping and removing today's are in Change, so its buttons stay on one row.
                    change(c.date)
                case .ahead: swap(c.date); remove(c); change(c.date)
                case .missed: change(c.date)
                }
            }
        }
    }

    /// Something begun today that the plan does not hold.
    private func extra(_ p: TodayCard) -> some View {
        let face = DayFace(id: p.kind, label: "Today", right: [p.left, p.foot].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "), title: p.title, lines: p.lines,
                           setsDone: p.setsDone, setsTotal: p.setsTotal, lifts: p.kind == "strength", edits: p.edits, note: "",
                           spoken: voice("Today", p.title, p.foot, "in progress"), hint: "Shows what is in it")
        return DayCard(face: face, theme: theme, open: open == p.kind, tap: { turn(p.kind) }, planned: nil) {
            if app.trainSwap.isEmpty {
                CardPill(title: p.action, spoken: voice(p.action, p.title), theme: theme, filled: true) { begin(p.kind) }.background(buttonFoot)
            } else { cancel }
        }
    }
    private func extras(_ date: String, _ list: [TrainWeek.Session]) -> [TodayCard] {
        guard date == app.day.today else { return [] }
        return app.todayCards.filter { p in p.status == "In progress" && !list.contains { $0.state == .now && TodayCard.kind($0.kind) == p.kind } }
    }

    /// Today's session as the log sheet has it, so its card says Resume, counts its sets and changes its
    /// lifts. Two of a kind on one day can't be told apart from here: they keep Start.
    private func todays(_ c: TrainWeek.Session) -> TodayCard? {
        guard c.state == .now, week.cards.filter({ $0.state == .now && TodayCard.kind($0.kind) == TodayCard.kind(c.kind) }).count == 1 else { return nil }
        return app.todayCards.first { $0.kind == TodayCard.kind(c.kind) && ($0.status == "In progress" || $0.status == "Today") && !$0.lines.isEmpty }
    }

    private func label(_ c: TrainWeek.Session) -> String {
        switch c.state {
        case .done: return c.day + " \u{00B7} Done"
        case .missed: return c.day + " \u{00B7} Missed"
        case .now: return "Today \u{00B7} " + c.day
        case .ahead: return c.day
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

    // MARK: a day with nothing on it

    private func restCard(_ date: String) -> some View {
        let off = app.isDayOff(date), today = date == app.day.today
        let name = week.days.first { $0.date == date }?.name ?? ""
        let title = off ? "Day off" : week.cards.isEmpty ? "Nothing planned" : "Rest"
        let face = DayFace(id: "rest", label: today ? "Today \u{00B7} " + name : name, right: "", title: title, lines: [], spoken: voice(name.capitalized, title), hint: "")
        return DayCard(face: face, theme: theme, open: false, tap: {}, planned: nil) {
            if !app.trainSwap.isEmpty { cancel }
            else if date >= app.day.today {
                // Resting on purpose: the way back is the note under this card, which brings the session back too.
                let spell = EaseOff.spell(day: app.day, records: app.records)
                if !(off && (spell.map { $0.resting && date < $0.back } ?? false)) { CardPill(title: off ? "I can train" : "Day off", spoken: off ? "I can train this day" : "Not training this day", theme: theme) {
                    if let o = TrainMore.dayAction(off ? .on : .off, date: date, day: app.day, records: app.records, content: app.content, charge: app.chargeNow) { app.applyDay(o) }
                } }
                if !week.cards.isEmpty { swap(date) }
                change(date)
            }
        }
    }

    // MARK: the buttons

    private var cancel: some View {
        CardPill(title: "Cancel", spoken: "Cancel the swap", theme: theme) { withAnimation(Motion.collapse.animation) { app.trainSwap = [] } }
    }
    private func swap(_ d: String) -> some View { CardPill(title: "Swap", spoken: "Swap with another day", theme: theme) { app.startSwap(d) } }
    private func change(_ d: String) -> some View { CardPill(title: "Change", spoken: "Change this day", theme: theme) { app.trainSheet = .dayOptions(d) } }
    private func remove(_ c: TrainWeek.Session) -> some View {
        CardPill(title: "Remove", spoken: voice("Remove", c.title), theme: theme) {
            guard let s = c.slot, let o = TrainMore.removeSession(c.date, slot: s, day: app.day, records: app.records) else { return }
            Haptics.play(.tap)
            withAnimation(Motion.collapse.animation) { open = nil; _ = app.applyDay(o) }
        }
    }
    private var buttonFoot: some View {
        GeometryReader { g in Color.clear.preference(key: HeroButtonKey.self, value: g.frame(in: .global).maxY) }
    }

    private func start(_ c: TrainWeek.Session) {
        Haptics.play(.tap)
        if let s = c.slot { app.openLog(date: c.date, slot: s) }
    }
    private func begin(_ kind: String) {
        Haptics.play(.tap)
        app.trainType = kind == "run" ? Cardio.pillType(app.records, today: app.day.today) : kind
        app.openLog()
    }
    /// An old record with no time has no page: its day's options.
    private func logged(_ c: TrainWeek.Session) {
        if let t = c.timestamp { app.pushTrack("workout:\(c.date):\(t)") } else { app.trainSheet = .dayOptions(c.date) }
    }
    private func toggle(_ id: String, _ c: TrainWeek.Session) {
        if c.lines.isEmpty && todays(c) == nil { return }
        turn(id)
    }
    private func turn(_ id: String) {
        Haptics.play(.tap)
        withAnimation(reduce ? nil : .easeInOut(duration: 0.3)) { open = open == id ? nil : id }
    }

    /// Unwell, run down, hurt or away: the days ahead ease off.
    private var easeRow: some View { sheetRow("Not feeling 100%?", "Eases the days ahead", .ease) }
    /// Away from the gym for a few days: the lift days made from what you have.
    private var noGymRow: some View { sheetRow("No gym?", "Changes your lift days to what you have", .noGym) }
    private func sheetRow(_ title: String, _ hint: String, _ sheet: TrainSheet) -> some View {
        VStack(spacing: 0) {
            Button { Haptics.play(.tap); app.trainSheet = sheet } label: {
                HStack {
                    Text(title).studio(16, 500)
                    Spacer()
                    RowChevron(theme: theme)
                }
                .foregroundStyle(theme.ink).lineBox(56).contentShape(Rectangle())
            }
            .buttonStyle(.studio).accessibilityLabel(title).accessibilityHint(hint)
            Rule(theme: theme)
        }
    }

    // MARK: one more on this day

    /// Today it opens to what you can log now; a day ahead opens its options at Add a session.
    @ViewBuilder private func add(_ date: String, _ list: [TrainWeek.Session]) -> some View {
        let today = date == app.day.today, lifts = list.contains { $0.kind == "strength" }
        if today || list.count < 2 {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    Haptics.play(.tap)
                    if today { withAnimation(Motion.collapse.animation) { adding.toggle() } } else { app.trainSheet = .dayAdd(date) }
                } label: {
                    HStack {
                        Text(today && lifts ? "Add cardio or mobility" : "Add a session").studio(16, 500)
                        Spacer()
                        Text(adding ? "\u{2212}" : "+").studio(20, 400)
                    }
                    .foregroundStyle(theme.ink).lineBox(56).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel(today && lifts ? "Add cardio or mobility" : "Add a session")
                if adding {
                    ChipFlow(spacing: 8) {
                        if !lifts {
                            chip("Lift") { begin("strength") }
                            chip("Quick log") { app.trainSheet = .quickLog }
                        }
                        chip("Run") { app.trainType = "run"; app.openLog() }
                        ForEach(CardioKind.all, id: \.key) { k in chip(k.label) { app.openCardio(k.key) } }
                        chip("Mobility") { Haptics.play(.tap); app.flowOpen = true }
                    }
                    .padding(.bottom, 16)
                }
                Rule(theme: theme)
            }
            .padding(.top, 4)
        }
    }
    private func chip(_ s: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { ChipLabel(label: s, on: false, theme: theme) }.buttonStyle(.studio).accessibilityLabel(s)
    }
}
