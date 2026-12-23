import XCTest
@testable import Engine

/* Load, readiness and Charge on the histories in golden-loadBranches: Health runs with heart
   rate, outside workouts, logged finishers, weigh-ins, session start times and a bad injury. */
final class LoadBranchesTests: XCTestCase {
    static let file = "golden-loadBranches.json"
    static let tz = TimeZone(identifier: "Australia/Brisbane")!

    /// EXERCISE_LIBRARY's ids in the library's own order, read off the file text (a parsed
    /// dictionary loses it, and the name guess breaks ties by it).
    static let libraryOrder: [String] = {
        let text = try! String(contentsOf: Spec.root.appendingPathComponent("spec/libraries.json"), encoding: .utf8) as NSString
        let start = text.range(of: "\"EXERCISE_LIBRARY\"").location
        let re = try! NSRegularExpression(pattern: "^   \"([^\"]+)\": \\{", options: [.anchorsMatchLines])
        var out: [String] = [], seen = Set<String>()
        for mt in re.matches(in: text as String, range: NSRange(location: start, length: text.length - start)) {
            let id = text.substring(with: mt.range(at: 1))
            if Spec.library.byId[id] != nil, seen.insert(id).inserted { out.append(id) }
            if out.count == Spec.library.byId.count { break }
        }
        precondition(out.count == Spec.library.byId.count, "library order")
        return out
    }()
    static let guess = LibraryGuess(order: libraryOrder, library: Spec.library)
    static let condItems: [String: Charge.CondItem] = {
        let raw = Spec.constants["COND_BY_KEY"] as! [String: Any]
        return raw.compactMapValues { Spec.decode($0, as: Charge.CondItem.self) }
    }()
    static func nowMs(_ frozen: String) -> Double { ISO8601DateFormatter().date(from: frozen)!.timeIntervalSince1970 * 1000 }

    /// Everything readiness reads, from a case's stored keys.
    static func inputs(_ stored: [String: Any], today: String, nowMs: Double) -> SignalInputs {
        var inp = SignalInputs(today: today, library: Spec.library)
        var weighIns: [(date: String, weight: Double)] = []
        var injuries: [InjuryRecord] = []
        var conds: [Charge.CondResult] = []
        for k in stored.keys.sorted() {
            let v = stored[k]!
            if k.hasPrefix("entry:"), let e: SignalEntry = Spec.decode(v) { inp.entries[String(k.dropFirst(6))] = e }
            if k.hasPrefix("weekplan:"), let b: Block = Spec.decode(v) { inp.weekplan[String(k.dropFirst(9))] = b }
            if k == "settings:sleepNeed", let o = v as? [String: Any] { inp.sleepNeedLearned = Spec.num(o["h"]) }
            if k.hasPrefix("bodymetrics:"), let o = v as? [String: Any] {
                let w = Spec.num(o["weight"]) ?? (o["weight"] as? String).flatMap { Double($0) } ?? 0
                if w > 0 { weighIns.append((String(k.dropFirst(12)), w)) }
            }
            if k.hasPrefix("injury:"), let r: InjuryRecord = Spec.decode(v) { injuries.append(r) }
            if k.hasPrefix("condresult:"), let r: Charge.CondResult = Spec.decode(v) { conds.append(r) }
        }
        XCTAssertFalse(stored.keys.contains { $0.hasPrefix("weekmeta:") || $0 == "settings:blockConfig" || $0 == "settings:birthYear" },
                       "a case reads storage this test does not hand in")
        inp.weighIns = BodyweightLine(weighIns)
        inp.injurySeverities = InjuryRecord.active(injuries, today: today, nowMs: nowMs, timeZone: tz).map(\.currentSeverity)
        inp.condCosts = Charge.CondResult.ordered(conds).map { ($0.date, Charge.condChargeCost($0, condItems)) }
        inp.useGuess(guess)
        inp.sessions = TrainingRecord.chronological(stored.keys.filter { $0.hasPrefix("training:") }.sorted().compactMap { Spec.decode(stored[$0]) })
        return inp
    }

