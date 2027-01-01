import Foundation

/* THE BODY STANDING, for Progress's Muscles: the same mannequin as the exercise figures, seen from any side all
   the way round, each muscle as bright as it is told. The body is bent and smoothed once; a picture is then a
   turn, a draw and the light, and it knows which muscle is under each point, so a tap can find one. */

/// A drawing of the standing body, in premultiplied RGBA, row by row from the top, and the muscle at each point.
public struct BodyView: Sendable {
    public let width: Int, height: Int
    public let rgba: [UInt8]
    /// Which of `BodyStand.areas` is at each point, one up; 0 where there is none.
    public let under: [UInt8]

    /// The muscle at a point (0 to 1 across and down), or the nearest within `reach` (a part of the width).
    public func area(x: Double, y: Double, reach: Double = 0.06) -> String? {
        let cx = Int(x * Double(width)), cy = Int(y * Double(height)), r = max(1, Int(reach * Double(width)))
        var best: (Int, UInt8)? = nil
        for v in max(0, cy - r)..<max(max(0, cy - r), min(height, cy + r + 1)) {
            for u in max(0, cx - r)..<max(max(0, cx - r), min(width, cx + r + 1)) {
                let a = under[v * width + u], d = (u - cx) * (u - cx) + (v - cy) * (v - cy)
                if a > 0, d <= r * r, d < best?.0 ?? .max { best = (d, a) }
            }
        }
        return best.map { BodyStand.areas[Int($0.1) - 1] }
    }
}

public final class BodyStand: @unchecked Sendable {
    /// Every muscle the page counts has its own place here.
    public static let areas = MusclesScreen.order

    /// The part of the body a picture shows, in body heights: across from its middle, and up from the floor.
    public struct Frame: Hashable, Sendable {
        public var middle: Double, width: Double, height: Double
        public init(middle: Double, width: Double, height: Double) { self.middle = middle; self.width = width; self.height = height }
        /// Head to foot.
        public static let whole = Frame(middle: 0.5, width: 0.5, height: 1.04)
        /// How high on the body each muscle is.
        static let up: [String: Double] = ["chest": 0.742, "thoracic": 0.715, "shoulders": 0.79, "side_delts": 0.785, "rear_delts": 0.785, "biceps": 0.68, "triceps": 0.68,
                                           "forearms": 0.55, "core": 0.615, "lower_back": 0.60, "neck": 0.862, "quads_knees": 0.385, "hamstrings": 0.39, "glutes": 0.515,
                                           "hips": 0.505, "adductors": 0.42, "calves": 0.205, "ankles": 0.055]
        /// How far down this picture a muscle is, 0 to 1.
        public func down(_ area: String) -> Double { min(1, max(0, (middle + height / 2 - (BodyStand.Frame.up[area] ?? 0.5)) / height)) }
        /// Closer, on one muscle: as tall as about half the body, its head or its feet kept in where they are near.
        public static func close(_ area: String, across: Double) -> Frame {
            let h = 0.56, y = BodyStand.Frame.up[area] ?? 0.5
            // From the chest up the head is whole, not cut across.
            return Frame(middle: y > 0.66 ? 1.02 - h / 2 : max(h / 2 - 0.02, y), width: h * across, height: h)
        }
    }

    /// The side a muscle is best seen from, in degrees: 0 the front, -90 its right side (facing right), 180 the back.
    public static func side(_ area: String) -> Double {
        switch area {
        case "thoracic", "lower_back", "glutes", "hamstrings", "calves", "rear_delts", "triceps": return -155
        case "side_delts", "hips": return -70
        default: return -25
        }
    }
    /// How it stands as the page opens.
    public static let start: Double = -32

    private let p: [P3], n: [P3], wear: [Float], quads: [SIMD4<Int32>], plainQuads: [SIMD4<Int32>]
    /// How much each point is each muscle (a run of points per muscle), and the one it is most.
    private let zones: [[Float]], most: [UInt8]
    /// The plain mesh's points come first among the finer one's.
    private let base: Int

