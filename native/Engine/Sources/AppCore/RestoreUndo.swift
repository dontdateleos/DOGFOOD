import Foundation
import StoreCore

/* Restore's undo copy (the web's snapshot:<ms> "before import"): everything the store held just
   before a restore, kept as an export file on the phone. Undo puts the store back exactly:
   every key the copy has gets its value back, and every key it does not have is removed. */
public enum RestoreUndo {
    /// What to write to turn `current` back into `snapshot`.
    public static func writes(current: RecordBag, snapshot: BackupFile) -> [(key: String, value: JSONValue?)] {
        var out: [(key: String, value: JSONValue?)] = []
        for k in current.keys where snapshot[k] == nil { out.append((k, nil)) }
        for m in snapshot.entries.members where current[m.key] != m.value { out.append((m.key, m.value)) }
        return out
    }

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
