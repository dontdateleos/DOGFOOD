import SwiftUI
import AppCore
import StoreCore

/* The frame every tab shares: the tab's band at the top (under the status bar too), the header
   (mark, date, tab number, settings), the screen, and the Studio tab bar: five words, the open
   one in the tab's colour with a dot under it. */
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The tab swipe (TabSwipe): whether the drag is ours, past the line, settling.
    @State private var swipeLock: Bool? = nil
    @State private var swipeOver = false
    @State private var swipeBusy = false
    /// The page beside the open one while it settles after a release: the tab just left (the swipe
    /// went through) or the peek (it came back). Drawn until the settle ends.
    @State private var held: Tab? = nil
    /// The tab a swipe just left, until its settle ends.
    @State private var leftTab: Tab? = nil
    /// The pages sit side by side on a strip, each one width and the 28 pt gap on from the last;
    /// `trackX` is the strip's place while paging (a drag or its settle).
    @State private var paging = false
    @State private var trackX: CGFloat = 0
    @State private var pageW: CGFloat = 418
    @State private var swipeGen = 0
    @GestureState private var dragging = false
    /// The lines drift with the dragged page at 0.22 of its travel (tabFx contour), easing back as it settles.
    @State private var contourX: CGFloat = 0
    /// The tabs whose pages stay built (opened once, or warmed after launch).
    @State private var kept: Set<Tab> = []
    /// The page being warmed: drawn for a moment at 0.001 (warmTabs).
    @State private var warming: Tab? = nil
    /// -PMTabDemo's corner square (TabDemo.swift).
    @State private var demoMark = false

    // In four pieces: whole, it takes the compiler longer than it will wait.
    var body: some View { asked(started(over(stack))) }

    /// The tabs, their bar and what slides over them.
    private var stack: some View {
        let theme = app.theme
        return GeometryReader { geo in
            ZStack(alignment: .bottom) {
                PageGround(theme: theme.washed(app.tab), tab: app.tab).ignoresSafeArea()
                // While a page is dragged the band stays where it is and turns from this tab's colour
                // to the next one's with the finger (tabFx.drag's --tb mix), under both pages and the gap.
                let blend = bandBlend(width: geo.size.width + 28)
                if let blend {
                    BandBackground(color: blend, paper: theme.paper, solidEnd: BandMetrics.band(theme, app.tab).solid, fadeEnd: BandMetrics.band(theme, app.tab).end)
                        .ignoresSafeArea(edges: .top).allowsHitTesting(false)
                }
                // In White the two washes, one over the other by how far the page has gone.
                let mix = washMix(width: geo.size.width + 28)
                if mix != nil { WashGround(tab: app.tab).ignoresSafeArea().environment(\.washMix, mix) }
                // The open tab and, while a page is dragged or settling, the one beside it (.tab-peek):
                // one width and the 28 pt gap away, taking no taps. Each page keeps its identity by
                // tab, so the page you swipe in is the same view once it is open (nothing drawn
                // again, nothing replayed) and the one going out stays as it was.
                // Every tab opened (or warmed after launch) stays on the strip, drawn only while it
                // is the open one or beside it in a swipe: a tap then only shows it (no page built),
                // and it keeps its scroll. The hidden ones glance (tabPeek: no writes, no builds) and
                // take no taps; Settings goes over them without taking them down.
                pages(top: geo.safeAreaInsets.top)
                .ignoresSafeArea(edges: .top)
                .environment(\.bandOverride, blend)
                .environment(\.washMix, mix)
                .simultaneousGesture(tabSwipe(width: geo.size.width + 28))
                // A drag the system cancels never ends: the page goes back to its place.
                .onChange(of: dragging) {
                    guard !dragging else { return }
                    Task { @MainActor in
                        await Task.yield()
                        // onEnded clears the lock; still set, the drag was cancelled.
                        guard swipeLock != nil, !swipeBusy else { return }
                        swipeLock = nil; swipeOver = false
                        guard paging else { return }
                        held = swipeX != 0 ? peekTab : nil
                        settle(at: index(app.tab), ms: 240)
                    }
                }
                // The contour lines over every screen (#stContours): a landscape per tab, no taps. Train has its own, behind the figure (TrainLines).
                let lines = ContourRules.mode(app.records.string("studio:contours"))
                if lines != "off", !onTrain || app.settingsOpen {
                    ContourLayer(theme: theme, seed: ContourRules.seed(app.settingsOpen ? "settings" : linesTab.rawValue), amp: app.contourAmp, mode: lines,
                                 shift: CGSize(width: 0, height: app.settingsOpen ? 0 : ContourScroll.shared.y))
                        .offset(x: contourX)
                        // Faint behind the first screens, as the owner's drawing has them.
                        .opacity(app.settingsOpen ? 1 : 0.45)
                        .mask { LineMask(top: geo.safeAreaInsets.top + 44) }
                        .launchIn(.lines)
                }
                TabBar(theme: onTrain ? theme.washed(.train).low : theme.washed(app.tab), tab: app.tab, tabs: app.tabs) { pick($0) }.launchIn(.nav)
                    .opacity(showsTabBar ? 1 : 0).allowsHitTesting(showsTabBar).accessibilityHidden(covered)
                    // The bar stays at the bottom, under the keyboard, while the sheets above rise.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                covers(top: geo.safeAreaInsets.top)
            }
            // The bottom edge, not the keyboard: a sheet's Save stays above the keyboard.
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    /// The layers over the whole frame, lowest first.
    private func over(_ v: some View) -> some View {
        v
        // The log sheet: up on the sheet spring (440 ms, a touch past the line), down quickly, over
        // the whole frame (the tab bar too) with the safe areas a full-screen page has.
        .overlay {
            ZStack {
                if app.logOpen { LogSheetView().transition(.sheet(reduce: reduce)) }
            }
        }
        // The short messages, over the log sheet too.
        .overlay {
            ZStack(alignment: .bottom) {
                Color.clear.allowsHitTesting(false)
                toasts(app.theme)
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .celebrationLayer(app)
        // Week in review opening itself on Sunday (WeekReviewAuto.swift).
        .weekReviewAuto(app)
        // The moment screens: a new best, the day's Fuel, last night's Sleep (MomentView.swift).
        .overlay {
            GeometryReader { geo in
                if let m = app.moment {
                    MomentView(moment: m, done: app.momentDone, topInset: geo.safeAreaInsets.top)
                        .transition(reduce ? AnyTransition.identity : AnyTransition.opacity)
                }
            }
            .animation(reduce ? nil : Animation.easeOut(duration: 0.25), value: app.moment)
        }
        .moments(app)
        // One line about a tab the first time it is opened, and the tour of Train (TourView.swift).
        // The tip stands right over the tab bar, in the room the first screen leaves it (tipRoom); a short message comes there too, so it waits.
        .overlay {
            ZStack(alignment: .bottom) {
                Color.clear.allowsHitTesting(false)
                if app.tourTips.contains(app.tab.rawValue), showsTabBar, app.tour == nil, app.sheet == nil, app.moment == nil, app.toast == nil { TabTip(tab: app.tab).padding(.bottom, 74).transition(.opacity) }
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .overlay { if let n = app.tour, app.tab == .train, app.tourClear, showsTabBar, app.moment == nil { TourView(step: n).transition(.opacity) } }
        // The subscription gate: after the first run, the locked paywall over everything while
        // there is no trial or subscription (PaywallView.swift, AppCore AccessGate).
        .overlay { SubscriptionGate() }
        // Before you start: once per install, the not-medical-advice note (the old app's
        // settings:disclaimer, "1" when understood). Under the launch (the studio intro, then the curtain), so it waits for the logo.
        .overlay { if app.askDisclaimer && app.records["settings:disclaimer"] == nil { DisclaimerCard() } }
        .overlay { LaunchSequence() }
        // Done over every keyboard (the number pads have no return key).
        .keyboardDone()
        #if DEBUG
        .overlay { if TabDemo.on { TabDemoMark(on: demoMark) } }
        .task { await runTabDemo() }
        #endif
    }

    /// What the app does as it opens and as the tab changes.
    private func started(_ v: some View) -> some View {
        v
        .preferredColorScheme(app.theme.mode == .black ? .dark : .light)
        .onChange(of: clockWords, initial: true) { StatusBarWords.show(clockWords) }
        .onChange(of: app.tab, initial: true) { kept.insert(app.tab) }
        // A section switched off while its tab is open (Settings, a restore, the account): Train.
        .onChange(of: app.tabs) { app.leaveClosedTab() }
        .task { BodyStudio.shared.warm(); await warmTabs() }
        .task {
            TapTracker.install()
            // Account backup first, when signed in: another phone's day comes in before this one adds to it.
            await app.afterBackupPass()
            // Apple Health, once connected: read again each time the app opens.
            if let say = await HealthReader.shared.sync(app) { app.showToast(say) }
            // The coach (Settings › Phone and watch › Coach), when signed in: a new plan or changes, then the summary.
            await app.coachRun()
            // purgeStalePlans, three seconds after the app opens (the web's load + 3 s).
            try? await Task.sleep(for: .seconds(3))
            let stale = ProgramMore.purgeStale(day: app.day, records: app.records, content: app.content)
            if !stale.isEmpty { app.write(stale, quiet: true) }
        }
    }

    /// The two questions that can come up anywhere.
    private func asked(_ v: some View) -> some View {
        v
        .confirmationDialog("Clear the sample data?", isPresented: Binding(get: { app.askClear }, set: { app.askClear = $0 }), titleVisibility: .visible) {
            Button("Clear sample data", role: .destructive) { app.clearSample() }
        } message: { Text("Anything you logged on top of it goes too.") }
        .confirmationDialog("Back up to your account", isPresented: Binding(get: { app.cloudAsk != nil }, set: { if !$0 && app.cloudAsk != nil { app.cloudAsk = nil } }),
                            titleVisibility: .visible) {
            Button("Keep both (newest edit wins)") { Task { await app.answerCloudAsk(.merge) } }
            Button("Replace this phone with my account", role: .destructive) { Task { await app.answerCloudAsk(.account) } }
            Button("Replace my account with this phone", role: .destructive) { Task { await app.answerCloudAsk(.device) } }
            Button("Not now", role: .cancel) { Task { await app.answerCloudAsk(nil) } }
        } message: {
            let a = app.cloudAsk
            Text("Both this phone and your account already have data. This phone: \(a?.phone ?? 0) days and sessions. Your account: \(a?.account ?? 0) days and sessions. Replacing this phone keeps a copy of it first, so it can be undone. Replacing your account deletes what it holds for good.")
        }
    }
}

extension RootView {
    /// Every tab's page side by side, and Settings over them.
    private func pages(top: CGFloat) -> some View {
        ZStack {
            ForEach(livePages, id: \.self) { t in
                let open = t == app.tab && !app.settingsOpen
                tabPage(t, top: top)
                    // A glance: its models are looked up, never built, and it writes nothing.
                    // The page swiped in stays one until it has landed, so what it
                    // starts as the open tab (writes, goal check) waits for the slide,
                    // as the web's activateTab runs as the page lands.
                    .environment(\.tabPeek, !open || leftTab != nil)
                    .environment(\.tabOpen, open)
                    .environment(\.tabHidden, !drawn(t))
                    .opacity(drawn(t) ? 1 : warming == t ? 0.001 : 0)
                    .offset(x: pageX(t))
                    .allowsHitTesting(open)
                    .accessibilityHidden(!open || covered)
            }
            if app.settingsOpen {
                SettingsView(topInset: top)
            }
        }
    }

    /// The sheets and the pages that slide in over the tabs.
    @ViewBuilder private func covers(top: CGFloat) -> some View {
        if let s = app.sheet {
            SheetScrim { app.sheet = nil }.transition(.scrim(reduce: reduce)).zIndex(1)
            SheetHost(sheet: s).transition(.sheet(reduce: reduce)).zIndex(2)
        }
        if let ts = app.trainSheet {
            SheetScrim { app.trainSheet = nil }.transition(.scrim(reduce: reduce)).zIndex(1)
            TrainSheetHost(sheet: ts).transition(.sheet(reduce: reduce)).zIndex(2)
        }
        if let d = app.sessionDone {
            SessionDoneView(done: d, topInset: top)
                .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .trailing).animation(Motion.doneSlide.animation),
                                                            removal: AnyTransition.opacity.animation(Motion.sheetOut.animation)))
                .zIndex(2.5)
        }
        if app.reviewOpen {
            WeekReviewView(topInset: top)
                .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .trailing).animation(Motion.doneSlide.animation),
                                                            removal: AnyTransition.move(edge: .trailing).animation(Motion.sheetOut.animation)))
                // Over the week's page, where it is opened from.
                .zIndex(2.7)
        }
        if let p = app.trackPage {
            TrackListPage(page: p, topInset: top)
                .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .trailing).animation(Motion.doneSlide.animation),
                                                            removal: AnyTransition.move(edge: .trailing).animation(Motion.sheetOut.animation)))
                .zIndex(2.6)
        }
    }

    /// Train is open and set up: its own page, white to black, with its own lines (set-up is still on the violet).
    var onTrain: Bool { app.tab == .train && Onboarding.isSetUp(app.records) }

    /// Something lies over the tabs: VoiceOver stays on it.
    var covered: Bool {
        app.sheet != nil || app.trainSheet != nil || app.logOpen || app.sessionDone != nil || app.reviewOpen || app.trackPage != nil || app.settingsOpen
    }

    @ViewBuilder func toasts(_ theme: Theme) -> some View {
        // The first-launch import could not read the old app's data: a quiet note until
        // closed (it is tried again at the next launch).
        if app.toast == nil, let n = app.importNote {
            ToastPill(text: n, theme: theme) {
                Button { app.importNote = nil } label: { Text("\u{00D7}").studio(17, 400).foregroundStyle(theme.paper).padding(14).contentShape(Rectangle()).padding(-14) }
                    .buttonStyle(.studio).accessibilityLabel("Close")
            }
            .padding(.bottom, 90)
        }
        // On Train's black a dark message would be lost.
        AppToast(app: app, on: onTrain && !covered ? theme.washed(.train).low : nil).padding(.bottom, 90)
    }

    @ViewBuilder func tabPage(_ t: Tab, top: CGFloat) -> some View {
        switch t {
        case .train: TrainView(topInset: top)
        case .fuel: FuelView(topInset: top)
        case .recover: RecoverView(topInset: top)
        case .build: BuildView(topInset: top)
        case .track: TrackView(topInset: top)
        }
    }

    /// The one rule for the tab bar: it shows on the five tab pages and nowhere else. A pushed page
    /// (Settings and its pages, Plan's Goal, Block and Levels pages, Progress's lists and charts)
    /// has a back button instead; sheets and the log sheet go over it.
    var showsTabBar: Bool {
        !app.barCovered && !app.settingsOpen && app.buildPage == nil && app.trackPage == nil && Onboarding.isSetUp(app.records)
    }

    private func index(_ t: Tab) -> Int { app.tabs.firstIndex(of: t) ?? 0 }

    /// How far the open tab's page is drawn from its place (0 at rest).
    var swipeX: CGFloat { paging ? trackX + CGFloat(index(app.tab)) * pageW : 0 }

    /// The pages on the strip: every tab kept, the open one, and the one beside it while dragged
    /// or settling, in tab order (each keeps its identity by tab).
    var livePages: [Tab] { app.tabs.filter { kept.contains($0) || drawn($0) } }

    /// Whether tab `t`'s page is drawn: the open tab (not under Settings), and the one beside it
    /// while dragged or settling.
    func drawn(_ t: Tab) -> Bool {
        guard !app.settingsOpen else { return false }
        if t == app.tab { return true }
        if let h = held, h == t { return true }
        return swipeX != 0 && peekTab == t
    }

    /// The tabs not opened yet are built hidden, one at a time, once the app has settled after
    /// launch, so a tab's first tap is as quick as its next ones.
    func warmTabs() async {
        if MotionShots.still { return }
        // After the curtain has opened (launchToken) and the launch-in has played; 5 s at most.
        for _ in 0..<50 where app.launchToken == 0 { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(1000))
        for t in app.tabs where !kept.contains(t) {
            while paging || app.settingsOpen { try? await Task.sleep(for: .milliseconds(300)) }
            // Drawn once, too faint to see, so its first frame is not the tap's either.
            warming = t; kept.insert(t)
            try? await Task.sleep(for: .milliseconds(300))
            if warming == t { warming = nil }
        }
    }

    /// Where tab `t`'s page is drawn: on the strip of tabs side by side (one width and the gap
    /// apart) at the drag. Only the strip's place moves, so opening the tab at a release moves
    /// no page.
    func pageX(_ t: Tab) -> CGFloat { paging ? CGFloat(index(t)) * pageW + trackX : 0 }

    /// The tab the lines are drawn for: the open one. A swipe that goes through redraws them at
    /// the release, as a tap does (the old lines go, the new tab's draw in), not as the page lands.
    var linesTab: Tab { app.tab }

    /// A tab picked in the tab bar, also while a swipe is settling (that settle stops where it is).
    func pick(_ t: Tab) {
        if paging {
            var tr = Transaction(); tr.disablesAnimations = true
            withTransaction(tr) { paging = false; trackX = 0; held = nil; leftTab = nil; contourX = 0 }
            swipeBusy = false; swipeGen += 1
        }
        app.switchTab(t)
    }

    /// The band's colour while a page is dragged: this tab's and the next one's mixed by how far
    /// the page has gone (color-mix in sRGB, to the whole percent). Nil when nothing is dragged.
    /// While a swipe that went through settles, the new tab's colour (the mix has reached it).
    func bandBlend(width W: CGFloat) -> Color? {
        guard app.theme.mode == .black, !app.settingsOpen, W > 0 else { return nil }
        if leftTab != nil { return app.theme.top(app.tab) }
        guard swipeX != 0, let n = peekTab else { return nil }
        return Color.mixed(app.theme.top(app.tab), app.theme.top(n), Double(min(1, abs(swipeX) / W)))
    }

    /// The same in White, for the washes: the tab left, the one coming, and how far it has come.
    func washMix(width W: CGFloat) -> WashMix? {
        guard app.theme.mode == .white, !app.settingsOpen, W > 0, paging else { return nil }
        let gone = Double(min(1, abs(swipeX) / W))
        if let was = leftTab { return WashMix(from: was, to: app.tab, f: 1 - gone) }
        guard let n = held ?? (swipeX != 0 ? peekTab : nil) else { return nil }
        return WashMix(from: app.tab, to: n, f: gone)
    }

    /// The clock over what is at the very top: white on a colour, black on Plan's lime and Fuel's orange, the theme's own
    /// on Settings' paper and on Train (white there once its black is under it).
    var clockWords: UIStatusBarStyle {
        if let m = app.moment { return m.kind == .fuel ? .darkContent : .lightContent }
        if app.logOpen || app.sessionDone != nil || app.reviewOpen { return .lightContent }
        if app.settingsOpen { return .default }
        if onTrain { return app.theme.mode == .white && app.trainDark ? .lightContent : .default }
        return app.tab.darkWords ? .darkContent : .lightContent
    }

    var peekTab: Tab? {
        let order = app.tabs, at = index(app.tab), n = at + (swipeX < 0 ? 1 : -1)
        return n >= 0 && n < order.count ? order[n] : nil
    }

    /// Swipe between tabs: the page follows the finger once the drag is clearly sideways; let go
    /// past a third, or flicked, it carries on out and the next tab opens; otherwise it comes back.
    private func tabSwipe(width W: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($dragging) { _, d, _ in d = true }
            .onChanged { v in dragChanged(dx: Double(v.translation.width), dy: Double(v.translation.height), start: v.startLocation, width: W) }
            .onEnded { v in dragEnded(dx: Double(v.translation.width), velocity: Double(v.velocity.width) / 1000, width: W) }
    }

    func dragChanged(dx: Double, dy: Double, start: CGPoint, width W: CGFloat) {
        // Before set-up there is only Train: no swipe to the other tabs (the tab bar is hidden for the same reason).
        guard Onboarding.isSetUp(app.records) else { return }
        guard !swipeBusy, !app.settingsOpen, app.sheet == nil, app.trainSheet == nil, !app.logOpen, app.sessionDone == nil, app.moment == nil, !app.reviewOpen, app.trackPage == nil, app.buildPage == nil,
              !(app.ownSwipe?.contains(start) ?? false),
              !(app.tab == .recover && (app.bedSwipe?.contains(start) ?? false)) else { return }
        if swipeLock == nil { swipeLock = TabSwipe.lock(dx: dx, dy: dy) }
        guard swipeLock == true, !reduce else { return }
        let order = app.tabs, at = index(app.tab)
        pageW = W; paging = true
        trackX = CGFloat(TabSwipe.offset(dx: dx, at: at, count: order.count)) - CGFloat(at) * W
        if let n = peekTab { contourX = swipeX * 0.22; kept.insert(n) }
        let over = TabSwipe.over(dx: dx, at: at, count: order.count, width: Double(W))
        if over != swipeOver { swipeOver = over; if over { Haptics.play(.tick) } }
    }

    /// `vel` in pt per ms. A swipe that goes through opens the tab at the release: the tab bar
    /// moves then, and the page already under the finger finishes sliding in as the open tab.
    func dragEnded(dx: Double, velocity vel: Double, width W: CGFloat) {
        defer { swipeLock = nil; swipeOver = false }
        guard swipeLock == true else { return }
        let order = app.tabs, at = index(app.tab)
        let to = TabSwipe.target(dx: dx, velocity: vel, at: at, count: order.count, width: Double(W), reduced: reduce)
        // Going through, the lines start again for the new tab where they belong; springing back, they ease home.
        if contourX != 0 {
            if to != nil { var tr = Transaction(); tr.disablesAnimations = true; withTransaction(tr) { contourX = 0 } }
            else { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { contourX = 0 } }
        }
        guard let to else {
            // Back to its place; the peek stays drawn beside it until it is there.
            let ms = TabSwipe.settleMs(left: abs(Double(swipeX)), velocity: vel)
            held = swipeX != 0 ? peekTab : nil
            settle(at: at, ms: ms)
            return
        }
        Haptics.play(.tick)
        if reduce { app.switchTab(order[to]); return }
        let dir: CGFloat = to > at ? 1 : -1
        let ms = TabSwipe.settleMs(left: abs(Double(-dir * W - swipeX)), velocity: vel)
        // The tab opens now (the tab bar with it): the page under the finger is already the new
        // tab's own view and the one left stays beside it, both where they are, then the strip
        // settles. No colour sweep, rise or intro on top (the web's __noIntroUntil after a swipe lands).
        held = app.tab; leftTab = app.tab
        app.switchTab(order[to], landed: true)
        settle(at: to, ms: ms)
    }

    /// Slides the strip until tab `i` is in place over `ms` on the swipe's curve, then lets the page beside go.
    private func settle(at i: Int, ms: Double) {
        swipeBusy = true; swipeGen += 1
        let gen = swipeGen
        withAnimation(.timingCurve(0.18, 0.8, 0.25, 1, duration: ms / 1000)) { trackX = -CGFloat(i) * pageW } completion: {
            finishSettle(gen)
        }
        // If SwiftUI never calls the completion (nothing left to animate, or the animation was
        // taken over), the swipe must not stay busy: that left later swipes doing nothing.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(ms) + 200))
            finishSettle(gen)
        }
    }

    private func finishSettle(_ gen: Int) {
        guard gen == swipeGen, swipeBusy else { return }
        paging = false; trackX = 0; held = nil; leftTab = nil; swipeBusy = false
    }

    #if DEBUG
    /// -PMTabDemo: the tab bar's and the swipe's own code, driven by TabDemo.
    func runTabDemo() async {
        guard TabDemo.on else { return }
        let W = UIScreen.main.bounds.width + 28, mid = CGPoint(x: UIScreen.main.bounds.width / 2, y: 700)
        await TabDemo.run(.init(tap: { app.switchTab($0) },
                                drag: { dragChanged(dx: $0, dy: 0, start: mid, width: W) },
                                release: { dragEnded(dx: $0, velocity: $1, width: W) },
                                mark: { demoMark.toggle() }))
    }
    #endif
}

