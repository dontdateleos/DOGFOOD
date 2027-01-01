import SwiftUI

/* The Studio look, from spec/tokens.json: White and Studio Black, Urbanist for headlines and big numbers and
   Inter at the weights the tokens give for the rest, a colour band per tab, black cards with one acid accent, black pill buttons, a 22 pt side gutter. Sizes are the
   current app's CSS pixels, which are points on the phone. */
enum StudioMode: String { case white, black }

struct Theme: Equatable {
    var mode: StudioMode
    /// The colour this copy of the theme draws on (`on`): in White the band (words white, ink on Plan's lime and Fuel's
    /// orange), in Studio Black that colour's glow on the black (words white on all five). Nil on the paper.
    var ground: Color? = nil
    /// The tab whose page this is: in White its paper is the foot of that tab's wash (Wash.swift).
    var wash: Tab? = nil

    /// A page opened from a tab: in White the whole page is that tab's wash, Train's violet from the top too (its own front is white there).
    private(set) var page = false
    func page(_ tab: Tab) -> Theme { var t = self; t.wash = tab; t.page = true; return t }
    func washed(_ tab: Tab) -> Theme { var t = self; t.wash = tab; return t }
    /// Train from its session down: the ground is a violet near black in White too, so everything on it is Studio Black's.
    var low: Theme { var t = self; if wash == .train, mode == .white { t.mode = .black; t.deep = true }; return t }
    /// On the dark foot of White's Train.
    private(set) var deep = false
    /// On a coloured wash a small dot has a white ring, so its colour reads.
    var ringed: Bool { mode == .white && ground == nil && wash != nil && (page || wash != .train) }
    /// The black Train's page starts on in Studio Black.
    static let trainTop = Color(hex: 0x050505)

    /// The same theme for what sits on a band.
    func on(_ band: Color?) -> Theme { var t = self; t.ground = band; return t }
    func on(_ tab: Tab) -> Theme { on(tab.band) }

    /// Small words under a page's figure, part way down its wash: white still on Train's violet, ink on the others.
    func under(_ tab: Tab) -> Theme { tab == .train ? on(tab) : self }

    // tokens.themes.<mode>.vars
    var paper: Color {
        if let g = ground { return mode == .black ? g.mixed(with: Color(hex: 0x0B0B0B), amount: 0.8) : darkWords ? g : g.mixed(with: Color(hex: 0x111111), amount: 0.12) }
        if let wash, mode == .white || deep { return page ? wash.pageFoot : wash.foot }
        return mode == .white ? Color(hex: 0xE9E7E2) : Color(hex: 0x0B0B0B)
    }
    var ink: Color {
        if ground != nil { return darkWords ? Color(hex: 0x111111) : Color.white }
        return mode == .black ? Color(hex: 0xEFEDE8) : Color(hex: 0x111111)
    }
    /// Plan's lime and Fuel's orange are too light for white words; their glow in Studio Black is not.
    private var darkWords: Bool { mode == .white && tab?.darkWords ?? false }
    private var tab: Tab? { ground.flatMap { g in Tab.allCases.first { $0.band == g } } }

    /// A main button: acid on a band (black on Plan's lime, where acid would not show), ink on the paper; its words.
    var pill: Color { tab.map { $0 == .build && mode == .white ? Color(hex: 0x111111) : Theme.acid } ?? ink }
    var pillWords: Color { tab.map { $0 == .build && mode == .white ? Color.white : Theme.onAcid } ?? paper }
    /// A chart's bars on the paper. In White: ink, the current one in the tab's colour (the accent is
    /// too light for that page). In Black: the accent, the current one white.
    func bar(_ tab: Tab, now: Bool = false) -> Color {
        if mode == .white { return !now ? ink : tab == .build ? accent(tab) : tab.band }
        return now ? Color.white : tab.pop
    }
    /// The one accent, the same on every tab: the button on a lit card, how full something is, today.
    static let acid = Color(hex: 0xC8FF00)
    static let onAcid = Color(hex: 0x111111)
    /// A lit card (the session you are on, Sleep, a card opened in place, a chart): black with white
    /// words and an acid button in White; the other way round in Black, where the paper is black.
    var lit: (ground: Color, words: Color, button: Color, onButton: Color) {
        mode == .white ? (Color(hex: 0x111111), Color.white, Theme.acid, Theme.onAcid)
            : (Color(hex: 0xEFEDE8), Color(hex: 0x111111), Color(hex: 0x111111), Color(hex: 0xEFEDE8))
    }
    /// --st-line: ink at 34% (stronger on a band).
    var line: Color { ink.opacity(ground != nil ? 0.6 : 0.34) }
    /// --st-dim: ink at 62% (nearly full on a band, so small words read).
    var dim: Color { ink.opacity(ground != nil ? 0.92 : 0.62) }
    /// The tab bar's top rule.
    var navLine: Color { mode == .white ? Color.black.opacity(0.12) : Color(hex: 0x2D2D2D) }
    /// A number box on a set row (kg, reps).
    var field: Color { ink.opacity(0.08) }
    /// The one red: errors, a delete that is armed, a change for the worse, the Low band.
    /// Deeper on White, where small words in it have to read.
    var bad: Color { Color(hex: mode == .white ? 0xB81D18 : 0xE5322D) }

