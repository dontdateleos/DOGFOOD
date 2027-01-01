import Foundation

/* WHAT A FIGURE HOLDS AND STANDS ON. Bars, bells and balls are solid, so the body can be in front of them or
   behind; everything else (benches, cables, bands, walls) is the figures' own line drawing, moved to where the
   body's hands and feet really are. */
struct GearShape {
    /// Along `a` to `b` with a radius at each end; a ball when they are the same point.
    var a: P3, b: P3, r: Float, pale = false
}

/// One figure at one moment: line drawing behind it, the body, line drawing in front.
public struct BodyFigure {
    public let box: CGRect
    public let back: SVGNode, front: SVGNode
    let pose: BodyPose, gear: [GearShape], areas: [(String, Float)]
    /// Where the figure's joints are on this drawing.
    let joints: Figures.Joints, eq: String?, arc: Figures.Arc

    public func image(_ mesh: BodyMesh, px: Int, black: Bool, small: Bool) -> BodyImage {
        mesh.image(pose, box: box, px: px, areas: areas, black: black, rough: small, gear: gear)
    }
}

extension Figures.Tables {
    private static let solid: Set<String> = ["bar", "barF", "barB", "plate", "db", "dbv", "dbpair", "dbr", "kb", "ball", "pullbar", "bag"]
    /// Kit drawn on the body only: the old line figures have none of it.
    private static let more: Set<String> = ["barE", "trap", "cablow", "belt", "kbf", "kbpair", "kbu", "kbd", "rings", "gripper", "yoke", "tyre", "stone", "bigball", "log", "sledr", "tibbar", "tbar"]

    private func solids(_ o: BodyPose, _ eq: String?, _ j: Figures.Joints, _ name: String, _ cab: [String: Double]?) -> [GearShape] {
        // Drawn with one bell in the rigs' line drawing: a pair for a press, one in both hands behind the head.
        let eq = ["press_db", "pp_db"].contains(name) ? "db" : name == "ohext" ? "dbv" : eq
        let g = [o.grip(0), o.grip(1)], mid = (g[0] + g[1]) / 2, across = o.right
        func bell(_ c: P3, _ along: P3) -> [GearShape] {
            let u = unit(along)
            return [GearShape(a: c - u * 6, b: c + u * 6, r: 1.6), GearShape(a: c + u * 7, b: c + u * 17, r: 9), GearShape(a: c - u * 17, b: c - u * 7, r: 9)]
        }
        /// The one hand that has it, or the middle of two.
        let two = length(g[0] - g[1]) < 24, one = two ? mid : (j.r3 && j["T"].map { abs($0[0] - (j["TL"] ?? $0)[0]) + abs($0[1] - (j["TL"] ?? $0)[1]) < 0.01 } == true ? g[0] : g[1])
        /// A turned figure's hand that has it, when only one does.
        var only: Int?
        if j.r3 || j.fr, let T = j["T"] {
            let names: [String] = j.fr ? ["R", "L"] : ["L", "R"]
            for (s, n) in names.enumerated() { if let q = j["T" + n], abs(q[0] - T[0]) + abs(q[1] - T[1]) < 0.01 { only = s } }
        }
        if Figures.oneArm.contains(name) { only = 1 }
        switch eq {
        case "bar", "barF", "barB":
            let far = mid - across * 56
            var s = [GearShape(a: mid - across * 66, b: mid + across * 66, r: 1.7), GearShape(a: far - across * 2.5, b: far + across * 2.5, r: 27, pale: true)]
            if abs(across.z) < 0.7 { s.append(GearShape(a: mid + across * 53.5, b: mid + across * 58.5, r: 27, pale: true)) }
            return s
        case "pullbar": let c = only.map { g[$0] } ?? mid; return [GearShape(a: c - across * 48, b: c + across * 48, r: 2)]
        case "plate": return [GearShape(a: one - across * 2, b: one + across * 2, r: 15)]
        case "db", "dbpair": return (0..<2).flatMap { s -> [GearShape] in
            if eq == "db", let only, only != s { return [] }
            let fa = unit(o.side[s].T - o.side[s].E)
            // Along the arm's hang the handle points ahead; pushed up or out it lies across.
            var u = off(unit(cross(unit(o.C - o.H), across)), fa)
            if fa.y > -0.5 || length(u) < 0.4 { u = off(across, fa) }
            return bell(g[s], u)
        }
        case "dbr": return bell(g[only ?? 1], off(across, unit(o.side[only ?? 1].T - o.side[only ?? 1].E)))
        case "dbv": return bell(mid, P3(0, 1, 0))
        case "kb":
            let two = two && only == nil, one = only.map { g[$0] } ?? one
            let d = unit(one - (two ? o.C : o.side[1].E))
            return [GearShape(a: one + d * 14, b: one + d * 14, r: 10.5), GearShape(a: one - across * 5, b: one + across * 5, r: 1.6),
                    GearShape(a: one - across * 5, b: one + d * 9 - across * 6, r: 1.6), GearShape(a: one + across * 5, b: one + d * 9 + across * 6, r: 1.6)]
        case "ball": return [GearShape(a: one, b: one, r: 13)]
        case "bag": return [GearShape(a: one - across * 9, b: one + across * 9, r: 12)]
        default: return eq.map { kit($0, o, g, only, j.rp, cab) } ?? []
        }
    }

