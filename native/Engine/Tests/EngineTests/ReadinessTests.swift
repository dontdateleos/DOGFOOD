import XCTest
@testable import Engine

/* Readiness from the stored mornings and sessions of each case, against what the app gave for
   today on the frozen clock. */
final class ReadinessTests: XCTestCase {
    static func inputs(_ stored: [String: Any], today: String) -> SignalInputs {
        var inp = SignalInputs(today: today, library: Spec.library)
        for (k, v) in stored {
            if k.hasPrefix("entry:"), let e: SignalEntry = Spec.decode(v) { inp.entries[String(k.dropFirst(6))] = e }
            if k.hasPrefix("weekplan:"), let b: Block = Spec.decode(v) { inp.weekplan[String(k.dropFirst(9))] = b }
            if k == "settings:sleepNeed", let o = v as? [String: Any] { inp.sleepNeedLearned = Spec.num(o["h"]) }
        }
        XCTAssertFalse(stored.keys.contains { $0.hasPrefix("bodymetrics:") || $0.hasPrefix("injury:") || $0.hasPrefix("condresult:")
                                              || $0.hasPrefix("weekmeta:") || $0 == "settings:blockConfig" },
                       "a case reads storage this port does not take yet")
        inp.sessions = TrainingRecord.chronological(stored.keys.filter { $0.hasPrefix("training:") }.sorted().compactMap { Spec.decode(stored[$0]) })
        return inp
    }
    static func today(_ g: [String: Any]) -> String { String((g["frozenAt"] as! String).prefix(10)) }
    /* Every number written under `key` in a spec file, in file order, parsed from the text.
       JSONSerialization here can land a long decimal a unit or two in the last place away from
       the double the app wrote (12.657197653045543 came back as ...547), so values compared
       exactly are read with Double(String), which rounds correctly. */
    static func exact(_ file: String, _ key: String) -> [Double] {
        let text = try! String(contentsOf: Spec.root.appendingPathComponent("spec/\(file)"), encoding: .utf8)
        let re = try! NSRegularExpression(pattern: "\"\(key)\": (-?[0-9.]+(?:[eE][-+]?[0-9]+)?)")
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { Double(String(text[Range($0.range(at: 1), in: text)!]))! }
    }

