import SwiftUI
import AppCore

/* Track's pages in the old app's detail-page look (#s2page, #s2detail): Track's colour fading in
   from the top, an outlined back button, a big title, a small line under it, hairline rows.
   app.trackPage is the way here, pages joined by ">" (Back goes to the page you came from, as
   the web's stack does):
     all                 All workouts (See all ›), by month; a row opens its workout
     prs                 PRs set in History's twelve weeks; a row opens its lift
     metric:<key>        a Trends row's page: Daily / Weekly, the trend chart drawing itself in,
                         and for Charge what has been moving it
     workout:<date>:<ts> one workout against last time, with Edit and Delete
     edit:<date>:<ts>    its edit form
     lift:<key>|<name>   a lift's page: est. max, chart, PRs, recent sessions
     lifts / blocks      History's Lifts (with search) and Blocks rows
   From AppCore's MetricDetail, WorkoutPage, WorkoutEdit, LiftPage, LiftIndex and BlockHistory. */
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
        let theme = app.theme
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content(theme)
                Spacer(minLength: 60)
            }
            .padding(.top, topInset)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
        .background(alignment: .top) {
            let band = theme.band(.track), top = theme.mode == .white ? 0.62 : 1.0
            LinearGradient(colors: [band.opacity(top), band.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 280 + topInset)
                .ignoresSafeArea(edges: .top)
        }
        .background(theme.paper.ignoresSafeArea())
    }

    @ViewBuilder private func content(_ theme: Theme) -> some View {
        if seg == "all" || seg == "prs" {
            HistoryListPage(prs: seg == "prs")
        } else if seg.hasPrefix("metric:"), let m = TrackScreen.Metric(rawValue: String(seg.dropFirst(7))) {
            MetricDetailPage(metric: m)
        } else if seg.hasPrefix("workout:") {
            let (d, ts) = Self.dateTs(seg.dropFirst(8))
            WorkoutPageView(date: d, timestamp: ts)
        } else if seg.hasPrefix("edit:") {
            let (d, ts) = Self.dateTs(seg.dropFirst(5))
            WorkoutEditView(date: d, timestamp: ts)
        } else if seg.hasPrefix("lift:") {
            let kn = seg.dropFirst(5).split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            LiftPageView(key: kn[0], name: kn.count > 1 ? kn[1] : "")
        } else if seg == "lifts" {
            LiftsPageView()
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

/// The page's top: the outlined back button, the title (46 pt; 54 on a Trends page) and the small
/// line under it.
struct PageHeader: View {
    @Environment(AppModel.self) private var app
    let title: String
    let sub: String?
    var size: CGFloat = 46

    var body: some View {
        let theme = app.theme
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Button { app.popTrack() } label: {
                    Circle().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1).frame(width: 46, height: 46)
                        .overlay(BackChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 20, height: 20))
                        .contentShape(Circle())
                }
                .buttonStyle(.studio).offset(x: 14, y: 12)
                .accessibilityLabel("Back")
                let s = size == 46 && title.count > 12 ? 40 : size
                Text(title).studio(s, 500, tracking: -s * 0.05).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(height: s * 0.98, alignment: .leading).padding(.trailing, 20).offset(x: 20, y: 78)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, minHeight: 150, maxHeight: 150, alignment: .topLeading)
            if let sub {
                Text(sub.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                    .padding(.top, 4).padding(.horizontal, gutter).padding(.bottom, 12)
            }
        }
    }
}

/// A section's small capitals heading.
private struct SecHead: View {
    let text: String
    let theme: Theme
    var body: some View { Text(text.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading) }
}

/// The outlined pill beside a black one (Delete, Cancel); filled while it waits for the second tap.
private struct OutlinePill: View {
    let title: String
    let theme: Theme
    var armed = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).studio(11, 500, tracking: 0.99)
                .foregroundStyle(armed ? theme.paper : theme.ink)
                .padding(.horizontal, 22).frame(height: 42)
                .background(Capsule().fill(armed ? theme.ink : .clear))
                .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel(title)
    }
}

private extension Theme {
    /// --hair: the score panel's lighter rules.
    var hair: Color { ink.opacity(0.16) }
    /// --ink-bad and the lime of a driver that helps.
    var bad: Color { mode == .white ? Color(hex: 0xCB3318) : Color(hex: 0xF45A3C) }
    var lime: Color { Color(hex: 0xC6F333) }
}

// MARK: - All workouts and PRs