private struct BandOverrideKey: EnvironmentKey { static let defaultValue: Color? = nil }
private struct TabPeekKey: EnvironmentKey { static let defaultValue = false }
private struct TabOpenKey: EnvironmentKey { static let defaultValue = true }
private struct TabHiddenKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True on the tab swipe's next page (RootView): it shows the last models it finds and starts
    /// nothing (no writes, no builds on the main thread, no goal check).
    var tabPeek: Bool {
        get { self[TabPeekKey.self] }
        set { self[TabPeekKey.self] = newValue }
    }
    /// True on the open tab's page (RootView), and on anything not in a tab page; false on a page
    /// beside it in a swipe and on the pages kept hidden.
    var tabOpen: Bool {
        get { self[TabOpenKey.self] }
        set { self[TabOpenKey.self] = newValue }
    }
    /// True on a tab page kept built but not drawn (RootView): it runs nothing that only shows.
    var tabHidden: Bool {
        get { self[TabHiddenKey.self] }
        set { self[TabHiddenKey.self] = newValue }
    }
    /// The band's colour while the tabs are swiped (RootView.bandBlend); nil the rest of the time.
    var bandOverride: Color? {
        get { self[BandOverrideKey.self] }
        set { self[BandOverrideKey.self] = newValue }
    }
}

