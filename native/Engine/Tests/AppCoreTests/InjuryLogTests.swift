import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Hurt something: the injury record and the plan update it offers, on the made-up sample,
   against what the old app wrote for the same form (web-injury-shoulder.json, made by the probe). */
final class InjuryLogTests: XCTestCase {
    func testShoulder() {
        let url = TrainTests.root.appendingPathComponent("native/Engine/Fixtures/web-injury-shoulder.json")
        let fx = try! JSONParser.parse(String(contentsOf: url, encoding: .utf8)).object!
        var f = InjuryLog.Form(today: "2026-06-17")
        XCTAssertEqual(InjuryLog.save(f, today: "2026-06-17", nowMs: 1781645400000).error, "Enter a body part")
        f.part = "Shoulder"
        XCTAssertEqual(InjuryLog.save(f, today: "2026-06-17", nowMs: 1781645400000).error, "Enter a severity (1-10)")
        f.severity = "7"; f.movement = "push"; f.irritability = "moderate"
        f.date = "2026-06-18"
        XCTAssertEqual(InjuryLog.save(f, today: "2026-06-17", nowMs: 1781645400000).error, "That day has not happened yet")
        f.date = "2026-06-17"
        let s = InjuryLog.save(f, today: "2026-06-17", nowMs: 1781645400000)
        XCTAssertNil(s.error)
        XCTAssertEqual(s.writes.map(\.key), ["injury:1781645400000"])
        XCTAssertEqual(s.writes[0].value?.description, fx["injury"]?.string)

        var r = TrainTests.records
        r.set(s.writes[0].key, s.writes[0].value)
        let o = InjuryLog.offer(part: "Shoulder", records: r, content: TrainMoreTests.content, today: "2026-06-17")!
        var sheet = [o.text, ""]
        for l in o.lines { sheet += [l.what, l.day] }
        sheet += [o.button.uppercased(), "NOT NOW"]
        XCTAssertEqual(sheet.joined(separator: "\n"), fx["sheet"]?.string)
        XCTAssertEqual(o.appliedToast, fx["toasts"]?.array?.first?.string)
        let want = fx["writes"]!.object!
        XCTAssertEqual(Set(o.writes.map(\.key)), Set(want.map(\.key)))
        for w in o.writes { XCTAssertEqual(w.value?.description, want[w.key]?.string, w.key) }
    }
}
