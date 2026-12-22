import SwiftUI
import AppCore

/* Sessions: the last three stacked (Progress › History); and the block as a ring of numbered sessions (Plan › Block). Plain
   tiles, the one that matters now in ink (Theme.card). */

struct Dashes: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

/// The three latest sessions as a stack: the newest in front, the two before it showing their tops.
struct SessionStack: View {
    @Environment(AppModel.self) private var app
    let recent: [TrackHistory.Workout]
    let prs: [TrackHistory.PR]
    let theme: Theme
    private let step: CGFloat = 38, tall: CGFloat = 216

    var body: some View {
        let n = recent.count
        ZStack(alignment: .top) {
            ForEach(Array(recent.enumerated().reversed()), id: \.offset) { i, w in
                Button { app.pushTrack("workout:\(w.date):\(w.timestamp)") } label: { card(w, front: i == 0) }
                    .buttonStyle(.studio)
                    .padding(.horizontal, CGFloat(i) * 15)
                    .padding(.top, CGFloat(n - 1 - i) * step)
                    .accessibilityLabel(voice(w.name, w.sub))
                    .accessibilitySortPriority(Double(n - i))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .dynamicTypeSize(.large)
    }

    private func card(_ w: TrackHistory.Workout, front: Bool) -> some View {
        let c = theme.card(lead: front)
        let parts = w.sub.components(separatedBy: " \u{00B7} ")
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text((parts.first ?? "").uppercased()).studio(11, 500, tracking: 1.1)
                Spacer()
                Text((front ? w.type : w.name).uppercased()).studio(11, 500, tracking: 1.1).lineLimit(1)
            }
            .frame(height: step)
            if front {
                Text(w.name).studio(58, 300, tracking: -2.9).lineLimit(1).minimumScaleFactor(0.5).padding(.leading, -2).padding(.top, 14)
                Spacer(minLength: 4)
                Text(parts.dropFirst().joined(separator: " \u{00B7} ")).studio(14, 500)
                if let p = prs.first(where: { $0.date == w.date && $0.timestamp == w.timestamp }), w.type == "strength" {
                    Text("New best: " + p.name).studio(14, 500).lineLimit(1).padding(.top, 5)
                }
            } else { Spacer(minLength: 0) }
        }
        .foregroundStyle(c.words)
        .padding(.horizontal, 18).padding(.bottom, front ? 20 : 0)
        .frame(maxWidth: .infinity).frame(height: front ? tall : 100, alignment: .top)
        .background {
            let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
            shape.fill(c.ground).overlay { if !front { shape.strokeBorder(theme.line, lineWidth: 1) } }
        }
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

/// The block's sessions round a ring: done filled, the next one outlined with a tick at the rim,
/// the rest faint; a dotted rim outside, the count in the middle.
struct BlockRingView: View {
    let ring: BlockRing
    let theme: Theme
    /// The page's ground, for the numbers on filled circles.
    let ground: Color

    var body: some View {
        let n = ring.marks.count
        ZStack {
            Canvas { g, size in
                let mid = CGPoint(x: size.width / 2, y: size.height / 2), R = size.width / 2
                func at(_ turn: Double, _ r: CGFloat) -> CGPoint {
                    CGPoint(x: mid.x + r * CGFloat(sin(turn * 2 * .pi)), y: mid.y - r * CGFloat(cos(turn * 2 * .pi)))
                }
                for k in 0..<64 {
                    let p = at(Double(k) / 64, R - 4)
                    g.fill(Path(ellipseIn: CGRect(x: p.x - 1.3, y: p.y - 1.3, width: 2.6, height: 2.6)), with: .color(theme.ink))
                }
                let track = R - 38
                // As big as fit side by side; too small for a number past about 30.
                let r = min(18, track * CGFloat(sin(.pi / Double(max(n, 4)))) * 0.86)
                for (k, m) in ring.marks.enumerated() {
                    let turn = Double(k) / Double(max(n, 1)), p = at(turn, track)
                    let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                    let words: Color
                    switch m {
                    case .done:
                        g.fill(dot, with: .color(theme.ink)); words = ground
                    case .next:
                        g.stroke(dot, with: .color(theme.ink), lineWidth: 2); words = theme.ink
                        var rim = Path(); rim.move(to: at(turn, R - 13)); rim.addLine(to: at(turn, R))
                        g.stroke(rim, with: .color(theme.ink), lineWidth: 3)
                    case .missed:
                        g.stroke(dot, with: .color(theme.ink.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [3, 3])); words = theme.ink.opacity(0.62)
                    case .ahead, .open:
                        g.stroke(dot, with: .color(theme.ink.opacity(0.45)), lineWidth: 1); words = theme.ink.opacity(0.62)
                    }
                    if r >= 11 {
                        g.draw(Text(String(format: "%02d", k + 1)).font(.custom("Inter-Medium", fixedSize: r * 0.7)).foregroundColor(words), at: p)
                    }
                }
            }
            VStack(spacing: 6) {
                Text("\(ring.done)/\(n)").studio(58, 300, tracking: -2.9).foregroundStyle(theme.ink)
                Text("SESSIONS DONE").studio(12, 500, tracking: 1.44).foregroundStyle(theme.ink)
            }
            .dynamicTypeSize(.large)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ring.done) of \(n) sessions of this block done")
    }
}
