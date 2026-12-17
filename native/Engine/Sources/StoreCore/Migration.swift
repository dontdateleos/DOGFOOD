import Foundation

/* From the old app's keys to records and back, without SwiftData, so it runs and is tested on
   Linux. The Store target (Apple only) keeps the same records in SwiftData.

   Import: every key the catalog keeps becomes a record holding its key, its family, the date and
   id the key carries, its position in the file, and its value untouched. Keys the catalog drops
   or skips are left out and named in the report. Export: the records, in their original order,
   back into a BackupFile; untouched, that is the input minus exactly the dropped keys. */

public struct LegacyRecord: Equatable, Sendable {
    /// The old app's storage key, which is also the cloud backup's wire name.
    public var key: String
    /// The key family id from KeyCatalog ("entry", "training", "settings", …).
    public var family: String
    /// The YYYY-MM-DD the key carries, if any.
    public var date: String?
    /// What the key carries after the date (training's session id, weekplan's slot, injury's id …).
    /// For training this is the legacy id; the Swift app gives each session a UUID as well.
    public var legacyId: String?
    /// Where the key stood in the file it came from; export keeps this order.
    public var position: Int
    /// The value, as the export file holds it (a bare string as {"__raw": …}).
    public var value: JSONValue

    public init(key: String, value: JSONValue, position: Int) {
        let info = KeyCatalog.info(key)
        self.key = key
        self.family = info.family.id
        self.date = info.date
        self.legacyId = info.rest
        self.position = position
        self.value = value
    }

    /// The value as compact JSON text: what a store keeps. Reads back unchanged with
    /// `JSONParser.parse(_, keyOrder: .asWritten)`.
    public var payload: String { JSONWriter.compact(value) }
    /// The string the old app would hold in storage for it.
    public var storageString: String { BackupFile.storageString(for: value) }
}

public struct ImportReport: Equatable, Sendable {
    /// Keys imported, by family id.
    public var importedByFamily: [String: Int] = [:]
    /// Keys left out because the catalog drops them, in file order.
    public var dropped: [String] = []
    /// Legacy keys left out, in file order.
    public var skipped: [String] = []
    /// Keys in no known family (imported and carried, but worth a look).
    public var unknown: [String] = []
    /// Keys the file had that the store already held, left as the store had them (the first
    /// launch's import into a store that is not empty).
    public var alreadyHere: [String] = []
    public var imported: Int { importedByFamily.values.reduce(0, +) }
    public var leftOut: [String] { dropped + skipped }
    public init() {}
}

public enum Migration {
    /// The records to keep from a backup file, and what was left out.
    public static func records(from file: BackupFile) -> (records: [LegacyRecord], report: ImportReport) {
        var out: [LegacyRecord] = [], report = ImportReport()
        for (i, m) in file.entries.members.enumerated() {
            if m.key == KeyCatalog.loginKey { report.dropped.append(m.key); continue }   // never kept, whatever the catalog says
            let fam = KeyCatalog.family(of: m.key)
            switch fam.disposition {
            case .drop: report.dropped.append(m.key)
            case .skip: report.skipped.append(m.key)
            default:
                if fam == KeyCatalog.unknown { report.unknown.append(m.key) }
                report.importedByFamily[fam.id, default: 0] += 1
                out.append(LegacyRecord(key: m.key, value: m.value, position: i))
            }
        }
        return (out, report)
    }

    /// The first launch's import when this app already holds records of its own (an earlier
    /// launch found nothing to import, or could not read it, and the first run was answered):
    /// only the keys the store does not have. What is here is never written over.
    public static func records(from file: BackupFile, notIn existing: Set<String>) -> (records: [LegacyRecord], report: ImportReport) {
        var (recs, report) = records(from: file)
        report.alreadyHere = recs.filter { existing.contains($0.key) }.map(\.key)
        recs.removeAll { existing.contains($0.key) }
        report.importedByFamily = [:]
        for r in recs { report.importedByFamily[r.family, default: 0] += 1 }
        return (recs, report)
    }

    /// Records back into an export file, in their original order (ties by key).
    /// `exportedAt` (epoch ms) adds settings:lastExport as the old app's export does.
    public static func backupFile(from records: [LegacyRecord], exportedAt: Double? = nil) -> BackupFile {
        var f = BackupFile()
        for r in records.sorted(by: { ($0.position, $0.key) < ($1.position, $1.key) }) where r.key != KeyCatalog.loginKey {
            f.entries[r.key] = r.value
        }
        if let at = exportedAt { f.entries["settings:lastExport"] = .object(JSONObject([("at", .number(at))])) }
        return f
    }
}
