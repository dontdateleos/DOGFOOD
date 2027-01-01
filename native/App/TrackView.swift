import SwiftUI
import AppCore
import Engine

/* Progress (Tab.track; the tab was called Track): long-term trends and history. Today's numbers
   live on Recover, so the first screen (TabFront.swift) leads with which way
   a measure went over 28 days, its line, and the muscle furthest under its week's sets; goals and how close
   you are live on Plan. Swipe the line for the next measure (the dots count those with data). Below, the
   week and history, then one list of every measure, each against last month, in the accent when that is
   better. From AppCore's TrackScreen. History (TrackHistory) and Muscles
   (MusclesScreen) as the old app's Studio look has them. A Trends row opens its page, History's
   rows open the workout, Lifts and Blocks (TrackPages.swift). */
struct TrackView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    @State private var pick: TrackScreen.Metric = .charge

    var body: some View {
        let theme = app.theme.washed(.track), on = theme.on(.track)
        let s = app.trackModel(peek: peek)
        let chip = app.trackView == "muscles" ? 1 : 0
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if chip == 1 { musclesTop(on).tabBand(theme, .track, inset: topInset) } else { first(s, theme) }
                    Group {
                        switch chip {
                        case 1: MusclesView(m: app.musclesModel(peek: peek))
                        default:
                            weekRow(theme)
                            if !s.isEmpty || !s.performance.isEmpty { groups(s, theme) }
                        }
                    }
                    .rise(2)
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
            }
            .overlay(alignment: .top) { TabStrip(theme: theme, tab: .track, height: topInset) }
            .scrollIndicators(.hidden).contourScroll()
            // -PMScreen trendsmore, historymore: the foot of the page.
            .defaultScrollAnchor(MotionShots.screen == "trendsmore" ? .bottom : .top)
            // Pull down: Apple Health, the coach and the backup checked now.
            .refreshable { await NativeBridge.pullRefresh(app) }
        }
        .background { PageGround(theme: theme, tab: .track).ignoresSafeArea() }
        .onAppear { if !MotionShots.still && !peek { app.checkGoals() } }
        // A swiped-in page was the peek until it landed: the same view, now the open tab.
        .onChange(of: peek) { if !MotionShots.still && !peek { app.checkGoals() } }
    }

    private func chips(_ chip: Int, _ theme: Theme) -> some View {
        UnderlineTabs(theme: theme, labels: ["Trends", "Muscles"], selected: chip) { i in pickChip(i) }
    }

    private func pickChip(_ i: Int) {
        let views = ["trends", "muscles"]
        app.trackView = views[i]; app.markFresh()
    }

    /// Muscles leads with how many are at their week's sets; the muscles themselves are the picture under it.
    private func musclesTop(_ on: Theme) -> some View {
        let f = app.musclesModel(peek: peek).front
        return VStack(alignment: .leading, spacing: 0) {
            TabHeader(theme: on, tab: .track, height: 46) { chips(1, on) }
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: -8) {
                    ForEach(f.title.components(separatedBy: "\n"), id: \.self) { Text($0).studio(42, 300, tracking: -1.9).lineLimit(1) }
                }
                .padding(.top, 5)
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
                .accessibilityLabel("Muscles, the last 7 days. " + f.title.replacingOccurrences(of: "\n", with: " "))
                Text(f.line).studio(13.5, 500).opacity(0.9).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.leading, 2)
                PillButton(title: "Body guide", theme: on) { app.switchTab(.build); app.buildPage = .guide }.padding(.top, 20)
            }
            .padding(.horizontal, gutter)
        }
        .foregroundStyle(on.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The first screen of Trends: which way a measure is going, its line, the numbers, and the muscle to look at.
    private func first(_ s: TrackScreen, _ theme: Theme) -> some View {
        let f = s.front(pick, week: app.trainWeekModel, muscles: app.musclesModel(peek: peek), records: app.records)
        let h = s.hero(pick)
        return TabFirst(theme: theme, tab: .track, front: f, topInset: topInset,
                        tapTitle: s.isEmpty ? { app.pushTrack("week") } : { open(s.shown(pick).rawValue) },
                        actionTap: { pickChip(1) }, actionButton: {}) {
            chips(0, theme.on(.track))
        } middle: {
            VStack(spacing: 22) {
                if s.isEmpty {
                    // No readings to draw yet: the week's sessions, a column a day.
                    if let w = app.trainWeekModel as TrainWeek?, w.sessionsPlanned > 0 {
                        Button { Haptics.play(.tap); app.pushTrack("week") } label: { WeekColumns(week: w, theme: theme) }.buttonStyle(.studio)
                            .frame(minHeight: 120, maxHeight: 290).padding(.horizontal, gutter).accessibilityLabel(f.title.replacingOccurrences(of: "\n", with: " ") + " this week").accessibilityHint("Opens the week")
                    } else { Color.clear }
                } else {
                    VStack(spacing: 12) {
                        FrontArea(line: s.frontLine(pick, spoken: Self.chartSummary(h.label, h.bars), end: f.numbers.first { $0.key == "latest" }?.standing),
                                  theme: theme, tab: .track, wait: "The line starts with a second reading.")
                        // The measures there are: swipe for the next.
                        if h.dots > 1 {
                            HStack(spacing: 7) {
                                ForEach(0..<h.dots, id: \.self) { i in Circle().fill(theme.ink).frame(width: 5, height: 5).opacity(i == h.dot ? 1 : 0.3) }
                            }
                            .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 120, maxHeight: 320)
                    .accessibilityElement(children: .combine)
                    .accessibilityAdjustableAction { dir in step(s, dir == .increment ? 1 : -1) }
                    .modifier(MeasureSwipe(peek: peek) { step(s, $0) })
                }
                if !f.numbers.isEmpty { FrontNumbers(numbers: f.numbers, theme: theme) { k in if k == "week" { app.pushTrack("week") } else { open(s.shown(pick).rawValue) } } }
            }
        }
    }

    /// The next measure with data (or the one before).
    private func step(_ s: TrackScreen, _ by: Int) {
        let all = s.withData
        guard let i = all.firstIndex(of: s.shown(pick)) else { return }
        pick = all[max(0, min(all.count - 1, i + by))]; app.markFresh()
    }

    /// A chart as VoiceOver says it: "Last 28 days, 28 readings, low 41, high 88, latest 72."
    static func chartSummary(_ label: String, _ v: [Double]) -> String {
        guard let lo = v.min(), let hi = v.max(), let last = v.last else { return label + ", no readings yet" }
        func n(_ x: Double) -> String { JS.str((x * 10).rounded() / 10) }
        return "\(label), \(v.count) readings, low \(n(lo)), high \(n(hi)), latest \(n(last))"
    }

    /// The week and everything logged (WeekPage): the only way in, so it shows with no trends yet too.
    private func weekRow(_ theme: Theme) -> some View {
        Button { app.pushTrack("week") } label: {
            HStack(spacing: 22) {
                Text("This week and history").studio(16, 500)
                Spacer()
                RowChevron(theme: theme)
            }
            .foregroundStyle(theme.ink).lineBox(56).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .overlay(alignment: .bottom) { Rule(theme: theme) }
        .padding(.horizontal, gutter)
    }

    private func groups(_ s: TrackScreen, _ theme: Theme) -> some View {
        let rows = s.rows.filter { !$0.spark.isEmpty } + s.performance
        let shown = s.shown(pick).rawValue
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("ALL TRENDS").studio(11, 500, tracking: 0.99)
                Spacer()
                Text("VS LAST MONTH").studio(11, 500, tracking: 0.99).foregroundStyle(theme.dim)
            }
            .foregroundStyle(theme.ink).padding(.top, 24).padding(.bottom, 6)
            ForEach(rows, id: \.title) { r in
                // From Apple Health, with no page of its own.
                if r.key == "vo2" { row(r, shown, theme) } else {
                    Button { open(r.key) } label: { row(r, shown, theme) }.buttonStyle(.studio)
                        .accessibilityAddTraits(r.key == shown ? .isSelected : [])
                }
            }
            if s.performance.contains(where: { $0.key == "strength" }) {
                Text("Strength score: your best squat, bench, deadlift and overhead press against your body weight. 100 is very strong.")
                    .studio(12.5, 500).foregroundStyle(theme.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
        }
        .padding(.horizontal, gutter)
    }

    private func row(_ r: TrackScreen.Row, _ shown: String, _ theme: Theme) -> some View {
        ProgressRow(theme: theme, title: r.title, sub: [r.value, r.unit].compactMap { $0 }.joined(separator: " "), figure: true,
                    spark: r.spark, delta: r.delta?.text, good: r.delta?.good ?? false, selected: r.key == shown)
    }

    /// A row picks the figure above and opens its page (#s2detail).
    private func open(_ key: String) {
        if let m = TrackScreen.Metric(rawValue: key) { withAnimation(.easeOut(duration: 0.2)) { pick = m }; app.pushTrack("metric:" + m.rawValue) }
        else if key == "run" { app.pushTrack("running") }
        else if key == "cardio" { app.pushTrack("cardio") }
        else if key == "strength" { app.pushTrack("lifts") }
        else if key.hasPrefix("skill:") { app.switchTab(.build); app.buildPage = .skills(String(key.dropFirst(6))) }
    }
}

/// Sideways on the measure's figure: the next one. The tab swipe keeps off it (AppModel.ownSwipe).
private struct MeasureSwipe: ViewModifier {
    @Environment(AppModel.self) private var app
    let peek: Bool
    let step: (Int) -> Void
    @State private var frame: CGRect = .zero
    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            // Only the open tab's figure keeps the tab swipe off (not a peek, nor a page sliding out).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0; if !peek { app.ownSwipe = $0 } }
            .onChange(of: peek) { app.ownSwipe = peek ? nil : frame }
            .onDisappear { if !peek { app.ownSwipe = nil } }
            // Alongside the page's scroll, so a vertical scroll that starts here still scrolls.
            .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { g in
                guard abs(g.translation.width) > abs(g.translation.height) else { return }
                step(g.translation.width < 0 ? 1 : -1)
            })
    }
}

