import SwiftUI
import AppCore
import Engine
import StoreCore

/* The pages behind Progress, each in the full colour of the tab it was opened from (owner, 1 January 2027): a back
   chevron, a big title, a small line under it, then the chart or hairline rows. A page of rows has a shorter wash, so
   they stand on its pale foot.
   app.trackPage is the way here, pages joined by ">" (Back goes to the page you came from, as
   the web's stack does):
     all                 All workouts (See all ›), by month; a row opens its workout
     prs                 new bests in History's twelve weeks; a row opens its lift
     metric:<key>        a Trends row's page: Daily / Weekly, the trend chart drawing itself in,
                         and for Charge what has been moving it; Weight has its own (ProgressPages.swift)
     running             easy pace at the same heart rate, race estimates (ProgressPages.swift)
     workout:<date>:<ts> one workout against last time, with Edit (the log sheet on it) and Delete
     lift:<key>|<name>   a lift's page: est. max, chart, new bests, recent sessions
     week                Train's week in numbers, its review and History (WeekPage.swift)
     lifts / blocks      History's Lifts (with search) and Blocks rows
   From AppCore's MetricDetail, WorkoutPage, LiftPage, LiftIndex and BlockHistory. */
struct TrackListPage: View {
    @Environment(AppModel.self) private var app
    let page: String
    let topInset: CGFloat

    var body: some View {
        let path = page.split(separator: ">").map(String.init)
        let ids = path.indices.map { path[0...$0].joined(separator: ">") }
        ZStack {
            ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                TrackPageBody(seg: path[i], topInset: topInset)
                    .transition(UIAccessibility.isReduceMotionEnabled ? .identity : .move(edge: .trailing))
                    .zIndex(Double(i))
                    // VoiceOver stays on the page in front.
                    .accessibilityHidden(i < ids.count - 1)
            }
        }
    }
}

extension AppModel {
    /// Opens a Track page over the one showing (or over Track).
    func pushTrack(_ seg: String) {
        Haptics.play(.tap)
        let next = trackPage.map { $0 + ">" + seg } ?? seg
        if UIAccessibility.isReduceMotionEnabled { trackPage = next } else { withAnimation(Motion.doneSlide.animation) { trackPage = next } }
        markFresh()
    }
    /// Back: the page you came from, or Track.
    func popTrack() {
        var p = (trackPage ?? "").split(separator: ">").map(String.init)
        if !p.isEmpty { p.removeLast() }
        let next: String? = p.isEmpty ? nil : p.joined(separator: ">")
        if UIAccessibility.isReduceMotionEnabled { trackPage = next } else { withAnimation(Motion.sheetOut.animation) { trackPage = next } }
    }
}

/// One page of the stack.
private struct TrackPageBody: View {
    @Environment(AppModel.self) private var app
    let seg: String
    let topInset: CGFloat

