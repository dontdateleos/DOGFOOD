import SwiftUI
import AppCore
import Engine
import StoreCore

/* Train: one page, white behind the figure and dark under it. The first screen (TrainFront.swift) says how you are, names the
   day's session with its button and a plus, and what is next; the session opens to what is in it and See the week to the
   seven days, both in place (TrainDays.swift). Under it, what bears on today (a note, the coach, bedtime, warm-up, cooldown). */
struct TrainView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    @Environment(\.tabOpen) private var tabOpen
    @Environment(\.accessibilityReduceMotion) private var reduce
    let topInset: CGFloat
    /// How far the page has scrolled, and where the hero's button is: the sticky bar and the
    /// floating button read them.
    /// Kept in an object read only by the bar and the button, so scrolling redraws those two and
    /// not the page (which builds the log sheet and the cards).
    @State private var sc = TrainScrollState()
    @State private var holding = false
    /// Week and block reviews closed with Done: gone for the rest of the week.
    @State private var doneReviews: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "train:doneReviews") ?? [])
    @State private var retesting = false
    /// The first screen's words and numbers, read again when the records or the day change.
    @State private var front: FrontPage? = nil
    @State private var screen: CGSize = UIScreen.main.bounds.size
    /// The card stack, built off the main thread once per change to the records (it reads the whole
    /// history). Kept on the app, so coming back to Train shows it at once.
    private var stackCards: [TrainMore.Card] { app.stackCards }

    private var firstRun: Bool { !Onboarding.isSetUp(app.records) }

    var body: some View {
        let theme = firstRun ? app.theme : app.theme.washed(.train), on = app.theme.on(.train)
        let s = TrainScreen(app.today)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                pageTop(s, theme, on, proxy)
                Spacer(minLength: footRoom)
            }
            .padding(.top, topInset)
            // The page's place in the scroll, on every change (scrollTo included), for the sticky bar.
            .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .named("trainScroll")).minY } action: { scrolled($0) }
        }
        .task(id: "\(stackKey)|\(peek)") { await buildStack() }
        // Eased off, or no gym for a few days: what it says is over the lifts, so back up to it.
        .onChange(of: spells) { was, now in if now > was, app.shownDay == app.day.today { toDay(proxy) } }
        .fullScreenCover(isPresented: $retesting) { MobilityAssessmentView { retesting = false }.keyboardDone().environment(app) }
        .fullScreenCover(isPresented: Binding(get: { app.flowOpen }, set: { app.flowOpen = $0 })) { FlowPlayerView { app.flowOpen = false }.environment(app) }
        .task(id: "\(app.recordsVersion)|\(app.day.today)|\(tabOpen)|\(firstRun)") {
            guard !firstRun, tabOpen || front == nil else { return }
            let p = await app.readFront()
            // The records can change while the app opens. The first answer still shows, so the page is
            // never left blank waiting for the newer one, which then takes its place.
            guard !Task.isCancelled || front == nil else { return }
            withAnimation(reduce || MotionShots.still || front != nil ? nil : .easeOut(duration: 0.35)) { front = p }
        }
        .task {
            #if DEBUG
            // -PMScreen trainback and the like: the session open; trainresting and the like: down at the day's note.
            if ["trainback", "trainbackmore", "trainwhy", "weekdone"].contains(MotionShots.screen ?? "") {
                try? await Task.sleep(for: .milliseconds(1200)); toFoot(proxy)
            }
            if ["trainresting", "trainnogym", "trainmissed", "hotrun"].contains(MotionShots.screen ?? "") {
                try? await Task.sleep(for: .milliseconds(1200)); toDay(proxy)
            }
            // -PMScreen trainrows: the card on top of the stack near the top of the screen.
            guard app.trainScrollDemo else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            proxy.scrollTo("train-rows", anchor: UnitPoint(x: 0.5, y: 0.18))
            #endif
        }
        }
        .coordinateSpace(name: "trainScroll")
        .trainScrollOffset { scrolled($0) }
        .onPreferenceChange(HeroButtonKey.self) { sc.heroY = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { screen = $0 }
        .overlay(alignment: .top) { if firstRun { FirstRunStrip(height: topInset) } else { ScrollGated(sc: sc) { TrainGroundStrip(mode: theme.mode, height: topInset, screen: screen.height, scrolled: $0.y) } } }
        .scrollIndicators(.hidden).contourScroll()
            // Pull down: Apple Health, the coach and the backup checked now.
            .refreshable { await NativeBridge.pullRefresh(app) }
        // Set-up is all on the band.
        .background { if firstRun { FirstRunGround().ignoresSafeArea() } else if theme.mode == .white { WashFoot(tab: .train).ignoresSafeArea() } else { TrainGround() } }
        .overlay(alignment: .bottom) { if firstRun { EmptyView() } }
        .overlay(alignment: .top) { if !firstRun { ScrollGated(sc: sc) { stickyBar(theme, scrolled: $0.y) } } }
        .overlay(alignment: .bottom) { if !firstRun { ScrollGated(sc: sc) { fabLayer(theme.low, heroButtonY: $0.heroY) } } }
        // The very first screen, over the questions until Get started (OnboardingView.swift).
        .overlay { if firstRun && !app.firstRunStarted { FirstScreen() } }
        // A new day opens on itself.
        .onChange(of: app.day.today) { app.showDay(app.day.today) }
        .onChange(of: firstRun) { if !firstRun { app.firstRunEnded() } }
    }

    /// The page's place, and whether the black has come up under the clock.
    private func scrolled(_ y: CGFloat) {
        sc.y = y
        let dark = app.theme.mode == .white && y + topInset / 2 > app.washTurn * 0.92
        if app.trainDark != dark { app.trainDark = dark }
    }

    /// How many spells are running: eased off, no gym.
    private var spells: Int {
        (EaseOff.spell(day: app.day, records: app.records) == nil ? 0 : 1) + (NoGym.spell(day: app.day, records: app.records) == nil ? 0 : 1)
    }

    /// Down to what is under the first screen: the day's note, its other sessions.
    private func toDay(_ proxy: ScrollViewProxy) {
        let y = (topInset + 52) / max(1, screen.height)
        withAnimation(reduce || MotionShots.still ? nil : .easeInOut(duration: 0.4)) { proxy.scrollTo("train-foot", anchor: UnitPoint(x: 0.5, y: y)) }
    }
    /// Another day tapped: its name near the middle, the days under it where the finger is, then what is in it.
    private func toLead(_ proxy: ScrollViewProxy) {
        withAnimation(reduce || MotionShots.still ? nil : .easeInOut(duration: 0.4)) { proxy.scrollTo("train-lead", anchor: UnitPoint(x: 0.5, y: 0.4)) }
    }
    /// Down as far as the first screen's last line, just over the tab bar, once something on it has opened.
    private func toFoot(_ proxy: ScrollViewProxy) {
        withAnimation(reduce || MotionShots.still ? nil : .easeInOut(duration: 0.4)) { proxy.scrollTo("train-foot", anchor: UnitPoint(x: 0.5, y: 1 - 84 / max(1, screen.height))) }
    }

    /// The page above its foot room: set-up, or the first screen and the day under it.
    @ViewBuilder private func pageTop(_ s: TrainScreen, _ theme: Theme, _ on: Theme, _ proxy: ScrollViewProxy) -> some View {
                // Set-up first: no settings, no days and no tab bar until it is done (RootView).
                if firstRun {
                    OnboardingPanel()
                } else {
                    let items = DayItems(app: app, week: app.trainWeekModel) { logAsPlanned(app.liftToday) }
                    let back = app.shownDay == app.day.today ? s.welcome : nil
                    first(s, items, back, theme, proxy)
                    DayPlan(week: app.trainWeekModel, items: items, theme: theme.low, led: back == nil).padding(.top, 14).rise(2)
                    if app.shownDay == app.day.today {
                        coachCard(theme.low)
                        bedtimeNote(theme.low)
                        trainRows(theme.low).rise(4)
                    }
                }
    }

    /// The first screen: as tall as the space over the tab bar, the figure as large as that leaves. The session opens
    /// to what is in it, and what is next gives way to the seven days; either makes it taller.
    private func first(_ s: TrainScreen, _ items: DayItems, _ back: WelcomeBack?, _ theme: Theme, _ proxy: ScrollViewProxy) -> some View {
        let tall = max(480, screen.height - topInset - 66), drawn = TrainFigure.drawn, low = theme.low, week = app.trainWeekModel
        let few = back != nil || tall < 640, act: CGFloat = back == nil ? 66 : 142, rows: CGFloat = few ? 46 : 92, under = act + 26 + rows + 46
        let k = max(0.5, min(screen.width / drawn.width, (tall - under - 18) / drawn.height))
        let turn = topInset + drawn.height * k, item = items.all[0]
        let next = app.day.today == app.shownDay ? items.next(limit: few ? 1 : 2) : []
        let ask = FrontPage.body(app.records) == nil, forced = app.shownDay != app.day.today || !app.trainSwap.isEmpty || (next.isEmpty && !ask)
        let days = app.trainWeekOpen || forced, inside = back == nil && app.trainLead && app.trainSwap.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            let example = app.tour == 2 && front?.note != nil
            TrainFigure(theme: theme, page: example ? .example : front, width: screen.width, scale: k).tourSpot(.figure, app).id("train-top").rise(1)
                .onChange(of: example, initial: true) { app.tourExample = example }
                // The tour points at the first screen as it stands.
                .onChange(of: app.tour) { if app.tour != nil { proxy.scrollTo("train-top", anchor: UnitPoint(x: 0.5, y: topInset / max(1, screen.height - TrainFigure.drawn.height * k))) } }
            Group {
                if let back { welcome(back, low) } else {
                    DayLead(item: item, theme: low, open: inside) {
                        Haptics.play(.tap)
                        withAnimation(Motion.collapse.calm) { app.trainLead.toggle() }
                        if app.trainLead { Task { try? await Task.sleep(for: .milliseconds(60)); toFoot(proxy) } }
                    }
                }
            }
            .padding(.horizontal, gutter + 2).frame(minHeight: act, alignment: .top).tourSpot(.lead, app).id("train-lead").rise(1)
            if inside, !days { LeadMore(item: item, theme: low).padding(.horizontal, gutter + 2).padding(.top, 16).transition(.opacity) }
            Color.clear.frame(height: 26)
            Group {
                // The days stay put when one is tapped: what is in it opens under them.
                if days {
                    VStack(alignment: .leading, spacing: 0) {
                        WeekStrip(week: week, theme: low).padding(.top, 2)
                        if inside { LeadMore(item: item, theme: low).padding(.horizontal, gutter + 2).padding(.vertical, 16).transition(.opacity) }
                    }
                }
                else if ask { BodyAsk(theme: low).padding(.horizontal, gutter + 2) }
                else {
                    NextRows(next: next, theme: low) { c in
                        Haptics.play(.tap)
                        if c.date == app.day.today { toDay(proxy) } else { withAnimation(Motion.collapse.calm) { app.trainWeekOpen = true; app.showDay(c.date) } }
                    }
                }
            }
            .frame(minHeight: rows, alignment: .top).rise(1)
            WeekFoot(week: week, theme: low, open: days, closes: days && (app.trainWeekOpen || app.shownDay != app.day.today || !app.trainSwap.isEmpty)) {
                Haptics.play(.tap)
                withAnimation(Motion.collapse.calm) { app.trainWeekOpen = !days; if days { app.showDay(app.day.today) } }
            }
            .id("train-foot").rise(1)
        }
        .frame(minHeight: tall, alignment: .top)
        // Another day shows what is in it; back on today it is closed again.
        .onChange(of: app.shownDay) {
            app.trainLead = app.shownDay != app.day.today
            if app.trainLead { Task { try? await Task.sleep(for: .milliseconds(60)); toLead(proxy) } }
        }
        .background(alignment: .top) { TrainLines(theme: theme, inset: topInset, width: screen.width, scale: k, numbers: front?.side.count ?? 0, note: front?.note != nil) }
        .background(alignment: .top) { if theme.mode == .white { WashGround(tab: .train).fixedSize().offset(y: -topInset) } }
        .onChange(of: turn, initial: true) { app.washTurn = turn }
        .dynamicTypeSize(.large)
        .overlay(alignment: .top) {
            TabHeader(theme: theme, tab: .train, height: 46, badge: CGPoint(x: gutter + 98, y: 16)) { DateWords(line: s.dateLine, theme: theme) }
        }
    }

    // MARK: the sticky bar, the floating button and the strip

    /// Scrolled past the header, a compact bar with the tab's name.
    @ViewBuilder private func stickyBar(_ theme: Theme, scrolled: CGFloat) -> some View {
        if scrolled > 90 {
            let over = scrolled + topInset + 22 > app.washTurn * 0.92 ? theme.low : theme
            HStack { Text("Train").studio(17, 500).foregroundStyle(over.ink); Spacer() }
                .padding(.horizontal, gutter).frame(height: 44).padding(.top, topInset)
                .background { TrainGroundStrip(mode: theme.mode, height: topInset + 44, screen: screen.height, scrolled: scrolled) }
                .overlay(alignment: .bottom) { Rectangle().fill(over.ink.opacity(0.12)).frame(height: 1) }
                .ignoresSafeArea(edges: .top)
                .transition(.opacity)
        }
    }

    /// Space under the page, so the floating button never covers the last row.
    private var footRoom: CGFloat { 180 }

    /// The floating button with the paper fading in behind it over the tab bar, so the row under it
    /// (Change today's plan) never shows round it.
    @ViewBuilder private func fabLayer(_ theme: Theme, heroButtonY: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            if heroButtonY < topInset + 60 { BottomScrim(theme: theme, height: 110).padding(.bottom, 66).transition(.opacity) }
            fab(theme, heroButtonY: heroButtonY).padding(.bottom, 80)
        }
    }

    /// logFab: once the cards have gone under the top, the button floats bottom right
    /// (Start, Resume, Edit, Log). Held on a planned lift not yet started, it logs the session as
    /// planned.
    @ViewBuilder private func fab(_ theme: Theme, heroButtonY: CGFloat) -> some View {
        let t = app.today
        let show = heroButtonY < topInset + 60
        HStack(alignment: .bottom) {
            Spacer()
            if show {
                let armed = TrainMore.holdArmed(t)
                // .log-fab: 44 high, 20 each side, 12 pt spaced 1.2.
                Text(TrainMore.fabWord(t).uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(Theme.onAcid)
                    .padding(.horizontal, 20).frame(height: 44)
                    .background(Capsule().fill(Theme.acid))
                    .scaleEffect(holding ? 0.94 : 1)
                    .animation(.easeOut(duration: 0.65), value: holding)
                    .contentShape(Capsule())
                    .onTapGesture { app.openLogAnySlot() }
                    .onLongPressGesture(minimumDuration: 0.65, perform: {
                        guard armed else { return }
                        Haptics.play(.thud)
                        logAsPlanned(app.today)
                    }, onPressingChanged: { holding = armed && $0 })
                    .accessibilityLabel(TrainMore.fabWord(t))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(armed ? "Hold to log as planned" : "")
                    .accessibilityActions {
                        if armed { Button("Log as planned") { Haptics.play(.thud); logAsPlanned(app.today) } }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .padding(.horizontal, gutter)
        .animation(Motion.collapse.animation, value: show)
    }

    /// logTodayAsPlanned: the sheet opened silently on today's session and saved as it stands
    /// (Save logs an untouched lift as planned).
    private func logAsPlanned(_ on: Today) {
        guard TrainMore.holdArmed(on) else { return }
        let was: String? = app.trainType
        var t = Today(day: app.day, records: app.records, content: app.content, sessionType: on.sessionType, slot: on.slot)
        t.charge = app.chargeNow; t.readiness = app.srNow; t.learned = app.learned
        let s = LogSheet(t)
        let sr = app.readings.sr
        let writes = s.saveRecords(nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(), morningScore: sr.available ? sr.shown : nil)
        // Undo puts back what each key held before (training:, logging: and the rest the save wrote).
        let before: [(key: String, value: JSONValue?)] = writes.map { w in (key: w.key, value: app.records[w.key]) }
        app.write(writes)
        app.trainAfterSave("strength")
        app.showToast("Logged as planned", undo: { [app] in app.write(before); app.trainType = was })
    }

    // MARK: the rows under the session

    /// The card on top of the stack, the change made to today, Warm-up, Cooldown and
    /// Change today's plan (the Studio rows).
    @ViewBuilder private func trainRows(_ theme: Theme) -> some View {
        // The three rows read the log sheet and the planner: worked out once per records version.
        let rows = app.trainRows(peek: peek)
        let prompts = app.trainPrompts(peek: peek)
        VStack(alignment: .leading, spacing: 0) {
            if let w = prompts.watch { watchCard(w, theme).padding(.bottom, 30) }
            if let c = topCard { card(c, theme).padding(.bottom, 30) }
            if let d = prompts.test { testCard(d, theme).padding(.bottom, 30) }
            if let a = rows[0] {
                // Made easy since: undoing the trim would undo half of that too.
                if a.canUndo, EaseOff.spell(day: app.day, records: app.records) == nil {
                    Button {
                        if let r = a.undoRule { app.write(AutoAdjust.undo(r, date: app.day.today, records: app.records)) }
                        else { app.write(TrainMore.revertAdjustment(today: app.day.today, records: app.records)) }
                        app.showToast("Back to as planned")
                    } label: { adjustRow(a, theme) }
                    .buttonStyle(.studio)
                    .accessibilityHint("Back to as planned")
                } else { adjustRow(a, theme).accessibilityElement(children: .combine) }
            }
            if app.today.sessionType != "cardio", let w = rows[1] { stageRow(w, theme) { app.openLog(); app.logStage = .warmup } }
            if app.today.sessionType != "cardio", let c = rows[2] { stageRow(c, theme) { app.openLog(); app.logStage = .cooldown } }
        }
        .padding(.horizontal, gutter)
        .padding(.top, 24)
        .id("train-rows")
    }

    /// The card on top of the stack, without the reviews closed with Done.
    private var topCard: TrainMore.Card? {
        stackCards.first { !($0.isReview && doneReviews.contains(reviewKey($0))) }
    }
    private func reviewKey(_ c: TrainMore.Card) -> String { Day.weekStart(app.day.today) + "|" + c.title }
    private func closeReview(_ c: TrainMore.Card) {
        withAnimation(Motion.sheetOut.animation) { _ = doneReviews.insert(reviewKey(c)) }
        // This week's and last week's are all that can come back.
        UserDefaults.standard.set(Array(doneReviews.sorted().suffix(12)), forKey: "train:doneReviews")
    }

    /// The change made to today: a callout with the thin left rule, as every note in the app.
    private func adjustRow(_ a: TrainMore.Row, _ theme: Theme) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(a.title).studio(16, 500)
                Text(Dose.tidy(a.sub)).studio(13, 500).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            // The row's action, said as one.
            if a.canUndo { LinkLabel("Undo") }
        }
        .foregroundStyle(theme.ink)
        .padding(.vertical, 6).frame(minHeight: 44)
        .calloutRule(theme)
        .contentShape(Rectangle())
    }

    private func stageRow(_ r: TrainMore.Row, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title).studio(16, 500)
                    Text(Dose.tidy(r.sub)).studio(13, 500)
                }
                Spacer()
                if !r.meta.isEmpty {
                    Text(r.meta).studio(13, 500).padding(.horizontal, 12).lineBox(28)
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1))
                }
                RowChevron(theme: theme)
            }
            .foregroundStyle(theme.ink).lineBox(60).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([r.title, r.sub, r.meta].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    /// The recommendation card (renderRecCard, Studio): a rule, the title big, its reasons, Accept and Dismiss.
    private func card(_ c: TrainMore.Card, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(Words.stored(c.title)).studio(30, 300, tracking: -1.2).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
            ForEach(Array(TrainMore.shownLines(c).enumerated()), id: \.offset) { _, sg in
                Text(Self.bolded(sg)).studio(17, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            if c.profileLink {
                // "These limits are yours": Change it opens the effort setting.
                Button { app.settingsPath = ["push"]; app.settingsShortcut = true; app.settingsOpen = true } label: {
                    LinkLabel("Change it").foregroundStyle(theme.ink)
                }
                .buttonStyle(.studio).padding(.top, 6)
            }
            HStack(spacing: 10) {
                if c.isReview {
                    // A report is not a recommendation: Done closes it and keeps nothing.
                    PillButton(title: "Done", theme: theme, size: .compact) { closeReview(c) }
                } else {
                PillButton(title: Self.yesWord(c.type), theme: theme, size: .compact) { decide(c, accepted: true) }
                Button { decide(c, accepted: false) } label: {
                    Text(Self.noWord(c.type).uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                        .padding(.horizontal, 22).frame(height: 38)
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1)).tapArea(3)
                }
                .buttonStyle(.studio)
                }
            }
            .padding(.top, 16)
        }
    }

    /// A card's two buttons say what they do: the injury check opens the check; a break asks if you were ill.
    static func yesWord(_ type: String) -> String { TrainMore.cardButtons(type).yes }
    static func noWord(_ type: String) -> String { TrainMore.cardButtons(type).no }

    // MARK: the watch card and the test-due card (AppCore TrainPrompts)

    /// The recommendation card's look with a small kicker over the title: a rule, the kicker, the
    /// title big, its lines, a black pill and an outlined one.
    private func promptCard(kicker: String, title: String, lines: [String], primary: String, secondary: String,
                            _ theme: Theme, onPrimary: @escaping () -> Void, onSecondary: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(kicker.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).opacity(0.6).padding(.top, 16)
            Text(title).studio(30, 300, tracking: -1.2).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                Text(Dose.tidy(l)).studio(17, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            HStack(spacing: 10) {
                PillButton(title: primary, theme: theme, size: .compact, action: onPrimary)
                Button(action: onSecondary) {
                    Text(secondary.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                        .padding(.horizontal, 22).frame(height: 38)
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1)).tapArea(3)
                }
                .buttonStyle(.studio)
            }
            .padding(.top, 16)
        }
    }

    /// A strength workout from the watch on a lift day not logged: Confirm opens the log sheet on
    /// that session with every set ticked and the workout linked; Not this hides it.
    private func watchCard(_ w: WatchMatch, _ theme: Theme) -> some View {
        promptCard(kicker: w.kicker, title: w.title, lines: [w.detail, w.body].filter { !$0.isEmpty },
                   primary: "Confirm session", secondary: "Not this", theme, onPrimary: {
            app.write([w.confirm()])
            app.openLog(date: app.day.today, slot: w.slot)
            app.logStage = .lifts
        }, onSecondary: {
            let before: [RecordWrite] = [(key: WatchMatch.skipKey, value: app.records[WatchMatch.skipKey])]
            app.write([w.dismiss(records: app.records)])
            app.showToast("Not matched", undo: { app.write(before) })
        })
    }

    /// Near the end of a block: the test to do. Add puts it on the next lift day; Later waits for
    /// the next block. The mobility test opens straight away.
    private func testCard(_ d: TestDue, _ theme: Theme) -> some View {
        promptCard(kicker: d.kicker, title: d.title, lines: [d.body], primary: d.button, secondary: "Later", theme, onPrimary: {
            guard d.kind == .lift else { retesting = true; return }
            let w = d.add(records: app.records, content: app.content)
            guard !w.isEmpty else { return }
            let before: [RecordWrite] = w.map { (key: $0.key, value: app.records[$0.key]) }
            app.write(w)
            app.showToast(d.button.replacingOccurrences(of: "Add to", with: "Added to"), undo: { app.write(before) })
        }, onSecondary: {
            let before: [RecordWrite] = [(key: TestDue.laterKey, value: app.records[TestDue.laterKey])]
            app.write([d.later()])
            app.showToast("Back next block", undo: { app.write(before) })
        })
    }

    /// The coach sent a plan or changes: answered here, no trip to Settings. A plan: Accept puts it
    /// in (with Undo), Not now hides the card. A change: Accept or Turn down, one card per change.
    /// "See it all" opens Settings › Phone and watch › Coach for the whole plan.
    @ViewBuilder private func coachCard(_ theme: Theme) -> some View {
        if let c = coachCardWords {
            let plan = app.coach.planCardShown ? app.coach.pendingPlan : nil
            let change = plan == nil ? coachFirst : nil
            VStack(alignment: .leading, spacing: 0) {
                if let plan {
                    promptCard(kicker: "Coach", title: c.title, lines: [c.line] + Array(PersonalSync.preview(plan, previous: app.coach.acceptedPlan, day: app.day, records: app.records, content: app.content).prefix(4)),
                               primary: "Accept", secondary: "Not now", theme,
                               onPrimary: { app.coachAcceptPlan() }, onSecondary: { app.coachSnooze() })
                } else if let change, change.bad == nil {
                    promptCard(kicker: "Coach", title: change.title, lines: ([change.note] + Array(change.lines.prefix(3))).filter { !$0.isEmpty },
                               primary: "Accept", secondary: "Turn down", theme,
                               onPrimary: { coachAnswer(accept: true) }, onSecondary: { coachAnswer(accept: false) })
                } else {
                    promptCard(kicker: "Coach", title: c.title, lines: [c.line], primary: "Review", secondary: "Not now", theme,
                               onPrimary: { openCoach() }, onSecondary: { app.coachSnooze() })
                }
                if plan != nil || (change != nil && change?.bad == nil) {
                    Button { openCoach() } label: { LinkLabel("See it all").foregroundStyle(theme.ink) }
                        .buttonStyle(.studio).padding(.top, 12)
                }
            }
            .padding(.horizontal, gutter)
            .padding(.top, 30)
        }
    }
    private func openCoach() {
        app.settingsPath = ["coach"]; app.settingsShortcut = true
        app.settingsOpen = true
    }
    private func coachBuilt(_ row: JSONObject) -> CoachChange.Change {
        CoachChange.build(row, records: app.records, today: app.day.today, nowMs: (Date().timeIntervalSince1970 * 1000).rounded(), content: app.content)
    }
    /// The change the card shows: the first that can be applied (one that cannot is answered on the Coach page).
    private var coachFirst: CoachChange.Change? {
        let all = app.coach.pendingChanges.map(coachBuilt)
        return all.first { $0.bad == nil } ?? all.first
    }
    /// Built again at the tap, so the writes carry the time of the tap.
    private func coachAnswer(accept: Bool) {
        guard let c = coachFirst else { return }
        Task { await app.coachAnswer(c, accept: accept) }
    }
    private var coachCardWords: (title: String, line: String)? {
        if app.coachCardHidden && !app.coach.planCardShown { return nil }
        return CoachSync.card(app.coach)
    }

    /// logRecDecision: the answer kept for today, with Undo; accepting the injury check opens it.
    private func decide(_ c: TrainMore.Card, accepted: Bool) {
        // The check answers its card when it is saved, not when it is opened.
        if accepted && c.type == "injury_check" { app.injuryCard = c; app.trainSheet = .injuryCheck; return }
        let w = TrainMore.decide(c, accepted: accepted, today: app.day.today, nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(),
                                 sessionType: app.today.sessionType, records: app.records, content: app.content, on: app.today)
        // Undo puts back everything the answer wrote.
        let before: [RecordWrite] = w.map { (key: $0.key, value: app.records[$0.key]) }
        app.write(w)
        let changed: Bool = w.contains { $0.key.hasPrefix("weekplan:") }
        app.showToast(TrainMore.decidedToast(c, accepted: accepted, changed: changed), undo: { app.write(before) })
        if accepted && c.type == "mobility_retest" { retesting = true }
    }

    /// The card's <b> runs, bold.
    static func bolded(_ s: String) -> AttributedString {
        guard s.contains("<b>") else { return AttributedString(s) }
        var out = AttributedString()
        for (i, part) in s.components(separatedBy: "<b>").enumerated() {
            if i == 0 { out += AttributedString(part); continue }
            let bits = part.components(separatedBy: "</b>")
            var b = AttributedString(bits[0]); b.inlinePresentationIntent = .stronglyEmphasized
            out += b
            out += AttributedString(bits.dropFirst().joined(separator: "</b>"))
        }
        return out
    }

    /// The stack, and autoApplyAdvice: once today's check-in is in, the app makes the changes it
    /// can make itself and says so in the toast with Undo.
    private func buildStack() async {
        // The swipe's peek only shows the last stack; one already built for these records stands.
        guard !peek, app.stackKey != stackKey else { return }
        guard Onboarding.isSetUp(app.records) else { app.stackCards = []; return }
        let t = app.today, key = stackKey
        let r = await Task.detached(priority: .userInitiated) { TrainMore.stackAndAuto(t) }.value
        if Task.isCancelled { return }
        app.stackCards = r.cards
        app.stackKey = key
        guard !r.writes.isEmpty else { return }
        app.write(r.writes)
        // The App Store pictures go without the note over the card.
        guard let first = r.fresh.first, !UserDefaults.standard.bool(forKey: "PMStore") else { return }
        let fresh = r.fresh
        app.showToast(Words.stored(first.notice) + (fresh.count > 1 ? " +\(fresh.count - 1)" : ""), undo: {
            for f in fresh { app.write(AutoAdjust.undo(f.rule, date: f.date, records: app.records)) }
            app.showToast("Back to as planned")
        }, long: true)
    }
    private var stackKey: String {
        "\(app.recordsVersion)|\(app.day.today)|\(app.srNow?.shown ?? -1)|\(app.chargeNow ?? -1)|\(app.trainType ?? "")"
    }

    /// Back after three weeks or more with a lift planned (AppCore WelcomeBack): how long it has been
    /// and what the break rule does about it. Start lighter opens the session at the weights the rule
    /// gives; As planned opens it at the ones from before the break, for this session only.
    private func welcome(_ w: WelcomeBack, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(w.label + " \u{00B7} " + w.figure).studio(13, 500).foregroundStyle(theme.ink.opacity(0.72))
            Text(w.line).studio(17, 400, tracking: -0.3).foregroundStyle(theme.ink).lineLimit(3).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            HStack(spacing: 8) {
                acid(w.started ? "Resume" : "Start lighter") { if w.started { app.openLog() } else { startBack(w, asPlanned: false) } }
                    .accessibilityHint(w.started ? "" : "Starts at the lighter weights")
                if !w.started {
                    OutlinePill(title: "As planned", theme: theme, armed: w.asBefore) { startBack(w, asPlanned: true) }
                        .accessibilityHint("Starts at the weights from before the break")
                }
                Spacer(minLength: 0)
                AddRound(theme: theme) { app.trainSheet = .add }
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GeometryReader { g in Color.clear.preference(key: HeroButtonKey.self, value: g.frame(in: .global).maxY) })
    }
    private func acid(_ title: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(title.uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(Theme.onAcid).fixedSize()
                .padding(.horizontal, 24).frame(height: 44).background(Capsule().fill(Theme.acid))
        }
        .buttonStyle(.studioPill).accessibilityLabel(title)
    }
    private func startBack(_ w: WelcomeBack, asPlanned: Bool) {
        let writes = w.choose(asPlanned: asPlanned, records: app.records)
        if !writes.isEmpty { app.write(writes) }
        app.openLog()
    }

    // MARK: Bedtime

    /// renderBedtimeNote: from 19:00 before a hard day, the bedtime, the forecast, the reasoning
    /// and the offer to be reminded.
    @ViewBuilder private func bedtimeNote(_ theme: Theme) -> some View {
        if let a = app.bedtime {
            TimelineView(.everyMinute) { ctx in
                if let n = BedtimeNote(a, day: app.day, nowMs: ctx.date.timeIntervalSince1970 * 1000, records: app.records) {
                    VStack(alignment: .leading, spacing: 0) {
                        Rule(theme: theme)
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(n.time).studio(24, 300, tracking: -0.5).foregroundStyle(theme.ink)
                            if let f = n.forecast { Text(f).studio(13, 500).foregroundStyle(theme.ink.opacity(0.6)) }
                        }
                        .padding(.top, 16)
                        Text(n.text).studio(15, 400).foregroundStyle(theme.ink.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                        // And what that night buys tomorrow (chargeAdjustFor at the forecast).
                        if let next = TrainMore.bedtimeNext(kind: a.kind, pred: a.pred, learned: app.learned) {
                            Text(next).studio(15, 500).foregroundStyle(theme.ink)
                                .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                        }
                        if let at = n.remindAt {
                            Button {
                                Task { app.showToast(await Reminders.shared.turnOnBedtime(app).replacingOccurrences(of: "Reminder set,", with: "Reminder set for \(at),")) }
                            } label: {
                                Text("Remind me at \(at)".uppercased()).kicker().foregroundStyle(theme.ink)
                                    .padding(.horizontal, 18).frame(height: 40)
                                    .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1))
                                    .tapArea(2)
                            }
                            .buttonStyle(.studio)
                            .padding(.top, 14)
                        }
                    }
                    .padding(.horizontal, gutter)
                    .padding(.top, 30)
                }
            }
        }
    }

    /// A day of the week as VoiceOver says it: "Tue, today, Full body planned, score 82".
    static func spokenDay(_ d: TrainWeek.Day, _ on: [TrainWeek.Session], off: Bool) -> String {
        var parts = [d.name.capitalized]
        if d.today { parts.append("today") }
        if on.isEmpty { parts.append(off ? "day off" : "rest") }
        for c in on { parts.append(c.title + (c.state == .done ? " done" : c.state == .missed ? " missed" : " planned")) }
        if let sc = d.score { parts.append("score \(sc)") }
        return parts.joined(separator: ", ")
    }

}

