import Foundation
import XCTest
@testable import StoreCore

/* Restore and sample data never mix (made-up records only). */
final class RestoreSampleTests: XCTestCase {
    static let on = JSONValue.object(JSONObject([("__raw", .string("1"))]))
    static func rec(_ n: Double) -> JSONValue { .object(JSONObject([("x", .number(n))])) }

    func testAFileSavedWithSampleDataOnIsRefused() {
        let file = BackupFile(entries: JSONObject([("entry:2026-06-16", Self.rec(1)), (SampleKeys.flag, Self.on)]))
        XCTAssertThrowsError(try Migration.restoreRecords(from: file, existing: ["entry:2026-06-01"], sampleOn: false)) { e in
            XCTAssertEqual(e as? RestoreRefused, .sampleFile)
        }
    }

    func testTheFlagIsNeverRestoredEvenWhenOff() throws {
        let file = BackupFile(entries: JSONObject([("entry:2026-06-16", Self.rec(1)), (SampleKeys.flag, .object(JSONObject([("__raw", .string("0"))])))]))
        let r = try Migration.restoreRecords(from: file, existing: [], sampleOn: false)
        XCTAssertEqual(r.records.map(\.key), ["entry:2026-06-16"])
        XCTAssertTrue(r.deletes.isEmpty)
        XCTAssertEqual(r.report.imported, 1)
    }

    func testARealFileReplacesSampleData() throws {
        let existing: [String: JSONValue] = [SampleKeys.flag: Self.on, "entry:2026-06-10": Self.rec(1), "training:2026-06-10:1": Self.rec(2),
                                             "appearance:theme": Self.rec(3), "studio:mode": Self.rec(4), "installKey": Self.rec(5), "entry:2026-06-16": Self.rec(6)]
        let file = BackupFile(entries: JSONObject([("entry:2026-06-16", Self.rec(7)), ("goals:2026-06-01", Self.rec(8))]))
        let r = try Migration.restoreRecords(from: file, existing: Array(existing.keys), sampleOn: SampleKeys.isOn(existing[SampleKeys.flag]))
        XCTAssertEqual(r.records.map(\.key), ["entry:2026-06-16", "goals:2026-06-01"])
        XCTAssertEqual(r.deletes, ["entry:2026-06-10", SampleKeys.flag, "training:2026-06-10:1"])
    }

    func testNoSampleNothingDeleted() throws {
        let file = BackupFile(entries: JSONObject([("entry:2026-06-16", Self.rec(7))]))
        XCTAssertTrue(try Migration.restoreRecords(from: file, existing: ["entry:2026-06-10"], sampleOn: false).deletes.isEmpty)
    }

    func testFlagValues() {
        XCTAssertTrue(SampleKeys.isOn(Self.on)); XCTAssertTrue(SampleKeys.isOn(.string("true"))); XCTAssertTrue(SampleKeys.isOn(.number(JSONNumber(1))))
        XCTAssertFalse(SampleKeys.isOn(nil)); XCTAssertFalse(SampleKeys.isOn(.string("0")))
    }
}
