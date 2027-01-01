import SwiftUI
import AppCore

/* The current app's motion in SwiftUI. Timings, curves and sequencing come from AppCore's Motion
   (checked on Linux); this file turns them into SwiftUI animations, transitions and modifiers.
   Everything here stands still with Reduce Motion on, as the web does with
   prefers-reduced-motion: reduce. The list, with each web source: docs/swift/MOTION.md. */

extension CubicBezier {
    var unitCurve: UnitCurve { .bezier(startControlPoint: UnitPoint(x: x1, y: y1), endControlPoint: UnitPoint(x: x2, y: y2)) }
}

extension MotionTiming {
    /// Nil, so it changes at once, with Reduce Motion on.
    @MainActor var calm: Animation? { UIAccessibility.isReduceMotionEnabled ? nil : animation }
    var animation: Animation { .timingCurve(curve.x1, curve.y1, curve.x2, curve.y2, duration: seconds).delay(delay) }
}

extension Animation {
    /// MOTION 8: the sheets' spring (damping .78, about 2 % past the line at 55 % of 440 ms).
    static var sheetIn: Animation { .interpolatingSpring(mass: 1, stiffness: Motion.sheetStiffness, damping: Motion.sheetSpringDamping) }
}

/// The current app's hold-still for screenshots: running motion is never caught half way.
enum MotionShots {
    #if DEBUG
    /// The screen asked for (-PMScreen). A release build never reads it: nil there.
    static let screen: String? = UserDefaults.standard.string(forKey: "PMScreen")
    static let still = UserDefaults.standard.string(forKey: "PMScreen") != nil
    /// -PMScreen launch: the launch curtain held on one frame, -PMCurtainMs in (0: the launch image's picture).
    static let launchStill = UserDefaults.standard.string(forKey: "PMScreen") == "launch"
    static let curtainMs = UserDefaults.standard.double(forKey: "PMCurtainMs")
    #else
    static let screen: String? = nil
    static let still = false
    static let launchStill = false
    static let curtainMs = 0.0
    #endif
}

// MARK: rows rising on a tab change, the hero's intro, bars growing

private struct RiseValue { var opacity: Double = 1; var y: Double = 0 }

/// The tab's rows rise as it opens (MOTION 7): 300 ms, 30 ms apart, from 10 pt; the first nine
/// rows only. A row that appears while the tab is not changing does not move. A tab's page kept
/// built and shown again by a tap plays as it is shown (as the peek turns into the open tab). Here and in the
/// hero's intro, the bars and the count-ups: nothing plays on the swipe's peek, and nothing plays
/// again when that page lands (the same view stays; switchTab(landed:) marks nothing fresh).
private struct Rise: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.tabPeek) private var peek
    let index: Int
    @State private var trigger = 0
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: RiseValue(), trigger: trigger) { c, v in
                c.opacity(v.opacity).offset(y: v.y)
            } keyframes: { _ in
                let t = Motion.tabRise, d = Motion.tabRiseDelayMs(index) / 1000
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0); LinearKeyframe(0, duration: d); LinearKeyframe(1, duration: t.seconds, timingCurve: t.curve.unitCurve)
                }
                KeyframeTrack(\.y) {
                    MoveKeyframe(Motion.tabRiseFrom); LinearKeyframe(Motion.tabRiseFrom, duration: d); LinearKeyframe(0, duration: t.seconds, timingCurve: t.curve.unitCurve)
                }
            }
            .onAppear { if !reduce, !peek, index < Motion.riseRows, app.rising { trigger += 1 } }
            // A kept page shown again by a tap (RootView keeps each tab's page built) plays as a new one did.
            .onChange(of: peek) { if !reduce, !peek, index < Motion.riseRows, app.rising { trigger += 1 } }
            .launchIn(.row(index))
    }
}