    /// The rarer kit: yokes, tyres, stones, kettlebells that turn in the hand.
    private func kit(_ eq: String, _ o: BodyPose, _ g: [P3], _ only: Int?, _ rp: Double, _ cab: [String: Double]?) -> [GearShape] {
        let mid = (g[0] + g[1]) / 2, across = o.right, up = P3(0, 1, 0), f = Self.ground
        let ahead = unit(cross(unit(o.C - o.H), across))
        func rod(_ a: P3, _ b: P3, _ r: Float, pale: Bool = false) -> GearShape { GearShape(a: a, b: b, r: r, pale: pale) }
        func disc(_ c: P3, _ n: P3, _ half: Float, _ r: Float, pale: Bool = false) -> GearShape { rod(c - n * half, c + n * half, r, pale: pale) }
        /// A kettlebell hung from, resting behind or stood on a hand: `d` is the way to the bell.
        func bell(_ c: P3, _ d: P3, _ side: P3) -> [GearShape] {
            let l = c - side * 5, r = c + side * 5, n = c + d * 10
            return [rod(c + d * 15, c + d * 15, 10.5), rod(l, r, 1.6), rod(l, n - side * 6, 1.6), rod(r, n + side * 6, 1.6)]
        }
        func loaded(_ c: P3, _ r: Float = 27) -> [GearShape] {
            var s = [rod(c - across * 66, c + across * 66, 1.7), disc(c - across * 56, across, 2.5, r, pale: true)]
            if abs(across.z) < 0.7 { s.append(disc(c + across * 56, across, 2.5, r, pale: true)) }
            return s
        }
        switch eq {
        case "barE":   // in the crook of the elbows
            return loaded((o.side[0].E + o.side[1].E) / 2 + unit(mid - (o.side[0].E + o.side[1].E) / 2) * 8 + up * 7, 22)
        case "trap":   // the hands are beside the legs, the frame round them
            let b = o.right * 62
            return [rod(mid - b, mid + b, 1.7), disc(mid - across * 54, across, 2.5, 24, pale: true), disc(mid + across * 54, across, 2.5, 24, pale: true)]
        case "cablow":
            return [Float(-1), 1].flatMap { z -> [GearShape] in   // a low pulley each side
                let c = g[z < 0 ? 0 : 1], low = P3(c.x, f + 7, 0) + across * (z * 62)
                return [rod(c - ahead * 6, c + ahead * 6, 2), rod(c, low, 1), disc(low, ahead, 2, 6)]
            }
        case "belt":
            let c = P3(o.H.x + ahead.x * 6, max(f + 15, o.H.y - 46), 0)
            return [rod(o.H + across * 11 + ahead * 9, c, 0.9), rod(o.H - across * 11 + ahead * 9, c, 0.9), disc(c, across, 3, 14)]
        case "kbf", "kbpair":
            var out: [GearShape] = []
            for s in 0..<2 where eq == "kbpair" || s == (only ?? 1) {
                let fa = unit(o.side[s].T - o.side[s].E), z: Float = s == 0 ? -1 : 1, t = smooth(-0.1, 0.75, fa.y)
                let back: P3 = unit(off(across * (z * 0.75) + ahead * 0.5, fa))
                let hung: P3 = (fa + P3(0, -0.3, 0)) * (1 - t), rests: P3 = (back * 0.9 - fa * 0.55) * t
                let d = unit(hung + rests), aside = abs(d.z) > 0.9 ? P3(1, 0, 0) : P3(0, 0, 1)
                out += bell(g[s], d, unit(cross(d, aside)))
            }
            return out
        case "kbu", "kbd":
            let c = only.map { g[$0] } ?? mid
            return bell(c, eq == "kbu" ? up : -up, across)
        case "rings":
            var out: [GearShape] = []
            let u = unit(cross(across, up)), r: Float = 9
            for c in g {
                let m = c + up * r
                out.append(rod(m + up * r, P3(m.x, 300, m.z), 0.9))
                for i in 0..<10 {
                    let a = Float(i) * 0.2 * Float.pi, b = a + 0.2 * Float.pi
                    let p: P3 = m + u * (r * sin(a)) + up * (r * cos(a)), q: P3 = m + u * (r * sin(b)) + up * (r * cos(b))
                    out.append(rod(p, q, 1.5))
                }
            }
            return out
        case "gripper":   // two handles that close in the hand
            let s = only ?? 1, c = g[s], fa = unit(o.side[s].T - o.side[s].E), d = unit(off(up, fa)), wide = 3 + 10 * Float(rp)
            let top = c + d * 17
            return [rod(top, c - d * 17 + fa * wide, 2.2), rod(top, c - d * 17 - fa * wide * 0.3, 2.2), disc(top, unit(cross(d, fa)), 2, 5)]
        case "yoke":
            let c = o.C - ahead * 13 + up * 2
            var out = [rod(c - across * 58, c + across * 58, 2.6)]
            for z in [Float(-1), 1] {
                let p = c + across * (z * 58), foot = P3(p.x, f + 9, p.z), way = P3(20, 0, 0)
                out += [rod(p + up * 12, foot, 2.6), rod(foot - way, foot + way, 2.4), disc(foot + up * 15 + across * (z * 7), across, 3, 16, pale: true)]
            }
            return out
        case "tyre":   // the far edge stays down, the near one is in the hands
            let far = P3(Float(cab?["px"] ?? 300), Float(256 - (cab?["py"] ?? 258)), 0), way = unit(far - mid), n = unit(cross(across, way)), c = mid + way * 54
            return [disc(c, n, 11, 52), disc(c, n, 12, 24, pale: true)]
        case "stone": return [rod(mid + ahead * 4, mid + ahead * 4, 21)]
        case "bigball":
            let c = P3(Float(cab?["px"] ?? 200), Float(256 - (cab?["py"] ?? 246)), 0)
            return [rod(c, c, Float(cab?["r"] ?? 26), pale: true)]
        case "log": return [rod(mid - across * 52, mid + across * 52, 11)]
        case "sledr":
            let x = mid.x + 92, a = P3(x, f + 8, -20), b = P3(x, f + 8, 20)
            return [rod(mid, (a + b) / 2, 1), rod(a, a + P3(40, 0, 0), 3), rod(b, b + P3(40, 0, 0), 3), disc(P3(x + 20, f + 22, 0), up, 9, 17)]
        case "tibbar":
            let t = (o.side[0].toe + o.side[1].toe) / 2 + up * 6
            return [rod(t - across * 24, t + across * 24, 1.7), disc(t + P3(10, 2, 0), across, 3, 13)]
        case "tbar":   // the near end is anchored behind, the plates just past the hands
            let p = P3(Float(0), f + 4, 0), d = unit(mid - p), e = mid + d * 34
            return [rod(p, e, 1.9), disc(mid + d * 24, d, 4, 22, pale: true), rod(g[0] - across * 5, g[1] + across * 5, 1.6)]
        default: return []
        }
    }

