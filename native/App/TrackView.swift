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
    /// The hero's place on screen, for the tab swipe to keep off (AppModel.ownSwipe).
    @State private var heroFrame: CGRect = .zero
    let topInset: CGFloat
    @State private var pick: TrackScreen.Metric = .charge

    var body: some View {
        let theme = app.theme
        let s = app.trackModel(peek: peek)
        let chip = ["trends", "history", "muscles"].firstIndex(of: app.trackView) ?? 0
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(theme: theme, tab: .track, dateLine: "")
                    chips(chip, theme).rise(0)
                    if chip == 0 {
                        if s.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("TRENDS").studio(11, 500, tracking: 1.32)
                                Text(EmptyText.trends.title).studio(40, 300, tracking: -1.2)
                                Text(EmptyText.trends.line).studio(14, 500).opacity(0.88)
                            }
                            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 60)
                        } else {
                            hero(s, theme).rise(1)
                            groups(s, theme).rise(2)
                        }
                    } else if chip == 1 {
                        TrackHistoryView(h: app.trackHistoryModel(peek: peek)).rise(1)
                    } else {
                        MusclesView(m: app.musclesModel(peek: peek)).rise(1)
                    }
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
                .background(alignment: .top) {
                    BandBackground(color: theme.band(.track), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
                }
            }
            .scrollIndicators(.hidden).contourScroll()
        }
        .background(theme.paper)
        .onAppear { if !MotionShots.still && !peek { app.checkGoals() } }
        // A swiped-in page was the peek until it landed: the same view, now the open tab.
        .onChange(of: peek) { if !MotionShots.still && !peek { app.checkGoals() } }
    }

    private func chips(_ chip: Int, _ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(Array(["Trends", "History", "Muscles"].enumerated()), id: \.offset) { i, c in
                let on = i == chip
                let col = on && theme.mode == .black ? theme.accent(.track) : theme.ink
                Button { app.trackView = ["trends", "history", "muscles"][i]; app.markFresh() } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(c).studio(12, 500, tracking: 0.24).lineBox(14.4).foregroundStyle(col).opacity(on ? 1 : 0.8)
                        Rectangle().fill(on ? col : .clear).frame(height: 2).padding(.top, 4)
                    }
                    .fixedSize()
                    .padding(.vertical, 12).contentShape(Rectangle()).padding(.vertical, -12)
                }
                .buttonStyle(.studio)
                .accessibilityLabel(c)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(.leading, gutter).padding(.top, 14)
    }

    private func hero(_ s: TrackScreen, _ theme: Theme) -> some View {
        let h = s.hero(pick)
        let shown = s.shown(pick)
        return VStack(alignment: .leading, spacing: 0) {
            // VoiceOver: "Charge, 72" as one; swipe up or down for the next measure (the drag's job).
            Text(h.kicker.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).heroIntro(0)
                .accessibilityLabel(voice(h.kicker, [h.figure, h.unit].compactMap { $0 }.joined(separator: " ")))
                .accessibilityAddTraits(.isHeader)
                .accessibilityAdjustableAction { dir in
                    let all = s.withData
                    guard let i = all.firstIndex(of: shown) else { return }
                    let j = dir == .increment ? min(all.count - 1, i + 1) : max(0, i - 1)
                    pick = all[j]; app.markFresh()
                }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                CountUp(text: h.figure, ms: Motion.trackCountUpMs) { Text($0).studio(h.large ? 97 : 106, 200, tracking: h.large ? -6.5 : -6).fixedSize() }
                if let u = h.unit { Text(u).studio(24, 400) }
            }
            .frame(height: 80)
            .foregroundStyle(theme.mode == .black ? theme.accent(.track) : theme.ink)
            .padding(.leading, -5).padding(.top, 10).heroIntro(1)
            .accessibilityHidden(true)
            Text(h.caption).studio(14, 500).foregroundStyle(theme.ink.opacity(0.88)).fixedSize(horizontal: false, vertical: true).padding(.top, 12).heroIntro(2)
            if h.dots > 1 {
                HStack(spacing: 7) {
                    ForEach(0..<h.dots, id: \.self) { i in
                        Circle().fill(theme.ink).frame(width: 6.5, height: 6.5).opacity(i == h.dot ? 1 : 0.3)
                    }
                }
                .frame(maxWidth: .infinity).padding(.top, 15)
                .accessibilityHidden(true)
            }
            Text(h.label.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink.opacity(0.7)).padding(.top, 27).heroIntro(3)
            bars(h.bars, theme).padding(.top, 15.5)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.chartSummary(h.label, Array(h.bars.suffix(28))))
        }
        .padding(.horizontal, gutter).padding(.top, 54)
        .contentShape(Rectangle())
        // Only the open Track's hero keeps the tab swipe off (not a peek, nor a page sliding out).
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { heroFrame = $0; if !peek { app.ownSwipe = $0 } }
        .onChange(of: peek) { app.ownSwipe = peek ? nil : heroFrame }
        .onDisappear { if !peek { app.ownSwipe = nil } }
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            let all = s.withData
            guard let i = all.firstIndex(of: shown), abs(g.translation.width) > abs(g.translation.height) else { return }
            let j = g.translation.width < 0 ? min(all.count - 1, i + 1) : max(0, i - 1)
            pick = all[j]; app.markFresh()
        })
    }

    /// A chart as VoiceOver says it: "Last 28 days, 28 readings, low 41, high 88, latest 72."
    static func chartSummary(_ label: String, _ v: [Double]) -> String {
        guard let lo = v.min(), let hi = v.max(), let last = v.last else { return label + ", no readings yet" }
        func n(_ x: Double) -> String { JS.str((x * 10).rounded() / 10) }
        return "\(label), \(v.count) readings, low \(n(lo)), high \(n(hi)), latest \(n(last))"
    }

    /// The last 28 readings: from 0 (or the lowest, if below), the last in the band's colour.
    private func bars(_ raw: [Double], _ theme: Theme) -> some View {
        let v = Array(raw.suffix(28))
        let lo = min(0, v.min() ?? 0), hi = max(lo + 1, v.max() ?? 1), H: CGFloat = 115
        return HStack(alignment: .bottom, spacing: 2.6) {
            ForEach(v.indices, id: \.self) { i in
                Rectangle().fill(i == v.count - 1 ? Tab.track.band : theme.ink)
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
                HStack(spacing: 18) {
                    Text(g.0).studio(11, 500, tracking: 1.32).opacity(0.7)
                    Text(g.1.uppercased()).studio(11, 500, tracking: 1.32)
                }
                .foregroundStyle(theme.ink).padding(.top, 38).padding(.bottom, 13)
                ForEach(g.2, id: \.title) { r in
                    row(r, selected: r.key == shown, theme) {
                        // A Trends row picks the figure above and opens its page (#s2detail).
                        if let m = TrackScreen.Metric(rawValue: r.key) { withAnimation(.easeOut(duration: 0.2)) { pick = m }; app.pushTrack("metric:" + m.rawValue) }
                    }
                }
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
                        Text(d.text).studio(12, 500)
                            .foregroundStyle(d.good ? theme.paper : theme.ink)
                            .frame(width: 50, height: 25)
                            .background(Capsule().fill(d.good ? theme.ink : .clear))
                            .overlay(Capsule().strokeBorder(d.good ? .clear : theme.ink.opacity(0.4), lineWidth: 1))
                    }
                }
                .frame(height: big ? 77 : 69)
            }
            .overlay(alignment: .leading) { if selected { Rectangle().fill(theme.ink).frame(width: 4).padding(.vertical, 0).offset(x: -8) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.rowSpoken(r))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
    }

    static func rowSpoken(_ r: TrackScreen.Row) -> String {
        var s: String = r.title + ", " + r.value
        if let u = r.unit { s += " " + u }
        if let d = r.delta { s += ", " + d.text }
        return s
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
            Text("LAST 12 WEEKS").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 32)
            HStack(alignment: .bottom, spacing: 4.5) {
                ForEach(Array(h.bars.enumerated()), id: \.offset) { _, b in
                    Rectangle().fill(b.current ? theme.ink : theme.line)
                        .frame(height: b.empty ? 2 : 90 * b.height / 100)
                }
            }
            .frame(height: 90, alignment: .bottom).padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sessions each week, last 12 weeks")
            HStack(alignment: .top, spacing: 0) {
                stat("\(h.workouts)", "Sessions", theme).frame(width: 107, alignment: .leading)
                stat(h.totalTime, "Total time", theme).frame(width: 107, alignment: .leading)
                stat("\(h.prs.count)", "PRs set" + (h.prs.isEmpty ? "" : " \u{203A}"), theme)
                    .contentShape(Rectangle())
                    .onTapGesture { if !h.prs.isEmpty { app.pushTrack("prs") } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(h.prs.count) PRs set")
                    .accessibilityAddTraits(h.prs.isEmpty ? [] : [.isButton])
            }
            .padding(.top, 34)
            if !h.recent.isEmpty {
                HStack {
                    Text("RECENT SESSIONS").studio(11, 500, tracking: 1.1)
                    Spacer()
                    Button { app.pushTrack("all") } label: {
                        Text("SEE ALL \u{203A}").studio(12.5, 500, tracking: 1.25)
                            .padding(.vertical, 14).contentShape(Rectangle()).padding(.vertical, -14)
                    }
                        .buttonStyle(.studio).accessibilityLabel("See all sessions")
                }
                .foregroundStyle(theme.ink).padding(.top, 34)
                VStack(spacing: 0) {
                    ForEach(Array(h.recent.enumerated()), id: \.offset) { _, w in
                        Button { app.pushTrack("workout:\(w.date):\(w.timestamp)") } label: { row(w.name, w.sub, theme) }.buttonStyle(.studio)
                    }
                }
                .padding(.top, 8)
            }
            if h.hasAny {
                VStack(spacing: 0) {
                    Button { app.pushTrack("lifts") } label: { row("Lifts", nil, theme) }.buttonStyle(.studio)
                    Button { app.pushTrack("blocks") } label: { row("Blocks", nil, theme) }.buttonStyle(.studio)
                }
            }
        }
        .padding(.horizontal, gutter)
    }
    private func stat(_ v: String, _ label: String, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(v).studio(27, 400, tracking: -0.5)
            Text(label.uppercased()).studio(10, 500, tracking: 1.0)
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(v + " " + label.replacingOccurrences(of: " \u{203A}", with: "").lowercased())
    }
    private func row(_ t: String, _ sub: String?, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).studio(15, 500)
                    if let sub { Text(sub).studio(12.5, 500) }
                }
                Spacer()
                ChevronRight().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14)
            }
            .foregroundStyle(theme.ink).lineBox(sub == nil ? 49 : 60)
            Rule(theme: theme)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t + (sub.map { ", " + $0 } ?? ""))
    }
}

