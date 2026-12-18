import SwiftUI
import AppCore

/* Recover: the old app's Recover panel in its Studio look. Charge, Sleep, Streak and Mind as
   chips; each shows a figure on the band (Charge with its gauge against your normal), the line
   under it with the band's pill, one button and the rows; Week shows the week as bars. The
   numbers come from AppCore's RecoverScreen (Engine readiness and Charge underneath). */
struct RecoverView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    @State private var chip = 0
    @State private var week = false

    var body: some View {
        let theme = app.theme
        let s = app.recoverModel(peek: peek)
        let c = RecoverScreen.Chip.allCases[chip]
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(theme: theme, tab: .recover, dateLine: "")
                    PillarTop(theme: theme, tab: .recover, chips: ["Charge", "Sleep", "Streak", "Mind"], chip: $chip, week: $week).rise(0)
                    if week, let b = s.week(c) {
                        WeekBars(theme: theme, title: b.title, note: b.note, values: b.values, labels: b.labels, line: b.line, text: b.text, today: b.today)
                            .padding(.horizontal, gutter).padding(.top, 26).rise(1)
                        if let r = s.recap(c) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(r.rows, id: \.key) { row in
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                                        Text(row.key).studio(14, 400).foregroundStyle(theme.dim)
                                        Spacer()
                                        Text(row.value).studio(14, 500).foregroundStyle(theme.ink).multilineTextAlignment(.trailing)
                                    }
                                    .padding(.vertical, 10)
                                    .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
                                }
                                if let t = r.tip { Text(t).studio(14, 400).foregroundStyle(theme.ink).padding(.top, 10).fixedSize(horizontal: false, vertical: true) }
                            }
                            .padding(.horizontal, gutter).padding(.top, 18).rise(2)
                        }
                    } else {
                        hero(s, c, theme).rise(1)
                        VStack(spacing: 0) {
                            ForEach(s.rows(c), id: \.key) { r in PillarRow(theme: theme, title: r.title, sub: r.sub, value: r.value) }
                        }
                        .padding(.horizontal, gutter).padding(.top, 44).rise(2)
                    }
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
                .background(alignment: .top) {
                    BandBackground(color: theme.band(.recover), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
                }
            }
            .scrollIndicators(.hidden).contourScroll()
        }
        .background(theme.paper)
        .task(id: "\(app.day.today)|\(app.recordsVersion)|\(app.modelsTick)|\(peek)") {
            // What the panel keeps as it is drawn: the charge you woke with, a learned sleep need.
            // Only from a model of the records as they are, and as the app's own change.
            guard !peek, let s = app.currentModel("recover", as: RecoverScreen.self) else { return }
            let w = s.writes.filter { app.records[$0.key] != $0.value }
            if !w.isEmpty { app.write(w.map { (key: $0.key, value: Optional($0.value)) }, quiet: true) }
        }
        .task(id: "\(app.day.today)|\(peek)") { if !peek { MindTimerView.resume(app) } }
    }

    private func hero(_ s: RecoverScreen, _ c: RecoverScreen.Chip, _ theme: Theme) -> some View {
        let h = s.hero(c)
        return VStack(alignment: .leading, spacing: 0) {
            Text(h.title.uppercased()).studio(11, 500, tracking: 0.99).frame(height: 10.45).foregroundStyle(theme.ink).heroIntro(0)
            CountUp(text: h.figure) { Text($0).studio(80, 300, tracking: -6).fixedSize().frame(height: 72) }
                .foregroundStyle(theme.mode == .black ? theme.accent(.recover) : theme.ink)
                .padding(.leading, -4).padding(.top, 3.95).heroIntro(1)
            if c == .charge, let g = s.gauge {
                // The ticks fill with the count-up.
                FreshTimeline(ms: Motion.gaugeMs) { k in gauge(g, on: Motion.gaugeTicks(g.on, atMs: k * Motion.gaugeMs), theme) }.padding(.top, 22)
                InsightLine(text: s.insight(c), mark: h.band, theme: theme).frame(minHeight: 23.2).padding(.top, 24).heroIntro(2)
            } else {
                InsightLine(text: s.insight(c), mark: h.band, theme: theme).frame(minHeight: 23.2).padding(.top, 24).heroIntro(2)
            }
            PillButton(title: h.button, theme: theme, padding: 18) {
                switch h.button {
                case "See why": app.sheet = .why
                case "Edit night": app.sheet = .checkin(editNight: true)
                case "Check in", "Done today": app.sheet = .checkin(editNight: false)
                case "Start": app.sheet = .mind
                default: break
                }
            }
            .padding(.top, 16).heroIntro(3)
        }
        .padding(.horizontal, gutter).padding(.top, 26)
    }

    /// Fifty ticks, every fifth tall, ink up to the charge; 0, your normal and 100 under them.
    private func gauge(_ g: RecoverScreen.Gauge, on: Int, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<50, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    Rectangle().fill(theme.ink).frame(width: 4.8, height: (i + 1) % 5 == 0 ? 22 : 13).opacity(i < on ? 1 : 0.22)
                }
            }
            .frame(width: 340, height: 22)
            ZStack(alignment: .topLeading) {
                Text("0").offset(x: 0)
                if let n = g.normal {
                    Text(n.uppercased()).fixedSize().frame(width: 200).offset(x: 340 * g.normalAt / 100 - 100)
                }
                Text("100").frame(width: 340, alignment: .trailing)
            }
            .font(Inter.font(9.5, 500)).frame(width: 340, height: 11.4, alignment: .topLeading).foregroundStyle(theme.ink)
        }
    }
}
