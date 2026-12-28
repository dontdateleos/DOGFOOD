import Foundation
import StoreCore

/// A piece of a figure's drawing: an SVG element, its attributes in order, its children (nil for
/// an element written as <x .../>). The app paints this tree; the tests write it out as text.
public struct SVGNode: Equatable {
    public var name: String
    public var attrs: [(String, String)]
    public var children: [SVGNode]?
    public init(_ name: String, _ attrs: [(String, String)], _ children: [SVGNode]? = nil) { self.name = name; self.attrs = attrs; self.children = children }
    public func attr(_ k: String) -> String? { attrs.first { $0.0 == k }?.1 }
    public static func == (a: SVGNode, b: SVGNode) -> Bool {
        a.name == b.name && a.attrs.map(\.0) == b.attrs.map(\.0) && a.attrs.map(\.1) == b.attrs.map(\.1) && a.children == b.children
    }
    /// The element as the web's string would have it.
    public func write(into s: inout String) {
        s += "<"; s += name
        for (k, v) in attrs { s += " "; s += k; s += "=\""; s += v; s += "\"" }
        if let ch = children { s += ">"; for c in ch { c.write(into: &s) }; s += "</"; s += name; s += ">" } else { s += "/>" }
    }
    public var text: String { var s = ""; write(into: &s); return s }
}

/* The figures' drawing (index.html, PACEMADE FIGURES: shapes, zones, equipment, svg()). The body
   is three tones of dots inside its outline (a rim of finer dots where the light falls), the
   muscle in red dots that swell as it works, the implement in ink and card. */
extension Figures {
    public static let red = "#E5322D"
    static let card = "var(--pm-bg,#f6f4f1)"

    // MARK: numbers as the web writes them

    /// Number#toFixed(d) for d = 0 or 1: the nearer, the larger on a tie, computed on the exact value.
    static func fixed(_ x: Double, _ d: Int) -> String {
        if x == 0 { return d == 0 ? "0" : "0.0" }
        if !x.isFinite { return JSNumber.format(x) }
        let neg = x < 0, a = Swift.abs(x), scale = d == 0 ? 1.0 : 10.0
        let t = a * scale, r = t.rounded(.down), fr = t - r
        var n: Double
        if Swift.abs(fr - 0.5) > 1e-6 || t > 1e15 { n = fr > 0.5 ? r + 1 : r }
        else {
            // Close to a half: decide on the exact value (a tie is only possible when 2a, or 4a, is odd).
            let y = a * (d == 0 ? 2 : 4)
            if y == y.rounded(), y < 1e15, Int64(y) % 2 == 1 { n = r + 1 }
            else { n = Double(String(format: "%.\(d)f", a))! * scale; n = n.rounded() }
        }
        let i = Int64(n)
        let s = d == 0 ? String(i) : "\(i / 10).\(i % 10)"
        return neg ? "-" + s : s
    }
    @inline(__always) static func f(_ x: Double) -> String { fixed(x, 1) }
    /// A number as a template string prints it.
    @inline(__always) static func js(_ x: Double) -> String { JSNumber.format(x) }

    // MARK: shapes

    static func el(_ name: String, _ a: [(String, String)], _ ch: [SVGNode]? = nil) -> SVGNode { SVGNode(name, a, ch) }
    static func path(_ d: String, _ more: [(String, String)] = []) -> SVGNode { el("path", [("d", d)] + more) }
    static func disc(_ q: V, _ r: Double) -> SVGNode { el("circle", [("cx", f(q[0])), ("cy", f(q[1])), ("r", js(r))]) }
    static func poly(_ Q: [V]) -> String { "M" + Q.map { f($0[0]) + " " + f($0[1]) }.joined(separator: " L") + "Z" }

    /// limb(): a tapered segment from a to b with a bulge, and a round end at each joint.
    static func limb(_ a: V, _ b: V, _ w1: Double, _ w2: Double, _ bul: Double, _ at: Double) -> [SVGNode] {
        let dx = b[0] - a[0], dy = b[1] - a[1], hm = hypot(dx, dy), m = hm != 0 ? hm : 1, nx = -dy / m, ny = dx / m, N = 10
        var A: [V] = [], B: [V] = []
        for i in 0...N {
            let t = Double(i) / Double(N), w = w1 + (w2 - w1) * t + bul * sin(Double.pi * pow(t, at != 0 ? at : 1))
            let px = a[0] + dx * t, py = a[1] + dy * t
            A.append([px + nx * w, py + ny * w]); B.append([px - nx * w, py - ny * w])
        }
        return [path(poly(A + B.reversed())), disc(a, w1), disc(b, w2)]
    }
    static func foot(_ A: V, _ toe: V) -> SVGNode {
        path("M" + f(A[0] - 4) + " " + f(A[1] - 1) + " L" + f(toe[0] + 7) + " " + f(toe[1] + 3) + " L" + f(toe[0] + 7) + " " + f(toe[1] + 6)
             + " L" + f(A[0] - 6) + " " + f(A[1] + 5) + "Z", [("stroke-width", "2"), ("stroke-linejoin", "round")])
    }
    static func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> SVGNode {
        el("ellipse", [("cx", f(cx)), ("cy", f(cy)), ("rx", js(rx)), ("ry", js(ry))])
    }
    static func blob(_ q: V, _ rx: Double, _ ry: Double) -> SVGNode { ellipse(q[0], q[1], rx, ry) }
    static func mid(_ a: V, _ b: V, _ t: Double) -> V { [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t] }
    static func nrm(_ a: V, _ b: V) -> V { let dx = b[0] - a[0], dy = b[1] - a[1], hm = hypot(dx, dy), m = hm != 0 ? hm : 1; return [-dy / m, dx / m] }
    static func band(_ a: V, _ b: V, _ w1: Double, _ w2: Double, _ side: Double, _ f0: Double, _ f1: Double) -> SVGNode {
        let n = nrm(a, b)
        func g(_ t: Double, _ o: Double) -> V { let w = (w1 + (w2 - w1) * t) * o; return [a[0] + (b[0] - a[0]) * t + n[0] * w * side, a[1] + (b[1] - a[1]) * t + n[1] * w * side] }
        return path("M" + [g(f0, -0.1), g(f0, 1.5), g(f1, 1.5), g(f1, -0.1)].map { f($0[0]) + " " + f($0[1]) }.joined(separator: " L") + "Z")
    }

