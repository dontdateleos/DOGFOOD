import Foundation

/* A FIGURE'S JOINTS, AS A WHOLE BODY. The figures' rigs (Figures/FigureRig.swift) place a flat figure's joints,
   or a turned one's in three dimensions. This gives both a left and a right, a depth, and arms as long as a
   person's (the rigs' are an eighth short), then says where every bone of the mesh goes.

   Space: the figures' own units, x to the right, y up from the figures' y = 256, z toward whoever is looking.
   A flat figure faces right, its right side nearest. */
struct BodyPose {
    /// 0 left, 1 right.
    struct Side { var S = P3.zero, E = P3.zero, T = P3.zero, H = P3.zero, K = P3.zero, A = P3.zero, toe = P3.zero }
    enum Hand { case easy, fist, flat }
    var H = P3.zero, M = P3.zero, C = P3.zero, head = P3.zero   // hips, mid back, between the shoulders, head
    var side = [Side(), Side()]
    var hand: [Hand] = [.easy, .easy]
    /// Which way the thumb goes, when what is held or leant on says so.
    var thumb: [P3?] = [nil, nil]
    var fingers: [P3?] = [nil, nil]
    /// How far things slide across for being nearer: a flat figure is seen a little from its front.
    var lean: Float = 0
    /// How much the far side fades.
    var fade: Float = 0.55

    static let up = P3(0, 1, 0), arm: Float = 1.13, perHeight: Float = 243
    static let shoulder: Float = 25, hip: Float = 14, palm: Float = 13

    /// Where a point lands on the drawing (the figures' own units, y down).
    func seen(_ p: P3) -> CGPoint { CGPoint(x: Double(p.x - lean * p.z), y: Double(256 - p.y)) }
    var right: P3 { unit(side[1].S - side[0].S) }
    /// The middle of the closed hand.
    func grip(_ s: Int) -> P3 {
        let a = side[s], d = fingers[s] ?? unit(a.T - a.E)
        return a.T + d * Self.palm
    }
}

extension Figures {
    /// How a flat figure's two sides sit apart, where it is not the usual (tools/body README: looked at one by one).
    struct Apart { var feet: Float = 13, knees: Float? = nil, hands: Float = 25, elbows: Float? = nil }
}

extension Figures.Tables {
    private func v3(_ q: Figures.V) -> P3 { P3(Float(q[0]), Float(256 - q[1]), q.count > 2 ? Float(q[2]) : 0) }

    /// The body for a figure k of the way through its move.
    func bodyPose(_ id: String, _ k: Double, _ view: Figures.View, _ form: Figures.Form) -> (pose: BodyPose, a: Figures.Arc, eq: String?, j: Figures.Joints)? {
        guard let p = placed(id, k, view, form) else { return nil }
        let name = poseName(id) ?? ""
        var o: BodyPose
        if p.j.r3 { o = round(p.j) }
        else if p.j.fr { o = facing(p.j, side: view == .front ? placed(id, k, .side, .right)?.j : nil) }
        else { o = sideOn(p.j, name, p.eq, p.a) }
        special(&o, name, k)
        settle(&o)
        if o.lean > 0 || p.j.fr, Figures.fronts[name]?.behind == true || Figures.onBack.contains(name) { yoke(&o) } else if name == "sq_front" { rack(&o) } else { reach(&o, p.j, p.a, p.eq, name) }
        if Figures.peaks.contains(name) { peak(&o) }
        let front = Figures.caught.contains(name) ? [(k: Float(0.7), w: Float(0)), (1, 1)] : Figures.onFront[name] ?? []
        if let i = front.firstIndex(where: { $0.k >= Float(k) }) ?? front.indices.last {   // the bar lands on the front of the shoulders
            var c = o; rack(&c)
            let p = front[max(0, i - 1)], q = front[i], t = q.k <= p.k || Float(k) >= q.k ? q.w : p.w + (q.w - p.w) * smooth(p.k, q.k, Float(k))
            for s in 0..<2 where t > 0 {
                o.fingers[s] = unit(lerp(unit(o.side[s].T - o.side[s].E), c.fingers[s]!, t))
                o.side[s].T = lerp(o.side[s].T, c.side[s].T, t); o.side[s].E = lerp(o.side[s].E, c.side[s].E, t)
            }
        }
        clear(&o, p.a)
        hands(&o, p.eq, name)
        return (o, p.a, p.eq, p.j)
    }

    // MARK: the three kinds of rig

    /// Turned figures already have a left, a right and a depth.
    private func round(_ j: Figures.Joints) -> BodyPose {
        var o = BodyPose()
        func at(_ n: String) -> P3 { v3(j[n]!) }
        o.H = at("Hc"); o.M = at("M"); o.C = at("Sc"); o.head = at("hd")
        for (s, n) in ["L", "R"].enumerated() {
            o.side[s] = .init(S: at("S" + n), E: at("E" + n), T: at("T" + n), H: at("H" + n), K: at("K" + n), A: at("A" + n), toe: at("toe" + n))
        }
        let across = unit(o.side[1].S - o.side[0].S)
        // Seen square from the side, it gets the flat figures' slight turn.
        o.lean = 0.32 * smooth(0.90, 0.99, across.z)
        o.fade = 0.2 + 0.35 * abs(across.z)
        return o
    }