    /// The figure k of the way through its move, drawn with the body.
    public func body(_ id: String, _ k: Double, view: Figures.View = .side, form: Figures.Form = .right) -> BodyFigure? {
        guard let box = bodyBox(id, view: view), let m = made(id, k, view, form) else { return nil }
        let vb = [box.minX, box.minY, box.width, box.height].map { Figures.fixed(Double($0), 1) }.joined(separator: " ")
        func svg(_ kids: [SVGNode]) -> SVGNode { SVGNode("svg", [("viewBox", vb)], kids) }
        var back: [SVGNode] = [SVGNode("path", [("d", "M-60 272H340"), ("stroke", "currentColor"), ("stroke-opacity", ".45"), ("stroke-width", "0.8"), ("fill", "none")])]
        let a = m.a, j = m.j
        back += a.boxes.flatMap { Figures.equip("box", j, false, $0) }
        for p in a.pads {
            back.append(SVGNode("path", [("d", "M" + Figures.js(p[0]) + " " + Figures.js(p[1] - 3) + "L" + Figures.js(p[2]) + " " + Figures.js(p[3] - 3)), ("stroke", "currentColor"), ("stroke-opacity", ".28"),
                                         ("stroke-width", "7"), ("stroke-linecap", "round"), ("fill", "none")]))
            if p.count > 4, p[4] != 0 {
                back.append(SVGNode("path", [("d", "M" + Figures.js(p[0]) + " " + Figures.js(p[1] - 3) + "V272M" + Figures.js(p[2]) + " " + Figures.js(p[3] - 3) + "V272"), ("stroke", "currentColor"),
                                             ("stroke-opacity", ".28"), ("stroke-width", "1.6"), ("fill", "none")]))
            }
        }
        if a.plat, let A = j["A"], let H = j["H"] {
            let dx = A[0] - H[0], dy = A[1] - H[1], m = max(1, (dx * dx + dy * dy).squareRoot()), ux = dx / m, uy = dy / m, cx = A[0] + ux * 14, cy = A[1] + uy * 14
            back.append(SVGNode("path", [("d", "M" + Figures.f(cx - uy * 30) + " " + Figures.f(cy + ux * 30) + "L" + Figures.f(cx + uy * 30) + " " + Figures.f(cy - ux * 30)), ("stroke", "currentColor"),
                                         ("stroke-opacity", ".5"), ("stroke-width", "5"), ("stroke-linecap", "round"), ("fill", "none")]))
        }
        if a.eq == "wall" { back += Figures.equip("wall", j, false, a.wx.map { ["wx": $0] } ?? [:]) }
        var front: [SVGNode] = []
        if let e = m.eq, !Self.solid.contains(e), !Self.more.contains(e) {
            // Uprights, ropes and rails stand behind; what is in the hand is in front.
            if ["cable", "cabpair", "rail", "railL", "cableA", "rower", "skierg", "bike", "roller", "sledb", "hurdle", "slider"].contains(e) { back += Figures.equip(e, j, false, a.cab) }
            else { front = Figures.equip(e, j, false, a.cab) }
        }
        if ["bar"].contains(m.eq ?? ""), abs(m.pose.right.z) >= 0.7 {   // the near plate, seen through
            let c = m.pose.seen((m.pose.grip(0) + m.pose.grip(1)) / 2 + m.pose.right * 58)
            func ring(_ r: String, _ fill: String, _ line: String, _ w: String) -> SVGNode {
                SVGNode("circle", [("cx", Figures.f(c.x)), ("cy", Figures.f(c.y)), ("r", r), ("fill", "currentColor"), ("fill-opacity", fill), ("stroke", "currentColor"), ("stroke-opacity", line), ("stroke-width", w)])
            }
            front += [ring("27", ".08", ".85", "1.1"), ring("10.5", "0", ".4", ".6"), ring("3.6", ".85", "0", "0")]
        }
        return BodyFigure(box: box, back: svg(back), front: svg(front), pose: m.pose, gear: m.gear, areas: areas(id, a), joints: j, eq: m.eq, arc: a)
    }

