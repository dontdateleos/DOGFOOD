import SwiftUI

/* The Uptempo mark as a Shape, for the app (header, share card, launch curtain) and the widget,
   which does not link AppCore. The numbers are AppCore's UptempoMark (tools/uptempo-mark.mjs);
   AppCoreTests reads this file and checks they still agree.

   Drawn into the rect it is given, aspect kept, centred: the 706 × 330 viewBox from (22, 22). */
struct UptempoMarkShape: Shape {
    static let viewBox = CGRect(x: 22, y: 22, width: 706, height: 330)
    /// Each leaf's centre and height (the width is 1.12 × the height, the corners 0.26 × it).
    static let leaves: [(cx: CGFloat, cy: CGFloat, h: CGFloat)] = [(127, 262, 118), (337, 210, 146), (585, 150, 178)]
    static let widthRatio: CGFloat = 1.12, radiusRatio: CGFloat = 0.26
    static let rotateDegrees: CGFloat = -19, skewXDegrees: CGFloat = -34

    /// One leaf in viewBox units: SVG's translate(cx cy) rotate(-19) skewX(-34) on a rounded rectangle.
    static func leaf(_ i: Int) -> Path {
        let l = leaves[i], w = l.h * widthRatio
        let skew = CGAffineTransform(a: 1, b: 0, c: tan(skewXDegrees * .pi / 180), d: 1, tx: 0, ty: 0)
        let t = skew.concatenating(CGAffineTransform(rotationAngle: rotateDegrees * .pi / 180))
            .concatenating(CGAffineTransform(translationX: l.cx, y: l.cy))
        return Path(roundedRect: CGRect(x: -w / 2, y: -l.h / 2, width: w, height: l.h), cornerRadius: l.h * radiusRatio, style: .circular)
            .applying(t)
    }

    /// The viewBox mapped into `r`, aspect kept and centred.
    static func fit(_ r: CGRect) -> CGAffineTransform {
        let v = viewBox, s = min(r.width / v.width, r.height / v.height)
        let ox = r.minX + (r.width - v.width * s) / 2, oy = r.minY + (r.height - v.height * s) / 2
        return CGAffineTransform(translationX: -v.minX, y: -v.minY)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: ox, y: oy))
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        for i in Self.leaves.indices { p.addPath(Self.leaf(i)) }
        return p.applying(Self.fit(r))
    }
}