    /// Front-on figures: depth from how much shorter than itself each part is drawn, or from the side view.
    private func facing(_ j: Figures.Joints, side sj: Figures.Joints?) -> BodyPose {
        var o = BodyPose()
        func at(_ n: String) -> P3 { v3(j[n]!) }
        o.H = at("Hc"); o.C = at("Sc"); o.head = at("hd")
        func deep(_ a: P3, _ b: P3, _ l: Float) -> Float { let d = P3(b.x - a.x, b.y - a.y, 0); return max(0, l * l - dot(d, d)).squareRoot() }
        if let q = sj, let H = q["H"], let S = q["S"], let hd = q["hd"] {
            let x0 = Float(H[0]); o.C.z = Float(S[0]) - x0; o.head.z = Float(hd[0]) - x0
        }
        let lying = length(o.C - o.H) < 50
        if lying { o.C.z = deep(o.H, o.C, 68); o.head.z = o.C.z + 20 }
        o.M = (o.H + o.C) / 2
        for (s, n) in ["R", "L"].enumerated() {   // it faces us: its left is on the right of the picture
            var q = BodyPose.Side(S: at("S" + n), E: at("E" + n), T: at("T" + n), H: at("H" + n), K: at("K" + n), A: at("A" + n), toe: .zero)
            q.S.z = o.C.z
            if let r = sj, let H = r["H"], let K = r["K"], let A = r["A"], let E = r["E"], let T = r["T"] {
                let x0 = Float(H[0]), two = s == 0 && r["K2"] != nil
                q.K.z = Float((two ? r["K2"]! : K)[0]) - x0; q.A.z = Float((two ? r["A2"]! : A)[0]) - x0
                q.E.z = Float(E[0]) - x0; q.T.z = Float(T[0]) - x0
            } else {
                q.K.z = deep(q.H, q.K, 62); q.A.z = q.K.z - deep(q.K, q.A, 58)
                q.E.z = o.C.z + deep(q.S, q.E, 31) * 0.9; q.T.z = q.E.z + deep(q.E, q.T, 29)
                if q.A.z < -6, q.K.y > 8, q.A.y < 6 { let d = q.A.z; q.A.z = 0; q.K.z -= d }
            }
            let out: Float = s == 0 ? 1 : -1
            q.toe = q.A + P3(out * 6, -4, 22)
            o.side[s] = q
        }
        o.fade = 0.15
        return o
    }

    /// Side-on figures: the same limbs left and right, set apart as a person's are.
    private func sideOn(_ j: Figures.Joints, _ name: String, _ eq: String?, _ a: Figures.Arc) -> BodyPose {
        var o = BodyPose(), w = Figures.Apart()
        if let f = Figures.fronts[name] { w = .init(feet: Float(f.stance) * 0.95, knees: Float(f.stance + f.knee), hands: max(3, Float(f.grip)), elbows: Float(f.elbow)) }
        else {
            switch eq {
            case "bar": w.hands = 31
            case "pullbar", "rail", "wheel": w.hands = eq == "wheel" ? 14 : 30
            case "plate", "kb", "ball", "dbv", "handle", "cable", "band", "bandup", "sled", "rower", "skierg", "bandside", "bag": w.hands = 7
            default: break
            }
        }
        if let q = Figures.apart[name] { w = q }
        func at(_ n: String, _ z: Float) -> P3 { var p = v3(j[n]!); p.z = z; return p }
        o.lean = 0.32
        o.H = at("H", 0); o.C = at("S", 0); o.head = at("hd", 0)
        o.M = j["M"] != nil ? at("M", 0) : (o.H + o.C) / 2
        for s in 0..<2 {
            let z: Float = s == 0 ? -1 : 1, two = s == 0 && j["K2"] != nil && j["A2"] != nil, other = s == 0 && j["T2"] != nil
            let feet = z * (j["K2"] != nil ? min(w.feet, 11) : w.feet), knee = z * (w.knees ?? (abs(feet) + BodyPose.hip) / 2)
            let K = at(two ? "K2" : "K", knee), A = at(two ? "A2" : "A", feet)
            var toe = v3((two ? j["toe2"] : j["toe"]) ?? j["A"]!); toe.z = feet * 1.25
            // Knees set wide only as far as they are bent.
            let bent = smooth(0.02, 0.25, 1 - length(o.H - P3(A.x, A.y, 0)) / 120)
            o.side[s] = .init(S: o.C + P3(0, 0, z * BodyPose.shoulder), E: at(other ? "E2" : "E", z * (w.elbows ?? (w.hands + BodyPose.shoulder) / 2)),
                              T: at(other ? "T2" : "T", z * w.hands), H: o.H + P3(0, 0, z * BodyPose.hip),
                              K: P3(K.x, K.y, feet * 0.55 + z * BodyPose.hip * 0.45 + (knee - feet * 0.55 - z * BodyPose.hip * 0.45) * bent), A: A, toe: toe)
        }
        return o
    }

    // MARK: on the floor

