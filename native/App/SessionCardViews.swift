import SwiftUI
import AppCore

/* The block as a ring of numbered sessions (Plan › Block). */

struct Dashes: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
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
