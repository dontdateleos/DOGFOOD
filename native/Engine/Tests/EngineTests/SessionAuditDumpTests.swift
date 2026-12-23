import Foundation
import XCTest
@testable import Engine

/// AUDIT_DUMP=path writes every generated day (two weeks) for each length, goal and made-up
/// history as JSON lines, for auditing the planner by hand. Skipped otherwise.
final class SessionAuditDumpTests: XCTestCase {
    func testDump() throws {
        guard let path = ProcessInfo.processInfo.environment["AUDIT_DUMP"] else { throw XCTSkip("AUDIT_DUMP not set") }
        var out = ""
        for len in [20, 30, 45, 60, 75, 90] {
            for goal in ["strength", "hypertrophy"] {
                for (name, base) in ShortSessionTests.bases + [("six days", ShortSessionTests.sixDays)] {
                    let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries,
                                         stored: ShortSessionTests.stored(len: len, goal: goal, base: base), today: PlanTests.today)
                    _ = p.generateMultiWeekProgram(2, "auto")
                    for k in p.store.keys.filter({ $0.hasPrefix("weekplan:") }).sorted() {
                        let b = p.store[k]!
                        let est = p.estimateDuration(b, sessionLength: Double(len)) ?? -1
                        out += "{\"len\":\(len),\"goal\":\"\(goal)\",\"base\":\"\(name)\",\"date\":\"\(k)\",\"est\":\(est),\"block\":\(b.json)}\n"
                    }
                }
            }
        }
        try out.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