    /// What a flat or a simply turned rig cannot say, pose by pose.
    private func special(_ o: inout BodyPose, _ name: String, _ k: Double) {
        let f = Self.ground
        if Figures.kneels.contains(name) {   // sat on the heels: shins along the floor
            let tucked = name == "toe_sit", d0 = (o.side[0].K + o.side[1].K) / 2, H1 = P3(d0.x - (tucked ? 53 : 58), f + (tucked ? 40 : 30), o.H.z), by = H1 - o.H
            o.H = H1; o.M += by; o.C += by; o.head += by
            for s in 0..<2 {
                var q = o.side[s]
                q.S += by; q.E += by; q.T += by; q.H += by
                q.K.y = f + 11
                q.A = P3(q.K.x - 56, f + (tucked ? 25 : 9), q.K.z * 0.8); q.toe = q.A + (tucked ? P3(5, -19, 0) : P3(-20, -3, 0))
                o.side[s] = q
            }
        }
        if Figures.fours.contains(name) {
            let by = P3(0, f + 11 - min(o.side[0].K.y, o.side[1].K.y), 0)
            o.H += by; o.M += by; o.C += by; o.head += by
            for s in 0..<2 {
                o.side[s].S += by; o.side[s].E += by; o.side[s].H += by; o.side[s].K += by; o.side[s].A += by; o.side[s].toe += by
                o.side[s].T = P3(o.side[s].S.x, f + 7, o.side[s].S.z)
            }
        }
        if name == "rev_prayer" {   // palms together behind the back
            let up = unit(o.C - o.H), across = o.right, ahead = unit(cross(up, across))
            for s in 0..<2 {
                let z: Float = s == 0 ? -1 : 1
                o.side[s].T = o.C - ahead * 17 - up * (34 - 6 * Float(k)) + across * (z * 5); o.side[s].E = o.C + across * (z * 40) - ahead * 14 - up * 32
                o.fingers[s] = unit(up + ahead * 0.15); o.thumb[s] = ahead; o.hand[s] = .flat
            }
        }
        if name == "crunch" || name == "crunch_w" {   // arms folded on the chest, or a plate held there
            let up = unit(o.C - o.H), across = o.right, ahead = unit(cross(up, across)), plate = name == "crunch_w"
            for s in 0..<2 {
                let z: Float = s == 0 ? -1 : 1
                o.side[s].T = o.C - up * (plate ? 16 : 8) + ahead * (plate ? 22 : 17) + across * (plate ? z * 9 : -z * 8)
                o.side[s].E = o.side[s].S - up * 26 + ahead * 6 + across * (z * 16)
                o.fingers[s] = unit(across * -z + up * 0.5); o.hand[s] = plate ? .fist : .flat; o.thumb[s] = up
            }
        }
        if name == "lsit" {   // pressing down beside the hips
            for s in 0..<2 { let z: Float = s == 0 ? -1 : 1; o.side[s].T = o.H + P3(8, -9, z * 25); o.side[s].E = (o.side[s].S + o.side[s].T) / 2 + P3(-12, 0, z * 3); o.fingers[s] = P3(1, 0, 0); o.thumb[s] = P3(0, 0, -z); o.hand[s] = .flat }
        }
        if name == "mclimb" {   // the knee comes in under the chest
            let t = smooth(0, 1, Float(k)), u = unit(o.C - o.H), q = o.side[0]
            let K1 = q.H + u * 48 + P3(0, -30, 0)
            o.side[0].K = lerp(q.K, K1, t)
            let A0 = o.side[1].A, A1 = K1 + P3(-52, 4, 0), way = unit(o.side[0].K - q.H)
            o.side[0].K = q.H + way * 60
            o.side[0].A = Self.meet(o.side[0].K, 57, lerp(P3(A0.x, A0.y, q.A.z), A1, t), 1, near: lerp(q.A, A1, t)); o.side[0].toe = o.side[0].A + P3(4, -20, 0)
        }
        if name == "tri_str" || name == "cowface_arms" {   // the hand goes down behind the neck
            let s = o.side[0].E.y > o.side[1].E.y ? 0 : 1, out = o.right * (s == 0 ? -1 : 1), up = unit(o.C - o.H), ahead = unit(cross(up, o.right))
            o.side[s].E = o.side[s].S + up * 33 + out * (8 - 6 * Float(k)) - ahead * 4
            o.side[s].T = o.C + up * (12 - 6 * Float(k)) - ahead * 15 + out * 6
            o.fingers[s] = -up; o.thumb[s] = -out; o.hand[s] = .flat
        }
        if name == "neck_iso_l" {   // the palm against the side of the head
            let s = o.side[0].T.y > o.side[1].T.y ? 0 : 1, out = o.right * (s == 0 ? -1 : 1), up = unit(o.head - o.C)
            o.side[s].T = o.head + out * 20 - up * 2; o.side[s].E = o.side[s].S + out * 30 + up * 14
            o.fingers[s] = unit(up - out * 0.25); o.thumb[s] = unit(cross(up, out) * (s == 0 ? 1 : -1)); o.hand[s] = .flat
        }
        if Figures.oneArm.contains(name) {   // the other arm is out of the way
            let q = o.side[0], out = o.right * -1
            if name == "conc_curl" { o.side[0].T = q.K + P3(-4, 9, 0); o.side[0].E = lerp(q.S, q.K, 0.5) + P3(-14, 4, 0) + out * 10 }
            else { o.side[0].T = q.S + P3(10, -54, 0) + out * 18; o.side[0].E = q.S + P3(-4, -29, 0) + out * 12 }
        }
    }

    /// Hips up, hands and feet down: the legs as straight as the hands and feet allow.
    private func peak(_ o: inout BodyPose) {
        let A = (o.side[0].A + o.side[1].A) / 2, H0 = o.H, long = length(o.C - o.H)
        let H1 = Self.meet(o.C, long, A, 116, near: o.H + P3(0, 30, 0)), turn = Mat3.arc(o.C - H0, o.C - H1)
        guard H1.y > H0.y else { return }
        o.H = H1; o.M = (H1 + o.C) / 2; o.head = o.C + turn * (o.head - o.C)
        for s in 0..<2 {
            let q = o.side[s], h = H1 + (q.H - H0)
            o.side[s].H = h; o.side[s].K = Self.meet(h, 60, q.A, 57, near: q.K + (h - q.H) * 0.5 + P3(6, 0, 0))
        }
    }