/// Track › Muscles: each muscle's sets in the last 7 days against its productive range.
struct MusclesView: View {
    @Environment(AppModel.self) private var app
    let m: MusclesScreen
    @State private var showIdle = false
    var body: some View {
        let theme = app.theme
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme).padding(.top, 18)
            ForEach(m.rows, id: \.area) { r in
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
                                Capsule().fill(theme.ink.opacity(0.18)).frame(width: g.size.width * (b.upperBound - b.lowerBound), height: 7)
                                    .offset(x: g.size.width * b.lowerBound)
                                Capsule().fill(theme.ink).frame(width: 3, height: 14).offset(x: g.size.width * r.mark)
                            }
                            .frame(height: 14)
                        }
                        .frame(height: 14).padding(.top, 8)
                    }
                }
                .padding(.top, 13).padding(.bottom, 12)
                Rule(theme: theme)
            }
            if !m.idle.isEmpty {
                Button { withAnimation(Motion.collapse.animation) { showIdle.toggle() } } label: {
                    Text("NOT TRAINED \u{00B7} \(m.idle.count)").studio(11, 500, tracking: 1.1).underline().foregroundStyle(theme.ink)
                }
                .buttonStyle(.studio).padding(.leading, 18).padding(.top, 24)
                if showIdle { Text(m.idle.joined(separator: ", ")).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 8) }
            }
            if m.rows.isEmpty {
                Text(EmptyText.muscles).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 16)
            }
        }
        .padding(.horizontal, gutter)
    }
}

struct ChevronRight: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.375, y: r.minY + r.height * 0.2))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.67, y: r.midY))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.375, y: r.maxY - r.height * 0.2))
        return p
    }
}
