import SwiftUI
import AppCore
import Engine
import StoreCore

/* Small sheets for Train and the log sheet, on the sheet spring and the Train band:
   Swap exercise and Add a lift (a list to pick from), Edit tags, the daily injury check and the
   day options (Change today's plan, or a day tapped on the week). */

/// The sheet's frame, as the old app's Studio sheets: the tab's band at the top, a round ×, the
/// title big and thin over a hairline, then the content; `gap` leaves the screen above it dimmed.
struct StudioSheetFrame<Content: View>: View {
    @Environment(AppModel.self) private var app
    let title: String
    var gap: CGFloat = 0
    /// A day's options: the date sits small, on the close button's line.
    var compact = false
    /// The title's size: 40, or 30 for a .lift-sheet-head title (Injury check), which sits right under the close button.
    var titleSize: CGFloat = 40
    /// The tab whose colour the top wears.
    var tab: Tab = .train
    let close: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        let theme = app.theme
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                let on = theme.on(tab)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        if compact {
                            Text(title).studio(22, 300, tracking: -0.44).foregroundStyle(on.ink).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Spacer()
                        CloseButton(theme: on, action: close)
                    }
                    // Full height, the button clears the status bar.
                    .padding(.top, gap > 0 ? 22 : max(geo.safeAreaInsets.top, 50) + 8)
                    if !compact {
                        // Beside the close button on a card sheet, so it stops short of it.
                        Text(title).studio(titleSize, 300, tracking: titleSize < 40 ? -1.5 : -1.2).foregroundStyle(on.ink).lineLimit(2).minimumScaleFactor(0.7)
                            .padding(.trailing, gap > 0 ? 56 : 0)
                            .sheetTitleRise().padding(.top, gap > 0 ? -38 : (titleSize < 40 ? 2 : 0))
                    }
                }
                .bandTop(theme.band(tab), paper: theme.paper, foot: 8, fade: 90, bleed: gutter)
                .padding(.bottom, 34)
                content()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, gutter).padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.paper)
            .padding(.top, gap)
        }
        .ignoresSafeArea(.container, edges: [.top, .bottom])
    }
}

/// A list to pick one from: Swap exercise (with a lead line) or Add a lift (with a search).
struct PickListSheet: View {
    @Environment(AppModel.self) private var app
    struct Item: Identifiable { var id: String; var title: String; var sub: String; var also: String = "" }
    let title: String
    let lead: String?
    let items: [Item]
    let search: Bool
    let pick: (Item) -> Void
    let close: () -> Void
    /// Swap lift: each row has Pin beside Use, as the web's s3-pinb (settings:pinnedExercises).
    var pinnable = false
    /// Swap: a pick is used in place of a lift, not added; `more` is found by the search only.
    var using = false
    var more: [Item] = []
    @State private var q = ""

    private var pinned: [String] { app.records["settings:pinnedExercises"]?.array?.compactMap(\.string) ?? [] }
    private func togglePin(_ id: String) {
        var list = pinned
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
        app.write([(key: "settings:pinnedExercises", value: .array(list.map { .string($0) }))])
        Haptics.play(.tick)
    }

