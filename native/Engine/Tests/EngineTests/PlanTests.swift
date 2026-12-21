import Foundation
import XCTest
@testable import Engine

/* Plan generation against spec/golden-plan.json: each case seeds storage with made-up data,
   runs generateMultiWeekProgram(2, "auto") at the frozen clock, and must give back the same
   weeks and write the same weekplan blocks as the app did. */
final class PlanTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let golden: Plan.V = try! Plan.V.parse(data: Data(contentsOf: Spec.root.appendingPathComponent("spec/golden-plan.json")))
    static let constants: Plan.V = try! Plan.V.parse(data: Data(contentsOf: Spec.root.appendingPathComponent("spec/constants.json")))["constants"]
    static let libraries: Plan.V = try! Plan.V.parse(data: Data(contentsOf: Spec.root.appendingPathComponent("spec/libraries.json")))["libraries"]
    static let today = "2026-06-17"

    /// Cases the port does not reach yet. Each is skipped, not failed, so the package stays green;
    /// the reason is what stops it.
    static let pending: [String: String] = [:]

    /// First place two values differ: objects compare by key (order free), arrays by position.
    static func firstDiff(_ a: Plan.V, _ b: Plan.V, _ path: String = "") -> String? {
        switch (a, b) {
        case (.obj(let x), .obj(let y)):
            let kx = x.keys.filter { !x[$0].isUndef }, ky = y.keys.filter { !y[$0].isUndef }
            for k in kx { if let d = firstDiff(x[k], y[k], path + "." + k) { return d } }
            for k in ky where !kx.contains(k) { return "\(path).\(k): missing, want \(y[k].json.prefix(200))" }
            return nil
        case (.arr(let x), .arr(let y)):
            for i in 0..<min(x.count, y.count) { if let d = firstDiff(x[i], y[i], "\(path)[\(i)]") { return d } }
            if x.count != y.count { return "\(path): \(x.count) items, want \(y.count) — got \(a.json.prefix(300)) want \(b.json.prefix(300))" }
            return nil
        case (.num(let x), .num(let y)):
            return x == y || abs(x - y) < 1e-9 ? nil : "\(path): \(x), want \(y)"
        default:
            return a == b ? nil : "\(path): \(a.json.prefix(300)), want \(b.json.prefix(300))"
        }
    }

    static func run(_ c: Plan.V, numWeeks: Int = 2) -> (weeks: Plan.V, plan: Plan.V) {
        var stored: [String: Plan.V] = [:]
        for k in c["stored"].keys { stored[k] = c["stored"][k] }
        let p = Plan.Planner(constants: constants, libraries: libraries, stored: stored, today: today)
        p.webRules = true   // spec/ records the old app
        let weeks = p.generateMultiWeekProgram(numWeeks, "auto")
        let wv: Plan.V = .arr(weeks.map { w in
            ["weekNum": Plan.V(w.weekNum), "isDeload": .bool(w.isDeload), "blockPhase": Plan.V(w.blockPhase), "weekStart": .str(w.weekStart), "result": w.result]
        })
        let keys = p.store.keys.filter { $0.hasPrefix("weekplan:") }.sorted()
        let plan: Plan.V = .arr(keys.map { k in
            let parts = k.split(separator: ":").map(String.init)
            return ["date": .str(parts[1]), "slot": .str(parts[2]), "block": p.store[k]!]
        })
        return (wv, plan)
    }

    func check(_ name: String) {
        guard let c = Self.golden["cases"].arr.first(where: { $0["name"] == .str(name) }) else { return XCTFail("no case \(name)") }
        if let why = Self.pending[name] { print("PlanTests: skipping '\(name)': \(why)"); return }
        let got = Self.run(c)
        if let d = Self.firstDiff(got.weeks, c["weeks"], "weeks") { XCTFail("\(name): \(d)") }
        if let d = Self.firstDiff(got.plan, c["plan"], "plan") { XCTFail("\(name): \(d)") }
    }

    func testNoSetup() { check("no setup") }
    func testNoGoals() { check("no goals") }
    func testStrengthNew() { check("strength 3x60 new") }
    func testStrengthWithHistory() { check("strength 3x60 with history") }
    // Lifting days at 45 min and under (old app's counts: 3,3,3,4,3 · 3,3,3,3 · 2,2,2,2,2).
    func testHypertrophy() { checkShort("hypertrophy 4x45", length: 45, counts: [4, 4, 5, 4, 4]) }
    func testStrengthAndRunning() { checkShort("strength + running 6 days", length: 45, counts: [5, 5, 5, 5]) }
    func testRunningOnly() { check("running only 4 days") }
    func testBodyweight20() { checkShort("20 min bodyweight", length: 20, counts: [1, 2, 1, 2, 2]) }

    /// A case at 45 min and under. The Swift app diverges from the old app here on the owner's
    /// request (2026-12-20): shorter warm-up and cool-down, the cool-down inside the session, more
    /// picks a day and supersets before cuts. The week's shape and the runs still match the spec;
    /// the lifting days have the Swift app's own counts and fit the session length.
    func checkShort(_ name: String, length: Double, counts: [Int]) {
        guard let c = Self.golden["cases"].arr.first(where: { $0["name"] == .str(name) }) else { return XCTFail("no case \(name)") }
        let got = Self.run(c)
        let want = c["plan"].arr, have = got.plan.arr
        XCTAssertEqual(have.map { "\($0["date"].text):\($0["slot"].text):\($0["block"]["type"].text)" },
                       want.map { "\($0["date"].text):\($0["slot"].text):\($0["block"]["type"].text)" }, name)
        // Runs match the spec; mobility blocks follow the week's stretch ledger, which the shorter
        // cool-downs change, so they are not compared.
        for (h, w) in zip(have, want) where w["block"]["type"] == "run" {
            if let d = Self.firstDiff(h, w) { XCTFail("\(name): \(d)") }
        }
        let lifts = have.filter { $0["block"]["type"] == "strength" }
        XCTAssertEqual(lifts.map { $0["block"]["details"]["exercises"].count }, counts, name)
        let p = Plan.Planner(constants: Self.constants, libraries: Self.libraries, stored: [:], today: Self.today)
        p.webRules = true
        for l in lifts {
            let est = p.estimateDuration(l["block"], sessionLength: length) ?? 999
            XCTAssertLessThanOrEqual(est, length, "\(name) \(l["date"].text): \(est) min")
        }
    }
    func testTwoADays() { check("two-a-days allowed") }

    /// The comparison is not vacuous: a run gives blocks, and one changed number deep inside is caught.
    func testComparatorCatchesChanges() {
        let c = Self.golden["cases"].arr.first { $0["name"] == "running only 4 days" }!
        let got = Self.run(c)
        XCTAssertEqual(got.plan.count, c["plan"].count)
        XCTAssertGreaterThan(got.plan.count, 4)
        XCTAssertNil(Self.firstDiff(got.plan, c["plan"]))
        var want = c["plan"]
        var item = want[0]
        var d = item["block"]["details"]
        d["distanceKm"] = Plan.V(d["distanceKm"].number + 0.1)
        item["block"]["details"] = d
        want[0] = item
        XCTAssertNotNil(Self.firstDiff(got.plan, want))
        var extra = c["weeks"]; var w = extra[0]; w["result"]["unexpected"] = 1; extra[0] = w
        XCTAssertNotNil(Self.firstDiff(got.weeks, extra))
    }

    func testEveryCaseHasATest() {
        let names = Set(Self.golden["cases"].arr.map { $0["name"].text })
        XCTAssertEqual(names, ["no setup", "no goals", "strength 3x60 new", "strength 3x60 with history", "hypertrophy 4x45",
                               "strength + running 6 days", "running only 4 days", "20 min bodyweight", "two-a-days allowed"])
    }

    /// The constants the port keeps in code rather than reading from constants.json.
    func testConstantsMatchSpec() {
        let c = Self.constants
        // Sets the spec dump writes as {}: still present by name, values kept in code from the app's source.
        XCTAssertTrue(c.has("OPTIONAL_VOLUME_AREAS")); XCTAssertTrue(c.has("TRIM_MAJOR_AREAS"))
        XCTAssertEqual(Plan.optionalVolumeAreas, ["neck", "forearms", "ankles"])
        XCTAssertEqual(Plan.trimMajorAreas, ["chest", "thoracic", "quads_knees", "hamstrings", "glutes"])
        for (k, v) in [("SKILL_SESSION_SECONDS", 180.0), ("MOBILITY_SESSION_CAP_SECONDS", 240), ("MOBILITY_WEEKLY_TARGET_SECONDS", 600),
                       ("MOBILITY_PICK_WINDOW", 2), ("ARM_FLOOR_DIRECT_SETS", 3), ("MAIN_LIFT_MAX_SETS", 5), ("ISOLATION_MERGE_MAX_SETS", 4),
                       ("MAJOR_FLOOR_FULL_MINUTES", 160), ("TRIM_SURVIVAL_STEP", 0.1), ("POWER_LEAD_SECONDARY_DAYS", 1)] {
            XCTAssertEqual(c[k].num, v, k)
        }
        // Every constant the port reads by name exists in the spec.
        let src = try! [ "PlanCore", "PlanGoals", "PlanStrength", "PlanMobility", "PlanValidate", "PlanRun" ].map {
            try String(contentsOf: Spec.root.appendingPathComponent("native/Engine/Sources/Engine/Plan/\($0).swift"), encoding: .utf8)
        }.joined()
        let re = try! NSRegularExpression(pattern: "\\bc(?:n|n_str)?\\(\"([A-Z_0-9]+)\"\\)")
        var names = Set<String>()
        for m in re.matches(in: src, range: NSRange(src.startIndex..., in: src)) { names.insert(String(src[Range(m.range(at: 1), in: src)!])) }
        XCTAssertGreaterThan(names.count, 50)
        for n in names.sorted() { XCTAssertTrue(c.has(n), "constants.json has no \(n)") }
    }
}