private struct HistoryListPage: View {
    @Environment(AppModel.self) private var app
    let prs: Bool

    var body: some View {
        let theme = app.theme
        let h = app.trackHistoryModel()
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: prs ? "PRs" : "All sessions", sub: prs ? "\(h.prRows.count) in 12 weeks" : "\(h.all.count) logged")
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

private struct MetricDetailPage: View {
    @Environment(AppModel.self) private var app
    let metric: TrackScreen.Metric
    @State private var period: MetricDetail.Period = .daily

    var body: some View {
        let theme = app.theme
        let d = app.model("metric:\(metric.rawValue):\(period)") { [metric, period] inp in MetricDetail(day: inp.day, records: inp.records, content: inp.content, metric: metric, period: period) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: d.title, sub: nil, size: 54)
            HStack(spacing: 20) {
                ForEach(MetricDetail.Period.allCases, id: \.self) { p in
                    let on = p == period
                    Button {
                        guard !on else { return }
                        Haptics.play(.tick); period = p; app.markFresh()
                    } label: {
                        Text(p == .daily ? "Daily" : "Weekly").studio(12, 500).foregroundStyle(theme.ink)
                            .lineBox(19)
                            .padding(.vertical, 12).contentShape(Rectangle()).padding(.vertical, -12)
                            .overlay(alignment: .bottom) { Rectangle().fill(on ? theme.ink : .clear).frame(height: 2).offset(y: 2) }
                    }
                    .buttonStyle(.studio)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, gutter).padding(.top, 14)
            VStack(alignment: .leading, spacing: 0) {
                if let big = d.big {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        // Fixed: the 81 pt line box is shorter than the type, and must not shrink it.
                        Text(big).studio(96, 300, tracking: -7.2).lineLimit(1).fixedSize()
                        if let u = d.unit { Text(u).studio(24, 400) }
                    }
                    .foregroundStyle(theme.mode == .black ? theme.accent(.track) : theme.ink).frame(height: 81).padding(.leading, -4)
                    .accessibilityElement(children: .ignore).accessibilityLabel(big + (d.unit.map { " " + $0 } ?? ""))
                    HStack(spacing: 12) {
                        if let dl = d.delta {
                            Text(dl.text).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                                .padding(.horizontal, 10).frame(height: 24)
                                .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1))
                        }
                        if let c = d.captions.first { Text(c.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink) }
                    }
                    .padding(.top, 12)
                    ForEach(Array(d.captions.dropFirst().enumerated()), id: \.offset) { _, c in
                        Text(c).studio(13, 500).foregroundStyle(theme.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    }
                }
                // The trend chart: the line draws itself in (900 ms), then the last point pops.
                VStack(spacing: 0) {
                    Rectangle().fill(theme.line).frame(height: 1)
                    GeometryReader { g in
                        if let c = d.chart(width: g.size.width) {
                            TrendChartView(chart: c, theme: theme)
                        } else {
                            Text(d.empty ?? "").studio(13, 500).foregroundStyle(theme.dim).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(height: TrendChart.height).padding(.vertical, 7)
                    .id(period)
                    .accessibilityElement().accessibilityLabel(d.spoken)
                    Rectangle().fill(theme.line).frame(height: 1)
                }
                .padding(.top, 6)
                if let t = d.trend {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("BODY TREND").studio(11, 500, tracking: 0.99)
                        Text(t).studio(13, 500).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(theme.ink).padding(.top, 12)
                }
                if let n = d.note {
                    Text(n).studio(13, 500).foregroundStyle(theme.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                }
                if let dr = d.drivers { DriversPanel(drivers: dr, theme: theme) }
            }
            .padding(.horizontal, gutter).padding(.top, 20)
            .rise(0)
        }
    }
}

/// drawTrendChart, Studio look: five ruled ticks, the line at 1.2 pt, gaps drawn dotted over a
/// cut in the line, the last point as a dot, dates under it.
private struct TrendChartView: View {
    let chart: TrendChart
    let theme: Theme