    private func areas(_ id: String, _ a: Figures.Arc) -> [(String, Float)] {
        if a.zo || id.hasPrefix("d_") { return (a.z ?? []).map { ($0, 1) } }
        var o: [(String, Float)] = []
        if let p = lib[id]?.area { o.append((p, 1)) }
        if let q = lib[id]?.secondaryArea { o.append((q, 0.5)) }
        return o
    }

    /// The pose, what it holds, and the figure's joints moved to the body's own.
    private func made(_ id: String, _ k: Double, _ view: Figures.View, _ form: Figures.Form) -> (pose: BodyPose, a: Figures.Arc, eq: String?, j: Figures.Joints, gear: [GearShape])? {
        guard let m = bodyPose(id, k, view, form) else { return nil }
        let o = m.pose
        var j = m.j
        func v(_ p: P3) -> Figures.V { let q = o.seen(p); return [q.x, q.y] }
        let mid = (o.grip(0) + o.grip(1)) / 2, s = o.side
        j["H"] = v(o.H); j["S"] = v(o.C); j["hd"] = v(o.head); if j["M"] != nil { j["M"] = v(o.M) }
        if j.r3 || j.fr {
            let hand = j["T"], left = j["TL"], both = hand != nil && left != nil && j["TR"] != nil && hand![0] != left![0] && hand![0] != j["TR"]![0]
            let onLeft = hand != nil && left != nil && abs(hand![0] - left![0]) < 0.01 && abs(hand![1] - left![1]) < 0.01
            let names: [String] = j.fr ? ["R", "L"] : ["L", "R"]
            for (i, n) in names.enumerated() {
                j["T" + n] = v(o.grip(i)); j["E" + n] = v(s[i].E); j["S" + n] = v(s[i].S); j["K" + n] = v(s[i].K); j["A" + n] = v(s[i].A); j["H" + n] = v(s[i].H)
            }
            j["T"] = both ? v(mid) : v(o.grip(onLeft ? 0 : 1)); j["E"] = v(s[j.fr ? 0 : 1].E); j["K"] = v(s[j.fr ? 0 : 1].K); j["A"] = v(s[j.fr ? 0 : 1].A); j["toe"] = v(s[j.fr ? 0 : 1].toe)
            if j["Hc"] != nil { j["Hc"] = v(o.H); j["Sc"] = v(o.C) }
        } else {
            let two = j["K2"] != nil
            j["T"] = v(mid); j["E"] = v((s[0].E + s[1].E) / 2)
            j["K"] = v(two ? s[1].K : (s[0].K + s[1].K) / 2); j["A"] = v(two ? s[1].A : (s[0].A + s[1].A) / 2); j["toe"] = v(two ? s[1].toe : (s[0].toe + s[1].toe) / 2)
            if two { j["K2"] = v(s[0].K); j["A2"] = v(s[0].A); j["toe2"] = v(s[0].toe) }
        }
        j["W"] = nil
        return (o, m.a, m.eq, j, solids(o, m.eq, m.j, poseName(id) ?? "", m.a.cab))
    }