    var body: some View {
        let theme = app.theme
        StudioSheetFrame(title: title, gap: 105, close: close) {
            if let lead { Text(lead).studio(15, 400).foregroundStyle(theme.ink).padding(.vertical, 8).fixedSize(horizontal: false, vertical: true) }
            if search {
                TextField("Search a lift", text: $q)
                    .font(Inter.font(16, 400)).foregroundStyle(theme.ink)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(.horizontal, 14).frame(height: 46)
                    .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
                    .padding(.vertical, 8)
                    .onAppear { if FoodStore.shot == "addliftfind" { q = "smith" } }
            }
            let shown = q.isEmpty ? items : (items + more).filter { $0.title.localizedCaseInsensitiveContains(q) || ExerciseCatalog.matches($0.title + " " + $0.also, q) }
            let typed = q.trimmingCharacters(in: .whitespaces)
            // Add a lift takes any name, as the web's free-typed row: one not in the library goes in as typed.
            if search, !typed.isEmpty, !(items + more).contains(where: { $0.title.caseInsensitiveCompare(typed) == .orderedSame }) {
                Button { pick(Item(id: typed, title: typed, sub: "")) } label: {
                    HStack {
                        Text((using ? "Use" : "Add") + " \u{201C}\(typed)\u{201D}").studio(16, 500).foregroundStyle(theme.ink)
                        Spacer()
                        Text(using ? "USE" : "ADD").studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                    }
                    .frame(minHeight: 56).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
            } else if shown.isEmpty {
                Text(search ? "No lift by that name." : "No other exercises for this area.").studio(15, 400).foregroundStyle(theme.dim).padding(.vertical, 12)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(shown.prefix(60)) { it in
                        Button { pick(it) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(it.title).studio(16, 400).foregroundStyle(theme.ink)
                                    if !it.sub.isEmpty { Text(it.sub).studio(12, 400).foregroundStyle(theme.dim) }
                                }
                                Spacer()
                                Text(search && !using ? "ADD" : "USE").studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                                if pinnable { Spacer().frame(width: 64) }
                            }
                            .frame(minHeight: 56).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                        .overlay(alignment: .trailing) {
                            if pinnable {
                                let on = pinned.contains(it.id)
                                Button { togglePin(it.id) } label: {
                                    Text(on ? "PINNED" : "PIN").studio(10, 500, tracking: 0.8).foregroundStyle(on ? theme.paper : theme.ink)
                                        .padding(.horizontal, 8).frame(height: 26)
                                        .background(Capsule().fill(on ? theme.ink : .clear))
                                        .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                                        .padding(.vertical, 9).padding(.leading, 6).contentShape(Rectangle()).padding(.vertical, -9).padding(.leading, -6)
                                }
                                .buttonStyle(.studio)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        Rule(theme: theme)
                    }
                }
            }
            .frame(maxHeight: 420)
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

/// Edit tags: the lift's area and movement, as the row's selects.
struct TagsSheet: View {
    @Environment(AppModel.self) private var app
    let name: String
    let areas: [(key: String, label: String)]
    let movements: [(key: String, label: String)]
    @State var area: String
    @State var movement: String
    let save: (String, String) -> Void
    let close: () -> Void

    var body: some View {
        let theme = app.theme
        StudioSheetFrame(title: "Edit tags", gap: 300, close: close) {
            Text(name).studio(22, 300).foregroundStyle(theme.ink).padding(.vertical, 8)
            Text("AREA").studio11dim(theme).padding(.top, 8)
            Picker("Area", selection: $area) { ForEach(areas, id: \.key) { Text($0.label).tag($0.key) } }
                .pickerStyle(.menu).tint(theme.ink)
            Text("MOVEMENT").studio11dim(theme).padding(.top, 12)
            Picker("Movement", selection: $movement) { ForEach(movements, id: \.key) { Text($0.label).tag($0.key) } }
                .pickerStyle(.menu).tint(theme.ink)
            PillButton(title: "Save", theme: theme, size: .wide) { save(area, movement) }
                .padding(.top, 22)
        }
    }
}

/// The daily injury check (openInjuryCheckSheet): 0-10 per live injury, opening on the last
/// rating (outlined), the red-flag chips, and a button that says what saving will mean.
struct InjuryCheckSheet: View {
    @Environment(AppModel.self) private var app
    let items: [TrainMore.InjuryItem]
    let close: () -> Void
    @State private var picks: [Int] = []
    @State private var flags: [[String]] = []

    var body: some View {
        let theme = app.theme
        StudioSheetFrame(title: "Injury check", titleSize: 30, close: close) {
            // The items scroll (three injuries or large text run past the screen); the button stays under them.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, it in item(i, it, theme) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            PillButton(title: TrainMore.injuryButton(items, picks: picks.isEmpty ? items.map(\.last) : picks), theme: theme, size: .wide) {
                let r = TrainMore.saveInjuryCheck(items, picks: picks, flags: flags, records: app.records, day: app.day)
                app.write(r.writes)
                // Opened from its card on Train: the card is answered now.
                if let c = app.injuryCard {
                    app.write(TrainMore.decide(c, accepted: true, today: app.day.today, nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(),
                                               records: app.records, content: app.content))
                }
                close()
                app.showToast(r.toast)
            }
            .padding(.top, 22)
        }
        .onDisappear { app.injuryCard = nil }
        .onAppear {
            picks = items.map(\.last)
            flags = items.map { $0.chips.filter(\.on).map(\.key) }
        }
    }

    @ViewBuilder private func item(_ i: Int, _ it: TrainMore.InjuryItem, _ theme: Theme) -> some View {
        Text(it.question.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).padding(.top, i == 0 ? 16 : 26)
        ScaleChips(theme: theme, values: Array(0...10), picked: picks.indices.contains(i) ? picks[i] : nil, marked: it.last, spoken: it.part) { v in
            if picks.indices.contains(i) { picks[i] = v }
        }
        .padding(.top, 12)
        Text(it.hint).studio(12, 500).foregroundStyle(theme.dim).padding(.top, 8)
        Text("ANY OF THESE?").kicker().foregroundStyle(theme.dim).padding(.top, 20)
        FlowChips(chips: it.chips.map(\.label), on: onLabels(i, it), theme: theme) { label in
            guard flags.indices.contains(i), let c = it.chips.first(where: { $0.label == label }) else { return }
            if let k = flags[i].firstIndex(of: c.key) { flags[i].remove(at: k) } else { flags[i].append(c.key) }
        }
        .padding(.top, 10)
    }

    private func onLabels(_ i: Int, _ it: TrainMore.InjuryItem) -> Set<String> {
        guard flags.indices.contains(i) else { return [] }
        return Set(it.chips.filter { flags[i].contains($0.key) }.map(\.label))
    }
}

/// A 0–10 (or 1–10) scale as chips in two rows, 44 pt tall to the finger; `marked` outlines last
/// time's answer, and VoiceOver says so.
struct ScaleChips: View {
    let theme: Theme
    let values: [Int]
    let picked: Int?
    var marked: Int? = nil
    /// What VoiceOver says before the number ("Left knee, 4").
    let spoken: String
    let pick: (Int) -> Void
    private var perRow: Int { (values.count + 1) / 2 }
    var body: some View {
        VStack(spacing: 2) {
            row(Array(values.prefix(perRow)))
            row(Array(values.dropFirst(perRow)))
        }
    }
    private func row(_ vs: [Int]) -> some View {
        HStack(spacing: 6) {
            ForEach(vs, id: \.self) { v in chip(v) }
            // A short second row keeps the first row's chip widths.
            ForEach(0..<max(0, perRow - vs.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity).frame(height: 1).accessibilityHidden(true)
            }
        }
    }
    private func chip(_ v: Int) -> some View {
        let on: Bool = picked == v
        let last: Bool = marked == v
        return Button { pick(v) } label: {
            ChipLabel(label: "\(v)", on: on, theme: theme, fill: true, pad: 0, marked: last)
                .padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(words(v, last))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
    private func words(_ v: Int, _ last: Bool) -> String {
        let base: String = spoken + ", " + String(v)
        return last ? base + ", last time" : base
    }
}

/// Chips that wrap onto as many lines as they need.
struct FlowChips: View {
    let chips: [String]
    let on: Set<String>
    let theme: Theme
    let tap: (String) -> Void
    var body: some View {
        // .ic-flag: 11 pt, 40 high, and each row's chips grow to fill it (flex: 1 0 auto).
        TrainChipLayout(spacing: 6, fill: true) {
            ForEach(chips, id: \.self) { c in
                let sel = on.contains(c)
                Button { tap(c) } label: {
                    ChipLabel(label: c, on: sel, theme: theme, fill: true, pad: 12)
                }
                .buttonStyle(.studio)
            }
        }
    }
}

struct TrainChipLayout: Layout {
    var spacing: CGFloat = 8
    /// Share each row's spare width among its chips, as flex-grow.
    var fill = false
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0 && x + z.width > w { x = 0; y += row + spacing; row = 0 }
            x += z.width + spacing; row = max(row, z.height)
        }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // Break into rows first, then place each row, its spare width shared when filling.
        var rows: [[(LayoutSubview, CGSize)]] = [[]]
        var x: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0 && x + z.width > b.width { rows.append([]); x = 0 }
            rows[rows.count - 1].append((s, z)); x += z.width + spacing
        }
        var y = b.minY
        for r in rows where !r.isEmpty {
            let used = r.reduce(0) { $0 + $1.1.width } + spacing * CGFloat(r.count - 1)
            let extra = fill ? max(0, b.width - used) / CGFloat(r.count) : 0
            var px = b.minX, h: CGFloat = 0
            for (s, z) in r {
                let w = z.width + extra
                s.place(at: CGPoint(x: px, y: y), proposal: ProposedViewSize(width: w, height: z.height))
                px += w + spacing; h = max(h, z.height)
            }
            y += h + spacing
        }
    }
}

/// The day options sheet (openDayActions, Studio): what is on the day, today's Charge note, then
/// Trim it · Swap days · Different session · Edit · Remove, each opening its choices; Swap days shows the week's days.
struct DayOptionsSheet: View {
    @Environment(AppModel.self) private var app
    let date: String
    let close: () -> Void
    @State private var open: String? = nil
    /// "Add a session": the slot waiting for a type, picked in place as the web's "What did you do?".
    @State private var addSlot: String? = nil

    var body: some View {
        let theme = app.theme
        let o = TrainMore.dayOptions(date, day: app.day, records: app.records, content: app.content, charge: app.chargeNow)
        StudioSheetFrame(title: o.title, gap: 105, compact: true, close: close) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(o.now.enumerated()), id: \.offset) { _, n in
                    HStack(spacing: 10) {
                        Text(n.title).studio(30, 300, tracking: -0.45)
                        if let s = n.slot { Text(s).studio(11, 500, tracking: 0.99).foregroundStyle(theme.dim) }
                    }
                    .foregroundStyle(theme.ink)
                }
            }
            .padding(.vertical, 10)
            if let n = o.note {
                HStack(alignment: .top, spacing: 12) {
                    Text(n).studio(16, 400).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(theme.ink)
                .padding(.vertical, 6)
                .calloutRule(theme)
                .padding(.top, 8)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(o.rows, id: \.key) { r in
                        Button { tapRow(r, o) } label: {
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 8) {
                                        Text(r.title).studio(17, 500)
                                        if let t = r.tag { Text(t).studio(12, 500).padding(.horizontal, 10).lineBox(24).overlay(Capsule().strokeBorder(theme.ink.opacity(0.5), lineWidth: 1)) }
                                    }
                                    Text(r.sub).studio(14, 400).foregroundStyle(theme.dim)
                                }
                                Spacer()
                                RowChevron(theme: theme)
                            }
                            .foregroundStyle(theme.ink)
                            .frame(minHeight: 64).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                        if open == r.key {
                            if r.key == "move" { moveStrip(o, theme) } else if r.key == "edit", addSlot != nil { typePick(theme) } else {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(r.subs.enumerated()), id: \.offset) { _, s in
                                        Button { act(s) } label: {
                                            Text(s.label).studio(15, 400).foregroundStyle(theme.ink).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.leading, 16).contentShape(Rectangle())
                                        }
                                        .buttonStyle(.studio)
                                    }
                                }
                            }
                        }
                        Rule(theme: theme)
                    }
                    if o.startAsPlanned {
                        PillButton(title: "Start as planned", theme: theme, size: .wide) {
                            close(); startPlanned()
                        }
                        .padding(.top, 18)
                    }
                    if o.locked { Text(o.tip).studio(13, 400).foregroundStyle(theme.dim).padding(.top, 14) }
                }
            }
            .frame(maxHeight: 520)
        }
    }

    private func moveStrip(_ o: TrainMore.DayOptions, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SWAP WITH").studio11dim(theme)
            HStack(spacing: o.strip.count > 6 ? 4 : 6) {
                ForEach(o.strip, id: \.date) { c in
                    Button { move(to: c.date) } label: {
                        VStack(spacing: 2) {
                            Text(c.wd).studio(11, 500, tracking: 0.66)
                            Text(c.dn).studio(18, 400)
                            VStack(spacing: 0) {
                                ForEach(Array(c.marks.enumerated()), id: \.offset) { _, m in Text(SwapWord.of(m)).studio(11, 500).lineLimit(1).minimumScaleFactor(0.7) }
                            }
                            .frame(height: 28, alignment: .top)
                        }
                        .foregroundStyle(c.isSelf ? theme.paper : theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 84)
                        .background(RoundedRectangle(cornerRadius: 12).fill(c.isSelf ? theme.ink : .clear))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.line, lineWidth: 1))
                        .opacity(c.disabled && !c.isSelf ? 0.4 : 1)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(ProgramMore.dateWords(c.date, today: app.day.today) + (c.isSelf ? ", this session" : c.marks.isEmpty ? ", free" : ", has a session"))
                    .buttonStyle(.studio)
                    .disabled(c.disabled)
                }
            }
            Text("Quicker: tap See the week on Train, hold a day and drag it onto another.").studio(12, 400).foregroundStyle(theme.dim)
        }
        .padding(.bottom, 12)
    }

    private func typePick(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // A day still ahead is planned (a machine is not: it is logged on its day).
            let ahead: Bool = date > app.day.today
            let kinds: [(String, String)] = ahead ? [("strength", "Lift"), ("run", "Run"), ("mobility", "Stretch")]
                : [("strength", "Lifted"), ("run", "Ran"), ("cardio", "Cardio"), ("mobility", "Stretched")]
            Text(ahead ? "WHAT WILL YOU DO?" : "WHAT DID YOU DO?").studio11dim(theme)
            HStack(spacing: 8) {
                ForEach(kinds, id: \.0) { t in
                    Button { place(t.0) } label: {
                        Text(t.1).studio(15, 500).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.studio)
                }
            }
        }
        .padding(.leading, 16).padding(.bottom, 14)
    }

    private func place(_ type: String) {
        guard let slot = addSlot else { return }
        close()
        app.placeSession(type, on: date, slot: slot)
    }

    /// The first session planned that day and not yet logged.
    private func startPlanned() {
        for s in ["am", "pm"] {
            guard let type = app.records.object("weekplan:\(date):\(s)")?.string("type"),
                  Today.findLoggedSession(app.records, date: date, slot: s, type: type) == nil else { continue }
            app.openLog(date: date, slot: s)
            return
        }
        app.openLogAnySlot()
    }

    private func tapRow(_ r: TrainMore.DayOptions.OptRow, _ o: TrainMore.DayOptions) {
        if r.key == "trim", let s = r.subs.first { act(s); return }
        if r.key != "move", r.subs.count == 1 { act(r.subs[0]); return }
        withAnimation(Motion.collapse.calm) { addSlot = nil; open = open == r.key ? nil : r.key }
    }

    private func act(_ s: TrainMore.DayOptions.Sub) {
        if s.act == .add { withAnimation(Motion.collapse.calm) { open = "edit"; addSlot = s.slot ?? "am" }; return }
        if s.act == .edit {
            close()
            // The log sheet logs today, so today's sessions open there, on the picked session.
            // Another day opens there too, on that day's session (openBlockEditor(date, slot, block)).
            if let slot = s.slot { app.openLog(date: date, slot: slot) }
            return
        }
        guard let out = TrainMore.dayAction(s.act, date: date, slot: s.slot, sessionType: app.trainType, day: app.day, records: app.records, content: app.content, charge: app.chargeNow) else { return }
        close()
        apply(out)
    }
    private func move(to: String) {
        let out = TrainMore.moveDay(date, to: to, day: app.day, records: app.records, content: app.content)
        close()
        apply(out)
    }
    private func apply(_ out: ProgramMore.Outcome) {
        app.applyDay(out)
    }
}

