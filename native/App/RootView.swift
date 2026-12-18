import SwiftUI
import AppCore

/* The frame every tab shares: the tab's band at the top (under the status bar too), the header
   (mark, date, tab number, settings), the screen, and the Studio tab bar: five words, the open
   one in the tab's colour with a dot under it. */
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The tab swipe (TabSwipe): how far the page is drawn, whether the drag is ours, past the line.
    @State private var swipeX: CGFloat = 0
    @State private var swipeLock: Bool? = nil
    @State private var swipeOver = false
    @State private var swipeBusy = false
    /// The lines drift with the dragged page at 0.22 of its travel (tabFx contour), easing back as it settles.
    @State private var contourX: CGFloat = 0
    /// -PMTabDemo's corner square (TabDemo.swift).
    @State private var demoMark = false

    var body: some View {
        let theme = app.theme
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                theme.paper.ignoresSafeArea()
                // While a page is dragged the band stays where it is and turns from this tab's colour
                // to the next one's with the finger (tabFx.drag's --tb mix), under both pages and the gap.
                let blend = bandBlend(width: geo.size.width + 28)
                if let blend {
                    BandBackground(color: blend, paper: theme.paper, solidEnd: geo.safeAreaInsets.top + 192, fadeEnd: geo.safeAreaInsets.top + 377)
                        .ignoresSafeArea(edges: .top).allowsHitTesting(false)
                }
                Group {
                    if app.settingsOpen {
                        SettingsView(topInset: geo.safeAreaInsets.top)
                    } else {
                        tabPage(app.tab, top: geo.safeAreaInsets.top)
                    }
                }
                .ignoresSafeArea(edges: .top)
                .environment(\.bandOverride, blend)
                .offset(x: swipeX)
                .simultaneousGesture(tabSwipe(width: geo.size.width + 28))
                // The next tab, peeking in beside this one while the page is dragged (.tab-peek):
                // the start of its page, one width and the 28 pt gap away, taking no taps.
                if swipeX != 0, !app.settingsOpen, let n = peekTab {
                    tabPage(n, top: geo.safeAreaInsets.top)
                        .ignoresSafeArea(edges: .top)
                        .environment(\.bandOverride, blend)
                        // A glance: its models are looked up, never built, and it writes nothing.
                        .environment(\.tabPeek, true)
                        .offset(x: swipeX + (swipeX < 0 ? 1 : -1) * (geo.size.width + 28))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // The contour lines over every screen (#stContours): a landscape per tab, no taps.
                let lines = ContourRules.mode(app.records.string("studio:contours"))
                if lines != "off" {
                    ContourLayer(theme: theme, seed: ContourRules.seed(app.settingsOpen ? "settings" : app.tab.rawValue), amp: app.contourAmp, mode: lines,
                                 shift: CGSize(width: 0, height: app.settingsOpen ? 0 : ContourScroll.shared.y))
                        .offset(x: contourX)
                        .launchIn(.lines)
                }
                TabBar(theme: theme, tab: app.tab) { app.switchTab($0) }.launchIn(.nav)
                    .opacity(app.barCovered ? 0 : 1).allowsHitTesting(!app.barCovered)
                if let s = app.sheet {
                    SheetScrim { app.sheet = nil }.transition(.scrim(reduce: reduce)).zIndex(1)
                    SheetHost(sheet: s).transition(.sheet(reduce: reduce)).zIndex(2)
                }
                if let ts = app.trainSheet {
                    SheetScrim { app.trainSheet = nil }.transition(.scrim(reduce: reduce)).zIndex(1)
                    TrainSheetHost(sheet: ts).transition(.sheet(reduce: reduce)).zIndex(2)
                }
                if let d = app.sessionDone {
                    SessionDoneView(done: d, topInset: geo.safeAreaInsets.top)
                        .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .trailing).animation(Motion.doneSlide.animation),
                                                                    removal: AnyTransition.opacity.animation(Motion.sheetOut.animation)))
                        .zIndex(2.5)
                }
                if app.reviewOpen {
                    WeekReviewView(topInset: geo.safeAreaInsets.top)
                        .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .trailing).animation(Motion.doneSlide.animation),
                                                                    removal: AnyTransition.move(edge: .trailing).animation(Motion.sheetOut.animation)))
                        .zIndex(2.6)
                }
                if let p = app.trackPage {
                    TrackListPage(page: p, topInset: geo.safeAreaInsets.top)
                        .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(insertion: AnyTransition.move(edge: .trailing).animation(Motion.doneSlide.animation),
                                                                    removal: AnyTransition.move(edge: .trailing).animation(Motion.sheetOut.animation)))
                        .zIndex(2.6)
                }
                // The first-launch import could not read the old app's data: a quiet note until
                // closed (it is tried again at the next launch).
                if app.toast == nil, let n = app.importNote {
                    ToastPill(text: n, theme: theme) {
                        Button { app.importNote = nil } label: { Text("\u{00D7}").studio(17, 400).foregroundStyle(theme.paper) }
                            .buttonStyle(.studio).accessibilityLabel("Close")
                    }
                    .padding(.bottom, 90)
                    .zIndex(3)
                }
                if let t = app.toast {
                    ToastPill(text: t, theme: theme) {
                        if let u = app.toastUndo {
                            Button { u(); app.toast = nil; app.toastUndo = nil } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper) }
                                .buttonStyle(.studio)
                        }
                    }
                    .id(t)
                    .padding(.bottom, 90)
                    .zIndex(3)
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        // The log sheet: up on the sheet spring (440 ms, a touch past the line), down quickly, over
        // the whole frame (the tab bar too) with the safe areas a full-screen page has.
        .overlay {
            ZStack {
                if app.logOpen { LogSheetView().transition(.sheet(reduce: reduce)) }
            }
        }
        .celebrationLayer(app)
        // Week in review opening itself on Sunday (WeekReviewAuto.swift).
        .weekReviewAuto(app)
        .overlay { LaunchCurtain() }
        #if DEBUG
        .overlay { if TabDemo.on { TabDemoMark(on: demoMark) } }
        .task { await runTabDemo() }
        #endif
        .preferredColorScheme(theme.mode == .black ? .dark : .light)
        .task {
            TapTracker.install()
            // Apple Health, once connected: read again each time the app opens.
            if let say = await HealthReader.shared.sync(app) { app.showToast(say) }
            // Account backup, when signed in: a pass each time the app opens.
            await app.backupRun()
            // purgeStalePlans, three seconds after the app opens (the web's load + 3 s).
            try? await Task.sleep(for: .seconds(3))
            let stale = ProgramMore.purgeStale(day: app.day, records: app.records, content: app.content)
            if !stale.isEmpty { app.write(stale, quiet: true) }
        }
        .confirmationDialog("Back up to your account", isPresented: Binding(get: { app.cloudAsk != nil }, set: { if !$0 && app.cloudAsk != nil { app.cloudAsk = nil } }),
                            titleVisibility: .visible) {
            Button("Keep both (newest edit wins)") { Task { await app.answerCloudAsk(.merge) } }
            Button("Replace this phone with my account", role: .destructive) { Task { await app.answerCloudAsk(.account) } }
            Button("Replace my account with this phone", role: .destructive) { Task { await app.answerCloudAsk(.device) } }
            Button("Not now", role: .cancel) { Task { await app.answerCloudAsk(nil) } }
        } message: {
            let a = app.cloudAsk
            Text("Both this phone and your account already have data. This phone: \(a?.phone ?? 0) days and sessions. Your account: \(a?.account ?? 0) days and sessions. Settings \u{2192} Backup can export a file first.")
        }
    }
}