    /// The square the body and what it holds stay inside through the whole move, seen from `view`.
    public func bodyBox(_ id: String, view: Figures.View = .side) -> CGRect? {
        let key = id + (view == .front ? "|front" : "")
        lock.lock(); if let b = bodyBoxes[key] { lock.unlock(); return b }; lock.unlock()
        var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
        func take(_ p: CGPoint, _ r: Double) { x0 = min(x0, p.x - r); x1 = max(x1, p.x + r); y0 = min(y0, p.y - r); y1 = max(y1, p.y + r) }
        for i in 0...8 {
            guard let m = made(id, Double(i) / 8, view, .right) else { return nil }
            let o = m.pose
            take(o.seen(o.C + unit(o.head - o.C) * 46), 24); take(o.seen(o.H), 16)
            for s in 0..<2 { let q = o.side[s]; for (p, r) in [(q.S, 12.0), (q.E, 7), (o.grip(s), 9), (q.K, 10), (q.A, 9), (q.toe, 6)] { take(o.seen(p), r) } }
            for g in m.gear where !(g.pale && view == .side) { for p in [g.a, g.b] { take(o.seen(p), Double(g.r)) } }
            if m.eq == "bar" { take(o.seen((o.grip(0) + o.grip(1)) / 2 + o.right * 58), 28); take(o.seen((o.grip(0) + o.grip(1)) / 2 - o.right * 58), 28) }
        }
        if let a = drawn(id), a.fb, view == .side { for b in a.boxes { if let x = b["bx"], let y = b["by"], let w = b["bw"] { take(CGPoint(x: x, y: y), 0); take(CGPoint(x: x + w, y: y), 0) } } }
        y1 = max(y1, 274)
        let w = x1 - x0, h = y1 - y0, side = max(w, h) + 8
        let r = CGRect(x: (x0 + x1 - side) / 2, y: (y0 + y1 - side) / 2, width: side, height: side)
        lock.lock(); bodyBoxes[key] = r; bodyFills[key] = CGRect(x: (x0 - r.minX) / side, y: (y0 - r.minY) / side, width: w / side, height: h / side); lock.unlock()
        return r
    }
    /// The part of that square the figure takes, 0 to 1, down to the floor: to show it as large as its place allows.
    public func bodyFill(_ id: String, view: Figures.View = .side) -> CGRect? {
        guard bodyBox(id, view: view) != nil else { return nil }
        lock.lock(); defer { lock.unlock() }
        return bodyFills[id + (view == .front ? "|front" : "")]
    }