    /// Nothing goes through the floor, or a wall.
    private func clear(_ o: inout BodyPose, _ a: Figures.Arc) {
        let f = Self.ground
        let rest = f + 15 + 12 * smooth(0.2, 0.8, unit(o.H - o.C).y)   // hips up, the neck folds: the head sits higher on it
        let way = unit(o.head - o.C), low = rest - (o.C.y + way.y * 40)
        if low > 0 {   // the head rests on the floor
            let y = (rest - o.C.y) / 40, flat = P3(way.x, 0, way.z)
            if abs(y) < 0.98 { o.head = o.C + (unit(flat) * (1 - y * y).squareRoot() + P3(0, y, 0)) * length(o.head - o.C) }
        }
        for s in 0..<2 {
            o.side[s].E.y = max(o.side[s].E.y, f + 8)
            if o.side[s].T.y < f + 7 { o.side[s].T.y = f + 7 }
            if a.eq == "wall" {
                let x = Float(a.wx ?? 178), away: Float = o.C.x < x ? -1 : 1
                if (x - o.side[s].T.x) * -away < BodyPose.palm + 4 {   // a palm on the wall
                    o.side[s].T.x = x + away * 6; o.fingers[s] = unit(P3(away * 0.08, 1, 0)); o.thumb[s] = o.right * (s == 0 ? 1 : -1); o.hand[s] = .flat
                }
            }
        }
    }

    /// The floor, and how far above it a person's joints are when they rest on it.
    static let ground: Float = -16
    /// The rigs' joints sit where a flat drawing needs them; a body's have flesh under them.
    private func settle(_ o: inout BodyPose) {
        let f = Self.ground
        // Lying: a back is thicker than a line.
        let sunk = f + 13 - o.C.y
        if sunk > 0 { o.C.y += sunk; o.M.y += sunk / 2; o.head.y += sunk; for s in 0..<2 { o.side[s].S.y += sunk } }
        for s in 0..<2 {
            var q = o.side[s]
            let foot = q.toe - q.A, down = -unit(foot).y
            if q.A.y < 14 {
                if q.toe.y < 4, down > 0.42 { q.A.y = max(q.A.y, f + 5 + 20 * down) }              // up on the toes
                else if abs(foot.y) < 10 { if q.A.y < 4 { q.A.y = f + 11; q.toe.y = f + 7 } }     // the sole flat
                else { q.A.y = max(q.A.y, f + 9) }
            }
            if q.K.y < 6 { q.K.y = max(q.K.y, f + 11) }
            if o.C.y > 14 {
                if q.E.y < 6 { q.E.y = max(f + 7, min(q.E.y, f + 9)) }
                if q.T.y < 12 { q.T.y = f + 7 }
            } else {
                if q.E.y < 0 { q.E.y = max(q.E.y, f + 9) }
                if q.T.y < 0 { q.T.y = max(q.T.y, f + 7) }
            }
            o.side[s] = q
        }
    }

    /// A bar across the back: the hands on it just outside the shoulders, the elbows down and behind.
    private func yoke(_ o: inout BodyPose) {
        let up = unit(o.C - o.H), across = o.right, ahead = unit(cross(up, across))
        for s in 0..<2 {
            let z: Float = s == 0 ? -1 : 1
            o.side[s].T = o.C + across * (z * 42) - ahead * 9 + up * 1
            o.side[s].E = o.C + across * (z * 40) - ahead * 20 - up * 32
            o.fingers[s] = unit(up * 0.8 + ahead * 0.6)
        }
    }

    /// A bar across the front of the shoulders, the elbows up in front.
    private func rack(_ o: inout BodyPose) {
        let up = unit(o.C - o.H), across = o.right, ahead = unit(cross(up, across))
        for s in 0..<2 {
            let z: Float = s == 0 ? -1 : 1
            o.side[s].T = o.C + across * (z * 31) + ahead * 9 + up * 2
            o.side[s].E = o.C + across * (z * 27) + ahead * 34 - up * 12
            o.fingers[s] = unit(up * 0.9 - ahead * 0.5)
        }
    }

    // MARK: a person's reach

