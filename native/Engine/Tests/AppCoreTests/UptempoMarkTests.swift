import XCTest
import Foundation
@testable import AppCore

/* Uptempo's mark and launch lockup, in every copy: AppCore's UptempoMark against tools/uptempo-mark.mjs
   (the drawing the icons and launch images come from), the Shape the app and widget draw
   (native/Shared/UptempoMarkShape.swift) against AppCore, the leaves' bounds against the JS drawing
   rendered in Chromium, and LaunchMotion's lockup and CurtainArt's letters against
   tools/art/uptempo-word.json. */
final class UptempoMarkTests: XCTestCase {
    static let root = TrainTests.root
    static func text(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    /// Every match's capture groups.
    static func groups(_ pattern: String, _ s: String) throws -> [[String]] {
        try s.matches(of: Regex(pattern)).map { m in (1..<m.output.count).map { String(m.output[$0].substring ?? "") } }
    }
    static func numbers(_ s: String) -> [Double] {
        s.split(whereSeparator: { !"-0123456789.".contains($0) }).compactMap { Double($0) }
    }

    func testMatchesTheJSDrawing() throws {
        let js = try Self.text("tools/uptempo-mark.mjs")
        // leaf(127, 262, 118)…, in order
        let calls = try Self.groups(#"leaf\((\d+), (\d+), (\d+)\)"#, js).map { $0.map { Double($0)! } }
        XCTAssertEqual(calls, UptempoMark.leaves.map { [$0.cx, $0.cy, $0.h] })
        XCTAssertTrue(js.contains("const w = h * \(UptempoMark.widthRatio), r = h * \(UptempoMark.radiusRatio);"))
        XCTAssertTrue(js.contains("rotate(\(Int(UptempoMark.rotateDegrees))) skewX(\(Int(UptempoMark.skewXDegrees)))"))
        let v = UptempoMark.viewBox
        XCTAssertTrue(js.contains("MARK_VIEWBOX = { x: \(Int(v.x)), y: \(Int(v.y)), w: \(Int(v.w)), h: \(Int(v.h)) }"))
        XCTAssertTrue(js.contains("VOLT = '#D8FA36', INK = '#0A0A0A', CREAM = '#F3F0E8'"))
        XCTAssertEqual([UptempoMark.volt, UptempoMark.ink, UptempoMark.cream], [0xD8FA36, 0x0A0A0A, 0xF3F0E8])
    }

    func testTheShapeHasTheSameNumbers() throws {
        let sw = try Self.text("native/Shared/UptempoMarkShape.swift")
        let leaves = try XCTUnwrap(Self.groups(#"static let leaves[^=]*= \[(.*)\]"#, sw).first?.first)
        XCTAssertEqual(Self.numbers(leaves), UptempoMark.leaves.flatMap { [$0.cx, $0.cy, $0.h] })
        XCTAssertTrue(sw.contains("widthRatio: CGFloat = \(UptempoMark.widthRatio), radiusRatio: CGFloat = \(UptempoMark.radiusRatio)"))
        XCTAssertTrue(sw.contains("rotateDegrees: CGFloat = \(Int(UptempoMark.rotateDegrees)), skewXDegrees: CGFloat = \(Int(UptempoMark.skewXDegrees))"))
        XCTAssertTrue(sw.contains("CGRect(x: 22, y: 22, width: 706, height: 330)"))
    }

    /// Each leaf's ink, measured off the JS drawing rendered by Chromium at 5 px a unit (to ±0.2).
    func testBoundsMatchTheRenderedMark() {
        let rendered: [(Double, Double, Double, Double)] = [(54.2, 180.4, 199.8, 343.6), (246.8, 109.0, 427.0, 311.0), (475.0, 26.8, 695.0, 273.2)]
        for (l, want) in zip(UptempoMark.leaves, rendered) {
            let b = UptempoMark.bounds(l)
            XCTAssertEqual(b.minX, want.0, accuracy: 0.25); XCTAssertEqual(b.minY, want.1, accuracy: 0.25)
            XCTAssertEqual(b.maxX, want.2, accuracy: 0.25); XCTAssertEqual(b.maxY, want.3, accuracy: 0.25)
        }
        // Rising and growing, left to right.
        let b = UptempoMark.leaves.map(UptempoMark.bounds)
        XCTAssertLessThan(b[2].minY, b[1].minY); XCTAssertLessThan(b[1].minY, b[0].minY)
        XCTAssertGreaterThan(b[2].maxX - b[2].minX, b[1].maxX - b[1].minX)
    }

    func testTheLockupMatchesTheLaunchImage() throws {
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: Self.root.appendingPathComponent("tools/art/uptempo-word.json"))) as? [String: Any])
        XCTAssertEqual(json["w"] as? Double, LaunchMotion.lockupW)
        XCTAssertEqual(json["h"] as? Double, LaunchMotion.lockupH)
        let m = try XCTUnwrap(json["mark"] as? [String: Double])
        let mb = LaunchMotion.markBox
        XCTAssertEqual([m["x"], m["y"], m["w"], m["h"]], [mb.x, mb.y, mb.w, mb.h])
        // The mark box keeps the viewBox's shape.
        XCTAssertEqual(mb.h, mb.w * UptempoMark.viewBox.h / UptempoMark.viewBox.w, accuracy: 0.05)
        let launch = try Self.text("tools/build-launch.mjs")
        XCTAssertTrue(launch.contains("const FRAC = \(LaunchMotion.unitsShare), LIFT = \(LaunchMotion.lift);"))
        // CurtainArt's letters are the JSON's, in order.
        let letters = try XCTUnwrap(json["letters"] as? [String])
        XCTAssertEqual(letters.count, 7)
        let art = try Self.text("native/App/CurtainArt.swift")
        XCTAssertEqual(try Self.groups(#""(M[^"]+)""#, art).map { $0[0] }, letters)
        // The web curtain draws the same letters.
        let html = try Self.text("index.html")
        XCTAssertTrue(html.contains("const LW = \(LaunchMotion.lockupW), LH = \(LaunchMotion.lockupH);"))
        XCTAssertTrue(html.contains(letters[0]) && html.contains(letters[6]))
        // On an iPhone 14 (390 wide) the lockup is 225.65 pt across.
        XCTAssertEqual(LaunchMotion.lockupWidth(screenW: 390), 390 * 0.56 * 1.0332, accuracy: 1e-9)
        XCTAssertEqual((0..<3).map(LaunchMotion.leafSide), [-1, -1, 1])
        XCTAssertEqual((0..<7).map(LaunchMotion.letterSide), [-1, -1, -1, -1, 1, 1, 1])
    }
}