    /// Where a joint is on the body's drawing (for the ring, the notes and the guides).
    public func bodyPoint(_ id: String, _ joint: Figures.Joint, k: Double, view: Figures.View = .side, form: Figures.Form = .right) -> CGPoint? {
        guard let m = made(id, k, view, form) else { return nil }
        return Self.point(m.j, joint, m.eq == "bar" || m.eq == "plate" ? "dbv" : m.eq)
    }
    /// The look-for's dashed lines (`guides`) on the body's drawing.
    public func bodyGuides(_ id: String, k: Double, view: Figures.View = .side, form: Figures.Form = .right) -> [(CGPoint, CGPoint)] {
        guard !guides(id, k: k, view: view, form: form).isEmpty, let m = made(id, k, view, form) else { return [] }
        if view == .front {
            let one = Figures.fronts[poseName(id) ?? ""]?.lunge == true
            return (one ? ["R"] : ["L", "R"]).compactMap { s in
                guard let kn = m.j["K" + s], let an = m.j["A" + s] else { return nil }
                return (CGPoint(x: kn[0], y: kn[1]), CGPoint(x: an[0], y: an[1] + 6))
            }
        }
        guard let b = Self.point(m.j, .bar, "dbv"), let f = Self.point(m.j, .foot, nil) else { return [] }
        return [(CGPoint(x: f.x, y: min(b.y, f.y) - 14), CGPoint(x: f.x, y: 270))]
    }
}
