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
    let close: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        let theme = app.theme
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    if compact {
                        Text(title).studio(22, 300, tracking: -0.44).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer()
                    CloseButton(theme: theme, size: 42, action: close)
                }
                // Full height, the button clears the status bar.
                .padding(.top, gap > 0 ? 22 : max(geo.safeAreaInsets.top, 50) + 8)
                if !compact {
                    Text(title).studio(40, 300, tracking: -1.2).foregroundStyle(theme.ink).lineLimit(2).minimumScaleFactor(0.7)
                        .sheetTitleRise().padding(.top, gap > 0 ? -38 : 0)
                }
                Rule(theme: theme).padding(.top, 14).padding(.bottom, 10)
                content()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, gutter).padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(alignment: .top) {
                VStack(spacing: 0) {
                    theme.band(.train).frame(height: (gap > 0 ? 90 : geo.safeAreaInsets.top + 90))
                    LinearGradient(colors: [theme.band(.train), theme.band(.train).opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 70)
                    Spacer(minLength: 0)
                }
            }
            .background(theme.paper)
            .padding(.top, gap)
        }
        .ignoresSafeArea(edges: [.top, .bottom])
    }
}

/// A list to pick one from: Swap exercise (with a lead line) or Add a lift (with a search).
struct PickListSheet: View {
    @Environment(AppModel.self) private var app
    struct Item: Identifiable { var id: String; var title: String; var sub: String }
    let title: String
    let lead: String?
    let items: [Item]
    let search: Bool
    let pick: (Item) -> Void
    let close: () -> Void
    @State private var q = ""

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
            }
            let shown = q.isEmpty ? items : items.filter { $0.title.localizedCaseInsensitiveContains(q) }
            if shown.isEmpty {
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
                                Text(search ? "ADD" : "USE").studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                            }
                            .frame(minHeight: 56).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                        Rule(theme: theme)
                    }
                }
            }
            .frame(maxHeight: 420)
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
            PillButton(title: "Save", theme: theme, height: 54, padding: 0, size: 13, tracking: 1.56, fullWidth: true) { save(area, movement) }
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
        StudioSheetFrame(title: "Injury check", close: close) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                Text(it.question.uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(theme.ink).padding(.top, i == 0 ? 14 : 26)
                HStack(spacing: 5) {
                    ForEach(0...10, id: \.self) { v in
                        let on = picks.indices.contains(i) && picks[i] == v
                        Button { if picks.indices.contains(i) { picks[i] = v } } label: {
                            Text("\(v)").studio(14, 500).foregroundStyle(on ? theme.paper : theme.ink)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 8).fill(on ? theme.ink : .clear))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(v == it.last ? theme.ink : theme.line, lineWidth: v == it.last ? 1.5 : 1))
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel("\(it.part), \(v)")
                    }
                }
                .padding(.top, 12)
                Text(it.hint).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 8)
                FlowChips(chips: it.chips.map(\.label), on: Set(flags.indices.contains(i) ? it.chips.filter { flags[i].contains($0.key) }.map(\.label) : []), theme: theme) { label in
                    guard flags.indices.contains(i), let c = it.chips.first(where: { $0.label == label }) else { return }
                    if let k = flags[i].firstIndex(of: c.key) { flags[i].remove(at: k) } else { flags[i].append(c.key) }
                }
                .padding(.top, 12)
            }
            PillButton(title: TrainMore.injuryButton(items, picks: picks.isEmpty ? items.map(\.last) : picks), theme: theme,
                       height: 54, padding: 0, size: 13, tracking: 1.56, fullWidth: true) {
                let r = TrainMore.saveInjuryCheck(items, picks: picks, flags: flags, records: app.records, day: app.day)
                app.write(r.writes)
                close()
                app.showToast(r.toast)
            }
            .padding(.top, 22)
        }
        .onAppear {
            picks = items.map(\.last)
            flags = items.map { $0.chips.filter(\.on).map(\.key) }
        }
    }
}

/// Chips that wrap onto as many lines as they need.
struct FlowChips: View {
    let chips: [String]
    let on: Set<String>
    let theme: Theme
    let tap: (String) -> Void
    var body: some View {
        TrainChipLayout(spacing: 8) {
            ForEach(chips, id: \.self) { c in
                let sel = on.contains(c)
                Button { tap(c) } label: {
                    Text(c).studio(13, 500).foregroundStyle(sel ? theme.paper : theme.ink)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(Capsule().fill(sel ? theme.ink : .clear))
                        .overlay(Capsule().strokeBorder(sel ? theme.ink : theme.line, lineWidth: 1))
                }
                .buttonStyle(.studio)
            }
        }
    }
}

struct TrainChipLayout: Layout {
    var spacing: CGFloat = 8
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
        var x = b.minX, y = b.minY, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > b.minX && x + z.width > b.maxX { x = b.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(z))
            x += z.width + spacing; row = max(row, z.height)
        }
    }
}

/// The day options sheet (openDayActions, Studio): what is on the day, today's Charge note, then
/// Trim it · Move · Swap · Edit · Skip, each opening its choices; Move shows the week's days.
struct DayOptionsSheet: View {
    @Environment(AppModel.self) private var app
    let date: String
    let close: () -> Void
    @State private var open: String? = nil