    var body: some View {
        let theme = app.theme.page(bandTab)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content(theme).environment(\.pageTab, bandTab)
                    Spacer(minLength: 60)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .pageBand(theme, bandTab, inset: topInset, reach: reach)
                .padding(.top, topInset)
            }
            // -PMScreen weightchart / weighttap: the Weight page at its chart.
            .onAppear {
                // -PMScreen history: the week's page at its foot.
                if seg == "week", MotionShots.screen == "history" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo("train-history", anchor: .top) }
                }
                guard seg == "metric:weight", ["weightchart", "weighttap"].contains(MotionShots.screen ?? "") else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo("weight-chart", anchor: UnitPoint(x: 0.5, y: 0.12)) }
            }
        }
        .overlay(alignment: .top) { PageStrip(theme: theme, tab: bandTab, height: topInset, reach: reach) }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
        .background(theme.paper.ignoresSafeArea())
        .swipeBack { app.popTrack() }
    }

    /// A page is the colour of the tab it was opened from: everything in Trends is Progress's, the
    /// same Charge or lift opened from Recover or Train is theirs.
    private var bandTab: Tab { app.tab }
    private var reach: CGFloat { ["all", "prs", "lifts", "blocks"].contains(seg) || seg.hasPrefix("workout:") ? 0.5 : 1 }

    @ViewBuilder private func content(_ theme: Theme) -> some View {
        if seg == "all" || seg == "prs" {
            HistoryListPage(prs: seg == "prs")
        } else if seg == "metric:weight" {
            WeightPageView()
        } else if seg == "running" {
            RunningPageView()
        } else if seg.hasPrefix("metric:"), let m = TrackScreen.Metric(rawValue: String(seg.dropFirst(7))) {
            MetricDetailPage(metric: m)
        } else if seg.hasPrefix("workout:") {
            let (d, ts) = Self.dateTs(seg.dropFirst(8))
            WorkoutPageView(date: d, timestamp: ts)
        } else if seg.hasPrefix("lift:") {
            let kn = seg.dropFirst(5).split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            LiftPageView(key: kn[0], name: kn.count > 1 ? kn[1] : "")
        } else if seg == "lifts" {
            LiftsPageView()
        } else if seg == "cardio" {
            CardioPageView()
        } else if seg == "week" {
            WeekPage()
        } else if seg == "blocks" {
            BlocksPageView()
        } else {
            PageHeader(title: "Progress", sub: nil)
        }
    }

    static func dateTs(_ s: Substring) -> (String, String?) {
        let p = s.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return (p[0], p.count > 1 && !p[1].isEmpty ? p[1] : nil)
    }
}

// MARK: - Shared pieces

/// The page's top: the back chevron, the big light title and the small line under it.
struct PageHeader: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab
    let title: String
    let sub: String?
    /// The space under it.
    var gap: CGFloat = 34

    var body: some View {
        let theme = app.theme.page(pageTab)
        VStack(alignment: .leading, spacing: 0) {
            BigPageTop(theme: theme.on(pageTab)) { app.popTrack() }
            BigPageTitle(theme: theme.on(pageTab), title: title, subtitle: sub)
        }
        .padding(.bottom, gap)
    }
}

/// A section's small capitals heading.
private struct SecHead: View {
    let text: String
    let theme: Theme
    var body: some View { Text(text.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading) }
}

/// The outlined pill beside a black one (Delete, Cancel); filled while it waits for the second tap.
struct OutlinePill: View {
    let title: String
    let theme: Theme
    var armed = false
    /// The words and the edge in another colour (theme.bad for a destructive one).
    var tint: Color? = nil
    var pad: CGFloat = 22
    let action: () -> Void
    private var edge: Color { tint ?? theme.ink }
    private var words: Color { armed ? theme.paper : edge }
    private var fill: Color { armed ? edge : Color.clear }
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).studio(11, 500, tracking: 0.99)
                .foregroundStyle(words).lineLimit(1)
                .padding(.horizontal, pad).frame(height: 42)
                .background(Capsule().fill(fill))
                .overlay(Capsule().strokeBorder(edge, lineWidth: 1))
                .tapArea(1)
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel(title)
    }
}

private extension Theme {
    /// --hair: the score panel's lighter rules.
    var hair: Color { ink.opacity(0.16) }
    /// The lime of a driver that helps.
    var lime: Color { Color(hex: 0xC6F333) }
}

// MARK: - All workouts and new bests