    // MARK: silhouettes

    static func foot3(_ A: V, _ toe: V) -> [SVGNode] {
        let dx = toe[0] - A[0], dy = toe[1] - A[1], m = hypot(dx, dy)
        if m < 6 { return [ellipse(A[0], A[1] + 3, 7, 5)] }
        let ux = dx / m, uy = dy / m, h = [A[0] - ux * 6, A[1] - uy * 6], t = [A[0] + ux * (m + 4), A[1] + uy * (m + 4)]
        return limb(h, t, 5.2, 3.2, 0, 1)
    }
    static func leg3(_ j: Joints, _ s: String) -> [SVGNode] {
        foot3(j["A" + s]!, j["toe" + s]!) + limb(j["A" + s]!, j["K" + s]!, 5, 7.4, 2.6, 0.8) + limb(j["K" + s]!, j["H" + s]!, 7.4, 9.4, 3.4, 0.9)
    }
    static func arm3(_ j: Joints, _ s: String) -> [SVGNode] {
        limb(j["S" + s]!, j["E" + s]!, 5.2, 4.2, 1.2, 1) + limb(j["E" + s]!, j["T" + s]!, 4.2, 3.4, 0.8, 1)
    }
    static func sil3(_ j: Joints, _ back: Bool) -> [SVGNode] {
        var o: [SVGNode] = []
        for s in ["L", "R"] {
            if (j.far["leg" + s] ?? false) == back { o += leg3(j, s) }
            if (j.far["arm" + s] ?? false) == back { o += arm3(j, s) }
        }
        if back { return o }
        let SL = j["SL"]!, SR = j["SR"]!
        let sw = hypot(SR[0] - SL[0], SR[1] - SL[1]) / 40, w = 10.4 + 2.6 * min(1, sw)
        return o + limb(j["HL"]!, j["HR"]!, 8.6, 8.6, 0, 1) + limb(j["Hc"]!, j["M"]!, w, w + 0.4, 1.4, 1) + limb(j["M"]!, j["Sc"]!, w + 0.4, w + 0.8, 1.4, 1)
            + limb(SL, SR, 5.6, 5.6, 0, 1) + limb(j["Sc"]!, j["hd"]!, 5, 6, 0, 1) + [disc(j["hd"]!, 10)]
    }
    static func frontSil(_ j: Joints) -> [SVGNode] {
        var o: [SVGNode] = []
        for q in [[j["AL"]!, j["KL"]!, j["HL"]!], [j["AR"]!, j["KR"]!, j["HR"]!]] {
            o.append(ellipse(q[0][0], q[0][1] + 3, 8, 4.5)); o += limb(q[0], q[1], 5, 7.4, 2.6, 0.8) + limb(q[1], q[2], 7.4, 9, 3.2, 0.9)
        }
        o += limb(j["HL"]!, j["HR"]!, 6, 6, 0, 1) + limb(j["Hc"]!, j["Sc"]!, 12, 13.5, 2.4, 1) + limb(j["SL"]!, j["SR"]!, 5.6, 5.6, 0, 1)
        for q in [[j["SL"]!, j["EL"]!, j["TL"]!], [j["SR"]!, j["ER"]!, j["TR"]!]] { o += limb(q[0], q[1], 5.2, 4.2, 1.2, 1) + limb(q[1], q[2], 4.2, 3.4, 0.8, 1) }
        return o + limb(j["Sc"]!, j["hd"]!, 5, 6, 0, 1) + [disc(j["hd"]!, 10)]
    }
    static func sil(_ j: Joints) -> [SVGNode] {
        if j.r3 { return sil3(j, false) }
        if j.fr { return frontSil(j) }
        let A = j["A"]!, K = j["K"]!, H = j["H"]!, S = j["S"]!, E = j["E"]!, T = j["T"]!, hd = j["hd"]!
        var o = [foot(A, j["toe"]!)] + limb(A, K, 5, 7.4, 2.6, 0.8) + limb(K, H, 7.4, 9.4, 3.4, 0.9)
        if let M = j["M"] { o += limb(H, M, 10.4, 10.8, 1.4, 1) + limb(M, S, 10.8, 11, 1.4, 1) } else { o += limb(H, S, 10.4, 11, 2.8, 1) }
        o += limb(S, E, 5.2, 4.2, 1.2, 1) + limb(E, T, 4.2, 3.4, 0.8, 1)
        if let W = j["W"] { o += limb(T, W, 3.6, 3, 0, 1) }
        o += limb(S, hd, 5, 6, 0, 1) + [disc(hd, 10)]
        if let K2 = j["K2"], let A2 = j["A2"] { o = [foot(A2, j["toe2"]!)] + limb(A2, K2, 5, 7.4, 2.6, 0.8) + limb(K2, H, 7.4, 9.4, 3.4, 0.9) + o }
        return o
    }

    // MARK: where the work is

