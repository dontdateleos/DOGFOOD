import SwiftUI
import AppCore

/* THE FRONT PAGE (AppCore FrontPage): the first thing on a new day, over the tabs. A soft-lit figure,
   dark at the head and going to mist, with a dot where each number belongs; one lit card with today's
   session and the week; the tabs' names under it. A number opens its tab, Start opens the session, and
   the logo at the top of Train brings the page back. The figure is the man's or the woman's, from
   Settings › Body metrics; until that is answered the page asks. The pictures (Resources/Body) are
   drawn by tools/body. The page is laid out to the point, so it stays at the default text size. */
struct FrontPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let topInset: CGFloat
    @State private var page: FrontPage? = nil
    @State private var shown = false
    /// The space over the card on the owner's drawing, which everything on the figure is placed on.
    private let drawn = CGSize(width: 390, height: 513)

    var body: some View {
        let theme = app.theme, who = FrontPage.body(app.records)
        GeometryReader { geo in
            let short = geo.size.height < 720, cardH: CGFloat = short ? 126 : 206
            let cardTop = geo.size.height - 78 - cardH
            let k = max(0.6, min(geo.size.width / drawn.width, (cardTop - topInset) / drawn.height))
            ZStack(alignment: .topLeading) {
                ground(theme).contentShape(Rectangle())
                figure(theme, who ?? "male", asking: who == nil).scaleEffect(k, anchor: .top)
                    .frame(width: geo.size.width).offset(y: topInset)
                VStack(spacing: 0) {
                    card(theme, short: short).frame(height: cardH).padding(.horizontal, 14)
                    names(theme).frame(height: 78, alignment: .top)
                }
                .offset(y: cardTop)
                // Asked once, over the card: the answer is the one in Settings.
                if who == nil { ask(theme).frame(width: geo.size.width).offset(y: cardTop - 84) }
            }
        }
        .ignoresSafeArea()
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { app.leaveFront() }
        .accessibilityIdentifier("front-page")
        .task(id: app.frontKey) { await read() }
        .onAppear { if still { shown = true } else { withAnimation(.easeOut(duration: 0.7)) { shown = true } } }
    }

    private var still: Bool { reduce || MotionShots.still }

    /// Worked out off the main thread, and again whenever the records or the day change.
    private func read() async {
        let input = app.momentInputs(), begun = app.todayCards.first { $0.status == "In progress" }
        let p = await Task.detached(priority: .userInitiated) {
            async let recover = AppModel.buildRecover(input)
            async let fuel = Sections.fuelOn(input.records) ? AppModel.buildFuel(input) : nil
            async let week = AppModel.buildTrainWeek(input)
            return await FrontPage(day: input.day, records: input.records, recover: recover, fuel: fuel, week: week, begun: begun)
        }.value
        // The records can change while the app opens. The first answer still shows, so the page is never
        // left blank waiting for the newer one, which then takes its place.
        guard !Task.isCancelled || page == nil else { return }
        withAnimation(still || page != nil ? nil : .easeOut(duration: 0.35)) { page = p }
        app.frontShowsSleep = p.number(.sleep) != nil
    }

    private func ground(_ theme: Theme) -> some View {
        let stops: [Gradient.Stop] = theme.mode == .white
            ? [.init(color: Color(hex: 0xE6E5E2), location: 0), .init(color: Color(hex: 0xF7F6F3), location: 0.38), .init(color: Color(hex: 0xEFEEEA), location: 0.7), .init(color: Color(hex: 0xE8E6E1), location: 1)]
            : [.init(color: Color(hex: 0x050505), location: 0), .init(color: Color(hex: 0x121212), location: 0.45), .init(color: Color(hex: 0x0B0B0B), location: 1)]
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    // MARK: the figure and its numbers

    /// Where each number sits on the drawing (its outer edge and top), and its dot on the body.
    private struct Place { var right: Bool, y: CGFloat, dot: CGPoint? }
    private static let places: [FrontPage.Part: Place] = [
        .charge: Place(right: false, y: 145, dot: nil),
        .sleep: Place(right: true, y: 95, dot: CGPoint(x: 266, y: 119)),
        .heart: Place(right: true, y: 293, dot: CGPoint(x: 258, y: 319)),
        .sessions: Place(right: false, y: 271, dot: CGPoint(x: 140, y: 295)),
        .fuel: Place(right: false, y: 405, dot: CGPoint(x: 216, y: 427))]

    private func figure(_ theme: Theme, _ body: String, asking: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            if let i = UIImage(named: "front-\(body)-\(theme.mode.rawValue)") {
                Image(uiImage: i).resizable().frame(width: 560, height: 646).offset(x: -89, y: 31)
                    .opacity(shown ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 17) {
                DateWords(line: app.day.dateLine, theme: theme)
                // A line each: Text's own line spacing can't go under the font's.
                VStack(alignment: .leading, spacing: -7) {
                    ForEach((page?.title ?? " ").components(separatedBy: "\n"), id: \.self) { Text($0).studio(38, 300, tracking: -1.6) }
                }
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
                .accessibilityLabel((page?.title ?? "").replacingOccurrences(of: "\n", with: " "))
            }
            .foregroundStyle(theme.ink).offset(x: gutter, y: 17)
            ForEach(page?.numbers ?? [], id: \.part) { n in
                if let p = Self.places[n.part] {
                    if let d = p.dot, !(asking && n.part == .fuel) { dot.position(d).allowsHitTesting(false) }
                    Button { open(n.part) } label: {
                        VStack(alignment: p.right ? .trailing : .leading, spacing: 3) {
                            Text(n.figure).studio(25, 300, tracking: -0.8).monospacedDigit()
                            Text(n.label).studio(12, 500).multilineTextAlignment(p.right ? .trailing : .leading).foregroundStyle(theme.dim)
                        }
                        .foregroundStyle(theme.ink).tapArea(8)
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(n.spoken).accessibilityHint(n.part == .sessions ? "Opens Train" : n.part == .fuel ? "Opens Fuel" : "Opens Recover")
                    .accessibilityIdentifier("front-" + n.part.rawValue)
                    .frame(width: drawn.width - gutter * 2, alignment: p.right ? .trailing : .leading)
                    .offset(x: gutter, y: p.y)
                }
            }
        }
        .frame(width: drawn.width, height: drawn.height, alignment: .topLeading)
    }

    private var dot: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Theme.acid.opacity(0.55), Theme.acid.opacity(0)], center: .center, startRadius: 3, endRadius: 26)).frame(width: 52, height: 52)
            Circle().fill(Theme.acid).frame(width: 9, height: 9)
        }
        .accessibilityHidden(true)
    }

    private func open(_ p: FrontPage.Part) {
        Haptics.play(.tap)
        switch p {
        // The morning's Sleep screen where it is still to come, which closes back to here.
        case .sleep: Task { if await !app.sleepMomentNow() { app.leaveFront(to: .recover) } }
        case .charge, .heart: app.leaveFront(to: .recover)
        case .sessions: app.leaveFront(to: .train)
        case .fuel: app.leaveFront(to: .fuel)
        }
    }

    // MARK: today

    private func card(_ theme: Theme, short: Bool) -> some View {
        let lit = theme.lit, c = page?.card
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(lit.ground)
            if let c {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(c.label.uppercased()).kicker()
                        Spacer(minLength: 8)
                        Text(c.right.uppercased()).kicker().opacity(0.7)
                    }
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.title).studio(33, 300, tracking: -1.2).lineLimit(1).minimumScaleFactor(0.55)
                            if !c.line.isEmpty { Text(c.line).studio(13, 500).opacity(0.7).lineLimit(1).minimumScaleFactor(0.8) }
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: 0)
                        if let b = c.button {
                            Button { act(c) } label: {
                                Text(b.uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(lit.onButton).fixedSize()
                                    .padding(.horizontal, 22).frame(height: 44).background(Capsule().fill(lit.button))
                            }
                            .buttonStyle(.studioPill).accessibilityLabel(voice(b, c.act == .start ? c.title : "")).accessibilityIdentifier("front-start")
                        }
                    }
                    .padding(.top, 10)
                    Spacer(minLength: 0)
                    if !short { week(lit, theme) }
                }
                .foregroundStyle(lit.words).padding(18)
            }
        }
    }

    private func week(_ lit: (ground: Color, words: Color, button: Color, onButton: Color), _ theme: Theme) -> some View {
        VStack(spacing: 14) {
            Rectangle().fill(lit.words.opacity(0.18)).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(page?.week ?? [], id: \.name) { d in
                    VStack(spacing: 7) {
                        Text(d.name).studio(11, 500).opacity(d.today ? 1 : 0.6)
                        Group {
                            switch d.mark {
                            case .done: Circle().fill(lit.words)
                            case .today: Circle().fill(Theme.acid).overlay { if theme.mode != .white { Circle().strokeBorder(lit.words, lineWidth: 1) } }
                            case .ahead: Circle().strokeBorder(lit.words.opacity(0.8), lineWidth: 1)
                            case .none: Color.clear
                            }
                        }
                        .frame(width: 8, height: 8)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voice(d.name, ["done": "done", "today": "today", "ahead": "planned", "none": "nothing planned"][d.mark.rawValue] ?? ""))
                }
            }
        }
    }

    private func act(_ c: FrontPage.Card) {
        Haptics.play(.tap)
        if c.act == .plan { app.leaveFront(to: .build); return }
        app.leaveFront(to: .train)
        if c.flows { app.flowOpen = true }
        else if let s = c.slot { app.openLog(date: app.day.today, slot: s) }
        else { app.trainType = c.kind == "run" ? Cardio.pillType(app.records, today: app.day.today) : c.kind; app.openLog() }
    }

    // MARK: the tabs, and the one question

    private func names(_ theme: Theme) -> some View {
        HStack(spacing: 0) {
            ForEach(app.tabs) { t in
                Button { Haptics.play(.tap); app.leaveFront(to: t) } label: {
                    Text(t.label).studio(13, 500).foregroundStyle(theme.dim).frame(minWidth: 44, minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(.studio).accessibilityIdentifier("front-tab-" + t.rawValue)
                if t != app.tabs.last { Spacer(minLength: 0) }
            }
        }
        .padding(.leading, gutter - 6).padding(.trailing, gutter).padding(.top, 5)
    }

    private func ask(_ theme: Theme) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach([("male", "Male"), ("female", "Female")], id: \.0) { v, word in
                    Button { Haptics.play(.tap); app.write([(FrontPage.bodyKey, .string(v))]) } label: {
                        Text(word).studio(13, 500).foregroundStyle(theme.paper).padding(.horizontal, 20).frame(height: 44).background(Capsule().fill(theme.ink))
                    }
                    .buttonStyle(.studioPill)
                }
            }
            Text("Sets this figure, your calories and your strength score.").studio(12, 500).foregroundStyle(theme.ink)
        }
    }
}