private struct HistoryListPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab
    let prs: Bool

    var body: some View {
        let theme = app.theme.page(pageTab)
        let h = app.trackHistoryModel()
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: prs ? "New bests" : "All sessions", sub: prs ? "\(h.prRows.count) in 12 weeks" : "\(h.all.count) logged")
            if prs {
                VStack(spacing: 0) {
                    ForEach(Array(h.prRows.enumerated()), id: \.offset) { i, r in
                        row(r.title, r.sub, theme) {
                            let p = h.prs[i]
                            app.pushTrack("lift:\(TrackSessions.liftKey(p.name))|\(p.name)")
                        }
                    }
                }
                .padding(.horizontal, gutter).rise(0)
            } else if h.all.isEmpty {
                Text(EmptyText.history).studio(14, 400).foregroundStyle(theme.ink).padding(.horizontal, gutter)
            } else {
                ForEach(Array(h.months(today: app.day.today).enumerated()), id: \.offset) { i, g in
                    VStack(spacing: 0) {
                        HStack {
                            Text(g.label.uppercased()).studio(11, 500, tracking: 0.99)
                            Spacer()
                            Text("\(g.list.count)").studio(11, 500).opacity(0.6)
                        }
                        .foregroundStyle(theme.ink).padding(.bottom, 8)
                        ForEach(Array(g.list.enumerated()), id: \.offset) { _, w in
                            row(w.name, w.sub, theme) { app.pushTrack("workout:\(w.date):\(w.timestamp)") }
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, i == 0 ? 0 : 14)
                    .rise(min(i, 4))
                }
            }
        }
    }

    private func row(_ title: String, _ sub: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title).studio(15, 500).lineLimit(1)
                Text(sub).studio(13, 500)
            }
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
    }
}

// MARK: - A Trends row's page

/* Every page inside Trends reads in one order (2026-12-25, as Charge's): the figure with its unit,
   the pill and what it is against, the line, a sentence or two on what is
   happening, then the numbers under it. */

/// The figure a Trends page leads with.
private struct TrendFigure: View {
    let theme: Theme
    let big: String, unit: String?
    var spoken: String? = nil
    var body: some View {
        // The last digit goes without the tight spacing, which would shave its right edge; the gap
        // before the unit gives those 4.8 back.
        HStack(alignment: .firstTextBaseline, spacing: -0.8) {
            // Fixed: the 81 pt line box is shorter than the type, and must not shrink it.
            (Text(String(big.dropLast())).tracking(-4.8) + Text(String(big.suffix(1)))).font(Inter.font(96, 400)).lineLimit(1).fixedSize()
            if let unit { Text(unit).studio(24, 400).fixedSize() }
        }
        .foregroundStyle(theme.ink).frame(height: 81).padding(.leading, -4)
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken ?? big + (unit.map { " " + $0 } ?? ""))
    }
}

/// Under the figure: how far it moved in a pill, and what that is against in small capitals.
private struct TrendPill: View {
    let theme: Theme
    let pill: String?, caption: String?
    var body: some View {
        HStack(spacing: 12) {
            if let pill {
                Text(pill).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                    .padding(.horizontal, 10).frame(height: 24)
                    .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1))
            }
            if let caption { Text(caption.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink) }
        }
        .padding(.top, 12)
    }
}

/// The line, at one height on every page.
private struct TrendFrame: View {
    let theme: Theme
    let spoken: String
    var empty: String = ""
    let chart: (Double) -> TrendChart?
    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { g in
                if let c = chart(g.size.width) { TrendChartView(chart: c, theme: theme) }
                else { Text(empty).studio(13, 500).foregroundStyle(theme.ink).frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .frame(height: TrendChart.height).padding(.vertical, 7)
            .accessibilityElement().accessibilityLabel(spoken)
        }
        .padding(.top, 12)
    }
}

/// What is happening, in a sentence or two under the line.
private struct TrendSays: View {
    let theme: Theme
    let text: String
    var body: some View {
        Text(text).studio(13, 500).foregroundStyle(theme.ink.opacity(0.8)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
    }
}

private struct MetricDetailPage: View {
    @Environment(\.pageTab) private var pageTab
    @Environment(AppModel.self) private var app
    let metric: TrackScreen.Metric
    @State private var period: MetricDetail.Period = .daily

    /// Day · Week: Week shows the weekly view.
    private var weekly: Binding<Bool> {
        Binding(get: { period == .weekly }, set: { w in pickPeriod(w) })
    }

