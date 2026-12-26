import Foundation

/* The figures' rigs, as the web places the joints (index.html, PACEMADE FIGURES: J, JF, JFR, J3).
   Four rigs: the first (ankle fixed, each segment at an absolute angle), F (free: hips, foot and
   hand at points, the knee and elbow found by IK), FR (front-on) and R3 (in three dimensions,
   turned to a view and flattened). Every number and its order of operations is the web's, so the
   drawing comes out the same to a tenth of a unit. */
extension Figures {
    public typealias V = [Double]

    /// The joints of one pose: points by name (2-D, or 3-D with depth for R3), and what R3 adds.
    public struct Joints {
        public var p: [String: V] = [:]
        public var fl = false, fr = false, r3 = false
        public var far: [String: Bool] = [:]
        /// R3: the muscle shapes on a far limb, drawn in the layer behind the body.
        public var zf: [SVGNode] = []
        public var pts: [V] = []
        public var rp = 0.0, dr = 0.0
        @inline(__always) public subscript(_ k: String) -> V? {
            get { p[k] }
            set { p[k] = newValue }
        }
    }

    // Segment lengths.
    static let Lshin = 58.0, Lthigh = 62.0, Ltorso = 68.0, Lup = 31.0, Lfore = 29.0
    static let rad = Double.pi / 180

    @inline(__always) static func dir(_ d: Double) -> V { let r = d * Double.pi / 180; return [sin(r), -cos(r)] }
    @inline(__always) static func dirD(_ q: Double) -> V { let r = q * Double.pi / 180; return [sin(r), cos(r)] }

    /// Math.hypot as V8 computes it (largest first, a compensated sum of squares).
    static func hypot(_ xs: Double...) -> Double {
        var mx = 0.0
        for x in xs { let a = abs(x); if a.isNaN { return .nan }; if a > mx { mx = a } }
        if mx == 0 { return 0 }
        if mx.isInfinite { return .infinity }
        var sum = 0.0, comp = 0.0
        for x in xs { let n = abs(x) / mx, s = n * n - comp, p = sum + s; comp = (p - sum) - s; sum = p }
        return sqrt(sum) * mx
    }

    /// elbow(): the elbow between shoulder S and hand T, bent up, back or (default) down.
    static func elbow(_ S: V, _ T: V, _ ep: String?, _ kk: Double? = nil) -> V {
        let k = (kk ?? 0) != 0 ? kk! : 1
        let U = Lup * k, Fo = Lfore * k, dx = T[0] - S[0], dy = T[1] - S[1]
        let hm = hypot(dx, dy), m = hm != 0 ? hm : 1, d = min(m, U + Fo - 0.5)
        let a = (U * U - Fo * Fo + d * d) / (2 * d), h = sqrt(max(0, U * U - a * a)), ux = dx / m, uy = dy / m
        let px = S[0] + ux * a, py = S[1] + uy * a, c1 = [px - uy * h, py + ux * h], c2 = [px + uy * h, py - ux * h]
        if ep == "up" { return c1[1] < c2[1] ? c1 : c2 }
        if ep == "back" { return c1[0] < c2[0] ? c1 : c2 }
        return c1[1] > c2[1] ? c1 : c2
    }

    /// ik(): the knee between a and b, the one nearer (hx, hy), or the more forward one.
    static func ik(_ a: V, _ b: V, _ l1: Double, _ l2: Double, _ hx: Double?, _ hy: Double?) -> V {
        let dx = b[0] - a[0], dy = b[1] - a[1], hm = hypot(dx, dy), m = hm != 0 ? hm : 1, d = min(m, l1 + l2 - 0.05)
        let x = (l1 * l1 - l2 * l2 + d * d) / (2 * d), h = sqrt(max(0, l1 * l1 - x * x)), ux = dx / m, uy = dy / m
        let px = a[0] + ux * x, py = a[1] + uy * x
        let k1 = [px - uy * h, py + ux * h], k2 = [px + uy * h, py - ux * h]
        guard let hx else { return k1[0] > k2[0] ? k1 : k2 }
        let hyv = hy ?? .nan
        return hypot(k1[0] - hx, k1[1] - hyv) < hypot(k2[0] - hx, k2[1] - hyv) ? k1 : k2
    }

