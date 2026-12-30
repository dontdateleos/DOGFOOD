import XCTest
@testable import Engine
import StoreCore
@testable import AppCore

/// "No gym" is the floor only, unless there is a pull-up bar. Wednesday 17 June 2026 is today.
final class PullUpBarTests: XCTestCase {
    static let content = PlanTabTests.content
    func at(_ d: String) -> AppDay { AppDay(today: d, nowMs: Double(Day.number(d)!) * 864e5 + 3e7, timeZone: TimeZone(identifier: "UTC")!) }
    func bag(_ goals: String, setup: String = "") -> RecordBag {
        PlanTabTests.bag(["goals:2026-01-01": "{\"date\":\"2026-01-01\",\"list\":[\(goals)],\"skillGoals\":[]}",
                          "settings:trainingSetup": "{\"availableDays\":[\"Mon\",\"Wed\",\"Fri\",\"Sat\"],\"sessionLength\":\"60\"\(setup)}"])
    }
    func plan(_ b: RecordBag, on d: String, weeks: Int = 1) -> RecordBag {
        var r = b, s = ProgramSetup(day: at(d), records: b, content: Self.content); s.weeks = weeks
        PlanTabTests.apply(s.generate(day: at(d), records: b, content: Self.content).writes, &r)
        return r
    }
    let gone: Set<String> = Plan.needsBar.union(NoGym.needsGym)
    func after(_ w: [RecordWrite], _ b: RecordBag) -> RecordBag { var r = b; for x in w { r.set(x.key, x.value) }; return r }
    func lifts(_ r: RecordBag, _ from: String, _ days: Int, home: Set<Int> = []) -> [String] {
        (0..<days).filter { home.isEmpty || home.contains($0 % 7) }.flatMap { i in ["am", "pm"].compactMap { r.object("weekplan:\(Day.shift(from, i)):\($0)") } }
            .filter { $0.string("type") == "strength" }.flatMap { ($0.object("details")?.objects("exercises") ?? []).compactMap { $0.string("name") } }
    }
    let goals = [#"{"type":"strength","role":"main"}"#, #"{"type":"hypertrophy","role":"main"}"#, #"{"type":"general_fitness","role":"main"}"#]

    func testAWeekWithNoGymHangsFromNothing() {
        for g in goals {
            for split in ["auto", "ppl", "upper_lower"] {
                let b = plan(bag(g, setup: ",\"bodyweightAll\":true,\"split\":\"\(split)\""), on: "2026-06-15", weeks: 4), l = lifts(b, "2026-06-15", 28)
                XCTAssertGreaterThan(l.count, 20)
                XCTAssertEqual(l.filter(gone.contains), [], split)
                XCTAssertTrue(l.contains("Prone Y-T-W Raise"), "the back is still trained: \(g) \(split)")
                let bar = lifts(plan(bag(g, setup: ",\"bodyweightAll\":true,\"pullupBar\":true,\"split\":\"\(split)\""), on: "2026-06-15", weeks: 4), "2026-06-15", 28)
                XCTAssertFalse(NoGym.hangs.isDisjoint(with: bar), "\(g) \(split)")
                XCTAssertEqual(bar.filter(NoGym.needsGym.contains), [])
            }
        }
    }
    func testADayAtHomeIsTheFloorAndTheGymDaysAreNot() {
        let b = plan(bag(goals[1], setup: #","homeDays":["Wed","Sat"]"#), on: "2026-06-15", weeks: 4)
        XCTAssertEqual(lifts(b, "2026-06-15", 28, home: [2, 5]).filter(gone.contains), [])
        XCTAssertFalse(lifts(b, "2026-06-15", 28, home: [2, 5]).isEmpty)
    }
    func testAFewDaysWithABar() {
        let d = EaseOffTests.day, r0 = EaseOffTests.records, C = EaseOffTests.content
        let none = NoGym.plan(.nothing, last: "2026-06-22", day: d, records: r0, content: C)
        let bar = NoGym.plan(.nothing, bar: true, last: "2026-06-22", day: d, records: r0, content: C)
        let a = after(none.outcome.writes, r0), b = after(bar.outcome.writes, r0)
        XCTAssertEqual(lifts(a, "2026-06-17", 6).filter(gone.contains), [])
        XCTAssertFalse(lifts(b, "2026-06-17", 6).filter(NoGym.hangs.contains).isEmpty)
        XCTAssertTrue(bar.lines[0].hasSuffix("bodyweight, with your bar."), bar.lines[0])
        XCTAssertEqual(NoGym.spell(day: d, records: b)?.bar, true); XCTAssertEqual(NoGym.spell(day: d, records: a)?.bar, false)
        XCTAssertNil(a.object(NoGym.key)?["bar"])
        // The bar found later, and back at the gym from either.
        let c = after(NoGym.plan(.nothing, bar: true, last: "2026-06-22", day: d, records: a, content: C).outcome.writes, a)
        XCTAssertEqual(lifts(c, "2026-06-17", 6), lifts(b, "2026-06-17", 6))
        let back = after(NoGym.over(day: d, records: c, content: C)!.writes, c)
        XCTAssertEqual(lifts(back, "2026-06-17", 6), lifts(r0, "2026-06-17", 6))
    }
    func testTheSetupKeepsTheBar() {
        let b = bag(goals[0], setup: #","bodyweightAll":true"#), day = at("2026-06-17")
        var s = ProgramSetup(day: day, records: b, content: Self.content)
        XCTAssertFalse(s.bar); XCTAssertNil(s.setupRecord(b).object?["pullupBar"])
        let was = s
        s.bar = true
        XCTAssertTrue(s.whenSub.hasSuffix("bodyweight and a bar"), s.whenSub)
        XCTAssertEqual(s.setupRecord(b).object?.bool("pullupBar"), true)
        XCTAssertNotEqual(s.bar, was.bar)
        XCTAssertTrue(NoGym.at("2026-06-17", records: after([("settings:trainingSetup", s.setupRecord(b))], b)) == (true, true))
        XCTAssertTrue(NoGym.at("2026-06-17", records: b) == (true, false))
        XCTAssertTrue(NoGym.at("2026-06-17", records: bag(goals[0])) == (false, false))
    }
    func testNothingHangsInTheWarmUpEither() {
        func list(_ noBar: Bool) -> String {
            (0..<14).map { i in
                let d = Warmup.groundWarmupFor(["Pull-up", "Barbell Row"], nil, [], i, [], [], band: "high", noBar: noBar)
                return (d.move + d.prime).map(\.key).joined(separator: " ")
            }.joined(separator: " ") + " " + Warmup.groundCooldownFor("pull", [], band: "high", practiceOff: noBar ? ["hang"] : []).hold.map(\.key).joined()
        }
        XCTAssertTrue(list(false).contains("scapPull")); XCTAssertTrue(list(false).contains("passiveHang"))
        for k in ["scapPull", "activeHang", "passiveHang"] { XCTAssertFalse(list(true).contains(k)) }
    }
    /// Swapping a lift at home puts what can be done there first.
    func testASwapAtHomeStartsWithTheFloor() {
        func first(_ setup: String) -> String? { LiftSwap.recommended(for: "Barbell Row", area: "thoracic", date: "2026-06-17", records: bag(goals[1], setup: setup), content: Self.content).list.first?.name }
        XCTAssertFalse(gone.contains(first(#","bodyweightAll":true"#) ?? "Pull-up"))
        XCTAssertTrue(NoGym.hangs.contains(first(#","bodyweightAll":true,"pullupBar":true"#) ?? ""))
    }
    /// The import: every lift can be looked at, and it can all be taken out later.
    func testTheImportCanBeSeenAndTakenOut() throws {
        let d = EaseOffTests.day, r0 = EaseOffTests.records, C = EaseOffTests.content
        XCTAssertNil(HistoryImport.brought(r0))
        var h = try HistoryImport(HistoryImport.demo(day: d), day: d, records: r0, content: C)
        XCTAssertEqual(h.matches.count, h.names.count)
        XCTAssertEqual(h.matches[0], .init(typed: "Pec Deck Thing", lift: "Pec Deck Thing", sub: "Keeps its own name", sure: false))
        XCTAssertTrue(h.matches.contains(.init(typed: "Squat (Barbell)", lift: "Back Squat", sub: "Back Squat", sure: true)))
        XCTAssertEqual(h.matchTitle, "9 of 10 lifts matched")
        h.match("Squat (Barbell)", to: "Front Squat"); XCTAssertEqual(h.matched["Squat (Barbell)"], "Front Squat")
        h.keepName("Squat (Barbell)"); XCTAssertEqual(h.unmatched.count, 2)
        let r = after(h.save(day: d, records: r0, content: C).writes, r0), b = try XCTUnwrap(HistoryImport.brought(r))
        XCTAssertEqual(b.line, "90 sessions from Hevy"); XCTAssertEqual(b.ask, "Take out 90 sessions?")
        let o = b.out(records: r), gone = after(o.writes, r)
        XCTAssertEqual(gone.keys(prefix: "training:"), r0.keys(prefix: "training:"))
        XCTAssertEqual(Set(after(o.undo, gone).keys), Set(r.keys))
        XCTAssertNil(HistoryImport.brought(gone))
    }
}