/// What a day on the move strip has on it, in a word.
enum SwapWord {
    static func of(_ kind: String) -> String { ["strength": "Lift", "run": "Run", "mobility": "Mobility", "\u{00D7}": "Off"][kind] ?? "Session" }
}

extension AppModel {
    /// placeBlock, then the editor: the log sheet on the session just placed, in its own slot (a second session does
    /// not open the first).
    func placeSession(_ type: String, on date: String, slot: String) {
        // Cardio other than a run is not planned: its form, on that day.
        if type == "cardio" { Haptics.play(.tick); openLog(date: date, slot: slot, type: "cardio"); return }
        let w = LogSheet.withMirrors(PlanKeep.marking([TrainMore.placeBlock(date: date, slot: slot, type: type)]), records: records)
        let before: [RecordWrite] = w.map { (key: $0.key, value: records[$0.key]) }
        write(w)
        showToast(TrainMore.scheduledToast(type), undo: { [self] in logOpen = false; write(before) })
        Haptics.play(.tick)
        openLog(date: date, slot: slot)
        if type == "strength" { logStage = .lifts }
    }
}

/// Everything the plus on Train can do: one more session on a day, or a change to the week.
struct AddSheet: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var day: String? = nil
    @State private var more = MotionShots.screen == "trainmore"
    /// Under More: the machines fewer people use.
    private static let rare: Set<String> = ["elliptical", "incline", "other"]

    var body: some View {
        let theme = app.theme, today = app.day.today, week = app.trainWeekModel
        // Two sessions fill a day; today always takes what you have just done.
        let days = week.days.map(\.date).filter { $0 == today || ($0 > today && week.sessions(on: $0).count < 2) }
        let d = day ?? (days.contains(app.shownDay) ? app.shownDay : today)
        StudioSheetFrame(title: "Add", gap: 105, close: close) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ChipFlow(spacing: 8) {
                        ForEach(days, id: \.self) { x in
                            Button { Haptics.play(.tick); day = x } label: { ChipLabel(label: name(x), on: x == d, theme: theme) }
                                .buttonStyle(.studio).accessibilityLabel(name(x)).accessibilityAddTraits(x == d ? .isSelected : []).accessibilityIdentifier("add-day-" + name(x).lowercased())
                        }
                    }
                    Rule(theme: theme).padding(.vertical, 20)
                    ChipFlow(spacing: 8) {
                        if d == today {
                            if !week.sessions(on: d).contains(where: { $0.kind == "strength" }) { chip("Lift") { begin("strength") } }
                            chip("Run") { app.trainType = "run"; app.openLog() }
                            chip("Mobility") { app.flowOpen = true }
                            ForEach(CardioKind.all.filter { more || !Self.rare.contains($0.key) }, id: \.key) { k in chip(k.label) { app.openCardio(k.key) } }
                            if !more { Button { Haptics.play(.tick); withAnimation(Motion.collapse.calm) { more = true } } label: { ChipLabel(label: "More", on: false, theme: theme) }.buttonStyle(.studio).accessibilityLabel("More") }
                        } else {
                            chip("Lift") { plan("strength", d) }
                            chip("Run") { plan("run", d) }
                            chip("Mobility") { plan("mobility", d) }
                        }
                    }
                    if d == today {
                        row("Already done it? Quick log", "Type your lifts as a note", theme) { app.trainSheet = .quickLog }.padding(.top, 14)
                    }
                    Text("Or change the week").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 26).padding(.bottom, 6)
                    Rule(theme: theme)
                    if EaseOff.spell(day: app.day, records: app.records) == nil { row("Not feeling 100%?", "Eases the days ahead", theme) { app.trainSheet = .ease } }
                    if NoGym.offered(day: app.day, records: app.records) { row("No gym?", "Changes your lift days to what you have", theme) { app.trainSheet = .noGym } }
                }
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func name(_ d: String) -> String { d == app.day.today ? "Today" : app.trainWeekModel.days.first { $0.date == d }?.name.capitalized ?? "" }
    private func begin(_ kind: String) { app.trainType = kind; app.openLog() }
    private func plan(_ type: String, _ d: String) {
        let slot = ["am", "pm"].first { app.records["weekplan:\(d):\($0)"] == nil } ?? "am"
        app.placeSession(type, on: d, slot: slot)
    }
    /// Closes the sheet, then does it.
    private func chip(_ s: String, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tap); close(); tap() } label: { ChipLabel(label: s, on: false, theme: app.theme) }.buttonStyle(.studio).accessibilityLabel(s)
    }
    private func row(_ title: String, _ hint: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button { Haptics.play(.tap); tap() } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).studio(16, 500)
                        Text(hint).studio(13, 500).foregroundStyle(theme.dim)
                    }
                    Spacer()
                    RowChevron(theme: theme)
                }
                .foregroundStyle(theme.ink).frame(minHeight: 64).contentShape(Rectangle())
            }
            .buttonStyle(.studio).accessibilityLabel(title).accessibilityHint(hint)
            Rule(theme: theme)
        }
    }
}