/// A sparkline over the values, edge to edge.
struct Spark: Shape {
    let values: [Double]
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return p }
        let span = max(hi - lo, 0.0001)
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(values.count - 1), y: r.maxY - r.height * CGFloat((v - lo) / span))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

/// Track › Muscles: each muscle's sets in the last 7 days against its productive range. A muscle
/// with lifts in the week opens in place to list them with their sets; each goes to that lift's page.
struct MusclesView: View {
    @Environment(AppModel.self) private var app
    let m: MusclesScreen
    @State private var showIdle = false
    /// The muscle whose lifts are listed (-PMScreen musclesopen: the first with any).
    @State private var open: String? = nil
    var body: some View {
        let theme = app.theme
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme).padding(.top, 30)
            ForEach(m.rows, id: \.area) { r in
                muscle(r, theme)
                Rule(theme: theme)
            }
            if !m.idle.isEmpty {
                Button { withAnimation(Motion.collapse.animation) { showIdle.toggle() } } label: {
                    LinkLabel("Not trained \u{00B7} \(m.idle.count)").foregroundStyle(theme.ink)
                }
                .buttonStyle(.studio).padding(.leading, 18).padding(.top, 24)
                if showIdle {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(m.idle, id: \.self) { n in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(n).studio(13.5, 500).foregroundStyle(theme.ink)
                                if let w = m.idleWhy[n] { Text(w).studio(13, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true) }
                            }
                        }
                    }
                    .padding(.leading, 18).padding(.top, 10)
                }
            }
            if !m.uncounted.isEmpty {
                Text("Not counted this week: " + m.uncounted.joined(separator: ", ") + ". The app does not know which muscle these work.")
                    .studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.leading, 18).padding(.top, 20)
            }
            if !m.rows.isEmpty {
                Text(MusclesScreen.rule).studio(12.5, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.leading, 18).padding(.top, 20)
            }
            if m.rows.isEmpty {
                Text(EmptyText.muscles).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 16)
            }
        }
        .padding(.horizontal, gutter)
        .onAppear {
            if MotionShots.screen == "musclesopen" { open = m.rows.first { !$0.lifts.isEmpty }?.area }
        }
    }

    /// One muscle: its row (a button when lifts counted this week), and under it the lifts.
    @ViewBuilder private func muscle(_ r: MusclesScreen.Row, _ theme: Theme) -> some View {
        let isOpen = open == r.area && !r.lifts.isEmpty
        if r.lifts.isEmpty, let why = r.why {
            // At nothing this week: a tap says why.
            Button { toggle(r.area) } label: { head(r, theme).contentShape(Rectangle()) }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Self.spoken(r))
                .accessibilityHint(open == r.area ? "Hides why" : "Says why it has no sets")
            if open == r.area {
                Text(why).studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 18).padding(.bottom, 14)
            }
        } else if r.lifts.isEmpty {
            head(r, theme)
                .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(r))
        } else {
            Button { toggle(r.area) } label: { head(r, theme).contentShape(Rectangle()) }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Self.spoken(r))
                .accessibilityValue(isOpen ? "Lifts shown" : "Lifts hidden")
                .accessibilityHint(isOpen ? "Hides the lifts" : "Shows the lifts that counted")
        }
        if isOpen { lifts(r, theme) }
    }

    private func toggle(_ area: String) {
        Haptics.play(.tick)
        if UIAccessibility.isReduceMotionEnabled { open = open == area ? nil : area }
        else { withAnimation(Motion.collapse.animation) { open = open == area ? nil : area } }
    }

    static func spoken(_ r: MusclesScreen.Row) -> String {
        var s = r.name + ", " + r.sets + " " + r.word.replacingOccurrences(of: " \u{00B7} ", with: ", ")
        if let st = r.stretched { s += ", " + st }
        return s
    }

    private func head(_ r: MusclesScreen.Row, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.name).studio(15, 500)
                    if let s = r.stretched { Text(s).studio(12, 500) }
                }
                Spacer()
                Text(r.sets).studio(20, 400)
                Text(r.word.uppercased()).studio(9, 500, tracking: 1.1).opacity(0.62)
                if let s = r.standing { Circle().fill(s.level.color).frame(width: 6, height: 6) }
            }
            .foregroundStyle(theme.ink)
            if let b = r.band {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(theme.line).frame(height: 1)
                        Capsule().fill(theme.ink.opacity(0.3)).frame(width: g.size.width * (b.upperBound - b.lowerBound), height: 7)
                            .offset(x: g.size.width * b.lowerBound)
                        Capsule().fill(theme.ink).frame(width: 3, height: 14).offset(x: g.size.width * r.mark)
                    }
                    .frame(height: 14)
                }
                .frame(height: 14).padding(.top, 8)
            }
        }
        .padding(.top, 13).padding(.bottom, 12)
        .frame(minHeight: 44)
    }

    /// The lifts that made the total, most sets first, behind a rule down the side.
    private func lifts(_ r: MusclesScreen.Row, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            ForEach(r.lifts, id: \.key) { l in
                Button { app.pushTrack("lift:\(l.key)|\(l.name)") } label: {
                    HStack(spacing: 8) {
                        Text(l.name).studio(14, 500).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(l.sets).studio(14, 500)
                        RowChevron(theme: theme).scaleEffect(0.8)
                    }
                    .foregroundStyle(theme.ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(l.name + ", " + l.sets)
                .accessibilityHint("Opens the lift")
            }
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) { Rectangle().fill(theme.ink).frame(width: 1.5) }
        .padding(.bottom, 12)
        .transition(.opacity)
    }
}

/// The week a column a day: full once its session is logged, faint while it is to come, a line on a day with none.
private struct WeekColumns: View {
    let week: TrainWeek
    let theme: Theme
    var body: some View {
        HStack(spacing: 8) {
            ForEach(week.days, id: \.date) { d in
                let list = week.sessions(on: d.date), did = list.contains { $0.state == .done }
                VStack(spacing: 10) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(list.isEmpty ? AnyShapeStyle(theme.ink.opacity(0.3)) : did ? AnyShapeStyle(LinearGradient(colors: [theme.ink, theme.ink.opacity(0.6)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(theme.ink.opacity(0.25)))
                        .frame(maxHeight: list.isEmpty ? 4 : .infinity)
                    Text(d.name.prefix(1).uppercased()).studio(12, 500).foregroundStyle(theme.ink.opacity(d.today ? 1 : 0.65))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .contentShape(Rectangle()).accessibilityHidden(true)
    }
}
