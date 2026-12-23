import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/* THE FIGURES' OTHER FORMS AND VIEWS (the app's own; the web draws one view of one form).

   A fault form: the same body on the same rig, re-posed after its joints are placed so that it
   shows the mistake its kind of lift most often goes wrong with (a squat's chest dropping and
   heels lifting, a hinge's rounded back, a lunge's knee far past the toes...). The fault is held
   through the whole move and is strongest where the lift is hardest.

   A front view, for squats, deadlifts and hinges, lunges and standing presses: the front-on rig,
   with every joint at the height the side figure has it at the same moment, so the two views are
   one body seen twice. Its fault is the one only the front shows (knees caving in; a press leaning
   with the bar tilted).

   Nothing here changes the side view of the right form: that drawing is the web's, to the byte. */
extension Figures {
    public enum Joint: String, CaseIterable { case head, neck, shoulder, elbow, wrist, hand, hip, knee, ankle, foot, bar, back }
    public enum View: String, CaseIterable { case side, front }
    public enum Form: String, CaseIterable { case right, fault }

    /// The kinds of lift a fault is posed for.
    public static let families = ["squat", "hinge", "push", "pull", "lunge", "isolation", "core", "carry", "power"]

    /// The joint a family's fault pose exaggerates, so the words written for the fault and the
    /// ring drawn on the figure can agree. A figure can be more exact than its family
    /// (`Tables.faultJoint(_:view:)`): a bench press flares the elbow, a standing press lets the
    /// bar drift, a pull-up swings from the hip.
    public static func faultJoint(family: String, view: View) -> Joint {
        if view == .front {
            switch family {
            case "squat", "hinge", "lunge": return .knee
            case "push": return .elbow
            default: break
            }
        }
        switch family {
        case "squat", "hinge", "pull", "core", "carry": return .back
        case "push", "isolation": return .elbow
        case "lunge", "power": return .knee
        default: return .back
        }
    }

    /// Which family a pose is posed as, by what the body is doing in the drawing (a lift the
    /// library files under another movement still gets the fault its drawing can show).
    static let poseFamily: [String: String] = {
        let lists: [(String, String)] = [
            ("squat", "sq_back sq_front goblet sq_box sq_bw deepsq wallsit hack leg_press pistol sissy decl_sq spanish cossack sl_reach"),
            ("power", "jump tuck boxjump broad depth ddrop sl_drop sl_bjump hurdle pogo pogo1 seat_bjump bound sl_bound lat_bound hop_stick sprint fly_sprint rsprint jrope"),
            ("lunge", "lunge lunge_bar lunge_bw stepup bss stepdown stepdown_w lat_lunge lat_stepup halfkneel"),
            ("hinge", "deadlift rdl gm sl_rdl swing highpull clean hclean psnatch hpsnatch dbsnatch kbsnatch msnatch hinge_bw gm_bw sl_rdl_bw back_ext hip_thrust bridge bridge1 slide_curl rhyper kickback_c airplane nordic prone_curl jcurl jcurl_w"),
            ("push", "press press_db push_press pp_db bench_bar bench_db incline_bar incline_db machine_press dip bdip pushup pike_push scap_push plyo_incl hspu bw_skull wall_plus incl_plus ohthrow chest_pass ball_throw planche"),
            ("pull", "row row_db cs_row pulldown cable_row facepull pullover pull_up hang mup oapu inv_row shrug band_apart rower skierg flever blever"),
            ("carry", "carry walk_bag walk_oh sled_push sled_drag"),
            ("core", "leg_raise slam pallof side_plank short_plank ab_wheel chop chop_up rot_throw lsit dflag hollow hollow_ll landmine cable_lift sorensen plank deadbug quad bird_dog mcgill crunch crunch_w rcrunch ccrunch decl_situp mclimb superman side_bend copen inchworm crab side_str"),
        ]
        var o: [String: String] = [:]
        for (fam, names) in lists { for n in names.split(separator: " ") { o[String(n)] = fam } }
        return o
    }()

    /// How a pose is seen from the front: half the stance, how far the knees sit outside the feet
    /// at the bottom, half the grip, where the bent elbows sit, whether one leg is behind (a
    /// lunge), whether the weight is held at the middle of the chest, whether the bar sits behind
    /// the neck.
    struct Front { var stance: Double, knee: Double, grip: Double, elbow: Double; var lunge = false, centre = false, behind = false }
    static let fronts: [String: Front] = [
        "sq_back": Front(stance: 21, knee: 9, grip: 31, elbow: 35, behind: true), "sq_box": Front(stance: 21, knee: 9, grip: 31, elbow: 35, behind: true),
        "sq_front": Front(stance: 21, knee: 9, grip: 23, elbow: 28), "goblet": Front(stance: 24, knee: 9, grip: 4, elbow: 23, centre: true),
        "sq_bw": Front(stance: 21, knee: 9, grip: 16, elbow: 26),
        "deadlift": Front(stance: 13, knee: 3, grip: 26, elbow: 26), "rdl": Front(stance: 12, knee: 2, grip: 26, elbow: 26),
        "gm": Front(stance: 14, knee: 2, grip: 31, elbow: 35, behind: true), "hinge_bw": Front(stance: 13, knee: 2, grip: 24, elbow: 27),
        "gm_bw": Front(stance: 14, knee: 2, grip: 24, elbow: 30),
        "lunge": Front(stance: 11, knee: 1, grip: 27, elbow: 27, lunge: true), "lunge_bar": Front(stance: 11, knee: 1, grip: 31, elbow: 35, lunge: true, behind: true),
        "lunge_bw": Front(stance: 11, knee: 1, grip: 25, elbow: 28, lunge: true), "bss": Front(stance: 11, knee: 1, grip: 27, elbow: 27, lunge: true),
        "press": Front(stance: 14, knee: 1, grip: 27, elbow: 36), "push_press": Front(stance: 14, knee: 1, grip: 27, elbow: 36),
        "press_db": Front(stance: 14, knee: 1, grip: 31, elbow: 37), "pp_db": Front(stance: 14, knee: 1, grip: 31, elbow: 37),
    ]

