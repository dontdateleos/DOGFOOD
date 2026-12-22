import XCTest
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import AppCore

/* The figures' fault forms and front views (FigureForms.swift). */
final class FigureFormsTests: XCTestCase {
    static let t = FiguresTests.tables

    /// Not a test: with FIG_DUMP set to a folder, writes the drawings the contact sheets are made
    /// of (tools/figure-sheets.mjs lays them out and takes the pictures).
    func testDumpForSheets() throws {
        guard let dir = ProcessInfo.processInfo.environment["FIG_DUMP"] else { return }
        let t = Self.t
        var rows: [String] = []
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        var n = 0
        func add(_ sheet: String, _ label: String, _ id: String, _ k: Double, _ view: Figures.View, _ form: Figures.Form) {
            n += 1
            guard let node = t.svg(id, k, uid: "u\(n)", view: view, form: form) else { return }
            var marks: [String] = []
            if form == .fault, let jn = t.faultJoint(id, view: view), let p = t.point(id, jn, k: k, view: view, form: form) { marks.append("ring \(p.x) \(p.y)") }
            for g in t.guides(id, k: k, view: view, form: form) where sheet != "all" { marks.append("line \(g.0.x) \(g.0.y) \(g.1.x) \(g.1.y)") }
            rows.append("{\"sheet\":\"\(sheet)\",\"label\":\"\(esc(label))\",\"marks\":\"\(marks.joined(separator: ";"))\",\"svg\":\"\(esc(node.text))\"}")
        }
        let fam = ["back_squat", "deadlift", "bench_press", "overhead_press", "barbell_row", "pull_up", "walking_lunge", "bicep_curl", "d_plank", "farmers_carry", "box_jump"]
        for id in fam { for form in Figures.Form.allCases { for k in [0, 0.5, 1.0] { add("fault", "\(id) \(t.family(of: id) ?? "") \(form.rawValue) k=\(k)", id, k, .side, form) } } }
        for id in ["back_squat", "deadlift", "rdl", "walking_lunge", "overhead_press", "goblet_squat"] {
            for view in Figures.View.allCases { for k in [0, 0.5, 1.0] { add("front", "\(id) \(view.rawValue) k=\(k)", id, k, view, .right) } }
            for k in [0, 0.5, 1.0] { add("frontfault", "\(id) front fault k=\(k)", id, k, .front, .fault) }
        }
        for id in t.ids where t.hasFront(id) { for k in [0, 1.0] { add("fronts", "\(id) k=\(k)", id, k, .front, .right) }; add("fronts", "\(id) fault", id, 1, .front, .fault) }
        var seen = Set<String>()
        for id in t.ids {
            guard let pn = t.poseName(id), seen.insert(pn + "|" + (t.implement(id, t.entry(id)!) ?? "")).inserted else { continue }
            add("all", "\(id) \(t.family(of: id) ?? "") right", id, 1, .side, .right)
            add("all", "\(id) fault k=1", id, 1, .side, .fault)
            add("all", "\(id) fault k=0", id, 0, .side, .fault)
        }
        try ("[" + rows.joined(separator: ",\n") + "]").write(toFile: dir + "/figs.json", atomically: true, encoding: .utf8)
    }

    /// The side view of the right form is the old call's drawing, whichever way it is asked for.
    func testDefaultsAreTheOldDrawing() {
        let t = Self.t
        for id in ["back_squat", "deadlift", "bench_press", "walking_lunge", "lateral_raise", "sprint_acceleration", "pull_up", "d_plank", "cossack_squat", "box_jump"] {
            for k in [0, 0.25, 0.5, 0.8, 1.0] {
                for sm in [false, true] {
                    let old = t.svg(id, k, sm: sm, lite: sm)
                    XCTAssertNotNil(old, id)
                    XCTAssertEqual(t.svg(id, k, sm: sm, lite: sm, view: .side, form: .right), old, "\(id) \(k)")
                    XCTAssertEqual(t.svg(id, k, sm: sm, lite: sm, view: .side), old, "\(id) \(k)")
                }
            }
        }
        XCTAssertNil(t.svg("not_a_lift", 1, view: .side, form: .fault))
        XCTAssertNil(t.svg("bench_press", 1, view: .front))
        XCTAssertNil(t.point("not_a_lift", .knee, k: 1))
        XCTAssertNil(t.box("bench_press", view: .front))
    }

