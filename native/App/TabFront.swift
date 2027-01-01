import SwiftUI
import AppCore

/* THE FIRST SCREEN OF FUEL, RECOVER, PLAN AND PROGRESS, as the owner picked them (2026-12-31): the tab's colour
   fading to the paper, a headline in two rows with one line under it, one picture, up to four numbers each
   with a word for how it is going, and one thing to do. No cards; those are down the page. The words come from
   AppCore's TabFront. Train has its own (TrainFront). Laid out to the point, so it stays at the default text
   size (VoiceOver reads it). */

/// The whole first screen, as tall as the space over the tab bar. `middle` is the picture and the numbers, or
/// the card one of them opens in their place (`opened`: then the screen is as tall as that card needs).
struct TabFirst<Left: View, Middle: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let theme: Theme
    let tab: Tab
    let front: TabFront
    let topInset: CGFloat
    var opened = false
    /// A tap on the headline, where it leads somewhere.
    var tapTitle: (() -> Void)? = nil
    let actionTap: () -> Void
    let actionButton: () -> Void
    @ViewBuilder let left: () -> Left
    @ViewBuilder let middle: () -> Middle

    /// The first time the tab is opened, one line about it stands under the button and the picture is shorter for it.
    private var tip: Bool { app.tourTips.contains(tab.rawValue) }
    private var tall: CGFloat { max(tip ? 630 : 520, UIScreen.main.bounds.height - topInset - 66) }

    var body: some View {
        let on = theme.on(tab)
        VStack(alignment: .leading, spacing: 0) {
            TabHeader(theme: on, tab: tab, height: 46, badge: CGPoint(x: gutter + 120, y: 16)) { left() }
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: -8) {
                    ForEach(Array(front.headline.enumerated()), id: \.offset) { _, t in
                        Text(t).studio(42, 300, tracking: -1.9).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
                .accessibilityLabel(front.headline.joined(separator: " "))
                Text(front.line).studio(13.5, 500).lineLimit(3).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.leading, 2)
            }
            .foregroundStyle(on.ink).padding(.horizontal, gutter).padding(.top, 5).heroIntro(1)
            .contentShape(Rectangle())
            .onTapGesture { if let tapTitle { Haptics.play(.tap); tapTitle() } }
            middle().padding(.top, 22)
            FrontAction(action: front.action, theme: theme, tap: actionTap, press: actionButton)
                .padding(.horizontal, gutter + 2).padding(.top, 26).padding(.bottom, tip ? 20 : 40).heroIntro(3)
            if tip { TabTip(tab: tab).padding(.bottom, 12).transition(.opacity) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // Closed, the picture takes what is left of the screen; opened, the card is as tall as its words.
        .frame(height: opened ? nil : tall, alignment: .top)
        .frame(minHeight: tall, alignment: .top)
        .dynamicTypeSize(.large)
        .tabBand(theme, tab, inset: topInset)
    }
}

/// The one thing to do: a small line over a bigger one, and its button.
struct FrontAction: View {
    let action: TabFront.Action
    let theme: Theme
    let tap: () -> Void
    let press: () -> Void
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Button { Haptics.play(.tap); tap() } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(action.kicker).studio(13, 500).foregroundStyle(theme.ink.opacity(0.72)).lineLimit(1).minimumScaleFactor(0.75)
                    Text(action.title).studio(30, 300, tracking: -1.2).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.55)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel(action.spoken)
            .accessibilityIdentifier("front-action")
            if let b = action.button {
                Button { Haptics.play(.tap); press() } label: {
                    // Black on Plan's pale lime, where acid would be lost.
                    let dark = theme.wash == .build && theme.mode == .white
                    Text(b.uppercased()).studio(12, 500, tracking: 1.2).fixedSize().foregroundStyle(dark ? Color.white : Theme.onAcid)
                        .padding(.horizontal, 26).frame(height: 48).background(Capsule().fill(dark ? Theme.onAcid : Theme.acid).aboveLines())
                }
                .buttonStyle(.studioPill)
                .accessibilityLabel(action.buttonSpoken ?? b)
            }
        }
        .frame(minHeight: 60)
    }
}

/// The numbers under the picture, a column each: the first against the left, the last against the right.
struct FrontNumbers: View {
    let numbers: [TabFront.Number]
    let theme: Theme
    /// Each against the left of its own column (Fuel's, under their tanks).
    var leading = false
    var gap: CGFloat = 10
    let tap: (String) -> Void
    var body: some View {
        HStack(alignment: .top, spacing: gap) {
            ForEach(Array(numbers.enumerated()), id: \.element.key) { i, n in
                let side: HorizontalAlignment = leading || i == 0 ? .leading : i == numbers.count - 1 ? .trailing : .center
                Button { Haptics.play(.tap); tap(n.key) } label: {
                    VStack(alignment: side, spacing: 3) {
                        Text(n.figure).studio(26, 300, tracking: -0.9).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                        Text(n.label).studio(12, 500).opacity(0.78).lineLimit(1).minimumScaleFactor(0.75)
                        if let s = n.standing { StandingWord(standing: s, ring: theme.ringed).padding(.top, 5) }
                    }
                    .foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: side, vertical: .top))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel(voice(n.spoken, n.standing?.word))
                .accessibilityIdentifier("front-" + n.key)
            }
        }
        // One height with or without the words, so the picture over them never moves.
        .frame(minHeight: 74, alignment: .top)
        .padding(.horizontal, gutter + (leading ? 0 : 2))
    }
}