    var body: some View {
        let c = chart
        FreshTimeline(ms: 500 + Motion.chartDots.delayMs + Motion.chartDots.ms) { k in
            let t = k * (500 + Motion.chartDots.delayMs + Motion.chartDots.ms)
            let draw = k >= 1 ? 1 : Motion.chartDraw.progress(atMs: t - 500)
            let dot = k >= 1 ? 1 : Motion.chartDots.progress(atMs: t - 500)
            ZStack(alignment: .topLeading) {
                ForEach(Array(c.ticks.enumerated()), id: \.offset) { _, tk in
                    Path { p in p.move(to: CGPoint(x: TrendChart.padL, y: tk.y)); p.addLine(to: CGPoint(x: c.width - TrendChart.padR, y: tk.y)) }
                        .stroke(theme.hair, lineWidth: 1)
                    Text(tk.text).studio(11, 500).foregroundStyle(theme.ink).fixedSize()
                        .position(x: TrendChart.padL - 5, y: tk.y).offset(x: -width(tk.text) / 2)
                }
                Path { p in
                    for (i, pt) in c.line.enumerated() { i == 0 ? p.move(to: CGPoint(x: pt.x, y: pt.y)) : p.addLine(to: CGPoint(x: pt.x, y: pt.y)) }
                }
                .trim(from: 0, to: draw)
                .stroke(theme.ink, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                if draw >= 1 {
                    ForEach(Array(c.gaps.enumerated()), id: \.offset) { _, g in
                        let seg = Path { p in p.move(to: CGPoint(x: g.0.x, y: g.0.y)); p.addLine(to: CGPoint(x: g.1.x, y: g.1.y)) }
                        seg.stroke(theme.paper, lineWidth: 3)
                        seg.stroke(theme.ink.opacity(0.75), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 5]))
                    }
                }
                if let last = c.line.last {
                    Circle().fill(theme.ink).frame(width: 6, height: 6).scaleEffect(dot).opacity(dot > 0 ? 1 : 0)
                        .position(x: last.x, y: last.y)
                }
                ForEach(Array(c.labels.enumerated()), id: \.offset) { _, l in
                    let w = width(l.text)
                    Text(l.text).studio(11, 500).foregroundStyle(theme.ink).fixedSize()
                        .position(x: l.x + (l.anchor == "start" ? w / 2 : l.anchor == "end" ? -w / 2 : 0), y: TrendChart.height - 7)
                }
            }
            .frame(width: c.width, height: TrendChart.height, alignment: .topLeading)
        }
        // Labels placed to the point: the chart keeps the default text size.
        .dynamicTypeSize(.large)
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
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 16) {
                    Text("01").studio(11, 500, tracking: 0.99).opacity(0.7)
                    Text("WHAT\u{2019}S MOVING YOUR SCORE").studio(11, 500, tracking: 0.99)
                        .padding(.horizontal, 12).frame(height: 20)
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1))
                    Spacer(minLength: 0)
                }
                Text("LAST 7 MORNINGS, IN POINTS").studio(11, 500)
            }
            .foregroundStyle(theme.ink)
            // The head sits on the chart's own bottom rule (the web's group-head top border is the same line).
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
        Text(t.uppercased()).studio(12, 500, tracking: 1.08).foregroundStyle(theme.ink).opacity(0.75).padding(.top, 24).padding(.bottom, 8)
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
    let date: String
    let timestamp: String?
    @State private var arming = false

    var body: some View {
        let theme = app.theme
        if let w = WorkoutPage(records: app.records, date: date, timestamp: timestamp) {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: w.title, sub: w.sub)
                HStack(spacing: 0) {
                    ForEach(Array(w.stats.enumerated()), id: \.offset) { i, s in
                        VStack(spacing: 7) {
                            Text(s.value).studio(34, 500, tracking: -1.7).lineLimit(1).minimumScaleFactor(0.6)
                            Text(s.label.uppercased()).studio(10, 500, tracking: 0.9)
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
                    PillButton(title: "Edit", theme: theme) { app.pushTrack("edit:\(w.date):\(w.timestamp)") }
                    OutlinePill(title: arming ? "Tap again to delete" : "Delete", theme: theme, armed: arming) { delete(w) }
                }
                .padding(.horizontal, gutter).padding(.top, 28).rise(3)
            }
            .task(id: arming) {
                guard arming else { return }
                try? await Task.sleep(for: .seconds(4))
                arming = false
            }
        } else {
            PageHeader(title: "Session", sub: nil)
            Text("This session has been deleted.").studio(14, 500).foregroundStyle(theme.ink).padding(.horizontal, gutter)
        }
    }

    /// confirmInPlace, tap mode: the first tap arms it for 4 s, the second deletes.
    private func delete(_ w: WorkoutPage) {
        guard arming else { Haptics.play(.warning); withAnimation(.easeOut(duration: 0.15)) { arming = true }; return }
        arming = false
        app.write([(key: w.key, value: nil)])
        app.showToast("Session deleted")
        app.popTrack()
    }
}