    // MARK: small geometry

    @inline(__always) static func sub(_ a: V, _ b: V) -> V { [a[0] - b[0], a[1] - b[1]] }
    @inline(__always) static func len(_ a: V, _ b: V) -> Double { hypot(a[0] - b[0], a[1] - b[1]) }
    /// A point turned about c by deg (positive tips "up" toward +x, as the rigs' angles do).
    static func turn(_ q: V, _ c: V, _ deg: Double) -> V {
        let r = deg * rad, cs = cos(r), sn = sin(r), dx = q[0] - c[0], dy = q[1] - c[1]
        var o = q; o[0] = c[0] + dx * cs - dy * sn; o[1] = c[1] + dx * sn + dy * cs
        return o
    }
    /// The joint between a and b (lengths l1 from a, l2 to b) and b itself, pulled in if out of
    /// reach. `side`: bend toward this direction; otherwise the solution nearer `near`.
    static func bend(_ a: V, _ b: V, _ l1: Double, _ l2: Double, near: V, side: V? = nil) -> (V, V) {
        let dx = b[0] - a[0], dy = b[1] - a[1], hm = hypot(dx, dy), m = hm != 0 ? hm : 1
        let d = max(abs(l1 - l2) + 0.05, min(m, l1 + l2 - 0.05)), ux = dx / m, uy = dy / m
        let x = (l1 * l1 - l2 * l2 + d * d) / (2 * d), h = sqrt(max(0, l1 * l1 - x * x))
        let px = a[0] + ux * x, py = a[1] + uy * x
        let c1 = [px - uy * h, py + ux * h], c2 = [px + uy * h, py - ux * h]
        let end = abs(d - m) > 0.01 ? [a[0] + ux * d, a[1] + uy * d] : b
        if let s = side, hypot(s[0], s[1]) > 0.5 {
            let p1 = -uy * s[0] + ux * s[1]
            if abs(p1) > 0.05 * hypot(s[0], s[1]) { return (p1 > 0 ? c1 : c2, end) }
        }
        return (len(c1, near) <= len(c2, near) ? c1 : c2, end)
    }

    /// Re-poses a side-on body (either side rig: both name their joints alike).
    struct Poser {
        var j: Joints
        let r: Joints
        let anchored: Bool
        let g: Double
        var front: V = [1, 0]
        var flex = 1.0

        init(_ right: Joints, anchored: Bool, gain: Double) {
            j = right; r = right; self.anchored = anchored; g = gain
            let A = right["A"]!, K = right["K"]!, H = right["H"]!, S = right["S"]!, toe = right["toe"]!
            let shin = Figures.sub(A, K), sm = max(1e-6, Figures.hypot(shin[0], shin[1])), t = Figures.sub(toe, A)
            let along = (t[0] * shin[0] + t[1] * shin[1]) / sm
            var f = [t[0] - along * shin[0] / sm, t[1] - along * shin[1] / sm]
            if Figures.hypot(f[0], f[1]) < 2 { f = [K[0] - (H[0] + A[0]) / 2, K[1] - (H[1] + A[1]) / 2] }
            if Figures.hypot(f[0], f[1]) < 2 { f = [1, 0] }
            let fm = Figures.hypot(f[0], f[1])
            front = [f[0] / fm, f[1] / fm]
            flex = toward(Figures.sub(S, H))
        }
        /// The turn (+1 or -1) that carries v toward the front of the body.
        func toward(_ v: V) -> Double { (-v[1] * front[0] + v[0] * front[1]) >= 0 ? 1 : -1 }

        /// How far the main leg is folded (0 standing, 1 at the bottom of a squat).
        var depth: Double {
            let H = j["H"]!, K = j["K"]!, A = j["A"]!, full = Figures.len(H, K) + Figures.len(K, A)
            return full > 0 ? min(1, max(0, (1 - Figures.len(H, A) / full) / 0.4)) : 0
        }
        /// The torso's lean from upright, in degrees.
        var lean: Double { let H = r["H"]!, S = r["S"]!; return atan2(S[0] - H[0], -(S[1] - H[1])) / Figures.rad }

