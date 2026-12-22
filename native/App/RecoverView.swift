import SwiftUI
import AppCore

/* Recover: the old app's Recover panel in its Studio look. Charge and Sleep as chips; each shows
   a figure on the band (Charge with its gauge against your normal), the line under it with the
   band's pill, one button and the rows; Week shows the week as bars. Under Charge: what would
   help, today's session and the body. The training streak is on Train's Week; Streak and Mind
   were cut (CUTS.md). The numbers come from AppCore's RecoverScreen. */
struct RecoverView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    /// -PMScreen recoversleep: Sleep's chip; recovermore: Charge scrolled to what would help.
    private static let shot = UserDefaults.standard.string(forKey: "PMScreen")
    @State private var chip = RecoverView.shot == "recoversleep" ? 1 : 0
    @State private var week = false

    var body: some View {
        let theme = app.theme
        let s = app.recoverModel(peek: peek)
        let c = RecoverScreen.Chip.allCases[chip]
        GeometryReader { geo in
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(theme: theme, tab: .recover, dateLine: "")
                    PillarTop(theme: theme, tab: .recover, chips: ["Charge", "Sleep"], chip: $chip, week: $week).rise(0)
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
                                    .accessibilityElement(children: .combine)
                                }
                                if let t = r.tip { Text(t).studio(14, 400).foregroundStyle(theme.ink).padding(.top, 10).fixedSize(horizontal: false, vertical: true) }
                            }
                            .padding(.horizontal, gutter).padding(.top, 18).rise(2)
                        }
                    } else {
                        hero(s, c, theme).rise(1)
                        VStack(spacing: 0) {
                            ForEach(s.rows(c, health: HealthReader.shared.connected), id: \.key) { r in
                                // Tomorrow's Charge and sleep timing (and Sleep, from Charge) lead to Sleep's chip;
                                // the other rows only say something.
                                PillarRow(theme: theme, title: r.title, sub: r.sub, value: r.value, action: rowAction(r.key, c))
                            }
                        }
                        .padding(.horizontal, gutter).padding(.top, 44).rise(2)
                        if c == .charge { more(s, theme).rise(3) }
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
            .overlay(alignment: .top) { StatusBarStrip(color: theme.band(.recover), height: topInset) }
            .scrollIndicators(.hidden).contourScroll()
            // Pull down to read Apple Health now; the models follow the records it writes.
            .refreshable { await NativeBridge.pullRefresh(app) }
            .task {
                guard Self.shot == "recovermore" else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo("rec-help", anchor: .top)
            }
            }
        }
        .background(theme.paper)
        .task(id: "\(app.day.today)|\(app.recordsVersion)|\(app.modelsTick)|\(peek)") {
            // What the panel keeps as it is drawn: the charge you woke with, a learned sleep need.
            // Only from a model of the records as they are, and as the app's own change.
            guard !peek, let s = app.currentModel("recover", as: RecoverScreen.self) else { return }
            let w = s.writes.filter { app.records[$0.key] != $0.value }
            if !w.isEmpty { app.write(w.map { (key: $0.key, value: Optional($0.value)) }, quiet: true) }
        }
    }

    private func hero(_ s: RecoverScreen, _ c: RecoverScreen.Chip, _ theme: Theme) -> some View {
        let h = s.hero(c, health: HealthReader.shared.connected)
        return VStack(alignment: .leading, spacing: 0) {
            // VoiceOver: "Charge, 72, Good" as one, the final figure (not the count-up's).
            Text(h.title.uppercased()).studio(11, 500, tracking: 0.99).lineBox(10.45).foregroundStyle(theme.ink).heroIntro(0)
                .accessibilityLabel([h.title, h.figure, h.band?.label].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                .accessibilityAddTraits(.isHeader)
            CountUp(text: h.figure) { Text($0).studio(80, 300, tracking: -6).fixedSize().frame(height: 72) }
                .foregroundStyle(theme.mode == .black ? theme.accent(.recover) : theme.ink)
                .padding(.leading, -4).padding(.top, 3.95).heroIntro(1)
                .accessibilityHidden(true)
            if c == .charge, let g = s.gauge {
                // The ticks fill with the count-up.
                FreshTimeline(ms: Motion.gaugeMs) { k in gauge(g, on: Motion.gaugeTicks(g.on, atMs: k * Motion.gaugeMs), theme) }.padding(.top, 22)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Charge gauge, \(Int(g.value.rounded())) of 100" + (g.normal.map { ", " + $0 } ?? ""))
                InsightLine(text: s.insight(c, health: HealthReader.shared.connected), mark: h.band, theme: theme).frame(minHeight: 23.2).padding(.top, 24).heroIntro(2)
            } else {
                InsightLine(text: s.insight(c, health: HealthReader.shared.connected), mark: h.band, theme: theme).frame(minHeight: 23.2).padding(.top, 24).heroIntro(2)
            }
            PillButton(title: h.button, theme: theme) {
                switch h.button {
                case "See why": app.sheet = .why
                case "Edit night": app.sheet = .checkin(editNight: true)
                case "Check in", "Done today": app.sheet = .checkin(editNight: false)
                case "Connect":
                    // The Health permission sheet, then a first read.
                    Task { await HealthReader.shared.connect(); await HealthReader.shared.sync(app) }
                default: break
                }
            }
            .padding(.top, 16).heroIntro(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            CutMark(symbol: c == .charge ? .recover : .sleep, size: 66, align: .trailing)
                .foregroundStyle(theme.mode == .black ? theme.accent(.recover) : theme.ink).heroIntro(1).offset(y: 12)
        }
        .padding(.horizontal, gutter).padding(.top, 26)
    }

    // MARK: what would help, today's session, the body (RecoverMore.swift)

    @ViewBuilder private func more(_ s: RecoverScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let h = s.help {
                // The session card below has its own Open Train: one is enough.
                let dup = h.link == .train && s.session != nil
                card(label: "What would help", title: h.title, lines: [h.text], button: dup ? nil : h.button, theme) { if let l = h.link { go(l) } }
                    .padding(.bottom, 34)
            }
            if let t = s.session {
                card(label: "Today\u{2019}s session", title: t.title, lines: t.lines, button: "Open Train", theme) { go(.train) }
                    .padding(.bottom, 34)
            }
            Text("BODY").studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).opacity(0.55).padding(.bottom, 8)
            ForEach(s.body, id: \.key) { b in bodyRow(b, theme) }
            Rule(theme: theme)
        }
        .padding(.horizontal, gutter).padding(.top, 40)
        .id("rec-help")
    }

    /// A rule, a small label, the title in thin type, its lines and one black pill.
    private func card(label: String, title: String, lines: [String], button: String?, _ theme: Theme, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(label.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).opacity(0.55).padding(.top, 14)
            Text(title).studio(28, 300, tracking: -1.1).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                Text(l).studio(15, 500).lineSpacing(2).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            if let b = button {
                PillButton(title: b, theme: theme, size: .compact, action: action).padding(.top, 16)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// An injury (how bad now, out of 10), Log an injury, or a mobility routine: a tap does it.
    private func bodyRow(_ b: RecoverScreen.BodyRow, _ theme: Theme) -> some View {
        Button { go(b.link) } label: {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(b.title.uppercased()).studio(11, 500, tracking: 0.99)
                        if !b.sub.isEmpty { Text(b.sub).studio(12, 500).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    Spacer(minLength: 0)
                    if !b.value.isEmpty { Text(b.value).studio(15, 500).opacity(0.75) }
                    RowChevron(theme: theme)
                }
                .foregroundStyle(theme.ink).lineBox(58)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(b.title)\(b.sub.isEmpty ? "" : ", " + b.sub)\(b.value.isEmpty ? "" : ", " + b.value)")
    }

    private func go(_ l: RecoverScreen.Link) {
        switch l {
        case .sleep: chip = 1; week = false; app.markFresh()
        case .water: app.sheet = .water
        case .train: app.switchTab(.train)
        case .mobility: app.trainType = "mobility"; app.switchTab(.train)
        case .injuryCheck: app.trainSheet = .injuryCheck
        case .injuryLog: app.trainSheet = .injuryLog
        }
    }

    /// Fifty ticks, every fifth tall, ink up to the charge; 0, your normal and 100 under them.
    private func gauge(_ g: RecoverScreen.Gauge, on: Int, _ theme: Theme) -> some View {
        // 340 pt at the reference width; narrower phones (375) get the room there is.
        GeometryReader { geo in gaugeBody(g, on: on, width: min(340, geo.size.width), theme) }
            .frame(height: 39.4)
    }
    private func gaugeBody(_ g: RecoverScreen.Gauge, on: Int, width: CGFloat, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<50, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    Rectangle().fill(theme.ink).frame(width: 4.8, height: (i + 1) % 5 == 0 ? 22 : 13).opacity(i < on ? 1 : 0.22)
                }
            }
            .frame(width: width, height: 22)
            ZStack(alignment: .topLeading) {
                Text("0").offset(x: 0)
                if let n = g.normal {
                    Text(n.uppercased()).fixedSize().frame(width: 200).offset(x: width * g.normalAt / 100 - 100)
                }
                Text("100").frame(width: width, alignment: .trailing)
            }
            .font(Inter.font(9.5, 500)).frame(width: width, height: 11.4, alignment: .topLeading).foregroundStyle(theme.ink)
        }
    }
}

extension RecoverView {
    func rowAction(_ key: String, _ c: RecoverScreen.Chip) -> (() -> Void)? {
        let toSleep: Bool = key == "tomorrow" || (key == "sleep" && c == .charge)
        guard toSleep else { return nil }
        return { chip = 1; app.markFresh() }
    }
}
