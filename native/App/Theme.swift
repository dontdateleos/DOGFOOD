import SwiftUI

/* The Studio look, from spec/tokens.json: White and Studio Black, Inter at the weights the
   tokens give, a colour band per tab, black pill buttons, a 22 pt side gutter. Sizes are the
   current app's CSS pixels, which are points on the phone. */
enum StudioMode: String { case white, black }

struct Theme: Equatable {
    var mode: StudioMode
    /// The band this copy of the theme draws on (`on`): words are white (cream in Black) and a
    /// filled pill is white with words in the band's colour. Nil on the paper.
    var ground: Color? = nil

    /// The same theme for what sits on a band.
    func on(_ band: Color) -> Theme { var t = self; t.ground = band; return t }
    func on(_ tab: Tab) -> Theme { on(tab.band) }

    // tokens.themes.<mode>.vars
    var paper: Color {
        if let g = ground { return mode == .white ? g.mixed(with: Color(hex: 0x111111), amount: 0.12) : g.mixed(with: Color(hex: 0x0B0B0B), amount: 0.7) }
        return mode == .white ? Color(hex: 0xE9E7E2) : Color(hex: 0x0B0B0B)
    }
    var ink: Color { mode == .black ? Color(hex: 0xEFEDE8) : ground != nil ? Color.white : Color(hex: 0x111111) }
    /// --st-line: ink at 34% (stronger on a band).
    var line: Color { ink.opacity(ground != nil ? 0.6 : 0.34) }
    /// --st-dim: ink at 62% (nearly full on a band, so small words read).
    var dim: Color { ink.opacity(ground != nil ? 0.92 : 0.62) }
    /// The tab bar's top rule.
    var navLine: Color { mode == .white ? Color.black.opacity(0.12) : Color(hex: 0x2D2D2D) }
    /// A number box on a set row (kg, reps).
    var field: Color { ink.opacity(0.08) }
    /// The settings button: white on the band in White, dark in Black; its glyph the other way.
    var gear: Color { mode == .white && ground != nil ? Color.white : Color(hex: 0x111111) }
    var gearGlyph: Color { mode == .white && ground != nil ? paper : Color.white }
    /// The one red: errors, a delete that is armed, a change for the worse, the Low band.
    var bad: Color { Color(hex: 0xE5322D) }

    /// A tab's band as the page shows it: full in White, 30% over the paper in Black.
    func band(_ tab: Tab) -> Color { mode == .white ? tab.band : tab.band.mixed(with: Color(hex: 0x0B0B0B), amount: 0.7) }
    /// Words in the tab's colour (the active tab's name, Today, the session's title in Black).
    func accent(_ tab: Tab) -> Color { mode == .white ? tab.band.mixed(with: Color(hex: 0x111111), amount: 0.55) : tab.band.mixed(with: Color(hex: 0xEFEDE8), amount: 0.35) }
    /// A bar that is not the current one, on a band or the paper: strong enough to read on a bright
    /// band in White and on the darkened band in Black.
    var barMuted: Color { ink.opacity(0.5) }
    /// How strong a quiet caps label is.
    var labelOpacity: Double { ground != nil ? 1 : mode == .white ? 0.85 : 0.62 }

    /// A session card (the week's, the stack in History): the one that matters now in ink, the rest plain tiles.
    func card(lead: Bool) -> (ground: Color, words: Color) {
        lead ? (ink, paper) : (mode == .white ? Color.white : Color(hex: 0x1A1A1A), ink)
    }
    /// The only two-colour screens: the full-screen moments, Session done and the share card: a bright ground with a strong second colour; Black swaps the two.
    func moment(_ tab: Tab) -> (ground: Color, words: Color) {
        let strong: Color = tab == .fuel ? Color(hex: 0x36077A) : tab == .recover ? Color(hex: 0x0C1080) : Color(hex: 0x1E0A86)
        return mode == .white ? (tab.band, strong) : (strong, tab.band)
    }
}