/// One line of ticks under a big number: a tall tick starts each part, ink up to what is done.
struct TickLine: View {
    let theme: Theme
    let tall: [Bool]
    let on: [Bool]
    var left: String? = nil
    var right: String? = nil
    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(tall.enumerated()), id: \.offset) { i, t in
                    if i > 0 { Spacer(minLength: 0) }
                    Rectangle().fill(theme.ink).frame(width: 1.5, height: t ? 22 : 12).opacity(on[i] ? 1 : 0.22)
                }
            }
            .frame(height: 22)
            if left != nil || right != nil {
                HStack {
                    Text((left ?? "").uppercased()); Spacer(); Text((right ?? "").uppercased())
                }
                .studio11dim(theme)
            }
        }
    }
}

extension View {
    func studio11dim(_ theme: Theme) -> some View {
        self.font(Inter.font(11, 500)).tracking(1.32).foregroundStyle(theme.dim)
    }
}

@Observable final class TrainScrollState {
    var y: CGFloat = 0
    var heroY: CGFloat = 1000
}
/// Reads the scroll state in its own body, so only it redraws as the page scrolls.
private struct ScrollGated<C: View>: View {
    let sc: TrainScrollState
    @ViewBuilder let content: (TrainScrollState) -> C
    var body: some View { content(sc) }
}

/// The scroll view's own offset where the system gives it (iOS 18); iOS 17 has the content's frame above.
private struct TrainScrollOffset: ViewModifier {
    let set: (CGFloat) -> Void
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in set(y) }
        } else { content }
    }
}
extension View {
    fileprivate func trainScrollOffset(_ set: @escaping (CGFloat) -> Void) -> some View { modifier(TrainScrollOffset(set: set)) }
}
struct HeroButtonKey: PreferenceKey {
    static var defaultValue: CGFloat = 1000
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = min(value, nextValue()) }
}
