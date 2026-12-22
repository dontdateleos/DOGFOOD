import SwiftUI
import AppCore
import Engine
import StoreCore

/* Train: the old app's Workouts tab, Today view. The session card on the band (what today is,
   whether it is under way, the one button), the session-type pills, and the planned lifts
   with the weight the progression aims for. Layout and copy from the current app's Studio
   look (stSessHero, previewWorkout), measured off its screenshots at 390 pt wide. */
struct TrainView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    /// How far the page has scrolled, and where the hero's button is: the sticky bar and the
    /// floating button read them.
    /// Kept in an object read only by the bar and the button, so scrolling redraws those two and
    /// not the page (which builds the log sheet and the cards).
    @State private var sc = TrainScrollState()
    @State private var holding = false
    @State private var dragDay: String? = nil
    /// Week and block reviews closed with Done (the web's queue index: they come back on the next build).
    @State private var doneReviews: Set<String> = []
    @State private var retesting = false
    /// The card stack, built off the main thread once per change to the records (it reads the whole
    /// history). Kept on the app, so coming back to Train shows it at once.
    private var stackCards: [TrainMore.Card] { app.stackCards }

    @Environment(\.dynamicTypeSize) private var textSize
    private var firstRun: Bool { !Onboarding.isSetUp(app.records) }

    var body: some View {
        let theme = app.theme, on = theme.on(.train)
        let s = TrainScreen(app.today)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Set-up first: no settings, no Today / Week and no tab bar until it is done (RootView).
                if firstRun {
                    TabHeader(theme: on, tab: .train, settings: false, height: 58) {
                        LogoMark().fill(on.ink).frame(width: 29, height: 24).offset(x: -2, y: -5).accessibilityHidden(true)
                    }
                    OnboardingPanel()
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        TabHeader(theme: on, tab: .train) { dateWords(s.dateLine, on) }
                        if app.trainWeek { weekHero(app.trainWeekModel, on).rise(1) } else { hero(s, on).rise(1) }
                    }
                    .tabTop(theme, .train, inset: topInset)
                    if app.trainWeek { weekView(app.trainWeekModel, theme) } else {
                if textSize.isAccessibilitySize { typePills(s, theme).padding(.top, BandMetrics.gap).rise(2) }
                else { TodayCards(cards: app.todayCards, type: s.sessionType, theme: theme).padding(.top, BandMetrics.gap - 8).background(buttonFoot).rise(2) }
                if s.sessionType == "run" || s.sessionType == "cardio" { cardioChips(s, theme).padding(.top, 12) }
                coachCard(theme)
                bedtimeNote(theme)
                if let h = s.heading, textSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        Rule(theme: theme)
                        Text(h.uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(theme.ink).padding(.top, 14)
                        VStack(spacing: 0) {
                            ForEach(Array(s.rows.enumerated()), id: \.offset) { i, r in
                                if i > 0 { Rule(theme: theme) }
                                // A lift's row opens How to (li[data-howto]).
                                Button { app.sheet = .howTo(r.name) } label: { row(r, theme).contentShape(Rectangle()) }
                                    .buttonStyle(.studio)
                                    .accessibilityLabel("\(r.name), \(r.dose)" + (r.sub.map { ", " + $0 } ?? ""))
                                    .accessibilityHint("Opens how to do it")
                            }
                        }
                        .padding(.top, 3.5)
                    }
                    .padding(.horizontal, gutter)
                    .padding(.top, 14)
                    .rise(3)
                }
                trainRows(theme).rise(4)
                logStrip(theme)
                    }
                }
                // The strip sits on the floating button's line once the page is at its end (.log-strip runs to the foot);
                // without it, room for the floating button under the last row.
                Spacer(minLength: footRoom)
            }
            .padding(.top, topInset)
            // The page's place in the scroll, on every change (scrollTo included), for the sticky bar.
            .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .named("trainScroll")).minY } action: { sc.y = $0 }
        }
        .task(id: "\(stackKey)|\(peek)") { await buildStack() }
        .fullScreenCover(isPresented: $retesting) { MobilityAssessmentView { retesting = false }.keyboardDone().environment(app) }
        .task {
            #if DEBUG
            // -PMScreen trainrows: the card on top of the stack near the top of the screen.
            guard app.trainScrollDemo else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            proxy.scrollTo("train-rows", anchor: UnitPoint(x: 0.5, y: 0.18))
            #endif
        }
        }
        .coordinateSpace(name: "trainScroll")
        .trainScrollOffset { sc.y = $0 }
        .onPreferenceChange(HeroButtonKey.self) { sc.heroY = $0 }
        .scrollIndicators(.hidden).contourScroll()
            // Pull down: Apple Health, the coach and the backup checked now.
            .refreshable { await NativeBridge.pullRefresh(app) }
        // Set-up is all on the band (darkened in Black).
        .background(firstRun ? theme.band(.train) : theme.paper)
        .overlay(alignment: .bottom) { if firstRun { Colophon(theme: on).padding(.bottom, 40) } }
        .overlay(alignment: .top) { if !firstRun { ScrollGated(sc: sc) { stickyBar(theme, scrolled: $0.y) } } }
        .overlay(alignment: .bottom) { if !firstRun && !app.trainWeek { ScrollGated(sc: sc) { fabLayer(theme, heroButtonY: $0.heroY) } } }
    }

    // MARK: the sticky bar, the floating button and the strip

    /// Scrolled past the header, the tab's band stays as a compact bar with its name.
    @ViewBuilder private func stickyBar(_ theme: Theme, scrolled: CGFloat) -> some View {
        if scrolled > 90 {
            HStack { Text("Train").studio(17, 500).foregroundStyle(theme.on(.train).ink); Spacer() }
                .padding(.horizontal, gutter).padding(.top, topInset).frame(height: topInset + 44, alignment: .bottom).padding(.bottom, 0)
                .background(theme.band(.train).ignoresSafeArea(edges: .top))  // the darkened band in Black, as the page band
                .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.12)).frame(height: 1) }
                .ignoresSafeArea(edges: .top)
                .transition(.opacity)
        }
    }

    /// Space under the page: the strip's line, or enough that the floating button never covers the last row.
    private var footRoom: CGFloat { TrainMore.strip(app.today) != nil ? 68 : 180 }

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
                Text(TrainMore.fabWord(t).uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(theme.paper)
                    .padding(.horizontal, 20).frame(height: 44)
                    .background(Capsule().fill(theme.ink))
                    .scaleEffect(holding ? 0.94 : 1)
                    .animation(.easeOut(duration: 0.65), value: holding)
                    .contentShape(Capsule())
                    .onTapGesture { app.openLogAnySlot() }
                    .onLongPressGesture(minimumDuration: 0.65, perform: {
                        guard armed else { return }
                        Haptics.play(.thud)
                        logAsPlanned()
                    }, onPressingChanged: { holding = armed && $0 })
                    .accessibilityLabel(TrainMore.fabWord(t))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(armed ? "Hold to log as planned" : "")
                    .accessibilityActions {
                        if armed { Button("Log as planned") { Haptics.play(.thud); logAsPlanned() } }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .padding(.horizontal, gutter)
        .animation(Motion.collapse.animation, value: show)
    }

    /// The strip past the end of Today: a tap or a pull up opens the log sheet.
    @ViewBuilder private func logStrip(_ theme: Theme) -> some View {
        if let strip = TrainMore.strip(app.today) {
            // On the left, clear of the floating button on the same line (.log-strip-word).
            Text(strip.uppercased()).kicker().foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading).contentShape(Rectangle())
                .onTapGesture { app.openLogAnySlot() }
                .accessibilityLabel(strip).accessibilityAddTraits(.isButton)
                // Alongside the scroll (never instead of it): a pull up past the end opens the log; a
                // drag down from here just scrolls back up.
                .simultaneousGesture(DragGesture(minimumDistance: 10).onEnded { g in if g.translation.height < -46 { Haptics.play(.thud); app.openLogAnySlot() } })
                .padding(.horizontal, gutter).padding(.top, 40)
        }
    }

    /// logTodayAsPlanned: the sheet opened silently on today's session and saved as it stands
    /// (Save logs an untouched lift as planned).
    private func logAsPlanned() {
        // logTodayAsPlanned opens todaysBlockAnySlot's session, which is the lift Hold is armed on.
        guard let slot = TrainMore.fabTarget(app.today)?.slot else { return }
        var t = Today(day: app.day, records: app.records, content: app.content, sessionType: app.trainType, slot: slot)
        t.charge = app.chargeNow; t.readiness = app.srNow; t.learned = app.learned
        let s = LogSheet(t)
        let sr = app.readings.sr
        let writes = s.saveRecords(nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(), morningScore: sr.available ? sr.shown : nil)
        // Undo puts back what each key held before (training:, logging: and the rest the save wrote).
        let before: [(key: String, value: JSONValue?)] = writes.map { w in (key: w.key, value: app.records[w.key]) }
        app.write(writes)
        app.showToast("Logged as planned", undo: { [app] in app.write(before) })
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
            if let c = stackCards.first(where: { !($0.isReview && doneReviews.contains($0.title)) }) { card(c, theme).padding(.bottom, 30) }
            if let d = prompts.test { testCard(d, theme).padding(.bottom, 30) }
            if let a = rows[0] {
                Button {
                    if let r = a.undoRule { app.write(AutoAdjust.undo(r, date: app.day.today, records: app.records)) }
                    else { app.write(TrainMore.revertAdjustment(today: app.day.today)) }
                    app.showToast("Back to as planned")
                } label: {
                    // A callout with the thin left rule, as every note in the app.
                    HStack(spacing: 14) {
                        Image(systemName: "bolt.fill").font(.system(size: 18)).frame(width: 22).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.title).studio(16, 500)
                            Text(Dose.tidy(a.sub)).studio(13, 500).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        // The row's action, said as one.
                        LinkLabel("Undo")
                    }
                    .foregroundStyle(theme.ink)
                    .padding(.vertical, 6).frame(minHeight: 44)
                    .calloutRule(theme)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityHint("Back to as planned")
            }
            if app.today.sessionType != "cardio", let w = rows[1] { stageRow(w, icon: "bolt.fill", theme) { app.logStage = .warmup; app.logOpen = true } }
            if app.today.sessionType != "cardio", let c = rows[2] { stageRow(c, icon: "heart.fill", theme) { app.logStage = .cooldown; app.logOpen = true } }
            Rule(theme: theme)
            Button { app.trainSheet = .dayOptions(app.day.today) } label: {
                HStack(spacing: 22) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .semibold)).frame(width: 26).accessibilityHidden(true)
                    Text("Change today\u{2019}s plan").studio(16, 500)
                    Spacer()
                    RowChevron(theme: theme)
                }
                .foregroundStyle(theme.ink).lineBox(60).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
        }
        .padding(.horizontal, gutter)
        .padding(.top, 36)
        .id("train-rows")
    }

    private func stageRow(_ r: TrainMore.Row, icon: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 22) {
                Image(systemName: icon).font(.system(size: 18)).frame(width: 26)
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
                Button { app.tab = .build; app.settingsOpen = true; app.settingsPath = ["push"] } label: {
                    LinkLabel("Change it").foregroundStyle(theme.ink)
                }
                .buttonStyle(.studio).padding(.top, 6)
            }
            HStack(spacing: 10) {
                if c.isReview {
                    // A report is not a recommendation: Done closes it and keeps nothing.
                    PillButton(title: "Done", theme: theme, size: .compact) { withAnimation(Motion.sheetOut.animation) { _ = doneReviews.insert(c.title) } }
                } else {
                PillButton(title: Self.yesWord(c.type), theme: theme, size: .compact) { decide(c, accepted: true) }
                Button { decide(c, accepted: false) } label: {
                    Text(Self.noWord(c.type).uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                        .padding(.horizontal, 22).frame(height: 38)
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1)).contentShape(Capsule())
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
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1)).contentShape(Capsule())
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
    /// "See it all" opens Settings › Coach for the whole plan.
    @ViewBuilder private func coachCard(_ theme: Theme) -> some View {
        if let c = coachCardWords {
            let plan = app.coach.planCardShown ? app.coach.pendingPlan : nil
            let change = plan == nil ? app.coach.pendingChanges.first.map(coachBuilt) : nil
            VStack(alignment: .leading, spacing: 0) {
                if let plan {
                    promptCard(kicker: "Coach", title: c.title, lines: [c.line] + Array(PersonalSync.summary(plan, today: app.day.today).prefix(3)),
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
        app.settingsPath = ["coach"]
        app.settingsOpen = true
    }
    private func coachBuilt(_ row: JSONObject) -> CoachChange.Change {
        CoachChange.build(row, records: app.records, today: app.day.today, nowMs: (Date().timeIntervalSince1970 * 1000).rounded())
    }
    /// Built again at the tap, so the writes carry the time of the tap.
    private func coachAnswer(accept: Bool) {
        guard let row = app.coach.pendingChanges.first else { return }
        let c = coachBuilt(row)
        Task { await app.coachAnswer(c, accept: accept) }
    }
    private var coachCardWords: (title: String, line: String)? {
        if app.coachCardHidden && !app.coach.planCardShown { return nil }
        return CoachSync.card(app.coach)
    }

    /// logRecDecision: the answer kept for today, with Undo; accepting the injury check opens it.
    private func decide(_ c: TrainMore.Card, accepted: Bool) {
        let w = TrainMore.decide(c, accepted: accepted, today: app.day.today, nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(),
                                 sessionType: app.today.sessionType, records: app.records, content: app.content)
        // Undo takes back the answer and the day's adjustment, as the web's does; a return reason
        // or a deload it marked stays.
        let before: [RecordWrite] = w.filter { $0.key.hasPrefix("rec:") || $0.key.hasPrefix("todayAdjustment:") }.map { (key: $0.key, value: app.records[$0.key]) }
        app.write(w)
        app.showToast(accepted ? "Accepted" : "Dismissed", undo: { app.write(before) })
        if accepted && c.type == "injury_check" { app.trainSheet = .injuryCheck }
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
        guard let first = r.fresh.first else { return }
        let fresh = r.fresh
        app.showToast(Words.stored(first.notice) + (fresh.count > 1 ? " +\(fresh.count - 1)" : ""), undo: {
            for f in fresh { app.write(AutoAdjust.undo(f.rule, date: f.date, records: app.records)) }
            app.showToast("Back to as planned")
        }, long: true)
    }
    private var stackKey: String {
        "\(app.recordsVersion)|\(app.day.today)|\(app.srNow?.shown ?? -1)|\(app.chargeNow ?? -1)|\(app.trainType ?? "")"
    }

    /// The session on the band: its name, how long and how much (or where it stands), and the ways in.
    private func hero(_ s: TrainScreen, _ theme: Theme) -> some View {
        let planned = TrainMore.holdArmed(app.today), lifts = s.sessionType == "strength"
        let pad: CGFloat = planned && lifts ? 18 : 22
        return BandHero(theme: theme, label: s.label, figure: s.title, words: true, logo: true, week: weekOn, line: heroSays(s), spoken: s.label + ", " + s.title) {
            // The card starts the session; the largest text sizes have no cards.
            if textSize.isAccessibilitySize {
                PillButton(title: s.button, theme: theme, pad: pad) {
                    if let n = TrainMore.bothTakenNote(app.today) { app.showToast(n) }
                    app.openLog()
                }
                .background(buttonFoot)
            }
            // A planned lift not yet started logs as planned in one tap (the floating button's hold does the same).
            if planned {
                OutlinePill(title: "As planned", theme: theme, pad: pad) {
                    Haptics.play(.thud)
                    logAsPlanned()
                }
                .accessibilityLabel("Log as planned")
            }
            // Lifts written down, not ticked off one by one.
            if lifts {
                OutlinePill(title: "Quick log", theme: theme, pad: pad) { app.trainSheet = .quickLog }
            }
        }
    }

    /// "Wednesday 17 Jun" as "Wed" and, softer, "17 Jun".
    private func dateWords(_ line: String, _ theme: Theme) -> some View {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        return HStack(spacing: 8) {
            Text(String((parts.first ?? "").prefix(3))).studio(13, 500, tracking: 0.13)
            Text(parts.count > 1 ? parts[1] : "").studio(13, 500, tracking: 0.13).opacity(0.72)
        }
        .frame(height: 15.6).foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore).accessibilityLabel(line)
    }

    /// How far down what starts the session ends: the floating button shows once it has scrolled away.
    private var buttonFoot: some View {
        GeometryReader { g in Color.clear.preference(key: HeroButtonKey.self, value: g.frame(in: .global).maxY) }
    }

    private var weekOn: Binding<Bool> { Binding(get: { app.trainWeek }, set: { app.trainWeek = $0 }) }

    /// Under way, how far in ("4 of 13 sets done."); else the session's line.
    private func heroSays(_ s: TrainScreen) -> String {
        if s.sessionType == "strength", s.state == .inProgress, let p = app.todayCards.first(where: { $0.kind == "strength" })?.progress { return p }
        // One card of three with nothing on it is not a day with nothing planned.
        if s.state == .empty { return "Nothing planned. Log one and it counts." }
        return Self.heroLine(s)
    }

    /// "About 45 min. 6 exercises, 15 sets." before it starts; else the screen's own line.
    static func heroLine(_ s: TrainScreen) -> String {
        if let c = s.caption { return c }
        var parts: [String] = []
        if let m = s.bigMinutes { parts.append("About \(m) min.") }
        if let l = s.line { parts.append(l.left + ", " + l.right + ".") }
        return parts.joined(separator: " ")
    }

    /// The week on the band: sessions done of the ones planned, and the streak.
    private func weekHero(_ w: TrainWeek, _ theme: Theme) -> some View {
        let of = max(w.planned, w.workouts)
        return BandHero(theme: theme, label: "Sessions \u{00B7} this week", figure: "\(w.workouts)", beside: of > 0 ? "/ \(of)" : nil, week: weekOn, line: w.streak,
                        spoken: "\(w.workouts) of \(of) sessions this week") {
            PillButton(title: "Week in review", theme: theme) { app.reviewOpen = true }
        }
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
                                    .contentShape(Capsule())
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

    // MARK: Week

    private func weekView(_ w: TrainWeek, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if w.cards.isEmpty { weekFigures(w, theme).padding(.top, BandMetrics.gap - 25) } else {
                WeekCards(week: w, theme: theme).padding(.top, BandMetrics.gap - 8)
            }

            Text("Tap a day to change it").studio(20, 300, tracking: -0.3).foregroundStyle(theme.ink)
                .padding(.horizontal, gutter).padding(.top, w.cards.isEmpty ? 58 : 34)
            HStack(spacing: 0) {
                ForEach(w.days, id: \.date) { d in
                    VStack(spacing: 10) {
                        Text(d.name).studio(10, 500, tracking: 1.0).foregroundStyle(theme.ink.opacity(d.today ? 1 : 0.7))
                        ZStack {
                            if d.today { Circle().stroke(theme.ink, lineWidth: 1).frame(width: 30, height: 30) }
                            switch d.state {
                            case .done:
                                TickMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14)
                            case .rest where d.kinds.isEmpty:
                                Circle().fill(theme.ink.opacity(0.35)).frame(width: 4, height: 4)
                            default:
                                HStack(spacing: 2) {
                                    ForEach(Array(d.kinds.enumerated()), id: \.offset) { _, k in WeekGlyph(kind: k).frame(width: 12, height: 13) }
                                }
                                .foregroundStyle(theme.ink)
                            }
                        }
                        .frame(height: 30)
                        // The day's Performance score, once a session on it is scored (laid over
                        // the space below, so the strip keeps its height).
                        .overlay(alignment: .bottom) {
                            if let sc = d.score { Text("\(sc)").studio(12, 500).foregroundStyle(theme.ink).fixedSize().offset(y: 22) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .background(RoundedRectangle(cornerRadius: 10).fill(theme.ink.opacity(dragDay == d.date ? 0.08 : 0)))
                    .onTapGesture { app.trainSheet = .dayOptions(d.date) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Self.spokenDay(d))
                    .accessibilityAddTraits(d.today ? [.isButton, .isSelected] : [.isButton])
                    .accessibilityHint("Change this day")
                    .accessibilityAction { app.trainSheet = .dayOptions(d.date) }
                    // Hold a day and drag it onto another: the two trade (moveDayPlan).
                    .draggable(d.date) { Text(d.name).studio(12, 500).padding(10).background(Capsule().fill(theme.paper)) }
                    .dropDestination(for: String.self) { items, _ in
                        guard let from = items.first, from != d.date else { return false }
                        let out = TrainMore.moveDay(from, to: d.date, day: app.day, records: app.records, content: app.content)
                        if out.isError { if !out.message.isEmpty { app.showToast(out.message) }; return false }
                        app.write(out.writes)
                        let undo = out.undo
                        Haptics.play(.thud)
                        app.showToast(out.message, undo: { app.write(LogSheet.restoreWeek(undo, records: app.records)) })
                        return true
                    } isTargeted: { on in if on { dragDay = d.date } else if dragDay == d.date { dragDay = nil } }
                }
            }
            .padding(.horizontal, gutter).padding(.top, 14)

            VStack(spacing: 0) {
                Rule(theme: theme)
                // The week's count opens the week in review (s2-wkstats).
                Button { app.reviewOpen = true } label: {
                    HStack {
                        Text(w.statsLine).studio(20, 500, tracking: -0.4).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        RowChevron(theme: theme)
                    }
                    .foregroundStyle(theme.ink).frame(height: 56).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                Rule(theme: theme)
                Rule(theme: theme).padding(.top, 36)
                Button { app.tab = .build; app.buildPage = .block } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Weekly focus").studio(28, 400, tracking: -1.1)
                            Spacer()
                            RowChevron(theme: theme)
                        }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(w.focusTitle).studio(14, 500)
                                HStack(spacing: 4) {
                                    ForEach(0..<max(w.planned, 1), id: \.self) { q in
                                        Capsule().fill(theme.ink.opacity(q < w.done ? 1 : 0.2)).frame(height: 4)
                                    }
                                }
                            }
                            Text("\(w.done)/\(w.planned)").studio(14, 500)
                        }
                    }
                    .foregroundStyle(theme.ink).padding(.vertical, 14).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Weekly focus, \(w.focusTitle), \(w.done) of \(w.planned) done")
                .accessibilityAddTraits(.isButton)
            }
            .padding(.horizontal, gutter).padding(.top, 40)
            if !w.cards.isEmpty { weekFigures(w, theme).padding(.top, 30) }
        }
    }

    /// The week's sets, the line under them, the streak and the last 14 days as bars.
    private func weekFigures(_ w: TrainWeek, _ theme: Theme) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                Text("TRAINING \u{00B7} THIS WEEK").studio(11, 500, tracking: 1.32)
                if w.isEmpty {
                    Text(EmptyText.trainWeek.title).studio(40, 300, tracking: -1.2).padding(.top, 10)
                    Text(EmptyText.trainWeek.line).studio(14, 500).opacity(0.88).padding(.top, 12)
                } else {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("\(w.sets)").studio(80, 300, tracking: -5).fixedSize()
                        Text("sets").studio(22, 400, tracking: -0.22)
                    }
                    .frame(height: 78).padding(.leading, -4).padding(.top, 7)
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(w.sets) sets this week")
                    Text(w.insight).studio(14, 500).opacity(0.88).padding(.top, 13)
                    Text("SETS \u{00B7} LAST 14 DAYS").studio(11, 500, tracking: 1.32).opacity(0.7).padding(.top, 29)
                    let hi = max(1, w.bars.max() ?? 1), H: CGFloat = 113
                    HStack(alignment: .bottom, spacing: 3.2) {
                        ForEach(w.bars.indices, id: \.self) { i in
                            Rectangle().fill(i == w.bars.count - 1 ? Tab.train.band : theme.ink)
                                .frame(height: max(3, CGFloat(w.bars[i]) / CGFloat(hi) * H))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: H, alignment: .bottom).padding(.top, 11)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sets, last 14 days: " + w.bars.map(String.init).joined(separator: ", ") + ". Today is the last.")
                }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, gutter).padding(.top, 25)
    }

    /// A day on the week strip as VoiceOver says it: "Tue, today, strength planned, score 82".
    static func spokenDay(_ d: TrainWeek.Day) -> String {
        var parts = [d.name.capitalized]
        if d.today { parts.append("today") }
        let kinds = d.kinds.joined(separator: " and ")
        switch d.state {
        case .done: parts.append(kinds.isEmpty ? "done" : kinds + ", done")
        case .rest: parts.append(kinds.isEmpty ? "rest" : kinds + " planned")
        case .now, .plan: parts.append(kinds.isEmpty ? "rest" : kinds + " planned")
        }
        if let sc = d.score { parts.append("score \(sc)") }
        return parts.joined(separator: ", ")
    }

    private func typePills(_ s: TrainScreen, _ theme: Theme) -> some View {
        HStack(spacing: 6) {
            ForEach([("strength", "Strength"), ("run", "Cardio"), ("mobility", "Mobility")], id: \.0) { type, label in
                let on = type == (s.sessionType == "cardio" ? "run" : s.sessionType)
                // todaySessionType: the pills switch what today shows and logs.
                Button { app.trainType = type == "run" ? Cardio.pillType(app.records, today: app.day.today) : type; Haptics.play(.tick) } label: {
                    HStack(spacing: 7) {
                        TypeIcon(type: type).frame(width: 18, height: 18)
                        Text(label).studio(15, 500)
                    }
                    .foregroundStyle(on ? theme.paper : theme.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Capsule().fill(on ? theme.ink : .clear))
                    .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.studio)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.leading, gutter)
    }

    /// Under Cardio: the run first (what the plan trains), then the machines, each opening its
    /// form filled in as last time.
    private func cardioChips(_ s: TrainScreen, _ theme: Theme) -> some View {
        let done = s.sessionType == "cardio" ? Cardio.logged(app.records, on: app.day.today).last?.sn.string("machine") : nil
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                cardioChip("Run", s.sessionType == "run", theme) { app.trainType = "run"; Haptics.play(.tick) }
                ForEach(CardioKind.all, id: \.key) { k in
                    cardioChip(k.label, done == k.key, theme) {
                        app.trainType = "cardio"; app.cardioMachine = k.key
                        Haptics.play(.tap)
                        app.openLog()
                    }
                }
            }
            .padding(.horizontal, gutter)
        }
        .scrollIndicators(.hidden)
    }
    private func cardioChip(_ label: String, _ on: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { ChipLabel(label: label, on: on, theme: theme) }
            .buttonStyle(.studio)
            .accessibilityLabel(label)
            .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func row(_ r: TrainScreen.Row, _ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(r.name).studio(20, 500).lineSpacing(0.8).foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                Text(app.units.dose(r.dose)).studio(16, 500).foregroundStyle(theme.ink)
                if let sub = r.sub { Text(app.units.dose(sub)).studio(12, 500).foregroundStyle(theme.ink.opacity(0.65)).padding(.top, 0.6) }
            }
            .padding(.top, 3)
            .fixedSize()
        }
        .padding(.top, 14)
        .padding(.bottom, 14)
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