    /// The rigs' arms are short. Hands that are free, or hold something, reach further the same way; hands that
    /// press on the floor or hang from a bar stay put and the body moves to suit, its feet or knees still down.
    private func reach(_ o: inout BodyPose, _ j: Figures.Joints, _ a: Figures.Arc, _ eq: String?, _ name: String) {
        let c = BodyPose.arm, across = o.right
        let grounded = { (p: P3) in p.y < 8 }
        let holds = eq == "pullbar" || eq == "rail" || eq == "railL" || Figures.heldFast.contains(name)
        func set(_ p: P3) -> Bool {   // on a wall, a box or a bench
            if a.eq == "wall", abs(p.x - Float(a.wx ?? 178)) < 9 { return true }
            for b in a.boxes { if let x = b["bx"], let y = b["by"], let w = b["bw"], p.x > Float(x) - 4, p.x < Float(x + w) + 4, abs(p.y - Float(256 - y)) < 9 { return true } }
            for q in a.pads where q.count > 3 {
                let u = P3(Float(q[0]), Float(256 - q[1]), 0), v = P3(Float(q[2]), Float(256 - q[3]), 0), d = v - u, f = P3(p.x, p.y, 0)
                let t = max(0, min(1, dot(f - u, d) / max(1, dot(d, d))))
                if length(f - u - d * t) < 10 { return true }
            }
            return false
        }
        var moved: [P3] = []
        let low = grounded(o.C)
        // The shoulders a little wider than the rigs draw them.
        for s in 0..<2 { let z: Float = s == 0 ? -1 : 1; if j.r3 || j.fr { let S = o.C + across * (z * BodyPose.shoulder) + off(o.side[s].S - o.C, across); let d = S - o.side[s].S; o.side[s].S = S; if !j.fr { o.side[s].E += d * 0.5 } } }
        for s in 0..<2 {
            let q = o.side[s]
            let onBody = (o.hand[s] != .easy && o.fingers[s] != nil) || !j.fr && [o.side[0].K, o.side[1].K, o.side[0].A, o.side[1].A, o.side[0].toe, o.side[1].toe, o.H, o.head].contains { r in
                let d = r - q.T; return length(j.r3 ? d : P3(d.x, d.y, 0)) < 15 }
            if !low, grounded(q.E), grounded(q.T) {   // on the forearms
                moved.append((q.S - q.E) * (c - 1)); o.side[s].T = q.E + (q.T - q.E) * c
            } else if !low, (grounded(q.T) || set(q.T) || (holds && (s == 1 || eq != "railL") && (s == 0 || eq == "railL" || !Figures.oneHand.contains(name)))) && !onBody {
                moved.append((q.S - q.T) * (c - 1))
            } else if !onBody {
                // What a bent arm holds stays where it was: the wrist is short of it.
                let bent = 1 - smooth(0.6, 0.97, length(q.T - q.S) / 60), held = eq != nil && eq != "wall"
                o.side[s].T = q.S + (q.T - q.S) * (c + (1 - c) * bent) - unit(q.T - q.E) * (bent * (held ? 9 : 5)); o.side[s].E = q.S + (q.E - q.S) * c
            }
        }
        guard !moved.isEmpty, eq != "roller" else { return }
        var by = moved.reduce(P3.zero, +) / Float(moved.count)
        if !j.r3 { by.z = 0 }
        let C1 = o.C + by
        // What stays down: a knee, or a foot.
        func down(_ q: BodyPose.Side) -> (P3, Bool)? {
            if grounded(q.K) { return (q.K, true) }
            return q.A.y < 13 || set(q.A) ? (q.A, false) : nil
        }
        let feet = o.side.map(down)
        if feet[0] == nil && feet[1] == nil {
            o.H += by; o.M += by; o.C += by; o.head += by
            for s in 0..<2 {
                o.side[s].S += by; o.side[s].E += by; o.side[s].H += by; o.side[s].K += by; o.side[s].A += by; o.side[s].toe += by
            }
            return
        }
        var B = P3.zero, n: Float = 0
        for f in feet { if let f { B += f.0; n += 1 } }
        B /= n
        let H1 = Self.meet(C1, length(o.C - o.H), B, length(o.H - B), near: o.H + by * 0.5)
        let turn = Mat3.arc(o.C - o.H, C1 - H1), H0 = o.H
        o.M = H1 + turn * (o.M - H0); o.head = C1 + turn * (o.head - o.C)
        for s in 0..<2 {
            let q = o.side[s]
            o.side[s].S = C1 + turn * (q.S - o.C); o.side[s].E = q.E + by
            let h = H1 + turn * (q.H - H0); o.side[s].H = h
            if let f = feet[s] { if !f.1 { o.side[s].K = Self.meet(h, length(q.H - q.K), q.A, length(q.K - q.A), near: q.K + (h - q.H) * 0.5) } }
            else { let d = h - q.H; o.side[s].K += d; o.side[s].A += d; o.side[s].toe += d }
        }
        o.C = C1; o.H = H1
    }

    /// The point that far from each of two others, nearest to where it was.
    static func meet(_ a: P3, _ ra: Float, _ b: P3, _ rb: Float, near h: P3) -> P3 {
        let ab = b - a, m = max(1e-3, length(ab)), u = ab / m, d = min(m, ra + rb - 0.05)
        let x = (ra * ra - rb * rb + d * d) / (2 * d), r = max(0, ra * ra - x * x).squareRoot()
        var w = off(h - a, u)
        if length(w) < 1e-3 { w = P3(-u.y, u.x, 0) }
        return a + u * x + unit(w) * r
    }

    // MARK: hands

    private func hands(_ o: inout BodyPose, _ eq: String?, _ name: String) {
        let across = o.right
        let forward = unit(cross(unit(o.C - o.H), across))
        for s in 0..<2 {
            let z: Float = s == 0 ? -1 : 1, q = o.side[s], inward = across * -z, fore = unit(q.T - q.E)
            if o.hand[s] != .easy, o.fingers[s] != nil { continue }
            if q.T.y < 2 {
                o.hand[s] = .flat
                if q.E.y > 0, q.S.y > 14 {   // a palm on the floor, fingers ahead of the shoulders
                    var f = P3(forward.x, 0, forward.z)
                    let up = unit(o.C - o.H)
                    if length(f) < 0.5 { f = P3(up.x, 0, up.z) }
                    if length(f) < 0.2 { f = P3(o.lean > 0 ? 1 : 0, 0, o.lean > 0 ? 0 : 1) }
                    o.fingers[s] = unit(f); o.thumb[s] = unit(P3(inward.x, 0, inward.z))
                } else { o.fingers[s] = unit(P3(fore.x, max(0, fore.y), fore.z)); o.thumb[s] = unit(inward + P3(0, 0.4, 0)) }
                continue
            }
            switch eq {
            case "bar", "barF", "barB", "pullbar", "wheel":
                o.hand[s] = .fist; o.thumb[s] = Figures.under.contains(name) ? -inward : inward
            case nil: o.hand[s] = Figures.fists.contains(name) ? .fist : .easy
            case "bandft", "bandK", "bandA", "box", "hurdle", "roller", "slider", "bike", "sledb": o.hand[s] = eq == "bike" ? .fist : .easy
            default: o.hand[s] = .fist
            }
        }
    }
}