    /// J(): the joints of a pose, on whichever rig it is written for.
    static func joints(_ p: Pose, _ ep: String?) -> Joints {
        if p["r3"].map({ $0 != 0 }) == true { return j3(p) }
        if p["fr"].map({ $0 != 0 }) == true { return jfr(p) }
        if p["fl"].map({ $0 != 0 }) == true { return jf(p, ep) }
        let or0 = { (k: String) in p[k] ?? 0 }
        let A = [120 + or0("ax"), 256 + or0("ay")]
        var d = dir(p["s"] ?? .nan)
        let K = [A[0] + Lshin * d[0], A[1] + Lshin * d[1]]
        d = dir(p["t"] ?? .nan)
        let H = [K[0] + Lthigh * d[0], K[1] + Lthigh * d[1]]
        let u = p["u"] ?? .nan
        d = dir(u)
        let S = [H[0] + Ltorso * d[0], H[1] + Ltorso * d[1]]
        let ha = max(-12, min(30, u * 0.42 + 10)), n = dir(ha)
        let hd = [S[0] + 27 * n[0] - or0("hb"), S[1] + 27 * n[1]]
        let T: V = p["tx"] != nil ? [p["tx"]!, p["ty"] ?? .nan] : [S[0] + (p["hx"] ?? .nan), S[1] + (p["hy"] ?? .nan)]
        var j = Joints()
        j["A"] = A; j["K"] = K; j["H"] = H; j["S"] = S; j["hd"] = hd; j["T"] = T; j["E"] = elbow(S, T, ep)
        let piv = (p["pivot"] ?? 0) != 0
        j["toe"] = piv ? [A[0] + 22, 260] : p["tp"] != nil ? [A[0] + 22 - 10 * p["tp"]!, A[1] + 4 + 14 * p["tp"]!] : [A[0] + 22, A[1] + 4]
        if let rax = p["rax"] {
            let A3 = [rax, p["ray"] ?? .nan], K3 = ik(H, A3, Lthigh, Lshin, (H[0] + A3[0]) / 2 + 14, (H[1] + A3[1]) / 2 + 40)
            j["K2"] = K3; j["A2"] = A3
            j["toe2"] = (p["rtb"] ?? 0) != 0 ? [A3[0] - 22, A3[1] + 3] : [A3[0] + 20, min(262, A3[1] + 4)]
            return j
        }
        if let r1 = p["r1"] {
            let K2 = [H[0] + Lthigh * dirD(r1)[0], H[1] + Lthigh * dirD(r1)[1]]
            let r2 = p["r2"] ?? .nan
            let A2 = [K2[0] + Lshin * dirD(r2)[0], K2[1] + Lshin * dirD(r2)[1]]
            j["K2"] = K2; j["A2"] = A2; j["toe2"] = [A2[0] + 20, min(262, A2[1] + 4)]
        }
        return j
    }