        mutating func move(_ names: [String], _ dx: Double, _ dy: Double) {
            for n in names { if var q = j[n] { q[0] += dx; q[1] += dy; j[n] = q } }
        }
        mutating func rotate(_ names: [String], _ c: V, _ deg: Double) {
            for n in names { if let q = j[n] { j[n] = Figures.turn(q, c, deg) } }
        }
        /// After the shoulder has moved: free hands go with it (the arm keeps its shape, and the
        /// weight goes with the hand); hands that hold on stay, and the elbow finds its place.
        mutating func arms(_ oldS: V) {
            guard let S = j["S"], let T = j["T"], let E = j["E"] else { return }
            let dx = S[0] - oldS[0], dy = S[1] - oldS[1]
            if !anchored { move(["E", "T", "W"], dx, dy); return }
            let (e, t) = Figures.bend(S, T, Figures.len(r["S"]!, r["E"]!), Figures.len(r["E"]!, r["T"]!), near: [E[0] + dx / 2, E[1] + dy / 2])
            j["E"] = e
            if t != T { move(["T", "W"], t[0] - T[0], t[1] - T[1]) }
        }
        /// After the hips or a foot have moved: the knees find their place, bent the way knees bend.
        mutating func knees() {
            let H = j["H"]!
            for (k, a, toe) in [("K", "A", "toe"), ("K2", "A2", "toe2")] {
                guard let A = j[a], let K = j[k], let rK = r[k], let rA = r[a] else { continue }
                // Bent to the side it was bent to; a straight leg bends the way its toes point.
                let rH = r["H"]!, ax = [rA[0] - rH[0], rA[1] - rH[1]], am = max(1e-6, Figures.hypot(ax[0], ax[1]))
                let off = (-ax[1] * (rK[0] - rH[0]) + ax[0] * (rK[1] - rH[1])) / am
                let was: V = [-ax[1] / am * off, ax[0] / am * off]
                let side = abs(off) > 3 ? was : j[toe].map { Figures.sub($0, A) }
                let (kn, end) = Figures.bend(H, A, Figures.len(rH, rK), Figures.len(rK, rA), near: K, side: side)
                j[k] = kn
                // A foot in the air goes with a leg pulled straight; one on the floor stays.
                if end != A && A[1] < 250 { move([a, toe], end[0] - A[0], end[1] - A[1]) }
            }
        }
        /// The trunk tipped about the hips (+ forward).
        mutating func pitch(_ deg: Double) {
            let S0 = j["S"]!
            rotate(["S", "hd", "M"], j["H"]!, flex * deg * g)
            arms(S0)
        }
        /// The back rounded (+) or arched (-) from its middle.
        mutating func hunch(_ deg: Double) {
            let S0 = j["S"]!, H = j["H"]!
            let M = j["M"] ?? [(H[0] + S0[0]) / 2, (H[1] + S0[1]) / 2]
            j["M"] = M
            rotate(["S", "hd"], M, flex * deg * g)
            rotate(["hd"], j["S"]!, flex * deg * g * 0.4)
            arms(S0)
        }
        /// The whole trunk shifted, the feet where they were.
        mutating func hips(_ dx: Double, _ dy: Double) {
            let S0 = j["S"]!
            move(["H", "M", "S", "hd"], dx * g, dy * g)
            arms(S0); knees()
        }
        /// The hips alone, the shoulders and feet where they were (a sag, an arch).
        mutating func hipsOnly(_ dx: Double, _ dy: Double) {
            let H = j["H"]!, S = j["S"]!
            if j["M"] == nil { j["M"] = [(H[0] + S[0]) / 2, (H[1] + S[1]) / 2] }
            move(["M"], dx * g * 0.6, dy * g * 0.6); move(["H"], dx * g, dy * g)
            knees()
        }
        /// The heel off the floor, the toes where they were.
        mutating func heel(_ h: Double) {
            let A = j["A"]!, toe = j["toe"]!
            move(["A"], (toe[0] >= A[0] ? 0.3 : -0.3) * h * g, -h * g)
            knees()
        }
        /// The legs swung from the hips (+ forward).
        mutating func legs(_ deg: Double) {
            let H = j["H"]!
            rotate(["K", "A", "toe", "K2", "A2", "toe2"], H, toward(Figures.sub(j["A"]!, H)) * deg * g)
        }
        /// The hand moved, the elbow following.
        /// `flared`: the elbow turned out toward the viewer, so the arm is seen shortened.
        mutating func hand(_ dx: Double, _ dy: Double, side: V? = nil, flared: Bool = false) {
            guard let S = j["S"], let E = j["E"] else { return }
            move(["T", "W"], dx * g, dy * g)
            let T = j["T"]!
            var l1 = Figures.len(r["S"]!, r["E"]!), l2 = Figures.len(r["E"]!, r["T"]!)
            if flared { let tot = min(l1 + l2, Figures.len(S, T) + 7); l1 = tot * l1 / (l1 + l2); l2 = tot - l1 }
            let (e, t) = Figures.bend(S, T, l1, l2, near: E, side: side)
            j["E"] = e
            if t != T { move(["T", "W"], t[0] - T[0], t[1] - T[1]) }
        }
        /// The arm swung from the shoulder (+ forward).
        mutating func swing(_ deg: Double) {
            guard let S = j["S"], let E = j["E"] else { return }
            rotate(["E", "T", "W"], S, toward(Figures.sub(E, S)) * deg * g)
        }
        /// Nothing below the floor that was not there already.
        mutating func ground() {
            typealias Tables = Figures.Tables
            // A knee that would go through the floor lies along the straightened leg instead.
            for (k, a) in [("K", "A"), ("K2", "A2")] {
                guard let K = j[k], let A = j[a], let H = j["H"], let rK = r[k], rK[1] < Tables.floor - 8, K[1] > Tables.floor else { continue }
                let t = Figures.len(r["H"]!, rK) / max(1, Figures.len(r["H"]!, rK) + Figures.len(rK, r[a]!))
                j[k] = [H[0] + (A[0] - H[0]) * t, H[1] + (A[1] - H[1]) * t]
            }
            for (n, q) in j.p where q.count >= 2 {
                let lim = max(Tables.floor, r[n]?[1] ?? Tables.floor)
                if q[1] > lim { var c = q; c[1] = lim; j[n] = c }
            }
        }
    }
}