    private func pickPeriod(_ week: Bool) {
        let p: MetricDetail.Period = week ? .weekly : .daily
        guard p != period else { return }
        Haptics.play(.tick); period = p
    }

    var body: some View {
        let theme = app.theme.page(pageTab)
        let d = app.model("metric:\(metric.rawValue):\(period)") { [metric, period] inp in MetricDetail(day: inp.day, records: inp.records, content: inp.content, metric: metric, period: period, readings: metric == .charge ? inp.readings : nil) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: d.title, sub: nil, gap: 20)
            DaySeg(theme: theme.on(pageTab), week: weekly, day: "Day")
                .padding(.horizontal, gutter)
            VStack(alignment: .leading, spacing: 0) {
                if let big = d.big {
                    TrendFigure(theme: theme.on(pageTab), big: big, unit: d.unit)
                    TrendPill(theme: theme.under(pageTab), pill: d.delta?.text, caption: d.captions.first)
                }
                // The trend chart: the line draws itself in (900 ms), then the last point pops.
                TrendFrame(theme: theme, spoken: d.spoken, empty: d.empty ?? "") { d.chart(width: $0) }.id(period)
                ForEach(Array(d.captions.dropFirst().enumerated()), id: \.offset) { _, c in TrendSays(theme: theme, text: c) }
                if let t = d.trend {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("BODY TREND").studio(11, 500, tracking: 0.99)
                        Text(t).studio(13, 500).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(theme.ink).padding(.top, 12)
                }
                if let n = d.note { TrendSays(theme: theme, text: n) }
                if let dr = d.drivers { DriversPanel(drivers: dr, theme: theme) }
            }
            .padding(.horizontal, gutter).padding(.top, 20)
            .rise(0)
        }
    }
}

/// The line over its band, smooth, ending in a plain dot; a stretch with nothing logged is dotted. Three quiet
/// numbers at the left and the dates under it, no rules.
private struct TrendChartView: View {
    @Environment(\.pageTab) private var pageTab
    let chart: TrendChart
    let theme: Theme