    /// JF(): the free side-on rig.
    static func jf(_ p0: Pose, _ ep: String?) -> Joints {
        var p = p0
        if let ta = p["ta"] {
            let tr = ta * Double.pi / 180, kx = p["kx"] ?? .nan, ky = p["ky"] ?? .nan
            p.n["X"] = kx + Lthigh * cos(tr); p.n["Y"] = ky + Lthigh * sin(tr)
        }
        if let sx = p["sx"] {
            let d0 = dir(p["u"] ?? .nan), d1 = dir(p["u2"] ?? p["u"] ?? .nan), sy = p["sy"] ?? .nan
            p.n["X"] = sx - 34 * d0[0] - 34 * d1[0]; p.n["Y"] = sy - 34 * d0[1] - 34 * d1[1]
        }
        let H = [p["X"] ?? .nan, p["Y"] ?? .nan], d = dir(p["u"] ?? .nan)
        var M: V? = nil, S: V
        if let u2 = p["u2"] {
            let d2 = dir(u2)
            let m = [H[0] + Ltorso / 2 * d[0], H[1] + Ltorso / 2 * d[1]]
            S = [m[0] + Ltorso / 2 * d2[0], m[1] + Ltorso / 2 * d2[1]]; M = m
        } else { S = [H[0] + Ltorso * d[0], H[1] + Ltorso * d[1]] }
        let ha = p["ha"] ?? max(-12, min(30, (p["u2"] ?? p["u"] ?? .nan) * 0.42 + 10)), n = dir(ha)
        let hd = [S[0] + 27 * n[0], S[1] + 27 * n[1]]
        var A: V, K: V
        if let sa = p["sa"] {
            let sr = sa * Double.pi / 180, kx = p["kx"] ?? .nan, ky = p["ky"] ?? .nan
            A = [kx + Lshin * cos(sr), ky + Lshin * sin(sr)]; K = [kx, ky]
        } else {
            A = [p["fx"] ?? .nan, p["fy"] ?? .nan]
            K = ik(H, A, Lthigh, Lshin, p["kx"], p["ky"])
        }
        let T: V
        if let ag = p["ag"] { let ar = p["ar"] ?? .nan; T = [S[0] + ar * dir(ag)[0], S[1] + ar * dir(ag)[1]] }
        else { T = [p["tx"] ?? .nan, p["ty"] ?? .nan] }
        if let lg = p["lg"] { let dl = dir(lg); A = [H[0] + 119.6 * dl[0], H[1] + 119.6 * dl[1]]; K = [H[0] + 62 * dl[0], H[1] + 62 * dl[1]] }
        func ft(_ A: V, _ pt: Double?) -> V { (pt ?? .nan) > 0.5 ? [A[0] + 7, A[1] + 10] : [A[0] + 22, min(262, A[1] + 4)] }
        var j = Joints(); j.fl = true
        j["A"] = A; j["K"] = K; j["H"] = H; j["S"] = S; j["hd"] = hd; j["T"] = T; j["E"] = elbow(S, T, ep, p["al"])
        if let lg = p["lg"], (p["toe"] ?? .nan) > 0.5 { j["toe"] = [A[0] + 22 * dir(lg)[0], A[1] + 22 * dir(lg)[1]] }
        else if let tvx = p["tvx"] { j["toe"] = [A[0] + tvx, A[1] + (p["tvy"] ?? .nan)] }
        else { j["toe"] = ft(A, p["toe"]) }
        if let M { j["M"] = M }
        if let wa = p["wa"] { let wd = dir(wa); j["W"] = [T[0] + 11 * wd[0], T[1] + 11 * wd[1]] }
        if let rx = p["rx"] {
            let A2 = [rx, p["ry"] ?? .nan], K2 = ik(H, A2, Lthigh, Lshin, p["k2x"], p["k2y"])
            j["K2"] = K2; j["A2"] = A2; j["toe2"] = ft(A2, p["t2"] ?? p["toe"])
        }
        if let Rx = p["Rx"] { j["R"] = [Rx, p["Ry"] ?? .nan] }
        return j
    }