/// The hero's pieces (label, figure, caption, button) rise from 6 pt at 40 % as a tab or view
/// opens, 20 ms apart (the Studio hero intro).
private struct HeroIntro: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.tabPeek) private var peek
    let index: Int
    @State private var trigger = 0
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: RiseValue(), trigger: trigger) { c, v in
                c.opacity(v.opacity).offset(y: v.y)
            } keyframes: { _ in
                let t = Motion.heroIntro, d = Motion.heroIntroDelayMs(index) / 1000
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(Motion.heroIntroOpacity); LinearKeyframe(Motion.heroIntroOpacity, duration: d)
                    LinearKeyframe(1, duration: t.seconds, timingCurve: t.curve.unitCurve)
                }
                KeyframeTrack(\.y) {
                    MoveKeyframe(Motion.heroIntroFrom); LinearKeyframe(Motion.heroIntroFrom, duration: d)
                    LinearKeyframe(0, duration: t.seconds, timingCurve: t.curve.unitCurve)
                }
            }
            .onAppear { if !reduce, !peek, app.fresh { trigger += 1 } }
            .onChange(of: app.freshToken) { if !reduce, !peek, app.fresh { trigger += 1 } }
            .onChange(of: peek) { if !reduce, !peek, app.fresh { trigger += 1 } }
    }
}

/// A bar grows from the baseline: 560 ms, starting 200 ms in, min(18, 400 / n) ms apart.
private struct GrowBar: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.tabPeek) private var peek
    let index: Int, count: Int
    @State private var trigger = 0
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 1.0, trigger: trigger) { c, s in
                c.scaleEffect(x: 1, y: s, anchor: .bottom)
            } keyframes: { _ in
                let t = Motion.bars, d = Motion.barDelayMs(index, of: count) / 1000
                KeyframeTrack {
                    MoveKeyframe(0.0); LinearKeyframe(0.0, duration: d); LinearKeyframe(1.0, duration: t.seconds, timingCurve: t.curve.unitCurve)
                }
            }
            .onAppear { if !reduce, !peek, app.fresh { trigger += 1 } }
            .onChange(of: app.freshToken) { if !reduce, !peek, app.fresh { trigger += 1 } }
            .onChange(of: peek) { if !reduce, !peek, app.fresh { trigger += 1 } }
    }
}

extension View {
    /// One of a tab's top-level rows, `index` from the top.
    func rise(_ index: Int) -> some View { modifier(Rise(index: index)) }
    /// One of the hero's pieces, `index` in reading order.
    func heroIntro(_ index: Int) -> some View { modifier(HeroIntro(index: index)) }
    /// Bar `index` of `count`, growing from its bottom edge.
    func growBar(_ index: Int, of count: Int) -> some View { modifier(GrowBar(index: index, count: count)) }
}

/// Progress 0…1 over `ms` each time the tab or view is fresh (1 when still), for count-ups and
/// the Charge gauge.
struct FreshTimeline<Content: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.tabPeek) private var peek
    var ms: Double = Motion.countUpMs
    @ViewBuilder let content: (Double) -> Content
    @State private var start: Date? = nil
    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: start == nil)) { ctx in
            content(start.map { min(1, ctx.date.timeIntervalSince($0) * 1000 / ms) } ?? 1)
        }
        .onAppear { play() }
        .onChange(of: app.freshToken) { play() }
        .onChange(of: peek) { play() }
        .task(id: start) {
            guard let s = start else { return }
            try? await Task.sleep(for: .milliseconds(Int(ms) + 50))
            if start == s { start = nil }
        }
    }
    private func play() { if !reduce, !peek, app.fresh { start = Date() } }
}

/// A number that counts up from 0 as its tab opens (800 ms, 1 - (1 - k)³), the text exactly as
/// given at the end.
struct CountUp<Label: View>: View {
    let text: String
    var ms: Double = Motion.countUpMs
    @ViewBuilder let label: (String) -> Label
    var body: some View {
        if Motion.counts(text) {
            FreshTimeline(ms: ms) { k in label(Motion.countUp(text, k)) }
        } else {
            label(text)
        }
    }
}

// MARK: presses

