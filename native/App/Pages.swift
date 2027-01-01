import SwiftUI
import AppCore

/* The pages behind a row (the current app's stPage): the band, a round back button, the mark at
   the right, a big light title with an optional line in capitals under it; and the short sheet
   (Plan the week, Goals): an outlined back button, a smaller title, a hairline under the band.
   Plus the rows with a chevron, the round tick, the dashed pill and the toast they share. */

/// Settings has no colour: plain paper, so the colours stay the five tabs' own.
let settingsBand: Color? = nil

extension Theme {
    /// Any band colour as the page shows it: the same in both themes.
    /// None is the paper.
    func bandOf(_ c: Color?) -> Color { c ?? paper }
}

struct BigPage<Content: View>: View {
    let theme: Theme
    let band: Color?
    let title: String
    var subtitle: String? = nil
    let topInset: CGFloat
    let back: () -> Void
    /// A view id to scroll to (its bottom on screen) when the page opens (screenshots).
    var scrollTo: String? = nil
    /// A swipe to the right goes back, as the round button does.
    var swipeBack = true
    /// A sentence under the title (the block's week and what it trains).
    var line: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geo in
          ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        BigPageTop(theme: theme.on(band), back: back)
                        BigPageTitle(theme: theme.on(band), title: title, subtitle: subtitle)
                        if let l = line {
                            Text(l).studio(14, 500).foregroundStyle(theme.on(band).ink).fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, gutter).padding(.top, 8)
                        }
                    }
                    .bandTop(theme.bandOf(band), paper: theme.paper, inset: topInset)
                    content()
                    Spacer(minLength: 28)
                    Color.clear.frame(height: 40)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
            }
            .overlay(alignment: .top) { StatusBarStrip(color: theme.bandOf(band), height: topInset) }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                guard let id = scrollTo else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(id, anchor: .bottom) }
            }
          }
        }
        .background(theme.paper)
        .swipeBack(swipeBack ? back : nil)
    }
}

/// A page's big light title (short ones bigger, long ones on two lines) and the line in capitals under it.
struct BigPageTitle: View {
    let theme: Theme
    let title: String
    var subtitle: String? = nil
    private var size: CGFloat { title.count <= 9 ? 56 : title.count <= 14 ? 45 : 40 }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).studio(size, 300, tracking: -size * 0.04).foregroundStyle(theme.ink).lineLimit(2).minimumScaleFactor(0.7)
                .lineSpacing(-size * 0.2).frame(maxWidth: 340, alignment: .leading).accessibilityAddTraits(.isHeader)
                .padding(.leading, gutter - 1).padding(.top, 3)
            if let s = subtitle {
                Text(s.uppercased()).studio(11, 500, tracking: 1.0).lineSpacing(2).foregroundStyle(theme.ink)
                    .padding(.leading, gutter).padding(.top, -3)
            }
        }
    }
}

/// The top of a page: the round back button at the left, the mark at the right.
struct BigPageTop: View {
    let theme: Theme
    let back: () -> Void
    var body: some View {
        // The mark 20 pt in from the right edge, whatever the phone's width (390 at the reference).
        ZStack(alignment: .topLeading) {
            RoundIconButton(kind: .back, theme: theme, action: back).offset(x: 14, y: 12)
            LogoMark().fill(theme.ink).frame(width: 24, height: 24)
                .padding(.top, 11).padding(.trailing, 20)
                .frame(maxWidth: .infinity, alignment: .topTrailing)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 58, alignment: .topLeading)
    }
}

/// A pushed page that is not a tab's (Plan the week, Goals, a block's week, Weight, the mobility
/// test, the paywall): the same header as BigPage (band, round back button, the mark at the right,
/// the big light title), laid out inside the safe area.
struct SheetPage<Content: View>: View {
    let theme: Theme
    let band: Color?
    let title: String
    let back: () -> Void
    /// A view id to scroll to (its bottom on screen) when the page opens (screenshots).
    var scrollTo: String? = nil
    /// A swipe to the right goes back, as the round button does.
    var swipeBack = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geo in
          ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        BigPageTop(theme: theme.on(band), back: back)
                        BigPageTitle(theme: theme.on(band), title: title)
                    }
                    .bandTop(theme.bandOf(band), paper: theme.paper, inset: geo.safeAreaInsets.top)
                    content().padding(.top, 34)
                    Spacer(minLength: 28)
                    Color.clear.frame(height: 40)
                }
                .frame(minHeight: geo.size.height - geo.safeAreaInsets.top, alignment: .top)
            }
            .overlay(alignment: .top) {
                StatusBarStrip(color: theme.bandOf(band), height: geo.safeAreaInsets.top).offset(y: -geo.safeAreaInsets.top)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                StatusBarWords.refresh()
                guard let id = scrollTo else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(id, anchor: .bottom) }
            }
          }
        }
        .background(theme.paper.ignoresSafeArea())
        .swipeBack(swipeBack ? back : nil)
    }
}

