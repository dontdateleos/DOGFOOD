import SwiftUI
import AppCore

/* What Progress's pages share: the white card a chart sits in, and the list row (a measure, a lift or a
   machine; its line; how far it moved, in the accent when that is for the better). */

/// A tile on the paper: white, or the dark tile in Black.
struct TileGround: ViewModifier {
    let theme: Theme
    var corner: CGFloat = 22
    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(theme.card(lead: false).ground).aboveLines(corner: corner))
    }
}

/// A chart in its card, which is lit (black, the bars white and the current one in the accent): its name (and what a line across it is), the bars, and the days it runs from and to.
struct ChartCard<Bars: View>: View {
    let theme: Theme
    let title: String
    var note: String? = nil
    let from: String, to: String
    /// What VoiceOver says for the whole card.
    let spoken: String
    @ViewBuilder let bars: () -> Bars
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title.uppercased()).studio(11, 500, tracking: 0.99)
                Spacer(minLength: 8)
                if let note { Text(note.uppercased()).studio(11, 500, tracking: 0.99).opacity(0.7) }
            }
            bars().padding(.top, 18)
            HStack {
                Text(from).studio(11, 500).opacity(0.7)
                Spacer(minLength: 8)
                Text(to).studio(11, 500)
            }
            .padding(.top, 9)
        }
        .foregroundStyle(theme.lit.words)
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.lit.ground).aboveLines(corner: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// A bar in a card's chart, its corners just off square.
struct ChartBar: View {
    let theme: Theme
    let now: Bool
    var corner: CGFloat = 3
    /// The tab the chart is on (the latest bar takes its colour in Black).
    var tab: Tab = .track
    var body: some View { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(now ? (theme.mode == .white ? Theme.acid : tab.band) : theme.lit.words) }
}

struct ProgressRow: View {
    let theme: Theme
    let title: String
    let sub: String
    /// The second line is the figure (Trends), not a note under a name (Lifts, Cardio).
    var figure = false
    var spark: [Double] = []
    var delta: String? = nil
    var good = false
    /// The measure the big figure shows.
    var selected = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: figure ? 1 : 3) {
                    Text(title).studio(figure ? 12.5 : 15, 500).foregroundStyle(figure ? theme.dim : theme.ink)
                    Text(sub).studio(figure ? 16 : 12.5, 500).foregroundStyle(figure ? theme.ink : theme.dim)
                }
                .lineLimit(2)
                Spacer(minLength: 10)
                if spark.count > 1 {
                    // The line draws itself in as the tab opens (700 ms).
                    FreshTimeline(ms: Motion.sparkDraw.ms) { k in
                        Spark(values: spark).trim(from: 0, to: Motion.sparkDraw.curve(k))
                            .stroke(theme.ink, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    }
                    .frame(width: 60, height: 18)
                }
                // Its own column, so the lines stand under each other.
                Group {
                    if let delta {
                        Text(delta).studio(12.5, 500).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(good ? Tab.track.onPop : theme.ink)
                            .padding(.horizontal, 10).frame(minWidth: 58).frame(height: 25)
                            .background(Capsule().fill(good ? Tab.track.pop : theme.ink.opacity(0.07)))
                    }
                }
                .frame(width: 88, alignment: .trailing)
            }
            .frame(minHeight: 59)
            Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1)
        }
        .overlay(alignment: .leading) { if selected { Rectangle().fill(theme.ink).frame(width: 3, height: 36).offset(x: -gutter) } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, sub, delta].compactMap { $0 }.joined(separator: ", "))
    }
}
