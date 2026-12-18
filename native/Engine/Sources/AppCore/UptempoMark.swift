import Foundation

/* THE UPTEMPO MARK's geometry (tools/uptempo-mark.mjs): three rounded parallelograms that rise and
   grow from left to right. Each leaf is a rounded rectangle 1.12 times as wide as it is tall, its
   corners 0.26 of its height, skewed −34° on x, turned −19° and set at its centre, in the mark's
   706 × 330 viewBox from (22, 22). The app's header, the share card, the widget (native/Shared,
   UptempoMarkShape) and the launch curtain all draw these numbers; AppCoreTests checks them
   against the JS and against the Shape's own copy. */
public enum UptempoMark {
    public struct Leaf: Sendable, Equatable {
        public let cx: Double, cy: Double, h: Double
        public var w: Double { h * UptempoMark.widthRatio }
        public var r: Double { h * UptempoMark.radiusRatio }
    }
    public static let viewBox = (x: 22.0, y: 22.0, w: 706.0, h: 330.0)
    public static let leaves = [Leaf(cx: 127, cy: 262, h: 118), Leaf(cx: 337, cy: 210, h: 146), Leaf(cx: 585, cy: 150, h: 178)]
    public static let widthRatio = 1.12, radiusRatio = 0.26
    public static let rotateDegrees = -19.0, skewXDegrees = -34.0
    /// The brand's colours: volt (the mark), ink (the ground), cream (the name on ink).
    public static let volt: UInt32 = 0xD8FA36, ink: UInt32 = 0x0A0A0A, cream: UInt32 = 0xF3F0E8

    /// SVG's translate(cx cy) rotate(θ) skewX(φ), as (a, b, c, d, tx, ty): x' = a·x + c·y + tx, y' = b·x + d·y + ty.
    public static func matrix(_ l: Leaf) -> (a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) {
        let t = rotateDegrees * .pi / 180, k = tan(skewXDegrees * .pi / 180)
        let (co, si) = (cos(t), sin(t))
        // R · K, with K = [1 k; 0 1]
        return (co, si, co * k - si, si * k + co, l.cx, l.cy)
    }

    /// The leaf's exact bounding box in viewBox units: the corners of its inner rectangle (inset by
    /// the radius) mapped, plus the half-extents of the mapped corner circle.
    public static func bounds(_ l: Leaf) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        let m = matrix(l), hw = l.w / 2 - l.r, hh = l.h / 2 - l.r
        var xs: [Double] = [], ys: [Double] = []
        for (x, y) in [(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)] {
            xs.append(m.a * x + m.c * y + m.tx); ys.append(m.b * x + m.d * y + m.ty)
        }
        let ex = l.r * (m.a * m.a + m.c * m.c).squareRoot(), ey = l.r * (m.b * m.b + m.d * m.d).squareRoot()
        return (xs.min()! - ex, ys.min()! - ey, xs.max()! + ex, ys.max()! + ey)
    }
}