    static func zone3(_ area: String?, _ j: inout Joints) -> [SVGNode] {
        var s: [SVGNode] = []
        func put(_ sd: String, _ sh: SVGNode) {
            let lim = sd == "C" ? false : (sd.hasPrefix("leg") || sd.hasPrefix("arm")) ? (j.far[sd] ?? false) : false
            if lim { j.zf.append(sh) } else { s.append(sh) }
        }
        for x in ["L", "R"] {
            let lg = "leg" + x, ar = "arm" + x
            switch area {
            case "quads_knees", "hamstrings", "adductors": put(lg, blob(mid(j["K" + x]!, j["H" + x]!, 0.5), 11, 11))
            case "calves", "ankles": put(lg, blob(mid(j["A" + x]!, j["K" + x]!, 0.5), 8, 10))
            case "biceps", "triceps": put(ar, blob(mid(j["S" + x]!, j["E" + x]!, 0.5), 7, 7))
            case "forearms": put(ar, blob(mid(j["E" + x]!, j["T" + x]!, 0.5), 6, 6))
            case "shoulders", "side_delts", "rear_delts": put("C", blob(j["S" + x]!, 10, 10))
            default: break
            }
        }
        let Hc = j["Hc"]!, M = j["M"]!, Sc = j["Sc"]!, hd = j["hd"]!
        switch area {
        case "glutes", "hips": put("C", blob(Hc, 14, 12))
        case "core": put("C", blob(mid(Hc, M, 0.7), 14, 12))
        case "lower_back": put("C", blob(mid(Hc, M, 0.4), 13, 10))
        case "chest", "thoracic": put("C", blob(mid(M, Sc, 0.55), 14, 11))
        case "neck": put("C", blob(mid(Sc, hd, 0.5), 8, 8))
        default: break
        }
        return s
    }
    static func zoneFr(_ area: String?, _ j: Joints) -> [SVGNode] {
        let g = { (k: String) in j[k]! }
        switch area {
        case "shoulders", "side_delts", "rear_delts":
            return [blob(g("SL"), 10, 10), blob(g("SR"), 10, 10), blob(mid(g("SL"), g("EL"), 0.5), 7, 9), blob(mid(g("SR"), g("ER"), 0.5), 7, 9)]
        case "chest": return [blob(mid(g("Hc"), g("Sc"), 0.78), 17, 10)]
        case "thoracic": return [blob(mid(g("Hc"), g("Sc"), 0.7), 16, 12)]
        case "core": return [blob(mid(g("Hc"), g("Sc"), 0.4), 15, 12)]
        case "lower_back": return [blob(mid(g("Hc"), g("Sc"), 0.2), 14, 9)]
        case "neck": return [blob(mid(g("Sc"), g("hd"), 0.5), 9, 7)]
        case "adductors", "hips", "glutes", "quads_knees", "hamstrings":
            return [blob(mid(g("KL"), g("HL"), 0.5), 8, 15), blob(mid(g("KR"), g("HR"), 0.5), 8, 15), blob(g("Hc"), 15, 10)]
        case "calves", "ankles": return [blob(mid(g("AL"), g("KL"), 0.5), 7, 12), blob(mid(g("AR"), g("KR"), 0.5), 7, 12)]
        case "biceps", "triceps": return [blob(mid(g("SL"), g("EL"), 0.5), 7, 9), blob(mid(g("SR"), g("ER"), 0.5), 7, 9)]
        case "forearms": return [blob(mid(g("EL"), g("TL"), 0.5), 6, 9), blob(mid(g("ER"), g("TR"), 0.5), 6, 9)]
        default: return []
        }
    }
    static func tor(_ j: Joints, _ t: Double) -> V {
        guard let M = j["M"] else { return mid(j["H"]!, j["S"]!, t) }
        return t < 0.5 ? mid(j["H"]!, M, t * 2) : mid(M, j["S"]!, t * 2 - 1)
    }
    static func zoneFl(_ area: String?, _ j: Joints) -> [SVGNode] {
        let g = { (k: String) in j[k]! }
        switch area {
        case "quads_knees", "hamstrings", "adductors": return [blob(mid(g("K"), g("H"), 0.5), 15, 11)]
        case "glutes", "hips": return [blob([g("H")[0], g("H")[1]], 13, 12)]
        case "calves", "ankles": return [blob(mid(g("A"), g("K"), 0.5), 12, 8)]
        case "lower_back": return [blob(tor(j, 0.25), 13, 9)]
        case "core": return [blob(tor(j, 0.35), 16, 9)]
        case "chest": return [blob(tor(j, 0.78), 14, 10)]
        case "thoracic": return [blob(tor(j, 0.65), 15, 10)]
        case "shoulders", "side_delts", "rear_delts": return [blob(g("S"), 11, 11)]
        case "biceps", "triceps": return [blob(mid(g("S"), g("E"), 0.5), 9, 7)]
        case "forearms": return [blob(mid(g("E"), g("T"), 0.5), 9, 6)]
        case "neck": return [blob(mid(g("S"), g("hd"), 0.5), 7, 8)]
        default: return []
        }
    }
    static func zoneOf(_ area: String?, _ j: inout Joints) -> [SVGNode] {
        if j.r3 { return zone3(area, &j) }
        if j.fr { return zoneFr(area, j) }
        if j.fl { return zoneFl(area, j) }
        let jj = j, g = { (k: String) in jj[k]! }
        switch area {
        case "quads_knees": return [band(g("K"), g("H"), 7.4, 9.4, 1, 0.1, 0.95)]
        case "hamstrings": return [band(g("K"), g("H"), 7.4, 9.4, -1, 0.05, 0.95)]
        case "glutes", "hips": return [blob([g("H")[0] - 5, g("H")[1] - 2], 12, 11)]
        case "calves", "ankles": return [band(g("A"), g("K"), 5, 7.4, -1, 0.1, 0.9)]
        case "lower_back": return [band(g("H"), g("S"), 10.4, 11, -1, 0.05, 0.5)]
        case "core": return [band(g("H"), g("S"), 10.4, 11, 1, 0.1, 0.7)]
        case "chest": return [band(g("H"), g("S"), 10.4, 11, 1, 0.55, 1), blob([g("S")[0] + 4, g("S")[1] + 6], 9, 9)]
        case "shoulders", "side_delts": return [blob([g("S")[0] + 2, g("S")[1] + 2], 11, 11)]
        case "rear_delts": return [blob([g("S")[0] - 4, g("S")[1] + 2], 10, 10)]
        case "thoracic": return [band(g("H"), g("S"), 10.4, 11, -1, 0.35, 1)]
        case "biceps": return [band(g("S"), g("E"), 5.2, 4.2, 1, 0.1, 0.95)]
        case "triceps": return [band(g("S"), g("E"), 5.2, 4.2, -1, 0.1, 0.95)]
        case "forearms": return [band(g("E"), g("T"), 4.2, 3.4, 0, 0, 1)]
        case "adductors": return [band(g("K"), g("H"), 7.4, 9.4, -1, 0.4, 1)]
        case "neck": return [blob([g("hd")[0] - 3, g("hd")[1] + 12], 6, 9)]
        default: return []
        }
    }