extension Color {
    /// color-mix(in srgb, b f%, a): f rounded to the whole percent, a at 0 and b at 1.
    static func mixed(_ a: Color, _ b: Color, _ f: Double) -> Color {
        if f <= 0.001 { return a }
        if f >= 0.999 { return b }
        let p = CGFloat((f * 100).rounded() / 100)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(a).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(b).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(.sRGB, red: Double(r1 + (r2 - r1) * p), green: Double(g1 + (g2 - g1) * p), blue: Double(b1 + (b2 - b1) * p),
                     opacity: Double(a1 + (a2 - a1) * p))
    }
}

/// The band at the top of a tab: solid, then fading into the paper.
struct BandBackground: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.bandOverride) private var bandOverride
    @Environment(\.tabHidden) private var hidden
    private let own: Color
    private var color: Color { bandOverride ?? own }
    let paper: Color
    private static let steps: [Double] = stride(from: 0, through: 1, by: 0.1).map { $0 }
    /// The fade under the solid colour: a long, soft one, quicker at first, so the words under it read,
    /// then a slow tail. Lime into black goes quicker still: the page's light words start on it.
    /// The tab change's sweep (BandSweepLayer) draws the same one, so the two always end together.
    static func fade(_ color: Color, quick: Bool) -> [Gradient.Stop] {
        steps.map { t in .init(color: color.opacity(pow(1 - t, quick ? 4 : 1.8)), location: t) }
    }
    /// Solid down to here, paper from `fadeEnd` on.
    let solidEnd: CGFloat
    let fadeEnd: CGFloat
    init(color: Color, paper: Color, solidEnd: CGFloat, fadeEnd: CGFloat) {
        own = color; self.paper = paper; self.solidEnd = solidEnd; self.fadeEnd = fadeEnd
    }
    var body: some View {
        VStack(spacing: 0) {
            color.frame(height: solidEnd)
            LinearGradient(stops: Self.fade(color, quick: Tab.allCases.contains { $0.darkWords && $0.band == own } && app.theme.mode == .black), startPoint: .top, endPoint: .bottom)
                .background(paper)
                .frame(height: fadeEnd - solidEnd)
            Spacer(minLength: 0)
        }
        .launchIn(.wash)
        .overlay(alignment: .top) {
            if let sw = app.sweep, !reduce, !hidden { BandSweepLayer(sweep: sw, theme: app.theme, paper: paper, solidEnd: solidEnd, height: fadeEnd) }
        }
    }
}