    public init(_ mesh: BodyMesh) {
        let m = mesh.refined(Self.plain(mesh.bent(Self.pose), mesh), [Float](repeating: 0, count: mesh.rest.count))
        let s = BodyPose.perHeight, foot = m.p.map(\.y).min() ?? 0, top = m.p.map(\.y).max() ?? 1
        let all = m.p.reduce(P3.zero, +) / Float(max(1, m.p.count))
        // One body height tall whoever it is, its middle on the line it turns about.
        let k = min(1 / s, 1 / max(1, top - foot))
        p = m.p.map { P3(($0.x - all.x) * k, ($0.y - foot) * k, ($0.z - all.z) * k) }
        n = m.n.map(unit); wear = m.wear; quads = m.quads
        plainQuads = mesh.quads.map { SIMD4<Int32>(truncatingIfNeeded: $0) }; base = mesh.rest.count
        var z: [[Float]] = []
        for a in Self.areas { z.append(mesh.refined(mesh.rest, Self.place(a, mesh)).glow) }
        zones = z
        most = (0..<m.p.count).map { i in
            var best: Float = 0.3, at: UInt8 = 0
            for a in z.indices where z[a][i] > best { best = z[a][i]; at = UInt8(a + 1) }
            return at
        }
    }

    /// Standing square on, arms easy at the sides.
    static let pose: BodyPose = {
        var o = BodyPose()
        let f = Figures.Tables.ground
        o.H = P3(0, 113, 0); o.M = P3(0, 147, 1); o.C = P3(0, 181, -1); o.head = P3(0, 222, 3)
        for s in 0..<2 {   // it faces us: its left is on the right of the picture
            let z: Float = s == 0 ? 1 : -1
            o.side[s] = .init(S: P3(z * 25, 181, -1), E: P3(z * 34, 148, -5), T: P3(z * 39, 116, 3), H: P3(z * 13, 113, 0), K: P3(z * 13.5, 54, 1),
                              A: P3(z * 14, f + 11, -3), toe: P3(z * 19, f + 7, 20))
        }
        return o
    }()

    /// Where each muscle is, as a soft-edged patch on the body at rest: the exercise figures light whole stretches
    /// of the body for a move, here each muscle stands apart from its neighbours. 1 in its middle, 0.37 at its edge.
    private static func place(_ area: String, _ m: BodyMesh) -> [Float] {
        m.rest.indices.map { i in
            let p = m.rest[i], n = m.restNormals[i], arm = m.arm[i], ax = abs(p.x), y = p.y, out = n.x * (p.x < 0 ? -1 : 1)
            let hand = (0..<4).reduce(Float(0)) { t, k in
                let b = Int(m.boneOf[i][k]) - 10, own = b % 24
                return t + (b >= 0 && (own == BodyMesh.Bone.wrist || own >= BodyMesh.Bone.finger) ? m.weight[i][k] : 0)
            }
            let trunk = 1 - arm, low = ax < 0.17 ? 1 - arm : 0
            /// Round a limb: `way` it faces (0 front, 90 out, 180 back, -90 in) and how far round it goes.
            func round(_ way: Float, _ wide: Float) -> Float {
                var d = abs(atan2(out, n.z) * 180 / .pi - way); if d > 180 { d = 360 - d }
                return d / wide
            }
            func patch(_ a: Float, _ b: Float) -> Float { exp(-(a * a + b * b)) }
            func up(_ c: Float, _ r: Float) -> Float { (y - c) / r }
            let front = smooth(-0.05, 0.35, n.z), back = smooth(-0.05, 0.35, -n.z)
            switch area {
            case "chest": return trunk * front * patch(pow(ax / 0.118, 2), pow(up(0.757 + ax * 0.12, 0.046), 2)) * (1 - 0.35 * exp(-pow(ax / 0.012, 2)))
            case "core": return trunk * front * patch(pow(ax / 0.055, 2), pow(up(0.622, 0.066), 2))
            case "thoracic": return trunk * back * patch(ax / (0.062 + 0.06 * smooth(0.64, 0.75, y)), up(0.725, 0.088))
            case "lower_back": return trunk * back * patch(ax / 0.07, up(0.592, 0.042))
            case "glutes": return trunk * back * patch(pow(ax / 0.125, 2), up(0.518, 0.046)) * (1 - 0.45 * exp(-pow(ax / 0.022, 2)))
            case "hips": return low * patch(round(85, 42), up(0.535, 0.042))
            case "quads_knees": return low * smooth(0.025, 0.05, ax) * patch(round(12, 62), up(0.392, 0.102))
            case "hamstrings": return low * patch(round(180, 58), up(0.382, 0.082))
            case "adductors": return low * patch(round(-78, 44), up(0.412, 0.05))
            case "calves": return low * patch(round(180, 66), up(0.212, 0.060))
            case "ankles": return low * patch(0, up(0.05, 0.036))
            case "neck": return trunk * patch(ax / 0.07, up(0.862, 0.03))
            case "shoulders", "side_delts", "rear_delts":
                let way: Float = area == "shoulders" ? 15 : area == "side_delts" ? 88 : 165
                return patch(max(0, round(way, 46)), 0) * exp(-pow((ax - 0.142) / 0.046, 2) - pow(up(0.785, 0.052), 2))
            case "biceps": return arm * patch(round(0, 62), (ax - 0.172) / 0.036)
            case "triceps": return arm * patch(round(180, 66), (ax - 0.170) / 0.040)
            case "forearms": return max(0, arm - hand) * patch(0, (ax - 0.222) / 0.028)
            default: return 0
            }
        }
    }