extension Figures {
    /// Palms toward the face or the ceiling.
    static let under: Set<String> = ["curl", "curl_bar", "preacher", "spider", "chinup", "chin_up"]
    /// Hands on something that does not move, though the rig does not say so.
    static let heldFast: Set<String> = []
    /// Only one hand is on it.
    static let oneHand: Set<String> = []
    static let peaks: Set<String> = ["downdog", "pedal", "pike", "dolphin", "pike_push"]
    static let caught: Set<String> = ["clean", "hclean"]
    static let oneArm: Set<String> = ["conc_curl", "dbsnatch", "kbsnatch"]
    static let kneels: Set<String> = ["hero", "ankle_sit", "toe_sit"]
    static let fours: Set<String> = ["hydrant", "fours_car"]
    static let fists: Set<String> = ["sprint", "fly_sprint", "rsprint"]
    static let apart: [String: Apart] = ["x_stone": .init(feet: 20, hands: 21), "x_tyre": .init(feet: 15, hands: 20), "x_log_press": .init(feet: 14, hands: 24), "x_zercher": .init(feet: 20, hands: 12, elbows: 20),
                                         "x_oh_sq": .init(feet: 20, hands: 46), "x_snatch": .init(feet: 17, hands: 44), "x_bag_clean": .init(feet: 20, hands: 14), "x_stir": .init(feet: 13, hands: 10),
                                         "x_pull_thru": .init(feet: 20, hands: 6), "x_belt_sq": .init(feet: 20, hands: 14), "x_db_sq": .init(feet: 15, hands: 31)]
    /// A bar on the back or the front of the shoulders for part of the move: how much, by how far through it is.
    static let onBack: Set<String> = ["x_smith_sq", "x_smith_split"]
    static let onFront: [String: [(k: Float, w: Float)]] = ["x_clean_jerk": [(0.35, 0), (0.48, 1), (0.52, 1), (0.66, 0)], "x_sq_clean": [(0.55, 0), (0.72, 1)], "x_thruster": [(0.52, 1), (0.66, 0)],
                                                            "x_split_jerk": [(0.05, 1), (0.25, 0)], "x_clean_press": [(0.35, 0), (0.48, 1), (0.52, 1), (0.66, 0)]]
}

// MARK: - the mesh, bent

extension BodyMesh {
    /// Where each bone goes: turned (and a little stretched) by `r` about where it starts, which moves to `to`.
    struct Place { var r: Mat3, from: P3, to: P3; @inline(__always) func callAsFunction(_ p: P3) -> P3 { r * (p - from) + to } }

