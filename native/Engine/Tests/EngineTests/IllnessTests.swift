import XCTest
@testable import Engine

final class IllnessTests: XCTestCase {
    let g = Spec.json("golden-illness.json")

    func testCusumSeries() {
        let m = Misses()
        for c in g["cusum"] as! [[String: Any]] {
            let series = (c["series"] as! [Any]).map { Spec.num($0) }
            let got = Illness.cusumAlarms(series, mu: Spec.num(c["mu"]), sigma: Spec.num(c["sigma"])!, mask: nil)
            m.check(got == c["alarms"] as! [Bool], "\(c["name"]!)")
        }
        m.assertNone()
    }
    func testRadarFromWindow() {
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let w: Illness.Window = Spec.decode(c["window"])!
            let got = Illness.radar(w)
            let r = c["radar"] as! [String: Any]
            let want = Illness.Radar(available: r["available"] as! Bool, firing: r["firing"] as! Bool,
                                     channels: r["channels"] as? [String], firingChannels: r["firingChannels"] as? [String])
            m.check(got == want, "\(c["name"]!): got \(got), want \(want)")
        }
        m.assertNone()
    }
    func testConstantsMatchSpec() {
        let c = Spec.constants
        XCTAssertEqual(Spec.num(c["CUSUM_K"]), Illness.cusumK)
        XCTAssertEqual(Spec.num(c["CUSUM_H"]), Illness.cusumH)
        XCTAssertEqual(Spec.num(c["CUSUM_CAP"]), Illness.cusumCap)
        XCTAssertEqual(Spec.num(c["ILLNESS_MIN_CHANNELS"]), Double(Illness.minChannels))
        XCTAssertEqual(Spec.num(c["ILLNESS_PERSIST_DAYS"]), Double(Illness.persistDays))
        XCTAssertEqual(Spec.num(c["ILLNESS_GATE"]), Illness.gate)
        XCTAssertEqual(Spec.num(c["UNWELL_GATE"]), Illness.unwellGate)
        XCTAssertEqual(c["ILLNESS_SIGMA_FLOOR"] as? [String: Double], Illness.sigmaFloor)
    }
}