    func testGoldenLoadReadiness() {
        let g = Spec.json("golden-load.json"), day = Self.today(g)
        let raws = Self.exact("golden-load.json", "raw")   // one per case, readiness only
        let cases = g["cases"] as! [[String: Any]]
        XCTAssertEqual(raws.count, cases.count)
        let m = Misses()
        for (ci, c) in cases.enumerated() {
            let name = c["name"] as! String
            let want = c["readiness"] as! [String: Any]
            let inp = Self.inputs(c["stored"] as! [String: Any], today: day)
            let got = Readiness.compute(asOf: day, inp, learned: WebLearning.learn(day, inp))
            m.check(got.available == want["available"] as! Bool, "\(name): available \(got.available)")
            m.check(got.shown == Spec.num(want["shown"])!, "\(name): shown \(got.shown), want \(want["shown"]!)")
            /* Exact on Linux; Apple's exp/log round a last unit differently from V8 and glibc, so the raw
               score is held to 1e-12 relative. The shown score and percentile stay exact. */
            m.check(abs(got.raw - raws[ci]) <= 1e-12 * max(1, abs(raws[ci])), "\(name): raw \(got.raw), want \(raws[ci])")
            m.check(got.percentile == Spec.num(want["percentile"]), "\(name): percentile \(String(describing: got.percentile)), want \(want["percentile"]!)")
            m.check(got.gate == Spec.num(want["gate"])!, "\(name): gate \(got.gate)")
            m.check(got.gateReason == want["gateReason"] as? String, "\(name): gateReason \(String(describing: got.gateReason))")
        }
        m.assertNone()
    }
    func testGoldenIllnessGate() {
        let g = Spec.json("golden-illness.json"), day = Self.today(g)
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let name = c["name"] as! String
            let want = c["gate"] as! [String: Any]
            let inp = Self.inputs(c["stored"] as! [String: Any], today: day)
            let got = Readiness.compute(asOf: day, inp, learned: WebLearning.learn(day, inp))
            m.check(got.available == want["available"] as! Bool, "\(name): available \(got.available)")
            m.check(got.shown == Spec.num(want["shown"])!, "\(name): shown \(got.shown), want \(want["shown"]!)")
            m.check(got.gate == Spec.num(want["gate"])!, "\(name): gate \(got.gate), want \(want["gate"]!)")
            m.check(got.gateReason == want["gateReason"] as? String, "\(name): gateReason \(String(describing: got.gateReason))")
            // The window the radar reads is the one the app dumped.
            let w = c["window"] as! [String: Any]
            m.check(got.win.dates == w["dates"] as! [String], "\(name): window dates")
            m.check(got.win.baselineMask == w["baselineMask"] as! [Bool], "\(name): baseline mask")
            let r = c["radar"] as! [String: Any]
            m.check(got.illness.firing == r["firing"] as! Bool && got.illness.available == r["available"] as! Bool, "\(name): radar \(got.illness)")
        }
        m.assertNone()
    }
    func testConstantsMatchSpec() {
        let c = Spec.constants
        XCTAssertEqual(Self.exact("constants.json", "SIG_ALPHA"), [Signal.alpha])
        XCTAssertEqual(Spec.num(c["SIG_TAU"]), Signal.tau)
        let pairs: [(String, Double)] = [("SIG_BASE_DAYS", Double(Signal.baseDays)), ("SIG_MATURITY_N", Signal.maturityN), ("SIG_CLAMP", Signal.clampZ),
                       ("FORM_N", Double(Signal.formN)), ("FORM_MIN", Double(Signal.formMin)), ("FORM_HISTORY_DAYS", Double(Signal.formHistoryDays)),
                       ("FORM_CAUSAL_DAYS", Double(Signal.formCausalDays)), ("LOAD_TYPICAL_DAYS", Double(Signal.loadTypicalDays)),
                       ("LOAD_TYPICAL_MIN", Double(Signal.loadTypicalMin)), ("LOAD_TYPICAL_SEED", Double(Signal.loadTypicalSeed)),
                       ("SLEEP_NEED_DEFAULT", Signal.sleepNeedDefault), ("SLEEP_NEED_MIN", Signal.sleepNeedMin), ("SLEEP_NEED_MAX", Signal.sleepNeedMax),
                       ("SLEEP_LAST_NIGHT_SCALE_H", Signal.lastNightScaleH), ("SLEEP_LAST_NIGHT_MIN_Z", Signal.lastNightMinZ),
                       ("SLEEP_LAST_NIGHT_MAX_Z", Signal.lastNightMaxZ), ("SLEEP_DEBT_DAYS", Double(Signal.debtDays)), ("SLEEP_DEBT_DECAY", Signal.debtDecay),
                       ("SLEEP_DEBT_REPAY", Signal.debtRepay), ("SLEEP_DEBT_H_PER_Z", Signal.debtHPerZ), ("SLEEP_DEBT_MAX_Z", Signal.debtMaxZ),
                       ("E1RM_RIR_CAP", Signal.e1rmRirCap), ("E1RM_MAX_REPS", Signal.e1rmMaxReps),
                       ("TR_ECCENTRIC_MULT", Signal.trEccentricMult), ("TR_NOVELTY_K", Signal.trNoveltyK), ("TR_WINDOW_DAYS", Double(Signal.trWindowDays)),
                       ("TR_FAILURE_MULT", Signal.trFailureMult), ("TR_RUN_SHARE", Signal.trRunShare),
                       ("SR_HRV_ACUTE_DAMP", Readiness.hrvAcuteDamp), ("FORM_IN_THRESH", Readiness.formInThresh), ("SR_TANH_K", Readiness.tanhK),
                       ("SR_MIN_COMPLETENESS", Readiness.minCompleteness), ("SR_MIN_MATURITY", Readiness.minMaturity), ("SR_STD_K", Readiness.stdK),
                       ("SR_STD_MIN_DAYS", Double(Readiness.stdMinDays)), ("SR_STD_PRIOR_SIG", Readiness.stdPriorSig), ("SR_STD_PRIOR_N", Readiness.stdPriorN),
                       ("SR_STD_MIN_SIG", Readiness.stdMinSig), ("LEARN_MIN_SESSIONS", Double(Readiness.learnMinSessions)),
                       ("LEARN_FULL_AT", WebLearning.learnFullAt), ("LEARN_MAX_SHIFT", WebLearning.learnMaxShift),
                       ("BLOCK_LENGTH_DEFAULT", Double(Readiness.blockLengthDefault))]
        for (k, v) in pairs { XCTAssertEqual(Spec.num(c[k]), v, k) }
        XCTAssertEqual(c["SR_WEIGHTS"] as? [String: Double], Readiness.prior)
        XCTAssertEqual(c["SR_KIND_TILT"] as? [String: [String: Double]], Readiness.kindTilt)
        XCTAssertEqual(c["TR_HALFLIFE_H"] as? [String: Double], ["general": Signal.trHalfLifeGeneral, "eccentric": Signal.trHalfLifeEccentric])
        XCTAssertEqual(c["TR_RUN_HALFLIFE_H"] as? [String: Double], ["general": Signal.trRunHalfLifeGeneral, "long": Signal.trRunHalfLifeLong])
        XCTAssertEqual(c["TR_RUN_AREAS"] as? [String], Signal.trRunAreas)
        XCTAssertEqual(c["TR_RUN_LONG_TYPES"] as? [String], Signal.trRunLongTypes)
        XCTAssertEqual(c["TR_ECCENTRIC_MOVEMENTS"] as? [String], Signal.trEccentricMovements)
        XCTAssertEqual(Spec.num((c["REC_THRESH"] as? [String: Any])?["injurySevereBlock"]), Readiness.injurySevereBlock)
    }
}

/* Injury decay counts from local midnight, also on the day a zone's clocks go forward. */
final class InjuryDSTTests: XCTestCase {
    func testDecayFromLocalMidnightOnAClockChangeDay() {
        // Sydney's clocks go forward at 02:00 on Sunday 4 October 2026: local midnight is 14:00 UTC the day before.
        let tz = TimeZone(identifier: "Australia/Sydney")!
        let midnight = ISO8601DateFormatter().date(from: "2026-10-03T14:00:00Z")!.timeIntervalSince1970 * 1000
        let inj = InjuryRecord(part: "knee", date: "2026-10-04", initialSeverity: 4.9, halfLife: 10)
        let want = 4.9 * pow(0.5, 0.2)   // exactly two days from local midnight
        XCTAssertEqual(inj.severityNow(today: "2026-10-06", nowMs: midnight + 2 * 86_400_000, timeZone: tz), want, accuracy: 1e-9)
        // Brisbane has no daylight saving: unchanged.
        let bne = TimeZone(identifier: "Australia/Brisbane")!
        let m2 = ISO8601DateFormatter().date(from: "2026-10-03T14:00:00Z")!.timeIntervalSince1970 * 1000
        XCTAssertEqual(inj.severityNow(today: "2026-10-06", nowMs: m2 + 2 * 86_400_000, timeZone: bne), want, accuracy: 1e-9)
    }
}
