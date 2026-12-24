import SwiftUI

/* THE UPTEMPO MARK: the app icon's four tiles (the owner's pick, 2026-12-24), two squares and two
   quarter-rounds, for training blocks. The drawing is tools/art/uptempo-icon.svg: tiles 318 wide in a
   660 square with 24 between them. The app's headers, the share card, the widgets and the launch
   curtain draw it. The owner's contour lines, the mark before, are a pattern now (ContourMarkShape). */
struct TileMarkShape: Shape {
    /// A tile's side, of the whole mark's.
    static let tileSide = 318.0 / 660.0
    /// The gap never closes up at small sizes, in points.
    static let minimumGap: CGFloat = 1.2

    /// The icon's tiles, s wide, from the top left round: quarter-round, square, quarter-round, square.
    static func tile(_ i: Int, _ s: Double) -> Path {
        if i == 1 || i == 3 { return Path(CGRect(x: 0, y: 0, width: s, height: s)) }
        var q = Path()
        if i == 0 {
            q.move(to: .zero)
            q.addLine(to: CGPoint(x: s, y: 0))
            q.addArc(center: .zero, radius: s, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        } else {
            q.move(to: CGPoint(x: s, y: s))
            q.addLine(to: CGPoint(x: 0, y: s))
            q.addArc(center: CGPoint(x: s, y: s), radius: s, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        q.closeSubpath()
        return q
    }

    /// The mark fitted into the rect, square and centred.
    func path(in r: CGRect) -> Path {
        let side = min(r.width, r.height)
        let gap = max(side * (1 - 2 * Self.tileSide), min(Self.minimumGap, side / 8))
        let s = (side - gap) / 2, far = s + gap
        let o = CGPoint(x: r.midX - side / 2, y: r.midY - side / 2)
        let place: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: far, y: 0), CGPoint(x: far, y: far), CGPoint(x: 0, y: far)]
        var p = Path()
        for (i, at) in place.enumerated() {
            p.addPath(Self.tile(i, Double(s)), transform: CGAffineTransform(translationX: o.x + at.x, y: o.y + at.y))
        }
        return p
    }
}
