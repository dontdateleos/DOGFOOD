#if canImport(SwiftData)
import Foundation
import SwiftData
import XCTest
import StoreCore
import WebKitStorage
@testable import Store

/* The SwiftData store, on Apple platforms only (macOS in CI). In-memory containers; the sample
   is spec/backup-sample.json. The same round trips without SwiftData run on Linux in
   StoreCoreTests; these check that SwiftData keeps every record and payload as it was given. */
final class StoreTests: XCTestCase {
    static let root: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let sampleData = try! Data(contentsOf: root.appendingPathComponent("spec/backup-sample.json"))
    static let sample = try! BackupFile(data: sampleData)
    static let privateExportURL = root.appendingPathComponent("native/Engine/Tests/Private/export.json")

    /// The sample's keys the importer leaves out (as in StoreCoreTests' Fixtures.sampleLeftOut).
    static let leftOut: Set<String> = [
        "settings:lastExport", "settings:updateValidator", "settings:nativeHealthLastSync",
        "settings:nativeHealthAuth", "settings:healthWriteDenied", "settings:healthWeightSeen",
        "scoreLog:2026-06-17", "plan:2026-06-17", "testdata:seeded",
        "firstLightSeen", "dev", "flow:auto", "cardStack:open", "collapsed:recovery", "df_sess0", "purge:last",
        "shell2:off", "mind:run", "installKey",
        "eyes:calm", "eyes:lastScore", "eyes:anim", "eyes:lastOpen", "eyes:paths",
        "sync:state", "sync:personal", "sync:history", "bk:meta", "bk:ts", "bk:offer",
        "collapsed:warmup", "entry:",
    ]

    func freshContext() throws -> ModelContext {
        ModelContext(try DataStore.container(inMemory: true))
    }

    func expectedExport(of file: BackupFile, leftOut: Set<String>) -> BackupFile {
        var f = file
        for k in leftOut { f[k] = nil }
        return f
    }

    func testImportThenExportIsTheSampleMinusTheDroppedKeys() throws {
        let ctx = try freshContext()
        let report = try StoreImporter(context: ctx).importBackup(Self.sample)
        XCTAssertEqual(Set(report.leftOut), Self.leftOut)
        XCTAssertEqual(report.unknown, [])
        let out = try StoreExporter(context: ctx).backupFile()
        let expected = expectedExport(of: Self.sample, leftOut: Self.leftOut)
        XCTAssertEqual(out.entries, expected.entries)
        XCTAssertEqual(out.data(), expected.data())

        // Typed fields for queries.
        let training = try StoreExporter(context: ctx).records(family: "training")
        XCTAssertEqual(training.count, Self.sample.keys.filter { $0.hasPrefix("training:") }.count)
        XCTAssertEqual(Set(training.map(\.uuid)).count, training.count)
        let s11 = training.first { $0.key.hasSuffix(":s11") }
        XCTAssertEqual(s11?.legacyId, "s11")
        XCTAssertEqual(s11?.date, "2026-06-06")
        let runs = try ctx.fetch(FetchDescriptor<ImportRun>())
        XCTAssertEqual(runs.count, 1)
        XCTAssertEqual(Set(runs[0].dropped + runs[0].skipped), Self.leftOut)
    }

    func testRoundTripIsAFixedPoint() throws {
        let a = try freshContext()
        try StoreImporter(context: a).importBackup(Self.sample)
        let once = try StoreExporter(context: a).backupFile()
        let b = try freshContext()
        try StoreImporter(context: b).importBackup(once)
        let twice = try StoreExporter(context: b).backupFile()
        XCTAssertEqual(once.data(), twice.data())
        // Importing the same file again into the same store changes nothing either.
        let uuids = try a.fetch(FetchDescriptor<StoredRecord>()).map(\.uuid)
        try StoreImporter(context: a).importBackup(Self.sample)
        XCTAssertEqual(try StoreExporter(context: a).backupFile().data(), once.data())
        let uuidsAfter = try a.fetch(FetchDescriptor<StoredRecord>()).map(\.uuid)
        XCTAssertEqual(Set(uuidsAfter), Set(uuids))
    }

    func testEditingThroughAViewKeepsEverythingElse() throws {
        let ctx = try freshContext()
        try StoreImporter(context: ctx).importBackup(Self.sample)
        let rec = try StoreExporter(context: ctx).records(family: "bodymetrics").first!
        let before = rec.value
        var view = BodyMetricsView(rec.value)!
        view.weight = 64.9
        rec.value = view.value
        try ctx.save()
        let out = try StoreExporter(context: ctx).backupFile()
        var expected = expectedExport(of: Self.sample, leftOut: Self.leftOut)
        var o = before.object!
        o["weight"] = .number(64.9)
        expected[rec.key] = .object(o)
        XCTAssertEqual(out.data(), expected.data())
    }

