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
            /* `size` (a session against your typical one) is compared to 1e-12. The answer file has
               it one unit in the last place off 4360/3610, which is what the app itself gives for
               the same history on a clean page; the difference comes from the cases before it. */
            var g2 = got
            for i in g2.parts.indices where i < w.parts.count {
                if let a = g2.parts[i].size, let b = w.parts[i].size, abs(a - b) <= 1e-12 * abs(b) { g2.parts[i].size = b }
            }
            m.check(g2 == w, "\(c["name"]!): got \(got), want \(w)")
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
