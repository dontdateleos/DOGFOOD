import SwiftUI
import AppCore

/* THE WASHES (owner, 31 December 2026): in White a tab's first screen is one gradient from edge to edge, a deep
   shade of the tab's colour through the colour itself to a pale tint, and the page goes on in that tint. Train's is
   white to violet to a violet near black: white behind the figure's head, violet at its chest, dark from the day's
   session down (tools/body/face/violet.py has the same stops: change both).
   Studio Black keeps the band (BandBackground) and Train's own dark ground (TrainGround). */

extension Tab {
    /// Deep, the light one, the pale foot, and the soft light part way down.
    fileprivate var wash: (deep: Color, light: Color, foot: Color, bloom: Color) {
        switch self {
        case .train: return (.white, Color(hex: 0xE4DAF9), Color(hex: 0x0A0414), .clear)
        case .fuel: return (Color(hex: 0xE2461D), Color(hex: 0xFFA05C), Color(hex: 0xFFE0BD), Color(hex: 0xFFC27A))
        case .recover: return (Color(hex: 0x1D49B8), Color(hex: 0x93C1F7), Color(hex: 0xDCE9F5), Color(hex: 0xA8D8FF))
        case .build: return (Color(hex: 0x5FAE2C), Color(hex: 0xCDF795), Color(hex: 0xF1F8D6), Color(hex: 0xF4FF9A))
        case .track: return (Color(hex: 0x8A1CB8), Color(hex: 0xF290DC), Color(hex: 0xFBDCDF), Color(hex: 0xFFB0C8))
        }
    }
    /// The wash of a page opened from the tab: the tab's own, but Train's is violet from the top.
    fileprivate var pageWash: (deep: Color, light: Color, foot: Color, bloom: Color) {
        self == .train ? (Color(hex: 0x4A0BA8), Color(hex: 0xBB93FA), Color(hex: 0xEDE4FC), Color(hex: 0xD9B8FF)) : wash
    }
    var pageFoot: Color { pageWash.foot }
    /// What the page goes on in under its wash.
    var foot: Color { wash.foot }
}

/// Two tabs' washes while a page is dragged: the second laid over the first by how far it has come.
struct WashMix: Equatable { var from: Tab, to: Tab, f: Double }
private struct WashMixKey: EnvironmentKey { static let defaultValue: WashMix? = nil }
extension EnvironmentValues {
    var washMix: WashMix? {
        get { self[WashMixKey.self] }
        set { self[WashMixKey.self] = newValue }
    }
}