    var body: some View {
        let c = chart, ink = theme.on(pageTab).ink
        let at = c.line.map { CGPoint(x: $0.x, y: $0.y) }
        let gaps = Set(c.gaps.compactMap { g in c.line.firstIndex(of: g.0) })
        FreshTimeline(ms: 500 + Motion.chartDots.delayMs + Motion.chartDots.ms) { k in
            let t = k * (500 + Motion.chartDots.delayMs + Motion.chartDots.ms)
            let draw = k >= 1 ? 1 : Motion.chartDraw.progress(atMs: t - 500)
            let dot = k >= 1 ? 1 : Motion.chartDots.progress(atMs: t - 500)
            ZStack(alignment: .topLeading) {
                back(c, at)
                SmoothLine(at: at, gaps: gaps)
                    .trim(from: 0, to: draw)
                    .stroke(ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                SmoothLine(at: at, gaps: gaps, onlyGaps: true)
                    .stroke(ink.opacity(0.75), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 6]))
                    .opacity(draw >= 1 ? 1 : 0)
                if let last = at.last {
                    Circle().fill(ink).frame(width: 10, height: 10).scaleEffect(dot).opacity(dot > 0 ? 1 : 0).position(last)
                }
            }
            .frame(width: c.width, height: TrendChart.height, alignment: .topLeading)
        }
        // Labels placed to the point: the chart keeps the default text size.
        .dynamicTypeSize(.large)
    }

    /// What stands still behind the line.
    private func back(_ c: TrendChart, _ at: [CGPoint]) -> some View {
        ZStack(alignment: .topLeading) {
            if let z = c.zone {
                let top = max(0, z.top), foot = min(c.baseline, z.bottom), left: CGFloat = TrendChart.padL
                BandStrip(theme: theme, tab: pageTab, top: top, bottom: foot, open: z.top < 0).frame(width: c.width + gutter * 2).offset(x: -gutter)
                BandName(text: z.label, theme: theme, line: at.map { CGPoint(x: $0.x - left, y: $0.y) }, top: top, bottom: foot,
                         size: CGSize(width: c.width - left, height: c.baseline))
                    .offset(x: left)
            }
            if !c.band.isEmpty {
                // How sure a body fat reading is.
                Path { p in p.addLines(c.band.map { CGPoint(x: $0.x, y: $0.y) }); p.closeSubpath() }
                    .fill(theme.on(pageTab).ink.opacity(0.16))
            }
            ForEach(Array(c.ticks.enumerated()), id: \.offset) { i, tk in
                if i % 2 == 0 {
                    Text(tk.text).studio(11, 500).foregroundStyle(theme.ink.opacity(0.72)).fixedSize()
                        .position(x: TrendChart.padL - 10, y: tk.y).offset(x: -width(tk.text) / 2)
                }
            }
            ForEach(Array(apart(c.labels).enumerated()), id: \.offset) { _, l in
                let w = width(l.text)
                Text(l.text).studio(11, 500).foregroundStyle(theme.ink.opacity(0.78)).fixedSize()
                    .position(x: l.x + (l.anchor == "start" ? w / 2 : l.anchor == "end" ? -w / 2 : 0), y: TrendChart.height - 7)
            }
        }
    }

    /// The dates that fit side by side: the first and the last, and those between with room round them.
    private func apart(_ all: [TrendChart.Label]) -> [TrendChart.Label] {
        func span(_ l: TrendChart.Label) -> (CGFloat, CGFloat) {
            let w = width(l.text), from = CGFloat(l.x) - (l.anchor == "start" ? 0 : l.anchor == "end" ? w : w / 2)
            return (from, from + w)
        }
        guard all.count > 2, let end = all.last else { return all }
        var out = [all[0]]
        for l in all.dropFirst().dropLast() where span(l).0 > span(out[out.count - 1]).1 + 10 && span(l).1 + 10 < span(end).0 { out.append(l) }
        return out + [end]
    }

    /// About how wide an 11 pt label sets (Inter's figures and lower case), to anchor it as the SVG does.
    private func width(_ s: String) -> CGFloat { CGFloat(s.count) * 6.3 }
}

/// renderScoreDrivers: the last seven mornings' movers, costs first with how to improve.
private struct DriversPanel: View {
    let drivers: MetricDetail.Drivers
    let theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What\u{2019}s moving your score").studio(20, 400, tracking: -0.4)
                    .accessibilityAddTraits(.isHeader)
                Text("Last 7 mornings, in points").studio(13, 400).foregroundStyle(theme.dim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme.ink)
            .padding(.top, 20).padding(.bottom, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.hair).frame(height: 1) }
            if drivers.dropping.isEmpty {
                Text("Nothing has been costing you more than a point this week.").studio(13, 500).foregroundStyle(theme.ink).padding(.top, 16)
            } else {
                label("Dropping it \u{00B7} how to improve")
                ForEach(Array(drivers.dropping.enumerated()), id: \.offset) { _, d in row(d) }
            }
            if !drivers.holding.isEmpty {
                label("Holding it up")
                ForEach(Array(drivers.holding.enumerated()), id: \.offset) { _, d in row(d) }
            }
        }
    }

    private func label(_ t: String) -> some View {
        Text(t.uppercased()).kicker().foregroundStyle(theme.ink).opacity(0.75).padding(.top, 24).padding(.bottom, 8)
    }

    private func row(_ d: MetricDetail.Driver) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(d.label).studio(15, 500).frame(width: 145, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.hair)
                        Capsule().fill(d.negative ? theme.bad : theme.lime).frame(width: g.size.width * d.bar)
                    }
                }
                .frame(height: 6)
                Text(d.pts).studio(15, 500).frame(width: 34, alignment: .trailing)
            }
            if let s = d.sub { Text(s).studio(13, 500).opacity(0.7) }
            if let f = d.fix {
                Text(f).studio(13, 500).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 11)
                    .overlay(alignment: .leading) { Rectangle().fill(Color(hex: 0xB7F02A)).frame(width: 2) }
                    .padding(.top, 8)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.vertical, 7)
        .overlay(alignment: .top) { Rectangle().fill(theme.hair).frame(height: 1) }
    }
}

