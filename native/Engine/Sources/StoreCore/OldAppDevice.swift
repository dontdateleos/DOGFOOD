import Foundation

/* Device state the old app kept in localStorage that the import leaves out (KeyCatalog drops it:
   it belongs to the phone, not to your history), mapped onto the Swift app's own device
   settings (UserDefaults keys "pm.…") on the final build's first launch, so the switch does not
   ask you to connect Apple Health again or forget when you last exported.

   Carried: Apple Health connected (settings:nativeHealth "on", a migrated setting the Swift app
   reads as pm.healthConnected), when it last read (settings:nativeHealthLastSync, an ISO time),
   what it said about weight (settings:healthWeightSeen), the last export
   (settings:lastExport.at) and the last seven days of score samples (scoreLog:<day>).
   Left: personal sync's switch and bookkeeping (sync:*: set up again on the new app), the cloud
   backup's bookkeeping (bk:*), and the login (sync:cloud:session, never read at all). */
public enum OldAppDevice {
    public enum Value: Equatable {
        case bool(Bool), double(Double), string(String)
    }

    /// The UserDefaults writes for an old app's storage (as an export file holds it), by key.
    /// `today` bounds the score log to the seven days the app keeps.
    public static func carry(_ file: BackupFile, today: String) -> [String: Value] {
        var out: [String: Value] = [:]
        func raw(_ k: String) -> String? { file[k].flatMap { BackupFile.rawString($0) ?? $0.string } }
        if raw("settings:nativeHealth") == "on" { out["pm.healthConnected"] = .bool(true) }
        if let s = raw("settings:nativeHealthLastSync"), let ms = isoMs(s) { out["pm.healthLastSync"] = .double(ms) }
        if let v = file["settings:healthWeightSeen"], v.object != nil { out["pm.healthWeightSeen"] = .string(JSONWriter.compact(v)) }
        if let at = file["settings:lastExport"]?.object?.number("at"), at > 0 { out["pm.lastExport"] = .double(at) }
        let cutoff = shift(today, -7)
        for k in file.keys where k.hasPrefix("scoreLog:") {
            let d = String(k.dropFirst(9))
            guard KeyCatalog.isDate(d), d >= cutoff, d <= today, let a = file[k], a.array != nil else { continue }
            out["pm.scoreLog.\(d)"] = .string(JSONWriter.compact(a))
        }
        return out
    }

    static func isoMs(_ s: String) -> Double? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return (d.timeIntervalSince1970 * 1000).rounded() }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s).map { ($0.timeIntervalSince1970 * 1000).rounded() }
    }

    static func shift(_ day: String, _ n: Int) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
              let s = cal.date(byAdding: .day, value: n, to: d) else { return day }
        let c = cal.dateComponents([.year, .month, .day], from: s)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