    /// The trunk without the mesh's small bumps and hollows: a mannequin, seen closer here than anywhere else. Each
    /// point's depth becomes the mean of what is near it, every point counting for the skin it stands for.
    private static func plain(_ p: [P3], _ m: BodyMesh) -> [P3] {
        var skin = [Float](repeating: 0, count: p.count), out = p
        for (i, e) in m.edges.enumerated() { let l = m.restEdge[i]; skin[Int(e[0])] += l; skin[Int(e[1])] += l }
        for i in skin.indices { skin[i] = pow(skin[i] / m.degree[i], 2) }
        for front in [true, false] {
            let near = p.indices.filter { i in
                let r = m.rest[i]
                return m.arm[i] < 0.5 && r.y > 0.50 && r.y < 0.84 && abs(r.x) < 0.14 && (front ? m.restNormals[i].z > 0 : m.restNormals[i].z < 0)
            }
            let one: Float = 1 / (2 * 0.02 * 0.02)
            for i in near {
                let r = m.rest[i], k = smooth(0.55, 0.59, r.y) * (1 - smooth(0.77, 0.81, r.y)) * (1 - smooth(0.10, 0.13, abs(r.x))) * max(smooth(0.3, 0.65, abs(m.restNormals[i].z)), smooth(0.66, 0.70, r.y))
                guard k > 0.001 else { continue }
                var z: Float = 0, all: Float = 0
                for j in near {
                    let q = m.rest[j], dx = q.x - r.x, dy = q.y - r.y, d = (dx * dx + dy * dy) * one
                    if d < 6 { let w = exp(-d) * skin[j]; z += p[j].z * w; all += w }
                }
                if all > 0 { out[i].z += (z / all - p[i].z) * k }
            }
        }
        return out
    }