    /// Every figure has a fault that can be told from the right form, drawn in the same box.
    func testEveryFigureHasAFault() {
        let t = Self.t
        var same: [String] = [], noJoint: [String] = []
        for id in t.ids {
            guard let right = t.svg(id, 1), let fault = t.svg(id, 1, view: .side, form: .fault) else { XCTFail(id); continue }
            if right == fault { same.append(id) }
            XCTAssertEqual(right.attr("viewBox"), fault.attr("viewBox"), id)
            XCTAssertTrue(Figures.families.contains(t.family(of: id) ?? ""), id)
            // The joint to ring is on the figure, and it is one the fault has moved or bent at.
            guard let jn = t.faultJoint(id, view: .side), let p = t.point(id, jn, k: 1, view: .side, form: .fault), let box = t.box(id) else { noJoint.append(id); continue }
            XCTAssertTrue(p.x.isFinite && p.y.isFinite && box.insetBy(dx: -2, dy: -2).contains(p), "\(id) \(jn) \(p) \(box)")
        }
        XCTAssertEqual(same, [])
        XCTAssertEqual(noJoint, [])
    }

    /// The fault joint of each family, and that the figures of the main lifts show it.
    func testFaultJoints() {
        let t = Self.t
        let side: [String: Figures.Joint] = ["squat": .back, "hinge": .back, "push": .elbow, "pull": .back, "lunge": .knee, "isolation": .elbow, "core": .back, "carry": .back, "power": .knee]
        for f in Figures.families { XCTAssertEqual(Figures.faultJoint(family: f, view: .side), side[f], f) }
        for f in ["squat", "hinge", "lunge"] { XCTAssertEqual(Figures.faultJoint(family: f, view: .front), .knee) }
        XCTAssertEqual(Figures.faultJoint(family: "push", view: .front), .elbow)
        for (id, fam, jn) in [("back_squat", "squat", Figures.Joint.back), ("goblet_squat", "squat", .back), ("deadlift", "hinge", .back), ("rdl", "hinge", .back),
                              ("bench_press", "push", .elbow), ("overhead_press", "push", .bar), ("barbell_row", "pull", .back), ("pull_up", "pull", .hip),
                              ("walking_lunge", "lunge", .knee), ("bicep_curl", "isolation", .elbow), ("d_plank", "core", .back), ("farmers_carry", "carry", .back), ("box_jump", "power", .knee)] {
            XCTAssertEqual(t.family(of: id), fam, id)
            XCTAssertEqual(t.faultJoint(id, view: .side), jn, id)
        }
        // What each fault does, in numbers: the squat's shoulders further forward and its heel up,
        // the deadlift's back bent in the middle, the lunge's knee past its toes.
        func pt(_ id: String, _ j: Figures.Joint, _ k: Double, _ f: Figures.Form) -> CGPoint { t.point(id, j, k: k, view: .side, form: f)! }
        XCTAssertGreaterThan(pt("back_squat", .shoulder, 1, .fault).x, pt("back_squat", .shoulder, 1, .right).x + 12)
        XCTAssertLessThan(pt("back_squat", .ankle, 1, .fault).y, pt("back_squat", .ankle, 1, .right).y - 4)
        XCTAssertGreaterThan(pt("deadlift", .shoulder, 0, .fault).y, pt("deadlift", .shoulder, 0, .right).y + 8)
        XCTAssertGreaterThan(pt("walking_lunge", .knee, 1, .fault).x, pt("walking_lunge", .foot, 1, .fault).x + 8)
        XCTAssertLessThan(pt("walking_lunge", .knee, 1, .right).x, pt("walking_lunge", .foot, 1, .right).x + 4)
        XCTAssertGreaterThan(pt("overhead_press", .bar, 1, .fault).x, pt("overhead_press", .bar, 1, .right).x + 6)
    }

