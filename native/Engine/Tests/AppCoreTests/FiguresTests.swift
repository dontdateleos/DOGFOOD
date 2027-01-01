import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The exercise figures against spec/figures.json (tools/figures-dump.mjs): every figure's drawing,
   at the start, middle and end of its move, small and large, must be the web's SVG to the byte
   (compared by hash), and every name must get the figure the web gives it. */
final class FiguresTests: XCTestCase {
    static let tables = try! Figures.Tables(json: Data(contentsOf: TrainTests.root.appendingPathComponent("spec/figures.json")))

    func testEveryFigureDrawsAsTheWebDoes() {
        let t = Self.tables
        XCTAssertEqual(t.ids.count, 619)
        XCTAssertEqual(t.ks, [0, 0.5, 1])
        var bad: [String] = [], n = 0
        for id in t.ids {
            let want = t.hashes[id] ?? []
            var got: [String] = []
            for k in t.ks { got.append(Figures.Tables.hash(t.svg(id, k, sm: true, lite: true)?.text ?? "")) }
            for k in t.ks { got.append(Figures.Tables.hash(t.svg(id, k)?.text ?? "")) }
            for i in 0..<6 { n += 1; if i >= want.count || got[i] != want[i] { bad.append("\(id)#\(i)") } }
        }
        #if os(Linux)
        // Linux's libm rounds sin and cos as V8 does for every angle the figures use.
        XCTAssertEqual(bad, [], "\(bad.count) of \(n) drawings differ")
        #else
        // Apple's libm can round a last bit differently, which moves a tenth now and then.
        XCTAssertLessThanOrEqual(bad.count, n / 100, "\(bad.count) of \(n) drawings differ: \(bad.prefix(20))")
        #endif
    }

    func testNamesGetTheWebsFigure() {
        let t = Self.tables
        var bad: [String] = []
        for (name, want) in t.names where t.idFor(name) != want { bad.append(name) }
        XCTAssertEqual(bad, [])
        XCTAssertEqual(t.idFor("<b>Back Squat</b>"), "back_squat")
        XCTAssertEqual(t.idFor("Neck extension isometric"), "d_neck_iso_b")   // had none until 2026-12-26
        XCTAssertNil(t.idFor(""))
    }

    /// The part of its square a figure takes: inside it, standing on the floor.
    func testBodyFill() {
        let t = Self.tables
        for id in ["back_squat", "side_plank", "bench_press"] {
            let f = t.bodyFill(id)!
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 1, height: 1).contains(f), id); XCTAssertGreaterThan(max(f.width, f.height), 0.9, id)
        }
        XCTAssertGreaterThan(t.bodyFill("side_plank")!.width, t.bodyFill("side_plank")!.height)
        XCTAssertNil(t.bodyFill("not_a_lift"))
    }

    func testOneDrawing() {
        let t = Self.tables
        let s = t.svg("back_squat", 1)!.text
        XCTAssertTrue(s.hasPrefix("<svg viewBox=\"\(t.svg("back_squat", 0)!.attr("viewBox")!)\" preserveAspectRatio=\"xMidYMid meet\" aria-hidden=\"true\"><defs><clipPath id=\"pmxc\">"))
        XCTAssertNil(t.svg("not_a_lift", 1))
        XCTAssertEqual(Figures.fixed(0.25, 1), "0.3")
        XCTAssertEqual(Figures.fixed(-0.25, 1), "-0.3")
        XCTAssertEqual(Figures.fixed(-0.04, 1), "-0.0")
        XCTAssertEqual(Figures.fixed(2.5, 0), "3")
        XCTAssertEqual(Figures.fixed(1.45, 1), "1.4")   // 1.45 is a little under, as a double
        XCTAssertEqual(Figures.k(at: 0), 0)
        XCTAssertEqual(Figures.k(at: 3.4), 1)
        XCTAssertEqual(Figures.k(at: 1.7), 0.5, accuracy: 1e-12)
    }

    /// The sample day's log sheet: the rows' words are the ones the web asked a figure for.
    func testLogSheetFigures() {
        let t = Self.tables
        let today = Today(day: TrainTests.day, records: TrainTests.records, content: TrainTests.content)
        let d = today.warmupDay()
        let lines = Warmup.warmupLines(d, content: today.content.warmup) + Warmup.cooldownLines(d, content: today.content.warmup)
        XCTAssertFalse(lines.isEmpty)
        let asked = Set(t.names.map(\.0))
        for case let l? in lines { XCTAssertTrue(asked.contains(l), "the web never drew a row \"\(l)\"") }
        let s = LogSheet(today)
        XCTAssertEqual(s.warmupFigures(t).count, s.warmup?.drills.count ?? 0)
        XCTAssertEqual(s.cooldownFigures(t).count, s.cooldown?.drills.count ?? 0)
        // A row with no drawing leaves the others theirs.
        XCTAssertFalse((s.warmupFigures(t) + s.cooldownFigures(t)).compactMap { $0 }.isEmpty)
        XCTAssertEqual(LogSheet.liftFigure("Back Squat", t), "back_squat")
    }

    /// Rows the web left bare: a ramp-up shows its lift, a near name its own move, the rest nothing.
    func testWarmupRowWords() {
        let t = Self.tables
        for (line, id) in [("Ramp up on Back Squat: bar × 8, 60 × 5 — 3 min", "back_squat"),
                           ("Ramp up on Deadlift, to your working weight — 3 min", "deadlift"),
                           ("Standing quad stretch", "d_quad_stand"), ("quads 60-90s each leg", "d_quad_stand"),
                           ("Squat to a box, hold", "d_deepsq"), ("Wrist prep: rocks, palm lifts, fist rolls", "d_wrist_rock"),
                           ("Walk-out to plank", "d_inchworm"), ("Hollow hold", "d_hollow")] {
            XCTAssertEqual(LogSheet.rowFigure(line, t), id, line)
        }
        XCTAssertNil(LogSheet.rowFigure("Bear crawl, forward then back", t))
        XCTAssertNil(LogSheet.rowFigure("Ramp up on the first lift, to your working weight — 3 min", t))
    }
}