    func places(_ o: BodyPose) -> [Place] {
        let s0 = BodyPose.perHeight, B = Bone.self
        var out = [Place](repeating: Place(r: Mat3(), from: .zero, to: .zero), count: B.count)
        let scale = Mat3(x: P3(s0, 0, 0), y: P3(0, s0, 0), z: P3(0, 0, s0))
        func b(_ i: Int) -> P3 { bones[i] }
        let hipL = b(B.side(0, B.thigh)), hipR = b(B.side(1, B.thigh)), shL = b(B.side(0, B.upperarm)), shR = b(B.side(1, B.upperarm))
        let hip0 = (hipL + hipR) / 2, sh0 = (shL + shR) / 2
        // The trunk: a curve through the hips, the mid back and between the shoulders.
        let bow = o.M * 2 - (o.H + o.C) / 2
        func on(_ t: Float) -> P3 { let u = 1 - t; return o.H * (u * u) + bow * (2 * u * t) + o.C * (t * t) }
        func way(_ t: Float) -> P3 { (bow - o.H) * (2 * (1 - t)) + (o.C - bow) * (2 * t) }
        let pelvisAcross = unit(o.side[1].H - o.side[0].H), chestAcross = unit(o.side[1].S - o.side[0].S)
        func frame(_ t: Float) -> Mat3 {   // mesh x is the body's left
            let y = unit(way(t)), r = unit(off(lerp(pelvisAcross, chestAcross, t), y))
            return Mat3(x: -r, y: y, z: cross(y, r))
        }
        let long = max(1, length(o.C - o.M) + length(o.M - o.H)), tall = (sh0.y - hip0.y) * s0, grow = min(1.12, max(0.9, long / tall))
        func trunk(_ p: P3) -> Place {
            let t = min(1, max(0, (p.y - hip0.y) / (sh0.y - hip0.y))), f = frame(t)
            return Place(r: f * scale * Mat3.stretch(P3(0, 1, 0), grow), from: p, to: on(t) + f.z * ((p.z - hip0.z) * s0) + (p.y < hip0.y ? f.y * ((p.y - hip0.y) * s0) : .zero))
        }
        out[B.root] = trunk(hip0)
        for i in 0..<5 { out[B.spine + i] = trunk(b(B.spine + i)) }
        let chest = out[B.spine + 4], chestR = frame(1)
        // The neck shares the turn from the chest to the head.
        let toHead = unit(o.head - o.C), nod = Mat3.turn(chestR.x, -0.14) * toHead
        let headR = Mat3.frame(nod, off(chestR.z, nod) + chestR.y * -0.0001)
        var prev = chest
        for i in 0..<4 {
            let p = b(B.neck + i), r = Mat3.mix(chestR, headR, Float(i + 1) / 4)
            let pl = Place(r: r * scale, from: p, to: prev(p)); out[B.neck + i] = pl; prev = pl
        }
        for s in 0..<2 {
            let q = o.side[s]
            func at(_ i: Int) -> P3 { b(B.side(s, i)) }
            func put(_ i: Int, _ p: Place) { out[B.side(s, i)] = p }
            /// A limb bone from `a` to `z`: which way its front faces, and the length it has to be.
            func limb(_ rest0: P3, _ rest1: P3, _ restFront: P3, _ a: P3, _ z: P3, _ front: P3) -> (Mat3, Mat3) {
                let r = Mat3.frame(z - a, front) * Mat3.frame(rest1 - rest0, restFront).t
                let k = length(z - a) / max(1e-4, length(rest1 - rest0) * s0)
                return (r, scale * Mat3.stretch(rest1 - rest0, min(1.2, max(0.8, k))))
            }
            // Leg. The knee's front is where the shin does not go; straight, it is over the toes.
            let pelvis = frame(0), h0 = at(B.thigh), k0 = at(B.shin), a0 = at(B.foot), t0 = at(B.toe)
            let th = unit(q.K - q.H), sh = unit(q.A - q.K), kneeBent = smooth(0.12, 0.5, length(cross(th, sh)))
            let ft = unit(q.toe - q.A), ahead = unit(off(pelvis.z + pelvis.y * dot(-th, pelvis.z) * 0.8, th))
            let toeAhead = off(ft, sh), straight = unit(length(toeAhead) > 0.35 ? off(toeAhead, th) + ahead * 0.35 : ahead)
            let kneeFront = unit(lerp(straight, unit(off(-sh, th)), kneeBent))
            let shinFront = unit(lerp(unit(off(straight, sh)), unit(off(th, sh)), kneeBent))
            let (rT, sT) = limb(h0, k0, P3(0, 0, 1), q.H, q.K, kneeFront), (rS, sS) = limb(k0, a0, P3(0, 0, 1), q.K, q.A, shinFront)
            let hung = Mat3.arc(pelvis * (k0 - h0), q.K - q.H) * pelvis
            put(B.thigh, Place(r: Mat3.mix(hung, rT, 0.5) * sT, from: h0, to: q.H)); put(B.thigh + 1, Place(r: rT * sT, from: h0, to: q.H))
            put(B.shin, Place(r: rS * sS, from: k0, to: q.K)); put(B.shin + 1, Place(r: rS * sS, from: k0, to: q.K))
            // Foot: the rig's toe is a touch below the ankle when the sole is flat.
            let flatFoot = abs(q.A.y - (Figures.Tables.ground + 11)) < 0.6 && abs(q.toe.y - (Figures.Tables.ground + 7)) < 0.6
            var fd = ft
            if flatFoot { fd = unit(P3(ft.x, 0, ft.z)) } else { fd = Mat3.turn(cross(unit(off(ft, sh)), sh), 0.17) * ft }
            let rF = Mat3.frame(-sh, fd), side = unit(cross(flatFoot ? P3(0, 1, 0) : unit(off(-sh, fd)), fd))
            let foot = length(side) > 0.5 ? Mat3(x: side, y: cross(fd, side), z: fd) : rF
            // On the toes the ball of the foot bends back to the floor.
            put(B.foot, Place(r: foot * scale, from: a0, to: q.A))
            let ball = Place(r: foot * scale, from: a0, to: q.A)(t0)
            let tip = q.A.y < 30 && fd.y < -0.45 && q.toe.y < 6
            let bent = tip ? Mat3.turn(foot.x, -min(1.0, asin(min(1, -fd.y)))) * foot : foot
            put(B.toe, Place(r: bent * scale, from: t0, to: ball))
            // Arm. The clavicle takes the shoulder to where the arm starts, a little up when it is overhead.
            let c0 = at(B.clavicle), u0 = at(B.upperarm), e0 = at(B.forearm), w0 = at(B.wrist)
            let lift = smooth(0.2, 0.95, dot(unit(q.T - q.S), chestR.y)) * 6
            let S = q.S + chestR.y * lift + chestR.z * ((u0.z - hip0.z) * s0 * 0.3), c1 = chest(c0)
            let rC = Mat3.arc(chestR * (u0 - c0), S - c1) * chestR
            put(B.clavicle, Place(r: rC * scale, from: c0, to: c1))
            var E = Figures.Tables.meet(S, 31 * BodyPose.arm, q.T, 29 * BodyPose.arm, near: q.E)
            if E.y < Figures.Tables.ground + 6 {   // an elbow goes out to the side, not through the floor
                E = Figures.Tables.meet(S, 31 * BodyPose.arm, q.T, 29 * BodyPose.arm, near: (S + q.T) / 2 + chestAcross * (s == 0 ? -40 : 40) + P3(0, 8, 0))
            }
            let ua = unit(E - S), fa = unit(q.T - E)
            let minimal = Mat3.arc(chestR * (e0 - u0), E - S) * chestR
            // The inside of the elbow: at rest it faces forward.
            let elbowBent = smooth(0.12, 0.45, length(cross(ua, fa)))
            let inside = unit(lerp(unit(off(minimal * P3(0, 0, 1), ua)), unit(off(fa, ua)), elbowBent))
            let insideF = unit(lerp(unit(off(minimal * P3(0, 0, 1), fa)), unit(off(-ua, fa)), elbowBent))
            let (rU, sU) = limb(u0, e0, P3(0, 0, 1), S, E, inside), restIn = unit(off(-(e0 - u0), unit(w0 - e0)))
            // The mesh rests with its elbows a little bent.
            let (rL, sL) = limb(e0, w0, restIn, E, q.T, insideF)
            put(B.upperarm, Place(r: Mat3.mix(minimal, rU, 0.5) * sU, from: u0, to: S)); put(B.upperarm + 1, Place(r: rU * sU, from: u0, to: S))
            // Hand: fingers along the forearm unless told, the thumb to the inside of the elbow unless told.
            let f0 = (b(B.side(s, B.finger)) + b(B.side(s, B.finger + 9))) / 2, fing0 = unit(f0 - w0)
            let thumb0 = unit(off(b(B.side(s, B.finger)) - b(B.side(s, B.finger + 9)), fing0))
            let natural = rL * thumb0
            var fing = o.fingers[s] ?? unit(fa + (rL * fing0) * 0.35)
            if o.hand[s] == .fist && o.fingers[s] == nil { fing = fa }
            let thumb = o.thumb[s] ?? natural
            let rH = Mat3.frame(fing, thumb) * Mat3.frame(fing0, thumb0).t
            // The forearm's far half carries half of the hand's turn.
            let carried = Mat3.arc(rH * unit(w0 - e0), fa) * rH
            put(B.forearm, Place(r: rL * sL, from: e0, to: E)); put(B.forearm + 1, Place(r: Mat3.mix(rL, carried, 0.6) * sL, from: e0, to: E))
            let wrist = Place(r: rH * scale, from: w0, to: q.T); put(B.wrist, wrist)
            // Fingers close about the knuckles, toward the palm (the thumb's side of it).
            let hinge = unit(b(B.side(s, B.finger)) - b(B.side(s, B.finger + 9))), th0 = bones[B.thumb + s] - w0
            let palmward: Float = dot(Mat3.turn(hinge, 0.3) * fing0 - fing0, off(th0, fing0)) > 0 ? 1 : -1
            let curl: [Float] = o.hand[s] == .fist ? [1.08, 1.31, 0.79] : o.hand[s] == .flat ? [-0.22, -0.12, -0.10] : [0.42, 0.5, 0.3]
            for f in 0..<4 {
                var pr = wrist, an: Float = 0
                for g in 0..<3 {
                    let i = B.finger + f * 3 + g, p = at(i)
                    an += curl[g] * (o.hand[s] == .easy ? 0.8 + 0.12 * Float(f) : 1)
                    pr = Place(r: rH * Mat3.turn(hinge, palmward * an) * scale, from: p, to: pr(p)); put(i, pr)
                }
            }
        }
        return out
    }

