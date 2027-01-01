import SwiftUI
import AppCore
import Engine
import StoreCore

/* Progress's Weight and Running pages (AppCore's WeightPage and RunningPage; the stack and the
   page top are TrackPages.swift's).

   Weight   this week's average and how fast it moves, each weigh-in as a dot with the seven-day average
            through them, 1M · 3M · 1Y · All (remembered), the weigh-in form, and the weigh-ins newest first. Tap or drag along the chart for a day's date and weight; tap a
            weigh-in for Remove (with Undo).
   Running  easy pace at the same heart rate over eight weeks with the fitted line, and Plan's
            race estimates. */

/// A page section's small capitals.
private func sectionHead(_ text: String, _ theme: Theme) -> some View {
    Text(text.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading)
}

/// The figure a page leads with: 96 pt with its unit beside it.
private func pageFigure(_ figure: String, _ unit: String, spoken: String, _ theme: Theme) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
        // Fixed: the 81 pt line box is shorter than the type, and must not shrink it.
        Text(figure).studio(96, 400, tracking: -6).lineLimit(1).fixedSize()
        Text(unit).studio(24, 400)
    }
    .foregroundStyle(theme.ink).frame(height: 81).padding(.leading, -4)
    .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
}

// MARK: - Weight

struct WeightPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab
    /// The range last chosen, kept on this phone.
    @AppStorage("pm.weightRange") private var rangeRaw = WeightPage.Range.standard.rawValue
    /// The weigh-in the chart is showing (-PMScreen weighttap: one two thirds along).
    @State private var picked: Int? = nil
    /// The weigh-in whose Remove is showing.
    @State private var armed: String? = nil
    @State private var showAll = false

    private var range: WeightPage.Range { WeightPage.Range(rawValue: rangeRaw) ?? .standard }

    var body: some View {
        let theme = app.theme.page(pageTab)
        let range: WeightPage.Range = self.range
        let p = app.model("weightpage:\(range.rawValue)") { [range] inp in WeightPage(day: inp.day, records: inp.records, content: inp.content, range: range) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Weight", sub: nil, gap: 14)
            VStack(alignment: .leading, spacing: 0) { top(p, theme) }.padding(.horizontal, gutter).rise(0)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) { chart(p, theme) }.id("weight-chart")
                RangeSeg(theme: theme, selected: range) { pick($0) }.padding(.top, 22)
            }
            .padding(.horizontal, gutter).padding(.top, 4)
            WeighInForm().padding(.top, 30)
            VStack(alignment: .leading, spacing: 0) {
                if let t = p.bodyTrend {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("BODY TREND").studio(11, 500, tracking: 0.99)
                        Text(t).studio(13, 500).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(theme.ink).padding(.top, 14)
                }
                if !p.rows.isEmpty { list(p, theme) }
            }
            .padding(.horizontal, gutter).padding(.top, 20)
        }
        .onAppear {
            if MotionShots.screen == "weighttap", !p.points.isEmpty { picked = p.points.count * 2 / 3 }
        }
    }

    private func pick(_ r: WeightPage.Range) {
        guard r != range else { return }
        Haptics.play(.tick); picked = nil; showAll = false; armed = nil
        rangeRaw = r.rawValue; app.markFresh()
    }

    @ViewBuilder private func top(_ p: WeightPage, _ theme: Theme) -> some View {
        if let f = p.figure {
            pageFigure(f, p.unit, spoken: f + " " + app.units.wSpoken, theme.on(pageTab))
        }
        Text(p.line).studio(14, 500).foregroundStyle(theme.under(pageTab).ink.opacity(0.9)).fixedSize(horizontal: false, vertical: true).padding(.top, p.figure == nil ? 0 : 12)
    }

    @ViewBuilder private func chart(_ p: WeightPage, _ theme: Theme) -> some View {
        if let e = p.empty {
            Text(e).studio(13, 500).foregroundStyle(theme.ink).frame(maxWidth: .infinity, minHeight: 120)
        } else {
            let sel = picked.flatMap { $0 < p.points.count ? $0 : nil }
            WeightChart(page: p, theme: theme, line: theme.on(pageTab).ink, picked: sel) { i in
                if i != picked { Haptics.play(.tick) }
                picked = i
            }
            HStack {
                ForEach(Array(p.labels.enumerated()), id: \.offset) { i, l in
                    if i > 0 { Spacer(minLength: 4) }
                    Text(l).studio(11, 500).foregroundStyle(theme.ink)
                }
            }
            .padding(.top, 8).accessibilityHidden(true)
        }
    }

    /// The range's weigh-ins, newest first: tap one for Remove.
    private func list(_ p: WeightPage, _ theme: Theme) -> some View {
        let rows = showAll ? p.rows : Array(p.rows.prefix(WeightPage.listFirst))
        return VStack(alignment: .leading, spacing: 0) {
            sectionHead("Weigh-ins", theme).padding(.top, 36).padding(.bottom, 13)
            Rule(theme: theme)
            ForEach(rows, id: \.key) { r in
                weighIn(r, theme)
                Rule(theme: theme)
            }
            if p.rows.count > rows.count {
                Button { withAnimation(Motion.collapse.calm) { showAll = true } } label: {
                    LinkLabel("Show all \u{00B7} \(p.rows.count)").foregroundStyle(theme.ink)
                }
                .buttonStyle(.studio).padding(.top, 20)
            }
        }
    }

    private func weighIn(_ r: WeightPage.Row, _ theme: Theme) -> some View {
        let on = armed == r.key
        return HStack(spacing: 12) {
            Button { Haptics.play(.tick); withAnimation(.easeOut(duration: 0.15)) { armed = on ? nil : r.key } } label: {
                HStack {
                    Text(r.label).studio(15, 500)
                    Spacer(minLength: 8)
                    Text(r.value).studio(15, 500)
                }
                .foregroundStyle(theme.ink).frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(r.label + ", " + r.value)
            .accessibilityHint(on ? "Hides Remove" : "Shows Remove")
            .accessibilityAction(named: "Remove") { remove(r) }
            if on {
                OutlinePill(title: "Remove", theme: theme, tint: theme.bad, pad: 14) { remove(r) }
                    .transition(.opacity)
            }
        }
    }

    /// The day's weight taken off its record, with Undo.
    private func remove(_ r: WeightPage.Row) {
        guard let w = WeightPage.removing(r.key, records: app.records) else { return }
        let before = app.records[r.key]
        Haptics.play(.tap)
        armed = nil; picked = nil
        app.write([w])
        app.showToast("Weigh-in removed", undo: { [app] in app.write([(key: r.key, value: before)]) })
    }
}