    /// The final build's first launch: the old app's WebKit localStorage (made up here, UTF-16LE
    /// values) imports to the same records as the matching export file, and only once.
    func testWebKitLocalStorageImportsLikeTheExportFile() throws {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent("lib-\(UUID().uuidString)/Library")
        defer { try? FileManager.default.removeItem(at: library.deletingLastPathComponent()) }
        let items = [("snapshot:1780000000000", #"{"at":1780000000000,"reason":"before import","data":{}}"#)]
            + Self.sample.entries.members.map { ($0.key, BackupFile.storageString(for: $0.value)) }
        try LocalStorageFixture.write(items, library: library, layout: .current)

        let fromWebKit = try freshContext()
        let report = try StoreImporter(context: fromWebKit).importFromOldAppOnFirstLaunch(library: library)
        XCTAssertEqual(Set(report?.leftOut ?? []), Self.leftOut)
        XCTAssertNil(try StoreImporter(context: fromWebKit).importFromOldAppOnFirstLaunch(library: library), "imported twice")

        let fromFile = try freshContext()
        try StoreImporter(context: fromFile).importBackup(Self.sample)

        let a = try StoreExporter(context: fromWebKit).records(), b = try StoreExporter(context: fromFile).records()
        XCTAssertEqual(a, b)
        XCTAssertEqual(try StoreExporter(context: fromWebKit).backupFile().data(), try StoreExporter(context: fromFile).backupFile().data())
    }

    /// The first launch hands the old storage to `carry` before importing it, and never imports
    /// over records this app already holds (a store that has been used, or that a restore filled):
    /// it only adds the keys the store lacks, once. After Start fresh it adds nothing.
    func testFirstLaunchCarriesDeviceStateAndNeverWritesOverRecords() throws {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent("lib-\(UUID().uuidString)/Library")
        defer { try? FileManager.default.removeItem(at: library.deletingLastPathComponent()) }
        try LocalStorageFixture.write([("settings:nativeHealth", "on"), ("entry:2026-06-16", #"{"durationHrs":7}"#)], library: library, layout: .legacy)

        let used = try freshContext()
        try StoreImporter(context: used).importBackup(BackupFile(entries: JSONObject([("entry:2026-06-16", .object(JSONObject([("durationHrs", .number(8))])))])))
        let merged = try StoreImporter(context: used).importFromOldAppOnFirstLaunch(library: library, carry: { _ in XCTFail("carried") })
        XCTAssertEqual(merged?.alreadyHere, ["entry:2026-06-16"])
        XCTAssertEqual(merged?.imported, 1)
        let recs = try StoreExporter(context: used).records()
        XCTAssertEqual(recs.first { $0.key == "entry:2026-06-16" }?.payload, #"{"durationHrs":8}"#)
        XCTAssertEqual(Set(recs.map(\.key)), ["settings:nativeHealth", "entry:2026-06-16"])
        XCTAssertNil(try StoreImporter(context: used).importFromOldAppOnFirstLaunch(library: library), "imported twice")
        // The old app's files may go thirty days after the import, and never before one.
        XCTAssertNotNil(try StoreImporter(context: used).oldAppImportedAt())
        XCTAssertFalse(StoreImporter(context: used).oldAppFilesDue(now: Date()))
        XCTAssertTrue(StoreImporter(context: used).oldAppFilesDue(now: Date().addingTimeInterval(31 * 86_400)))
        XCTAssertEqual(StoreImporter.oldAppLeftovers(library: library).count, 3)

        let erased = try freshContext()
        try StoreImporter(context: erased).noteStartFresh()
        XCTAssertNil(try StoreImporter(context: erased).oldAppImportedAt())
        XCTAssertFalse(StoreImporter(context: erased).oldAppFilesDue(now: Date().addingTimeInterval(400 * 86_400)))
        XCTAssertNil(try StoreImporter(context: erased).importFromOldAppOnFirstLaunch(library: library))
        XCTAssertEqual(try StoreExporter(context: erased).records().count, 0)

        let fresh = try freshContext()
        var carried: BackupFile? = nil
        let r = try StoreImporter(context: fresh).importFromOldAppOnFirstLaunch(library: library, carry: { carried = $0 })
        XCTAssertNotNil(r)
        XCTAssertEqual(carried.map { OldAppDevice.carry($0, today: "2026-06-17") }?["pm.healthConnected"], .bool(true))
        XCTAssertEqual(Set(try StoreExporter(context: fresh).records().map(\.key)), ["settings:nativeHealth", "entry:2026-06-16"])
    }

    /// A real phone's export at native/Engine/Tests/Private/export.json (gitignored), through
    /// SwiftData. Skips when the file is not there.
    func testPrivateExportThroughTheStore() throws {
        guard FileManager.default.fileExists(atPath: Self.privateExportURL.path) else {
            throw XCTSkip("no private export at native/Engine/Tests/Private/export.json")
        }
        let file = try BackupFile(contentsOf: Self.privateExportURL)
        let ctx = try freshContext()
        let report = try StoreImporter(context: ctx).importBackup(file)
        let out = try StoreExporter(context: ctx).backupFile()
        XCTAssertEqual(out.data(), expectedExport(of: file, leftOut: Set(report.leftOut)).data())
        let b = try freshContext()
        try StoreImporter(context: b).importBackup(out)
        XCTAssertEqual(try StoreExporter(context: b).backupFile().data(), out.data())
    }
}
#endif
