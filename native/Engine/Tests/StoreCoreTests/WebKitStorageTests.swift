import Foundation
import XCTest
import StoreCore
@testable import WebKitStorage

/* The old app's own storage, read from a made-up WebKit localStorage file built here: the same
   table and UTF-16LE values WebKit writes, holding exactly what the sample export holds. */
final class WebKitStorageTests: XCTestCase {
    var library: URL!

    override func setUpWithError() throws {
        library = FileManager.default.temporaryDirectory.appendingPathComponent("lib-\(UUID().uuidString)/Library")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: library.deletingLastPathComponent()) }

    /// What the sample's phone would hold in localStorage: each key's stored string.
    static func sampleItems() -> [(key: String, value: String)] {
        Fixtures.sample.entries.members.map { ($0.key, BackupFile.storageString(for: $0.value)) }
    }

    /// macOS temp folders show as both /var/... and /private/var/...; compare the real path.
    /// One spelling of a path: a Mac's temporary folder is /var or /private/var depending on
    /// whether the file exists yet.
    static func real(_ u: URL) -> String {
        let p = u.resolvingSymlinksInPath().standardizedFileURL.path
        return p.hasPrefix("/private/") ? String(p.dropFirst(8)) : p
    }

    func testBothLayoutsReadBackAsTheSampleExport() throws {
        // A snapshot the export leaves out, and an empty value, around the sample's keys.
        let items = [("snapshot:1780000000000", #"{"at":1780000000000,"reason":"before import","data":{}}"#)]
            + Self.sampleItems() + [("zz:empty", "")]
        for layout in [LocalStorageFixture.Layout.legacy, .current] {
            try? FileManager.default.removeItem(at: library.appendingPathComponent("WebKit"))
            let url = try LocalStorageFixture.write(items, library: library, layout: layout)
            XCTAssertEqual(WebKitLocalStorage.candidates(library: library).map(Self.real), [Self.real(url)], "\(layout)")
            let read = try WebKitLocalStorage.readItems(at: url)
            XCTAssertEqual(read.map(\.key), items.map(\.0))
            XCTAssertEqual(read.map(\.value), items.map(\.1))
            var file = try WebKitLocalStorage.backupFile(at: url)
            XCTAssertEqual(file["zz:empty"], .object(JSONObject([("__raw", .string(""))])))
            file["zz:empty"] = nil
            XCTAssertEqual(file.entries, Fixtures.sample.entries, "\(layout)")
            XCTAssertEqual(file.data(), Fixtures.sampleData, "\(layout)")
            // And the same records as the file.
            XCTAssertEqual(Migration.records(from: file).records, Migration.records(from: Fixtures.sample).records)
        }
    }

    /// Stored strings that JavaScript would reorder (integer-like keys) come out in its order.
    func testStoredStringsTakeJavaScriptKeyOrder() throws {
        let url = try LocalStorageFixture.write([("settings:weightPhase", #"{"decided":{"b":1,"4":{"due":"x"},"3":{}}}"#)],
                                                library: library, layout: .current)
        let f = try WebKitLocalStorage.backupFile(at: url)
        XCTAssertEqual(JSONWriter.compact(f["settings:weightPhase"]!), #"{"decided":{"3":{},"4":{"due":"x"},"b":1}}"#)
    }

    func testTheLoginKeyIsNeverRead() {
        XCTAssertFalse(WebKitLocalStorage.shouldRead(key: KeyCatalog.loginKey))
        XCTAssertTrue(WebKitLocalStorage.shouldRead(key: "sync:state"))
    }

    /// What Start fresh, and a launch thirty days after the import, remove: each of the old app's files with
    /// its logs, and nothing of another site's. Never before an import.
    func testLeftoversAreTheCandidatesWithTheirLogs() throws {
        XCTAssertEqual(WebKitLocalStorage.leftovers(library: library), [])
        let legacy = try LocalStorageFixture.write([("a", "1")], library: library, layout: .legacy)
        let current = try LocalStorageFixture.write([("a", "1")], library: library, layout: .current)
        let other = library.appendingPathComponent("WebKit/WebsiteData/Default/OtherHash/OtherHash/LocalStorage")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: current, to: other.appendingPathComponent(WebKitLocalStorage.currentFileName))
        try Data("https\u{0}example.com".utf8).write(to: other.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("origin"))
        try Data("log".utf8).write(to: URL(fileURLWithPath: current.path + "-wal"))
        let left = WebKitLocalStorage.leftovers(library: library).map(Self.real)
        XCTAssertEqual(left, [current, legacy].flatMap { [Self.real($0), Self.real($0) + "-wal", Self.real($0) + "-shm"] })
        XCTAssertFalse(left.contains { $0.contains("OtherHash") })
        // Removing them (the app's part) leaves nothing to find, and the other site's file where it was.
        for u in WebKitLocalStorage.leftovers(library: library) { try? FileManager.default.removeItem(at: u) }
        XCTAssertEqual(WebKitLocalStorage.candidates(library: library), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: current.path + "-wal"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.appendingPathComponent(WebKitLocalStorage.currentFileName).path))

        let now = Date(timeIntervalSince1970: 1_781_680_000)
        XCTAssertFalse(WebKitLocalStorage.leftoversDue(importedAt: nil, now: now), "never before an import")
        XCTAssertFalse(WebKitLocalStorage.leftoversDue(importedAt: now.addingTimeInterval(-29.9 * 86_400), now: now))
        XCTAssertTrue(WebKitLocalStorage.leftoversDue(importedAt: now.addingTimeInterval(-30 * 86_400), now: now))
        XCTAssertFalse(WebKitLocalStorage.leftoversDue(importedAt: now.addingTimeInterval(86_400), now: now), "a clock set back")
    }

    func testNewerLayoutWithTheCapacitorOriginComesFirst() throws {
        let legacy = try LocalStorageFixture.write([("a", "1")], library: library, layout: .legacy)
        let current = try LocalStorageFixture.write([("a", "1")], library: library, layout: .current)
        // Another site's storage, with more rows, comes last.
        let other = library.appendingPathComponent("WebKit/WebsiteData/Default/OtherHash/OtherHash/LocalStorage")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: current, to: other.appendingPathComponent(WebKitLocalStorage.currentFileName))
        try Data("https\u{0}example.com".utf8).write(to: other.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("origin"))
        let found = WebKitLocalStorage.candidates(library: library)
        XCTAssertEqual(found.count, 2, "another site's storage, holding none of the app's keys, is no candidate")
        XCTAssertEqual(found.first.map(Self.real), Self.real(current))
        XCTAssertEqual(Self.real(found[1]), Self.real(legacy))
        XCTAssertEqual(WebKitLocalStorage.candidates(library: library.appendingPathComponent("nowhere")), [])
    }

    // MARK: the switch: the Swift app opens in the old app's container

    /// Every file under Library/WebKit, with its bytes and modification time.
    func snapshot() throws -> [String: (Data, Date)] {
        var out: [String: (Data, Date)] = [:]
        let root = library.appendingPathComponent("WebKit")
        let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])
        while let u = e?.nextObject() as? URL {
            guard (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let a = try FileManager.default.attributesOfItem(atPath: u.path)
            out[Self.real(u)] = (try Data(contentsOf: u), a[.modificationDate] as! Date)
        }
        return out
    }

    /// Reading the old app's storage never writes to it, in either layout, even while a
    /// connection holds rows in the write-ahead log (as WebKit does): the rows are read, and
    /// every file under Library/WebKit has the same bytes and time afterwards, with none added.
    func testReadingNeverChangesTheOldAppsFiles() throws {
        for layout in [LocalStorageFixture.Layout.legacy, .current] {
            try? FileManager.default.removeItem(at: library.appendingPathComponent("WebKit"))
            let url = try LocalStorageFixture.write([("entry:2026-06-16", #"{"durationHrs":7.5}"#)], library: library, layout: layout)
            let open = try LocalStorageFixture.OpenWriter(url, adding: [("settings:units", "metric"), ("sync:cloud:session", #"{"access_token":"made-up"}"#)])
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path + "-wal"), "\(layout): rows should sit in the log")
            let before = try snapshot()
            Thread.sleep(forTimeInterval: 1.1)    // a write would move the modification time
            let found = WebKitLocalStorage.candidates(library: library)
            XCTAssertEqual(found.map(Self.real), [Self.real(url)])
            let file = try WebKitLocalStorage.backupFile(at: url)
            XCTAssertEqual(file.keys, ["entry:2026-06-16", "settings:units"], "\(layout): the logged row is read; the login is not")
            let after = try snapshot()
            XCTAssertEqual(Set(after.keys), Set(before.keys), "\(layout): no file added or removed")
            for (k, v) in before {
                XCTAssertEqual(after[k]?.0, v.0, "\(layout): \(k) changed")
                XCTAssertEqual(after[k]?.1, v.1, "\(layout): \(k) was touched")
            }
            open.close()
        }
    }

    /// iOS 17 moves the older layout's file into the newer layout and may leave the old one
    /// behind. When the newer file's origin cannot be read, the newer file still wins.
    func testAStaleOlderFileLosesToANewerOne() throws {
        let legacy = try LocalStorageFixture.write([("entry:2026-01-01", "{}")], library: library, layout: .legacy)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86_400 * 30)], ofItemAtPath: legacy.path)
        let current = try LocalStorageFixture.write([("entry:2026-06-16", "{}")], library: library, layout: .current)
        // An origin file in a shape this reader does not know.
        try Data([0, 1, 2, 3]).write(to: current.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("origin"))
        let found = WebKitLocalStorage.candidates(library: library)
        XCTAssertEqual(found.map(Self.real), [Self.real(current), Self.real(legacy)])
    }

    /// Device state the import leaves out goes to the Swift app's own device settings; the
    /// login never does.
    func testOldAppDeviceStateCarriesOver() throws {
        let items: [(key: String, value: String)] = [
            ("settings:nativeHealth", "on"),
            ("settings:nativeHealthLastSync", "2026-06-17T05:10:00.000Z"),
            ("settings:healthWeightSeen", #"{"checked":"2026-06-17","days":14,"latest":null}"#),
            ("settings:lastExport", #"{"at":1781000000000}"#),
            ("scoreLog:2026-06-17", #"[{"at":1781650000000,"s":71}]"#),
            ("scoreLog:2026-06-01", #"[{"at":1780000000000,"s":60}]"#),
            ("sync:cloud:session", #"{"access_token":"made-up"}"#),
            ("sync:state", #"{"on":true}"#),
        ]
        let url = try LocalStorageFixture.write(items, library: library, layout: .current)
        let carry = OldAppDevice.carry(try WebKitLocalStorage.backupFile(at: url), today: "2026-06-17")
        XCTAssertEqual(carry["pm.healthConnected"], .bool(true))
        XCTAssertEqual(carry["pm.healthLastSync"], .double(1781673000000))
        XCTAssertEqual(carry["pm.healthWeightSeen"], .string(#"{"checked":"2026-06-17","days":14,"latest":null}"#))
        XCTAssertEqual(carry["pm.lastExport"], .double(1781000000000))
        // The score readouts were cut: their samples stay behind.
        XCTAssertNil(carry["pm.scoreLog.2026-06-17"])
        XCTAssertEqual(carry.count, 4)
        XCTAssertFalse(carry.values.contains { if case .string(let s) = $0 { return s.contains("access_token") }; return false })
        XCTAssertTrue(OldAppDevice.carry(BackupFile(), today: "2026-06-17").isEmpty)
    }

    /// An empty database in the newer layout (origin matched, so it comes first) must not stand
    /// in for the older file that still holds the data.
    func testAnEmptyNewerFileDoesNotHideTheData() throws {
        try LocalStorageFixture.write(Self.sampleItems(), library: library, layout: .legacy)
        try LocalStorageFixture.write([], library: library, layout: .current)
        XCTAssertEqual(WebKitLocalStorage.candidates(library: library).count, 2)
        XCTAssertEqual(try WebKitLocalStorage.oldAppFile(library: library)?.entries, Fixtures.sample.entries)
        // Only files with nothing the import keeps: nothing to import.
        try FileManager.default.removeItem(at: library.appendingPathComponent("WebKit"))
        try LocalStorageFixture.write([("sync:cloud:session", "secret"), ("eyes:calm", "1")], library: library, layout: .current)
        XCTAssertNil(try WebKitLocalStorage.oldAppFile(library: library))
    }
}