/// The tabs, as the current app's Studio tab bar reads them (minus cut features).
enum Tab: String, CaseIterable, Identifiable {
    case train, fuel, recover, build, track
    var id: String { rawValue }
    var label: String { ["train": "Train", "fuel": "Fuel", "recover": "Recover", "build": "Plan", "track": "Progress"][rawValue]! }
    /// "01 — Train": the mark at the top of each tab.
    var mark: String { String(format: "%02d", Tab.allCases.firstIndex(of: self)! + 1) + " \u{2014} " + label }
    /// The five colours: strong enough for white words (Plan a deep green for that reason).
    var band: Color {
        switch self {
        case .train: return Color(hex: 0xD739EE)
        case .fuel: return Color(hex: 0xE95428)
        case .recover: return Color(hex: 0x3F8CF6)
        case .build: return Color(hex: 0x0E8F4F)
        case .track: return Color(hex: 0x7D17F5)
        }
    }
}

/// Inter at the weights the Studio look uses: 200, 300, 400 and 500.
///
/// Text follows the phone's text size (Settings › Accessibility › Display & Text Size): at the
/// default size every point size is exactly as written; bigger settings grow it, as far as
/// `Inter.largestType` (RootType caps the whole app there). Reading text scales like body text;
/// titles of 24 to 39 pt grow less (as a large title does); the hero numbers of 40 pt and up stay
/// as they are, since they are already large and sit in fixed-height rows.
enum Inter {
    /// The biggest text size the app follows. Past this, rows and heroes would break.
    static let largestType: DynamicTypeSize = .accessibility1

    static func font(_ size: CGFloat, _ weight: Int = 500) -> Font {
        let name = weight <= 200 ? "Inter-ExtraLight" : weight <= 300 ? "Inter-Light" : weight <= 400 ? "Inter-Regular" : "Inter-Medium"
        if size >= 40 { return .custom(name, fixedSize: size) }
        return .custom(name, size: size, relativeTo: size >= 24 ? .largeTitle : .body)
    }
}

/// The whole app's text size: the phone's, capped at `Inter.largestType`. `forced` sets it to
/// that size whatever the phone says (the largetext screenshot).
struct RootType: ViewModifier {
    var forced = false
    func body(content: Content) -> some View {
        content
            .transformEnvironment(\.dynamicTypeSize) { if forced { $0 = Inter.largestType } }
            .dynamicTypeSize(...Inter.largestType)
    }
}

extension Text {
    /// One line of Studio type: Inter at a size and weight, letter-spaced, optionally in capitals.
    func studio(_ size: CGFloat, _ weight: Int = 500, tracking: CGFloat = 0) -> some View {
        self.font(Inter.font(size, weight)).tracking(tracking)
    }
}

/// A line of text measured to the point at the default text size: exactly `height` there (and
/// at smaller sizes), at least `height` at bigger ones, so grown text gets the room it needs.
struct LineBox: ViewModifier {
    let height: CGFloat
    let alignment: Alignment
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder func body(content: Content) -> some View {
        if type <= .large { content.frame(height: height, alignment: alignment) }
        else { content.frame(minHeight: height, alignment: alignment).fixedSize(horizontal: false, vertical: true) }
    }
}

extension View {
    /// The small capitals over a section or on a quiet button: 11 pt, 500, spaced 1.32.
    func kicker() -> some View { self.font(Inter.font(11, 500)).tracking(1.32) }
    /// The smallest capitals (a label under a figure, a chip's second line): 10 pt, 500, spaced 1.0.
    func micro() -> some View { self.font(Inter.font(10, 500)).tracking(1.0) }

    /// A callout: a thin rule down the left, the words 11 pt in from it (as Weight's and Blocks' notes).
    func calloutRule(_ theme: Theme) -> some View {
        self.padding(.leading, 11)
            .overlay(alignment: .leading) { Rectangle().fill(theme.line).frame(width: 2) }
    }

    /// `.frame(height:)` that gives way when the phone's text is bigger than the default (LineBox).
    func lineBox(_ height: CGFloat, alignment: Alignment = .center) -> some View { modifier(LineBox(height: height, alignment: alignment)) }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
    /// This colour with `amount` of another laid over it (CSS color-mix).
    func mixed(with other: Color, amount: Double) -> Color {
        let a = UIColor(self).rgba, b = UIColor(other).rgba
        return Color(.sRGB, red: a.0 + (b.0 - a.0) * amount, green: a.1 + (b.1 - a.1) * amount, blue: a.2 + (b.2 - a.2) * amount, opacity: 1)
    }
}

extension UIColor {
    var rgba: (Double, Double, Double, Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }
}

/// The 22 pt side gutter.
let gutter: CGFloat = 22