    /// A fault keeps the feet where they stand: a foot on the floor in the right form keeps its
    /// toes there (the heel may lift), and no joint goes through the floor.
    func testFaultKeepsTheFeetDown() {
        let t = Self.t
        var bad: [String] = []
        for id in t.ids {
            guard let a = t.entry(id) else { continue }
            for k in [0, 0.5, 1.0] {
                let r = Figures.joints(t.poseAt(a, k), a.ep), f = t.fault(id, a, k, gain: t.faultGain(id, a)).0
                for n in ["toe", "toe2", "AL", "AR", "toeL", "toeR"] {
                    guard let q = r[n], let q2 = f[n], q[1] >= 255 else { continue }
                    if abs(q2[1] - q[1]) > 1 { bad.append("\(id) \(n) k=\(k): \(q[1]) -> \(q2[1])") }
                }
                for (n, q) in f.p where q[1] > max(266.01, (r[n]?[1] ?? 0) + 0.01) { bad.append("\(id) \(n) under the floor at k=\(k)") }
                for (n, q) in f.p where !(q[0].isFinite && q[1].isFinite) { bad.append("\(id) \(n) not a number") }
            }
        }
        XCTAssertEqual(bad, [])
    }

    /// A fault bends no limb the wrong way and pulls none apart: every limb keeps its length.
    func testFaultKeepsTheLimbs() {
        let t = Self.t
        var bad: [String] = []
        for id in t.ids {
            guard let a = t.entry(id) else { continue }
            for k in [0, 0.5, 1.0] {
                let r = Figures.joints(t.poseAt(a, k), a.ep), f = t.fault(id, a, k, gain: t.faultGain(id, a)).0
                // (A flared elbow on a bench is seen shortened: the one limb allowed to look shorter.)
                if !Figures.Tables.limbsKept(r, f, flared: t.faultJoint(id, view: .side) == .elbow && t.family(of: id) == "push") { bad.append("\(id) k=\(k)") }
            }
        }
        XCTAssertEqual(bad, [])
    }

    /// Front views: squats, deadlifts and hinges, lunges and standing presses, and nothing else.
    func testFrontViews() {
        let t = Self.t
        let fronts = t.ids.filter { t.hasFront($0) }
        XCTAssertEqual(Set(fronts.map { t.family(of: $0)! }), ["squat", "hinge", "lunge", "push"])
        for id in ["back_squat", "front_squat", "goblet_squat", "box_squat", "deadlift", "trap_bar_deadlift", "rdl", "good_morning", "walking_lunge", "bulgarian_split_squat",
                   "overhead_press", "dumbbell_shoulder_press", "push_press"] { XCTAssertTrue(t.hasFront(id), id) }
        for id in ["bench_press", "barbell_row", "pull_up", "bicep_curl", "farmers_carry", "box_jump", "leg_press", "hack_squat", "kettlebell_swing", "hip_thrust",
                   "lateral_raise", "cossack_squat", "dip", "incline_press", "not_a_lift"] { XCTAssertFalse(t.hasFront(id), id) }
        for id in fronts {
            // Every front view stands upright on the floor: nothing lying, hanging or on a machine.
            let a = t.entry(id)!
            XCTAssertTrue(a.pads.isEmpty || t.poseName(id) == "bss", id)
            guard let box = t.box(id, view: .front), let side = t.box(id) else { XCTFail(id); continue }
            XCTAssertGreaterThanOrEqual(box.width, side.width, id)     // never drawn larger than the side view
            XCTAssertEqual(box.midX, 120, accuracy: 0.6, id)
            for form in Figures.Form.allCases {
                for k in [0, 0.5, 1.0] {
                    let node = t.svg(id, k, view: .front, form: form)
                    XCTAssertNotNil(node, id)
                    XCTAssertEqual(node?.attr("viewBox").flatMap(Figures.Tables.rect), box, id)
                    // One body seen twice: each joint is as high as the side figure has it.
                    if form == .right {
                        for jn in [Figures.Joint.hip, .knee, .ankle, .head, .wrist] {
                            XCTAssertEqual(t.point(id, jn, k: k, view: .front)!.y, t.point(id, jn, k: k)!.y, accuracy: 0.001, "\(id) \(jn)")
                        }
                    }
                    for jn in Figures.Joint.allCases {
                        guard let p = t.point(id, jn, k: k, view: .front, form: form) else { XCTFail("\(id) \(jn)"); continue }
                        XCTAssertTrue(box.insetBy(dx: 4, dy: 4).contains(p), "\(id) \(jn) \(p)")
                    }
                    let g = t.guides(id, k: k, view: .front, form: form)
                    XCTAssertEqual(g.count, t.family(of: id) == "lunge" ? 1 : 2, id)
                    for (p, q) in g { XCTAssertTrue(box.contains(p) && box.contains(q), id); XCTAssertGreaterThan(q.y, p.y) }
                }
            }
            XCTAssertNotEqual(t.svg(id, 1, view: .front, form: .fault), t.svg(id, 1, view: .front), id)
        }
        // Knees caving in: the knees come inside the feet. Right: over them, or just outside.
        let kr = t.guides("back_squat", k: 1, view: .front), kf = t.guides("back_squat", k: 1, view: .front, form: .fault)
        XCTAssertGreaterThanOrEqual(kr[1].0.x, kr[1].1.x)
        XCTAssertLessThan(kf[1].0.x, kf[1].1.x - 8)
        XCTAssertGreaterThan(kf[0].0.x, kf[0].1.x + 8)
    }

