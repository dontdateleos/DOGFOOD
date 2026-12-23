import XCTest
@testable import Engine

/* One strength skill movement and one mobility skill in a workout; two skills take turns. */
final class SkillLimitTests: XCTestCase {
    struct Session { var week: Int; var tag: String; var skills: [Plan.V]; var stretches: [Plan.V] }

    static func sessions(len: Int = 60, base: String, exercise: [(String, Int)], mobility: [(String, Int)] = [], weeks: Int = 4, multi: Bool = false, web: Bool = false) -> [Session] {
        let b = base == "six days" ? ShortSessionTests.sixDays : ShortSessionTests.bases.first { $0.0 == base }!.1
        var stored = ShortSessionTests.stored(len: len, goal: "strength", base: b)
        for k in stored.keys where k.hasPrefix("goals:") {
            var g = stored[k]!
            g["skillGoals"] = .arr((exercise.map { ("exercise", $0) } + mobility.map { ("mobility", $0) }).map {
                ["skill": .str($0.1.0), "category": .str($0.0), "levelIndex": Plan.V($0.1.1), "isMaintenance": false, "startDate": .str(PlanTests.today)] })
            stored[k] = g
        }
        var ts = stored["settings:trainingSetup"]!; ts["includeMobility"] = true; ts["multiSessionOk"] = .bool(multi); stored["settings:trainingSetup"] = ts
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: stored, today: PlanTests.today)
        p.webRules = web
        _ = p.generateMultiWeekProgram(weeks, "auto")
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC")
        let monday = f.date(from: "2024-01-01")!
        return p.store.keys.filter { $0.hasPrefix("weekplan:") }.sorted().compactMap { k in
            let blk = p.store[k]!
            let day = f.date(from: String(k.split(separator: ":")[1]))!
            let d = blk["details"]
            let mob = blk["type"] == "mobility"
            guard mob ? multi : blk["type"] == "strength" && d["workoutTag"] != "metcon" else { return nil }
            return Session(week: Int(day.timeIntervalSince(monday) / 604_800), tag: mob ? "mobility" : d["workoutTag"].text,
                           skills: d["exercises"].arr.filter { $0["isSkillWork"].truthy }, stretches: (mob ? d["stretches"] : d["cooldown"]).arr.filter { $0["skill"].truthy })
        }
    }

    /// One movement of each kind at most, on every length and split.
    func testOneSkillASession() {
        for base in ["full body", "upper/lower", "six days"] {
            for len in [30, 60] {
                for s in Self.sessions(len: len, base: base, exercise: [("muscleup", 0), ("pistolsquat", 2)], mobility: [("pike", 0), ("bridge", 0)], weeks: 2) {
                    XCTAssertLessThanOrEqual(s.skills.count, 1, "\(base) \(len)")
                    XCTAssertLessThanOrEqual(Set(s.stretches.map { $0["skill"].text }).count, 1, "\(base) \(len)")
                }
            }
        }
    }
    /// Two skills take turns: over two full weeks each is trained at least three times, at three sets.
    func testSkillsTakeTurns() {
        for base in ["full body", "upper/lower"] {
            let ss = Self.sessions(base: base, exercise: [("handstand", 1), ("pistolsquat", 2)], mobility: [("pike", 0), ("bridge", 0)])
            let first = ss.map(\.week).min()!
            let two = ss.filter { $0.week == first + 1 || $0.week == first + 2 }
            for k in ["Handstand", "Pistol"] { XCTAssertGreaterThanOrEqual(two.filter { $0.skills.first?["name"].text.hasPrefix(k) ?? false }.count, 3, "\(base) \(k)") }
            for k in ["pike", "bridge"] { XCTAssertGreaterThanOrEqual(two.filter { $0.stretches.first?["skill"].text == k }.count, 3, "\(base) \(k)") }
            XCTAssertTrue(two.contains { $0.skills.first?["sets"].n0 == 3 })
            // The mobility skill keeps its sets on every day of a 60-minute week.
            XCTAssertTrue(two.allSatisfy { ($0.stretches.first?["sets"].n0 ?? 0) >= 3 }, base)
        }
    }
    /// The old rules still place every skill on every day (the golden plans).
    func testOldRulesPlaceAll() {
        let ss = Self.sessions(base: "full body", exercise: [("handstand", 1), ("pistolsquat", 2)], weeks: 1, web: true)
        XCTAssertTrue(ss.contains { $0.skills.count == 2 })
    }
    /// With two-a-days on, the evening block has one skill too.
    func testTwoADayBlocksHoldOneSkill() {
        for s in Self.sessions(base: "full body", exercise: [], mobility: [("pike", 0), ("bridge", 0)], weeks: 2, multi: true) where s.tag == "mobility" {
            XCTAssertLessThanOrEqual(Set(s.stretches.map { $0["skill"].text }).count, 1)
        }
    }
}