    func testLoad() {
        let g = Spec.json(Self.file)
        let labels = Spec.constants["BODY_AREAS"] as! [String: String]
        let m = Misses()
        for c in g["cases"] as! [[String: Any]] {
            let stored = c["stored"] as! [String: Any]
            let sessions = LoadTests.sessions(stored)
            let inp = Self.inputs(stored, today: "2026-06-17", nowMs: Self.nowMs(g["frozenAt"] as! String))
            for (date, want) in c["load"] as! [String: [String: Any]] {
                let got = Load.compute(asOf: date, sessions: sessions, bodyweight: inp.bodyweight, areaLabels: labels, library: Spec.library,
                                       guessId: { Self.guess($0)?.exerciseId })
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

    /// Cases whose answer this port is known not to reproduce, and why.
    static let pending: [String: String] = [:]

    /// Where the answer is meant to differ from the web's: speed per heartbeat is compared with the
    /// same kind of run, so a tempo no longer reads as an easy run gone badly. (raw score, shown)
    static let ours: [String: (raw: Double, shown: Double)] = ["runner with Health heart rate": (29.630052998364768, 30)]

    func testReadinessAndCharge() {
        let g = Spec.json(Self.file)
        let frozen = g["frozenAt"] as! String, day = String(frozen.prefix(10)), now = Self.nowMs(frozen)
        let raws = ReadinessTests.exact(Self.file, "raw")
        let cases = g["cases"] as! [[String: Any]]
        XCTAssertEqual(raws.count, cases.count)
        let all = Misses()
        for (ci, c) in cases.enumerated() {
            let name = c["name"] as! String
            let m = Misses()
            defer {
                if Self.pending[name] != nil { all.check(!m.lines.isEmpty, "\(name): pending but now passes; take it off the pending list") }
                else { all.lines += m.lines }
            }
            let stored = c["stored"] as! [String: Any]
            let inp = Self.inputs(stored, today: day, nowMs: now)
            let want = c["readiness"] as! [String: Any]
            let got = Readiness.compute(asOf: day, inp, learned: WebLearning.learn(day, inp))
            m.check(got.available == want["available"] as! Bool, "\(name): available \(got.available)")
            let shown = Self.ours[name]?.shown ?? Spec.num(want["shown"])!, raw = Self.ours[name]?.raw ?? raws[ci]
            m.check(got.shown == shown, "\(name): shown \(got.shown), want \(shown)")
            m.check(abs(got.raw - raw) <= 1e-12 * max(1, abs(raw)), "\(name): raw \(got.raw), want \(raw)")
            m.check(got.percentile == Spec.num(want["percentile"]), "\(name): percentile \(String(describing: got.percentile)), want \(want["percentile"]!)")
            m.check(got.gate == Spec.num(want["gate"])!, "\(name): gate \(got.gate)")
            m.check(got.gateReason == want["gateReason"] as? String, "\(name): gateReason \(String(describing: got.gateReason))")

            guard let wc = c["charge"] as? [String: Any] else { m.check(!got.available, "\(name): Charge expected none"); continue }
            let sessions = LoadTests.sessions(stored)
            let e = inp.entries[day]
            let entry = e.map { e in Charge.Entry(wakeClock: e.wakeClock, steps: e.steps, appleRuns: e.appleRuns?.map {
                Charge.HealthRun(durationMin: $0.durationMin, distanceKm: $0.distanceKm, runType: nil, avgHR: $0.avgHR, startMs: $0.startMs) }) }
            let usual = (1...14).compactMap { inp.entries[Day.shift(day, -$0)]?.steps }.filter { $0 > 0 }
            let conds = stored.keys.filter { $0.hasPrefix("condresult:") }.sorted().compactMap { Spec.decode(stored[$0], as: Charge.CondResult.self) }
            let ch = Charge.compute(day: day, start: got.shown, drainFactor: Spec.num(wc["drainFactor"])!, sessions: sessions, bodyweight: inp.bodyweight,
                                    entry: entry, usualSteps: usual, nowMs: now, nowHour: 7.5, condResults: conds, condItems: Self.condItems,
                                    hrRefs: got.win.hrRefs, library: Spec.library, guessId: { Self.guess($0)?.exerciseId })
            let parts = (wc["parts"] as! [[String: Any]]).map { p -> Charge.Part in
                var x = Charge.Part(label: p["label"] as! String, pts: Spec.num(p["pts"])!, at: Spec.num(p["at"]), size: Spec.num(p["size"]))
                x.full = Spec.num(p["full"]); x.health = (p["health"] as? Bool) ?? false; return x }
            let up = shown - Spec.num(want["shown"])!      // Charge starts at the morning score
            let w = Charge.Result(charge: Spec.num(wc["charge"])! + up, start: Spec.num(wc["start"])! + up, spent: Spec.num(wc["spent"])!, parts: parts, drainFactor: Spec.num(wc["drainFactor"])!)
            m.check(ch == w, "\(name) Charge: got \(ch), want \(w)")
        }
        all.assertNone()
    }

    func testRules() {
        XCTAssertEqual(Self.guess("Pull-up")?.exerciseId, "pull_up")
        XCTAssertEqual(Self.guess("  Push  up ")?.exerciseId, "push_up")
        XCTAssertNil(Self.guess("Something else entirely"))
        let line = BodyweightLine([("2026-06-03", 80), ("2026-06-01", 78)])
        XCTAssertEqual(line.on("2026-05-01"), 78)           // backward from the first
        XCTAssertEqual(line.on("2026-06-01"), 78)
        XCTAssertEqual(line.on("2026-06-30"), JS.round((78 + (1 - exp(-2.0 / 7)) * 2) * 10) / 10)
        XCTAssertEqual(Charge.condChargeCost(.init(date: "d", key: "x", rpe: 9, at: nil), ["x": .init(r: 6, c: "h")]), 8)   // 6 x 1.4 = 8.4
        XCTAssertEqual(Charge.condChargeCost(.init(date: "d", key: "x", rpe: nil, at: nil), ["x": .init(r: 6, c: "l")]), 2)
        XCTAssertEqual(Charge.condChargeCost(.init(date: "d", key: "y", rpe: 9, at: nil), ["x": .init(r: 6, c: "l")]), 0)
    }
}