/// 1M · 3M · 1Y · All, as the Day · Week switch is drawn.
private struct RangeSeg: View {
    let theme: Theme
    let selected: WeightPage.Range
    let pick: (WeightPage.Range) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ForEach(WeightPage.Range.allCases, id: \.rawValue) { r in
                let on = r == selected
                Button { pick(r) } label: {
                    Text(r.rawValue.uppercased()).studio(10, 500, tracking: 1)
                        .foregroundStyle(on ? theme.paper : theme.ink)
                        .frame(width: 46, height: 24)
                        .background(Capsule().fill(on ? theme.ink : .clear))
                        // A 44 pt tall target round the 24 pt pill.
                        .padding(.vertical, 10).contentShape(Rectangle()).padding(.vertical, -10)
                }
                .buttonStyle(.studio)
                .accessibilityLabel(r.spoken)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(1)
        .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Range")
    }
}

/// The weigh-ins as dots, the seven-day average as the line; a tap or a drag along it shows the
/// nearest day in a pill over a rule. VoiceOver: the chart in a sentence, then swipe up or down
/// to go weigh-in by weigh-in.
private struct WeightChart: View {
    let page: WeightPage
    let theme: Theme
    let line: Color
    let picked: Int?
    let pick: (Int?) -> Void
    private static let plot: CGFloat = 180, tipRoom: CGFloat = 34, inset: CGFloat = 4

