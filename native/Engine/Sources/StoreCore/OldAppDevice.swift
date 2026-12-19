import Foundation

/* Device state the old app kept in localStorage that the import leaves out (KeyCatalog drops it:
   it belongs to the phone, not to your history), mapped onto the Swift app's own device
   settings (UserDefaults keys "pm.…") on the final build's first launch, so the switch does not
   ask you to connect Apple Health again or forget when you last exported.

   Carried: Apple Health connected (settings:nativeHealth "on", a migrated setting the Swift app
   reads as pm.healthConnected), when it last read (settings:nativeHealthLastSync, an ISO time),
   what it said about weight (settings:healthWeightSeen) and the last export
   (settings:lastExport.at). Left: the score samples (scoreLog:<day>: the score readouts were
   cut), personal sync's switch and bookkeeping (sync:*: cut too), the cloud
   backup's bookkeeping (bk:*), and the login (sync:cloud:session, never read at all). */
public enum OldAppDevice {
    public enum Value: Equatable {
        case bool(Bool), double(Double), string(String)
    }

    /// The UserDefaults writes for an old app's storage (as an export file holds it), by key.
    /// `today` is kept for callers; nothing dated is carried any more.
    public static func carry(_ file: BackupFile, today: String) -> [String: Value] {
        var out: [String: Value] = [:]
        func raw(_ k: String) -> String? { file[k].flatMap { BackupFile.rawString($0) ?? $0.string } }
        if raw("settings:nativeHealth") == "on" { out["pm.healthConnected"] = .bool(true) }
        if let s = raw("settings:nativeHealthLastSync"), let ms = isoMs(s) { out["pm.healthLastSync"] = .double(ms) }
        if let v = file["settings:healthWeightSeen"], v.object != nil { out["pm.healthWeightSeen"] = .string(JSONWriter.compact(v)) }
        if let at = file["settings:lastExport"]?.object?.number("at"), at > 0 { out["pm.lastExport"] = .double(at) }
        return out
    }

    static func isoMs(_ s: String) -> Double? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return (d.timeIntervalSince1970 * 1000).rounded() }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s).map { ($0.timeIntervalSince1970 * 1000).rounded() }
    }
}