extension Figures.Tables {
    /// The pose table's name for an id's drawing.
    func poseName(_ id: String) -> String? { id.hasPrefix("d_") ? String(id.dropFirst(2)) : map[id] }
    func drawn(_ id: String) -> Figures.Arc? {
        guard let a = entry(id), id.hasPrefix("d_") || lib[id] != nil else { return nil }
        return a
    }

    /// The family an id's fault is posed as (one of `Figures.families`).
    public func family(of id: String) -> String? {
        guard drawn(id) != nil, let n = poseName(id) else { return nil }
        return F.poseFamily[n] ?? "isolation"
    }
    /// Whether a front view exists for this figure.
    public func hasFront(_ id: String) -> Bool {
        guard let a = drawn(id), let n = poseName(id), F.fronts[n] != nil else { return false }
        return !(a.a["fl"] ?? 0 != 0 || a.a["fr"] ?? 0 != 0 || a.a["r3"] ?? 0 != 0)
    }

    // MARK: the fault, side on

    static let heldEq: Set<String> = ["pullbar", "rail", "railL", "hpair", "wheel", "rower"]

    /// The fault pose of one moment of a figure, and the joint it exaggerates.
    func fault(_ id: String, _ a: Figures.Arc, _ k: Double, gain: Double) -> (Figures.Joints, Figures.Joint) {
        let pose = poseAt(a, k)
        let right = F.joints(pose, a.ep)
        let fam = F.poseFamily[poseName(id) ?? ""] ?? "isolation"
        let eq = implement(id, a)
        if right.r3 { return fault3(right, fam, eq, k, gain) }
        if right.fr { return faultFr(right, fam, eq, k, gain) }
        guard let T = right["T"], right["A"] != nil, right["K"] != nil, right["H"] != nil, right["S"] != nil, right["toe"] != nil else { return (right, .back) }
        let fixedHand = pose["tx"] != nil && !right.fl
        // Hands on a box count as holding on, like hands on the floor or a bar that does not move.
        let onBox = a.boxes.contains { b in
            guard let bx = b["bx"], let by = b["by"], let bw = b["bw"] else { return false }
            return abs(T[1] - by) < 9 && T[0] > bx - 5 && T[0] < bx + bw + 5
        }
        let held = Self.heldEq.contains(eq ?? "") || T[1] >= 246 || fixedHand || onBox
        var p = F.Poser(right, anchored: held, gain: gain)
        let w = 0.35 + 0.65 * k, d = p.depth, lean = abs(p.lean), flat = lean > 55 && lean < 125
        let supported = right.fl && (flat || !a.pads.isEmpty || a.plat)
        var joint = F.Joint.back
        switch fam {
        case "squat":
            if supported { p.hunch(16 * (0.4 + 0.6 * d)) }
            else { p.pitch(22 * (0.25 + 0.75 * d)); p.heel(7 * d) }
        case "power":
            let H = p.j["H"]!, A = p.j["A"]!, m = F.len(H, A), full = F.len(H, p.j["K"]!) + F.len(p.j["K"]!, A)
            if m > 1 { let e = 0.55 * (full - m) / m; p.hips((H[0] - A[0]) * e, (H[1] - A[1]) * e) }
            p.pitch(6 + 16 * d)
            joint = .knee
        case "hinge":
            if supported { p.hipsOnly(p.front[0] * 8, p.front[1] * 8); joint = .hip }
            else { p.hunch(30 * (0.3 + 0.7 * min(1, lean / 60))) }
        case "push":
            if held {
                if flat { p.hipsOnly(0, 11); joint = .hip } else { p.pitch(16); joint = .shoulder }
            } else if flat {
                let H = right["H"]!, S = right["S"]!, m = max(1, F.len(H, S)), u = [(S[0] - H[0]) / m, (S[1] - H[1]) / m]
                let wl = 0.45 + 0.55 * k
                p.hand(u[0] * 18 * wl, u[1] * 18 * wl, side: [-u[0], -u[1]], flared: true)
                joint = .elbow
            } else {
                p.pitch(-10 * w); p.hips(p.front[0] * 8 * w, 0); p.hand(p.front[0] * 17 * w, 0)
                joint = .bar
            }
        case "pull":
            if held {
                if flat { p.hipsOnly(0, 11) } else { p.legs(26 * w) }
                joint = .hip
            } else { p.pitch(-20 * w) }
        case "lunge":
            let dd = 0.35 + 0.65 * d
            p.hips(p.front[0] * 16 * dd, 2 * dd); p.heel(7 * dd)
            joint = .knee
        case "core":
            if held && !flat { p.pitch(-12) }
            else if flat {
                if p.j["H"]![1] + 10 * gain <= 260 { p.hipsOnly(0, 10) } else { p.hipsOnly(0, -8) }
            } else { p.pitch(-14 * w) }
        case "carry":
            p.pitch(6); p.hunch(13)
        default:
            if !held && eq != nil && !supported && lean < 30 { p.pitch(-14 * w); p.swing(26 * w); joint = .elbow }
            else if !held && eq != nil { p.swing(20 * w); joint = .elbow }
            else { p.hunch(16) }
        }
        p.ground()
        return (p.j, joint)
    }

