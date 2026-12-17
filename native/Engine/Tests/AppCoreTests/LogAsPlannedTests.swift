import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Held Start (logTodayAsPlanned) on the made-up sample with nothing under way: the sheet saved
   untouched, against what the old app wrote (web-log-as-planned.json, made by the probe). */
final class LogAsPlannedTests: XCTestCase {
    func testHoldStart() {
        let url = TrainTests.root.appendingPathComponent("native/Engine/Fixtures/web-log-as-planned.json")
        let want = try! JSONParser.parse(String(contentsOf: url, encoding: .utf8)).object!["writes"]!.object!
        let t = StackTests.today { r in for k in r.keys where k.hasPrefix("logging:") || k.hasPrefix("logdraft:") { r.set(k, nil) } }
        let w = LogSheet(t).saveRecords(nowMs: 1781645400000, morningScore: 12)
        var got: [String: JSONValue?] = [:]
        for x in w { got[x.key] = x.value }
        let changed = got.filter { t.records[$0.key] != $0.value }
        XCTAssertEqual(Set(changed.keys), Set(want.map(\.key)))
        for m in want { XCTAssertEqual(got[m.key]??.description, m.value.string, m.key) }
    }
}