    /// The mesh in a pose: its base vertices, eased where a joint folds them.
    func bent(_ o: BodyPose) -> [P3] {
        let pl = places(o), n = rest.count
        var p = [P3](repeating: .zero, count: n)
        for i in 0..<n {
            let b = boneOf[i], w = weight[i], v = rest[i]
            var q = pl[Int(b[0])](v) * w[0]
            for k in 1..<4 where w[k] > 0 { q += pl[Int(b[k])](v) * w[k] }
            p[i] = q
        }
        // Where the skin is pulled or squashed most, let it settle.
        var tight = [Float](repeating: 0, count: n)
        let s0 = BodyPose.perHeight
        for (i, e) in edges.enumerated() {
            let a = Int(e[0]), b = Int(e[1])
            guard easy[a] || easy[b] else { continue }
            let l = abs(log(max(0.2, min(5, length(p[a] - p[b]) / (restEdge[i] * s0 + 1e-6)))))
            if l > tight[a] { tight[a] = l }; if l > tight[b] { tight[b] = l }
        }
        for i in 0..<n { tight[i] = easy[i] ? smooth(0.25, 0.7, tight[i]) : 0 }
        var acc = [Float](repeating: 0, count: n)
        for _ in 0..<3 {
            for i in 0..<n { acc[i] = 0 }
            for e in edges { acc[Int(e[0])] += tight[Int(e[1])]; acc[Int(e[1])] += tight[Int(e[0])] }
            for i in 0..<n where easy[i] { tight[i] = min(1, max(tight[i] * 0.7, acc[i] / degree[i])) }
        }
        let some = edges.filter { tight[Int($0[0])] > 0.01 || tight[Int($0[1])] > 0.01 }
        let who = (0..<n).filter { tight[$0] > 0.01 }
        var sum = [P3](repeating: .zero, count: n)
        for _ in 0..<10 {
            for i in who { sum[i] = .zero }
            for e in some { let a = Int(e[0]), b = Int(e[1]); sum[a] += p[b]; sum[b] += p[a] }
            for i in who { p[i] += (sum[i] / degree[i] - p[i]) * (tight[i] * 0.6) }
        }
        return p
    }
}