// MARK: when it shows

extension AppModel {
    private var frontSeen: UserDefaults { .standard }
    /// Appearance's switch, on unless turned off.
    static var frontOn: Bool { UserDefaults.standard.object(forKey: FrontPage.onKey) as? Bool ?? true }
    var frontKey: String { "\(recordsVersion)|\(day.today)" }

    /// The first time the app is open on a new day, if nothing else is. Not in screenshot or test runs.
    func frontIfDue() {
        // `askDisclaimer`: a real launch, not the sample's or an in-memory one.
        if MotionShots.still || !askDisclaimer { return }
        guard !frontOpen, FrontPage.due(today: day.today, seen: frontSeen.string(forKey: FrontPage.seenKey), on: Self.frontOn, setUp: Onboarding.isSetUp(records)) else { return }
        guard !logOpen, !flowOpen, sheet == nil, trainSheet == nil, sessionDone == nil, moment == nil, trackPage == nil, buildPage == nil, !settingsOpen, !reviewOpen else { return }
        openFront()
    }
    func openFront() {
        frontSeen.set(day.today, forKey: FrontPage.seenKey)
        frontOpen = true
    }
    /// Away from it, to a tab. Last night was on it, so the Sleep screen does not follow.
    func leaveFront(to t: Tab? = nil) {
        guard frontOpen else { return }
        if frontShowsSleep, Moment.due(day: day, records: records) == .sleep { write([Moment.seen(.sleep, day: day, records: records)], quiet: true) }
        if let t { switchTab(t) }
        withAnimation(MotionShots.still ? nil : .easeOut(duration: 0.28)) { frontOpen = false }
    }
    /// The morning's Sleep screen over the front page, when it is still to be seen today.
    func sleepMomentNow() async -> Bool {
        guard Moment.due(day: day, records: records) == .sleep else { return false }
        let input = momentInputs()
        guard let made = await Task.detached(priority: .userInitiated, operation: { Moment(sleep: Self.buildRecover(input)) }).value, frontOpen, moment == nil else { return false }
        write([Moment.seen(.sleep, day: day, records: records)], quiet: true)
        moment = made
        return true
    }
}