    /// Points and guides sit on the drawn figure, in its own box.
    func testPointsAndGuides() {
        let t = Self.t
        for id in t.ids {
            guard let box = t.box(id) else { XCTFail(id); continue }
            XCTAssertEqual(t.svg(id, 0)?.attr("viewBox").flatMap(Figures.Tables.rect), box)
            for form in Figures.Form.allCases {
                for k in [0, 0.5, 1.0] {
                    var used: [Figures.Joint] = [.bar, .foot, .knee]
                    if let fj = t.faultJoint(id, view: .side) { used.append(fj) }
                    for jn in used {
                        guard let p = t.point(id, jn, k: k, view: .side, form: form) else { XCTFail("\(id) \(jn)"); continue }
                        XCTAssertTrue(box.insetBy(dx: -3, dy: -3).contains(p), "\(id) \(jn) \(form) k=\(k) \(p) \(box)")
                    }
                    for (p, q) in t.guides(id, k: k, view: .side, form: form) {
                        XCTAssertEqual(p.x, q.x, id); XCTAssertGreaterThan(q.y, p.y, id)
                        XCTAssertTrue(box.insetBy(dx: -1, dy: -1).contains(q), id)
                    }
                }
            }
        }
        // The side guide: the upright line over the middle of the foot, for a standing lift with a weight.
        let g = t.guides("back_squat", k: 1)
        XCTAssertEqual(g.count, 1)
        XCTAssertEqual(g[0].0.x, t.point("back_squat", .foot, k: 1)!.x)
        XCTAssertLessThan(abs(t.point("back_squat", .bar, k: 1)!.x - g[0].0.x), 14)                                  // right: the bar on the line
        XCTAssertGreaterThan(t.point("back_squat", .bar, k: 1, form: .fault)!.x - g[0].0.x, 24)                        // fault: well in front of it
        for id in ["bench_press", "walking_lunge", "pull_up", "d_plank", "lateral_raise", "squat_jump"] { XCTAssertTrue(t.guides(id, k: 0.5).isEmpty, id) }
        for id in ["deadlift", "rdl", "overhead_press", "goblet_squat", "front_squat", "barbell_row", "bicep_curl"] { XCTAssertEqual(t.guides(id, k: 0.5).count, 1, id) }
        // All twelve joints answer for an ordinary side figure.
        for jn in Figures.Joint.allCases { XCTAssertNotNil(t.point("back_squat", jn, k: 0.5), "\(jn)") }
    }

    /// The loop's clock, as a screen asks it where the figure is.
    func testLoop() {
        XCTAssertEqual(Figures.loop(at: 0).k, 0)
        XCTAssertFalse(Figures.loop(at: 1).returning)
        XCTAssertEqual(Figures.loop(at: 3.4).k, 1)
        XCTAssertTrue(Figures.loop(at: 4).returning)
        XCTAssertEqual(Figures.loop(at: 3.4, speed: 0.5).k, Figures.k(at: 1.7), accuracy: 1e-12)
        XCTAssertFalse(Figures.loop(at: 6, speed: 0.5).returning)
        for k in [0.0, 0.1, 0.37, 0.5, 0.8, 1] {
            for back in [false, true] {
                let l = Figures.loop(at: Figures.time(forK: k, returning: back))
                XCTAssertEqual(l.k, k, accuracy: 1e-9)
                if k > 0 && k < 1 { XCTAssertEqual(l.returning, back) }
            }
        }
    }
}
