#if canImport(SwiftData)
import Foundation
import SwiftData
import StoreCore
import WebKitStorage

/* The Swift app's store: SwiftData, designed so the old app's data goes in and comes back out
   without losing a byte.

   Each StoredRecord keeps the old storage key (which is also the cloud backup's wire name), its
   original JSON payload exactly as it was (key order and number text kept), and typed fields for
   queries: family (the kind of record), the date and id its key carries, and a UUID. Screens
   read and edit a record through the typed views in StoreCore (EntryView, TrainingView, …),
   which patch only the fields they know, then write the payload back.

   Apple platforms only. Everything that decides what is kept lives in StoreCore and is tested
   on Linux; this file only moves records in and out of SwiftData. */

@Model
public final class StoredRecord {
    /// The old app's key, e.g. "training:2026-03-04:1772600000000".
    @Attribute(.unique) public var key: String
    /// KeyCatalog family id: "entry", "training", "weekplan", "settings", …
    public var family: String
    /// The YYYY-MM-DD in the key, if any.
    public var date: String?
    /// The rest of the key after the date: training's legacy session id, weekplan's slot, injury's id.
    public var legacyId: String?
    /// The Swift app's own id for the record (sessions are keyed by this from now on).
    public var uuid: UUID
    /// The record's place in the file it came from; export keeps this order.
    public var position: Int
    /// The value as compact JSON, exactly as imported or last written through a view.
    public var payload: String

    public init(key: String, family: String, date: String?, legacyId: String?, uuid: UUID = UUID(), position: Int, payload: String) {
        self.key = key
        self.family = family
        self.date = date
        self.legacyId = legacyId
        self.uuid = uuid
        self.position = position
        self.payload = payload
    }
}

extension StoredRecord {
    /// The payload as a JSON value (null if it is somehow not JSON).
    public var value: JSONValue {
        get { (try? JSONParser.parse(payload)) ?? .null }
        set { payload = JSONWriter.compact(newValue) }
    }
    public var legacyRecord: LegacyRecord {
        var r = LegacyRecord(key: key, value: value, position: position)
        r.legacyId = legacyId
        return r
    }
}

/// One import: where it came from and what it left out.
@Model
public final class ImportRun {
    public var at: Date
    /// "file" for an export file, "webkit" for the old app's own storage.
    public var source: String
    public var imported: Int
    public var dropped: [String]
    public var skipped: [String]
    public var unknown: [String]

    public init(at: Date, source: String, report: ImportReport) {
        self.at = at
        self.source = source
        self.imported = report.imported
        self.dropped = report.dropped
        self.skipped = report.skipped
        self.unknown = report.unknown
    }
}

public enum DataStore {
    /// The app's container; `inMemory` for tests and previews.
    public static func container(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(for: StoredRecord.self, ImportRun.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory))
    }
}

public struct StoreImporter {
    public let context: ModelContext
    public init(context: ModelContext) { self.context = context }

    /// Imports an export file. A key already in the store is updated in place (keeping its UUID
    /// and position); a new key goes after everything already there. Keys the catalog drops or
    /// skips are left out and listed in the report, which is also kept as an ImportRun.
    @discardableResult
    public func importBackup(_ file: BackupFile, source: String = "file") throws -> ImportReport {
        var (records, report) = Migration.records(from: file)
        var existing: [String: StoredRecord] = [:]
        for r in try context.fetch(FetchDescriptor<StoredRecord>()) { existing[r.key] = r }
        if source == "file" {
            // A Restore never turns sample mode on, and replaces sample data rather than mixing with it.
            let plan = try Migration.restoreRecords(from: file, existing: Array(existing.keys),
                                                    sampleOn: SampleKeys.isOn(existing[SampleKeys.flag]?.value))
            records = plan.records; report = plan.report
            for k in plan.deletes { if let r = existing.removeValue(forKey: k) { context.delete(r) } }
        }
        let base = (existing.values.map(\.position).max() ?? -1) + 1
        for rec in records {
            if let e = existing[rec.key] {
                e.payload = rec.payload
                e.family = rec.family
                e.date = rec.date
                e.legacyId = rec.legacyId
            } else {
                context.insert(StoredRecord(key: rec.key, family: rec.family, date: rec.date, legacyId: rec.legacyId,
                                            position: base + rec.position, payload: rec.payload))
            }
        }
        context.insert(ImportRun(at: Date(), source: source, report: report))
        try context.save()
        return report
    }

