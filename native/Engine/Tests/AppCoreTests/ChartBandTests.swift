import XCTest
@testable import AppCore
import Engine
import StoreCore

/// The band behind a chart's line: it must say the same as the word beside the number, and never hide the line.
final class ChartBandTests: XCTestCase {
    func inside(_ v: Double, _ b: ChartBand) -> Bool { v >= b.lo && v <= (b.hi ?? .infinity) }

    func testChargeIsGoodInsideAndOnlyInside() {
        for v in 0...100 { XCTAssertEqual(Standing.charge(Double(v), early: false)?.level == .good, inside(Double(v), .charge), "\(v)") }
    }

    func testHeartAgreesWithItsWord() {
        for usual in [48.0, 52, 52.5, 61] {
            let before = Array(repeating: usual, count: 9), b = ChartBand.heart(before: before)!
            for v in stride(from: b.lo, through: b.hi!, by: 1) { XCTAssertEqual(Standing.heart(v, before: before)?.word, "Normal", "\(v) against \(usual)") }
            XCTAssertEqual(Standing.heart(b.hi! + 1, before: before)?.word, "A bit high", "\(usual)")
        }
        XCTAssertEqual(ChartBand.heart(before: Array(repeating: 52, count: 9))?.label, "Your usual, 49 to 55")
        XCTAssertNil(ChartBand.heart(before: [52, 52, 52]), "a few mornings are not a usual")
    }

    func testSleepFollowsTheNeed() {
        XCTAssertEqual(ChartBand.sleep(need: 8)!.lo, 7.4, accuracy: 0.001)
        XCTAssertNil(ChartBand.sleep(need: 0))
    }

    func testNothingIsJudgedForWeight() {
        let r = RecoverFuelTests.records, t = TrainTests.day.today
        XCTAssertNil(ChartBand.of(.weight, records: r, today: t, early: false))
        XCTAssertNil(ChartBand.of(.charge, records: r, today: t, early: true), "no band while Charge is still learning")
        XCTAssertNotNil(ChartBand.of(.charge, records: r, today: t, early: false))
    }

    func testTheLineAndSomeOfTheBandShow() {
        let bands: [ChartBand?] = [nil, .charge, ChartBand(lo: 49, hi: 55, label: "x"), ChartBand(lo: 150, hi: 300, label: "x"), ChartBand(lo: 120, label: "x")]
        for b in bands { for v in [[12.0, 30, 22], [60, 80, 92], [0, 0], [50, 58, 52], [400, 420]] {
            let r = ChartBand.range(v, band: b, span: 20)
            XCTAssertLessThanOrEqual(r.lo, v.min()! + 1e-9); XCTAssertGreaterThanOrEqual(r.hi, v.max()! - 1e-9)
            XCTAssertGreaterThanOrEqual(r.hi - r.lo, 20 - 1e-9)
            if let b { XCTAssertGreaterThan(min(r.hi, b.hi ?? .infinity) - max(r.lo, b.lo), 0, "\(v) \(b)") }
        } }
    }

    func testTheNameKeepsClearOfTheLineAndInside() {
        // Falling through the left of the band: the name goes where the line is not.
        let fall = [(x: 0.0, y: 90.0), (x: 100, y: 92), (x: 200, y: 60), (x: 300, y: 20)]
        let p = ChartBand.place(line: fall, top: 40, bottom: 110, name: 60, 15, width: 300, height: 180)
        for q in fall where q.x >= p.x && q.x <= p.x + 60 { XCTAssertFalse(q.y > p.y - 4 && q.y < p.y + 19, "\(p)") }
        for top in stride(from: 0.0, to: 170, by: 17) { for h in [4.0, 20, 90] {
            let p = ChartBand.place(line: fall, top: top, bottom: min(180, top + h), name: 120, 15, width: 300, height: 180)
            XCTAssertTrue(p.x >= 0 && p.x + 120 <= 300 && p.y >= 0 && p.y + 15 <= 180, "\(top) \(h) \(p)")
        } }
    }

    func testFrontLineHoldsItsBand() {
        let l = FrontLine(values: [60, 40, nil, 70], from: "", to: "", spoken: "", band: .charge, span: 20)
        XCTAssertEqual(l.points.count, 3)
        XCTAssertTrue(l.points.allSatisfy { $0.y >= 0 && $0.y <= 1 })
        XCTAssertEqual(l.bandAt?.hi, .infinity); XCTAssertTrue((0...1).contains(l.bandAt!.lo))
    }
}