/// The chevron at the end of a row ("m9 5 7 7-7 7").
struct ForwardChevron: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 9 * s, y: r.minY + 5 * s))
        p.addLine(to: CGPoint(x: r.minX + 16 * s, y: r.minY + 12 * s))
        p.addLine(to: CGPoint(x: r.minX + 9 * s, y: r.minY + 19 * s))
        return p
    }
}

/// A row that opens something: the title in capitals, a line under it, a chevron; a hairline above.
struct ChevronRow: View {
    let theme: Theme
    let title: String
    let sub: String?
    var height: CGFloat = 55
    var subSize: CGFloat = 12
    var subWeight: Int = 400
    var subOpacity: Double = 1
    /// Moves the words up from the middle of the row (the old app's tall rows sit them high).
    var lift: CGFloat = 0
    var titleSize: CGFloat = 11
    var titleTracking: CGFloat = 1.0
    var gap: CGFloat = 2
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: gap) {
                        Text(title.uppercased()).studio(titleSize, 500, tracking: titleTracking)
                        if let s = sub, !s.isEmpty { Text(s).studio(subSize, subWeight).opacity(subOpacity).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .offset(y: -lift)
                    Spacer(minLength: 0)
                    ForwardChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 22).padding(.trailing, 2)
                }
                .foregroundStyle(theme.ink)
                .lineBox(height - 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice(title, sub))
        .accessibilityAddTraits(.isButton)
    }
}

/// The round tick: filled ink with a paper tick when on, a hairline circle when off.
struct TickCircle: View {
    let on: Bool
    let theme: Theme
    var size: CGFloat = 20
    var body: some View {
        ZStack {
            if on {
                Circle().fill(theme.ink)
                TickMark().stroke(theme.paper, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: size * 0.62, height: size * 0.62)
            } else {
                Circle().strokeBorder(theme.ink, lineWidth: 1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A short line that comes up at the foot of the screen for a moment.
struct Toast: View {
    let text: String
    let theme: Theme
    var error = false
    var body: some View {
        ToastPill(text: text, theme: theme, error: error).id(text).padding(.bottom, 90)
    }
}

/// A fold: the label in small capitals and a chevron that turns down when it is open.
struct DisclosureRow: View {
    let theme: Theme
    let title: String
    let open: Bool
    let action: () -> Void
    private var angle: Double { open ? 90 : 0 }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title.uppercased()).studio(11, 500, tracking: 1.0).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ForwardChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 18, height: 18).rotationEffect(.degrees(angle))
            }
            .foregroundStyle(theme.ink).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
        .accessibilityValue(open ? "Open" : "Closed")
    }
}

/// The chevron inside a row that opens something (18 pt, 1.8 stroke); ChevronRow's own is 22 pt.
struct RowChevron: View {
    let theme: Theme
    var body: some View {
        ForwardChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}

/// The band's colour behind the status bar, so a page's words never scroll under the clock.
/// At rest it matches the band beneath it; laid over the top of a scroll view that reaches the top edge.
struct StatusBarStrip: View {
    @Environment(AppModel.self) private var app
    let color: Color
    let height: CGFloat
    var body: some View {
        // In Studio Black the colour is only a glow lower down, so the strip is the page.
        (app.theme.mode == .black ? app.theme.paper : color).frame(height: max(0, height)).frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A pushed page goes back on a swipe to the right (the owner's request, 2026-12-21: "you can't
/// swipe out of the boxes"): clearly sideways, 80 pt or a flick, the same as the round button.
private struct SwipeBack: ViewModifier {
    let back: (() -> Void)?
    func body(content: Content) -> some View {
        content.simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { g in
            guard let back else { return }
            let dx = g.translation.width, dy = abs(g.translation.height)
            guard dx > 0, dy < dx * 0.5, dx > 80 || g.predictedEndTranslation.width > 220 else { return }
            Haptics.play(.tick)
            back()
        })
    }
}
extension View {
    func swipeBack(_ back: (() -> Void)?) -> some View { modifier(SwipeBack(back: back)) }
}