/// The band behind a chart's line (AppCore's ChartBand), from edge to edge. An open one fades away upwards.
struct BandStrip: View {
    let theme: Theme, tab: Tab
    let top: CGFloat, bottom: CGFloat
    let open: Bool
    private var color: Color { theme.mode == .black ? Color.white.opacity(0.13) : tab.darkWords ? Color(hex: 0x111111).opacity(0.1) : Color.white.opacity(0.24) }
    var body: some View {
        LinearGradient(colors: [open ? color.opacity(0) : color, color], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6))
            .frame(height: max(0, bottom - top)).offset(y: top)
            .allowsHitTesting(false)
    }
}

/// A run of values as one line ending in a plain dot of its own colour, over a soft band for what is good or usual.
/// How the last one stands is said beside the numbers, not by the line.
struct FrontArea: View {
    let line: FrontLine
    let theme: Theme
    let tab: Tab
    /// Said in place of the line while there is too little to draw.
    var wait = "Fills in as the days go in."
    var body: some View {
        let pts = line.points
        VStack(spacing: 8) {
            GeometryReader { g in
                if pts.isEmpty {
                    Text(wait).studio(13.5, 500).foregroundStyle(theme.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                } else { drawing(pts.map { CGPoint(x: $0.x, y: $0.y) }, g.size) }
            }
            HStack {
                Text(line.from); Spacer(minLength: 8); Text(line.to)
            }
            .font(Inter.font(12, 500)).foregroundStyle(theme.ink.opacity(0.78)).opacity(pts.isEmpty ? 0 : 1)
        }
        .padding(.horizontal, gutter + 2)
        .accessibilityElement(children: .ignore).accessibilityLabel(line.spoken)
    }

    private func drawing(_ pts: [CGPoint], _ size: CGSize) -> some View {
        let top: CGFloat = 8, tall = size.height - top * 2, ink = theme.on(tab).ink
        let down: (CGFloat) -> CGFloat = { top + tall * (1 - $0) }
        let at = pts.map { CGPoint(x: size.width * $0.x, y: down($0.y)) }
        return ZStack(alignment: .topLeading) {
            if let b = line.band, let r = line.bandAt {
                let open = b.hi == nil, from = open ? 0 : max(0, down(CGFloat(r.hi))), to = min(size.height, down(CGFloat(r.lo)))
                BandStrip(theme: theme, tab: tab, top: from, bottom: to, open: open).padding(.horizontal, -(gutter + 2))
                BandName(text: b.label, theme: theme, line: at, top: from, bottom: to, size: size)
            }
            SmoothLine(at: at).stroke(ink, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            if let end = at.last { Circle().fill(ink).frame(width: 11, height: 11).position(end) }
        }
    }
}

/// The band's name, where the line leaves room for it.
struct BandName: View {
    let text: String
    let theme: Theme
    let line: [CGPoint]
    let top: CGFloat, bottom: CGFloat
    let size: CGSize
    var body: some View {
        let w = (text as NSString).size(withAttributes: [.font: UIFont(name: "Inter-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)]).width.rounded(.up) + 1, h: CGFloat = 15
        let p = ChartBand.place(line: line.map { (x: Double($0.x), y: Double($0.y)) }, top: Double(top), bottom: Double(bottom), name: Double(w), Double(h),
                                width: Double(size.width), height: Double(size.height))
        Text(text).font(Inter.font(12, 500)).foregroundStyle(theme.ink.opacity(0.85)).fixedSize()
            .frame(height: h).offset(x: p.x, y: p.y)
    }
}

/// Points joined by a curve that never goes past them. `gaps`: the steps (by their first point) left out, or the only ones drawn.
struct SmoothLine: Shape {
    let at: [CGPoint]
    var gaps: Set<Int> = []
    var onlyGaps = false
    func path(in r: CGRect) -> Path {
        var p = Path(), on = false
        for (i, (x, y)) in zip(at, at.dropFirst()).enumerated() {
            guard gaps.contains(i) == onlyGaps else { on = false; continue }
            if !on { p.move(to: x); on = true }
            let m = (x.x + y.x) / 2
            p.addCurve(to: y, control1: CGPoint(x: m, y: x.y), control2: CGPoint(x: m, y: y.y))
        }
        return p
    }
}