enum TrainSheet: Equatable { case dayOptions(String), add, injuryCheck, injuryLog, injuryPlan(InjuryLog.Offer), quickLog, ease, noGym
    /// Today's lifts, from the back of Train's card: another in place of one, or one more.
    case cardSwap(Int, String), cardAdd
}

struct TrainSheetHost: View {
    @Environment(AppModel.self) private var app
    let sheet: TrainSheet
    var body: some View {
        switch sheet {
        case .dayOptions(let d): DayOptionsSheet(date: d) { app.trainSheet = nil }
        case .add: AddSheet { app.trainSheet = nil }
        case .injuryCheck: InjuryCheckSheet(items: TrainMore.injuryItems(app.records)) { app.trainSheet = nil }
        case .injuryLog: InjuryLogSheet { app.trainSheet = nil }
        case .injuryPlan(let o): InjuryPlanSheet(offer: o) { app.trainSheet = nil }
        case .quickLog: QuickLogSheet { app.trainSheet = nil }
        case .ease: EaseSheet { app.trainSheet = nil }
        case .noGym: NoGymSheet { app.trainSheet = nil }
        case .cardSwap(let i, let name): CardLiftSheet(swap: (i, name)) { app.trainSheet = nil }
        case .cardAdd: CardLiftSheet(swap: nil) { app.trainSheet = nil }
        }
    }
}