extension RootView {
    @ViewBuilder func tabPage(_ t: Tab, top: CGFloat) -> some View {
        switch t {
        case .train: TrainView(topInset: top)
        case .fuel: FuelView(topInset: top)
        case .recover: RecoverView(topInset: top)
        case .build: BuildView(topInset: top)
        case .track: TrackView(topInset: top)
        }
    }

    /// The band's colour while a page is dragged: this tab's and the next one's mixed by how far
    /// the page has gone (color-mix in sRGB, to the whole percent). Nil when nothing is dragged.
    func bandBlend(width W: CGFloat) -> Color? {
        guard swipeX != 0, !app.settingsOpen, let n = peekTab, W > 0 else { return nil }
        return Color.mixed(app.theme.band(app.tab), app.theme.band(n), Double(min(1, abs(swipeX) / W)))
    }

    /// The tab the drag is heading for, if there is one that way.
    var peekTab: Tab? {
        let order = Tab.allCases, at = order.firstIndex(of: app.tab) ?? 0, n = at + (swipeX < 0 ? 1 : -1)
        return n >= 0 && n < order.count ? order[n] : nil
    }

    /// Swipe between tabs: the page follows the finger once the drag is clearly sideways; let go
    /// past a third, or flicked, it carries on out and the next tab opens; otherwise it comes back.
    private func tabSwipe(width W: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { v in dragChanged(dx: Double(v.translation.width), dy: Double(v.translation.height), start: v.startLocation, width: W) }
            .onEnded { v in dragEnded(dx: Double(v.translation.width), velocity: Double(v.velocity.width) / 1000, width: W) }
    }

