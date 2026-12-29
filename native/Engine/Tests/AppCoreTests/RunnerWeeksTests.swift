import XCTest
import StoreCore
import Engine
@testable import AppCore

/* A runner whose weeks are made one at a time (made-up people), as the audit of 2026-12-28 found them:
   the kilometres shrank, a bad knee ran more than a sore one, a first week ran past "2 km". */
final class RunnerWeeksTests: XCTestCase {
    static let content = RecoverFuelTests.content
    private func at(_ d: String) -> AppDay { AppDay(today: d, nowMs: Double(Day.number(d)!) * 864e5, timeZone: TimeZone(identifier: "UTC")!) }
    private func j(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    private func start(goal: String, days: String = "[\"Mon\",\"Tue\",\"Thu\",\"Sat\"]", length: String = "60") -> RecordBag {
        RecordBag([(key: "settings:trainingSetup", value: j("{\"availableDays\":\(days),\"sessionLength\":\"\(length)\",\"multiSessionOk\":false}")),
                   (key: "goals:2026-01-01", value: j("{\"date\":\"2026-01-01\",\"list\":[\(goal)]}"))])
    }
    private func ran(_ d: String, _ km: Double, _ r: inout RecordBag) {
        r.set("training:\(d):am", j("{\"date\":\"\(d)\",\"type\":\"run\",\"distanceKm\":\(km),\"durationMin\":\(km * 6),\"runType\":\"easy\"}"))
    }
    private func history(_ kms: [Double], _ r: inout RecordBag) {
        for w in 1...4 { for (i, k) in kms.enumerated() { ran(Day.shift("2026-01-05", -7 * w + [0, 1, 3, 5][i]), k, &r) } }
    }
    /// The week from `monday` made on its own: what it runs, day by day.
    private func week(_ monday: String, _ r: inout RecordBag) -> [(date: String, km: Double)] {
        var s = ProgramSetup(day: at(monday), records: r, content: Self.content); s.weeks = 1
        for w in s.generate(day: at(monday), records: r, content: Self.content).writes { r.set(w.key, w.value) }
        return (0..<7).flatMap { i -> [(String, Double)] in
            let d = Day.shift(monday, i)
            return ["am", "pm"].compactMap { r.object("weekplan:\(d):\($0)") }.compactMap { b in
                guard b.string("type") == "run", let k = b.object("details")?.number("distanceKm") else { return nil }
                return (d, k)
            }
        }
    }

    func testWeeksMadeOneAtATimeBuild() {
        var r = start(goal: "{\"type\":\"running\",\"targetDistance\":42.2,\"raceDate\":\"2026-04-26\"}")
        history([7, 7, 8, 10], &r)
        ran("2025-12-20", 16, &r)
        var totals: [Double] = [], longest = 0.0
        for w in 0..<12 {
            let m = Day.shift("2026-01-05", 7 * w), runs = week(m, &r)
            totals.append(runs.reduce(0) { $0 + $1.km }); longest = max(longest, runs.map(\.km).max() ?? 0)
            for x in runs { ran(x.date, x.km, &r) }
        }
        XCTAssertGreaterThan(totals.suffix(4).max()!, totals[1] * 1.1)
        XCTAssertGreaterThan(longest, 17)
        // Never a jump: no week more than a fifth over the biggest before it (the first is a planned easy week).
        for i in 2..<totals.count { XCTAssertLessThan(totals[i], totals[..<i].max()! * 1.2, "week \(i + 1)") }
    }

    func testAWorseInjuryNeverRunsMore() {
        for base in [[4.0, 4, 4, 6], [6, 6, 6, 10]] {
            var totals: [Double] = []
            for sev in [0, 4, 5, 8] {
                var r = start(goal: "{\"type\":\"running\"}"); history(base, &r)
                if sev > 0 { r.set("injury:1", j("{\"id\":\"1\",\"part\":\"Knee\",\"type\":\"general\",\"date\":\"2026-01-04\",\"initialSeverity\":\(sev),\"irritability\":\"moderate\"}")) }
                totals.append(week("2026-01-05", &r).reduce(0) { $0 + $1.km })
            }
            for i in 1..<totals.count { XCTAssertLessThanOrEqual(totals[i], totals[i - 1] * 1.01 + 0.5) }
            XCTAssertLessThan(totals[3], totals[0] * 0.85)
        }
    }

    func testAFirstWeekStaysNearWhatYouCanRun() {
        for km in [2.0, 5] {
            var r = start(goal: "{\"type\":\"running\"}", days: "[\"Mon\",\"Wed\",\"Sat\"]")
            r.set("settings:runStartingPoint", j("{\"longestKm\":\(km),\"perWeek\":2}"))
            let w = week("2026-01-05", &r)
            XCTAssertFalse(w.isEmpty)
            for x in w { XCTAssertLessThanOrEqual(x.km, km * 1.1 + 0.01) }
        }
    }

    func testSundayPlansNextWeek() {
        var r = start(goal: "{\"type\":\"hypertrophy\"}", days: "[\"Mon\",\"Wed\",\"Fri\"]")
        var s = ProgramSetup(day: at("2026-01-11"), records: r, content: Self.content); s.weeks = 1
        let g = s.generate(day: at("2026-01-11"), records: r, content: Self.content)
        XCTAssertFalse(g.failed); XCTAssertEqual(g.message, "Next week planned")
        for w in g.writes { r.set(w.key, w.value) }
        XCTAssertNotNil(r["weekplan:2026-01-12:am"] ?? r["weekplan:2026-01-12:pm"])
    }

    func testACalfInjuryLightensCalfWorkAndNamesArePlain() {
        var r = start(goal: "{\"type\":\"hypertrophy\"}")
        r.set("injury:1", j("{\"id\":\"1\",\"part\":\"Calf / Achilles\",\"type\":\"general\",\"date\":\"2026-01-04\",\"initialSeverity\":9,\"irritability\":\"high\"}"))
        var s = ProgramSetup(day: at("2026-01-05"), records: r, content: Self.content); s.weeks = 4; s.lifts = 4
        for w in s.generate(day: at("2026-01-05"), records: r, content: Self.content).writes where w.key.hasPrefix("weekplan:") {
            for e in w.value?.object?.object("details")?.objects("exercises") ?? [] {
                let n = e.string("name") ?? ""
                XCTAssertFalse(n.contains("varied"), n)
                if w.key < "weekplan:2026-01-12", e.bool("injuryFlagged") != true { XCTAssertFalse(n.contains("Calf Raise"), n) }
            }
        }
    }
}
