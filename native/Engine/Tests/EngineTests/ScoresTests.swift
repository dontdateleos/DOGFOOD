import XCTest
@testable import Engine

final class ScoresTests: XCTestCase {
    func testGoldenScorer() {
        let rows = Spec.json("golden.json")["scoresForEntry"] as! [[String: Any]]
        let m = Misses()
        for r in rows {
            let e: Scores.Entry = Spec.decode(r["entry"])!
            let t: Scores.Trailing? = Spec.decode(r["trailing"])
            let got = Scores.forEntry(e, trailing: t)
            let out = r["out"] as! [String: Any]
            let want = Scores.Result(targetScore: Spec.num(out["targetScore"]), adaptiveScore: Spec.num(out["adaptiveScore"]))
            m.check(got == want, "\(r["name"]!): got \(got), want \(want)")
        }
        m.assertNone()
    }
    func testConstantsMatchSpec() {
        XCTAssertEqual(Spec.num(Spec.constants["WAKE_TIME_PENALTY"]), Scores.wakeTimePenalty)
        XCTAssertEqual(Spec.constants["HRV_ENABLED"] as? Bool, Scores.hrvEnabled)
    }
}