    /// The fault on the front-on rig: knees caving in where the legs work, the hips dropping out
    /// of a side plank, otherwise a shrug and a lean.
    func faultFr(_ right: Figures.Joints, _ fam: String, _ eq: String?, _ k: Double, _ gain: Double) -> (Figures.Joints, Figures.Joint) {
        var j = right
        func move(_ names: [String], _ dx: Double, _ dy: Double) { for n in names { if var q = j[n] { q[0] += dx; q[1] += dy; j[n] = q } } }
        let legs = fam == "squat" || fam == "lunge" || eq == "bandft"
        if legs {
            for s in ["L", "R"] {
                let H = j["H" + s]!, K = j["K" + s]!, A = j["A" + s]!
                let d = min(1, max(0, (1 - F.len(H, A) / (F.len(H, K) + F.len(K, A))) / 0.3))
                let cave = (5 + 13 * d) * gain * (K[0] < (H[0] + A[0]) / 2 ? 1 : K[0] > (H[0] + A[0]) / 2 ? -1 : (s == "L" ? 1 : -1))
                move(["K" + s], cave, 0)
            }
            j["K"] = j["KR"]
            return (j, .knee)
        }
        let Hc = j["Hc"]!, Sc = j["Sc"]!
        if abs(Sc[0] - Hc[0]) > abs(Sc[1] - Hc[1]) {      // lying along the floor: a side plank
            move(["Hc", "HL", "HR", "H"], 0, 10 * gain); move(["KL", "KR", "K"], 0, 5 * gain)
            for (n, q) in j.p where q[1] > max(Self.floor, right[n]?[1] ?? 0) { var c = q; c[1] = max(Self.floor, right[n]?[1] ?? 0); j[n] = c }
            return (j, .hip)
        }
        let leftHolds = eq == "railL"
        var up = ["Sc", "hd", "SL", "SR", "ER", "TR", "S", "T", "E"]
        if !leftHolds { up += ["EL", "TL"] }
        for n in up { if let q = j[n] { j[n] = F.turn(q, Hc, 8 * gain) } }
        var sh = ["SL", "SR", "ER", "TR", "T", "E"]
        if !leftHolds { sh += ["EL", "TL"] }
        move(sh, 0, -8 * gain); move(["hd"], 0, 3 * gain)
        return (j, .shoulder)
    }

    /// The fault on the three-dimensional rig, on its flattened joints: the trunk slumped from its
    /// middle (a hanging body swings its legs instead).
    func fault3(_ right: Figures.Joints, _ fam: String, _ eq: String?, _ k: Double, _ gain: Double) -> (Figures.Joints, Figures.Joint) {
        var j = right
        let Hc = j["Hc"]!, M = j["M"]!, A = j["A"]!, toe = j["toe"]!
        let dir: Double = abs(toe[0] - A[0]) > 4 ? (toe[0] > A[0] ? 1 : -1) : 1
        if eq == "pullbar" {
            for n in ["KL", "KR", "AL", "AR", "toeL", "toeR", "K", "A", "toe"] { if let q = j[n] { j[n] = F.turn(q, Hc, -dir * 22 * gain) } }
            return (j, .hip)
        }
        let flat = abs(j["Sc"]![0] - Hc[0]) > abs(j["Sc"]![1] - Hc[1])
        let deg = (flat ? -12 : 17) * dir * gain * (j["Sc"]![1] > Hc[1] ? -1 : 1)
        for n in ["Sc", "hd", "SL", "SR", "S"] { if let q = j[n] { j[n] = F.turn(q, M, deg) } }
        j["hd"] = F.turn(j["hd"]!, j["Sc"]!, deg * 0.4)
        for s in ["L", "R"] {
            let d = F.sub(j["S" + s]!, right["S" + s]!)
            for n in ["E" + s, "T" + s] { var q = j[n]!; q[0] += d[0]; q[1] += d[1]; j[n] = q }
        }
        let Sd = F.sub(j["Sc"]!, right["Sc"]!)
        for n in ["E", "T"] { if var q = j[n] { q[0] += Sd[0]; q[1] += Sd[1]; j[n] = q } }
        for (n, q) in j.p where q[1] > max(266, right[n]?[1] ?? 266) { var c = q; c[1] = max(266, right[n]?[1] ?? 266); j[n] = c }
        j.pts = ["Hc", "M", "Sc", "hd", "HL", "HR", "SL", "SR", "KL", "KR", "AL", "AR", "EL", "ER", "TL", "TR", "toeL", "toeR"].map { j[$0]! }
        return (j, .back)
    }

