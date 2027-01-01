import SwiftUI
import AppCore

/* The coloured top every screen shares: in White a band, in Studio Black (owner, 1 January 2027) a soft glow of the
   tab's colour on the black page, never a solid top. `bandTop` lays the band behind a block (a page's title), solid as
   far as the block (its words are white), then a long soft fade the page starts on. A tab's own first
   screen (TabFront.swift) has it at a set height, `BandMetrics.band`. What is drawn on the band takes
   `theme.on(tab)`. */

enum BandMetrics {
    /// A tab's header, under the status bar.
    static let header: CGFloat = 94
    /// The colour behind a tab's first screen, from the top of the phone: solid, then gone.
    /// In Studio Black, where its glow ends.
    @MainActor static func band(_ theme: Theme, _ tab: Tab) -> (solid: CGFloat, end: CGFloat) {
        let h = UIScreen.main.bounds.height
        return theme.mode == .black ? (0, h * 0.84) : (h * 0.3, h * 0.72)
    }
}

/// A tab's colour as light on the black page: an ellipse a little right of the middle, gone by the top, the foot and the
/// sides of its frame, so it meets the strip under the clock and the page under it without an edge.
struct Glow: View {
    let color: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            EllipticalGradient(stops: Self.stops(color), center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: w * Self.wide * 2, height: h * Self.tall * 2)
                .position(x: w * Self.at.x, y: h * Self.at.y)
        }
        .clipped()
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// Its middle and its reach, as parts of the frame.
    static let at = UnitPoint(x: 0.56, y: 0.47), wide: CGFloat = 1.05, tall: CGFloat = 0.47
    /// Bright colours glow less, so white words read on all of them.
    static func strength(_ color: Color) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let light = 0.2126 * pow(Double(r), 2.2) + 0.7152 * pow(Double(g), 2.2) + 0.0722 * pow(Double(b), 2.2)
        return 0.47 - max(0, light - 0.3) * 0.3
    }
    static func stops(_ color: Color) -> [Gradient.Stop] {
        let k = strength(color)
        return (0...12).map { i in
            let r = Double(i) / 12
            return .init(color: color.opacity(k * pow(1 - r * r, 2)), location: r)
        }
    }
}

private struct BandTop: ViewModifier {
    let color: Color
    let paper: Color
    let inset: CGFloat
    let foot: CGFloat
    let fade: CGFloat
    let bleed: CGFloat
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .top) {
                GeometryReader { g in
                    let solid = inset + g.size.height + foot
                    BandBackground(color: color, paper: paper, solidEnd: solid, fadeEnd: solid + fade)
                        .frame(width: g.size.width + bleed * 2, height: solid + fade, alignment: .top)
                        .offset(x: -bleed, y: -inset)
                }
                .allowsHitTesting(false)
            }
    }
}

extension View {
    /// The band behind this block and `inset` above it (the status bar), `foot` below, then the fade.
    /// `bleed`: the side padding round the block, which the band covers too.
    func bandTop(_ color: Color, paper: Color, inset: CGFloat = 0, foot: CGFloat = 8, fade: CGFloat = 150, bleed: CGFloat = 0) -> some View {
        modifier(BandTop(color: color, paper: paper, inset: inset, foot: foot, fade: fade, bleed: bleed))
    }
    /// A tab's top: its wash in White, in Black the band at the height every tab has it.
    func tabBand(_ theme: Theme, _ tab: Tab, inset: CGFloat) -> some View {
        background(alignment: .top) {
            if theme.mode == .white { WashGround(tab: tab).fixedSize().offset(y: -inset) } else {
                let b = BandMetrics.band(theme, tab)
                BandBackground(color: theme.band(tab), paper: theme.paper, solidEnd: b.solid, fadeEnd: b.end)
                    .frame(height: b.end, alignment: .top).offset(y: -inset).allowsHitTesting(false)
            }
        }
    }
}

extension View {
    /// A page opened from a tab: that tab's wash in White (`reach` as `Wash`), its glow in Black.
    func pageBand(_ theme: Theme, _ tab: Tab, inset: CGFloat, reach: CGFloat = 1) -> some View {
        background(alignment: .top) {
            if theme.mode == .white { Wash(tab: tab, turn: 0, page: true, reach: reach).fixedSize().offset(y: -inset) } else {
                let b = BandMetrics.band(theme, tab)
                BandBackground(color: theme.band(tab), paper: theme.paper, solidEnd: b.solid, fadeEnd: b.end)
                    .frame(height: b.end, alignment: .top).offset(y: -inset).allowsHitTesting(false)
            }
        }
    }
}

/// The date at the left of a tab's header: "Wed" and "17 Jun", from "Wednesday 17 Jun".
struct DateWords: View {
    let line: String
    let theme: Theme
    var body: some View {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        HStack(spacing: 8) {
            Text(String((parts.first ?? "").prefix(3))).studio(13, 500, tracking: 0.13)
            Text(parts.count > 1 ? parts[1] : "").studio(13, 500, tracking: 0.13).opacity(0.9)
        }
        .frame(height: 15.6).foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore).accessibilityLabel(line)
    }
}