/// Log an injury (#injurySheet): where, when, how bad, then three short lists; Add injury saves it
/// and the plan from today on is checked against it (offerInjuryPlanUpdate).
struct InjuryLogSheet: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var form = InjuryLog.Form(today: "")
    /// Two steps: where and how bad (enough to log it), then the rest for those who want to say more.
    @State private var step = 1
    @State private var signs = false

    var body: some View {
        let theme = app.theme
        StudioSheetFrame(title: step == 1 ? "Log an injury" : "More about it", gap: 100, titleSize: 30, tab: app.tab == .recover ? .recover : .train, close: close) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if step == 1 {
                    ask("Where does it hurt?", theme)
                    TextField("e.g. left calf", text: $form.part)
                        .font(Inter.font(26, 500)).foregroundStyle(theme.ink)
                        .padding(.bottom, 8)
                        .overlay(alignment: .bottom) { Rule(theme: theme) }
                        .padding(.top, 22)
                    // Tap to fill: the words the app knows.
                    TrainChipLayout(spacing: 6) {
                        ForEach(InjuryLog.areas, id: \.self) { a in
                            let on = form.part.trimmingCharacters(in: .whitespaces) == a
                            Button { form.part = a } label: {
                                ChipLabel(label: a, on: on, theme: theme, pad: 12)
                            }
                            .buttonStyle(.studio)
                            .accessibilityLabel(a)
                            .accessibilityAddTraits(on ? [.isSelected] : [])
                        }
                    }
                    .padding(.top, 18)
                    ask("How bad is it, one to ten?", theme)
                    // The same chips as Injury check, one to ten.
                    ScaleChips(theme: theme, values: Array(1...10), picked: Int(form.severity), spoken: "How bad") { v in
                        form.severity = String(v)
                    }
                    .padding(.top, 18)
                    Button { Haptics.play(.tap); withAnimation(Motion.collapse.calm) { signs.toggle() } } label: {
                        Text("Warning signs").studio(13, 500).underline().foregroundStyle(theme.ink).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio).padding(.top, 20)
                    .accessibilityHint(signs ? "Hides them" : "Shows them")
                    if signs {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(TrainMore.warningSigns, id: \.self) { w in Text(w).studio(15, 500).foregroundStyle(theme.ink) }
                            Text(TrainMore.warningSay).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 4)
                        }
                        .padding(.top, 4)
                    }
                    Color.clear.frame(height: 52)
                    } else {
                    ask("When did it start?", theme)
                    DatePicker("", selection: Binding(get: { Self.date(form.date) }, set: { form.date = AppDay.dayString($0, app.day.timeZone) }),
                               in: ...Self.date(app.day.today), displayedComponents: .date)
                        .labelsHidden().datePickerStyle(.compact).tint(theme.ink).environment(\.locale, Locale(identifier: "en_AU"))
                        .padding(.top, 18)
                    ask("What kind of injury is it?", theme)
                    answers(InjuryLog.types, $form.type, theme)
                    ask("Which movement hurts?", theme)
                    answers(InjuryLog.movements, $form.movement, theme)
                    ask("How easily does it flare up?", theme)
                    answers(InjuryLog.irritabilities, $form.irritability, theme)
                    // What each answer does, said under the question it shapes.
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(InjuryLog.bands, id: \.key) { b in
                            HStack(spacing: 8) {
                                Text(b.key).studio(11, 500, tracking: 0.44).foregroundStyle(theme.paper)
                                    .padding(.horizontal, 8).frame(height: 18).background(Capsule().fill(theme.ink))
                                Text(b.what).studio(15, 500, tracking: -0.6).foregroundStyle(theme.ink)
                            }
                        }
                        Text("Flares easily? Each line moves down one.").studio(13, 500).foregroundStyle(theme.dim)
                    }
                    .padding(.top, 34).padding(.bottom, 52)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            // The rows fade out above Log it rather than being cut off by it.
            .overlay(alignment: .bottom) { BottomScrim(theme: theme, height: 36, solid: 1) }
            // Log it, pinned at the foot.
            PillButton(title: "Log it", theme: theme, size: .wide, action: add)
                .padding(.top, 12)
            // Step one is enough. The rest (when, what kind, which movement, how easily) is for saying more.
            Button { Haptics.play(.tap); withAnimation(Motion.collapse.calm) { step = step == 1 ? 2 : 1 } } label: {
                Text(step == 1 ? "Say more about it" : "Back").studio(13, 500).underline().foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
        }
        .onAppear { if form.date.isEmpty { form.date = app.day.today } }
    }

    private func ask(_ q: String, _ theme: Theme) -> some View {
        Text(q).studio(26, 300).foregroundStyle(theme.ink).padding(.top, 42)
    }
    private func answers(_ list: [(v: String, label: String)], _ sel: Binding<String>, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(list, id: \.v) { a in
                let on = sel.wrappedValue == a.v
                Button { sel.wrappedValue = a.v } label: {
                    Text(a.label.uppercased()).kicker().foregroundStyle(on ? theme.paper : theme.ink)
                        .padding(.horizontal, 19).frame(height: 44)
                        .background(Capsule().fill(on ? theme.ink : .clear))
                        .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1)).contentShape(Capsule())
                }
                .buttonStyle(.studio)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.top, 22)
    }
    static func date(_ s: String) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return Date() }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) ?? Date()
    }

    private func add() {
        let r = InjuryLog.save(form, today: app.day.today, nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded())
        if let e = r.error { app.showToast(e); Haptics.play(.warning); return }
        let before: [RecordWrite] = r.writes.map { (key: $0.key, value: app.records[$0.key]) }
        app.write(r.writes)
        Haptics.play(.success)
        close()
        let part = form.part.trimmingCharacters(in: .whitespaces)
        // The plan from today on, checked against it, once this sheet is down.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 320_000_000)
            if let o = InjuryLog.offer(part: part, records: app.records, content: app.content, today: app.day.today) {
                app.injuryUndo = before
                app.trainSheet = .injuryPlan(o)
            } else { app.showToast(InjuryLog.nothingToast, undo: { app.write(before) }) }
        }
    }
}

