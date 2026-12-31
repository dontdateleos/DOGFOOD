import Foundation

/* LIGHTING THE BODY: near black, a soft light from above and in front, the far side going to mist, the muscle
   at work lit acid. The same look as the front page's figure (tools/body/light.py), drawn as the app runs. */

/// A drawing in premultiplied RGBA, 8 bits each, row by row from the top.
public struct BodyImage {
    public let side: Int
    public let rgba: [UInt8]
}

extension BodyMesh {
    struct Soup { var p: [P3], n: [P3], glow: [Float], wear: [Float], quads: [SIMD4<Int32>] }

    /// The four-times finer body: positions, normals, light and clothes.
    func refined(_ p: [P3], _ glow: [Float]) -> Soup {
        let n = p.count, en = fine.edges.count, fn = quads.count, total = n + en + fn
        var P = [P3](repeating: .zero, count: total), G = [Float](repeating: 0, count: total), W = G
        var q = [P3](repeating: .zero, count: n), r = q, faces = [Float](repeating: 0, count: n)
        for (i, c) in quads.enumerated() {
            let a = Int(c[0]), b = Int(c[1]), d = Int(c[2]), e = Int(c[3])
            let m = (p[a] + p[b] + p[d] + p[e]) / 4
            P[n + en + i] = m; G[n + en + i] = (glow[a] + glow[b] + glow[d] + glow[e]) / 4; W[n + en + i] = (wear[a] + wear[b] + wear[d] + wear[e]) / 4
            for v in [a, b, d, e] { q[v] += m; faces[v] += 1 }
        }
        for (i, e) in fine.edges.enumerated() {
            let a = Int(e[0]), b = Int(e[1]), f = fine.edgeFaces[i], mid = (p[a] + p[b]) / 2
            P[n + i] = f[1] >= 0 ? (p[a] + p[b] + P[n + en + Int(f[0])] + P[n + en + Int(f[1])]) / 4 : mid
            G[n + i] = (glow[a] + glow[b]) / 2; W[n + i] = (wear[a] + wear[b]) / 2
            r[a] += mid; r[b] += mid
        }
        for i in 0..<n {
            let v = max(3, fine.valence[i])
            P[i] = faces[i] > 0 && fine.valence[i] > 0 ? (q[i] / faces[i] + r[i] * (2 / fine.valence[i]) + p[i] * (v - 3)) / v : p[i]
            G[i] = glow[i]; W[i] = wear[i]
        }
        var N = [P3](repeating: .zero, count: total)
        for c in fine.quads {
            let v = cross(P[Int(c[2])] - P[Int(c[0])], P[Int(c[3])] - P[Int(c[1])])
            for k in 0..<4 { N[Int(c[k])] += v }
        }
        return Soup(p: P, n: N.map(unit), glow: G, wear: W, quads: fine.quads)
    }
}