    var body: some View {
        let theme = app.theme
        let o = TrainMore.dayOptions(date, day: app.day, records: app.records, content: app.content, charge: app.chargeNow)
        StudioSheetFrame(title: o.title, gap: 105, compact: true, close: close) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(o.now.enumerated()), id: \.offset) { _, n in
                    HStack(spacing: 10) {
                        Text(n.kind == nil ? (n.title == "Not training" ? "\u{00D7}" : "\u{2013}") : WeekGlyphText.mark(n.kind!)).studio(18, 500)
                        Text(n.title).studio(30, 300, tracking: -0.45)
                        if let s = n.slot { Text(s).studio(11, 500, tracking: 0.99).foregroundStyle(theme.dim) }
                    }
                    .foregroundStyle(theme.ink)
                }
            }
            .padding(.vertical, 10)
            if let n = o.note {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "bolt").font(.system(size: 18, weight: .semibold))
                    Text(n).studio(16, 400).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(theme.ink)
                .padding(16)
                .overlay(Rectangle().strokeBorder(theme.line, lineWidth: 1))
                .padding(.top, 8)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(o.rows, id: \.key) { r in
                        Button { tapRow(r, o) } label: {
                            HStack(spacing: 16) {
                                Image(systemName: Self.icon[r.key] ?? "circle").font(.system(size: 18, weight: .semibold)).frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 8) {
                                        Text(r.title).studio(17, 500)
                                        if let t = r.tag { Text(t).studio(12, 500).padding(.horizontal, 10).frame(height: 24).overlay(Capsule().strokeBorder(theme.ink.opacity(0.5), lineWidth: 1)) }
                                    }
                                    Text(r.sub).studio(14, 400).foregroundStyle(theme.dim)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(theme.ink)
                            .frame(minHeight: 64).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                        if open == r.key {
                            if r.key == "move" { moveStrip(o, theme) } else {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(r.subs.enumerated()), id: \.offset) { _, s in
                                        Button { act(s) } label: {
                                            Text(s.label).studio(15, 400).foregroundStyle(theme.ink).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.leading, 42).contentShape(Rectangle())
                                        }
                                        .buttonStyle(.studio)
                                    }
                                }
                            }
                        }
                        Rule(theme: theme)
                    }
                    if o.startAsPlanned {
                        PillButton(title: "Start as planned", theme: theme, height: 54, padding: 0, size: 13, tracking: 1.56, fullWidth: true) {
                            close(); app.openLog()
                        }
                        .padding(.top, 18)
                    }
                    if o.locked { Text(o.tip).studio(13, 400).foregroundStyle(theme.dim).padding(.top, 14) }
                }
            }
            .frame(maxHeight: 520)
        }
    }

    static let icon = ["trim": "scissors", "move": "arrow.right", "swap": "arrow.left.arrow.right", "edit": "pencil", "skip": "xmark"]

    private func moveStrip(_ o: TrainMore.DayOptions, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("MOVE TO").studio11dim(theme)
            HStack(spacing: 6) {
                ForEach(o.strip, id: \.date) { c in
                    Button { move(to: c.date) } label: {
                        VStack(spacing: 2) {
                            Text(c.wd).studio(11, 500, tracking: 0.66)
                            Text(c.dn).studio(18, 400)
                            Text(c.marks.map { $0 == "\u{00D7}" ? $0 : WeekGlyphText.mark($0) }.joined()).studio(11, 500).frame(height: 14)
                        }
                        .foregroundStyle(c.isSelf ? theme.paper : theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 70)
                        .background(RoundedRectangle(cornerRadius: 12).fill(c.isSelf ? theme.ink : .clear))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.line, lineWidth: 1))
                        .opacity(c.disabled && !c.isSelf ? 0.4 : 1)
                    }
                    .buttonStyle(.studio)
                    .disabled(c.disabled)
                }
            }
            Text("Quicker: hold a day on the week and drag it onto another.").studio(12, 400).foregroundStyle(theme.dim)
        }
        .padding(.bottom, 12)
    }

    private func tapRow(_ r: TrainMore.DayOptions.OptRow, _ o: TrainMore.DayOptions) {
        if r.key == "trim", let s = r.subs.first { act(s); return }
        if r.key != "move", r.subs.count == 1 { act(r.subs[0]); return }
        withAnimation(Motion.collapse.animation) { open = open == r.key ? nil : r.key }
    }

    private func act(_ s: TrainMore.DayOptions.Sub) {
        if s.act == .edit || s.act == .add { close(); app.openBuildDay(date); return }
        guard let out = TrainMore.dayAction(s.act, date: date, slot: s.slot, day: app.day, records: app.records, content: app.content, charge: app.chargeNow) else { return }
        close()
        apply(out)
    }
    private func move(to: String) {
        let out = TrainMore.moveDay(date, to: to, day: app.day, records: app.records, content: app.content)
        close()
        apply(out)
    }
    private func apply(_ out: ProgramMore.Outcome) {
        if out.isError { if !out.message.isEmpty { app.showToast(out.message) }; return }
        app.write(out.writes)
        let undo = out.undo
        app.showToast(out.message, undo: { app.write(undo) })
    }
}

/// The plain marks a day's sessions get on the move strip.
enum WeekGlyphText {
    static func mark(_ kind: String) -> String { ["strength": "\u{25A0}", "run": "\u{25B2}", "mobility": "\u{25CF}"][kind] ?? "\u{25CB}" }
}

enum TrainSheet: Equatable { case dayOptions(String), injuryCheck }

struct TrainSheetHost: View {
    @Environment(AppModel.self) private var app
    let sheet: TrainSheet
    var body: some View {
        switch sheet {
        case .dayOptions(let d): DayOptionsSheet(date: d) { app.trainSheet = nil }
        case .injuryCheck: InjuryCheckSheet(items: TrainMore.injuryItems(app.records)) { app.trainSheet = nil }
        }
    }
}
