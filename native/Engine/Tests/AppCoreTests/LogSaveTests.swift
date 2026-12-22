import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The records the old app's Save writes, run in the old app on the made-up sample at the frozen
   moment and kept in native/Engine/Fixtures (made by the web probe, never by hand). */
final class LogSaveTests: XCTestCase {
    static func fixture(_ name: String) -> [String: JSONValue?] {
        let url = TrainTests.root.appendingPathComponent("native/Engine/Fixtures/\(name).json")
        let o = try! JSONParser.parse(String(contentsOf: url, encoding: .utf8)).object!
        var out: [String: JSONValue?] = [:]
        for k in o.keys { let v = o[k]!; out[k] = v == .null ? .some(nil) : .some(v.string.flatMap { try? JSONParser.parse($0) } ?? v) }
        return out
    }
    static func check(_ writes: [RecordWrite], _ want: [String: JSONValue?], file: StaticString = #filePath, line: UInt = #line) {
        var got: [String: JSONValue?] = [:]
        for w in writes { got[w.key] = w.value }
        XCTAssertEqual(Set(got.keys), Set(want.keys), file: file, line: line)
        for (k, v) in want {
            XCTAssertEqual(got[k]??.description, v?.description, k, file: file, line: line)
        }
    }

    /// The draft's Back Squat read back (4 × 5 at 107.5), two sets of the throw ticked, then Save:
    /// the untouched lifts are left out (the old app saved them as planned: WebLifting), and the
    /// week's block takes them all.
    func testStrengthSave() {
        let t = TrainMoreTests.today
        var l = LogSheet(t)
        let throwIdx = l.lifts.firstIndex { $0.name == "Medicine Ball Rotational Throw" }!
        l.lifts[throwIdx].sets[0].done = true
        l.lifts[throwIdx].sets[1].done = true
        let w = l.saveRecords(nowMs: t.day.nowMs, morningScore: 12)
        XCTAssertEqual(w.first { $0.key.hasPrefix("training:") }?.value?.object?.objects("exercises")?.map { $0.string("name") }, ["Back Squat", "Medicine Ball Rotational Throw"])
        Self.check(w, Self.fixture("web-strength-save").mapValues { $0.map { WebLifting.now($0, partly: true) } })
        // The draft as the web wrote it after those two ticks: every lift, the plan's boxes empty.
        let d = l.draftRecords(nowMs: t.day.nowMs)
        XCTAssertEqual(d.map(\.key), ["logdraft:2026-06-17:am"])
        var asWeb = d.last?.value?.object
        XCTAssertNotNil(asWeb?.object("sheet"))
        asWeb?["sheet"] = nil   // the whole sheet, beside the web's rows (LogDraftTests)
        XCTAssertEqual(asWeb.map { JSONValue.object($0).description }, #"{"rows":[{"name":"Back Squat","sets":"4","reps":"5","weight":"107.5","fail":false,"rir":"2"},{"name":"Medicine Ball Rotational Throw","sets":"2","reps":"1,1","weight":"","fail":false,"rir":""},{"name":"Barbell Row","sets":"","reps":"","weight":"","fail":false,"rir":""},{"name":"90/90 External Rotation","sets":"","reps":"","weight":"","fail":false,"rir":""}],"runMin":""}"#)
    }

    /// A logged session reopened and saved again (a corrected weight): the same record, and its
    /// note kept, as the web's applyLoggedSession puts it back in the form.
    func testCorrectionKeepsTheNote() {
        var r = TrainMoreTests.records
        r.set("training:2026-06-17:1781640000000", try! JSONParser.parse(#"{"date":"2026-06-17","slot":"am","type":"strength","timestamp":1781640000000,"notes":"gym was rammed","exercises":[{"name":"Back Squat","sets":3,"reps":5,"weight":100}]}"#))
        var t = Today(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content); t.charge = 12
        let w = LogSheet(t).saveRecords(nowMs: t.day.nowMs)
        let saved = w.first { $0.key == "training:2026-06-17:1781640000000" }?.value?.object
        XCTAssertEqual(saved?.string("notes"), "gym was rammed")
        XCTAssertEqual(saved?.number("timestamp"), 1781640000000)
        XCTAssertFalse(w.contains { $0.key.hasPrefix("training:") && $0.key != "training:2026-06-17:1781640000000" })
    }
}
