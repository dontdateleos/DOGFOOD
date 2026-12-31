import SwiftUI
import AppCore

/* The coloured top every screen shares. `bandTop` lays the band behind a block (a tab's header and
   figure, a page's title), solid as far as the block (its words are white), then a long soft
   fade the page starts on. `BandHero` is the one layout for a tab's figure: the label, the big number,
   the sentence and the buttons at the same heights on every tab. What is drawn on the band takes
   `theme.on(tab)`. */

enum BandMetrics {
    /// A tab's top at the default text size, under the status bar: the header (the views or the date, settings), the hero.
    static let header: CGFloat = 94, hero: CGFloat = 227
    /// The colour under the last thing on it, then the fade.
    static let foot: CGFloat = 10, fade: CGFloat = 190
    /// The first thing under a tab's colour, from the hero's end.
    static let gap: CGFloat = 78
    static let solidEnd: CGFloat = header + hero + foot
    static let fadeEnd: CGFloat = solidEnd + fade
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
    /// A tab's top.
    func tabTop(_ theme: Theme, _ tab: Tab, inset: CGFloat) -> some View {
        bandTop(theme.band(tab), paper: theme.paper, inset: inset, foot: BandMetrics.foot, fade: BandMetrics.fade)
    }
}

/// A tab's figure on the band. `theme` is the band's (`theme.on(tab)`).
struct BandHero<Actions: View>: View {
    let theme: Theme
    let label: String
    let figure: String
    /// Beside the figure, smaller: "/ 100", "kg".
    var beside: String? = nil
    /// The figure is words (a session's name), not a number.
    var words = false
    /// The mark and UPTEMPO in the figure's place (Train).
    var logo = false
    /// A tap on the logo (Train: the front page).
    var onLogo: (() -> Void)? = nil
    var mark: Band.Mark? = nil
    /// No row of buttons: what follows sits right under the line (Train's days).
    var bare = false
    let line: String
    /// What VoiceOver reads for the label and the figure.
    var spoken: String? = nil
    @ViewBuilder let actions: () -> Actions
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Over the logo the label is only spoken: the card names the session.
            Text(logo ? " " : label.uppercased()).studio(11, 500, tracking: 1.32).lineLimit(1).minimumScaleFactor(0.8)
                .frame(height: 11).padding(.top, 31).heroIntro(0)
                .accessibilityLabel(spoken ?? voice(label, [figure, beside].compactMap { $0 }.joined(separator: " ")))
                .accessibilityAddTraits(.isHeader)
            number.frame(height: 78, alignment: .bottomLeading).offset(y: words ? 6 : 8).padding(.top, 7).heroIntro(1)
                .accessibilityHidden(onLogo == nil)
            HStack(alignment: .center, spacing: 13) {
                if let m = mark { BandPill(mark: m, theme: theme) }
                Text(line).studio(14, 500).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
            }
            // Larger text on two lines fills the box: a little room before the buttons.
            .padding(.vertical, textSize > .large ? 7 : 0).frame(minHeight: 58).heroIntro(2)
            .accessibilityElement(children: .combine)
            // Larger text: the buttons go on to a second row rather than squeeze.
            if !bare {
                Group { if textSize > .large { ChipFlow(spacing: 8) { actions() } } else { HStack(spacing: 8) { actions() } } }
                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading).heroIntro(3)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, gutter)
    }

    @ViewBuilder private var number: some View {
        if logo {
            Button { Haptics.play(.tap); onLogo?() } label: {
                UptempoLogo().aboveLines(words: .logo).padding(.leading, -1).padding(.bottom, 14).contentShape(Rectangle())
            }
            .buttonStyle(.studio).disabled(onLogo == nil)
            .accessibilityLabel("Uptempo").accessibilityHint("Opens the front page").accessibilityIdentifier("train-logo")
        } else if words {
            BandTitle(text: figure).aboveLines(words: .title(figure)).padding(.leading, -3)
        } else {
            BandFigure(figure: figure, beside: beside).aboveLines(words: .figure(figure, beside: beside)).padding(.leading, -4)
        }
    }
}

/// The figure and what goes beside it; `still`: without the count up.
struct BandFigure: View {
    let figure: String
    let beside: String?
    var still = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if still { number(figure) } else { CountUp(text: figure) { number($0) } }
            if let b = beside { Text(b).studio(34, 300, tracking: -1.2).lineLimit(1).minimumScaleFactor(0.6).opacity(still ? 1 : 0.85) }
        }
    }
    private func number(_ s: String) -> some View { Text(s).studio(80, 400, tracking: -5).lineLimit(1).fixedSize() }
}
/// A session's name in the figure's place.
struct BandTitle: View {
    let text: String
    var body: some View { Text(text).studio(64, 400, tracking: -2.6).lineLimit(1).minimumScaleFactor(0.5) }
}

/// "12 / 100" as the number and what goes beside it; other figures whole.
func splitFigure(_ s: String) -> (figure: String, beside: String?) {
    guard let at = s.range(of: " / ") else { return (s, nil) }
    return (String(s[..<at.lowerBound]), "/ " + s[at.upperBound...])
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