    func dragChanged(dx: Double, dy: Double, start: CGPoint, width W: CGFloat) {
        guard !swipeBusy, !app.settingsOpen, app.sheet == nil, app.trainSheet == nil, !app.logOpen, app.sessionDone == nil, !app.reviewOpen, app.trackPage == nil, app.buildPage == nil,
              !(app.ownSwipe?.contains(start) ?? false) else { return }
        if swipeLock == nil { swipeLock = TabSwipe.lock(dx: dx, dy: dy) }
        guard swipeLock == true, !reduce else { return }
        let order = Tab.allCases, at = order.firstIndex(of: app.tab) ?? 0
        swipeX = CGFloat(TabSwipe.offset(dx: dx, at: at, count: order.count))
        if peekTab != nil { contourX = swipeX * 0.22 }
        let over = TabSwipe.over(dx: dx, at: at, count: order.count, width: Double(W))
        if over != swipeOver { swipeOver = over; if over { Haptics.play(.tick) } }
    }

    /// `vel` in pt per ms.
    func dragEnded(dx: Double, velocity vel: Double, width W: CGFloat) {
        defer { swipeLock = nil; swipeOver = false }
        guard swipeLock == true else { return }
        if contourX != 0 { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { contourX = 0 } }
        let order = Tab.allCases, at = order.firstIndex(of: app.tab) ?? 0
        let to = TabSwipe.target(dx: dx, velocity: vel, at: at, count: order.count, width: Double(W), reduced: reduce)
        guard let to else {
            let ms = TabSwipe.settleMs(left: abs(Double(swipeX)), velocity: vel)
            withAnimation(.timingCurve(0.18, 0.8, 0.25, 1, duration: ms / 1000)) { swipeX = 0 }
            return
        }
        Haptics.play(.tick)
        if reduce { app.switchTab(order[to]); return }
        let dir: CGFloat = to > at ? 1 : -1
        let ms = TabSwipe.settleMs(left: abs(Double(-dir * W - swipeX)), velocity: vel)
        swipeBusy = true
        withAnimation(.timingCurve(0.18, 0.8, 0.25, 1, duration: ms / 1000)) { swipeX = -dir * W }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(ms)))
            var t = Transaction(); t.disablesAnimations = true
            // The page has already slid in under the finger: no colour sweep or rise on top of it
            // (the web holds both off with __noIntroUntil after a swipe lands).
            withTransaction(t) { swipeX = 0; app.switchTab(order[to]); app.sweep = nil; app.riseUntil = .distantPast }
            swipeBusy = false
        }
    }

    #if DEBUG
    /// -PMTabDemo: the tab bar's and the swipe's own code, driven by TabDemo.
    func runTabDemo() async {
        guard TabDemo.on else { return }
        let W = UIScreen.main.bounds.width + 28, mid = CGPoint(x: UIScreen.main.bounds.width / 2, y: 420)
        await TabDemo.run(.init(tap: { app.switchTab($0) },
                                drag: { dragChanged(dx: $0, dy: 0, start: mid, width: W) },
                                release: { dragEnded(dx: $0, velocity: $1, width: W) },
                                mark: { demoMark.toggle() }))
    }
    #endif
}