    /// JFR(): the front-on rig.
    static func jfr(_ p: Pose) -> Joints {
        func or(_ k: String, _ d: Double) -> Double { let v = p[k] ?? 0; return v != 0 && !v.isNaN ? v : d }
        let cx = 120.0, hx = or("hx", 0), hy = or("hy", 136), lt = or("lt", 0) * Double.pi / 180, fl = or("fl", 0)
        let tl = 68 * (1 - 0.45 * fl), d = [sin(lt), -cos(lt)], pp = [cos(lt), sin(lt)]
        let Hc = [cx + hx, hy], Sc = [Hc[0] + tl * d[0], Hc[1] + tl * d[1]], sh = or("sh", 0)
        let hd = [Sc[0] + d[0] * (fl != 0 ? 17 : 27), Sc[1] + d[1] * (fl != 0 ? 17 : 27) - sh * 0.5]
        let sw = 22 * or("sw", 1)
        let SL = [Sc[0] - pp[0] * sw, Sc[1] - pp[1] * sw - sh], SR = [Sc[0] + pp[0] * sw, Sc[1] + pp[1] * sw - sh]
        let HL = [Hc[0] - 10, hy], HR = [Hc[0] + 10, hy]
        var AL = [cx - or("lsL", 14), 256.0], AR = [cx + or("lsR", 14), 256.0]
        var KL = ik(HL, AL, Lthigh, Lshin, (HL[0] + AL[0]) / 2 - 9, (HL[1] + AL[1]) / 2)
        var KR = ik(HR, AR, Lthigh, Lshin, (HR[0] + AR[0]) / 2 + 9, (HR[1] + AR[1]) / 2)
        if let laR = p["laR"] { let lr = laR * Double.pi / 180; KR = [HR[0] + Lthigh * sin(lr), HR[1] + Lthigh * cos(lr)]; AR = [KR[0] + Lshin * sin(lr), KR[1] + Lshin * cos(lr)] }
        if let laL = p["laL"] { let ll = laL * Double.pi / 180; KL = [HL[0] - Lthigh * sin(ll), HL[1] + Lthigh * cos(ll)]; AL = [KL[0] - Lshin * sin(ll), KL[1] + Lshin * cos(ll)] }
        if or("seat", 0) != 0 { KL = [HL[0] - 4, hy + 4]; KR = [HR[0] + 4, hy + 4]; AL = [KL[0], 256]; AR = [KR[0], 256] }
        let kb = or("kb", 0)
        if kb != 0 { KL = [cx - or("lsL", 14), 256]; KR = [cx + or("lsR", 14), 256]; AL = [KL[0], 256 + kb]; AR = [KR[0], 256 + kb] }
        let aa = or("aa", 0), eb = or("eb", 0)
        let th = aa * Double.pi / 180, th2 = th + (p["ebR"] ?? eb) * Double.pi / 180
        let thL = (p["aaL"] ?? aa) * Double.pi / 180, thL2 = thL + eb * Double.pi / 180, af = or("af", 1)
        var EL = [SL[0] - Lup * af * sin(thL), SL[1] + Lup * af * cos(thL)], ER = [SR[0] + Lup * af * sin(th), SR[1] + Lup * af * cos(th)]
        var TL = [EL[0] - Lfore * af * sin(thL2), EL[1] + Lfore * af * cos(thL2)]
        let fR = af * (p["fR"] ?? 1)
        var TR = [ER[0] + Lfore * fR * sin(th2), ER[1] + Lfore * fR * cos(th2)]
        var Tm = TR
        if let tx = p["tx"] {
            let ty = p["ty"] ?? .nan, eu: String? = or("eu", 0) != 0 ? "up" : nil
            TL = [tx - 4, ty]; TR = [tx + 4, ty]; EL = elbow(SL, TL, eu); ER = elbow(SR, TR, eu); Tm = [tx, ty]
        }
        var j = Joints(); j.fr = true
        let pairs: [(String, V)] = [("Hc", Hc), ("Sc", Sc), ("hd", hd), ("SL", SL), ("SR", SR), ("HL", HL), ("HR", HR), ("AL", AL), ("AR", AR),
                                    ("KL", KL), ("KR", KR), ("EL", EL), ("ER", ER), ("TL", TL), ("TR", TR), ("A", AR), ("K", KR), ("H", Hc),
                                    ("S", Sc), ("T", Tm), ("E", ER), ("toe", [AR[0], AR[1]])]
        for (k, v) in pairs { j[k] = v }
        let rot = or("rot", 0)
        if rot != 0 {
            let r = rot * Double.pi / 180, cs = cos(r), sn = sin(r), px0 = 120.0, py0 = 256.0
            for (k, q) in j.p { let dx = q[0] - px0, dy = q[1] - py0; j[k] = [px0 + dx * cs - dy * sn, py0 + dx * sn + dy * cs] }
        }
        let dy = or("dy", 0)
        if dy != 0 { for (k, q) in j.p { j[k] = [q[0], q[1] + dy] } }
        return j
    }

    // MARK: R3, the body in three dimensions

