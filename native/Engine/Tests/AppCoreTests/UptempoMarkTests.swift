import XCTest
import Foundation
@testable import AppCore

/* Uptempo's mark and launch lockup, in every copy. The mark is the contour lines of
   tools/art/uptempo-contours.json: AppCore's UptempoMark against the JSON; the Shape the app and
   widget draw (native/Shared/ContourMarkShape.swift, written by tools/contour-mark.py), the current
   app's widget and the web app's <symbol> against the JSON point for point; tools/uptempo-mark.mjs
   reading the JSON; and LaunchMotion's lockup and CurtainArt's letters against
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
    static func json(_ path: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent(path))) as? [String: Any])
    }
    /// The JSON's lines: name, closed, and the centreline as flat x y numbers.
    static func contours() throws -> [(name: String, closed: Bool, d: String, xy: [Double])] {
        let lines = try XCTUnwrap(try json("tools/art/uptempo-contours.json")["lines"] as? [[String: Any]])
        return try lines.map { l in
            let d = try XCTUnwrap(l["d"] as? String)
            return (try XCTUnwrap(l["name"] as? String), try XCTUnwrap(l["closed"] as? Bool), d, numbers(d))
        }
    }

    func testTheJSONIsTheMark() throws {
        let j = try Self.json("tools/art/uptempo-contours.json")
        XCTAssertEqual(j["viewBox"] as? Double, UptempoMark.box)
        XCTAssertEqual(j["strokeWidth"] as? Double, UptempoMark.strokeWidth)
        let c = try Self.contours()
        XCTAssertEqual(c.map(\.name), UptempoMark.lineNames)
        XCTAssertEqual(c.map(\.closed), UptempoMark.closed)
        for l in c { XCTAssertEqual(l.d.hasSuffix("Z"), l.closed, l.name); XCTAssertEqual(l.xy.count % 2, 0) }
        // The ink's bounds: the centrelines' bounds grown by half the stroke.
        let xs = c.flatMap { l in stride(from: 0, to: l.xy.count, by: 2).map { l.xy[$0] } }
        let ys = c.flatMap { l in stride(from: 1, to: l.xy.count, by: 2).map { l.xy[$0] } }
        let h = UptempoMark.strokeWidth / 2, b = UptempoMark.inkBounds
        XCTAssertEqual(b.x, xs.min()! - h, accuracy: 0.05); XCTAssertEqual(b.y, ys.min()! - h, accuracy: 0.05)
        XCTAssertEqual(b.x + b.w, xs.max()! + h, accuracy: 0.1); XCTAssertEqual(b.y + b.h, ys.max()! + h, accuracy: 0.1)
        // Inner to outer: each ring sits inside the next line's bounds; the top arc is above the inner ring.
        func box(_ l: [Double]) -> (Double, Double, Double, Double) {
            let x = stride(from: 0, to: l.count, by: 2).map { l[$0] }, y = stride(from: 1, to: l.count, by: 2).map { l[$0] }
            return (x.min()!, y.min()!, x.max()!, y.max()!)
        }
        let bx = c.map { box($0.xy) }
        for i in 0..<2 {
            XCTAssertGreaterThan(bx[i].0, bx[i + 1].0); XCTAssertGreaterThan(bx[i].1, bx[i + 1].1)
            XCTAssertLessThan(bx[i].3, bx[i + 1].3)
        }
        XCTAssertLessThan(bx[3].1, bx[0].1)
        XCTAssertEqual([UptempoMark.volt, UptempoMark.ink, UptempoMark.cream], [0xD8FA36, 0x0A0A0A, 0xF3F0E8])
    }

    /// The mark in the app and widgets is the icon's: tiles 318 wide in a 660 square, from 182 to 842.
    func testTheTilesAreTheIcons() throws {
        let sw = try Self.text("native/Shared/TileMarkShape.swift"), svg = try Self.text("tools/art/uptempo-icon.svg")
        XCTAssertTrue(sw.contains("static let tileSide = 318.0 / 660.0"))
        XCTAssertTrue(svg.contains("<rect x=\"524\" y=\"182\" width=\"318\" height=\"318\"/>"))
        XCTAssertTrue(svg.contains("M842 842H524A318 318 0 0 1 842 524Z"))
        XCTAssertFalse(try Self.text("native/Widget/DogfoodWidget.swift").contains("ContourMarkShape"))
    }

    func testTheShapeIsTheJSON() throws {
        let sw = try Self.text("native/Shared/ContourMarkShape.swift")
        let c = try Self.contours()
        // Point for point, in order.
        let pts = try Self.groups(#"\n        "([-0-9. ]+)""#, sw).map { Self.numbers($0[0]) }
        XCTAssertEqual(pts, c.map(\.xy))
        let b = UptempoMark.inkBounds
        func n(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
        XCTAssertTrue(sw.contains("static let inkBounds = CGRect(x: \(n(b.x)), y: \(n(b.y)), width: \(n(b.w)), height: \(n(b.h)))"))
        XCTAssertTrue(sw.contains("static let strokeWidth: CGFloat = \(n(UptempoMark.strokeWidth))"))
        XCTAssertTrue(sw.contains("static let names = [" + UptempoMark.lineNames.map { "\"\($0)\"" }.joined(separator: ", ") + "]"))
        XCTAssertTrue(sw.contains("static let closed = [" + UptempoMark.closed.map { $0 ? "true" : "false" }.joined(separator: ", ") + "]"))
        XCTAssertTrue(sw.contains("var minimumLineWidth: CGFloat = \(UptempoMark.minimumLineWidth)"))
        // The web app's one copy, its <symbol>, has the JSON's paths verbatim.
        let html = try Self.text("index.html")
        XCTAssertTrue(html.contains("<symbol id=\"upt-mark\" viewBox=\"\(n(b.x)) \(n(b.y)) \(n(b.w)) \(n(b.h))\">"))
        for l in c { XCTAssertTrue(html.contains("<path class=\"upt-\(l.name)\" d=\"\(l.d)\"/>"), l.name) }
        // The old three-leaf mark is gone from every copy.
        XCTAssertFalse(html.contains("skewX(-34)"))
        // The JS the launch images draw from reads the JSON.
        let js = try Self.text("tools/uptempo-mark.mjs")
        XCTAssertTrue(js.contains("./art/uptempo-contours.json"))
        XCTAssertTrue(js.contains("VOLT = '#D8FA36', INK = '#0A0A0A', CREAM = '#F3F0E8'"))
    }

    func testTheLineWeightHoldsAtSmallSizes() {
        // The header's 24 pt mark would draw the lines 1 pt wide: held at 1.4.
        XCTAssertEqual(UptempoMark.lineWidth(markHeight: 24), 1.4)
        // The launch mark (492.8 of the lockup's units, on a 390 pt phone 108 pt tall) keeps the drawing's own.
        let launch = 492.8 * LaunchMotion.lockupWidth(screenW: 390) / LaunchMotion.lockupW
        XCTAssertEqual(UptempoMark.lineWidth(markHeight: launch), 34 * launch / 812.4, accuracy: 1e-9)
        XCTAssertGreaterThan(UptempoMark.lineWidth(markHeight: launch), 2.5)
    }

    func testTheLockupMatchesTheLaunchImage() throws {
        let json = try Self.json("tools/art/uptempo-word.json")
        XCTAssertEqual(json["w"] as? Double, LaunchMotion.lockupW)
        XCTAssertEqual(json["h"] as? Double, LaunchMotion.lockupH)
        let m = try XCTUnwrap(json["mark"] as? [String: Double])
        let mb = LaunchMotion.markBox
        XCTAssertEqual([m["x"], m["y"], m["w"], m["h"]], [mb.x, mb.y, mb.w, mb.h])
        XCTAssertEqual(json["stroke"] as? Double, LaunchMotion.markStroke)
        // The mark reads as big as the name: 1.7 times the old mark (289.8 tall), a touch heavier than the icon.
        XCTAssertEqual(mb.h / 289.8, 1.7, accuracy: 0.01)
        XCTAssertGreaterThan(LaunchMotion.markStroke, UptempoMark.strokeWidth)
        // The heavier stroke's extra half-width stays inside the lockup, and the caps sit below the mark.
        let pad = (LaunchMotion.markStroke - UptempoMark.strokeWidth) / 2 * mb.w / UptempoMark.inkBounds.w
        XCTAssertGreaterThanOrEqual(mb.y, pad - 0.05)
        let baseline = try XCTUnwrap(json["baseline"] as? Double)
        XCTAssertGreaterThan(baseline - 179.7 - (mb.y + mb.h + pad), 60)
        // The mark box keeps the ink's shape, and is centred over the name.
        XCTAssertEqual(mb.h, mb.w * UptempoMark.inkBounds.h / UptempoMark.inkBounds.w, accuracy: 0.1)
        XCTAssertEqual(mb.x + mb.w / 2, LaunchMotion.lockupW / 2, accuracy: 0.05)
        let launch = try Self.text("tools/build-launch.mjs")
        XCTAssertTrue(launch.contains("const FRAC = \(LaunchMotion.unitsShare), LIFT = \(LaunchMotion.lift);"))
        // CurtainArt's letters are the JSON's, in order.
        let letters = try XCTUnwrap(json["letters"] as? [String])
        XCTAssertEqual(letters.count, 7)
        let art = try Self.text("native/App/CurtainArt.swift")
        XCTAssertEqual(try Self.groups(#""(M[^"]+)""#, art).map { $0[0] }, letters)
        // The web curtain draws the same letters, the mark in the same box, on the same beats.
        let html = try Self.text("index.html")
        XCTAssertTrue(html.contains("const LW = \(LaunchMotion.lockupW), LH = \(LaunchMotion.lockupH);"))
        XCTAssertTrue(html.contains("const MB = [\(mb.x), \(mb.y), \(mb.w), \(mb.h)];"))
        XCTAssertTrue(html.contains("const MS = \(Int(LaunchMotion.markStroke));"))
        XCTAssertTrue(html.contains("stroke-width=\"${MS}\""))
        let gaps = LaunchMotion.beatGapsMs.map { String(Int($0)) }.joined(separator: ", ")
        XCTAssertTrue(html.contains("const GAPS = [\(gaps)], BEAT = [\(Int(LaunchMotion.firstBeatMs))];"))
        // (The web curtain still redraws the whole mark; the Swift one draws it in, since 2026.12.21.)
        XCTAssertTrue(html.contains(letters[0]) && html.contains(letters[6]))
        // On an iPhone 14 (390 wide) the lockup is 225.65 pt across.
        XCTAssertEqual(LaunchMotion.lockupWidth(screenW: 390), 390 * 0.56 * 1.0332, accuracy: 1e-9)
    }
}
