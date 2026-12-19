import SwiftUI

/* The Studio look, from spec/tokens.json: White and Studio Black, Inter at the weights the
   tokens give, a colour band per tab, black pill buttons, a 22 pt side gutter. Sizes are the
   current app's CSS pixels, which are points on the phone. */
enum StudioMode: String { case white, black }

struct Theme: Equatable {
    var mode: StudioMode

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

    /// A tab's band as the page shows it: full in White, 30% over the paper in Black.
    func band(_ tab: Tab) -> Color { mode == .white ? tab.band : tab.band.mixed(with: Color(hex: 0x0B0B0B), amount: 0.7) }
    /// Words in the tab's colour (the active tab's name, Today, the session's title in Black).
    func accent(_ tab: Tab) -> Color { mode == .white ? tab.band.mixed(with: Color(hex: 0x111111), amount: 0.55) : tab.band }
    /// The session title on the band: ink in White, the band colour in Black.
    func title(_ tab: Tab) -> Color { mode == .white ? ink : tab.band }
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
}

/// Inter at the weights the Studio look uses: 200, 300, 400 and 500.
enum Inter {
    static func font(_ size: CGFloat, _ weight: Int = 500) -> Font {
        let name = weight <= 200 ? "Inter-ExtraLight" : weight <= 300 ? "Inter-Light" : weight <= 400 ? "Inter-Regular" : "Inter-Medium"
        return .custom(name, fixedSize: size)
    }
}

extension Text {
    /// One line of Studio type: Inter at a size and weight, letter-spaced, optionally in capitals.
    func studio(_ size: CGFloat, _ weight: Int = 500, tracking: CGFloat = 0) -> some View {
        self.font(Inter.font(size, weight)).tracking(tracking)
    }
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