/// Buttons press down under the finger (scale .97, 82 %, 140 ms); the tab bar's to .92; pills
/// and the big buttons to .95 and 86 % over 120 ms. A press is felt as a light tap when it completes
/// as a tap (the web buzzes on click), a tab bar press too.
///
/// The buzz goes in the button's own action: an inner Button whose action buzzes, then triggers
/// the real one. (It was a TapGesture beside the button; on iOS 18 that gesture takes the tap and
/// the button's action never runs, so no button worked on the phone.)
struct StudioPress: PrimitiveButtonStyle {
    enum Kind { case plain, pill, nav }
    var kind: Kind = .plain
    var feel: Haptic = .tap
    func makeBody(configuration: Configuration) -> some View {
        #if DEBUG
        if Self.oldTap {
            // -PMOldPress YES (CI's tap check): the buzz as a TapGesture beside the button, as before.
            return AnyView(Button { configuration.trigger() } label: { configuration.label }
                .buttonStyle(StudioPressLook(kind: kind, oldTapFeel: feel)))
        }
        #endif
        return AnyView(Button {
            Haptics.play(feel)
            configuration.trigger()
        } label: {
            configuration.label
        }
        .buttonStyle(StudioPressLook(kind: kind)))
    }
    #if DEBUG
    static let oldTap = UserDefaults.standard.bool(forKey: "PMOldPress")
    #endif
}

/// How a Studio button looks while pressed (StudioPress).
struct StudioPressLook: ButtonStyle {
    var kind: StudioPress.Kind = .plain
    var oldTapFeel: Haptic? = nil
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        let p = configuration.isPressed
        let (scale, op, t): (Double, Double, MotionTiming) = switch kind {
        case .plain: (Motion.pressScale, Motion.pressOpacity, Motion.press)
        case .pill: (Motion.pillPressScale, Motion.pillPressOpacity, Motion.pillPress)
        case .nav: (Motion.navPressScale, 1, Motion.press)
        }
        let look = configuration.label
            .scaleEffect(p && !reduce ? scale : 1)
            .opacity(p ? op : 1)
            .animation(t.animation, value: p)
        if let f = oldTapFeel {
            look.simultaneousGesture(TapGesture().onEnded { Haptics.play(f) })
        } else {
            look
        }
    }
}

extension PrimitiveButtonStyle where Self == StudioPress {
    static var studio: StudioPress { StudioPress() }
    static var studioPill: StudioPress { StudioPress(kind: .pill) }
    static var studioNav: StudioPress { StudioPress(kind: .nav) }
    /// A segment, chip or toggle: the picker detent rather than a tap.
    static var studioTick: StudioPress { StudioPress(feel: .tick) }
}

// MARK: sheets

/// The dim behind a sheet: in over 240 ms, out over 180 ms; a 6 pt blur.
/// With Reduce Transparency the blur goes and the dim is a plain, darker one.
struct SheetScrim: View {
    let close: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var solid
    /// With the keyboard up, a tap puts it away and keeps the sheet (and what was typed).
    @State private var keyboardUp = false
    var body: some View {
        let dim = Color(red: 12 / 255, green: 13 / 255, blue: 11 / 255)
        Group {
            if solid { Rectangle().fill(dim.opacity(max(Motion.scrimOpacity, 0.7))) }
            else { Rectangle().fill(.ultraThinMaterial).overlay(dim.opacity(Motion.scrimOpacity)) }
        }
        .ignoresSafeArea().onTapGesture(perform: tap)
        .modifier(KeyboardUp(up: $keyboardUp))
        .accessibilityElement().accessibilityLabel("Close").accessibilityAddTraits(.isButton)
        .accessibilityAction { close() }
    }
    private func tap() {
        if keyboardUp { hideKeyboard() } else { close() }
    }
}

extension AnyTransition {
    static func scrim(reduce: Bool) -> AnyTransition {
        reduce ? .identity : .asymmetric(insertion: .opacity.animation(Motion.scrimIn.animation), removal: .opacity.animation(Motion.scrimOut.animation))
    }
    /// A sheet comes up on the spring and goes back down quickly.
    static func sheet(reduce: Bool) -> AnyTransition {
        reduce ? .identity : .asymmetric(insertion: .move(edge: .bottom).animation(.sheetIn), removal: .move(edge: .bottom).animation(Motion.sheetOut.animation))
    }
    /// An opened page slides in from the right (400 ms).
    static func page(reduce: Bool) -> AnyTransition {
        reduce ? .identity : .asymmetric(insertion: .move(edge: .trailing).animation(Motion.pageSlide.animation), removal: .identity)
    }
}

