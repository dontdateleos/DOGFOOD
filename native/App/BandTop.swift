import SwiftUI
import AppCore

/* The coloured top every screen shares. `bandTop` lays the band behind a block (a page's title), solid as
   far as the block (its words are white), then a long soft fade the page starts on. A tab's own first
   screen (TabFront.swift) has it at a set height, `BandMetrics.band`. What is drawn on the band takes
   `theme.on(tab)`. */

enum BandMetrics {
    /// A tab's header, under the status bar.
    static let header: CGFloat = 94
    /// The colour behind a tab's first screen, from the top of the phone: solid, then gone.
    /// In Studio Black, Plan's lime stays solid further down: its dark tiles stand on it and would be lost on the black.
    @MainActor static func band(_ theme: Theme, _ tab: Tab) -> (solid: CGFloat, end: CGFloat) {
        let h = UIScreen.main.bounds.height
        return tab == .build && theme.mode == .black ? (h * 0.55, h * 0.78) : (h * 0.3, h * 0.72)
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