// MARK: - One workout

private struct WorkoutPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab
    let date: String
    let timestamp: String?

    var body: some View {
        let theme = app.theme.page(pageTab)
        let found = app.model("workout:\(date):\(timestamp ?? "")") { [date, timestamp] inp in WorkoutPage(records: inp.records, date: date, timestamp: timestamp, content: inp.content) }
        if let w = found {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: w.title, sub: w.sub)
                HStack(spacing: 0) {
                    ForEach(Array(w.stats.enumerated()), id: \.offset) { i, s in
                        VStack(spacing: 7) {
                            Text(s.value).studio(34, 300, tracking: -1.7).lineLimit(1).minimumScaleFactor(0.6)
                            Text(s.label.uppercased()).micro()
                        }
                        .foregroundStyle(theme.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .overlay(alignment: .leading) { if i > 0 { Rectangle().fill(theme.line).frame(width: 1) } }
                    }
                }
                .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
                .padding(.horizontal, gutter).rise(0)
                if !w.rows.isEmpty || w.type == "strength" {
                    VStack(alignment: .leading, spacing: 0) {
                        SecHead(text: w.heading, theme: theme).padding(.bottom, 6)
                        ForEach(Array(w.rows.enumerated()), id: \.offset) { i, r in
                            HStack(alignment: .center) {
                                Text(r.name).studio(16, 500)
                                Spacer(minLength: 10)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(r.detail).studio(14, 500)
                                    if let v = r.vs { Text(v).studio(12, 500).opacity(0.75) }
                                }
                                .multilineTextAlignment(.trailing)
                            }
                            .foregroundStyle(theme.ink).frame(minHeight: 55)
                            .overlay(alignment: .bottom) { if i < w.rows.count - 1 { Rectangle().fill(theme.line).frame(height: 1) } }
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, 12).padding(.bottom, 20).rise(1)
                }
                if let n = w.notes {
                    VStack(alignment: .leading, spacing: 14) {
                        SecHead(text: "Notes", theme: theme)
                        Text(n).studio(16, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 12).padding(.bottom, 10)
                    .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
                    .padding(.horizontal, gutter).rise(2)
                }
                HStack(spacing: 10) {
                    if WorkoutPage.logTarget(records: app.records, key: w.key) != nil {
                        PillButton(title: "Edit", theme: theme) { app.openLog(editing: w.key) }
                    }
                    OutlinePill(title: "Delete", theme: theme, armed: false, tint: theme.bad) { delete(w) }
                }
                .padding(.horizontal, gutter).padding(.top, 28).rise(3)
            }
        } else {
            PageHeader(title: "Session", sub: nil)
            Text("This session has been deleted.").studio(14, 500).foregroundStyle(theme.ink).padding(.horizontal, gutter)
        }
    }

    /// Delete goes at once; Undo on the toast writes the record back.
    private func delete(_ w: WorkoutPage) {
        let key: String = w.key
        let old: JSONValue? = app.records[key]
        let writes = HealthMerge.deleting(key, records: app.records)
        // Undo puts the session back and forgets that it went.
        let before: [(key: String, value: JSONValue?)] = writes.map { (key: $0.key, value: $0.key == key ? old : app.records[$0.key]) }
        app.write(writes)
        app.showToast("Session deleted", undo: { [app] in app.write(before) })
        app.popTrack()
    }
}

// MARK: - A lift's page