/// Blur by three running means, which is a Gaussian to the eye.
struct Blur {
    static func run(_ a: inout [Float], _ w: Int, _ h: Int, _ sigma: Float) {
        guard sigma > 0.25 else { return }
        if sigma < 1.6 { kernel(&a, w, h, sigma); return }
        let ideal = (4 * sigma * sigma + 1).squareRoot(), r = max(1, Int((ideal - 1) / 2 + 0.5))
        var b = a
        for _ in 0..<3 { rows(&a, &b, w, h, r); columns(&b, &a, w, h, r) }
    }
    private static func rows(_ a: inout [Float], _ b: inout [Float], _ w: Int, _ h: Int, _ r: Int) {
        let k = 1 / Float(2 * r + 1)
        a.withUnsafeBufferPointer { s in b.withUnsafeMutableBufferPointer { d in
            for y in 0..<h {
                let o = y * w; var t: Float = 0
                for x in 0..<min(r, w) { t += s[o + x] }
                for x in 0..<w {
                    if x + r < w { t += s[o + x + r] }
                    if x - r - 1 >= 0 { t -= s[o + x - r - 1] }
                    d[o + x] = t * k
                }
            }
        } }
    }
    private static func columns(_ a: inout [Float], _ b: inout [Float], _ w: Int, _ h: Int, _ r: Int) {
        let k = 1 / Float(2 * r + 1)
        var t = [Float](repeating: 0, count: w)
        a.withUnsafeBufferPointer { s in b.withUnsafeMutableBufferPointer { d in t.withUnsafeMutableBufferPointer { t in
            for y in 0..<min(r, h) { for x in 0..<w { t[x] += s[y * w + x] } }
            for y in 0..<h {
                if y + r < h { let o = (y + r) * w; for x in 0..<w { t[x] += s[o + x] } }
                if y - r - 1 >= 0 { let o = (y - r - 1) * w; for x in 0..<w { t[x] -= s[o + x] } }
                let o = y * w; for x in 0..<w { d[o + x] = t[x] * k }
            }
        } } }
    }
    private static func kernel(_ a: inout [Float], _ w: Int, _ h: Int, _ sigma: Float) {
        let r = max(1, Int((sigma * 2.6).rounded(.up)))
        var k = (0...r).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let s = k[0] + 2 * k.dropFirst().reduce(0, +); k = k.map { $0 / s }
        var b = a
        a.withUnsafeMutableBufferPointer { a in b.withUnsafeMutableBufferPointer { b in
            for y in 0..<h { let o = y * w; for x in 0..<w {
                var v = a[o + x] * k[0]
                for i in 1...r { v += ((x >= i ? a[o + x - i] : 0) + (x + i < w ? a[o + x + i] : 0)) * k[i] }
                b[o + x] = v
            } }
            for y in 0..<h { let o = y * w; for x in 0..<w { a[o + x] = b[o + x] * k[0] }
                for i in 1...r {
                    let u = (y - i) * w, d = (y + i) * w
                    if y >= i { for x in 0..<w { a[o + x] += b[u + x] * k[i] } }
                    if y + i < h { for x in 0..<w { a[o + x] += b[d + x] * k[i] } }
                }
            }
        } }
    }
}

extension BodyMesh {
    /// What the muscles at work light up in.
    static let lit = P3(200, 255, 0)

    /// A rod, disc or ball, found point by point: what the drawing's line of sight meets first.
    static func solid(_ g: GearShape, _ lean: Float, _ x0: Float, _ y0: Float, _ s: Float, _ w: Int, _ h: Int, _ put: (Int, Float, P3) -> Void) {
        let ball = length(g.b - g.a) < 0.01, u = unit(g.b - g.a), len = length(g.b - g.a), sight = P3(lean, 0, 1)   // points along it land on one spot
        let ends = [g.a, g.b].map { P3($0.x - lean * $0.z, 256 - $0.y, 0) }, r = g.r * (1 + lean)
        let xa = max(0, Int((min(ends[0].x, ends[1].x) - r - x0) * s)), xb = min(w - 1, Int((max(ends[0].x, ends[1].x) + r - x0) * s) + 1)
        let ya = max(0, Int((min(ends[0].y, ends[1].y) - r - y0) * s)), yb = min(h - 1, Int((max(ends[0].y, ends[1].y) + r - y0) * s) + 1)
        guard xa <= xb, ya <= yb else { return }
        let v = ball ? sight : off(sight, u), A = dot(v, v)
        for y in ya...yb { for x in xa...xb {
            let p = P3((Float(x) + 0.5) / s + x0, 256 - ((Float(y) + 0.5) / s + y0), 0), m = p - g.a, q = ball ? m : off(m, u)
            var best: (Float, P3)? = nil
            let B = dot(q, v), C = dot(q, q) - g.r * g.r, D = B * B - A * C
            if A > 1e-6, D >= 0 {
                let t = (-B + D.squareRoot()) / A, hit = m + sight * t, along = dot(hit, u)
                if ball { best = (t, unit(hit)) } else if along >= 0, along <= len { best = (t, unit(off(hit, u))) }
            }
            if !ball {   // its flat ends
                let k = dot(sight, u)
                if abs(k) > 1e-4 { for e in [Float(0), len] {
                    let t = (e - dot(m, u)) / k, hit = m + sight * t - u * e
                    if dot(hit, hit) <= g.r * g.r, t > (best?.0 ?? -1e9) { best = (t, e == 0 ? -u : u) }
                } }
            }
            if let best { put(y * w + x, best.0, best.1) }
        } }
    }

