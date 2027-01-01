import XCTest
import Foundation
@testable import AppCore

/* The exercise figures drawn with the body (Body/): both bodies load, every figure draws, stands on the floor
   and keeps hold of what it lifts, from every side the app shows. */
final class BodyFigureTests: XCTestCase {
    static let t = FiguresTests.tables
    static let bodies = ["male", "female"].map { who in
        try! BodyMesh(Data(contentsOf: TrainTests.root.appendingPathComponent("native/App/Resources/Body/body-\(who).bin")))
    }
    /// One figure for each pose, so the whole library is covered without drawing a pose twice.
    static let ids: [String] = { var seen = Set<String>(); return t.ids.filter { seen.insert(t.poseName($0) ?? $0).inserted } }()

    func testBodiesLoad() {
        for b in Self.bodies {
            guard let b else { return XCTFail("a body did not load") }
            XCTAssertGreaterThan(b.rest.count, 5000)
        }
        XCTAssertNil(BodyMesh(Data([1, 2, 3])))
        XCTAssertNil(BodyMesh(Data(repeating: 0, count: 400)))
    }

    func testEveryFigureHasABody() {
        for id in Self.t.ids {
            guard let box = Self.t.bodyBox(id) else { XCTFail("\(id) has no box"); continue }
            XCTAssertEqual(box.width, box.height, accuracy: 0.01, id)
            XCTAssert(box.width > 100 && box.width < 700, "\(id) \(box)")
            XCTAssertNotNil(Self.t.body(id, 1), id)
            if Self.t.hasFront(id) { XCTAssertNotNil(Self.t.body(id, 1, view: .front), id) }
        }
        XCTAssertNil(Self.t.body("no_such_figure", 1))
    }

    /// Nothing goes through the floor (a lying body presses into it a little), every point is a real number, and the body is all inside its picture.
    func testBodiesStayInTheirPicture() {
        var low: [String] = [], out: [String] = []
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: Self.ids.count) { n in
            let id = Self.ids[n]
            for k in [0, 0.5, 1.0] {
                guard let b = Self.t.body(id, k) else { continue }
                let p = Self.bodies[n % 2]!.bent(b.pose)
                var lowest = Float.infinity, inside = 0
                for q in p {
                    if !q.x.isFinite || !q.y.isFinite || !q.z.isFinite { lowest = -.infinity; break }
                    lowest = min(lowest, q.y)
                    if b.box.insetBy(dx: -4, dy: -4).contains(b.pose.seen(q)) { inside += 1 }
                }
                lock.lock()
                if lowest < Float(Figures.Tables.ground) - 10 { low.append("\(id) \(k) \(lowest)") }
                if inside < p.count * 98 / 100 { out.append("\(id) \(k) \(inside * 100 / p.count)%") }
                lock.unlock()
            }
        }
        XCTAssertEqual(low, []); XCTAssertEqual(out, [])
    }

    /// Bars and bells are in the hands the whole way.
    func testHandsKeepHold() {
        // Held by something else: the elbows, the hips, the forearms, the shoulders, the toes.
        let elsewhere: Set<String> = ["d_x_zercher", "d_x_belt_sq", "d_x_stir", "d_x_yoke", "d_x_tib_bar"]
        var bad: [String] = []
        for id in Self.ids where !elsewhere.contains(id) {
            for k in [0, 0.5, 1.0] {
                guard let b = Self.t.body(id, k), !b.gear.isEmpty else { continue }
                let hands = [b.pose.grip(0), b.pose.grip(1)]
                let near = b.gear.contains { g in
                    let d = g.b - g.a, l = max(1e-6, dot(d, d))
                    return (hands + [(hands[0] + hands[1]) / 2]).contains { h in length(g.a + d * max(0, min(1, dot(h - g.a, d) / l)) - h) < g.r + 4 }
                }
                if !near { bad.append("\(id) \(k)") }
            }
        }
        XCTAssertEqual(bad, [])
    }

    func testPictures() {
        for (i, id) in ["back_squat", "deadlift", "d_plank", "pull_up"].enumerated() {
            for small in [true, false] {
                guard let b = Self.t.body(id, 1) else { XCTFail(id); continue }
                let px = small ? 160 : 320
                let im = b.image(Self.bodies[i % 2]!, px: px, black: i > 1, small: small)
                XCTAssertEqual(im.rgba.count, px * px * 4)
                let covered = stride(from: 3, to: im.rgba.count, by: 4).filter { im.rgba[$0] > 200 }.count
                XCTAssert(covered > px * px / 50 && covered < px * px * 6 / 10, "\(id) covers \(covered)")
                // Premultiplied: no colour is brighter than the light it is seen by.
                var tooBright = 0
                for i in stride(from: 0, to: im.rgba.count, by: 4) {
                    let colour: UInt8 = max(im.rgba[i], im.rgba[i + 1], im.rgba[i + 2]), a: UInt8 = im.rgba[i + 3]
                    if a <= 253, colour > a + 2 { tooBright += 1 }
                }
                XCTAssertEqual(tooBright, 0, id)
            }
        }
    }

    /// The ring, the notes and the guides sit on the body, inside its picture.
    func testPointsAreOnTheBody() {
        var bad: [String] = []
        for id in Self.ids where Self.t.lib[id] != nil {
            for view in [Figures.View.side, .front] where view == .side || Self.t.hasFront(id) {
                guard let box = Self.t.bodyBox(id, view: view) else { continue }
                for j in Figures.Joint.allCases {
                    guard Self.t.point(id, j, k: 1, view: view, form: .right) != nil else { continue }
                    guard let p = Self.t.bodyPoint(id, j, k: 1, view: view) else { bad.append("\(id) \(j) none"); continue }
                    if !box.insetBy(dx: -6, dy: -6).contains(p) { bad.append("\(id) \(view) \(j) \(p)") }
                }
                XCTAssertEqual(Self.t.bodyGuides(id, k: 1, view: view).isEmpty, Self.t.guides(id, k: 1, view: view).isEmpty, id)
            }
        }
        XCTAssertEqual(bad, [])
    }
}