private struct LiftPageView: View {
    @Environment(\.pageTab) private var pageTab
    @Environment(AppModel.self) private var app
    let key: String
    let name: String

    var body: some View {
        let theme = app.theme.page(pageTab)
        // Through the model cache, as the other pages: not built again on every redraw.
        let l = app.model("liftpage:\(key)|\(name)") { [key, name] inp in LiftPage(day: inp.day, records: inp.records, key: key, name: name, content: inp.content) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: l.title, sub: l.why, gap: 14)
            VStack(alignment: .leading, spacing: 0) { page(l, theme) }.padding(.horizontal, gutter).rise(0)
        }
    }

    @ViewBuilder private func page(_ l: LiftPage, _ theme: Theme) -> some View {
            if let big = l.big {
                TrendFigure(theme: theme.on(pageTab), big: big, unit: l.unit, spoken: "Estimated max, \(big) \(l.unit)" + (l.chip.map { ", " + $0.text } ?? ""))
                    .padding(.top, 16)
                TrendPill(theme: theme.under(pageTab), pill: l.chip?.text, caption: l.caption)
                TrendFrame(theme: theme, spoken: "Estimated max over time" + (l.line.map { ". " + $0 } ?? ""), empty: "Two sessions draw the line.") {
                    l.trend(width: $0, timeZone: app.day.timeZone)
                }
                TrendSays(theme: theme, text: l.explain)
            }
            if !l.prs.isEmpty { section("New bests", l.prs, theme).padding(.top, 20) }
            if !l.recent.isEmpty { section("Recent sessions", l.recent, theme).padding(.top, 20) }
    }

    private func section(_ h: String, _ rows: [LiftPage.Row], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SecHead(text: h, theme: theme).padding(.top, 12).padding(.bottom, 6)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 8) {
                    if let t = r.tag {
                        Text(t.uppercased()).micro().padding(.horizontal, 6).lineBox(18)
                            .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                    }
                    Text(r.left).studio(16, 500)
                    Spacer(minLength: 8)
                    Text(r.right).studio(14, 500)
                }
                .foregroundStyle(theme.ink).lineBox(37)
                .overlay(alignment: .bottom) { if i < rows.count - 1 { Rectangle().fill(theme.line).frame(height: 1) } }
                .accessibilityElement(children: .combine)
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
    }
}

// MARK: - Cardio

/// The week's minutes toward the healthy range, eight weeks of them, then running and each machine
/// with how it is moving.
private struct CardioPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab

    var body: some View {
        let theme = app.theme.page(pageTab)
        let p = app.model("cardiopage") { inp in CardioPage(day: inp.day, records: inp.records) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Cardio", sub: nil, gap: 20)
            VStack(alignment: .leading, spacing: 0) {
                TrendFigure(theme: theme.on(pageTab), big: JS.str(p.minutes), unit: "min", spoken: "\(JS.str(p.minutes)) minutes this week")
                TrendPill(theme: theme.under(pageTab), pill: p.change?.text, caption: p.change == nil ? "Last 7 days" : "Vs the week before")
                TrendFrame(theme: theme, spoken: "Minutes a week, the last eight weeks: " + p.weeks.map { JS.str($0) }.joined(separator: ", ")) {
                    p.trend(width: $0, timeZone: app.day.timeZone)
                }
                TrendSays(theme: theme, text: p.caption + ". " + CardioPage.explain)
                Rectangle().fill(.clear).frame(height: 12)
                ForEach(p.rows, id: \.key) { r in
                    let row = ProgressRow(theme: theme, title: r.name, sub: r.sub, spark: r.spark, delta: r.change, good: r.up)
                    // Running has a page of its own.
                    if r.key == "run" { Button { app.pushTrack("running") } label: { row }.buttonStyle(.studio).accessibilityHint("Opens Running") }
                    else { row }
                }
            }
            .padding(.horizontal, gutter).rise(0)
        }
    }
}

// MARK: - Lifts and Blocks

