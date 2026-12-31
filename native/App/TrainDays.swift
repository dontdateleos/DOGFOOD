import SwiftUI
import AppCore
import Engine

/* Train's days: the week as seven days (WeekStrip), the day you are on's main session over them on the
   first screen (DayLead), and the rest of that day under them (DayPlan; the pieces are in PlanCard.swift).
   Tap a day and its session shows; Swap asks which day to trade with, on the days themselves; a day held
   and dragged onto another trades too. */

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

/// The seven days: each with a dot a session (full once done, violet today, an outline ahead) and its short name.
struct WeekStrip: View {
    @Environment(AppModel.self) private var app
    let week: TrainWeek
    let theme: Theme
    @State private var over: String? = nil

    var body: some View {
        // Two sessions on any day: every day keeps room for two names.
        let names = week.days.map { min(2, week.sessions(on: $0.date).count) }.max() ?? 1
        HStack(spacing: 2) {
            ForEach(week.days, id: \.date) { d in cell(d, rows: max(1, names)) }
        }
        .padding(.horizontal, gutter - 8)
        // Laid out to the point: stays at the default text size (VoiceOver reads it).
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(week.say(today: app.day.today, off: app.isDayOff(app.day.today)))
    }

    private func cell(_ d: TrainWeek.Day, rows: Int) -> some View {
        let list = week.sessions(on: d.date), off = app.isDayOff(d.date)
        let me = d.date == app.shownDay, swapping = !app.trainSwap.isEmpty, can = app.trainSwap.contains(d.date)
        let did = list.filter { $0.state == .done }.count, missed = list.contains { $0.state == .missed }
        let names: [String] = list.isEmpty ? [off ? "Off" : ""] : missed ? [did > 0 ? "\(did) of \(list.count)" : "Missed"] : list.prefix(2).map(\.short)
        return Button { tap(d.date) } label: {
            VStack(spacing: 0) {
                Text(d.name.capitalized).studio(12, 500).foregroundStyle(theme.ink.opacity(me || d.today ? 1 : 0.62))
                HStack(spacing: 3) { ForEach(Array(list.prefix(2).enumerated()), id: \.offset) { _, c in dot(c.state) } }
                    .frame(height: 7).padding(.top, 9)
                VStack(spacing: 1) {
                    ForEach(Array(names.enumerated()), id: \.offset) { _, n in
                        Text(n).studio(10.5, 500, tracking: -0.1).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .foregroundStyle(theme.ink.opacity(me ? 1 : 0.62))
                .frame(height: rows > 1 ? 28 : 14, alignment: .top).padding(.top, 7)
            }
            .padding(.vertical, 9).padding(.horizontal, 1)
            .frame(maxWidth: .infinity)
            // Another day than today is the one shown: said with a tile.
            .background { if me, !d.today || swapping { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.ink.opacity(0.07)) } }
            .overlay {
                if can || over == d.date { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.ink.opacity(0.6), lineWidth: 1.2) }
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
        .draggable(d.date) { Text(d.name.capitalized).studio(12, 500).padding(10).background(Capsule().fill(theme.paper)) }
        .dropDestination(for: String.self) { items, _ in
            guard let from = items.first, week.days.contains(where: { $0.date == from }) else { return false }
            return app.tradeDays(from, with: d.date)
        } isTargeted: { hit in if hit { over = d.date } else if over == d.date { over = nil } }
    }

    @ViewBuilder private func dot(_ s: TrainWeek.Session.State) -> some View {
        switch s {
        case .done: Circle().fill(theme.ink.opacity(0.62)).frame(width: 7, height: 7)
        case .now: Circle().fill(theme.mode == .white ? Tab.train.band : theme.accent(.train)).frame(width: 7, height: 7)
        case .ahead: Circle().strokeBorder(theme.ink.opacity(0.62), lineWidth: 1).frame(width: 7, height: 7)
        case .missed: Circle().fill(Standing.Level.fair.color).frame(width: 7, height: 7)
        }
    }

    private func tap(_ d: String) {
        Haptics.play(.tap)
        let from = app.shownDay
        if app.trainSwap.contains(d) { withAnimation(Motion.collapse.animation) { _ = app.tradeDays(from, with: d) } }
        else { withAnimation(Motion.collapse.animation) { app.showDay(d) } }
    }
}

/// The sessions of the day you are on, with their words and buttons.
@MainActor struct DayItems {
    let app: AppModel
    let week: TrainWeek
    let logAsPlanned: () -> Void
    private var date: String { app.shownDay }

    /// The one the first screen names (one under way, else the next to do, else the last done), then the others.
    var all: [DayItem] {
        let list = week.sessions(on: date), more = extras(list)
        guard !list.isEmpty || !more.isEmpty else { return [rest] }
        let begun = list.firstIndex { todays($0)?.status == "In progress" }
        var out: [DayItem] = []
        if begun == nil, !more.isEmpty {
            for p in more { out.append(extra(p)) }
            for (i, c) in list.enumerated() { out.append(item(String(i), c)) }
            return out
        }
        let next: Int? = list.firstIndex { $0.state == .now } ?? list.firstIndex { $0.state == .ahead || $0.state == .missed }
        let lead: Int = begun ?? next ?? (list.count - 1)
        out.append(item(String(lead), list[lead]))
        for (i, c) in list.enumerated() where i != lead { out.append(item(String(i), c)) }
        for p in more { out.append(extra(p)) }
        return out
    }

    // MARK: a planned or logged session

    private func item(_ id: String, _ c: TrainWeek.Session) -> DayItem {
        let now: TodayCard? = todays(c)
        let begun: TodayCard? = now?.status == "In progress" ? now : nil
        let asPlanned: Bool = c.state == .done && c.timestamp == nil
        let score: Int? = c.state == .done && week.sessions(on: c.date).last { $0.state == .done } == c ? week.days.first { $0.date == c.date }?.score : nil
        let day = c.date == app.day.today ? "Today" : c.day.capitalized
        let state: String = c.state == .done ? "Done" : c.state == .missed ? "Missed" : ""
        let left: String = begun?.left ?? c.left, right: String = begun?.foot ?? c.right
        let label: String = [day, state, left, right, score.map { "Score \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        let face = DayFace(id: id, label: label, title: c.title, lines: now?.lines ?? c.lines,
                           setsDone: begun?.setsDone ?? 0, setsTotal: begun?.setsTotal ?? 0,
                           lifts: c.kind == "strength", edits: now?.edits ?? false, note: asPlanned ? "As planned" : "", said: c.note,
                           spoken: voice(week.days.first { $0.date == c.date }?.name.capitalized ?? "", c.title, left, right, begun == nil ? Self.spoken(c.state) : "in progress"))
        var main: DayButton? = nil, more: [DayButton] = []
        switch c.state {
        case .done: main = DayButton(title: "Open", spoken: voice("Open", c.title)) { logged(c) }
        case .now:
            let word = begun?.action ?? "Start"
            // Mobility the planner placed starts as a guided flow. One under way, a match or a coach's session keeps its own page.
            main = DayButton(title: word, spoken: voice(word, c.title), look: .main) {
                if c.flows && begun == nil { Haptics.play(.tap); app.flowOpen = true } else { start(c) }
            }
            if c.kind == "strength" { more.append(DayButton(title: "Quick log", spoken: "Quick log") { app.trainSheet = .quickLog }) }
            // Swapping and removing today's are in Change.
            more.append(change)
        case .ahead: main = swap; more = [remove(c), change].compactMap { $0 }
        case .missed: main = change
        }
        if !app.trainSwap.isEmpty { main = cancel; more = [] }
        let holds = now != nil && begun == nil && TrainMore.holdArmed(app.liftToday) && c.kind == "strength"
        return DayItem(face: face, main: main, more: more, planned: holds ? logAsPlanned : nil)
    }

    /// Something begun today that the plan does not hold.
    private func extra(_ p: TodayCard) -> DayItem {
        let label = ["Today", p.left, p.foot].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        let face = DayFace(id: p.kind, label: label, title: p.title, lines: p.lines, setsDone: p.setsDone, setsTotal: p.setsTotal,
                           lifts: p.kind == "strength", edits: p.edits, spoken: voice("Today", p.title, p.foot, "in progress"))
        return DayItem(face: face, main: app.trainSwap.isEmpty ? DayButton(title: p.action, spoken: voice(p.action, p.title), look: .main) { begin(p.kind) } : cancel, more: [], planned: nil)
    }
    private func extras(_ list: [TrainWeek.Session]) -> [TodayCard] {
        guard date == app.day.today else { return [] }
        return app.todayCards.filter { p in p.status == "In progress" && !list.contains { $0.state == .now && TodayCard.kind($0.kind) == p.kind } }
    }

    /// Today's session as the log sheet has it, so it says Resume, counts its sets and changes its
    /// lifts. Two of a kind on one day can't be told apart from here: they keep Start.
    private func todays(_ c: TrainWeek.Session) -> TodayCard? {
        guard c.state == .now, week.cards.filter({ $0.state == .now && TodayCard.kind($0.kind) == TodayCard.kind(c.kind) }).count == 1 else { return nil }
        return app.todayCards.first { $0.kind == TodayCard.kind(c.kind) && ($0.status == "In progress" || $0.status == "Today") && !$0.lines.isEmpty }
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

    private var rest: DayItem {
        let off = app.isDayOff(date), today = date == app.day.today
        let name = week.days.first { $0.date == date }?.name.capitalized ?? ""
        let title = off ? "Day off" : week.cards.isEmpty ? "Nothing planned" : "Rest"
        // What comes next, on the day itself.
        let next = today ? week.cards.first { $0.state == .ahead } : nil
        let label = today ? "Today" + (next.map { " \u{00B7} Next: \($0.title), \($0.day.capitalized)" } ?? "") : name
        let face = DayFace(id: "rest", label: label, title: title, lines: [], spoken: voice(name, title))
        var main: DayButton? = nil, more: [DayButton] = []
        if !app.trainSwap.isEmpty { main = cancel }
        else if date >= app.day.today {
            if week.cards.isEmpty { main = DayButton(title: "Plan", spoken: "Plan", look: .main) { Haptics.play(.tap); app.switchTab(.build) } } else { main = swap }
            // Resting on purpose: the way back is the note under the days, which brings the session back too.
            let spell = EaseOff.spell(day: app.day, records: app.records)
            if !(off && (spell.map { $0.resting && date < $0.back } ?? false)) {
                more.append(DayButton(title: off ? "I can train" : "Day off", spoken: off ? "I can train this day" : "Not training this day") {
                    if let o = TrainMore.dayAction(off ? .on : .off, date: date, day: app.day, records: app.records, content: app.content, charge: app.chargeNow) { app.applyDay(o) }
                })
            }
            more.append(change)
        }
        return DayItem(face: face, main: main, more: more, planned: nil)
    }

    // MARK: the buttons

    private var cancel: DayButton {
        DayButton(title: "Cancel", spoken: "Cancel the swap") { withAnimation(Motion.collapse.animation) { app.trainSwap = [] } }
    }
    private var swap: DayButton { let d = date; return DayButton(title: "Swap", spoken: "Swap with another day") { app.startSwap(d) } }
    private var change: DayButton { let d = date; return DayButton(title: "Change", spoken: "Change this day") { app.trainSheet = .dayOptions(d) } }
    private func remove(_ c: TrainWeek.Session) -> DayButton? {
        guard let s = c.slot else { return nil }
        return DayButton(title: "Remove", spoken: voice("Remove", c.title)) {
            guard let o = TrainMore.removeSession(c.date, slot: s, day: app.day, records: app.records) else { return }
            Haptics.play(.tap)
            withAnimation(Motion.collapse.animation) { _ = app.applyDay(o) }
        }
    }
    private func start(_ c: TrainWeek.Session) {
        Haptics.play(.tap)
        if let s = c.slot { app.openLog(date: c.date, slot: s) }
    }
    func begin(_ kind: String) {
        Haptics.play(.tap)
        app.trainType = kind == "run" ? Cardio.pillType(app.records, today: app.day.today) : kind
        app.openLog()
    }
    /// An old record with no time has no page: its day's options.
    private func logged(_ c: TrainWeek.Session) {
        if let t = c.timestamp { app.pushTrack("workout:\(c.date):\(t)") } else { app.trainSheet = .dayOptions(c.date) }
    }
}

/// The day's main session on the first screen; a tap on its name goes down to what is in it.
struct DayLead: View {
    @Environment(AppModel.self) private var app
    let item: DayItem
    let theme: Theme
    let tap: () -> Void
    var body: some View {
        let at = app.day.weekDates.firstIndex(of: app.shownDay)
        DayHead(item: item, theme: theme, asks: app.trainSwap.isEmpty ? nil : at.map { "Swap \(TrainMore.dayFull[$0]) with which day?" },
                hint: "Shows what is in it", tap: tap)
            .background(buttonFoot)
    }
    /// The floating button shows once this has scrolled away.
    private var buttonFoot: some View {
        GeometryReader { g in Color.clear.preference(key: HeroButtonKey.self, value: g.frame(in: .global).maxY) }
    }
}

/// Under the days: what is in the main session, the day's others, and Add.
struct DayPlan: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let week: TrainWeek
    let items: DayItems
    let theme: Theme
    /// The first screen names the main session (not when it says welcome back).
    var led = true
    /// Another session opened to what is in it.
    @State private var open: String? = nil
    @State private var adding = MotionShots.screen == "trainadd"

    var body: some View {
        let date = app.shownDay, all = items.all, others = led ? Array(all.dropFirst()) : all
        VStack(alignment: .leading, spacing: 18) {
            // What bears on today first: a session missed, a spell off, race week.
            if date == app.day.today, app.trainSwap.isEmpty { TodayNotes(theme: theme) }
            if led { DayMore(item: all[0], theme: theme) }
            ForEach(others, id: \.face.id) { x in other(x) }
            if app.trainSwap.isEmpty, date >= app.day.today {
                let list = week.sessions(on: date)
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

    private func other(_ x: DayItem) -> some View {
        let on = open == x.face.id
        return VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            DayHead(item: x, theme: theme, hint: on ? "Closes it" : "Shows what is in it") {
                Haptics.play(.tap)
                withAnimation(reduce ? nil : .easeInOut(duration: 0.3)) { open = on ? nil : x.face.id }
            }
            .padding(.vertical, 16)
            DayMore(item: x, theme: theme, lines: on)
        }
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
                            chip("Lift") { items.begin("strength") }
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
