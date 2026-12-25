import SwiftUI
import AppCore

/* Recover: one page. Charge on the band with what took most of it as three bars (a tap shows why);
   last night as a lit card with its score; Tonight, Heart and Tomorrow as small cards that open in
   place; then injuries, what would help, and the rows. Week: the week in a sentence and its bars.
   The numbers and words come from AppCore's RecoverScreen (RecoverFront.swift). */
struct RecoverView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    /// -PMScreen recoversleep, flightplan, flightsheet: Tonight opened; recovermore: scrolled to what would help.
    private static let shot = MotionShots.screen
    /// Tonight's bedtime, dragged this many minutes from the app's own.
    @State private var bedBy = 0
    /// The small card opened in place: tonight, heart or tomorrow.
    @State private var open: String? = ["recoversleep", "flightplan", "flightsheet"].contains(RecoverView.shot ?? "") ? "tonight" : nil
    /// Tonight's own reminder (kept outside the records): counted up when it changes, to draw again.
    @State private var bedTick = 0
    private var bedSet: String? { bedTick >= 0 ? Reminders.tonightSet(app.day.today) : nil }
    @State private var week = RecoverView.shot == "recoverweek" || RecoverView.shot == "sleepweek"
    static let cardHeight: CGFloat = 196
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let theme = app.theme, on = theme.on(.recover)
        let s = app.recoverModel(peek: peek)
        GeometryReader { geo in
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        TabHeader(theme: on, tab: .recover) { DateWords(line: app.day.dateLine, theme: on) }
                        hero(s, on).rise(1)
                    }
                    .tabTop(theme, .recover, inset: topInset)
                    // Split out: one long body is slow for the compiler to check.
                    if week { weekPart(s, theme) } else { todayPart(s, theme) }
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
        .onChange(of: app.recoverOpens) { open = nil; week = false; app.markFresh() }
        // A new day has its own bedtime: last night's drag does not carry over.
        .onChange(of: app.day.today) { bedBy = 0 }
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

    /// Charge on the band, and under its line what took most of it; Week: the average.
    private func hero(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let health = HealthReader.shared.connected
        let h = s.hero(.charge, health: health), avg = week ? s.weekHero(.charge) : nil
        let day = splitFigure(h.figure)
        let shown: (String, String?) = (avg?.figure ?? day.figure, avg != nil ? avg?.beside : day.beside)
        let isWords = !shown.0.contains { $0.isNumber }
        let bars = week ? [] : RecoverScreen.whyBars(ChargeWhy(app.readings))
        return BandHero(theme: theme, label: avg?.label ?? h.title, figure: shown.0, beside: shown.1, words: isWords,
                        week: $week, line: avg?.line ?? s.insight(.charge, health: health),
                        spoken: avg == nil ? voice(h.title, h.figure, h.band?.label) : nil) {
            if !bars.isEmpty && h.button == "See why" {
                whyBars(bars, theme)
            } else if !week && h.button != "See why" {
                PillButton(title: h.button, theme: theme) {
                    switch h.button {
                    case "Check in", "Done today": app.sheet = .checkin(editNight: false)
                    // The Health permission sheet, then a first read.
                    case "Connect": Task { await HealthReader.shared.connectAndRead(app) }
                    default: break
                    }
                }
            }
        }
    }

    /// Three bars, the longest in full white: a tap shows all of why.
    private func whyBars(_ bars: [RecoverScreen.WhyBar], _ theme: Theme) -> some View {
        // Larger text: the names take two lines and the points the room they need.
        let big = textSize > .large
        return Button { app.sheet = .why } label: {
            VStack(spacing: 9) {
                ForEach(Array(bars.enumerated()), id: \.offset) { i, b in
                    HStack(spacing: 10) {
                        Text(b.label).studio(13, 500).lineLimit(big ? 2 : 1).minimumScaleFactor(0.8).multilineTextAlignment(.leading).frame(width: big ? 180 : 150, alignment: .leading)
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.ink.opacity(i == 0 ? 1 : 0.5))
                                .frame(width: max(10, g.size.width * b.share))
                        }
                        .frame(height: 20)
                        Text(b.pts).studio(13, 500).lineLimit(1).fixedSize().frame(minWidth: 34, alignment: .trailing)
                    }
                }
            }
            .foregroundStyle(theme.ink)
            // The full width said outright: the row of buttons it sits in asks for its smallest size at larger text.
            .frame(width: UIScreen.main.bounds.width - 2 * gutter)
            .padding(.top, 6).padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("What took most: " + bars.map { "\($0.label) \($0.pts)" }.joined(separator: ", "))
        .accessibilityHint("Shows why")
    }

    // MARK: under the band

    /// Week: the week in a sentence, then Charge's bars and Sleep's.
    @ViewBuilder private func weekPart(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let say = s.weekSay, l = theme.lit
        VStack(alignment: .leading, spacing: 0) {
            Text("THIS WEEK").studio(11, 500, tracking: 0.99)
            Text(say.title).studio(34, 300, tracking: -1.4).lineSpacing(-2).fixedSize(horizontal: false, vertical: true).padding(.top, 12).padding(.leading, -1)
            Text(say.line).studio(13.5, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        .foregroundStyle(l.words)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
        .accessibilityElement(children: .combine)
        .padding(.horizontal, gutter).padding(.top, BandMetrics.gap - 16).rise(1)
        ForEach(RecoverScreen.Chip.allCases, id: \.self) { c in
            if let b = s.week(c) { weekBars(c, b, theme) }
        }
        if let r = s.recap(.charge) {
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
            .padding(.horizontal, gutter).padding(.top, 22).rise(3)
        }
    }

    private func weekBars(_ c: RecoverScreen.Chip, _ b: RecoverScreen.Bars, _ theme: Theme) -> some View {
        // Charge: your normal as a soft band (in place of the one line). Sleep: short nights as outlines.
        let range: (lo: Double, hi: Double)? = weekBand(b)
        return WeekBars(theme: theme, tab: .recover, title: b.title, note: b.note, values: b.values, labels: b.labels, line: range == nil ? b.line : nil, text: b.text, today: b.today,
                 // Tap a night to fix it.
                 open: c == .sleep ? { i in let d = app.day.weekDates; if i < d.count { app.sheet = .night(d[i]) } } : nil, openHint: "Changes this night",
                 band: range, hollow: b.hollow, spoken: b.spoken.isEmpty ? nil : b.spoken)
            .padding(.horizontal, gutter).padding(.top, 30).rise(2)
    }

    /// Today: last night, the three small cards, then injuries, what would help and the rows.
    @ViewBuilder private func todayPart(_ s: RecoverScreen, _ theme: Theme) -> some View {
        sleepCard(s, theme).padding(.horizontal, gutter).padding(.top, BandMetrics.gap - 16).rise(2)
        if let f = s.flight {
            FlightNightsView(theme: theme, plan: f).padding(.horizontal, gutter).padding(.top, 22).rise(2)
        }
        Group {
            if let k = open { opened(k, s, theme) } else {
                // One height for the three, whatever each one's words shrink to.
                HStack(spacing: 8) { ForEach(s.smalls, id: \.key) { small($0, theme) } }.fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, gutter).padding(.top, 8).rise(2)
        more(s, theme).rise(3)
    }

    /// Last night: its score, how long and how short, and the night asleep to woke. A tap changes it.
    private func sleepCard(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let l = theme.lit, c = s.sleepCard, n = s.nightBar
        return Button { app.sheet = .checkin(editNight: c != nil) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("SLEEP").studio(11, 500, tracking: 0.99)
                    Spacer(minLength: 8)
                    Text((c?.note ?? "").uppercased()).studio(11, 500, tracking: 0.99).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(c?.score ?? "Not logged").studio(c == nil ? 34 : 46, 300, tracking: -2).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8).padding(.leading, -2)
                if n != nil || c == nil { Spacer(minLength: 8) }
                if let n {
                    night(n, l.words)
                    HStack {
                        Text(n.asleep).studio(11, 500)
                        Spacer()
                        if let t = n.stagesNote { Text(t).studio(11, 500).lineLimit(1).minimumScaleFactor(0.8) }
                        Spacer()
                        Text(n.woke).studio(11, 500)
                    }
                    .opacity(0.75).padding(.top, 8)
                } else if c == nil {
                    Text("CHECK IN").studio(11, 500, tracking: 1.2).foregroundStyle(l.onButton)
                        .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(l.button))
                }
            }
            .foregroundStyle(l.words)
            .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 16)
            // Without the night's times there is no bar to draw: the card is only as tall as its words.
            .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: n == nil && c != nil ? nil : Self.cardHeight, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(c?.spoken ?? "Sleep, not logged")
        .accessibilityHint(c == nil ? "Checks in" : "Changes last night")
    }

    /// The night as one bar, asleep to woke, the times awake cut out of it. With the stages known
    /// it is drawn by how deep each stretch was: the taller the bar, the deeper the sleep.
    private func night(_ n: RecoverScreen.NightBar, _ ink: Color) -> some View {
        GeometryReader { g in
            let w = g.size.width
            if !n.stages.isEmpty {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ink.opacity(0.16))
                    ForEach(Array(n.stages.enumerated()), id: \.offset) { _, st in
                        Rectangle().fill(ink.opacity(st.depth == 3 ? 1 : st.depth == 2 ? 0.75 : 0.5))
                            .frame(width: max(2, w * (st.to - st.from)), height: st.depth == 3 ? 34 : st.depth == 2 ? 22 : 12).offset(x: w * st.from)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ink.opacity(0.16))
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ink)
                    .frame(width: max(4, w * (n.to - n.from))).offset(x: w * n.from)
                ForEach(Array(n.gaps.enumerated()), id: \.offset) { _, gap in
                    Rectangle().fill(ink).blendMode(.destinationOut)
                        .frame(width: max(2, w * (gap.to - gap.from))).offset(x: w * gap.from)
                }
            }
            .compositingGroup()
            }
        }
        .frame(height: 34)
    }

    /// Tonight, Heart or Tomorrow: its figure; a tap opens it in place.
    private func small(_ c: RecoverScreen.Small, _ theme: Theme) -> some View {
        Button { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { open = c.key } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(c.label.uppercased()).studio(11, 500, tracking: 0.99).lineLimit(1).minimumScaleFactor(0.6)
                Text(c.figure).studio(30, 300, tracking: -1.4).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 14)
                Text(c.of).studio(12, 500).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 3)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(TileGround(theme: theme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(c.spoken)
        .accessibilityHint("Shows more")
    }

    /// A small card opened in place: its headline, a line or two and one button.
    private func opened(_ key: String, _ s: RecoverScreen, _ theme: Theme) -> some View {
        let o = s.opened(key), l = theme.lit
        let set = key == "tonight" ? bedSet : nil
        // Tonight's bedtime can be dragged: the headline and the sleep it leaves follow the knob.
        let base = key == "tonight" ? (s.flight?.tonightBed ?? s.plan.bed) : nil
        let moved = base.map { RecoverScreen.bedMoved($0, by: bedBy, wake: s.plan.wake) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(o.label.uppercased()).studio(11, 500, tracking: 0.99).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { withAnimation(Motion.collapse.animation) { open = nil } } label: {
                    Text("BACK").studio(11, 500, tracking: 0.99).underline().tapArea(16)
                }
                .buttonStyle(.studio).accessibilityLabel("Back")
            }
            Text(moved.map { "Bed by \($0.bed)" } ?? o.headline).studio(40, 300, tracking: -1.8).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8).padding(.leading, -2)
            if let moved {
                bedRail(l.words, spoken: moved.bed).padding(.top, 14)
                if let line = moved.line { Text(line + ".").studio(13.5, 500).opacity(0.85).padding(.top, 10) }
            }
            // Dragged off the app's own time, it is no longer "for 8 h, your sleep need".
            ForEach(Array(o.lines.dropFirst(moved != nil && bedBy != 0 ? 1 : 0).enumerated()), id: \.offset) { _, t in
                Text(t).studio(13.5, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            if let b = (bedBy == 0 || set == moved?.bed ? set.map({ "Set for \($0)" }) : nil) ?? o.button {
                Button { act(key, s) } label: {
                    Text(b.uppercased()).studio(11, 500, tracking: 1.2).foregroundStyle(l.onButton)
                        .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(l.button)).tapArea(5)
                }
                .buttonStyle(.studioPill).padding(.top, 16).accessibilityLabel(b)
            }
        }
        .foregroundStyle(l.words)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
    }

    private func act(_ key: String, _ s: RecoverScreen) {
        switch key {
        case "heart": app.pushTrack("metric:restingHR")
        case "tonight":
            guard let base = s.flight?.tonightBed ?? s.plan.bed else { return }
            let bed = RecoverScreen.bedMoved(base, by: bedBy, wake: s.plan.wake).bed
            Task { app.showToast(await Reminders.shared.remindTonight(bed: bed, day: app.day)); bedTick += 1 }
        default: break
        }
    }

    /// The bedtime rail: two hours either side of the suggested time, in five-minute steps. The
    /// middle tick is the app's own time; drag the knob, or swipe up and down with VoiceOver.
    private func bedRail(_ ink: Color, spoken: String) -> some View {
        GeometryReader { g in
            let w = g.size.width, x = w / 2 + CGFloat(bedBy) / 120 * (w / 2 - 14)
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.2)).frame(height: 4)
                Rectangle().fill(ink.opacity(0.6)).frame(width: 2, height: 14).offset(x: w / 2 - 1)
                Circle().fill(ink).frame(width: 28, height: 28).offset(x: x - 14)
            }
            .frame(height: 44).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let raw = (v.location.x - w / 2) / max(1, w / 2 - 14) * 120
                let step = Int((max(-120, min(120, raw)) / 5).rounded()) * 5
                if step != bedBy { bedBy = step; Haptics.play(.tick) }
            })
        }
        .frame(height: 44)
        // The slider keeps its sideways drag: the tab swipe leaves this strip alone.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !peek { app.bedSwipe = $0 } }
        .onDisappear { app.bedSwipe = nil }
        .accessibilityElement().accessibilityLabel("Bedtime").accessibilityValue(spoken)
        .accessibilityAdjustableAction { d in
            switch d { case .increment: bedBy = min(120, bedBy + 15); case .decrement: bedBy = max(-120, bedBy - 15); default: break }
        }
    }

    // MARK: injuries, what would help, the rows

    @ViewBuilder private func more(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let l = theme.lit
        VStack(alignment: .leading, spacing: 8) {
            ForEach(s.body.filter { $0.key.hasPrefix("injury:") }, id: \.key) { b in
                Button { go(b.link) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(b.title.uppercased()).studio(11, 500, tracking: 0.99)
                            Text(b.value.replacingOccurrences(of: "/", with: " out of ")).studio(26, 300, tracking: -1)
                        }
                        Spacer(minLength: 8)
                        Text("UPDATE").studio(11, 500, tracking: 1.2).foregroundStyle(theme.paper)
                            .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(theme.ink))
                    }
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 18).padding(.vertical, 16)
                    .modifier(TileGround(theme: theme))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel("\(b.title), \(b.value.replacingOccurrences(of: "/", with: " out of ")). \(b.sub)")
                .accessibilityHint("Updates it")
            }
            if let h = s.help {
                VStack(alignment: .leading, spacing: 0) {
                    Text("WHAT WOULD HELP").studio(11, 500, tracking: 0.99).accessibilityAddTraits(.isHeader)
                    Text(h.title).studio(34, 300, tracking: -1.4).lineSpacing(-2).fixedSize(horizontal: false, vertical: true).padding(.top, 10).padding(.leading, -1)
                    Text(h.text).studio(13.5, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    if let b = h.button, let link = h.link {
                        Button { go(link) } label: {
                            Text(b.uppercased()).studio(11, 500, tracking: 1.2).foregroundStyle(l.onButton)
                                .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(l.button)).tapArea(5)
                        }
                        .buttonStyle(.studioPill).padding(.top, 16).accessibilityLabel(b)
                    }
                }
                .foregroundStyle(l.words)
                .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
                .id("rec-help")
            }
            VStack(spacing: 0) {
                ForEach(s.body.filter { !$0.key.hasPrefix("injury:") }, id: \.key) { b in
                    plainRow(b.key == "injurylog" ? "Log an injury" : b.title, b.key == "injurylog" ? "" : b.sub, theme) { go(b.link) }
                }
                plainRow(s.flight == nil ? "Flying soon?" : "Flight plan", s.flight.map { $0.to } ?? "A sleep plan for the time change", theme) { app.sheet = .flight }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, gutter).padding(.top, 8)
    }

    private func plainRow(_ title: String, _ value: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(title).studio(15, 500)
                    Spacer(minLength: 8)
                    Text(value + " \u{203A}").studio(14, 400).foregroundStyle(theme.dim).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 6).foregroundStyle(theme.ink).frame(minHeight: 50)
                Rule(theme: theme)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(value.isEmpty ? title : "\(title), \(value)")
    }

    private func go(_ l: RecoverScreen.Link) {
        switch l {
        case .sleep: withAnimation(Motion.collapse.animation) { open = "tonight"; week = false }
        case .water: app.sheet = .water
        case .train: app.switchTab(.train)
        case .mobility: app.trainType = "mobility"; app.switchTab(.train)
        case .injuryCheck: app.trainSheet = .injuryCheck
        case .injuryLog: app.trainSheet = .injuryLog
        }
    }

    /// The week's soft band: your normal range, when it is known.
    private func weekBand(_ b: RecoverScreen.Bars) -> (lo: Double, hi: Double)? {
        guard let lo = b.bandLo, let hi = b.bandHi, hi > lo else { return nil }
        return (lo, hi)
    }
}
