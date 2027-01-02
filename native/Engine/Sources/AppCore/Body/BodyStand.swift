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
    public static let start: Double = -48

    private let p: [P3], n: [P3], wear: [Float], quads: [SIMD4<Int32>], plainQuads: [SIMD4<Int32>]
    /// How much each point is each muscle (a run of points per muscle), and the one it is most.
    private let zones: [[Float]], most: [UInt8]
    /// The plain mesh's points come first among the finer one's.
    private let base: Int

    /// `form`: Train's figure's own shape from the waist up (collarbones, chest, back, its closed eyes), as moves of
    /// this body's points (tools/body/studio/muscles-wrap.py). Without it the trunk is the plain mannequin's.
    public init(_ mesh: BodyMesh, form: Data? = nil) {
        let m = mesh.refined(Self.plain(mesh.bent(Self.pose), mesh), [Float](repeating: 0, count: mesh.rest.count))
        let s = BodyPose.perHeight, foot = m.p.map(\.y).min() ?? 0, top = m.p.map(\.y).max() ?? 1
        let all = m.p.reduce(P3.zero, +) / Float(max(1, m.p.count))
        // One body height tall whoever it is, its middle on the line it turns about.
        let k = min(1 / s, 1 / max(1, top - foot))
        var at = m.p.map { P3(($0.x - all.x) * k, ($0.y - foot) * k, ($0.z - all.z) * k) }, face = m.n.map(unit)
        if let form, Self.shape(&at, form) {
            face = [P3](repeating: .zero, count: at.count)
            for c in m.quads {
                let v = cross(at[Int(c[2])] - at[Int(c[0])], at[Int(c[3])] - at[Int(c[1])])
                for i in 0..<4 { face[Int(c[i])] += v }
            }
            face = face.map(unit)
        }
        p = at; n = face; wear = m.wear; quads = m.quads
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

    private static func shape(_ p: inout [P3], _ d: Data) -> Bool {
        let b = [UInt8](d)
        guard b.count >= 12, b[0] == 0x55, b[1] == 0x54, b[2] == 0x53, b[3] == 0x31 else { return false }
        func u16(_ o: Int) -> UInt16 { UInt16(b[o]) | UInt16(b[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { Int(u16(o)) | Int(u16(o + 2)) << 16 }
        let all = u32(4), n = u32(8)
        guard all == p.count, n <= all, b.count == 12 + n * 8 else { return false }
        func move(_ o: Int) -> Float { Float(Int16(bitPattern: u16(o))) / 32767 * 0.05 }
        for i in 0..<n {
            let v = Int(u16(12 + i * 2)), o = 12 + n * 2 + i * 6
            guard v < all else { return false }
            p[v] += P3(move(o), move(o + 2), move(o + 4))
        }
        return true
    }

    /// How much of each lamp reaches each point: what stands between is the body itself. Large lamps, so soft edges.
    private func reach(_ q: [P3]) -> [P3] {
        var out = [P3](repeating: P3(1, 1, 1), count: q.count)
        let side = 150, k = Float(side) / 1.16
        for (l, lamp) in BodyLight.lamps.enumerated() {
            let across = unit(cross(P3(0, 1, 0), lamp)), up = cross(lamp, across)
            let f = q.map { v in P3(dot(v, across) * k + Float(side) / 2, dot(v, up) * k + Float(side) / 2, dot(v, lamp)) }
            var depth = [Float](repeating: -1e9, count: side * side)
            for c in plainQuads {
                for t in [(0, 1, 2), (0, 2, 3)] {
                    let A = f[Int(c[t.0])], B = f[Int(c[t.1])], C = f[Int(c[t.2])], size = (B.x - A.x) * (C.y - A.y) - (B.y - A.y) * (C.x - A.x)
                    if abs(size) < 1e-7 { continue }
                    let xa = max(0, Int(min(A.x, B.x, C.x))), xb = min(side - 1, Int(max(A.x, B.x, C.x))), ya = max(0, Int(min(A.y, B.y, C.y))), yb = min(side - 1, Int(max(A.y, B.y, C.y)))
                    if xa > xb || ya > yb { continue }
                    for y in ya...yb { for x in xa...xb {
                        let fx = Float(x) + 0.5, fy = Float(y) + 0.5
                        let u = ((B.x - fx) * (C.y - fy) - (B.y - fy) * (C.x - fx)) / size, v = ((C.x - fx) * (A.y - fy) - (C.y - fy) * (A.x - fx)) / size, w = 1 - u - v
                        if u < -0.02 || v < -0.02 || w < -0.02 { continue }
                        let z = A.z * u + B.z * v + C.z * w, o = y * side + x
                        if z > depth[o] { depth[o] = z }
                    } }
                }
            }
            for i in q.indices {
                let g = f[i], x0 = Int(g.x), y0 = Int(g.y)
                var open: Float = 0, all: Float = 0
                for dy in -2...2 { for dx in -2...2 {
                    let x = x0 + dx, y = y0 + dy, w: Float = 1 / Float(1 + dx * dx + dy * dy)
                    all += w
                    if x < 0 || y < 0 || x >= side || y >= side { open += w; continue }
                    open += w * (1 - smooth(0.022, 0.055, depth[y * side + x] - g.z))
                } }
                out[i][l] = open / all
            }
        }
        return out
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
            case "core": return trunk * front * patch(ax / 0.07, up(0.622, 0.085))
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
            if let l = levels[name], l > 0 { let l = Float(min(1, l)); for v in 0..<points { hot[v] = max(hot[v], smooth(0.10, 0.70, z[v]) * l) } }
            if name == mark { for v in 0..<points { pale[v] = smooth(0.16, 0.62, z[v]) } }
        }
        var q = [P3](repeating: .zero, count: points), m = q
        for i in 0..<points {
            let v = p[i], u = n[i]
            q[i] = P3((v.x * c - v.z * d + left) * s, (top - v.y) * s, v.x * d + v.z * c)
            m[i] = P3(u.x * c - u.z * d, u.y, u.x * d + u.z * c)
        }
        let open = reach((0..<points).map { let v = p[$0]; return P3(v.x * c - v.z * d, v.y - 0.5, v.x * d + v.z * c) })
        var clear = [P3](repeating: .zero, count: count)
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
                depth[o] = z; cover[o] = 1; N[o] = m[i] * u + m[j] * v + m[k] * t; clear[o] = open[i] * u + open[j] * v + open[k] * t
                lit[o] = hot[i] * u + hot[j] * v + hot[k] * t; worn[o] = wear[i] * u + wear[j] * v + wear[k] * t
                grey[o] = pale[i] * u + pale[j] * v + pale[k] * t
                under[o] = most[u >= v && u >= t ? i : v >= t ? j : k]
            } }
        }
        for f in quick ? plainQuads : quads { let i = Int(f[0]), j = Int(f[1]), k = Int(f[2]), l = Int(f[3]); tri(i, j, k); tri(i, k, l) }

        let r = s / 1056
        Blur.run(&lit, w, h, 5 * r); Blur.run(&worn, w, h, 2 * r)
        if mark != nil { Blur.run(&grey, w, h, 4 * r) }
        // Train's figure's own lamps on its own skin, in the tab's colour.
        let M = unit(P3(0.3, 0.55, 0.78)), dark = P3(13, 11, 13)
        let tint = black ? P3(1.0, 0.54, 0.96) : P3(1.0, 0.88, 0.98)
        func seen(_ v: Float) -> Float { let u = min(1, max(0, v)); return u < 0.0031308 ? 12.92 * u : 1.055 * pow(u, 1 / 2.4) - 0.055 }
        var R = [Float](repeating: 0, count: count), G = R, B = R
        for i in 0..<count where cover[i] > 0 {
            let g = unit(N[i]), w1 = worn[i], lamps = BodyLight.on(g) * clear[i]
            let power: Float = (lamps.x + lamps.y + lamps.z) * (1 - 0.6 * w1)
            let light = P3(seen(power * tint.x), seen(power * tint.y), seen(power * tint.z))
            let k: Float = max(light.x, light.y, light.z)
            let face: Float = max(0, g.z) * (0.6 + 0.4 * g.y)
            let pick: Float = grey[i] * (0.20 + 0.25 * face)
            let hs: Float = min(1, 1.3 * lit[i]) * 0.95, t: Float = min(1, k)
            // Lit where the muscle is fullest, falling away round its sides; one with all its sets is bright from any side.
            let full: Float = max(0, dot(g, M)), form: Float = 0.30 + 0.36 * hs + 0.24 * full * full
            let cloth: Float = w1 * (5 + 11 * max(0, dot(g, M)))   // the shorts and the top, a little paler than the skin
            let skin: P3 = (dark + P3(cloth, cloth, cloth)) * (1 - t) + light * 255 * (1 - pick) + P3(210, 205, 212) * pick, glow: P3 = BodyMesh.lit * (form * (1 - 0.7 * t)) + light * (255 * 0.55)
            let o: P3 = skin * (1 - hs) + glow * hs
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
