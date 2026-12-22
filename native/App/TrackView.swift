import SwiftUI
import AppCore
import Engine

/* Progress (Tab.track; the tab was called Track): long-term trends and history. Today's numbers
   live on Recover, so the hero leads with Charge, resting HR and sleep as a 28-day average against
   the 28 days before (weight and body fat as the latest); goals and how close you are live on Plan.
   Below, the old app's Data tab, Trends view, in its Studio look: a measure's figure on
   the band with how it moved (swipe or tap a row to change it; the dots count the
   measures with data), its last 28 days as bars, then the rows: Recovery (Charge, Resting HR,
   Sleep, Sleep debt) and Body (Weight, Body fat) with a sparkline and the week's change, and
   Performance (Strength score, VO2 max, Running, the skills you chose, the mobility test), and
   the goals with a lift target. From AppCore's TrackScreen. History (TrackHistory) and Muscles
   (MusclesScreen) as the old app's Studio look has them. A Trends row opens its page, History's
   rows open the workout, Lifts and Blocks (TrackPages.swift). */
struct TrackView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    @State private var pick: TrackScreen.Metric = .charge

    var body: some View {
        let theme = app.theme, on = theme.on(.track)
        let s = app.trackModel(peek: peek)
        let chip = ["trends", "history", "muscles"].firstIndex(of: app.trackView) ?? 0
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        TabHeader(theme: on, tab: .track) { chips(chip, on) }
                        top(chip, s, on).rise(1)
                    }
                    .tabTop(theme, .track, inset: topInset)
                    Group {
                        switch chip {
                        case 1: TrackHistoryView(h: app.trackHistoryModel(peek: peek))
                        case 2: MusclesView(m: app.musclesModel(peek: peek))
                        default: if !s.isEmpty { chart(s, theme); groups(s, theme) }
                        }
                    }
                    .rise(2)
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
            }
            .scrollIndicators(.hidden).contourScroll()
            // Pull down: Apple Health, the coach and the backup checked now.
            .refreshable { await NativeBridge.pullRefresh(app) }
        }
        .background(theme.paper)
        .onAppear { if !MotionShots.still && !peek { app.checkGoals() } }
        // A swiped-in page was the peek until it landed: the same view, now the open tab.
        .onChange(of: peek) { if !MotionShots.still && !peek { app.checkGoals() } }
    }

    private func chips(_ chip: Int, _ theme: Theme) -> some View {
        UnderlineTabs(theme: theme, labels: ["Trends", "History", "Muscles"], selected: chip) { i in pickChip(i) }
    }

    private func pickChip(_ i: Int) {
        let views = ["trends", "history", "muscles"]
        app.trackView = views[i]; app.markFresh()
    }

    /// What each view leads with, on the band.
    @ViewBuilder private func top(_ chip: Int, _ s: TrackScreen, _ theme: Theme) -> some View {
        if chip == 1 {
            let h = app.trackHistoryModel(peek: peek)
            BandHero(theme: theme, label: "Sessions \u{00B7} last 12 weeks", figure: "\(h.workouts)",
                     line: h.workouts == 0 ? "Log a session and it shows up here."
                         : "\(h.totalTime) in total" + (h.prs.isEmpty ? "." : ", \(h.prs.count) new best\(h.prs.count == 1 ? "" : "s").")) {
                if h.hasAny { PillButton(title: "See all", theme: theme) { app.pushTrack("all") }.accessibilityLabel("See all sessions") }
                if !h.prs.isEmpty { OutlinePill(title: "New bests", theme: theme) { app.pushTrack("prs") } }
            }
        } else if chip == 2 {
            let m = app.musclesModel(peek: peek), aimed = m.rows.filter { $0.aim != nil && $0.lifted }
            let good = aimed.filter { $0.word == "sets" }.count, low = aimed.filter { $0.word.hasSuffix("low") }.map(\.name)
            BandHero(theme: theme, label: "Muscles on target \u{00B7} 7 days", figure: "\(good)", beside: aimed.isEmpty ? nil : "/ \(aimed.count)",
                     line: aimed.isEmpty ? "Fills in as you log lifts." : low.isEmpty ? "None short on sets." : "Low: " + low.prefix(3).joined(separator: ", ") + (low.count > 3 ? " and \(low.count - 3) more." : ".")) {
                PillButton(title: "Body guide", theme: theme) { app.switchTab(.build); app.buildPage = .guide }
            }
        } else if s.isEmpty {
            BandHero(theme: theme, label: "Trends", figure: EmptyText.trends.title, words: true, line: Sections.trendsWait(app.records)) { EmptyView() }
        } else { hero(s, theme) }
    }

    private func hero(_ s: TrackScreen, _ theme: Theme) -> some View {
        let h = s.hero(pick), fig = splitFigure(h.figure)
        // VoiceOver: "Charge, 72" as one; swipe up or down for the next measure (the drag's job).
        return BandHero(theme: theme, label: h.kicker, figure: fig.figure, beside: fig.beside ?? h.unit, line: h.caption,
                        spoken: voice(h.kicker, [h.figure, h.unit].compactMap { $0 }.joined(separator: " "))) {
            if h.dots > 1 {
                HStack(spacing: 8) {
                    ForEach(0..<h.dots, id: \.self) { i in
                        Circle().fill(theme.ink).frame(width: 7, height: 7).opacity(i == h.dot ? 1 : 0.5)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { dir in step(s, dir == .increment ? 1 : -1) }
        .modifier(MeasureSwipe(peek: peek) { step(s, $0) })
    }

    /// The next measure with data (or the one before).
    private func step(_ s: TrackScreen, _ by: Int) {
        let all = s.withData
        guard let i = all.firstIndex(of: s.shown(pick)) else { return }
        pick = all[max(0, min(all.count - 1, i + by))]; app.markFresh()
    }

    /// The measure's last 28 readings, under the colour.
    private func chart(_ s: TrackScreen, _ theme: Theme) -> some View {
        let h = s.hero(pick)
        return VStack(alignment: .leading, spacing: 0) {
            Text(h.label.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).heroIntro(3)
            bars(h.bars, fromZero: ![.weight, .bodyFat, .restingHR].contains(s.shown(pick)), theme).padding(.top, 15.5)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.chartSummary(h.label, h.bars))
        }
        .padding(.horizontal, gutter).padding(.top, BandMetrics.gap)
    }

    /// A chart as VoiceOver says it: "Last 28 days, 28 readings, low 41, high 88, latest 72."
    static func chartSummary(_ label: String, _ v: [Double]) -> String {
        guard let lo = v.min(), let hi = v.max(), let last = v.last else { return label + ", no readings yet" }
        func n(_ x: Double) -> String { JS.str((x * 10).rounded() / 10) }
        return "\(label), \(v.count) readings, low \(n(lo)), high \(n(hi)), latest \(n(last))"
    }

    /// The readings: from 0, or for a figure that never comes near it (weight, resting HR) from just
    /// under the lowest, so a change shows. The last in the band's colour.
    private func bars(_ v: [Double], fromZero: Bool, _ theme: Theme) -> some View {
        let least = v.min() ?? 0, most = v.max() ?? 1
        let lo = fromZero ? min(0, least) : least - max((most - least) * 0.3, 0.5)
        let hi = max(lo + 1, most), H: CGFloat = 115
        return HStack(alignment: .bottom, spacing: 2.6) {
            ForEach(v.indices, id: \.self) { i in
                Rectangle().fill(theme.bar(.track, now: i == v.count - 1))
                    .frame(height: max(3, CGFloat((v[i] - lo) / (hi - lo)) * H)).frame(maxWidth: .infinity)
                    .growBar(i, of: v.count)
            }
        }
        .frame(height: H, alignment: .bottom)
    }

    private func groups(_ s: TrackScreen, _ theme: Theme) -> some View {
        let rows = s.rows.filter { !$0.spark.isEmpty }
        let rec = rows.filter { ["charge", "restingHR", "sleepHrs", "sleepDebt"].contains($0.key) }
        let body = rows.filter { ["weight", "bodyFat"].contains($0.key) }
        var n = 0
        func next() -> String { n += 1; return String(format: "%02d", n) }
        let gs: [(String, String, [TrackScreen.Row])] = [("Recovery", rec), ("Body", body), ("Performance", s.performance)]
            .filter { !$0.1.isEmpty }.map { (next(), $0.0, $0.1) }
        let shown = s.shown(pick).rawValue
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(gs, id: \.1) { g in
                // The group's name, and over the pills what they compare ("vs last week").
                HStack {
                    Text(g.1.uppercased()).studio(11, 500, tracking: 1.32)
                    Spacer()
                    if g.1 != "Performance" { Text("VS LAST WEEK").kicker().foregroundStyle(theme.dim) }
                }
                .foregroundStyle(theme.ink).padding(.top, 38).padding(.bottom, 13)
                ForEach(g.2, id: \.title) { r in
                    row(r, selected: r.key == shown, theme) {
                        // A Trends row picks the figure above and opens its page (#s2detail).
                        if let m = TrackScreen.Metric(rawValue: r.key) { withAnimation(.easeOut(duration: 0.2)) { pick = m }; app.pushTrack("metric:" + m.rawValue) }
                        else if r.key == "run" { app.pushTrack("running") }
                        else if r.key == "cardio" { app.pushTrack("cardio") }
                        else if r.key == "strength" { app.pushTrack("lifts") }
                        else if r.key.hasPrefix("skill:") { app.switchTab(.build); app.buildPage = .skills(String(r.key.dropFirst(6))) }
                    }
                }
            }
            if s.performance.contains(where: { $0.key == "strength" }) {
                Text("Strength score: your best squat, bench, deadlift and overhead press against your body weight. 100 is very strong.")
                    .studio(12.5, 500).foregroundStyle(theme.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
        }
        .padding(.horizontal, gutter).padding(.top, 16.5)
    }

    private func row(_ r: TrackScreen.Row, selected: Bool, _ theme: Theme, tap: @escaping () -> Void) -> some View {
        let big = r.spark.isEmpty
        return Button(action: tap) {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 0) {
                    TrackIcon(name: r.icon).foregroundStyle(theme.ink.opacity(0.75)).frame(width: 24, height: 24).padding(.leading, 2).frame(width: 40, alignment: .leading)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.title.uppercased()).studio(11, 500, tracking: 0.99)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(r.value).studio(big ? 26 : 22, 500, tracking: -0.5)
                            if let u = r.unit { Text(u).studio(big ? 13 : 14, 500).opacity(big ? 0.8 : 1) }
                        }
                    }
                    .foregroundStyle(theme.ink)
                    Spacer(minLength: 6)
                    if !r.spark.isEmpty {
                        // The line draws itself in as the tab opens (700 ms).
                        FreshTimeline(ms: Motion.sparkDraw.ms) { k in
                            Spark(values: r.spark).trim(from: 0, to: Motion.sparkDraw.curve(k)).stroke(theme.ink.opacity(0.7), lineWidth: 1)
                        }
                        .frame(width: 62, height: 24).padding(.trailing, 12)
                    }
                    if let d = r.delta {
                        VStack(spacing: 4) {
                            Text(d.text).studio(12, 500).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4)
                                .foregroundStyle(d.good ? theme.paper : theme.ink)
                                .frame(width: 50, height: 25)
                                .background(Capsule().fill(d.good ? theme.ink : .clear))
                                .overlay(Capsule().strokeBorder(d.good ? .clear : theme.ink.opacity(0.4), lineWidth: 1))
                            if let o = r.over { Text(o).studio(10.5, 500).foregroundStyle(theme.dim).fixedSize() }
                        }
                        .frame(width: 50)
                    }
                }
                .frame(minHeight: big ? 77 : 69)
            }
            .overlay(alignment: .leading) { if selected { Rectangle().fill(theme.ink).frame(width: 4).padding(.vertical, 0).offset(x: -8) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.rowSpoken(r))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : r.key == "vo2" ? [] : [.isButton])
        .allowsHitTesting(r.key != "vo2")     // from Apple Health, with no page of its own
    }

    static func rowSpoken(_ r: TrackScreen.Row) -> String {
        var s: String = r.title + ", " + r.value
        if let u = r.unit { s += " " + u }
        if let d = r.delta { s += ", " + d.text + (r.over.map { " over " + $0 } ?? "") }
        return s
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

/// The row icons, from SF Symbols close to the old app's.
struct TrackIcon: View {
    let name: String
    var body: some View {
        let sym = ["bolt": "bolt.fill", "heart": "heart.fill", "bed": "bed.double.fill", "drop": "drop.fill", "scale": "scalemass.fill",
                   "pct": "percent", "dumb": "dumbbell.fill", "vo2": "stopwatch", "run": "figure.run", "skill": "square.3.layers.3d",
                   "mob": "figure.stand"][name] ?? "circle"
        Image(systemName: sym).resizable().scaledToFit()
    }
}

/// Track › History: the twelve weeks as bars, three numbers, the three latest workouts, Lifts, Blocks.
struct TrackHistoryView: View {
    @Environment(AppModel.self) private var app
    let h: TrackHistory
    var body: some View {
        let theme = app.theme
        VStack(alignment: .leading, spacing: 0) {
            Text("SESSIONS A WEEK").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, BandMetrics.gap)
            HStack(alignment: .bottom, spacing: 4.5) {
                ForEach(Array(h.bars.enumerated()), id: \.offset) { _, b in
                    Rectangle().fill(theme.bar(.track, now: b.current))
                        .frame(height: b.empty ? 2 : 90 * b.height / 100)
                }
            }
            .frame(height: 90, alignment: .bottom).padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sessions each week, last 12 weeks: " + h.counts.map(String.init).joined(separator: ", "))
            if !h.recent.isEmpty {
                Text("RECENT SESSIONS").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 34)
                SessionStack(recent: h.recent, prs: h.prs, theme: theme).padding(.top, 14)
            }
            if h.hasAny {
                Text("MORE").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
                    .padding(.top, 34)
                VStack(spacing: 0) {
                    Button { app.pushTrack("lifts") } label: { row("Lifts", nil, theme) }.buttonStyle(.studio)
                    Button { app.pushTrack("blocks") } label: { row("Blocks", nil, theme) }.buttonStyle(.studio)
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, gutter)
    }
    private func row(_ t: String, _ sub: String?, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).studio(15, 500)
                    if let sub { Text(sub).studio(12.5, 500) }
                }
                Spacer()
                RowChevron(theme: theme)
            }
            .foregroundStyle(theme.ink).lineBox(sub == nil ? 49 : 60)
            Rule(theme: theme)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t + (sub.map { ", " + $0 } ?? ""))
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
            Rule(theme: theme).padding(.top, BandMetrics.gap)
            ForEach(m.rows, id: \.area) { r in
                muscle(r, theme)
                Rule(theme: theme)
            }
            if !m.idle.isEmpty {
                Button { withAnimation(Motion.collapse.animation) { showIdle.toggle() } } label: {
                    LinkLabel("Not trained \u{00B7} \(m.idle.count)").foregroundStyle(theme.ink)
                }
                .buttonStyle(.studio).padding(.leading, 18).padding(.top, 24)
                if showIdle { Text(m.idle.joined(separator: ", ")).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 8) }
            }
            if m.rows.isEmpty {
                Text(EmptyText.muscles).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 16)
            }
        }
        .padding(.horizontal, gutter)
        .onAppear {
            if UserDefaults.standard.string(forKey: "PMScreen") == "musclesopen" { open = m.rows.first { !$0.lifts.isEmpty }?.area }
        }
    }

    /// One muscle: its row (a button when lifts counted this week), and under it the lifts.
    @ViewBuilder private func muscle(_ r: MusclesScreen.Row, _ theme: Theme) -> some View {
        let isOpen = open == r.area && !r.lifts.isEmpty
        if r.lifts.isEmpty {
            head(r, theme)
                .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(r))
        } else {
            Button { toggle(r.area) } label: { head(r, theme).contentShape(Rectangle()) }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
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
