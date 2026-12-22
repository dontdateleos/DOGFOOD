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
    /// -PMScreen recoversleep, sleepweek, flightplan, flightsheet: Sleep's chip; recovermore: Charge scrolled to what would help.
    private static let shot = UserDefaults.standard.string(forKey: "PMScreen")
    @State private var chip = ["recoversleep", "sleepweek", "flightplan", "flightsheet"].contains(RecoverView.shot ?? "") ? 1 : 0
    /// Tonight's own reminder (kept outside the records): counted up when it changes, to draw again.
    @State private var bedTick = 0
    private var bedSet: String? { bedTick >= 0 ? Reminders.tonightSet(app.day.today) : nil }
    @State private var week = RecoverView.shot == "recoverweek" || RecoverView.shot == "sleepweek"

    var body: some View {
        let theme = app.theme, on = theme.on(.recover)
        let s = app.recoverModel(peek: peek)
        let c = RecoverScreen.Chip.allCases[chip]
        GeometryReader { geo in
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        TabHeader(theme: on, tab: .recover) {
                            UnderlineTabs(theme: on, labels: ["Charge", "Sleep"], selected: chip) { i in chip = i; app.markFresh() }
                        }
                        hero(s, c, on).rise(1)
                    }
                    .tabTop(theme, .recover, inset: topInset)
                    // Split out: one long body is slow for the compiler to check.
                    if week, let b = s.week(c) { weekPart(s, c, b, theme) } else { todayPart(s, c, theme) }
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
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
        .onChange(of: app.recoverOpens) { chip = 0; week = false; app.markFresh() }
        .task(id: "\(app.day.today)|\(app.recordsVersion)|\(app.modelsTick)|\(peek)") {
            // What the panel keeps as it is drawn: the charge you woke with, a learned sleep need.
            // Only from a model of the records as they are, and as the app's own change.
            guard !peek, let s = app.currentModel("recover", as: RecoverScreen.self) else { return }
            let w = s.writes.filter { app.records[$0.key] != $0.value }
            if !w.isEmpty { app.write(w.map { (key: $0.key, value: Optional($0.value)) }, quiet: true) }
            // A flight plan that has run out (the day after you land) is taken away.
            let gone = s.removes.filter { app.records[$0] != nil }
            if !gone.isEmpty { app.write(gone.map { (key: $0, value: nil) }, quiet: true) }
        }
    }

    /// Charge or Sleep on the band; Week: its average, the same way.
    private func hero(_ s: RecoverScreen, _ c: RecoverScreen.Chip, _ theme: Theme) -> some View {
        let health = HealthReader.shared.connected
        let h = s.hero(c, health: health), avg = week ? s.weekHero(c) : nil
        let day = splitFigure(h.figure)
        let shown: (String, String?) = (avg?.figure ?? day.figure, avg != nil ? avg?.beside : day.beside)
        let isWords = !shown.0.contains { $0.isNumber }
        return BandHero(theme: theme, label: avg?.label ?? h.title, figure: shown.0, beside: shown.1, words: isWords,
                        mark: week ? nil : h.band, week: $week, line: avg?.line ?? s.insight(c, health: health),
                        // VoiceOver: "Charge, 72 / 100, Good" as one, the final figure (not the count-up's).
                        spoken: avg == nil ? voice(h.title, h.figure, h.band?.label) : nil) {
            PillButton(title: h.button, theme: theme) {
                switch h.button {
                case "See why": app.sheet = .why
                case "Edit night": app.sheet = .checkin(editNight: true)
                // A flight plan running: tonight's bedtime from the plan, through the usual reminder.
                case "Remind me":
                    if let bed = s.flight?.tonightBed {
                        Task { app.showToast(await Reminders.shared.remindTonight(bed: bed, day: app.day)); bedTick += 1 }
                    }
                case "Change flight": app.sheet = .flight
                case "Check in", "Done today": app.sheet = .checkin(editNight: false)
                case "Connect":
                    // The Health permission sheet, then a first read.
                    Task { await HealthReader.shared.connectAndRead(app) }
                default: break
                }
            }
        }
    }

    // MARK: under the band

    /// Week: the bars, then the recap's rows and its one tip.
    @ViewBuilder private func weekPart(_ s: RecoverScreen, _ c: RecoverScreen.Chip, _ b: RecoverScreen.Bars, _ theme: Theme) -> some View {
        // Charge: your normal as a soft band (in place of the one line). Sleep: short nights as outlines.
        let range: (lo: Double, hi: Double)? = weekBand(b)
        WeekBars(theme: theme, tab: .recover, title: b.title, note: b.note, values: b.values, labels: b.labels, line: range == nil ? b.line : nil, text: b.text, today: b.today,
                 // Tap a night to fix it.
                 open: c == .sleep ? { i in let d = app.day.weekDates; if i < d.count { app.sheet = .night(d[i]) } } : nil, openHint: "Changes this night",
                 band: range, hollow: b.hollow, spoken: b.spoken.isEmpty ? nil : b.spoken)
            .padding(.horizontal, gutter).padding(.top, BandMetrics.gap).rise(1)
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
    }

    /// Today: Charge's gauge or last night's bar, the rows, and under Charge what would help.
    @ViewBuilder private func todayPart(_ s: RecoverScreen, _ c: RecoverScreen.Chip, _ theme: Theme) -> some View {
        let dial = c == .charge ? s.gauge : nil
        if let g = dial {
            // The ticks fill with the count-up.
            FreshTimeline(ms: Motion.gaugeMs) { k in gauge(g, on: Motion.gaugeTicks(g.on, atMs: k * Motion.gaugeMs), theme) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Charge gauge, \(Int(g.value.rounded())) of 100" + (g.normal.map { ", " + $0 } ?? ""))
                .padding(.horizontal, gutter).padding(.top, BandMetrics.gap).rise(2)
        }
        // Sleep: last night as one bar, asleep to woke.
        let bar = c == .sleep ? s.nightBar : nil
        if let n = bar {
            NightBarView(theme: theme, night: n) { app.sheet = .checkin(editNight: true) }
                .padding(.horizontal, gutter).padding(.top, BandMetrics.gap).rise(2)
        }
        // A flight plan running: its nights, tonight's first.
        let flying = c == .sleep ? s.flight : nil
        if let f = flying {
            FlightNightsView(theme: theme, plan: f)
                .padding(.horizontal, gutter).padding(.top, bar != nil ? 26 : BandMetrics.gap).rise(2)
        }
        VStack(spacing: 0) {
            ForEach(s.rows(c, health: HealthReader.shared.connected), id: \.key) { r in
                // Tomorrow's Charge and sleep timing (and Sleep, from Charge) lead to Sleep's chip;
                // the other rows only say something.
                PillarRow(theme: theme, title: r.title, sub: r.sub, value: r.key == "bed" && bedSet != nil ? "Set for \(bedSet!)" : r.value, action: rowAction(r.key, c))
            }
        }
        .padding(.horizontal, gutter).padding(.top, dial != nil || bar != nil || flying != nil ? 22 : BandMetrics.gap).rise(2)
        if c == .charge { more(s, theme).rise(3) }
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

    /// Fifty ticks, every fifth tall and the one at your normal taller, ink up to the charge; 0, your normal and 100 under them.
    private func gauge(_ g: RecoverScreen.Gauge, on: Int, _ theme: Theme) -> some View {
        // 340 pt at the reference width; narrower phones (375) get the room there is.
        GeometryReader { geo in gaugeBody(g, on: on, width: min(340, geo.size.width), theme) }
            .frame(height: 47.4)
    }
    /// The week's soft band: your normal range, when it is known.
    private func weekBand(_ b: RecoverScreen.Bars) -> (lo: Double, hi: Double)? {
        guard let lo = b.bandLo, let hi = b.bandHi, hi > lo else { return nil }
        return (lo, hi)
    }
    /// A tick's height: every fifth tall, and the one at your normal taller still.
    private func tickHeight(_ i: Int, _ g: RecoverScreen.Gauge) -> CGFloat { i == g.normalTick ? 30 : (i + 1) % 5 == 0 ? 22 : 13 }
    private func gaugeBody(_ g: RecoverScreen.Gauge, on: Int, width: CGFloat, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<50, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    // The tick at your normal stands taller and in full ink, whether Charge has reached it or not.
                    Rectangle().fill(i < on ? theme.bar(.recover) : theme.ink).frame(width: 4.8, height: tickHeight(i, g)).opacity(i < on || i == g.normalTick ? 1 : 0.22)
                }
            }
            .frame(width: width, height: 30)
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
        switch key {
        case "tomorrow": return { chip = 1; week = false; app.markFresh() }
        // The two numbers open their own trend.
        case "sleep": return { app.pushTrack("metric:sleepHrs") }
        case "rhr": return { app.pushTrack("metric:restingHR") }
        case "bed":
            guard !SampleData.isOn(app.records), let bed = app.recoverModel(peek: peek).plan.bed else { return nil }
            return {
                Task { app.showToast(await Reminders.shared.remindTonight(bed: bed, day: app.day)); bedTick += 1 }
            }
        case "flight": return { app.sheet = .flight }
        default: return nil
        }
    }
}