/// Update your plan? (offerInjuryPlanUpdate's sheet): what loads the injury, each swap or lighter
/// lift with its day, then Update N lifts / Not now, or Got it when the lifts only go lighter.
struct InjuryPlanSheet: View {
    @Environment(AppModel.self) private var app
    let offer: InjuryLog.Offer
    let close: () -> Void

    var body: some View {
        let theme = app.theme
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Update your plan?".uppercased()).kicker().foregroundStyle(theme.on(.train).ink)
                    Spacer()
                    CloseButton(theme: theme.on(.train), action: close)
                }
                .padding(.top, 9)
                .bandTop(theme.band(.train), paper: theme.paper, foot: 4, fade: 50, bleed: gutter)
                .padding(.bottom, 20)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(offer.text).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 8).padding(.bottom, 12)
                        ForEach(Array(offer.lines.enumerated()), id: \.offset) { _, l in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.what).studio(16, 500).foregroundStyle(theme.ink)
                                Text(l.day).studio(12, 500).foregroundStyle(theme.ink)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 13)
                            .overlay(alignment: .top) { Rule(theme: theme) }
                        }
                        if let m = offer.more { Text(m).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 8) }
                    }
                }
                .frame(maxHeight: 420)
                .scrollBounceBehavior(.basedOnSize)
                PillButton(title: offer.button, theme: theme, size: .wide) { finish(offer.swaps > 0 ? "apply" : "ok") }
                    .padding(.top, 26)
                    // Alone (no swaps), it keeps the space under it that Not now would have had.
                    .padding(.bottom, offer.swaps > 0 ? 0 : 22)
                if offer.swaps > 0 {
                    Button { finish("no") } label: {
                        Text("Not now".uppercased()).kicker().foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 42)
                            .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.studioPill)
                    .padding(.top, 16).padding(.bottom, 22)
                }
            }
            .padding(.horizontal, gutter)
            .background(theme.paper)
            .overlay(alignment: .top) { Rectangle().fill(theme.ink).frame(height: 1) }
        }
    }

    /// Takes back the injury just logged.
    private var undoInjury: () -> Void {
        let before = app.injuryUndo
        return { app.write(before) }
    }

    /// apply: the swaps go in; ok: the lifts only go lighter; no: unchanged (Close says nothing).
    private func finish(_ a: String) {
        close()
        switch a {
        case "apply":
            // Undo takes the swaps back; the injury stays logged.
            let before: [RecordWrite] = offer.writes.map { (key: $0.key, value: app.records[$0.key]) }
            app.write(offer.writes)
            app.showToast(offer.appliedToast, undo: { app.write(before) })
        case "ok": app.showToast(InjuryLog.Offer.gotItToast, undo: undoInjury)
        default: app.showToast(InjuryLog.Offer.notNowToast, undo: undoInjury)
        }
    }
}
