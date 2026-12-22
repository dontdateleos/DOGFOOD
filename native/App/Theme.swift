import SwiftUI

/* The Studio look, from spec/tokens.json: White and Studio Black, Inter at the weights the
   tokens give, a colour band per tab, black pill buttons, a 22 pt side gutter. Sizes are the
   current app's CSS pixels, which are points on the phone. */
enum StudioMode: String { case white, black }

struct Theme: Equatable {
    var mode: StudioMode
    /// Settings › Appearance › Colours: Double gives every tab a second colour; Original is one colour and ink.
    var double = false
    /// The tab whose colours the page wears (`on`); nil keeps ink.
    var tab: Tab? = nil
    func on(_ t: Tab) -> Theme { var c = self; c.tab = t; return c }

    /// Double: the big number, main buttons, the picked tab, switch and pill. The tab's deep colour on
    /// White, its bright one on Black. Original: ink.
    var key: Color {
        guard double, let t = tab else { return ink }
        return mode == .white ? t.deep : t.band
    }
    /// Words on a `key` fill.
    var onKey: Color {
        guard double, let t = tab else { return paper }
        return mode == .white ? paper : t.ground
    }

    // tokens.themes.<mode>.vars
    var paper: Color { mode == .white ? Color(hex: 0xE9E7E2) : Color(hex: 0x0B0B0B) }
    var ink: Color { mode == .white ? Color(hex: 0x111111) : Color(hex: 0xEFEDE8) }
    /// --st-line: ink at 34%.
    var line: Color { ink.opacity(0.34) }
    /// --st-dim: ink at 62%.
    var dim: Color { ink.opacity(0.62) }
    /// The tab bar's top rule.
    var navLine: Color { mode == .white ? Color.black.opacity(0.12) : Color(hex: 0x2D2D2D) }
    /// A number box on a set row (kg, reps).
    var field: Color { ink.opacity(0.08) }
    /// The settings button: dark in both themes.
    var gear: Color { Color(hex: 0x111111) }
    /// The one red: errors, a delete that is armed, a change for the worse, the Low band.
    var bad: Color { Color(hex: 0xE5322D) }

    /// A tab's band as the page shows it: full in White, 30% over the paper in Black.
    func band(_ tab: Tab) -> Color { mode == .white ? tab.band : double ? tab.ground : tab.band.mixed(with: Color(hex: 0x0B0B0B), amount: 0.7) }
    /// Words in the tab's colour (the active tab's name, Today, the session's title in Black).
    func accent(_ tab: Tab) -> Color { mode == .black ? tab.band : double ? tab.deep : tab.band.mixed(with: Color(hex: 0x111111), amount: 0.55) }
    /// A bar that is not the current one, on a band or the paper: strong enough to read on a bright
    /// band in White and on the darkened band in Black.
    var barMuted: Color { ink.opacity(0.5) }
    /// How strong a quiet caps label is: stronger in White, where it often sits on a bright band.
    var labelOpacity: Double { mode == .white ? 0.85 : 0.62 }
    /// The big title or number on the band: ink in White (the deep colour in Double), the band colour in Black.
    func title(_ tab: Tab) -> Color { mode == .black ? tab.band : double ? tab.deep : ink }

    /// A session card (the week's, the stack in History, the share card).
    struct Card { var ground: Color, words: Color, chip: Color, chipWords: Color }
    /// `lead`: the one that matters now. In Double each kind has its own two colours, the same in both themes.
    func card(_ kind: String, lead: Bool) -> Card {
        let black = Color(hex: 0x111111)
        guard double else {
            let ground = lead ? ink : mode == .white ? Color.white : Color(hex: 0x1A1A1A)
            return Card(ground: ground, words: lead ? paper : ink, chip: (tab ?? .train).band, chipWords: black)
        }
        switch kind {
        case "run", "cardio": return Card(ground: Tab.build.band, words: Color(hex: 0x0F2BE0), chip: Tab.fuel.band, chipWords: black)
        case "mobility": return Card(ground: Tab.recover.band, words: Color(hex: 0x1A1FD6), chip: Tab.build.band, chipWords: black)
        default: return Card(ground: Tab.fuel.band, words: Color(hex: 0x5A0FC0), chip: Tab.recover.band, chipWords: black)
        }
    }
    /// The full-screen moments and the share card: a bright ground with a strong second colour; Black swaps the two.
    func moment(_ tab: Tab) -> (ground: Color, words: Color) {
        guard double else { return (tab.band, Color(hex: 0x111111)) }
        let strong: Color = tab == .fuel ? Color(hex: 0x5A0FC0) : tab == .recover ? Color(hex: 0x1A1FD6) : Color(hex: 0x2A12C8)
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
    /// tokens.tabs.<tab>.band
    var band: Color {
        switch self {
        case .train: return Color(hex: 0xFF5C8A)
        case .fuel: return Color(hex: 0xFF8A00)
        case .recover: return Color(hex: 0x3EC6FF)
        case .build: return Color(hex: 0x7BE04A)
        case .track: return Color(hex: 0xB26BFF)
        }
    }
    /// The second colour in Double, on White.
    var deep: Color {
        switch self {
        case .train: return Color(hex: 0x4A0A5E)
        case .fuel: return Color(hex: 0x5C0A2E)
        case .recover: return Color(hex: 0x0B1C7A)
        case .build: return Color(hex: 0x0B3B8C)
        case .track: return Color(hex: 0x2A0F78)
        }
    }
    /// The deep colour as Double's band on Black.
    var ground: Color { self == .fuel ? Color(hex: 0x640D34) : deep }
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