    // MARK: equipment

    static func ink(_ w: Double, _ o: Double? = nil) -> [(String, String)] {
        [("fill", "none"), ("stroke", "currentColor"), ("stroke-width", js(w))] + (o.map { [("stroke-opacity", js($0))] } ?? [])
    }
    static let round: [(String, String)] = [("stroke-linecap", "round")]
    static func plate(_ x: Double, _ y: Double, _ sm: Bool, _ r: Double = 13) -> [SVGNode] {
        [el("circle", [("cx", f(x)), ("cy", f(y)), ("r", js(r)), ("fill", card), ("stroke", "currentColor"), ("stroke-width", sm ? "3.2" : "1.2")]),
         el("circle", [("cx", f(x)), ("cy", f(y)), ("r", sm ? "4" : "2.6"), ("fill", "currentColor")])]
    }
    static func hex(_ x: Double, _ y: Double, _ r: Double, _ fill: String) -> SVGNode {
        var q: [String] = []
        for i in 0..<6 { let a = Double(i * 60) * Double.pi / 180; q.append(f(x + r * cos(a)) + " " + f(y + r * sin(a))) }
        return path("M" + q.joined(separator: " L") + "Z", [("fill", fill), ("stroke", "currentColor"), ("stroke-width", "1"), ("stroke-linejoin", "round")])
    }
    static func dashed(_ d: String, _ w: String, _ dash: String) -> SVGNode {
        path(d, [("stroke", "currentColor"), ("stroke-width", w), ("stroke-dasharray", dash), ("fill", "none")])
    }
    static func ringC(_ cx: String, _ cy: String, _ r: String, _ w: String) -> SVGNode {
        el("circle", [("cx", cx), ("cy", cy), ("r", r), ("fill", card), ("stroke", "currentColor"), ("stroke-width", w)])
    }
    static func dot(_ cx: String, _ cy: String, _ r: String, _ more: [(String, String)] = []) -> SVGNode {
        el("circle", [("cx", cx), ("cy", cy), ("r", r), ("fill", "currentColor")] + more)
    }

