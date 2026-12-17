import XCTest
@testable import Engine

final class LoadTests: XCTestCase {
    /// The sessions a case stored, in the order the app reads them.
    static func sessions(_ stored: [String: Any]) -> [Session] {
        Session.chronological(stored.keys.filter { $0.hasPrefix("training:") }.sorted().compactMap { Spec.decode(stored[$0]) })
    }
    func testGoldenLoad() {
        let g = Spec.json("golden-load.json")
        let labels = Spec.constants["BODY_AREAS"] as! [String: String]
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let stored = c["stored"] as! [String: Any]
            XCTAssertFalse(stored.keys.contains { $0.hasPrefix("bodymetrics:") }, "weigh-ins need the bodyweight trend, not ported yet")
            let sessions = Self.sessions(stored)
            for (date, want) in c["load"] as! [String: [String: Any]] {
                let got = Load.compute(asOf: date, sessions: sessions, bodyweight: { _ in nil }, areaLabels: labels, library: Spec.library)
                let n = "\(c["name"]!) @\(date)"
                for key in ["mechanical", "cardio"] {
                    let w = want[key] as! [String: Any], x = key == "mechanical" ? got.mechanical : got.cardio
                    let wc = Load.Channel(available: w["available"] as! Bool, acute: Spec.num(w["acute"]), chronic: Spec.num(w["chronic"]), delta: Spec.num(w["delta"]),
                                          flagged: w["flagged"] as? Bool, cut: Spec.num(w["cut"]), low: Spec.num(w["low"]), histN: w["histN"] as? Int)
                    m.check(x == wc, "\(n) \(key): got \(x), want \(wc)")
                }
                let wh = (want["hardSets"] as! [[String: Any]]).map { Load.HardSets(area: $0["area"] as! String, label: $0["label"] as! String, week: Spec.num($0["week"])!, typical: Spec.num($0["typical"])!) }
                m.check(got.hardSets == wh, "\(n) hard sets: got \(got.hardSets), want \(wh)")
            }
        }
        m.assertNone()
    }
    func testConstantsMatchSpec() {
        let c = Spec.constants
        XCTAssertEqual(Spec.num(c["LOAD_TAU_ACUTE"]), Load.tauAcute)
        XCTAssertEqual(Spec.num(c["LOAD_TAU_CHRONIC"]), Load.tauChronic)
        XCTAssertEqual(Spec.num(c["LOAD_FLAG_PCTL"]), Load.flagPercentile)
        XCTAssertEqual(c["RUN_INTENSITY"] as? [String: Double], Load.runIntensity)
    }
}