    /// The body turned `degrees` to its left, `px` wide. `levels`: each muscle from 0 (dark) to 1 (full light);
    /// `mark`: one to show in a pale grey where it has no light, so it can still be found. `quick`: a quarter of the faces, for while it turns.
    public func view(_ degrees: Double, frame: Frame = .whole, px w: Int, levels: [String: Double], mark: String? = nil, black: Bool, quick: Bool = false) -> BodyView {
        let points = quick ? base : p.count
        let h = max(1, Int((Double(w) * frame.height / frame.width).rounded())), s = Float(w) / Float(frame.width), count = w * h
        let a = Float(degrees * .pi / 180), c = cos(a), d = sin(a)
        let left = Float(frame.width / 2), top = Float(frame.middle + frame.height / 2)
        var hot = [Float](repeating: 0, count: points), pale = hot
        for (i, name) in Self.areas.enumerated() {
            let z = zones[i]
            if let l = levels[name], l > 0 { let l = Float(min(1, l)); for v in 0..<points { hot[v] = max(hot[v], smooth(0.16, 0.62, z[v]) * l) } }
            if name == mark { for v in 0..<points { pale[v] = smooth(0.16, 0.62, z[v]) } }
        }
        var q = [P3](repeating: .zero, count: points), m = q
        for i in 0..<points {
            let v = p[i], u = n[i]
            q[i] = P3((v.x * c - v.z * d + left) * s, (top - v.y) * s, v.x * d + v.z * c)
            m[i] = P3(u.x * c - u.z * d, u.y, u.x * d + u.z * c)
        }
        var depth = [Float](repeating: -1e9, count: count), cover = [Float](repeating: 0, count: count), lit = cover, worn = cover, grey = cover
        var N = [P3](repeating: .zero, count: count), under = [UInt8](repeating: 0, count: count)
        func tri(_ i: Int, _ j: Int, _ k: Int) {
            let A = q[i], B = q[j], C = q[k], size = (B.x - A.x) * (C.y - A.y) - (B.y - A.y) * (C.x - A.x)
            if size > -1e-7 { return }   // nothing, or facing away
            let xa = max(0, Int((min(A.x, B.x, C.x) - 0.5).rounded(.up))), xb = min(w - 1, Int((max(A.x, B.x, C.x) - 0.5).rounded(.down)))
            let ya = max(0, Int((min(A.y, B.y, C.y) - 0.5).rounded(.up))), yb = min(h - 1, Int((max(A.y, B.y, C.y) - 0.5).rounded(.down)))
            if xa > xb || ya > yb { return }
            let one = 1 / size
            for y in ya...yb { for x in xa...xb {
                let fx = Float(x) + 0.5, fy = Float(y) + 0.5
                let u = ((B.x - fx) * (C.y - fy) - (B.y - fy) * (C.x - fx)) * one, v = ((C.x - fx) * (A.y - fy) - (C.y - fy) * (A.x - fx)) * one, t = 1 - u - v
                if u < -1e-4 || v < -1e-4 || t < -1e-4 { continue }
                let z = A.z * u + B.z * v + C.z * t, o = y * w + x
                if z <= depth[o] { continue }
                depth[o] = z; cover[o] = 1; N[o] = m[i] * u + m[j] * v + m[k] * t
                lit[o] = hot[i] * u + hot[j] * v + hot[k] * t; worn[o] = wear[i] * u + wear[j] * v + wear[k] * t
                grey[o] = pale[i] * u + pale[j] * v + pale[k] * t
                under[o] = most[u >= v && u >= t ? i : v >= t ? j : k]
            } }
        }
        for f in quick ? plainQuads : quads { let i = Int(f[0]), j = Int(f[1]), k = Int(f[2]), l = Int(f[3]); tri(i, j, k); tri(i, k, l) }

        let r = s / 1056
        Blur.run(&lit, w, h, 4 * r); Blur.run(&worn, w, h, 2 * r)
        if mark != nil { Blur.run(&grey, w, h, 4 * r) }
        // The exercise figures' light: soft from above and in front, a little round each edge.
        let L0 = unit(P3(-0.4, 0.8, 0.45)), L1 = unit(P3(-0.6, 0.65, 0.45)), L2 = unit(P3(0.75, 0.4, 0.35))
        let dark = black ? P3(34, 34, 35) : P3(12, 11, 12), light = black ? P3(238, 238, 234) : P3(226, 226, 223)
        func pw(_ v: Float, _ e: Int) -> Float { var o: Float = 1, b = max(0, v), e = e; while e > 0 { if e & 1 == 1 { o *= b }; b *= b; e >>= 1 }; return o }
        var R = [Float](repeating: 0, count: count), G = R, B = R
        for i in 0..<count where cover[i] > 0 {
            let g = unit(N[i]), fres = min(1, max(0, 1 - g.z)), diff = max(0, dot(g, L0))
            var k = 0.035 + 0.20 * diff * diff.squareRoot() + 0.62 * (pw(dot(g, L1), 14) * 0.6 + pw(dot(g, L2), 20) * 0.4) + 0.16 * fres * fres * fres.squareRoot()
            k = k * (1 - 0.35 * worn[i]) + (black ? 0.10 : 0.085) * worn[i]   // the shorts, a shade lighter and flat
            k += grey[i] * (0.20 + 0.16 * diff)
            let hs = min(1, lit[i]) * 0.95, t = min(1, max(0, k))
            let o = (dark * (1 - t) + light * t) * (1 - hs) + BodyMesh.lit * min(1, 0.66 + 0.45 * diff + 0.25 * fres * fres) * hs
            R[i] = o.x; G[i] = o.y; B[i] = o.z
        }
        let edge = max(0.6, min(1.0, r))
        Blur.run(&R, w, h, edge); Blur.run(&G, w, h, edge); Blur.run(&B, w, h, edge); Blur.run(&cover, w, h, edge)
        var out = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count where cover[i] > 0.002 {
            let al = cover[i] * 255 + 0.5
            out[i * 4] = UInt8(min(255, min(al, max(0, R[i])))); out[i * 4 + 1] = UInt8(min(255, min(al, max(0, G[i])))); out[i * 4 + 2] = UInt8(min(255, min(al, max(0, B[i])))); out[i * 4 + 3] = UInt8(min(255, al))
        }
        return BodyView(width: w, height: h, rgba: out, under: under)
    }
}
