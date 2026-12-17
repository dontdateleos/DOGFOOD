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
    static func real(_ u: URL) -> String { u.resolvingSymlinksInPath().standardizedFileURL.path }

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

    func testNewerLayoutWithTheCapacitorOriginComesFirst() throws {
        let legacy = try LocalStorageFixture.write([("a", "1")], library: library, layout: .legacy)
        let current = try LocalStorageFixture.write([("a", "1")], library: library, layout: .current)
        // Another site's storage, with more rows, comes last.
        let other = library.appendingPathComponent("WebKit/WebsiteData/Default/OtherHash/OtherHash/LocalStorage")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: current, to: other.appendingPathComponent(WebKitLocalStorage.currentFileName))
        try Data("https\u{0}example.com".utf8).write(to: other.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("origin"))
        let found = WebKitLocalStorage.candidates(library: library)
        XCTAssertEqual(found.count, 3)
        XCTAssertEqual(found.first.map(Self.real), Self.real(current))
        XCTAssertEqual(Self.real(found[1]), Self.real(legacy))
        XCTAssertEqual(WebKitLocalStorage.candidates(library: library.appendingPathComponent("nowhere")), [])
    }
}