    static func equip(_ eq: String?, _ j: Joints, _ sm: Bool, _ a: [String: Double]?) -> [SVGNode] {
        let t = j["W"] ?? j["T"]!, x = t[0], y = t[1]
        func A(_ k: String) -> Double? { a?[k].flatMap { $0 != 0 && !$0.isNaN ? $0 : nil } }
        switch eq {
        case "bar": return plate(x, y - 5, sm, 13)
        case "plate": return plate(x, y - 3, sm, 10)
        case "db": return [hex(x - 4, y - 1, 9, card), hex(x, y, 9.5, "currentColor")]
        case "dbv": return [path("M" + f(x) + " " + f(y - 12) + "V" + f(y + 12), ink(sm ? 4 : 2.6)), hex(x, y - 14, 8.5, "currentColor"), hex(x, y + 14, 8.5, "currentColor")]
        case "kb":
            let S = j["S"]!, g = atan2(y - S[1], x - S[0]) * 180 / Double.pi
            return [el("g", [("transform", "translate(" + f(x) + " " + f(y) + ") rotate(" + f(g) + ")")],
                       [path("M6 -8 C-8 -8 -8 8 6 8", ink(sm ? 4 : 2.6)), el("circle", [("cx", "22"), ("cy", "0"), ("r", "13"), ("fill", "currentColor")])])]
        case "ball":
            return [ringC(f(x), f(y), "12", sm ? "3" : "1.3"),
                    path("M" + f(x - 12) + " " + f(y) + "H" + f(x + 12) + "M" + f(x) + " " + f(y - 12) + "V" + f(y + 12), [("stroke", "currentColor"), ("stroke-width", sm ? "1.6" : "0.7"), ("fill", "none")])]
        case "band": return [dashed("M" + f(x) + " " + f(y) + "L" + f(x) + " 268", sm ? "2.6" : "1", "2 3")]
        case "cable":
            let cx = A("px") ?? 256, cy = A("py") ?? 60
            return [path("M" + js(cx + 11) + " " + js(cy - 30) + "V270", ink(sm ? 7 : 6, 0.85) + round), ringC(js(cx), js(cy), "9", sm ? "3" : "1.3"),
                    path("M" + js(cx) + " " + js(cy) + "L" + f(x) + " " + f(y), ink(sm ? 2.4 : 1.1)), dot(f(x), f(y), "3.4")]
        case "pullbar":
            return [path("M196 -22V268", ink(sm ? 6 : 5, 0.8) + round), path("M196 -22H" + f(x), ink(sm ? 5 : 2) + round), dot(f(x), f(y), sm ? "6" : "5")]
        case "roller":
            let R = j["R"] ?? [160, 262]
            return [ringC(f(R[0]), f(R[1]), "10", sm ? "3" : "1.3"), dot(f(R[0]), f(R[1]), "3", [("fill-opacity", ".5")])]
        case "dbpair": return [hex(j["TL"]![0], j["TL"]![1], 8.5, "currentColor"), hex(j["TR"]![0], j["TR"]![1], 8.5, "currentColor")]
        case "bandline": return [dashed("M" + f(j["TL"]![0]) + " " + f(j["TL"]![1]) + "L" + f(j["TR"]![0]) + " " + f(j["TR"]![1]), sm ? "3" : "1.4", "3 3")]
        case "cabpair":
            let TL = j["TL"]!, TR = j["TR"]!, w = sm ? "2.6" : "1.2"
            return [path("M" + f(TL[0]) + " " + f(TL[1]) + "L" + f(TL[0] - 62) + " 20M" + f(TR[0]) + " " + f(TR[1]) + "L" + f(TR[0] + 62) + " 20", [("stroke", "currentColor"), ("stroke-width", w), ("fill", "none")]),
                    ringC(f(TL[0] - 62), "20", "6", w), ringC(f(TR[0] + 62), "20", "6", w)]
        case "wheel": return [ringC(f(x), f(y + 1), "13", sm ? "3.4" : "1.4"), dot(f(x), f(y + 1), "3")]
        case "handle": return [ringC(f(x), f(y), "4.5", sm ? "2.6" : "1.3")]
        case "rail": return [path("M" + f(x + 3) + " " + f(y) + "V270", ink(sm ? 6 : 5, 0.75) + round), path("M" + f(x - 8) + " " + f(y) + "H" + f(x + 3), ink(sm ? 5 : 3.4) + round)]
        case "hpair": return [ringC(f(j["TL"]![0]), f(j["TL"]![1]), "4.5", sm ? "2.6" : "1.3"), ringC(f(j["TR"]![0]), f(j["TR"]![1]), "4.5", sm ? "2.6" : "1.3")]
        case "railL":
            let TL = j["TL"]!
            return [path("M" + f(TL[0] - 3) + " " + f(TL[1]) + "V270", ink(sm ? 6 : 5, 0.75) + round), path("M" + f(TL[0] - 3) + " " + f(TL[1]) + "H" + f(TL[0] + 8), ink(sm ? 5 : 3.4) + round)]
        // A golf club from the hands; the pose's rp is its angle as a turn (0.25 points at the ground).
        case "club":
            let ca = j.rp * Double.pi * 2, ex = x + cos(ca) * 78, ey = y + sin(ca) * 78
            return [path("M" + f(x) + " " + f(y) + "L" + f(ex) + " " + f(ey), ink(sm ? 3 : 1.6) + round),
                    path("M" + f(ex) + " " + f(ey) + "L" + f(ex + cos(ca + 1.57) * 9) + " " + f(ey + sin(ca + 1.57) * 9), ink(sm ? 5 : 3.4) + round)]
        // An exercise bike under a seated figure: saddle at (sx,sy), cranks at (cx,cy), bars at (hx,hy).
        case "bike":
            let sx = A("sx") ?? 118, sy = A("sy") ?? 160, cx = A("cx") ?? 150, cy = A("cy") ?? 226, bx = A("hx") ?? 200, by = A("hy") ?? 140, fw = cx + 44
            var d = "M" + js(sx) + " " + js(sy) + "L" + js(cx) + " " + js(cy) + "L" + js(fw) + " " + js(cy + 8)
            d += "M" + js(cx) + " " + js(cy) + "L" + js(bx - 6) + " " + js(by + 30) + "L" + js(bx - 2) + " " + js(by)
            d += "M" + js(bx - 10) + " " + js(by) + "H" + js(bx + 8) + "M" + js(sx - 22) + " 268H" + js(fw + 30)
            d += "M" + js(cx) + " " + js(cy) + "L" + js(sx - 10) + " 268"
            return [path("M" + js(sx - 14) + " " + js(sy) + "H" + js(sx + 14), ink(sm ? 6 : 5) + round),
                    path(d, ink(sm ? 3.4 : 2) + round + [("stroke-linejoin", "round")]),
                    ringC(js(fw), js(cy + 8), "26", sm ? "3" : "1.4"), dot(js(fw), js(cy + 8), "3"), dot(js(cx), js(cy), "5")]
        case "wall": return [path("M" + js(A("wx") ?? 178) + " -40V272", ink(sm ? 6 : 5, 0.7) + round)]
        case "box":
            let by = A("by") ?? 232
            return [el("rect", [("x", js(A("bx") ?? 132)), ("y", js(by)), ("width", js(A("bw") ?? 56)), ("height", js(270 - by)), ("rx", "2"), ("fill", card), ("stroke", "currentColor"), ("stroke-width", sm ? "3" : "1.2")])]
        case "sled":
            return [path("M" + f(x) + " " + f(y) + "L" + f(x + 10) + " 238", ink(sm ? 5 : 3.4) + round),
                    el("rect", [("x", f(x + 4)), ("y", "236"), ("width", "46"), ("height", "32"), ("rx", "3"), ("fill", "currentColor"), ("fill-opacity", ".8")])]
        case "sledb":
            let H = j["H"]!
            return [path("M" + f(H[0]) + " " + f(H[1]) + "L" + f(H[0] - 96) + " 252", ink(sm ? 2.6 : 1.2)),
                    el("rect", [("x", f(H[0] - 140)), ("y", "240"), ("width", "46"), ("height", "28"), ("rx", "3"), ("fill", "currentColor"), ("fill-opacity", ".8")])]
        case "jrope":
            let rp = j.rp, top = j["hd"]![1] - 30, bot = 270.0, ay = top + (bot - top) * rp, hx = (j["Hc"] ?? j["H"]!)[0] + 6
            return [path("M" + f(x) + " " + f(y) + "Q" + f(x + 18) + " " + f((y + ay) / 2) + " " + f(hx) + " " + f(ay), [("stroke", "currentColor"), ("stroke-width", sm ? "2.6" : "1.3"), ("fill", "none")])]
        case "ropes":
            var o: [SVGNode] = []
            for (i, t) in [j["TL"]!, j["TR"]!].enumerated() {
                var d = "M" + f(t[0]) + " " + f(t[1])
                let ax = 250.0, ay = 264.0, N = 24
                for q in 1...N {
                    let u = Double(q) / Double(N), wx = t[0] + (ax - t[0]) * u
                    let wy = t[1] + (ay - t[1]) * u + sin(u * Double.pi * 3 + j.rp * Double.pi * 2 + Double(i) * Double.pi) * 9 * (1 - u)
                    d += "L" + f(wx) + " " + f(wy)
                }
                o.append(path(d, [("stroke", "currentColor"), ("stroke-width", sm ? "3" : "1.4"), ("fill", "none")]))
            }
            return o + [dot("250", "264", "4")]
        case "hurdle":
            let hx2 = A("hx") ?? 120
            return [path("M" + js(hx2) + " 272V214M" + js(hx2 - 7) + " 214H" + js(hx2 + 7), ink(sm ? 5 : 3) + round)]
        case "landmine":
            let P0 = j["PV"]!, pl = [P0[0] + (x - P0[0]) * 0.82, P0[1] + (y - P0[1]) * 0.82]
            return [path("M" + f(P0[0]) + " " + f(P0[1]) + "L" + f(x) + " " + f(y), ink(sm ? 4.4 : 2.4) + round)] + plate(pl[0], pl[1], sm, 9) + [dot(f(P0[0]), f(P0[1]), "4")]
        case "bandup": return [dashed("M" + f(x) + " " + f(y) + "L" + f(x + 6) + " -40", sm ? "2.6" : "1", "2 3")]
        case "bandside": return [dashed("M" + f(x) + " " + f(y) + "L" + js(A("px") ?? 230) + " " + f(y), sm ? "2.6" : "1", "2 3")]
        case "bandft":
            let AL = j["AL"]!, AR = j["AR"]!
            return [dashed("M" + f(AL[0]) + " " + f(AL[1] - 14) + "L" + f(AR[0]) + " " + f(AR[1] - 14), sm ? "3" : "1.4", "3 3")]
        case "bandK": let K = j["K"]!; return [dashed("M" + f(K[0]) + " " + f(K[1]) + "L240 " + f(K[1]), sm ? "2.6" : "1", "2 3")]
        case "bandA":
            let tA = j["AR"] ?? j["A2"] ?? j["A"]!
            return [dashed("M" + f(tA[0]) + " " + f(tA[1] - 6) + "L" + js(A("px") ?? 230) + " " + f(tA[1] - 6), sm ? "2.6" : "1", "2 3")]
        case "cableA":
            let c2 = j["A2"] ?? j["A"]!, px = a?["px"] ?? .nan, py = a?["py"] ?? .nan
            return [path("M" + js(px + 11) + " " + js(py - 30) + "V270", ink(sm ? 7 : 6, 0.85) + round), ringC(js(px), js(py), "9", sm ? "3" : "1.3"),
                    path("M" + js(px) + " " + js(py) + "L" + f(c2[0]) + " " + f(c2[1]), ink(sm ? 2.4 : 1.1)),
                    path("M" + f(x + 3) + " " + f(y) + "V270", ink(sm ? 6 : 5, 0.75) + round)]
        case "rower":
            return [path("M10 262H230", ink(sm ? 7 : 6, 0.8) + round), ringC("232", "222", "18", sm ? "3.4" : "1.4"),
                    path("M" + f(x) + " " + f(y) + "L232 222", ink(sm ? 2.4 : 1.1)), path("M196 232L206 262", ink(sm ? 6 : 4, 0.8) + round)]
        case "skierg":
            return [path("M214 -40V270", ink(sm ? 7 : 6, 0.85) + round), path("M206 -24L" + f(x) + " " + f(y), ink(sm ? 2.4 : 1.1)), dot(f(x), f(y), "3.4")]
        case "bag": return [el("ellipse", [("cx", f(x + 8)), ("cy", f(y)), ("rx", "16"), ("ry", "13"), ("fill", "currentColor"), ("fill-opacity", ".85")])]
        case "dbr":
            let r = j.dr * Double.pi / 180, cx2 = sin(r) * 13, cy2 = -cos(r) * 13
            return [path("M" + f(x - cx2) + " " + f(y - cy2) + "L" + f(x + cx2) + " " + f(y + cy2), ink(sm ? 4 : 2.6)),
                    hex(x + cx2 * 1.1, y + cy2 * 1.1, 7.5, "currentColor"), hex(x - cx2 * 1.1, y - cy2 * 1.1, 7.5, "currentColor")]
        // Seen from the front (FigureForms.swift; the web has no front views): a bar across both
        // hands with its plates edge on (barB: behind the neck, so the neck hides its middle).
        case "barF", "barB":
            let TL = j["TL"]!, TR = j["TR"]!, g = atan2(TR[1] - TL[1], TR[0] - TL[0]) * 180 / Double.pi
            let plateF: [(String, String)] = [("y", "-13"), ("width", "5"), ("height", "26"), ("rx", "2"), ("fill", card), ("stroke", "currentColor"), ("stroke-width", sm ? "3.2" : "1.2")]
            return [el("g", [("transform", "translate(" + f((TL[0] + TR[0]) / 2) + " " + f((TL[1] + TR[1]) / 2 - 5) + ") rotate(" + f(g) + ")")],
                       [path(eq == "barB" ? "M-66 0H-8M8 0H66" : "M-66 0H66", ink(sm ? 4 : 2.2) + round), el("rect", [("x", "-61")] + plateF), el("rect", [("x", "56")] + plateF)])]
        case "slider": return [el("ellipse", [("cx", f(j["A"]![0] + 4)), ("cy", "268"), ("rx", "12"), ("ry", "3.4"), ("fill", "currentColor")])]
        default: return []
        }
    }
}