    /// A tab's band as the page shows it: the same strength in both themes.
    func band(_ tab: Tab) -> Color { tab.band }
    /// Words in the tab's colour (the active tab's name, Today, the session's title in Black).
    func accent(_ tab: Tab) -> Color { mode == .white ? tab.band.mixed(with: Color(hex: 0x111111), amount: 0.55) : tab.band.mixed(with: Color(hex: 0xEFEDE8), amount: 0.35) }
    /// A bar that is not the current one, on a band or the paper: strong enough to read on a bright
    /// band in White.
    var barMuted: Color { ink.opacity(0.5) }
    /// How strong a quiet caps label is.
    var labelOpacity: Double { ground != nil ? 1 : mode == .white ? 0.85 : 0.62 }

    /// A session card (the week's, the stack in History): the one that matters now in ink, the rest plain tiles.
    func card(lead: Bool) -> (ground: Color, words: Color) {
        lead ? (ink, paper) : (mode == .white ? Color.white : Color(hex: 0x1A1A1A), ink)
    }
    /// The loud screens (the full-screen moments, Session done, the share card): the poster itself, the
    /// same in both themes. White words (ink on lime and orange); the picture and the main button in the accent.
    func moment(_ tab: Tab) -> (ground: Color, words: Color, pop: Color, onPop: Color) {
        (tab.band, tab.darkWords ? Color(hex: 0x111111) : Color.white, tab.pop, tab.onPop)
    }
}

/// The tabs, as the current app's Studio tab bar reads them (minus cut features).
enum Tab: String, CaseIterable, Identifiable {
    case train, fuel, recover, build, track
    var id: String { rawValue }
    var label: String { ["train": "Train", "fuel": "Fuel", "recover": "Recover", "build": "Plan", "track": "Progress"][rawValue]! }
    /// The five colours, sampled from the owner's posters.
    var band: Color {
        switch self {
        case .train: return Color(hex: 0x7D17F5)
        case .fuel: return Color(hex: 0xFF5A1F) // the studio's orange, the same in every Thinkswim app
        case .recover: return Color(hex: 0x3F8CF6)
        case .build: return Color(hex: 0xA9FC4F)
        case .track: return Color(hex: 0xD739EE)
        }
    }
    /// Words on the band are ink, not white.
    var darkWords: Bool { self == .build || self == .fuel }
    /// The accent, the same on every tab (`Theme.acid`): fills, chips, the charts in Black.
    var pop: Color { Theme.acid }
    /// Words on it.
    var onPop: Color { Theme.onAcid }
}

/// The app's type: Urbanist for a headline or a big number (owner, 31 December 2026), Inter for the words.
/// Urbanist's digits differ in width, so a clock that ticks stays in Inter (`steady`).
///
/// Text follows the phone's text size (Settings › Accessibility › Display & Text Size): at the
/// default size every point size is exactly as written; bigger settings grow it, as far as
/// `Inter.largestType` (RootType caps the whole app there). Reading text scales like body text;
/// titles of 24 to 39 pt grow less (as a large title does); the hero numbers of 40 pt and up stay
/// as they are, since they are already large and sit in fixed-height rows.
enum Inter {
    /// The biggest text size the app follows. Past this, rows and heroes would break.
    static let largestType: DynamicTypeSize = .accessibility1

    static func big(_ size: CGFloat, _ weight: Int) -> Bool { size >= 24 || size >= 20 && weight <= 300 }

    static func font(_ size: CGFloat, _ weight: Int = 500, steady: Bool = false) -> Font {
        let name = big(size, weight) && !steady ? (weight <= 400 ? "Urbanist-Regular" : "Urbanist-Medium") : weight <= 200 ? "Inter-ExtraLight" : weight <= 300 ? "Inter-Light" : weight <= 400 ? "Inter-Regular" : "Inter-Medium"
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
    /// One line of Studio type at a size and weight, letter-spaced. The spacing is written for Inter: Urbanist
    /// is narrower and takes less of it.
    func studio(_ size: CGFloat, _ weight: Int = 500, tracking: CGFloat = 0, steady: Bool = false) -> some View {
        self.font(Inter.font(size, weight, steady: steady)).tracking(Inter.big(size, weight) && !steady && tracking < 0 ? tracking * 0.65 : tracking)
    }
    /// A small label in the headline's face: the names beside Train's figure.
    func urbanist(_ size: CGFloat, medium: Bool = true) -> some View {
        self.font(.custom(medium ? "Urbanist-Medium" : "Urbanist-Regular", size: size, relativeTo: .body))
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