// MARK: - Editing a workout

private struct WorkoutEditView: View {
    @Environment(AppModel.self) private var app
    let date: String
    let timestamp: String?
    @State private var draft: WorkoutEdit? = nil

    var body: some View {
        let theme = app.theme
        VStack(alignment: .leading, spacing: 0) {
            if let e = draft {
                PageHeader(title: e.title, sub: TrackFmt.dayLong(date))
                form(e, theme)
            } else {
                PageHeader(title: "Edit", sub: TrackFmt.dayLong(date))
            }
        }
        .onAppear {
            if draft == nil, let f = WorkoutPage.find(app.records, date: date, timestamp: timestamp) { draft = WorkoutEdit(records: app.records, key: f.key) }
        }
    }

    private func binding(_ get: @escaping (WorkoutEdit) -> String, _ set: @escaping (inout WorkoutEdit, String) -> Void) -> Binding<String> {
        Binding(get: { draft.map(get) ?? "" }, set: { v in if var d = draft { set(&d, v); draft = d } })
    }

    private func field(_ text: Binding<String>, _ prompt: String, _ theme: Theme, numeric: Bool = false) -> some View {
        TextField("", text: text, prompt: Text(prompt).foregroundStyle(theme.ink.opacity(0.4)))
            .font(Inter.font(16, 500)).foregroundStyle(theme.ink)
            .keyboardType(numeric ? .decimalPad : .default)
            .autocorrectionDisabled(numeric)
            .padding(.horizontal, 2).frame(height: 37)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
    }

    private func colHead(_ t: String, _ w: CGFloat?, _ theme: Theme) -> some View {
        Text(t.uppercased()).studio(10, 500, tracking: 0.9).foregroundStyle(theme.ink).opacity(0.6)
            .frame(width: w, alignment: .leading).frame(maxWidth: w == nil ? .infinity : nil, alignment: .leading)
    }

    @ViewBuilder private func form(_ e: WorkoutEdit, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if e.type == "strength" {
                SecHead(text: "Lifts", theme: theme).padding(.top, 12)
                HStack(spacing: 8) {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    colHead("Sets", 44, theme); colHead("Reps", 74, theme); colHead("kg", 74, theme)
                }
                .padding(.top, 12)
                ForEach(e.lifts.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        field(binding({ $0.lifts[i].name }, { $0.lifts[i].name = $1 }), "Exercise", theme)
                        field(binding({ $0.lifts[i].sets }, { $0.lifts[i].sets = $1 }), "0", theme, numeric: true).frame(width: 44)
                        field(binding({ $0.lifts[i].reps }, { $0.lifts[i].reps = $1 }), "0", theme, numeric: true).frame(width: 74)
                        field(binding({ $0.lifts[i].kg }, { $0.lifts[i].kg = $1 }), "0", theme, numeric: true).frame(width: 74)
                    }
                    .padding(.top, 12)
                }
                Text("Lists work, like 10,8,8. Clear reps to drop a lift.").studio(14, 500).foregroundStyle(theme.ink).padding(.top, 12)
            } else if e.type == "run" {
                SecHead(text: "Run", theme: theme).padding(.top, 12)
                HStack(spacing: 8) {
                    Menu {
                        ForEach(WorkoutEdit.runTypes.indices, id: \.self) { i in
                            let t = WorkoutEdit.runTypes[i]
                            Button(t.label) { draft?.runType = t.key }
                        }
                    } label: {
                        Text(WorkoutEdit.runTypes.first { $0.key == e.runType }?.label ?? "Easy run").studio(16, 500).foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 37)
                            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
                    }
                    field(binding({ $0.km }, { $0.km = $1 }), "km", theme, numeric: true).frame(width: 74)
                    field(binding({ $0.minutes }, { $0.minutes = $1 }), "min", theme, numeric: true).frame(width: 74)
                }
                .padding(.top, 12)
                HStack(spacing: 8) { colHead("Type", nil, theme); colHead("km", 74, theme); colHead("min", 74, theme) }.padding(.top, 6)
            } else {
                SecHead(text: "Stretches", theme: theme).padding(.top, 12)
                HStack(spacing: 8) {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    colHead("Sets", 60, theme); colHead("Hold s", 74, theme)
                }
                .padding(.top, 12)
                ForEach(e.stretches.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        Text(e.stretches[i].name).studio(15, 500).foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                        field(binding({ $0.stretches[i].sets }, { $0.stretches[i].sets = $1 }), "0", theme, numeric: true).frame(width: 60)
                        field(binding({ $0.stretches[i].hold }, { $0.stretches[i].hold = $1 }), "0", theme, numeric: true).frame(width: 74)
                    }
                    .padding(.top, 12)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                SecHead(text: "Notes", theme: theme)
                field(binding({ $0.notes }, { $0.notes = $1 }), "How it went", theme)
            }
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
            .padding(.top, 24)
            HStack(spacing: 10) {
                PillButton(title: "Save", theme: theme) { save() }
                OutlinePill(title: "Cancel", theme: theme) { app.popTrack() }
            }
            .padding(.top, 30)
        }
        .padding(.top, 14)
        .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
        .padding(.horizontal, gutter)
        .rise(0)
    }

    private func save() {
        guard let e = draft else { return }
        switch e.save(content: app.content) {
        case .failure(let f):
            Haptics.play(.error); app.showToast(f.say)
        case .success(let v):
            app.write([(key: e.key, value: v)])
            app.showToast("Session updated")
            app.popTrack()
        }
    }
}

