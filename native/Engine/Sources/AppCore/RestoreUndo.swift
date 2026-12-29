import Foundation
import StoreCore

/* Restore's undo copy (the web's snapshot:<ms> "before import"): everything the store held just
   before a restore, kept as an export file on the phone. Undo puts the store back exactly:
   every key the copy has gets its value back, and every key it does not have is removed. */
public enum RestoreUndo {
    /// What to write to turn `current` back into `snapshot`.
    /// `since`: what was logged or changed here after the restore, which stays.
    public static func writes(current: RecordBag, snapshot: BackupFile, since: (String) -> Bool = { _ in false }) -> [(key: String, value: JSONValue?)] {
        var out: [(key: String, value: JSONValue?)] = []
        for k in current.keys where snapshot[k] == nil && !since(k) { out.append((k, nil)) }
        for m in snapshot.entries.members where current[m.key] != m.value && !since(m.key) { out.append((m.key, m.value)) }
        return out
    }

    /// How long the undo copy is kept, in days: it is everything the phone held, in the clear.
    public static let keepDays = 7.0
    /// Whether the undo copy, written at `writtenAt`, is too old to keep (a copy with no date goes too).
    public static func expired(writtenAt: Date?, now: Date) -> Bool {
        guard let at = writtenAt else { return true }
        return now.timeIntervalSince(at) > keepDays * 86_400
    }

    /// The largest file Restore reads (bytes). Years of history is a few megabytes.
    public static let maxRestoreBytes = 50_000_000
    public static let tooBig = "That file is too large to be a backup. Nothing was restored."
    /// Whether a file of this size is refused before it is read (a size that can't be found is read).
    public static func refuses(bytes: Int?) -> Bool { (bytes ?? 0) > maxRestoreBytes }

    /// A backup the share sheet left in the temporary folder ("uptempo-backup-2026-06-17.json"): removed at launch.
    public static func isExportLeftover(_ name: String) -> Bool { name.hasPrefix("uptempo-backup-") && name.hasSuffix(".json") }

    public static let undoTitle = "Undo the last restore?"
    public static let undoMessage = "What was on this phone before it comes back. What you logged since stays."
    /// The confirmation's words.
    public static let title = "Restore from this file?"
    public static let message = "What is in the file replaces the same days and settings on this phone. A copy of everything here now is kept, so you can undo it."
}

/* The quiet notes about the switch from the old app (AppModel.importNote, the store's error page). */
public enum ImportNote {
    /// The old app's data was found but could not be read this launch.
    public static let failed = "Your data from the old app could not be brought over this time. Nothing is lost: it will try again next time you open the app."
    /// The store file would not open (StoreErrorView).
    public static let storeTitle = "Your data could not be opened"
    public static let storeBody = "Nothing has been deleted: the file is kept exactly as it is. Close the app and open it again. If this page comes back, use Copy details and send them, and don't delete the app."
}