// MARK: - the drawing

extension Figures.Tables {
    typealias F = Figures

    /// poseAt(): the pose k of the way through the move (via the middle pose when there is one).
    func poseAt(_ a: Figures.Arc, _ k: Double) -> Figures.Pose {
        if let m = a.m { return k < 0.5 ? .mix(a.a, m, k * 2) : .mix(m, a.b, k * 2 - 1) }
        return .mix(a.a, a.b, k)
    }
    func zonesFor(_ id: String, _ j: inout Figures.Joints) -> (p: [SVGNode], s: [SVGNode]) {
        if let ea = entry(id), ea.zo { return ((ea.z ?? []).flatMap { F.zoneOf($0, &j) }, []) }
        if id.hasPrefix("d_"), let q = arc[String(id.dropFirst(2))] { return ((q.z ?? []).flatMap { F.zoneOf($0, &j) }, []) }
        let e = lib[id]
        let p = F.zoneOf(e?.area, &j)
        let s = e?.secondaryArea.map { F.zoneOf($0, &j) } ?? []
        return (p, s)
    }
    /// The box the figure is fitted to, through its whole move (fitOf).
    func fit(_ id: String, _ a: Figures.Arc) -> String {
        lock.lock(); if let v = fits[id] { lock.unlock(); return v }; lock.unlock()
        var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
        func take(_ q: Figures.V) { x0 = min(x0, q[0]); x1 = max(x1, q[0]); y0 = min(y0, q[1]); y1 = max(y1, q[1]) }
        for i in 0...10 {
            let j = F.joints(poseAt(a, Double(i) / 10), a.ep)
            for n in ["A", "K", "H", "S", "hd", "T", "toe", "K2", "A2", "R", "AL", "AR", "TL", "TR", "SL", "SR", "KL", "KR", "M", "W"] { if let q = j[n] { take(q) } }
            j.pts.forEach(take)
        }
        if a.fb { for b in a.boxes { x0 = min(x0, b["bx"] ?? .nan); x1 = max(x1, (b["bx"] ?? .nan) + (b["bw"] ?? .nan)); y0 = min(y0, b["by"] ?? .nan) } }
        y1 = max(y1, 272); y0 -= (a.ext ?? 0)
        if a.eq == "pullbar" { x1 = max(x1, 200) }
        x0 -= 10; x1 += 12; y0 -= 12
        let w = x1 - x0, h = y1 - y0, sz = max(w, h)
        let v = [F.fixed(x0 - (sz - w) / 2, 0), F.fixed(y0 - (sz - h) / 2, 0), F.fixed(sz, 0), F.fixed(sz, 0)].joined(separator: " ")
        lock.lock(); fits[id] = v; lock.unlock()
        return v
    }
    func shadeMask(_ id: String, _ j: Figures.Joints, _ d: Double) -> SVGNode {
        let box: [(String, String)] = [("x", "-80"), ("y", "-120"), ("width", "480"), ("height", "480")]
        return SVGNode("mask", [("id", id), ("maskUnits", "userSpaceOnUse")] + box, [
            SVGNode("rect", box + [("fill", "#000")]),
            SVGNode("g", [("fill", "#fff"), ("stroke", "#fff")], F.sil(j)),
            SVGNode("g", [("fill", "#000"), ("stroke", "#000"), ("transform", "translate(-" + F.js(d) + " -" + F.js(d * 0.85) + ")")], F.sil(j)),
        ])
    }
    func dots(_ id: String, _ sp: Double, _ r: Double, _ col: String) -> SVGNode {
        SVGNode("pattern", [("id", id), ("width", F.js(sp)), ("height", F.js(sp)), ("patternUnits", "userSpaceOnUse")],
                [SVGNode("circle", [("cx", F.js(sp / 2)), ("cy", F.js(sp / 2)), ("r", F.js(r)), ("fill", col)])])
    }