// MARK: - A lift's page

private struct LiftPageView: View {
    @Environment(AppModel.self) private var app
    let key: String
    let name: String

    var body: some View {
        let theme = app.theme
        let l = LiftPage(day: app.day, records: app.records, key: key, name: name)
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: l.title, sub: l.big == nil ? EmptyText.lift : nil)
            VStack(alignment: .leading, spacing: 0) { page(l, theme) }.padding(.horizontal, gutter).rise(0)
        }
    }

    @ViewBuilder private func page(_ l: LiftPage, _ theme: Theme) -> some View {
            if let big = l.big {
                HStack(alignment: .center, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        CountUp(text: big) { Text($0).studio(96, 500, tracking: -7.2).fixedSize() }
                        Text("kg").studio(22, 500).fixedSize()
                    }
                    .fixedSize()
                    .foregroundStyle(theme.mode == .black ? theme.accent(.track) : theme.ink)
                    if let c = l.chip {
                        Text(c.text).studio(12, 500).foregroundStyle(c.good ? theme.paper : theme.ink)
                            .padding(.horizontal, 9).frame(height: 25)
                            .background(Capsule().fill(c.good ? theme.ink : .clear))
                            .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                    }
                }
                .foregroundStyle(theme.ink).frame(height: 81).padding(.top, 16).padding(.leading, -3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Estimated max, \(big) kilograms" + (l.chip.map { ", " + $0.text } ?? ""))
                Text("EST. MAX").studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).padding(.top, 12).accessibilityHidden(true)
                if let line = l.line { Text(line).studio(14, 500).foregroundStyle(theme.ink).padding(.top, 6).padding(.leading, 6) }
                if let c = l.chart {
                    PageChartView(chart: c, theme: theme)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Estimated max over time" + (l.line.map { ". " + $0 } ?? ""))
                        .padding(.top, 10).padding(.horizontal, 8).padding(.bottom, 6)
                        .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
                        .padding(.top, 10)
                }
            }
            if !l.prs.isEmpty { section("PRs", l.prs, theme).padding(.top, 20) }
            if !l.recent.isEmpty { section("Recent sessions", l.recent, theme).padding(.top, 20) }
    }

    private func section(_ h: String, _ rows: [LiftPage.Row], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SecHead(text: h, theme: theme).padding(.top, 12).padding(.bottom, 6)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 8) {
                    if let t = r.tag {
                        Text(t.uppercased()).studio(10, 500, tracking: 0.9).padding(.horizontal, 6).lineBox(18)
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

/// chartSvg, Studio look: three dotted rules, the area at 7 %, the line at 1.6 pt, the goal dashed,
/// the last point as a dot; drawn in as the page opens.
private struct PageChartView: View {
    let chart: PageChart
    let theme: Theme

    var body: some View {
        GeometryReader { g in
            let s = g.size.width / PageChart.width
            let c = chart
            FreshTimeline(ms: 200 + Motion.chartDots.delayMs + Motion.chartDots.ms) { k in
                let t = k * (200 + Motion.chartDots.delayMs + Motion.chartDots.ms)
                let draw = k >= 1 ? 1 : Motion.chartDraw.progress(atMs: t - 200)
                let dot = k >= 1 ? 1 : Motion.chartDots.progress(atMs: t - 200)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(c.grid.enumerated()), id: \.offset) { _, gl in
                        Path { p in p.move(to: CGPoint(x: PageChart.padL * s, y: gl.y * s)); p.addLine(to: CGPoint(x: (PageChart.width - PageChart.padR) * s, y: gl.y * s)) }
                            .stroke(theme.line, style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                        Text(gl.text).studio(11, 400).foregroundStyle(theme.ink).fixedSize()
                            .position(x: 2 * s + CGFloat(gl.text.count) * 3.2, y: gl.y * s)
                    }
                    Path { p in
                        p.move(to: CGPoint(x: c.line[0].x * s, y: c.baseline * s))
                        for pt in c.line { p.addLine(to: CGPoint(x: pt.x * s, y: pt.y * s)) }
                        p.addLine(to: CGPoint(x: c.line[c.line.count - 1].x * s, y: c.baseline * s))
                        p.closeSubpath()
                    }
                    .fill(theme.ink.opacity(0.07))
                    Path { p in
                        for (i, pt) in c.line.enumerated() { i == 0 ? p.move(to: CGPoint(x: pt.x * s, y: pt.y * s)) : p.addLine(to: CGPoint(x: pt.x * s, y: pt.y * s)) }
                    }
                    .trim(from: 0, to: draw)
                    .stroke(theme.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    if let gl = c.goal {
                        Path { p in p.move(to: CGPoint(x: PageChart.padL * s, y: gl.y * s)); p.addLine(to: CGPoint(x: (PageChart.width - PageChart.padR) * s, y: gl.y * s)) }
                            .stroke(theme.ink, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        Text(gl.label).studio(11, 400).foregroundStyle(theme.ink).fixedSize()
                            .frame(width: (PageChart.width - PageChart.padR) * s, alignment: .trailing)
                            .position(x: (PageChart.width - PageChart.padR) * s / 2, y: (gl.y - 10) * s)
                    }
                    let last = c.line[c.line.count - 1]
                    Circle().fill(theme.ink).overlay(Circle().stroke(theme.paper, lineWidth: 2))
                        .frame(width: 8, height: 8).scaleEffect(dot).opacity(dot > 0 ? 1 : 0)
                        .position(x: last.x * s, y: last.y * s)
                }
            }
        }
        .aspectRatio(PageChart.width / PageChart.height, contentMode: .fit)
        .dynamicTypeSize(.large)
    }
}

// MARK: - Lifts and Blocks

private struct LiftsPageView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""

    var body: some View {
        let theme = app.theme
        let idx = LiftIndex(records: app.records, content: app.content)
        let rows = query.trimmingCharacters(in: .whitespaces).isEmpty ? Array(idx.rows.prefix(LiftIndex.max)) : idx.search(query)
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Lifts", sub: nil)
            VStack(spacing: 0) {
                TextField("", text: $query, prompt: Text("Search a lift").foregroundStyle(theme.ink.opacity(0.55)))
                    .font(Inter.font(13.5, 500)).foregroundStyle(theme.ink)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .padding(.horizontal, 16).frame(height: 52)
                    .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
                    .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
                if rows.isEmpty {
                    Text(idx.rows.isEmpty ? "Log a lift and it shows up here." : "No lift by that name.").studio(13, 500).foregroundStyle(theme.dim)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
                }
                ForEach(rows, id: \.key) { r in
                    Button { app.pushTrack("lift:\(r.key)|\(r.name)") } label: {
                        HStack {
                            Text(r.name.uppercased()).studio(12, 500)
                            Spacer()
                            Text(r.sub.uppercased()).studio(12, 500)
                        }
                        .foregroundStyle(theme.ink).frame(height: 39).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                }
            }
            .padding(.horizontal, gutter).rise(0)
        }
    }
}

private struct BlocksPageView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let theme = app.theme
        let b = BlockHistory(day: app.day, records: app.records, content: app.content)
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Blocks", sub: nil)
            VStack(alignment: .leading, spacing: 0) {
                if let e = b.empty {
                    Text(e).studio(13, 500).foregroundStyle(theme.ink).padding(.top, 14)
                }
                ForEach(Array(b.rows.enumerated()), id: \.offset) { i, r in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(r.title.uppercased()).studio(12, 500)
                            Spacer()
                            Text(r.right.uppercased()).studio(12, 500)
                        }
                        GeometryReader { g in Rectangle().fill(theme.ink.opacity(0.2)).frame(width: g.size.width * r.bar) }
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
