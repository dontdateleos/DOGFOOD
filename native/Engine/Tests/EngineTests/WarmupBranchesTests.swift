import XCTest
@testable import Engine

/* Warm-up and cool-down on the histories in golden-warmupBranches: an active injury, pinned
   areas, a week's stretch ledger, a ramp from logged squats, and loaded, unloaded and typed-in
   power openers. Everything is worked out from the case's stored keys: injuries, the ledger and
   the opener's working weight included. */
final class WarmupBranchesTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let file = "golden-warmupBranches.json"
    static let today = "2026-06-17"
    static let tz = TimeZone(identifier: "Australia/Brisbane")!
    static let guess = LoadBranchesTests.guess
    static let content: Warmup.Content = { var c = WarmupTests.content; c.guess = guess; return c }()
    static let longLengthBias: Set<String> = {
        let raw = WarmupTests.libs["EXERCISE_LIBRARY"] as! [String: [String: Any]]
        return Set(raw.filter { ($0.value["longLengthBias"] as? Bool) == true }.map(\.key))
    }()

    static func day(_ c: [String: Any], nowMs: Double) -> Warmup.Day {
        let stored = c["stored"] as! [String: Any]
        var d = WarmupTests.day(c, today: today)
        let records = stored.keys.filter { $0.hasPrefix("injury:") }.sorted().compactMap { Spec.decode(stored[$0], as: InjuryRecord.self) }
        let active = InjuryRecord.active(records, today: today, nowMs: nowMs, timeZone: tz)
        d.injuries = active.map { Warmup.Injury(part: $0.injury.part, currentSeverity: $0.currentSeverity) }
        // The week's ledger: logged sessions, then the warm-up logs, then the cool-down logs.
        var logs: [Warmup.AreaLog] = []
        for pfx in ["warmupLog:", "postMobilityLog:"] {
            for k in stored.keys.filter({ $0.hasPrefix(pfx) }).sorted() {
                let o = (stored[k] as! [String: Any])["secondsByArea"] as? [String: Any] ?? [:]
                logs.append(.init(date: String(k.dropFirst(pfx.count)), secondsByArea: o.keys.sorted().map { ($0, Spec.num(o[$0]) ?? 0) }))
            }
        }
        let week = (0..<7).map { Engine.Day.shift(Engine.Day.weekStart(today), $0) }
        d.weekStretchLedger = Warmup.weekStretchLedger(dates: week, sessions: d.sessions, logs: logs, library: Spec.library,
                                                       longLengthBias: longLengthBias, guess: guess)
        // The opener's working weight, as the ramp reads it.
        if let op = d.plannedExercises.first {
            let lifts = stored.keys.filter { $0.hasPrefix("training:") }.sorted().compactMap { Spec.decode(stored[$0], as: Warmup.LiftSession.self) }
            var inp = SignalInputs(today: today, library: Spec.library)
            inp.sessions = TrainingRecord.chronological(stored.keys.filter { $0.hasPrefix("training:") }.sorted().compactMap { Spec.decode(stored[$0]) })
            XCTAssertNil(stored["settings:blockConfig"]); XCTAssertFalse(stored.keys.contains { $0.hasPrefix("weekmeta:") })
            var ctx = Progression.Context(today: today)
            if let first = inp.sessions.map(\.date).filter({ !$0.isEmpty }).min() {
                let pos = Signal.blockPosition(today, anchor: Engine.Day.weekStart(first), inp)
                ctx.weekInBlock = pos.weekInBlock; ctx.blocksCompleted = pos.blocksCompleted
            }
            ctx.guessId = { guess($0)?.exerciseId }
            d.openerWorkingKg = Warmup.openerWorkingKg(op, sessions: lifts, context: ctx, flags: Warmup.injuryMovementFlags(active), library: Spec.library, guess: guess)
        }
        return d
    }

    func testGoldenWarmupBranches() {
        let g = Spec.json(Self.file)
        let now = LoadBranchesTests.nowMs(g["frozenAt"] as! String)
        let m = Misses()
        XCTAssertEqual((g["cases"] as! [Any]).count, 9)
        for c in g["cases"] as! [[String: Any]] {
            let n = c["name"] as! String
            let d = Self.day(c, nowMs: now)
            let wl = (c["weekStretchLedger"] as! [String: Any]).mapValues { Spec.num($0)! }
            m.check(d.weekStretchLedger == wl, "\(n) ledger: \(d.weekStretchLedger), want \(wl)")

            let a = Warmup.areas(d, library: Spec.library)
            let wa = c["areas"] as! [String: Any]
            m.check(a.ordered == wa["ordered"] as! [String], "\(n) ordered: \(a.ordered)")
            m.check(a.priority == (wa["priority"] as! [String: Double]), "\(n) priority: \(a.priority)")
            m.check(a.pinnedAreas == wa["pinnedAreas"] as! [String], "\(n) pins: \(a.pinnedAreas)")
            m.check(a.loadFlagged == (wa["loadFlagged"] as! [String: Double]), "\(n) loadFlagged: \(a.loadFlagged)")
            m.check(a.runFlagged == (wa["runFlagged"] as! [String: Double]), "\(n) runFlagged: \(a.runFlagged)")
            m.check(a.openerIsPower == wa["openerIsPower"] as! Bool, "\(n) openerIsPower: \(a.openerIsPower)")
            func sameInjury(_ x: Warmup.Injury?, _ w: [String: Any]) -> Bool {
                guard let x, let ws = Spec.num(w["currentSeverity"]) else { return false }
                return x.part == w["part"] as? String && abs(x.currentSeverity - ws) <= 1e-12 * ws
            }
            let wi = wa["injuryByArea"] as! [String: [String: Any]]
            m.check(Set(a.injuryByArea.keys) == Set(wi.keys) && wi.allSatisfy { sameInjury(a.injuryByArea[$0.key], $0.value) }, "\(n) injuryByArea: \(a.injuryByArea)")
            let wk = wa["mustKeep"] as! [String: [String: Any]]
            m.check(Set(a.mustKeep.keys) == Set(wk.keys), "\(n) mustKeep: \(a.mustKeep.keys.sorted())")
            for (k, v) in wk {
                let ok: Bool
                switch a.mustKeep[k] {
                case .injury(let inj)?: ok = sameInjury(inj, v)
                case .pinned?: ok = v["pinned"] as? Bool == true
                case .auto?: ok = v["auto"] as? Bool == true
                case .opener(let name, let power)?: ok = name == v["opener"] as? String && power == ((v["power"] as? Bool) ?? false)
                case nil: ok = false
                }
                m.check(ok, "\(n) mustKeep[\(k)]: \(String(describing: a.mustKeep[k]))")
            }
            let wantCool = (c["plannedCooldown"] as! [[String: Any]]).map { $0["name"] as? String }
            m.check(Warmup.plannedCooldownStretches(d).map(\.stretch.name) == wantCool, "\(n) planned cool-down")
            func drills(_ key: String) -> [Warmup.Drill] {
                (c[key] as! [[String: Any]]).map { .init(stage: $0["stage"] as! String, text: $0["text"] as! String, dose: $0["dose"] as? String) }
            }
            let w = Warmup.warmup(d, content: Self.content), cd = Warmup.cooldown(d, content: Self.content)
            // A lifting day of 45 min and under: the Swift app diverges from the old app here on
            // the owner's request (2026-12-20), a shorter warm-up and cool-down. Those cases are
            // checked against the Swift app's own lists and the new minutes.
            if let short = ShortSessionTests.shortWarmups[n] {
                m.check(w.map(\.description) == short.warmup, "\(n) warm-up (Swift, short session):\n  got  \(w)")
                m.check(cd.map(\.description) == short.cooldown, "\(n) cool-down (Swift, short session):\n  got  \(cd)")
                let len = Double(d.sessionLength ?? "")
                m.check(Warmup.warmupMinutes(d, content: Self.content) <= TimeEstimate.warmupAllowanceMin(len), "\(n) warm-up minutes")
                m.check(Warmup.cooldownMinutes(d, content: Self.content) <= TimeEstimate.cooldownBudgetMin(len), "\(n) cool-down minutes")
                continue
            }
            let ww = drills("warmup")
            m.check(w == ww, "\(n) warm-up:\n  got  \(w)\n  want \(ww)")
            let wc = drills("cooldown")
            m.check(cd == wc, "\(n) cool-down:\n  got  \(cd)\n  want \(wc)")
        }
        m.assertNone()
    }

    func testRules() {
        XCTAssertEqual(Warmup.injuryLighterKg(112.5), 90)
        XCTAssertEqual(Warmup.injuryLighterKg(20), 16)
        let knee = InjuryRecord(part: "left knee", date: "2026-06-12", initialSeverity: 4, halfLife: 45, movement: "squat", irritability: "moderate")
        let flags = Warmup.injuryMovementFlags([(knee, 3.7)])
        XCTAssertEqual(flags.map(\.movement), ["squat"]); XCTAssertEqual(flags[0].flag.band, "lighter")
        // A lunge is covered by a squat flag (the same joint, loaded the same way).
        XCTAssertEqual(Warmup.injuryLighterFor(.init(name: "Walking Lunge", movement: "lunge"), flags, library: Spec.library, guess: nil), "left knee")
        XCTAssertNil(Warmup.injuryLighterFor(.init(name: "Bench Press", movement: "push"), flags, library: Spec.library, guess: nil))
        XCTAssertEqual(Warmup.movementOfName("Wall sit hold", nil), "squat")
    }
}