    static let floor = 263.0
    /// Whether a re-posed body's limbs are still the lengths they were (side rigs; from the front a
    /// limb's length on the page is not fixed).
    static func limbsKept(_ r: Figures.Joints, _ f: Figures.Joints, flared: Bool = false) -> Bool {
        if r.fr || r.r3 { return true }
        for (x, y) in [("S", "E"), ("E", "T"), ("H", "K"), ("K", "A"), ("H", "K2"), ("K2", "A2")] {
            guard let p = r[x], let q = r[y], let p2 = f[x], let q2 = f[y] else { continue }
            let l = F.len(p, q), l2 = F.len(p2, q2)
            if l < 1 { continue }
            if l2 - l > max(3, l * 0.12) { return false }
            // (An arm the right form itself draws stretched past its length may come back to it.)
            let arm = x == "S" || x == "E", stretched = arm && l > 31.5
            if l - l2 > max(3, l * 0.12) && !(flared && arm) && !stretched { return false }
        }
        return true
    }
    static let fitNames = ["A", "K", "H", "S", "hd", "T", "toe", "K2", "A2", "R", "AL", "AR", "TL", "TR", "SL", "SR", "KL", "KR", "M", "W", "E", "EL", "ER"]
    static func rect(_ viewBox: String) -> CGRect? {
        let v = viewBox.split(separator: " ").compactMap { Double($0) }
        return v.count == 4 ? CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) : nil
    }

    /// How strongly an id's fault is posed: in full, or eased until the body stays inside the
    /// figure's own box through the whole move (the fault is drawn in the box of the right form,
    /// so switching between the two does not move the figure).
    func faultGain(_ id: String, _ a: Figures.Arc) -> Double {
        lock.lock(); if let v = faultGains[id] { lock.unlock(); return v }; lock.unlock()
        var gain = 0.15
        if let box = Self.rect(fit(id, a)) {
            let room = box.insetBy(dx: 9, dy: 9)
            for g in [1.0, 0.8, 0.6, 0.45, 0.3, 0.2] {
                var ok = true
                for i in 0...10 where ok {
                    let k = Double(i) / 10, r = F.joints(poseAt(a, k), a.ep), j = fault(id, a, k, gain: g).0
                    for n in Self.fitNames {
                        guard let q = j[n], let q0 = r[n] else { continue }
                        // A joint the right form already has outside the room may stay where it was.
                        if (q[0] < room.minX && q[0] < q0[0] - 0.5) || (q[0] > room.maxX && q[0] > q0[0] + 0.5) || (q[1] < room.minY && q[1] < q0[1] - 0.5) { ok = false; break }
                        // Nothing through the floor.
                        if q[1] > max(Self.floor, q0[1] + 0.01) { ok = false; break }
                    }
                    if ok && !Self.limbsKept(r, j) { ok = false }
                }
                if ok { gain = g; break }
            }
        }
        lock.lock(); faultGains[id] = gain; lock.unlock()
        return gain
    }

    // MARK: the front view

    /// The joints of the front view at k: the side figure's heights, laid out across.
    func frontJoints(_ id: String, _ a: Figures.Arc, _ k: Double, _ form: Figures.Form) -> Figures.Joints? {
        guard let n = poseName(id), let f = F.fronts[n] else { return nil }
        let s = F.joints(poseAt(a, k), a.ep)
        guard !s.fl, !s.fr, !s.r3, let A = s["A"], let K = s["K"], let H = s["H"], let S = s["S"], let hd = s["hd"], let E = s["E"], let T = s["T"] else { return nil }
        let cx = 120.0, fault = form == .fault, fam = F.poseFamily[n] ?? ""
        func fold(_ h: Figures.V, _ kn: Figures.V, _ an: Figures.V) -> Double { min(1, max(0, (1 - F.len(h, an) / (F.len(h, kn) + F.len(kn, an))) / 0.4)) }
        let d = fold(H, K, A), cave = fault && fam != "push" ? (f.lunge ? 15 : 22) * (0.25 + 0.75 * d) : 0
        var j = Figures.Joints(); j.fr = true
        let Hc = [cx, H[1]], Sc = [cx, S[1]]
        var AR = [cx + f.stance, A[1]], KR = [cx + f.stance + f.knee * d - cave, K[1]]
        var AL = [cx - f.stance, A[1]], KL = [cx - f.stance - f.knee * d + cave, K[1]]
        if f.lunge, let A2 = s["A2"], let K2 = s["K2"] {
            // The front leg on the right of the picture, the back leg behind on the left.
            AR = [cx + f.stance, A[1]]; KR = [cx + f.stance + 1 - cave * 0.9, K[1]]
            AL = [cx - f.stance, A2[1]]; KL = [cx - f.stance - 1, K2[1]]
        }
        // The arms: bent elbows sit out at the pose's width, straight ones between shoulder and hand.
        let reach = F.len(S, E) + F.len(E, T), bent = reach > 0 ? min(1, max(0, (1 - F.len(S, T) / reach) / 0.3)) : 0
        let ex = (22 + f.grip) / 2 + (f.elbow - (22 + f.grip) / 2) * bent
        var SL = [cx - 22, S[1]], SR = [cx + 22, S[1]], EL = [cx - ex, E[1]], ER = [cx + ex, E[1]], TL = [cx - f.grip, T[1]], TR = [cx + f.grip, T[1]]
        var head = [cx, hd[1]]
        if fault && fam == "push" {
            // A press pushed up crooked: the trunk leans, one elbow flares and its hand lags.
            let w = 0.5 + 0.5 * k
            for q in [0, 1, 2, 3, 4, 5, 6] {
                let c = [SL, SR, EL, ER, TL, TR, head][q], t = F.turn(c, Hc, 7 * w)
                switch q { case 0: SL = t; case 1: SR = t; case 2: EL = t; case 3: ER = t; case 4: TL = t; case 5: TR = t; default: head = t }
            }
            ER = [ER[0] + 7 * w, ER[1] + 3 * w]; TR = [TR[0] + 3 * w, TR[1] + 10 * w]; TL = [TL[0], TL[1] - 2 * w]
        }
        let ScF = [(SL[0] + SR[0]) / 2, (SL[1] + SR[1]) / 2]
        let Tm = [(TL[0] + TR[0]) / 2, (TL[1] + TR[1]) / 2]
        if f.centre { j["W"] = nil }
        let pairs: [(String, Figures.V)] = [("Hc", Hc), ("Sc", fault && fam == "push" ? ScF : Sc), ("hd", head), ("SL", SL), ("SR", SR), ("HL", [cx - 10, H[1]]), ("HR", [cx + 10, H[1]]),
                                            ("AL", AL), ("AR", AR), ("KL", KL), ("KR", KR), ("EL", EL), ("ER", ER), ("TL", TL), ("TR", TR),
                                            ("A", AR), ("K", KR), ("H", Hc), ("S", fault && fam == "push" ? ScF : Sc), ("T", f.centre ? Tm : TR), ("E", ER), ("toe", AR)]
        for (name, v) in pairs { j[name] = v }
        return j
    }
    /// The implement as the front view draws it.
    func frontImplement(_ id: String, _ a: Figures.Arc) -> String? {
        switch implement(id, a) {
        case "bar": return F.fronts[poseName(id) ?? ""]?.behind == true ? "barB" : "barF"
        case "db": return "dbpair"
        case "dbv": return F.fronts[poseName(id) ?? ""]?.centre == true ? "dbv" : "dbpair"
        default: return nil
        }
    }
    /// The front view's box: the side view's size and floor height wherever the body fits it, so
    /// the two views sit alike on the screen; larger about the same middle when it does not.
    func frontFit(_ id: String, _ a: Figures.Arc) -> String {
        lock.lock(); if let v = frontFits[id] { lock.unlock(); return v }; lock.unlock()
        var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
        let bar = (frontImplement(id, a) ?? "").hasPrefix("bar")
        for form in Figures.Form.allCases {
            for i in 0...10 {
                guard let j = frontJoints(id, a, Double(i) / 10, form) else { continue }
                for n in Self.fitNames { if let q = j[n] { x0 = min(x0, q[0]); x1 = max(x1, q[0]); y0 = min(y0, q[1]); y1 = max(y1, q[1]) } }
                if bar, let TL = j["TL"], let TR = j["TR"] { x0 = min(x0, 120 - 58); x1 = max(x1, 120 + 58); y0 = min(y0, min(TL[1], TR[1]) - 10) }
            }
        }
        y1 = max(y1, 272); x0 -= 11; x1 += 11; y0 -= 12
        let side = Self.rect(fit(id, a)) ?? CGRect(x: 0, y: 0, width: 280, height: 280)
        let half = max(120 - x0, x1 - 120)
        var sz = max(Double(side.width), half * 2), cy = Double(side.midY)
        if y0 < cy - sz / 2 || y1 > cy + sz / 2 { sz = max(sz, y1 - y0); cy = y0 + (y1 - y0) / 2; if cy + sz / 2 < 272 { cy = 272 - sz / 2 } }
        let v = [F.fixed(120 - sz / 2, 0), F.fixed(cy - sz / 2, 0), F.fixed(sz, 0), F.fixed(sz, 0)].joined(separator: " ")
        lock.lock(); frontFits[id] = v; lock.unlock()
        return v
    }

    // MARK: the drawing, the points on it

    /// The joints of a view and form at k, the arc and implement they are drawn with, and their box.
    func placed(_ id: String, _ k: Double, _ view: Figures.View, _ form: Figures.Form) -> (j: Figures.Joints, a: Figures.Arc, eq: String?, box: String, joint: Figures.Joint)? {
        guard let a = drawn(id) else { return nil }
        if view == .front {
            guard hasFront(id), let j = frontJoints(id, a, k, form) else { return nil }
            var fa = a; fa.boxes = []; fa.pads = []; fa.plat = false; fa.eq = nil
            return (j, fa, frontImplement(id, a), frontFit(id, a), F.faultJoint(family: family(of: id) ?? "", view: .front))
        }
        if form == .fault {
            let (j, joint) = fault(id, a, k, gain: faultGain(id, a))
            return (j, a, implement(id, a), fit(id, a), joint)
        }
        return (F.joints(poseAt(a, k), a.ep), a, implement(id, a), fit(id, a), F.faultJoint(family: family(of: id) ?? "", view: .side))
    }

    /// The figure k of the way through its move, seen from the side or the front, done right or
    /// with its common fault. The side view of the right form is the web's drawing, unchanged.
    /// Nil when the id has no figure, or no front view (`hasFront`).
    public func svg(_ id: String, _ k: Double, sm: Bool = false, lite: Bool = false, uid: String = "x", view: Figures.View, form: Figures.Form = .right) -> SVGNode? {
        if view == .side && form == .right { return svg(id, k, sm: sm, lite: lite, uid: uid) }
        guard let p = placed(id, k, view, form) else { return nil }
        return draw(id, p.a, p.j, k, sm: sm, lite: lite, uid: uid, eq: p.eq, viewBox: p.box)
    }

    /// The joint this figure's fault pose exaggerates in a view: the one to ring.
    public func faultJoint(_ id: String, view: Figures.View) -> Figures.Joint? {
        guard let a = drawn(id) else { return nil }
        if view == .front { return hasFront(id) ? F.faultJoint(family: family(of: id) ?? "", view: .front) : nil }
        return fault(id, a, 1, gain: faultGain(id, a)).1
    }

    /// Where a joint is, in the figure's own viewBox units, at k (for the ring, the callouts and
    /// the guides). The front view answers for the limb on the right of the picture (in a lunge,
    /// the front leg). `.bar` is the middle of whatever is held; `.back` the middle of the trunk
    /// (the top of the curve when the back is rounded).
    public func point(_ id: String, _ joint: Figures.Joint, k: Double, view: Figures.View = .side, form: Figures.Form = .right) -> CGPoint? {
        guard let p = placed(id, k, view, form) else { return nil }
        return Self.point(p.j, joint, p.eq)
    }
    static func point(_ j: Figures.Joints, _ joint: Figures.Joint, _ eq: String?) -> CGPoint? {
        func at(_ n: String) -> Figures.V? { j[n] }
        let hip = at("H") ?? at("Hc"), sh = at("S") ?? at("Sc")
        var q: Figures.V?
        switch joint {
        case .head: q = at("hd")
        case .neck: if let s = sh, let h = at("hd") { q = F.mid(s, h, 0.4) }
        case .shoulder: q = j.fr || j.r3 ? (at("SR") ?? sh) : sh
        case .elbow: q = at("E")
        case .wrist: q = at("T")
        case .hand: q = at("W") ?? at("T")
        case .hip: q = hip
        case .knee: q = at("K")
        case .ankle: q = at("A")
        case .foot: if let a = at("A"), let t = at("toe") { q = F.mid(a, t, 0.5) }
        case .back: if let m = at("M"), !j.fr { q = m } else if let h = hip, let s = sh { q = F.mid(h, s, 0.55) }
        case .bar:
            guard let t = at("W") ?? at("T") else { break }
            switch eq {
            case "bar": q = [t[0], t[1] - 5]
            case "plate": q = [t[0], t[1] - 3]
            case "barF", "barB", "dbpair": if let l = at("TL"), let r = at("TR") { q = [(l[0] + r[0]) / 2, (l[1] + r[1]) / 2 - (eq == "dbpair" ? 0 : 5)] }
            default: q = t
            }
        }
        guard let q, q[0].isFinite, q[1].isFinite else { return nil }
        return CGPoint(x: q[0], y: q[1])
    }

    /// The figure's viewBox (x, y, w, h) for a view. Both forms are drawn in the same box.
    public func box(_ id: String, view: Figures.View = .side) -> CGRect? {
        guard let a = drawn(id) else { return nil }
        if view == .front { return hasFront(id) ? Self.rect(frontFit(id, a)) : nil }
        return Self.rect(fit(id, a))
    }

    static let weights: Set<String> = ["bar", "plate", "db", "dbv", "kb", "ball"]
    /// Guide lines for the view's look-for, each from one point to another, to be drawn dashed in
    /// red. Side: the upright line over the middle of the foot, from the floor to the height of
    /// what is held (the weight sits on it while it stays over the foot, and leaves it when it
    /// drifts; nothing for a figure that holds no weight). Front: each knee to its own foot.
    public func guides(_ id: String, k: Double, view: Figures.View = .side, form: Figures.Form = .right) -> [(CGPoint, CGPoint)] {
        guard let p = placed(id, k, view, form) else { return [] }
        if view == .front {
            var o: [(CGPoint, CGPoint)] = []
            // In a lunge only the front leg has a line to keep to.
            let one = F.fronts[poseName(id) ?? ""]?.lunge == true
            for s in one ? ["R"] : ["L", "R"] { if let kn = p.j["K" + s], let an = p.j["A" + s] { o.append((CGPoint(x: kn[0], y: kn[1]), CGPoint(x: an[0], y: an[1] + 6))) } }
            return o
        }
        // Only for a body standing on both feet under the weight.
        guard Self.weights.contains(p.eq ?? ""), !p.j.fr, !p.j.r3, p.j["A2"] == nil, let A = p.j["A"], A[1] >= 250, let H = p.j["H"], H[1] < A[1] - 40,
              p.a.pads.isEmpty, let b = Self.point(p.j, .bar, p.eq), let f = Self.point(p.j, .foot, p.eq) else { return [] }
        return [(CGPoint(x: f.x, y: min(b.y, f.y) - 14), CGPoint(x: f.x, y: max(f.y, 266)))]
    }
}
