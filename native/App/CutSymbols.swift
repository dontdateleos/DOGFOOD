import SwiftUI

/* The hand-cut symbols: solid shapes, as if cut from paper. Large on the heroes, small on the
   session pills. The outlines are in CutSymbolPaths.swift, written by tools/cut-symbols.py. */
enum CutSymbol: String, CaseIterable {
    case strength, run, stairs, bike, row, swim, mobility, water, food, sleep, recover, done

    /// A session's symbol: strength, run or mobility.
    static func session(_ type: String) -> CutSymbol { type == "strength" ? .strength : type == "run" ? .run : .mobility }
    /// A cardio machine's (CardioKind.key), where it has one.
    static func machine(_ key: String?) -> CutSymbol? {
        switch key {
        case "stairs": return .stairs
        case "bike": return .bike
        case "rower": return .row
        case "swim": return .swim
        default: return nil
        }
    }

    fileprivate static let paths: [CutSymbol: Path] = outlines.mapValues { text in
        var p = Path()
        for ring in text.split(separator: "|") {
            let v = ring.split(separator: " ").compactMap { Double($0) }
            var k = 0
            while k + 1 < v.count {
                let pt = CGPoint(x: v[k], y: v[k + 1])
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                k += 2
            }
            p.closeSubpath()
        }
        return p
    }
}

/// A symbol's outline, as large as fits, held to `align` (so its own edge meets the gutter).
struct CutShape: Shape {
    let symbol: CutSymbol
    var align: UnitPoint = .center
    func path(in r: CGRect) -> Path {
        guard let p = CutSymbol.paths[symbol] else { return Path() }
        let b = p.boundingRect
        guard b.width > 0, b.height > 0 else { return Path() }
        let k = min(r.width / b.width, r.height / b.height)
        let x = r.minX + (r.width - b.width * k) * align.x, y = r.minY + (r.height - b.height * k) * align.y
        return p.applying(CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: x - b.minX * k, ty: y - b.minY * k))
    }
}

/// The symbol in the current ink. Decoration: the words beside it say the same.
struct CutMark: View {
    let symbol: CutSymbol
    var size: CGFloat
    var align: UnitPoint = .center
    var body: some View {
        CutShape(symbol: symbol, align: align).fill(style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