    var body: some View {
        GeometryReader { g in
            let W = g.size.width
            ZStack(alignment: .topLeading) {
                grid(W)
                marks(W)
                if let i = picked { tip(i, W) }
            }
            .frame(width: W, height: Self.plot + Self.tipRoom, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in tapped(p.x, W) }
            // Alongside the page's scroll: only a sideways drag reads the chart.
            .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) else { return }
                if let i = page.nearest(fraction(v.location.x, W)), i != picked { pick(i) }
            })
        }
        .frame(height: Self.plot + Self.tipRoom)
        // Placed to the point: the chart keeps the default text size.
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(page.spoken)
        .accessibilityValue(picked.map { page.points[$0].spoken } ?? "")
        .accessibilityHint("Swipe up or down for each weigh-in")
        .accessibilityAdjustableAction { dir in step(dir == .increment ? 1 : -1) }
    }

    private func x(_ f: Double, _ W: CGFloat) -> CGFloat { Self.inset + (W - Self.inset * 2) * CGFloat(f) }
    private func y(_ f: Double) -> CGFloat { Self.tipRoom + Self.plot * CGFloat(f) }
    private func fraction(_ px: CGFloat, _ W: CGFloat) -> Double { Double((px - Self.inset) / max(1, W - Self.inset * 2)) }

    /// A tap on the day already showing puts the pill away.
    private func tapped(_ px: CGFloat, _ W: CGFloat) {
        let i = page.nearest(fraction(px, W))
        pick(i == picked ? nil : i)
    }

    /// VoiceOver's swipe: the next weigh-in, starting from the newest.
    private func step(_ by: Int) {
        guard !page.points.isEmpty else { return }
        let n = page.points.count
        pick(max(0, min(n - 1, (picked ?? n) + by)))
    }

    private func grid(_ W: CGFloat) -> some View {
        ForEach(Array(page.ticks.enumerated()), id: \.offset) { _, t in
            // At the right, or at the left when the line ends where the label would be.
            let end = page.smooth.last.map { y($0.y) }
            Text(t.text).studio(11, 500).foregroundStyle(theme.ink.opacity(0.72)).fixedSize()
                .frame(width: W, alignment: end.map { $0 > y(t.y) - 24 && $0 < y(t.y) + 6 } == true ? .leading : .trailing).offset(y: y(t.y) - 15)
        }
    }

    private func marks(_ W: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Path { p in
                for d in page.dots { p.addEllipse(in: CGRect(x: x(d.x, W) - 2, y: y(d.y) - 2, width: 4, height: 4)) }
            }
            .fill(line.opacity(0.5))
            FreshTimeline(ms: Motion.chartDraw.ms) { k in
                Path { p in
                    for (i, s) in page.smooth.enumerated() {
                        let pt = CGPoint(x: x(s.x, W), y: y(s.y))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .trim(from: 0, to: Motion.chartDraw.curve(k))
                .stroke(line, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            if let s = page.smooth.last { Circle().fill(line).frame(width: 10, height: 10).position(x: x(s.x, W), y: y(s.y)) }
        }
    }

    /// The day showing: a rule down the chart, the weigh-in's dot filled, the pill over it kept on the page.
    private func tip(_ i: Int, _ W: CGFloat) -> some View {
        let d = page.dots[i], px = x(d.x, W)
        return ZStack(alignment: .topLeading) {
            Path { p in p.move(to: CGPoint(x: px, y: Self.tipRoom - 4)); p.addLine(to: CGPoint(x: px, y: Self.tipRoom + Self.plot)) }
                .stroke(theme.ink, lineWidth: 1)
            Circle().fill(theme.ink).frame(width: 9, height: 9).position(x: px, y: y(d.y))
            Text(page.points[i].tip).font(Inter.font(12, 400)).foregroundStyle(theme.paper)
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(Capsule().fill(theme.ink))
                .fixedSize()
                .position(x: min(W - 62, max(62, px)), y: 13)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Running

struct RunningPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.pageTab) private var pageTab

    var body: some View {
        let theme = app.theme.page(pageTab)
        let p = app.model("runningpage") { inp in RunningPage(day: inp.day, records: inp.records) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Running", sub: nil, gap: 14)
            VStack(alignment: .leading, spacing: 0) {
                if let f = p.figure {
                    pageFigure(f, p.unit, spoken: f + " a " + (app.units.mi ? "mile" : "kilometre"), theme.on(pageTab))
                }
                Text(p.line).studio(14, 500).foregroundStyle(theme.under(pageTab).ink.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, p.figure == nil ? 0 : 12)
                if p.mode != .empty { chart(p, theme).padding(.top, 28) }
                races(p, theme)
            }
            .padding(.horizontal, gutter).rise(0)
        }
    }

    private func chart(_ p: RunningPage, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHead(p.mode == .heartRate ? "Easy pace at \(JS.str(p.atHeartRate ?? 0)) bpm \u{00B7} 8 weeks" : "Easy pace \u{00B7} 8 weeks", theme).padding(.bottom, 12)
            RunChart(page: p, theme: theme, line: theme.on(pageTab).ink)
            HStack {
                ForEach(Array(p.labels.enumerated()), id: \.offset) { i, l in
                    if i > 0 { Spacer(minLength: 4) }
                    Text(l).studio(11, 500).foregroundStyle(theme.ink)
                }
            }
            .padding(.top, 8).accessibilityHidden(true)
        }
    }

    @ViewBuilder private func races(_ p: RunningPage, _ theme: Theme) -> some View {
        sectionHead("Race estimates", theme).padding(.top, 36).padding(.bottom, 13)
        Rule(theme: theme)
        ForEach(p.races, id: \.name) { r in
            HStack(alignment: .firstTextBaseline) {
                Text(r.name).studio(15, 500)
                Spacer(minLength: 8)
                if let t = r.time { Text(t).studio(20, 400) }
                else { Text(r.needs ?? "").studio(12.5, 500).opacity(0.7).multilineTextAlignment(.trailing) }
            }
            .foregroundStyle(theme.ink).frame(minHeight: 52)
            .accessibilityElement(children: .combine)
            Rule(theme: theme)
        }
        if let n = p.racesNote {
            Text(n).studio(12.5, 500).foregroundStyle(theme.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
    }
}

/// A dot a run and the fitted line through them; slower is higher.
private struct RunChart: View {
    let page: RunningPage
    let theme: Theme
    let line: Color
    private static let plot: CGFloat = 150, inset: CGFloat = 4

    var body: some View {
        GeometryReader { g in
            let W = g.size.width
            ZStack(alignment: .topLeading) {
                ForEach(Array(page.ticks.enumerated()), id: \.offset) { _, t in
                    let level = Self.plot * CGFloat(t.y), end = page.fit.last.map { Self.plot * CGFloat($0.y) }
                    Text(t.text).studio(11, 500).foregroundStyle(theme.ink.opacity(0.72)).fixedSize()
                        .frame(width: W, alignment: end.map { $0 > level - 24 && $0 < level + 6 } == true ? .leading : .trailing).offset(y: level - 15)
                }
                Path { p in
                    for d in page.dots { p.addEllipse(in: CGRect(x: x(d.x, W) - 2.5, y: Self.plot * CGFloat(d.y) - 2.5, width: 5, height: 5)) }
                }
                .fill(line.opacity(0.5))
                if page.fit.count == 2 {
                    Path { p in
                        p.move(to: CGPoint(x: x(page.fit[0].x, W), y: Self.plot * CGFloat(page.fit[0].y)))
                        p.addLine(to: CGPoint(x: x(page.fit[1].x, W), y: Self.plot * CGFloat(page.fit[1].y)))
                    }
                    .stroke(line, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    Circle().fill(line).frame(width: 10, height: 10).position(x: x(page.fit[1].x, W), y: Self.plot * CGFloat(page.fit[1].y))
                }
            }
            .frame(width: W, height: Self.plot, alignment: .topLeading)
        }
        .frame(height: Self.plot)
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(page.spoken)
    }

    private func x(_ f: Double, _ W: CGFloat) -> CGFloat { Self.inset + (W - Self.inset * 2) * CGFloat(f) }
}