    /// PM.svg(id, k, {sm, lite, uid}): the figure k of the way through its move, as an SVG tree.
    /// sm: drawn small (heavier lines, wider dots); lite: without the shading (as small figures
    /// animate). Nil when the id has no figure.
    public func svg(_ id: String, _ k: Double, sm: Bool = false, lite: Bool = false, uid: String = "x") -> SVGNode? {
        guard let a = entry(id) else { return nil }
        if !id.hasPrefix("d_") && lib[id] == nil { return nil }
        return draw(id, a, F.joints(poseAt(a, k), a.ep), k, sm: sm, lite: lite, uid: uid, eq: implement(id, a), viewBox: fit(id, a))
    }
    /// The implement an id is drawn with (EQ_OVER gives some lifts another, or none).
    func implement(_ id: String, _ a: Figures.Arc) -> String? {
        let eq: String? = eqOver.keys.contains(id) ? eqOver[id]! : a.eq
        return a.eq == "wall" ? nil : eq
    }
    /// The drawing of one set of joints: the web's svg() from the joints on. The other views and
    /// forms (FigureForms.swift) hand it their own joints, implement and box.
    func draw(_ id: String, _ a: Figures.Arc, _ joints: Figures.Joints, _ k: Double, sm: Bool, lite: Bool, uid: String, eq: String?, viewBox: String) -> SVGNode {
        let q = sm ? 1.8 : 1, qr = sm ? 2.0 : 1, u = "pm" + uid
        var j = joints
        let z = zonesFor(id, &j), eff = 0.3 + 0.7 * k
        let big: [(String, String)] = [("x", "-80"), ("y", "-120"), ("width", "480"), ("height", "480")]
        func R(_ p: String) -> SVGNode { SVGNode("rect", big + [("fill", "url(#" + u + p + ")")]) }
        let silJ = F.sil(j)
        var defs: [SVGNode] = [SVGNode("clipPath", [("id", u + "c")], silJ)]
        if lite {
            defs += [dots(u + "b", 6 * q, 0.85 * qr, "currentColor"), dots(u + "p", 3 * q, (0.6 + 1.2 * eff) * qr, F.red)]
        } else {
            defs += [shadeMask(u + "m1", j, sm ? 10 : 11), shadeMask(u + "m2", j, 5),
                     dots(u + "b", 6 * q, 0.85 * qr, "currentColor"), dots(u + "n", 4.4 * q, 1.05 * qr, "currentColor"),
                     dots(u + "o", 3.2 * q, 1.2 * qr, "currentColor"), dots(u + "p", 3 * q, (0.6 + 1.2 * eff) * qr, F.red)]
        }
        func G(_ s: [SVGNode], _ op: String) -> [SVGNode] { s.isEmpty ? [] : [SVGNode("g", [("fill", "url(#" + u + "p)"), ("opacity", op)], s)] }
        var back: [SVGNode] = []
        if j.r3 {
            let fs = F.sil3(j, true)
            if !fs.isEmpty {
                back = [SVGNode("defs", [], [SVGNode("clipPath", [("id", u + "f")], fs),
                                             SVGNode("mask", [("id", u + "k"), ("maskUnits", "userSpaceOnUse")] + big, [
                                                SVGNode("rect", big + [("fill", "#fff")]),
                                                SVGNode("g", [("fill", "#000"), ("stroke", "#000"), ("stroke-width", "3")], silJ)])]),
                        SVGNode("g", [("mask", "url(#" + u + "k)")], [SVGNode("g", [("clip-path", "url(#" + u + "f)")], [R("b")] + G(j.zf, "0.6"))])]
            }
        }
        let body: SVGNode = lite
            ? SVGNode("g", [("clip-path", "url(#" + u + "c)")], [R("b")] + G(z.p, "1") + G(z.s, "0.55"))
            : SVGNode("g", [("clip-path", "url(#" + u + "c)")], [R("b"), SVGNode("g", [("mask", "url(#" + u + "m1)")], [R("n")]),
                                                                   SVGNode("g", [("mask", "url(#" + u + "m2)")], [R("o")])] + G(z.p, "1") + G(z.s, "0.55"))
        let gnd = SVGNode("path", [("d", "M-60 272H340"), ("stroke", "currentColor"), ("stroke-opacity", ".45"), ("stroke-width", sm ? "3" : "0.8"), ("fill", "none")])
        var kids: [SVGNode] = [SVGNode("defs", [], defs), gnd]
        kids += a.boxes.flatMap { F.equip("box", j, sm, $0) }
        for p in a.pads {
            kids.append(SVGNode("path", [("d", "M" + F.js(p[0]) + " " + F.js(p[1]) + "L" + F.js(p[2]) + " " + F.js(p[3])), ("stroke", "currentColor"), ("stroke-opacity", ".78"),
                                         ("stroke-width", sm ? "7" : "6"), ("stroke-linecap", "round"), ("fill", "none")]))
            if p.count > 4, p[4] != 0 {
                kids.append(SVGNode("path", [("d", "M" + F.js(p[0]) + " " + F.js(p[1]) + "V270M" + F.js(p[2]) + " " + F.js(p[3]) + "V270"), ("stroke", "currentColor"),
                                             ("stroke-opacity", ".5"), ("stroke-width", sm ? "3" : "1.4"), ("fill", "none")]))
            }
        }
        if a.plat, let A = j["A"], let H = j["H"] {
            let dx = A[0] - H[0], dy = A[1] - H[1], hm = F.hypot(dx, dy), m = hm != 0 ? hm : 1, ux = dx / m, uy = dy / m, cx = A[0] + ux * 12, cy = A[1] + uy * 12
            kids.append(SVGNode("path", [("d", "M" + F.f(cx - uy * 30) + " " + F.f(cy + ux * 30) + "L" + F.f(cx + uy * 30) + " " + F.f(cy - ux * 30)), ("stroke", "currentColor"),
                                         ("stroke-opacity", ".85"), ("stroke-width", sm ? "7" : "6"), ("stroke-linecap", "round"), ("fill", "none")]))
        }
        if a.eq == "wall" { kids += F.equip("wall", j, sm, a.wx.map { ["wx": $0] } ?? [:]) }
        kids += back
        kids.append(body)
        kids += F.equip(eq, j, sm, a.cab)
        return SVGNode("svg", [("viewBox", viewBox), ("preserveAspectRatio", "xMidYMid meet"), ("aria-hidden", "true")], kids)
    }

    /// FNV-1a, 64 bits, of the drawing's text, as tools/figures-dump.mjs hashes the web's.
    public static func hash(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for c in s.utf8 { h ^= UInt64(c); h = h &* 0x100000001b3 }
        let hx = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hx.count) + hx
    }
}
