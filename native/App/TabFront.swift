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

/// A run of values as one white line over a soft fill, a plain dot at its end for how the last one stands.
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
                } else {
                    let top: CGFloat = 8, foot = g.size.height * 0.24
                    let at = pts.map { CGPoint(x: g.size.width * $0.x, y: top + (g.size.height - top - foot) * (1 - $0.y)) }
                    ZStack(alignment: .topLeading) {
                        SmoothLine(at: at, foot: g.size.height)
                            .fill(LinearGradient(colors: [Color.white.opacity(theme.mode == .black ? 0.28 : 0.6), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom))
                        SmoothLine(at: at, foot: nil).stroke(Color.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        if let s = line.standing, let end = at.last { Circle().fill(s.level.color).frame(width: 10, height: 10).dotRing(theme.ringed).position(end) }
                    }
                }
            }
            HStack {
                Text(line.from); Spacer(minLength: 8); Text(line.to)
            }
            .font(Inter.font(12, 500)).foregroundStyle(theme.ink.opacity(0.78)).opacity(pts.isEmpty ? 0 : 1)
        }
        .padding(.horizontal, gutter + 2)
        .accessibilityElement(children: .ignore).accessibilityLabel(line.spoken)
    }
}

/// Points joined by a curve that never goes past them; `foot`: closed down to there, for the fill.
struct SmoothLine: Shape {
    let at: [CGPoint]
    let foot: CGFloat?
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard let a = at.first, let z = at.last else { return p }
        p.move(to: a)
        for (x, y) in zip(at, at.dropFirst()) {
            let m = (x.x + y.x) / 2
            p.addCurve(to: y, control1: CGPoint(x: m, y: x.y), control2: CGPoint(x: m, y: y.y))
        }
        if let foot { p.addLine(to: CGPoint(x: z.x, y: foot)); p.addLine(to: CGPoint(x: a.x, y: foot)); p.closeSubpath() }
        return p
    }
}
