import XCTest
import Foundation
@testable import AppCore
import StoreCore

/* Pre-release audit (docs/swift/AUDIT.md): what native writes must be what the old app holds,
   byte for byte, because the export file and the account backup carry the old app's strings. */
final class AuditTests: XCTestCase {
    /// localStorage.setItem(key, "off") holds the bare text; its export is {"__raw":"off"}, and
    /// "1" / "1990" read back as numbers. A native write of a bare string becomes the same.
    func testBareStringsAreStoredAsTheWebStoresThem() {
        func stored(_ s: String) -> String { BackupFile.storageString(for: RecordBag.storedForm(.string(s))) }
        XCTAssertEqual(stored("off"), "off")
        XCTAssertEqual(stored("balanced"), "balanced")
        XCTAssertEqual(stored("2026-06-17"), "2026-06-17")
        XCTAssertEqual(stored("1"), "1")
        XCTAssertEqual(stored("1990"), "1990")
        XCTAssertEqual(JSONWriter.compact(RecordBag.storedForm(.string("off"))), #"{"__raw":"off"}"#)
        // Without it, the old app would read back a quoted string ("\"off\"" is not 'off').
        XCTAssertEqual(BackupFile.storageString(for: .string("off")), "\"off\"")
        // Objects, arrays and numbers are left alone.
        let o = JSONValue.object(JSONObject([("w", .string("kg"))]))
        XCTAssertEqual(RecordBag.storedForm(o), o)
        XCTAssertEqual(RecordBag.storedForm(.number(3)), .number(3))
        // The sample's own bare settings read the same in that form.
        let file = try! BackupFile(contentsOf: TrainTests.root.appendingPathComponent("spec/backup-sample.json"))
        for k in ["settings:smartRest", "settings:haptics", "settings:goalProfile", "studio:mode", "studio:contours",
                  "settings:strengthStandardSex", "settings:birthYear", "settings:workoutReminders", "celebrated:streak:7"] {
            let v = file[k]!
            let s = BackupFile.storageString(for: v)
            XCTAssertEqual(RecordBag.storedForm(.string(s)), v, k)
        }
    }

    /// smartRestOn(): anything but `off` is on, so a phone that never touched it has smart rest
    /// on, and Settings must say so. workoutReminders: the web keeps '1' / '0'.
    func testSettingsTogglesReadAsTheWeb() {
        XCTAssertTrue(SettingsScreen(records: RecordBag()).smartRest)
        XCTAssertFalse(SettingsScreen(records: RecordBag([("settings:smartRest", .object(JSONObject([("__raw", .string("off"))])))])).smartRest)
        XCTAssertTrue(SettingsScreen(records: RecordBag([("settings:smartRest", .object(JSONObject([("__raw", .string("on"))])))])).smartRest)
        XCTAssertTrue(SettingsScreen(records: RecordBag([("settings:workoutReminders", RecordBag.storedForm(.string("1")))])).workoutReminders)
        XCTAssertFalse(SettingsScreen(records: RecordBag([("settings:workoutReminders", RecordBag.storedForm(.string("0")))])).workoutReminders)
        XCTAssertFalse(SettingsScreen(records: RecordBag()).workoutReminders)
    }
}

/* Restore's undo copy puts the store back exactly as it was. */
final class RestoreUndoTests: XCTestCase {
    func testUndoPutsTheStoreBack() throws {
        let before = RecoverFuelTests.records
        let snapshot = BackupFile(entries: JSONObject(before.keys.map { ($0, before[$0]!) }))
        // A restore: one key changed, one added; the undo must undo both and nothing else.
        var after = before
        after.set("entry:2026-06-16", .object(JSONObject([("durationHrs", .number(4))])))
        after.set("entry:2020-01-01", .object(JSONObject([("durationHrs", .number(8))])))
        let w = RestoreUndo.writes(current: after, snapshot: snapshot)
        XCTAssertEqual(Set(w.map(\.key)), ["entry:2026-06-16", "entry:2020-01-01"])
        for (k, v) in w { after.set(k, v) }
        XCTAssertEqual(after.values, before.values)
        XCTAssertTrue(RestoreUndo.writes(current: before, snapshot: snapshot).isEmpty)
    }
}