private struct LiftsPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab
    @State private var query = ""
    @State private var showAll = false

    var body: some View {
        let theme = app.theme.page(pageTab)
        // Built once per change to the records, not on every key typed in the search.
        let idx = app.model("liftindex") { inp in LiftIndex(records: inp.records, content: inp.content, today: inp.day.today) }
        let rows = query.trimmingCharacters(in: .whitespaces).isEmpty ? (showAll ? idx.rows : Array(idx.rows.prefix(LiftIndex.max))) : idx.search(query)
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Lifts", sub: nil)
            VStack(spacing: 0) {
                TextField("", text: $query, prompt: Text("Search a lift").foregroundStyle(theme.ink.opacity(0.55)))
                    .font(Inter.font(13.5, 500)).foregroundStyle(theme.ink)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .padding(.horizontal, 20).frame(height: 50)
                    .modifier(TileGround(theme: theme, corner: 25))
                if !rows.isEmpty {
                    HStack {
                        SecHead(text: "Your best", theme: theme)
                        Text("VS LAST MONTH").studio(11, 500, tracking: 0.99).foregroundStyle(theme.dim).fixedSize()
                    }
                    .padding(.top, 24).padding(.bottom, 6)
                }
                if rows.isEmpty {
                    Text(idx.rows.isEmpty ? "Log a lift and it shows up here." : "No lift by that name.").studio(13, 500).foregroundStyle(theme.dim)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
                }
                ForEach(rows, id: \.key) { r in
                    Button { app.pushTrack("lift:\(r.key)|\(r.name)") } label: {
                        ProgressRow(theme: theme, title: r.name, sub: r.sub, spark: r.spark, delta: r.delta?.text, good: r.delta?.good ?? false)
                    }
                    .buttonStyle(.studio)
                }
                if !showAll, query.trimmingCharacters(in: .whitespaces).isEmpty, idx.rows.count > LiftIndex.max {
                    OutlinePill(title: "Show all \(idx.rows.count)", theme: theme) { showAll = true }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 16)
                }
            }
            .padding(.horizontal, gutter).rise(0)
        }
    }
}

private struct BlocksPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab

    var body: some View {
        let theme = app.theme.page(pageTab)
        let b = app.model("blockhistory") { inp in BlockHistory(day: inp.day, records: inp.records, content: inp.content) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Blocks", sub: nil)
            VStack(alignment: .leading, spacing: 0) {
                if let e = b.empty {
                    Text(e).studio(13, 500).foregroundStyle(theme.ink).padding(.top, 14)
                }
                ForEach(Array(b.rows.enumerated()), id: \.offset) { i, r in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(r.title.uppercased()).kicker()
                            Spacer()
                            Text(r.right.uppercased()).kicker()
                        }
                        GeometryReader { g in Rectangle().fill(theme.barMuted).frame(width: g.size.width * r.bar) }
                            .frame(height: 8).padding(.top, 5)
                        (Text(r.sub) + Text(r.delta.map { " \u{00B7} " + $0 } ?? "").foregroundColor(theme.ink.opacity(r.current ? 0.6 : 1)))
                            .studio(13, 500).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 11)
                            .overlay(alignment: .leading) { Rectangle().fill(theme.ink).frame(width: 1) }
                            .padding(.top, 4)
                    }
                    .foregroundStyle(theme.ink).padding(.top, i == 0 ? 12 : 14)
                }
                if let s = b.summary {
                    Text(s).studio(13, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
                }
            }
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
            .padding(.horizontal, gutter).padding(.top, 12).rise(0)
        }
    }
}

private struct PageTabKey: EnvironmentKey { static let defaultValue: Tab = .track }
extension EnvironmentValues {
    /// The tab whose colour a pushed Progress page wears (TrackPageBody.bandTab).
    var pageTab: Tab {
        get { self[PageTabKey.self] }
        set { self[PageTabKey.self] = newValue }
    }
}

