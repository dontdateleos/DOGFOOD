import SwiftUI
import AppCore

/* A GOAL'S PAGE AND A SKILL'S PAGE (owner, 1 January 2027): Plan's wash from edge to edge in White, in Studio
   Black its lime behind the headline and the black page under it. And the plain rows these pages and Settings
   are made of: a title, one quiet line, a hairline over it. */

struct WashPage<Header: View, Content: View>: View {
    @Environment(AppModel.self) private var app
    /// The status bar's height where the page reaches the top of the phone; nil in a cover, which keeps
    /// to the safe area (and has no contour lines of its own, so the page draws them).
    var topInset: CGFloat? = nil
    let back: () -> Void
    /// A view id to scroll to (its bottom on screen) when the page opens (screenshots).
    var scrollTo: String? = nil
    @ViewBuilder let header: (Theme) -> Header
    @ViewBuilder let content: (Theme) -> Content

    var body: some View {
        let theme = app.theme.washed(.build)
        let white = theme.mode == .white
        let top: Theme = white ? theme : theme.on(.build)
        GeometryReader { geo in
            let inset: CGFloat = topInset ?? geo.safeAreaInsets.top
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        head(top, theme, white: white, inset: inset)
                        content(theme)
                        Spacer(minLength: 28)
                        Colophon(theme: theme).padding(.bottom, 40)
                    }
                    .frame(minHeight: max(0, geo.size.height - inset), alignment: .top)
                    .padding(.top, topInset ?? 0)
                }
                .overlay(alignment: .top) {
                    TabStrip(theme: theme, tab: .build, height: inset).offset(y: topInset == nil ? -inset : 0)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onAppear {
                    if topInset == nil { StatusBarWords.refresh() }
                    guard let id = scrollTo else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
        }
        .background { ground(theme, white: white).ignoresSafeArea() }
        .swipeBack(back)
    }

    @ViewBuilder private func head(_ top: Theme, _ theme: Theme, white: Bool, inset: CGFloat) -> some View {
        let words = VStack(alignment: .leading, spacing: 0) {
            BigPageTop(theme: top, back: back)
            header(top)
        }
        if white { words.frame(maxWidth: .infinity, alignment: .leading) }
        else { words.bandTop(theme.band(.build), paper: theme.paper, inset: inset) }
    }

    private func ground(_ theme: Theme, white: Bool) -> some View {
        let lines = ContourRules.mode(app.records.string("studio:contours"))
        // Over a clear page, so the wash (taller than the phone) starts at the top and is cut at the foot.
        return Color.clear.overlay(alignment: .top) {
            ZStack(alignment: .top) {
                PageGround(theme: theme, tab: .build)
                if white { Wash(tab: .build, turn: 0) }
            }
        }
        .overlay {
            if topInset == nil, lines != "off" {
                ContourLayer(theme: theme, seed: ContourRules.seed(Tab.build.rawValue), amp: app.contourAmp, mode: lines).opacity(0.45)
            }
        }
        .clipped()
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A plain row: what it is, one quiet line, a chevron where it opens something. `big`: the front of Settings.
struct PlainRow: View {
    let theme: Theme
    let title: String
    var sub: String? = nil
    var big = false
    var chevron = true
    var tint: Color? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: big ? 4 : 3) {
                        Text(title).studio(big ? 22 : 17, 500).foregroundStyle(tint ?? theme.ink)
                        if let s = sub, !s.isEmpty {
                            Text(s).studio(13.5, 500).foregroundStyle(theme.dim).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if chevron { RowChevron(theme: theme) }
                }
                .padding(.vertical, 10).frame(minHeight: big ? 83 : 67)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(title, sub))
    }
}

/// A row that opens in place, its chevron turning down.
struct FoldRow: View {
    let theme: Theme
    let title: String
    var sub: String? = nil
    let open: Bool
    let action: () -> Void
    private var angle: Double { open ? 90 : 0 }
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).studio(16, 500).foregroundStyle(theme.ink)
                        if let s = sub { Text(s).studio(13, 500).foregroundStyle(theme.dim).multilineTextAlignment(.leading) }
                    }
                    Spacer(minLength: 0)
                    RowChevron(theme: theme).rotationEffect(.degrees(angle))
                }
                .padding(.vertical, 8).frame(minHeight: 55)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(title, sub))
        .accessibilityValue(open ? "Open" : "Closed")
    }
}

/// A row with a switch: the whole row flips it.
struct SwitchRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let theme: Theme
    let title: String
    let sub: String
    let on: Bool
    let action: () -> Void
    private var fill: Color { on ? theme.ink : theme.ink.opacity(0.2) }
    private var knob: Color { on && theme.mode == .black ? Color(hex: 0x111111) : Color.white }
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).studio(18, 500).foregroundStyle(theme.ink)
                        Text(sub).studio(13, 500).foregroundStyle(theme.dim).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Capsule().fill(fill).frame(width: 48, height: 28)
                        .overlay(alignment: on ? .trailing : .leading) { Circle().fill(knob).frame(width: 24, height: 24).padding(2) }
                        .animation(reduce ? nil : .easeOut(duration: 0.18), value: on)
                }
                .padding(.vertical, 10).frame(minHeight: 75)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studioTick)
        .accessibilityLabel(voice(title, sub))
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Two quiet links on one line, the second against the right.
struct QuietLink: View {
    let title: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).studio(14, 500).foregroundStyle(color).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
    }
}