/// One tab's wash, as tall as the phone, its first colour carried on above it for a pull down.
struct Wash: View {
    let tab: Tab
    /// Train: where the day's session starts, on the violet's way to dark.
    let turn: CGFloat
    /// A page opened from the tab. `reach`: how far down the phone it goes, 1 for a tab's own; less where rows start high.
    var page = false
    var reach: CGFloat = 1
    private static let over: CGFloat = 500
    var body: some View {
        let s = UIScreen.main.bounds.size, all = s.height + Self.over, c = page ? tab.pageWash : tab.wash, own = tab == .train && !page
        let tilt: CGFloat = own ? 0 : 0.15
        LinearGradient(stops: own ? trainStops(s.height) : [.init(color: c.deep, location: 0), .init(color: tab.band, location: 0.3 * reach),
                                                                     .init(color: c.light, location: 0.6 * reach), .init(color: c.foot, location: 0.88 * reach)],
                       startPoint: UnitPoint(x: 0.5 - tilt, y: Self.over / all), endPoint: UnitPoint(x: 0.5 + tilt, y: 1))
            .overlay(alignment: .topLeading) {
                if !own {
                    ZStack(alignment: .topLeading) {
                        glow(tab.band, 1, x: 0.1, y: 0.3 * reach, w: 0.9, h: 0.3 * reach, s)
                        glow(c.bloom, 0.8, x: 0.78, y: 0.5 * reach, w: 1.2, h: 0.34 * reach, s)
                    }
                }
            }
            .frame(width: s.width, height: all)
            .clipped()
            .padding(.top, -Self.over)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// A soft ellipse of light; its centre and its reach as parts of the screen.
    private func glow(_ color: Color, _ strength: Double, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, _ s: CGSize) -> some View {
        EllipticalGradient(colors: [color.opacity(strength), color.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: s.width * w * 2, height: s.height * h * 2)
            .offset(x: s.width * (x - w), y: Self.over + s.height * (y - h))
    }

    private func trainStops(_ height: CGFloat) -> [Gradient.Stop] {
        let at: [(CGFloat, UInt32)] = [
            (0.000, 0xFFFFFF), (0.287, 0xFBFAFF), (0.478, 0xF3EEFD), (0.637, 0xE4DAF9), (0.764, 0xCDBBF3), (0.876, 0xAC90E6), (0.979, 0x8460D2), (1.067, 0x5C35AE), (1.155, 0x391B7A), (1.242, 0x210E4A), (1.338, 0x130829), (1.465, 0x0C0519), (1.592, 0x0A0414)]
        return at.map { .init(color: Color(hex: $0.1), location: min(1, $0.0 * turn / height)) }
    }
}

/// A tab's wash as its page draws it: mixed with the next tab's while a page is dragged, and swept in after a tap.
struct WashGround: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.washMix) private var mix
    @Environment(\.tabHidden) private var hidden
    let tab: Tab
    var body: some View {
        ZStack(alignment: .top) {
            Wash(tab: mix?.from ?? tab, turn: app.washTurn)
            if let mix { Wash(tab: mix.to, turn: app.washTurn).opacity(mix.f) }
        }
        .launchIn(.wash)
        .overlay(alignment: .top) {
            if mix == nil, let s = app.sweep, s.to == tab, !reduce, !hidden { WashSweep(sweep: s, turn: app.washTurn).id(s.start) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The ground under and past the wash.
struct WashFoot: View {
    @Environment(\.washMix) private var mix
    let tab: Tab
    var body: some View {
        ZStack {
            (mix?.from ?? tab).foot
            if let mix { mix.to.foot.opacity(mix.f) }
        }
    }
}

/// The page's ground: the wash's foot in White, the paper in Black.
struct PageGround: View {
    let theme: Theme, tab: Tab
    var body: some View { if theme.mode == .white { WashFoot(tab: tab) } else { theme.paper } }
}

/// The top of a tab's ground over the page, so nothing scrolls under the clock. `scrolled`: it goes up with the page (Train).
struct WashStrip: View {
    let tab: Tab, height: CGFloat
    var scrolled: CGFloat = 0
    var body: some View {
        Color.clear.frame(height: max(0, height)).frame(maxWidth: .infinity)
            .overlay(alignment: .top) { WashGround(tab: tab).fixedSize().offset(y: -scrolled) }
            .background { WashFoot(tab: tab) }
            .clipped()
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The strip under the clock on a tab: its wash in White, its band in Black.
struct TabStrip: View {
    let theme: Theme, tab: Tab, height: CGFloat
    var body: some View {
        if theme.mode == .white { WashStrip(tab: tab, height: height) } else { StatusBarStrip(color: theme.band(tab), height: height) }
    }
}

/// The strip under the clock on a page opened from a tab.
struct PageStrip: View {
    let theme: Theme, tab: Tab, height: CGFloat
    var reach: CGFloat = 1
    var body: some View {
        if theme.mode == .white {
            Color.clear.frame(height: max(0, height)).frame(maxWidth: .infinity)
                .overlay(alignment: .top) { Wash(tab: tab, turn: 0, page: true, reach: reach).fixedSize() }
                .clipped().allowsHitTesting(false).accessibilityHidden(true)
        } else { StatusBarStrip(color: theme.band(tab), height: height) }
    }
}

/// A tapped tab: the old one's wash goes off to the side, soft-edged, over the new one's.
private struct WashSweep: View {
    let sweep: BandSweep
    let turn: CGFloat
    @State private var gone = false
    var body: some View {
        let W = UIScreen.main.bounds.width, F = (W * Motion.sweepFeather).rounded(), way: CGFloat = sweep.dir > 0 ? -1 : 1
        let held: CGFloat? = BandSweepLayer.heldMs.map { CGFloat(Motion.sweep.progress(atMs: $0)) }
        Wash(tab: sweep.from, turn: turn)
            .mask(alignment: way < 0 ? .leading : .trailing) {
                LinearGradient(stops: [.init(color: .black, location: W / (W + F)), .init(color: .clear, location: 1)],
                               startPoint: way < 0 ? .leading : .trailing, endPoint: way < 0 ? .trailing : .leading)
                    .frame(width: W + F, height: 3000)
                    .offset(x: way * (W + F) * (held ?? (gone ? 1 : 0)))
            }
            .onAppear { withAnimation(Motion.sweep.animation) { gone = true } }
    }
}