private struct BandOverrideKey: EnvironmentKey { static let defaultValue: Color? = nil }
private struct TabPeekKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True on the tab swipe's next page (RootView): it shows the last models it finds and starts
    /// nothing (no writes, no builds on the main thread, no goal check).
    var tabPeek: Bool {
        get { self[TabPeekKey.self] }
        set { self[TabPeekKey.self] = newValue }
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
    private let own: Color
    private var color: Color { bandOverride ?? own }
    let paper: Color
    /// Solid down to here, paper from `fadeEnd` on.
    let solidEnd: CGFloat
    let fadeEnd: CGFloat
    init(color: Color, paper: Color, solidEnd: CGFloat, fadeEnd: CGFloat) {
        own = color; self.paper = paper; self.solidEnd = solidEnd; self.fadeEnd = fadeEnd
    }
    var body: some View {
        VStack(spacing: 0) {
            color.frame(height: solidEnd)
            LinearGradient(colors: [color, paper], startPoint: .top, endPoint: .bottom).frame(height: fadeEnd - solidEnd)
            Spacer(minLength: 0)
        }
        .launchIn(.wash)
        .overlay(alignment: .top) {
            if let sw = app.sweep, !reduce { BandSweepLayer(sweep: sw, theme: app.theme, height: fadeEnd) }
        }
    }
}

/// The row at the top of every tab: the mark, the date, the tab's number and name, settings.
struct TabHeader: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    let tab: Tab
    let dateLine: String
    /// On the full-strength band (the first run in Black): the date and tab number in dark ink, as
    /// the old app's setup screen has them; the mark stays light.
    var onBand = false
    var body: some View {
        let words = onBand ? Color(hex: 0x111111) : theme.ink
        ZStack(alignment: .topLeading) {
            LogoMark().fill(theme.ink).frame(width: 46, height: 28).offset(x: 20, y: 9)
            Text(dateLine.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(words).offset(x: 80, y: 15)
            Text(tab.mark.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(words)
                .frame(width: 228, alignment: .trailing).offset(x: 100, y: 12.5)
            Button { app.settingsPath = []; app.settingsOpen = true } label: {
                Circle().fill(theme.gear).frame(width: 34, height: 34)
                    .overlay(SlidersIcon().fill(Color.white).frame(width: 23, height: 23))
            }
            .buttonStyle(.studio)
            .offset(x: 342, y: 6)
        }
        .frame(width: 390, height: 58, alignment: .topLeading)
    }
}

struct TabBar: View {
    let theme: Theme
    let tab: Tab
    let pick: (Tab) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.navLine).frame(height: 1)
            GeometryReader { geo in
                let w = (geo.size.width - 12) / CGFloat(Tab.allCases.count)
                let i = CGFloat(Tab.allCases.firstIndex(of: tab) ?? 0)
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(Tab.allCases) { t in
                            Button { pick(t) } label: {
                                VStack(spacing: 0) {
                                    Text(t.label).studio(12, 500, tracking: 0.24)
                                        .foregroundStyle(t == tab ? theme.accent(t) : theme.ink.opacity(0.45))
                                        .animation(Motion.navLabel.animation, value: tab)
                                        .modifier(NavPop(on: t == tab, tab: tab))
                                        .padding(.top, 28)
                                    Spacer(minLength: 0)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.studioNav)
                        }
                    }
                    // The dot glides to the open tab (320 ms).
                    Circle().fill(theme.ink).frame(width: 4.5, height: 4.5)
                        .offset(x: 6 + w * (i + 0.5) - 2.25, y: 28 + 14.5 + 17)
                        .animation(reduce ? nil : Motion.navDot.animation, value: tab)
                }
            }
        }
        .frame(height: 66)
        .background(theme.paper)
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