/// The row at the top of every tab, the same on each: the date (and a flag, on Fuel) at
/// the left, settings at the right. The tab bar names the tab.
struct TabHeader<Left: View>: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    let tab: Tab
    /// The settings button; hidden while setting up (onboarding), so the first run stays on its questions.
    var settings = true
    var height: CGFloat = BandMetrics.header
    /// Where "Sample data · Clear" goes while it is on: under the header's line, or beside the date (Train).
    var badge = CGPoint(x: gutter, y: 50)
    @ViewBuilder let left: () -> Left
    var body: some View {
        ZStack(alignment: .topLeading) {
            left().offset(x: gutter, y: 16)
            // Sample data on: "Sample data · Clear" under the header's line, on every tab.
            if app.sampleOn { SampleBadge(words: theme.ink).offset(x: badge.x, y: badge.y) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) { if settings { button } }
        // The header is laid out to the point, so it stays at the default text size (VoiceOver reads it).
        .dynamicTypeSize(.large)
        .frame(height: height, alignment: .topLeading)
    }

    private var button: some View {
        Button { app.settingsPath = []; app.settingsOpen = true } label: {
            // Two lines, ending on the gutter, in a 44 pt target.
            TwoLines().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(width: 20, height: 7)
                .frame(width: 44, height: 44, alignment: .trailing).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settings-" + tab.label.lowercased())   // the tap check finds the page by it
        .padding(.trailing, gutter).offset(y: 1)
    }
}

/// The settings icon: a line, and a shorter one under its right end.
struct TwoLines: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.move(to: CGPoint(x: r.minX + r.width / 3, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        return p
    }
}

/// The mark and the name on one line (the owner's pick, 2026-12-22), from the launch screen's drawing.
struct UptempoLogo: View {
    private static let word: Path = CurtainArt.letters.reduce(into: Path()) { $0.addPath($1) }
    private static let ink: CGRect = word.boundingRect
    private let tall: CGFloat = 51
    var body: some View {
        HStack(alignment: .center, spacing: 13) {
            LogoMark().frame(width: tall, height: tall)
            NameShape(path: Self.word, ink: Self.ink).frame(width: tall * Self.ink.width / Self.ink.height, height: tall)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Uptempo")
    }
    private struct NameShape: Shape {
        let path: Path, ink: CGRect
        func path(in r: CGRect) -> Path {
            let k = r.height / ink.height
            return path.applying(CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: r.minX - ink.minX * k, ty: r.minY - ink.minY * k))
        }
    }
}

struct TabBar: View {
    let theme: Theme
    let tab: Tab
    /// The tabs that are on (Settings › Sections): three to five, spread across the same margins.
    let tabs: [Tab]
    let pick: (Tab) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Each label's centre in the bar, so the dot sits under the open one.
    @State private var mids: [Tab: CGFloat] = [:]
    /// Labels pad this much each side for a bigger tap target; the outer two text edges land on the gutter.
    private let pad: CGFloat = 10
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.navLine).frame(height: 1)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(tabs) { t in
                            item(t)
                            if t != tabs.last { Spacer(minLength: 0) }
                        }
                    }
                    .padding(.horizontal, gutter - pad)
                    // The dot glides to the open tab (320 ms).
                    Circle().fill(theme.ink).frame(width: 4.5, height: 4.5)
                        .offset(x: dotX(geo.size.width) - 2.25, y: labelTop + 14.5 + 9)
                        .allowsHitTesting(false)
                        .animation(reduce ? nil : Motion.navDot.animation, value: tab)
                        .accessibilityHidden(true)
                }
                .coordinateSpace(name: "tabbar")
                // The whole bar takes taps: one between two words goes to the nearer.
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .named("tabbar")) { p in pick(nearest(p.x, width: geo.size.width)) }
            }
        }
        // Tab names stay at the default size; holding one shows it large (Large Content Viewer).
        .dynamicTypeSize(.large)
        .frame(height: 66)
        .background(theme.paper)
    }

    private func item(_ t: Tab) -> some View {
        Button { pick(t) } label: {
            VStack(spacing: 0) {
                Text(t.label).studio(12, 500, tracking: 0.24)
                    .foregroundStyle(t == tab ? theme.ink : theme.dim)
                    .animation(Motion.navLabel.animation, value: tab)
                    .modifier(NavPop(on: t == tab, tab: tab))
                    .fixedSize()
                    .padding(.top, labelTop)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, pad)
            .contentShape(Rectangle())
        }
        .buttonStyle(.studioNav)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("tabbar")).midX } action: { mids[t] = $0 }
        .accessibilityLabel(t.label)
        .accessibilityAddTraits(t == tab ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer()
    }

    /// The words sit high in the bar, clear of the home indicator's strip at the bottom of the
    /// screen, where iOS holds touches back for its own swipe (taps there were being lost).
    private let labelTop: CGFloat = 12

    /// The tab whose word is nearest across the bar.
    private func nearest(_ x: CGFloat, width: CGFloat) -> Tab {
        tabs.min { a, b in abs(mid(a, width) - x) < abs(mid(b, width) - x) } ?? tab
    }
    private func mid(_ t: Tab, _ width: CGFloat) -> CGFloat {
        if let m = mids[t] { return m }
        let i = CGFloat(tabs.firstIndex(of: t) ?? 0)
        return width / CGFloat(tabs.count) * (i + 0.5)
    }

    /// Under the open label; before the labels are measured, the middle of its fifth of the bar.
    private func dotX(_ width: CGFloat) -> CGFloat {
        if let m = mids[tab] { return m }
        let i = CGFloat(tabs.firstIndex(of: tab) ?? 0)
        let w = width / CGFloat(tabs.count)
        return w * (i + 0.5)
    }
}

