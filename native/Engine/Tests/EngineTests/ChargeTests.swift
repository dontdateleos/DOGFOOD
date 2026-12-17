import XCTest
@testable import Engine

/* Readiness is not ported yet, so each case starts from the readiness the app showed and checks
   what Charge spends from it. */
final class ChargeTests: XCTestCase {
    func testGoldenCharge() {
        let g = Spec.json("golden-load.json")
        let frozen = g["frozenAt"] as! String   // 2026-06-17T07:30:00+10:00
        let day = String(frozen.prefix(10))
        let nowMs = ISO8601DateFormatter().date(from: frozen)!.timeIntervalSince1970 * 1000
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            guard let want = c["charge"] as? [String: Any] else { continue }
            let stored = c["stored"] as! [String: Any]
            let sessions = LoadTests.sessions(stored)
            let entry = stored["entry:\(day)"] != nil ? Charge.Entry() : nil
            let got = Charge.compute(day: day, start: Spec.num(want["start"])!, drainFactor: Spec.num(want["drainFactor"])!, sessions: sessions,
                                     bodyweight: { _ in nil }, entry: entry, usualSteps: [], nowMs: nowMs, nowHour: 7.5, library: Spec.library)
            let parts = (want["parts"] as! [[String: Any]]).map { p -> Charge.Part in
                var x = Charge.Part(label: p["label"] as! String, pts: Spec.num(p["pts"])!, at: Spec.num(p["at"]), size: Spec.num(p["size"]))
                x.full = Spec.num(p["full"]); return x }
            let w = Charge.Result(charge: Spec.num(want["charge"])!, start: Spec.num(want["start"])!, spent: Spec.num(want["spent"])!, parts: parts, drainFactor: Spec.num(want["drainFactor"])!)
            m.check(got == w, "\(c["name"]!): got \(got), want \(w)")
        }
        m.assertNone()
    }
    func testConstantsMatchSpec() {
        let c = Spec.constants
        for (k, v) in [("CHARGE_SESSION_TYPICAL", Charge.sessionTypical), ("CHARGE_SESSION_MIN", Charge.sessionMin), ("CHARGE_SESSION_MAX", Charge.sessionMax),
                       ("CHARGE_STEPS_PER_POINT", Charge.stepsPerPoint), ("CHARGE_ACTIVITY_MAX", Charge.activityMax), ("CHARGE_LONG_DAY_H", Charge.longDayH),
                       ("CHARGE_LONG_DAY_MAX", Charge.longDayMax), ("CHARGE_SESSION_KEEP", Charge.sessionKeep), ("CHARGE_SESSION_EASE_H", Charge.sessionEaseH),
                       ("RUN_PACE_FALLBACK_MIN_PER_KM", Charge.runPaceFallbackMinPerKm)] {
            XCTAssertEqual(Spec.num(c[k]), v, k)
        }
    }
}