/// A sheet's title settles in just after the panel: 8 pt, 300 ms, 140 ms in.
private struct SheetTitleRise: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var trigger = 0
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: RiseValue(), trigger: trigger) { c, v in c.opacity(v.opacity).offset(y: v.y) } keyframes: { _ in
                let t = Motion.sheetTitle
                KeyframeTrack(\.opacity) { MoveKeyframe(0); LinearKeyframe(0, duration: t.delay); LinearKeyframe(1, duration: t.seconds, timingCurve: t.curve.unitCurve) }
                KeyframeTrack(\.y) { MoveKeyframe(8); LinearKeyframe(8, duration: t.delay); LinearKeyframe(0, duration: t.seconds, timingCurve: t.curve.unitCurve) }
            }
            .onAppear { if !reduce && !MotionShots.still { trigger += 1 } }
    }
}

/// A section opened inside Build or Settings slides 44 pt in from the side it opens to and fades
/// in (340 ms); going back comes from the left.
private struct SectionSlide: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let depth: Int
    @State private var trigger = 0
    @State private var from: Double = 44
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: RiseValue(), trigger: trigger) { c, v in c.opacity(v.opacity).offset(x: v.y) } keyframes: { _ in
                let t = Motion.sectionSlide
                KeyframeTrack(\.opacity) { MoveKeyframe(0); LinearKeyframe(1, duration: t.seconds, timingCurve: t.curve.unitCurve) }
                KeyframeTrack(\.y) { MoveKeyframe(from); LinearKeyframe(0, duration: t.seconds, timingCurve: t.curve.unitCurve) }
            }
            .onChange(of: depth) { was, now in
                guard !reduce else { return }
                from = now > was ? Motion.sectionSlideFrom : -Motion.sectionSlideFrom
                trigger += 1
            }
    }
}

extension View {
    func sheetTitleRise() -> some View { modifier(SheetTitleRise()) }
    /// Slides in as `depth` (the page stack's length) changes.
    func sectionSlide(depth: Int) -> some View { modifier(SectionSlide(depth: depth)) }
}

// MARK: the toast

/// The toast: in from 22 pt below, the move in three steps over 120 ms and the fade in two over
/// 100 ms; felt as a success (or an error) as it says it.
struct ToastPill<Trailing: View>: View {
    let text: String
    let theme: Theme
    var error = false
    /// VoiceOver says the words as it shows (off where the caller already said them).
    var speak = true
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shownAt: Date? = nil
    /// toastEntryOffset: up from below after a tap low on the screen, down from above after one high on it.
    @State private var from = Motion.toastFrom
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: shownAt == nil || reduce)) { ctx in
            let ms = shownAt.map { ctx.date.timeIntervalSince($0) * 1000 } ?? 1e9
            let op = reduce ? min(1, ms / Motion.toastOpacityMs) : Motion.steps(ms / Motion.toastOpacityMs, Motion.toastOpacitySteps)
            let mv = reduce ? 1 : Motion.steps(ms / Motion.toastMoveMs, Motion.toastMoveSteps)
            HStack(spacing: 14) {
                Text(text).studio(13, 500).foregroundStyle(theme.paper)
                trailing()
            }
            .padding(.horizontal, 18).padding(.vertical, 11)
            // A long message is a rounded box inside the gutters, not a pill to the edges.
            .background(RoundedRectangle(cornerRadius: 21, style: .continuous).fill(theme.ink))
            .padding(.horizontal, gutter)
            .opacity(op)
            .offset(y: from * (1 - mv))
        }
        .onAppear {
            from = Motion.toastOffset(lastTapY: TapTracker.lastY, screenHeight: TapTracker.screenHeight)
            Haptics.play(error ? .error : .success)
            if speak { AccessibilityNotification.Announcement(text).post() }
            if !MotionShots.still { shownAt = Date() }
        }
        .task(id: shownAt) { if shownAt != nil { try? await Task.sleep(for: .milliseconds(200)); shownAt = nil } }
    }
}

extension ToastPill where Trailing == EmptyView {
    init(text: String, theme: Theme, error: Bool = false) { self.init(text: text, theme: theme, error: error) { EmptyView() } }
}
