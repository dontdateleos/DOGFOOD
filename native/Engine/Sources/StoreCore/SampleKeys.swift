import Foundation

/* Which keys sample data owns, shared by AppCore's SampleData (load, Clear) and the restore
   (Migration.restoreRecords): sample mode is never turned on by a restored file, and a file
   restored while sample data is on replaces the sample rather than mixing with it. */
public enum SampleKeys {
    public static let flag = "settings:sampleMode"

    /// The phone's own state in the sample that is never brought in, and so is never cleared.
    public static let leftOut: Set<String> = ["installKey", "dev", "shell2:off", "firstLightSeen", "mind:run", "df_sess0",
                                              "settings:updateValidator", "settings:healthWrite", "settings:healthWriteDenied",
                                              "settings:weekRecap", "settings:lowChargeMornings",
                                              "settings:sectionFuel", "settings:sectionRecover"]
    /// The account backup's device-only keys (CloudBackup.device).
    public static let device = try! NSRegularExpression(pattern:
        "^(sync|bk|studio|eyes|testdata|ui|debug|tmp|snapshot):|^settings:(disclaimer|haptics|nativeHealth|nativeHealthLastSync|nativeHealthAuth|appleHealthSync|healthWeightSeen|workoutReminders|bedtimeReminder|lastExport|hrvSource|textSize|sampleMode)$")

    /// This phone's own display and device settings: the backup's device-only keys, appearance.
    public static func phoneOwn(_ k: String) -> Bool {
        k.hasPrefix("appearance:") || device.firstMatch(in: k, range: NSRange(k.startIndex..., in: k)) != nil
    }
    /// What Clear takes while sample data is on: every record but the phone's own; the flag too.
    public static func cleared(_ k: String) -> Bool { k == flag || !(phoneOwn(k) || leftOut.contains(k)) }

    /// The flag's stored value says sample data is on ("1" or "true", bare or as {"__raw": …}).
    public static func isOn(_ v: JSONValue?) -> Bool {
        guard let v else { return false }
        let s = BackupFile.rawString(v) ?? v.string ?? v.lenientString
        return s == "1" || s == "true"
    }
}

/// A Restore refused: the file was exported while sample data was on, so it holds made-up
/// records that would mix with real ones.
public struct RestoreRefused: Error, LocalizedError, Equatable {
    public let reason: String
    public var errorDescription: String? { reason }
    public static let sampleFile = RestoreRefused(reason: "That file was saved while sample data was on, so nothing was restored")
}

extension Migration {
    /// A Restore's records: the file's (as `records(from:)`), never the sample flag, and, when
    /// sample data is on here, deletes for the sample's records the file does not replace (as
    /// Clear would), so the restored data is not mixed with made-up data or wiped by a later Clear.
    /// A file saved with sample data on is refused (RestoreRefused.sampleFile).
    /// - existing: the keys here now; sampleOn: whether this phone's sample flag is on.
    public static func restoreRecords(from file: BackupFile, existing: [String], sampleOn: Bool) throws -> (records: [LegacyRecord], report: ImportReport, deletes: [String]) {
        if SampleKeys.isOn(file.entries[SampleKeys.flag]) { throw RestoreRefused.sampleFile }
        var (recs, report) = records(from: file)
        if recs.contains(where: { $0.key == SampleKeys.flag }) {
            recs.removeAll { $0.key == SampleKeys.flag }
            report.skipped.append(SampleKeys.flag)
            report.importedByFamily = [:]
            for r in recs { report.importedByFamily[r.family, default: 0] += 1 }
        }
        var deletes: [String] = []
        if sampleOn {
            let inFile = Set(recs.map(\.key))
            deletes = existing.filter { SampleKeys.cleared($0) && !inFile.contains($0) }.sorted()
        }
        return (recs, report, deletes)
    }
}