    typealias M3 = [[Double]]
    @inline(__always) static func va(_ a: V, _ b: V) -> V { [a[0] + b[0], a[1] + b[1], a[2] + b[2]] }
    @inline(__always) static func vsb(_ a: V, _ b: V) -> V { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
    @inline(__always) static func vk(_ a: V, _ k: Double) -> V { [a[0] * k, a[1] * k, a[2] * k] }
    @inline(__always) static func vdt(_ a: V, _ b: V) -> Double { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
    static func vn(_ a: V) -> V { let h = hypot(a[0], a[1], a[2]), m = h != 0 ? h : 1; return [a[0] / m, a[1] / m, a[2] / m] }
    static func mY3(_ a: Double) -> M3 { let c = cos(a * rad), s = sin(a * rad); return [[c, 0, -s], [0, 1, 0], [s, 0, c]] }
    static func mP3(_ a: Double) -> M3 { let c = cos(a * rad), s = sin(a * rad); return [[c, s, 0], [-s, c, 0], [0, 0, 1]] }
    static func mR3(_ a: Double) -> M3 { let c = cos(a * rad), s = sin(a * rad); return [[1, 0, 0], [0, c, -s], [0, s, c]] }
    static func mm3(_ A: M3, _ B: M3) -> M3 {
        var C: M3 = [[0, 0, 0], [0, 0, 0], [0, 0, 0]]
        for i in 0..<3 { for j in 0..<3 { C[i][j] = A[i][0] * B[0][j] + A[i][1] * B[1][j] + A[i][2] * B[2][j] } }
        return C
    }
    static func mv3(_ A: M3, _ v: V) -> V {
        [A[0][0] * v[0] + A[0][1] * v[1] + A[0][2] * v[2], A[1][0] * v[0] + A[1][1] * v[1] + A[1][2] * v[2], A[2][0] * v[0] + A[2][1] * v[1] + A[2][2] * v[2]]
    }
    static func ik3(_ a: V, _ b: V, _ l1: Double, _ l2: Double, _ pole: V) -> (K: V, A: V) {
        let d0 = vsb(b, a), hm = hypot(d0[0], d0[1], d0[2]), m = hm != 0 ? hm : 1, u = vk(d0, 1 / m), d = min(m, l1 + l2 - 0.05)
        let x = (l1 * l1 - l2 * l2 + d * d) / (2 * d), h = sqrt(max(0, l1 * l1 - x * x))
        var w = vsb(pole, a); w = vsb(w, vk(u, vdt(w, u)))
        if hypot(w[0], w[1], w[2]) < 1e-6 { w = [0, 1, 0] }
        w = vn(w)
        return (va(va(a, vk(u, x)), vk(w, h)), va(a, vk(u, d)))
    }

    static func j3(_ p: Pose) -> Joints {
        func g(_ n: String, _ d: Double) -> Double { p[n] ?? d }
        let G = mm3(mY3(g("gy", 0)), mm3(mP3(g("gp", 0)), mR3(g("gr", 0)))), Pf = mm3(G, mY3(g("py", 0)))
        let T1 = mm3(Pf, mm3(mY3(g("tw", 0)), mm3(mP3(g("tl", 0)), mR3(g("tb", 0)))))
        let T2 = mm3(T1, mm3(mY3(g("tw2", 0)), mm3(mP3(g("tl2", 0)), mR3(g("tb2", 0)))))
        let H = [g("X", 120), g("Y", 120), g("Z", 0)], M = va(H, mv3(T1, [0, 34, 0])), S = va(M, mv3(T2, [0, 34, 0]))
        let hr = g("hr", 0)   // the head tipped to one side (ear to shoulder)
        let hd = va(S, mv3(mm3(hr != 0 ? mm3(T2, mR3(hr)) : T2, mP3(g("hn", 0))), [3, 27, 0]))
        var side: [String: [String: V]] = [:]
        for s in ["L", "R"] {
            let sg: Double = s == "L" ? -1 : 1
            var o: [String: V] = [:]
            o["H"] = va(H, mv3(Pf, [0, 0, 10 * sg])); o["S"] = va(S, mv3(T2, [0, -1, 20 * sg]))
            var fd: V
            if let fx = p["f\(s)x"] {
                let pole: V = p["k\(s)x"] != nil ? [p["k\(s)x"]!, p["k\(s)y"] ?? .nan, p["k\(s)z"] ?? .nan] : va(o["H"]!, mv3(Pf, [80, -30, 8 * sg]))
                let fz = p["f\(s)z"] ?? 0
                let r = ik3(o["H"]!, [fx, p["f\(s)y"] ?? .nan, fz.isNaN ? 0 : fz], 62, 58, pole)
                o["K"] = r.K; o["A"] = r.A
                let ta = g("t\(s)", 0)
                fd = mv3(mm3(mY3(g("gy", 0) + g("py", 0)), mP3(ta)), [1, 0, 0])
            } else {
                let LF = mm3(Pf, mm3(mP3(-g("l\(s)f", 0)), mm3(mR3(-sg * g("l\(s)a", 0)), mY3(sg * g("l\(s)r", 0)))))
                let SF = mm3(LF, mP3(g("l\(s)k", 0)))
                o["K"] = va(o["H"]!, mv3(LF, [0, -62, 0])); o["A"] = va(o["K"]!, mv3(SF, [0, -58, 0]))
                fd = mv3(mm3(SF, mP3(g("p\(s)", 0))), [1, 0, 0])
            }
            o["toe"] = va(o["A"]!, vk(fd, 24))
            if let hx = p["h\(s)x"] {
                let ep: V = p["e\(s)x"] != nil ? [p["e\(s)x"]!, p["e\(s)y"] ?? .nan, p["e\(s)z"] ?? .nan] : va(o["S"]!, mv3(T2, [-20, -30, 26 * sg]))
                let hz = p["h\(s)z"] ?? 0
                let q = ik3(o["S"]!, [hx, p["h\(s)y"] ?? .nan, hz.isNaN ? 0 : hz], 31, 29, ep)
                o["E"] = q.K; o["T"] = q.A
            } else {
                let AF = mm3(T2, mm3(mP3(-g("a\(s)f", 0)), mm3(mR3(-sg * g("a\(s)a", 0)), mY3(sg * g("a\(s)r", 0)))))
                let FF = mm3(AF, mP3(-g("a\(s)e", 0)))
                o["E"] = va(o["S"]!, mv3(AF, [0, -31, 0])); o["T"] = va(o["E"]!, mv3(FF, [0, -29, 0]))
            }
            side[s] = o
        }
        // Flatten to the view.
        let v = g("v", 0) * rad, cv = cos(v), sv = sin(v)
        func pr(_ q: V) -> V { [120 + (q[0] - 120) * cv - q[2] * sv, 256 - q[1], (q[0] - 120) * sv + q[2] * cv] }
        var j = Joints(); j.r3 = true
        j["Hc"] = pr(H); j["M"] = pr(M); j["Sc"] = pr(S); j["hd"] = pr(hd)
        if let pvx = p["pvx"] { j["PV"] = pr([pvx, or0(p["pvy"]), or0(p["pvz"])]) }
        j.rp = g("rp", 0); j.dr = g("dr", 0)
        for s in ["L", "R"] { for n in ["H", "S", "K", "A", "E", "T", "toe"] { j[n + s] = pr(side[s]![n]!) } }
        // Set down on the floor.
        if g("gnd", 1) != 0 {
            let lim: [(String, Double)] = [("AL", 256), ("AR", 256), ("toeL", 262), ("toeR", 262), ("TL", 266), ("TR", 266), ("hd", 260), ("Hc", 258),
                                           ("M", 259), ("Sc", 258), ("KL", 262), ("KR", 262), ("EL", 264), ("ER", 264), ("HL", 258), ("HR", 258)]
            var dy = 1e9
            for (n, y) in lim { dy = min(dy, y - j[n]![1]) }
            dy -= g("air", 0)
            for (n, c) in j.p where c.count == 3 { j[n] = [c[0], c[1] + dy, c[2]] }
        }
        func mean(_ a: [String]) -> Double { var t = 0.0; for n in a { t += j[n]![2] }; return t / Double(a.count) }
        for s in ["L", "R"] {
            j.far["leg" + s] = mean(["K" + s, "A" + s]) < j["Hc"]![2] - 3
            j.far["arm" + s] = mean(["E" + s, "T" + s]) < j["Sc"]![2] - 3
        }
        let nr = j["AR"]![2] >= j["AL"]![2] ? "R" : "L"
        let na = p.hand ?? (j["TR"]![2] >= j["TL"]![2] ? "R" : "L")
        j["A"] = j["A" + nr]; j["K"] = j["K" + nr]; j["toe"] = j["toe" + nr]; j["H"] = j["Hc"]; j["S"] = j["Sc"]
        if na == "B" { j["T"] = [(j["TL"]![0] + j["TR"]![0]) / 2, (j["TL"]![1] + j["TR"]![1]) / 2, 0]; j["E"] = j["ER"] }
        else { j["T"] = j["T" + na]; j["E"] = j["E" + na] }
        j.pts = ["Hc", "M", "Sc", "hd", "HL", "HR", "SL", "SR", "KL", "KR", "AL", "AR", "EL", "ER", "TL", "TR", "toeL", "toeR"].map { j[$0]! }
        return j
    }
    @inline(__always) static func or0(_ v: Double?) -> Double { let x = v ?? 0; return x != 0 && !x.isNaN ? x : 0 }
}
