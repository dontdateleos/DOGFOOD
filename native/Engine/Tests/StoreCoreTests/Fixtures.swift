import Foundation
import XCTest
import StoreCore

/* The made-up export in spec/backup-sample.json (written by tools/spec-dump.mjs from the running
   app), STORAGE.md, and the optional private file for a real phone's export. */
enum Fixtures {
    static let root: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()   // Tests/StoreCoreTests -> Engine
        .deletingLastPathComponent().deletingLastPathComponent()                              // native -> repo
    static let sampleURL = root.appendingPathComponent("spec/backup-sample.json")
    static let sampleData: Data = try! Data(contentsOf: sampleURL)
    static let sample: BackupFile = try! BackupFile(data: sampleData)
    static let storageDoc: String = try! String(contentsOf: root.appendingPathComponent("docs/swift/STORAGE.md"), encoding: .utf8)
    /// A real phone's export, if someone has put one there (the folder is gitignored).
    static let privateExportURL = root.appendingPathComponent("native/Engine/Tests/Private/export.json")

    /// The keys of the sample the importer leaves out, written out so a change to the catalog or
    /// the sample shows up here rather than passing quietly.
    static let sampleLeftOut: Set<String> = [
        // drop: settings bookkeeping the Swift app redoes or does not need
        "settings:lastExport", "settings:updateValidator", "settings:tzByDate", "settings:nativeHealthLastSync",
        "settings:nativeHealthAuth", "settings:healthWriteDenied", "settings:healthWeightSeen",
        // drop: a diagnostic cache, a dead flag, the dev seeder's list
        "scoreLog:2026-06-17", "plan:2026-06-17", "testdata:seeded",
        // drop: device UI state and runtime state
        "firstLightSeen", "dev", "flow:auto", "cardStack:open", "collapsed:recovery", "df_sess0", "purge:last",
        "shell2:off", "mind:run", "installKey",
        "eyes:calm", "eyes:lastScore", "eyes:anim", "eyes:lastOpen", "eyes:paths",
        // drop: sync and cloud backup bookkeeping
        "sync:state", "sync:personal", "sync:history", "bk:meta", "bk:ts", "bk:offer",
        // skip: legacy keys the old app removes on sight
        "collapsed:warmup", "entry:",
    ]
}