    /// Imports the old app's localStorage from the WebKit files under `library` (the app
    /// container's Library folder). nil when no file is there.
    @discardableResult
    public func importFromOldApp(library: URL) throws -> ImportReport? {
        guard let url = WebKitLocalStorage.candidates(library: library).first else { return nil }
        return try importBackup(WebKitLocalStorage.backupFile(at: url), source: "webkit")
    }

    /// The final build's first launch: imports the old app's storage once. nil when it has
    /// already been done, after Start fresh, or when there is nothing to import. `carry` is
    /// handed the old storage before it is imported, for the device state the import leaves
    /// out (OldAppDevice). The import only copies and reads the old app's files; the app removes
    /// them on Start fresh, and thirty days after this import (`oldAppImportedAt`).
    ///
    /// If this app already holds records of its own (an earlier launch found nothing or could
    /// not read the files, and the first run was answered), only the keys it does not have are
    /// added: what is here is never written over, and the history is not lost for good.
    @discardableResult
    public func importFromOldAppOnFirstLaunch(library: URL? = nil, carry: ((BackupFile) -> Void)? = nil) throws -> ImportReport? {
        let done = try context.fetch(FetchDescriptor<ImportRun>()).contains { $0.source == "webkit" || $0.source == Self.freshSource }
        guard !done else { return nil }
        guard let lib = library ?? FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first,
              let file = try WebKitLocalStorage.oldAppFile(library: lib) else { return nil }
        let existing = try context.fetch(FetchDescriptor<StoredRecord>())
        if existing.isEmpty {
            carry?(file)
            return try importBackup(file, source: "webkit")
        }
        let (records, report) = Migration.records(from: file, notIn: Set(existing.map(\.key)))
        let base = (existing.map(\.position).max() ?? -1) + 1
        for rec in records {
            context.insert(StoredRecord(key: rec.key, family: rec.family, date: rec.date, legacyId: rec.legacyId,
                                        position: base + rec.position, payload: rec.payload))
        }
        context.insert(ImportRun(at: Date(), source: "webkit", report: report))
        try context.save()
        return report
    }

    /// When the old app's storage was imported (the first time, if more than once). nil: it has not been.
    public func oldAppImportedAt() throws -> Date? {
        try context.fetch(FetchDescriptor<ImportRun>()).filter { $0.source == "webkit" }.map(\.at).min()
    }

    /// The old app's storage files under a Library folder, for the app to remove (Start fresh, or `oldAppFilesDue`).
    public static func oldAppLeftovers(library: URL) -> [URL] { WebKitLocalStorage.leftovers(library: library) }
    /// Whether the old app's files may go now: imported, and long enough ago. false when that can't be read.
    public func oldAppFilesDue(now: Date = Date()) -> Bool {
        guard let at = try? oldAppImportedAt() else { return false }
        return WebKitLocalStorage.leftoversDue(importedAt: at, now: now)
    }

    /// The ImportRun source Start fresh leaves, so the old app's data is not brought back.
    public static let freshSource = "fresh"
    /// Start fresh: notes that the old app's data is not wanted any more.
    public func noteStartFresh() throws {
        context.insert(ImportRun(at: Date(), source: Self.freshSource, report: ImportReport()))
        try context.save()
    }
}

public struct StoreExporter {
    public let context: ModelContext
    public init(context: ModelContext) { self.context = context }

    /// Every record, in export order.
    public func records() throws -> [LegacyRecord] {
        try context.fetch(FetchDescriptor<StoredRecord>(sortBy: [SortDescriptor(\.position)])).map(\.legacyRecord)
    }
    /// Records of one family, in export order.
    public func records(family: String) throws -> [StoredRecord] {
        let fam = family
        return try context.fetch(FetchDescriptor<StoredRecord>(predicate: #Predicate { $0.family == fam },
                                                               sortBy: [SortDescriptor(\.position)]))
    }
    /// The store as an export file the old app can import. `exportedAt` (epoch ms) adds
    /// settings:lastExport as the old app's export does.
    public func backupFile(exportedAt: Double? = nil) throws -> BackupFile {
        Migration.backupFile(from: try records(), exportedAt: exportedAt)
    }
}
#endif