/// The week strip's marks: a kettlebell for a lift (and a game), a runner for a run, the arc for mobility.
struct WeekGlyph: View {
    let kind: String
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 12
            let shade = GraphicsContext.Shading.foreground
            switch kind {
            case "run":
                ctx.fill(Path(ellipseIn: CGRect(x: 6.6 * s, y: 0, width: 2.8 * s, height: 2.8 * s)), with: shade)
                var p = Path()
                p.move(to: CGPoint(x: 2 * s, y: 6 * s)); p.addLine(to: CGPoint(x: 4.5 * s, y: 4.2 * s)); p.addLine(to: CGPoint(x: 7.5 * s, y: 4.2 * s))
                p.addLine(to: CGPoint(x: 9.5 * s, y: 6.5 * s))
                p.move(to: CGPoint(x: 6.5 * s, y: 4.5 * s)); p.addLine(to: CGPoint(x: 5.5 * s, y: 8 * s)); p.addLine(to: CGPoint(x: 8 * s, y: 9.5 * s)); p.addLine(to: CGPoint(x: 8 * s, y: 12.5 * s))
                p.move(to: CGPoint(x: 5.5 * s, y: 8 * s)); p.addLine(to: CGPoint(x: 3.2 * s, y: 12.5 * s))
                ctx.stroke(p, with: shade, style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, lineJoin: .round))
            case "mobility":
                var p = Path()
                p.move(to: CGPoint(x: 1.5 * s, y: 12 * s)); p.addLine(to: CGPoint(x: 1.5 * s, y: 3 * s))
                p.addArc(center: CGPoint(x: 1.5 * s, y: 12 * s), radius: 9 * s, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
                p.closeSubpath()
                ctx.fill(p, with: shade)
            default:
                ctx.stroke(Path(roundedRect: CGRect(x: 2.2 * s, y: 0.8 * s, width: 7.6 * s, height: 5 * s), cornerRadius: 2 * s), with: shade, lineWidth: 1.6 * s)
                ctx.fill(Path(ellipseIn: CGRect(x: 1.5 * s, y: 3.6 * s, width: 9 * s, height: 9 * s)), with: shade)
            }
        }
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