    /// The body in a pose, lit: `box` of the figure's own drawing, `px` across. `areas`: what the move works and
    /// how strongly. `rough`: the plain mesh, for a small figure.
    func image(_ o: BodyPose, box: CGRect, px: Int, areas: [(String, Float)], black: Bool, rough: Bool, gear: [GearShape] = [], tint: P3 = BodyMesh.lit) -> BodyImage {
        let n = rest.count, w = px, h = px, s = Float(px) / Float(box.width)
        var glow = [Float](repeating: 0, count: n)
        for (a, k) in areas { let z = zone(a); for i in 0..<n { glow[i] = max(glow[i], z[i] * k) } }
        let p = bent(o)
        let m = rough ? Soup(p: p, n: Self.normals(p, quads), glow: glow, wear: wear, quads: quads.map { SIMD4<Int32>(truncatingIfNeeded: $0) }) : refined(p, glow)
        // The light sees the slight turn the drawing is seen with.
        let turn = Mat3.turn(P3(0, 1, 0), -atan(o.lean))
        let x0 = Float(box.minX), y0 = Float(box.minY), count = w * h
        var N = [P3](repeating: .zero, count: count), depth = [Float](repeating: -1e9, count: count), lit = [Float](repeating: 0, count: count), worn = lit, cover = lit
        var kind = [UInt8](repeating: 0, count: count)   // 1: something held, 2: a plate on the far side
        let sx = m.p.map { P3(($0.x - o.lean * $0.z - x0) * s, (256 - $0.y - y0) * s, $0.z) }
        func tri(_ a: Int, _ b: Int, _ c: Int) {
            let A = sx[a], B = sx[b], C = sx[c]
            let area = (B.x - A.x) * (C.y - A.y) - (B.y - A.y) * (C.x - A.x)
            if abs(area) < 1e-7 { return }
            let xa = max(0, Int((min(A.x, B.x, C.x) - 0.5).rounded(.up))), xb = min(w - 1, Int((max(A.x, B.x, C.x) - 0.5).rounded(.down)))
            let ya = max(0, Int((min(A.y, B.y, C.y) - 0.5).rounded(.up))), yb = min(h - 1, Int((max(A.y, B.y, C.y) - 0.5).rounded(.down)))
            if xa > xb || ya > yb { return }
            let k = 1 / area
            for y in ya...yb {
                let fy = Float(y) + 0.5
                for x in xa...xb {
                    let fx = Float(x) + 0.5
                    let u = ((B.x - fx) * (C.y - fy) - (B.y - fy) * (C.x - fx)) * k, v = ((C.x - fx) * (A.y - fy) - (C.y - fy) * (A.x - fx)) * k, t = 1 - u - v
                    if u < -1e-4 || v < -1e-4 || t < -1e-4 { continue }
                    let z = A.z * u + B.z * v + C.z * t, i = y * w + x
                    if z <= depth[i] { continue }
                    depth[i] = z; N[i] = m.n[a] * u + m.n[b] * v + m.n[c] * t; cover[i] = 1
                    lit[i] = m.glow[a] * u + m.glow[b] * v + m.glow[c] * t; worn[i] = m.wear[a] * u + m.wear[b] * v + m.wear[c] * t
                }
            }
        }
        for q in m.quads { let a = Int(q[0]), b = Int(q[1]), c = Int(q[2]), d = Int(q[3]); tri(a, b, c); tri(a, c, d) }

        for g in gear { Self.solid(g, o.lean, x0, y0, s, w, h) { i, z, nn in
            if z > depth[i] { depth[i] = z; N[i] = nn; cover[i] = 1; lit[i] = 0; worn[i] = 0; kind[i] = g.pale ? 2 : 1 }
        } }

        // The look was set at 1056 points to a body's height.
        let r = s * BodyPose.perHeight / 1056
        Blur.run(&lit, w, h, 5 * r); Blur.run(&worn, w, h, 2 * r)
        let L0 = unit(P3(-0.4, 0.8, 0.45)), L1 = unit(P3(-0.6, 0.65, 0.45)), L2 = unit(P3(0.75, 0.4, 0.35))
        let dark = black ? P3(34, 34, 35) : P3(12, 11, 12), pale = black ? P3(238, 238, 234) : P3(226, 226, 223)
        var R = [Float](repeating: 0, count: count), Gn = R, Bl = R, soft = R, hot = R
        let zh = (o.H.z + o.C.z) / 2
        for i in 0..<count where cover[i] > 0 {
            if kind[i] > 0 {
                let q = turn * N[i], d = max(0, dot(P3(q.x, q.y, abs(q.z)), L0))
                let t: Float = kind[i] == 2 ? (black ? 62 : 205) : (black ? 150 : 34) + 46 * d * d
                R[i] = t; Gn[i] = t; Bl[i] = t; soft[i] = kind[i] == 2 ? 0.3 : 0
                continue
            }
            let q = turn * unit(N[i]), g = unit(P3(q.x, q.y, abs(q.z))), wr = worn[i]
            let fres = min(1, max(0, 1 - g.z)), diff = max(0, dot(g, L0))
            func pw(_ v: Float, _ e: Int) -> Float { var o: Float = 1, b = max(0, v), e = e; while e > 0 { if e & 1 == 1 { o *= b }; b *= b; e >>= 1 }; return o }
            var k = 0.035 + 0.20 * diff * diff.squareRoot() + 0.62 * (pw(dot(g, L1), 14) * 0.6 + pw(dot(g, L2), 20) * 0.4) + 0.16 * fres * fres * fres.squareRoot()
            k = k * (1 - 0.35 * wr) + 0.035 * wr
            let far = (1 - smooth(-32, 10, depth[i] - zh)) * o.fade
            let mist = min(1, 0.42 + 0.42 * diff * diff.squareRoot() + 0.5 * fres * fres.squareRoot())
            let tone = min(1, max(0, k * (1 - far) + mist * far)), hs = smooth(0.12, 0.85, min(1, lit[i] * 1.15)) * 0.93
            let c = (dark * (1 - tone) + pale * tone) * (1 - hs) + tint * min(1, 0.50 + 0.5 * diff + 0.35 * fres * fres) * hs
            R[i] = c.x; Gn[i] = c.y; Bl[i] = c.z; soft[i] = far; hot[i] = hs
        }
        // The far side is a little out of focus as well as pale.
        var A = cover
        var far = [[Float]](), any = false
        if !rough, o.fade > 0.25 { far = [R, Gn, Bl, A]; for c in 0..<4 { Blur.run(&far[c], w, h, 4 * r) }; any = true }
        Blur.run(&soft, w, h, 3 * r)
        let edge = max(0.6, min(1.0, r))
        Blur.run(&R, w, h, edge); Blur.run(&Gn, w, h, edge); Blur.run(&Bl, w, h, edge); Blur.run(&A, w, h, edge)
        if !areas.isEmpty { Blur.run(&hot, w, h, 26 * r) }
        var out = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count {
            var a = A[i], c = P3(R[i], Gn[i], Bl[i])
            if any { let t = min(1, soft[i] * 1.1); a += (far[3][i] - a) * t; c += (P3(far[0][i], far[1][i], far[2][i]) - c) * t }
            let halo = min(0.5, hot[i] * 0.55) * (1 - a)
            c += tint * halo; a += halo
            if a <= 0.002 { continue }
            out[i * 4] = UInt8(min(255, max(0, c.x))); out[i * 4 + 1] = UInt8(min(255, max(0, c.y))); out[i * 4 + 2] = UInt8(min(255, max(0, c.z))); out[i * 4 + 3] = UInt8(min(255, a * 255 + 0.5))
        }
        return BodyImage(side: px, rgba: out)
    }
}