/// tfPop: the label of the tab just picked pops (.88, then 1.08 lifted 3 pt, then rest, 450 ms).
private struct NavPop: ViewModifier {
    let on: Bool
    let tab: Tab
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var trigger = 0
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 1.0, trigger: trigger) { c, k in
                let f = Motion.navPopFrame(k)
                c.scaleEffect(f.scale).offset(y: f.dy)
            } keyframes: { _ in
                KeyframeTrack { MoveKeyframe(0.0); LinearKeyframe(1.0, duration: Motion.navPop.seconds) }
            }
            .onChange(of: tab) { if on && !reduce { trigger += 1 } }
    }
}

/// Before you start: a one-time note that Uptempo is not medical advice, with I understand.
struct DisclaimerCard: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let theme = app.theme
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("Before you start").studio(28, 300).foregroundStyle(theme.ink)
                Text(SettingsScreen.legalNote).studio(15, 500).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                Text("Stop and get advice if you feel chest pain, dizziness or unusual pain. Full terms and privacy: Settings › Account › Legal.")
                    .studio(13, 500).foregroundStyle(theme.ink.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                PillButton(title: "I understand", theme: theme, size: .wide) {
                    app.write([(key: "settings:disclaimer", value: .object(JSONObject([("__raw", .string("1"))])))])
                }
                .padding(.top, 24)
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 24).fill(theme.paper))
            .padding(.horizontal, gutter)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}

/// The app's one-line message, with its Undo.
struct AppToast: View {
    let app: AppModel
    /// The theme of what it lies on, where that is not the app's own.
    var on: Theme? = nil
    var body: some View {
        let theme = on ?? app.theme
        if let t = app.toast {
            ToastPill(text: t, theme: theme, speak: false) {
                if let u = app.toastUndo {
                    Button { app.toast = nil; app.toastUndo = nil; u() } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper).padding(14).contentShape(Rectangle()).padding(-14) }
                        .buttonStyle(.studio)
                }
            }
            .id(t)
        }
    }
}

extension View {
    /// A full-screen page covers the app's own messages: this shows them over it.
    func toastsOver(_ app: AppModel) -> some View {
        overlay(alignment: .bottom) { AppToast(app: app).padding(.bottom, 24) }
    }
}
