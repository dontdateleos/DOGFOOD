import SwiftUI
import AppCore
import Engine

/* Recover: one page. The first screen (TabFront.swift): Charge over the week as a line, Charge, sleep and
   resting heart rate under it, and tonight's bedtime, which opens in the picture's place. Under it, plain rows
   (OpenRow.swift), each opening where it is: last night, a flight plan, what took most, what would help, an
   injury, the week, More. Tomorrow is on Charge's own page. The words come from AppCore's RecoverScreen
   (RecoverFront.swift, PageRows.swift). */
struct RecoverView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    /// -PMScreen recoversleep, flightplan, flightsheet: Tonight opened; recoverlast, recovermore, recoverweek, sleepweek: that row open;
    /// recoverrows, newrecoverrows: scrolled to the rows, all closed.
    private static let shot = MotionShots.screen
    /// Tonight's bedtime, dragged this many minutes from the app's own.
    @State private var bedBy = 0
    /// What is open in the picture's place: tonight or heart.
    @State private var open: String? = ["recoversleep", "flightplan", "flightsheet"].contains(RecoverView.shot ?? "") ? "tonight" : nil
    /// Tonight's own reminder (kept outside the records): counted up when it changes, to draw again.
    @State private var bedTick = 0
    private var bedSet: String? { bedTick >= 0 ? Reminders.tonightSet(app.day.today) : nil }
    /// The row that is open under the first screen.
    @State private var row: String? = RecoverView.shotRow
    private static var shotRow: String? {
        switch shot ?? "" {
        case "recoverlast": return "night"
        case "recovermore": return "help"
        case "recoverweek", "sleepweek": return "week"
        default: return nil
        }
    }
    /// Counted up to go back to the first screen (what would help opens tonight there).
    @State private var toTop = 0
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let theme = app.theme.washed(.recover)
        let s = app.recoverModel(peek: peek)
        GeometryReader { geo in
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    first(s, theme).id("rec-top")
                    // Split out: one long body is slow for the compiler to check.
                    rows(s, theme)
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
            }
            .overlay(alignment: .top) { TabStrip(theme: theme, tab: .recover, height: topInset) }
            .scrollIndicators(.hidden).contourScroll()
            .openRows(proxy, reduce: reduce)
            // Pull down to read Apple Health now; the models follow the records it writes.
            .refreshable { await NativeBridge.pullRefresh(app) }
            .onChange(of: toTop) { withAnimation(reduce ? nil : .easeInOut(duration: 0.4)) { proxy.scrollTo("rec-top", anchor: .top) } }
            .task {
                guard let to = Self.shotRow ?? (["recoverrows", "newrecoverrows"].contains(Self.shot ?? "") ? "night" : nil) else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo(OpenRowPlace.id(to), anchor: OpenRowPlace.anchor)
            }
            }
        }
        .background { PageGround(theme: theme, tab: .recover).ignoresSafeArea() }
        .onChange(of: app.recoverOpens) { open = nil; row = nil; app.markFresh() }
        // An earlier night would help: tonight's bedtime, on the first screen.
        .onChange(of: app.recoverTonight) { withAnimation(reduce ? nil : Motion.collapse.animation) { open = "tonight"; row = nil }; toTop += 1 }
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

    private var connected: Bool { HealthReader.shared.connected || Self.shot == "recovernonight" }

    /// The first screen: how you are, Charge over the week, the three numbers, tonight.
    private func first(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let health = connected
        let bed = (s.flight?.tonightBed ?? s.plan.bed).map { RecoverScreen.bedMoved($0, by: bedBy, wake: s.plan.wake).bed }
        var f = s.front(health: health, bed: bed, set: bedSet)
        // Tonight opened has the button itself.
        if open == "tonight", f.action.kicker == "Tonight" { f.action.button = nil }
        let button = f.action.button, tonight = f.action.kicker == "Tonight",
            // Three dashes tell a new person nothing: none until one of them is known.
            numbers = f.numbers.contains { $0.figure != "\u{2013}" } ? f.numbers : []
        return TabFirst(theme: theme, tab: .recover, front: f, topInset: topInset, opened: open != nil,
                        actionTap: { if tonight { show(open == "tonight" ? nil : "tonight") } else { app.sheet = .checkin(editNight: false) } },
                        actionButton: {
                            switch button {
                            case "Check in": app.sheet = .checkin(editNight: false)
                            // The Health permission sheet, then a first read.
                            case "Connect": Task { await HealthReader.shared.connectAndRead(app) }
                            default: act("tonight", s)
                            }
                        }) {
            DateWords(line: app.day.dateLine, theme: theme.on(.recover))
        } middle: {
            if let k = open { opened(k, s, theme).padding(.horizontal, gutter).transition(.opacity) } else {
                VStack(spacing: 22) {
                    Button { Haptics.play(.tap); app.sheet = .why } label: { FrontArea(line: s.frontLine, theme: theme, tab: .recover, wait: "Charge fills in each morning.").contentShape(Rectangle()) }
                        .buttonStyle(.studio).accessibilityHint("Shows why")
                        .frame(minHeight: 120, maxHeight: 300)
                    FrontNumbers(numbers: numbers, theme: theme) { k in
                        switch k {
                        case "charge": app.sheet = s.charge == nil ? .checkin(editNight: false) : .why
                        case "sleep": app.sheet = .checkin(editNight: s.sleepCard != nil)
                        default: show("heart")
                        }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private func show(_ key: String?) { withAnimation(Motion.collapse.animation) { open = key } }

    // MARK: the rows

    /// Each row, and what opens under it.
    private func rows(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let story = ChargeStory(s.why)
        return VStack(spacing: 0) {
            ForEach(s.pageRows(story: story, health: connected), id: \.key) { r in
                if r.goes {
                    OpenRow(theme: theme, row: r, hint: r.key == "night" ? "Checks in" : "Updates it") {
                        if r.key == "night" { app.sheet = .checkin(editNight: false) } else { app.trainSheet = .injuryCheck }
                    }
                } else {
                    OpenRow(theme: theme, row: r, open: $row) { inside(r.key, s, story, theme) }
                }
            }
        }
        .padding(.horizontal, gutter + 2).padding(.top, 6).rise(2)
    }

    @ViewBuilder private func inside(_ key: String, _ s: RecoverScreen, _ story: ChargeStory, _ theme: Theme) -> some View {
        switch key {
        case "night": lastNight(s, theme)
        case "flight": if let f = s.flight { flight(f, theme) }
        case "took":
            VStack(alignment: .leading, spacing: 18) {
                ChargeSplit(story: story, theme: theme)
                QuickChip(label: "See all of today\u{2019}s Charge", theme: theme) { app.sheet = .why }
            }
        case "help": if let h = s.help { HelpWords(help: h, theme: theme) { app.follow($0) } }
        case "week": week(s, theme)
        default: more(s, theme)
        }
    }

    /// The flight's nights, and the way to change it.
    private func flight(_ f: FlightPlan, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            FlightNightsView(theme: theme, plan: f)
            QuickChip(label: "Change flight", theme: theme) { app.sheet = .flight }
        }
    }

    /// The week: Charge's days, Sleep's (a tap fixes a night), what helped and cost most, and one thing to do.
    private func week(_ s: RecoverScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.weekSay.line).studio(14, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            ForEach(RecoverScreen.Chip.allCases, id: \.self) { c in
                // No empty charts: a measure shows once one of its days has a number.
                if let b = s.week(c), b.values.contains(where: { ($0 ?? 0) > 0 }) { weekDays(c, b, theme) }
            }
            if s.charge != nil, let r = s.recap(.charge) { recap(r, theme.ink) }
        }
    }

    private func weekDays(_ c: RecoverScreen.Chip, _ b: RecoverScreen.Bars, _ theme: Theme) -> some View {
        let dates = app.day.weekDates, today = b.today ?? 6
        let bars: [DayBars.Bar] = b.values.indices.map { i in
            // Tap a night to fix it; a morning's Charge says its number.
            let fix: (() -> Void)? = c == .sleep && i <= today && i < dates.count ? { app.sheet = .night(dates[i]) } : nil
            return DayBars.Bar(label: b.labels[i], value: b.values[i] ?? 0, text: b.text[i], hollow: i < b.hollow.count && b.hollow[i], today: i == today, open: fix)
        }
        return DayBars(theme: theme, title: b.title, note: c == .sleep ? b.lineLabel + " a night" : b.note, bars: bars,
                       full: c == .sleep ? (b.line ?? 8) : max(b.bandHi ?? 0, b.line ?? 0), hint: "Changes this night")
    }

    private func recap(_ r: RecoverScreen.Recap, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(ink.opacity(0.22)).frame(height: 1).padding(.bottom, 8)
            ForEach(r.rows, id: \.key) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(row.key).studio(13.5, 500).opacity(0.7)
                    Spacer(minLength: 8)
                    Text(row.value).studio(13.5, 500).multilineTextAlignment(.trailing)
                }
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
            }
            if let t = r.tip { Text(t).studio(13.5, 500).opacity(0.85).padding(.top, 12).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(ink).padding(.top, 18)
    }

    /// Last night: the night asleep to woke, its stages and score, and Edit.
    private func lastNight(_ s: RecoverScreen, _ theme: Theme) -> some View {
        let n = s.nightBar
        let score: String? = s.pillars.sleep.map { "Sleep score \(JS.str($0)) out of 100" }
        return VStack(alignment: .leading, spacing: 0) {
            if let n {
                night(n, theme.ink)
                HStack { Text(n.asleep).studio(12, 500); Spacer(); Text(n.woke).studio(12, 500) }.opacity(0.8).padding(.top, 9)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    if let t = n?.stagesNote { Text(t).studio(14, 500) }
                    if let score { Text(score).studio(n?.stagesNote == nil ? 14 : 13, 500).opacity(n?.stagesNote == nil ? 1 : 0.8) }
                }
                Spacer(minLength: 8)
                Button { app.sheet = .checkin(editNight: true) } label: { Text("Edit").studio(14, 500).underline().padding(.leading, 20).tapArea(14) }
                    .buttonStyle(.studio).accessibilityLabel("Edit last night")
            }
            .padding(.top, n == nil ? 0 : 14)
        }
        .foregroundStyle(theme.ink)
    }

    /// The night as one bar, asleep to woke, the times awake cut out of it. With the stages known
    /// it is drawn by how deep each stretch was: the taller and darker, the deeper the sleep.
    private func night(_ n: RecoverScreen.NightBar, _ ink: Color) -> some View {
        GeometryReader { g in
            let w = g.size.width
            if !n.stages.isEmpty {
                ZStack(alignment: .bottomLeading) {
                    Color.clear
                    ForEach(Array(n.stages.enumerated()), id: \.offset) { _, st in stage(st, w, ink) }
                }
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
        .frame(height: n.stages.isEmpty ? 34 : 64)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(n.spoken)
    }

    private func stage(_ st: RecoverScreen.NightBar.Stage, _ w: CGFloat, _ ink: Color) -> some View {
        let tall: CGFloat = st.depth == 3 ? 64 : st.depth == 2 ? 46 : 28
        let strong: Double = st.depth == 3 ? 0.95 : st.depth == 2 ? 0.58 : 0.34
        let wide: CGFloat = w * CGFloat(st.to - st.from) - 2
        return RoundedRectangle(cornerRadius: min(7, max(1, wide / 2)), style: .continuous).fill(ink.opacity(strong))
            .frame(width: max(2, wide), height: tall).offset(x: w * CGFloat(st.from))
    }

    /// Tonight or the heart rate opened in the picture's place: its headline, a line or two and one button.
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

    /// More: log an injury, a mobility routine when one suits today, a flight coming up.
    private func more(_ s: RecoverScreen, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            ForEach(s.bodyMore, id: \.key) { b in
                SubRow(theme: theme, title: b.key == "injurylog" ? "Log an injury" : b.title, value: b.key == "injurylog" ? "" : b.sub) { app.follow(b.link) }
            }
            if s.flight == nil { SubRow(theme: theme, title: "Flying soon?", value: "A sleep plan for the time change") { app.sheet = .flight } }
        }
    }
}

/// What would help, in full: why and what to do, and the button to it.
struct HelpWords: View {
    let help: RecoverScreen.Help
    let theme: Theme
    let go: (RecoverScreen.Link) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(help.text).studio(15, 500).fixedSize(horizontal: false, vertical: true)
            if let b = help.button, let link = help.link { QuickChip(label: Self.words(b, link), theme: theme) { go(link) } }
        }
        .foregroundStyle(theme.ink)
    }
    /// Says where it goes: "Sleep" alone does not.
    private static func words(_ b: String, _ l: RecoverScreen.Link) -> String { l == .sleep ? "Tonight\u{2019}s bedtime" : l == .mobility ? "Open a mobility routine" : b }
}
