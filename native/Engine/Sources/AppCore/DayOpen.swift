import Foundation
import Engine
import StoreCore

/* What the app writes each time it comes to the front (the web's noteTimeZone and more):
     - today's offset from UTC in minutes into settings:tzByDate (the last 21 days), which the
       readiness window reads for jet lag: two days with different offsets inside 14 days;
     - today-only records (chargeWoke:, morningAsked:, logdraft:, logging:) more than a few
       days old deleted: they are read for today only, and otherwise pile up in the backup.
   Nothing to write when both are as they should be. */
public enum DayOpen {
    public static let tzKey = "settings:tzByDate"
    public static let tzDays = 21
    public static let todayOnlyPrefixes = ["chargeWoke:", "morningAsked:", "logdraft:", "logging:"]
    /// Today-only records are kept this many days back from today.
    public static let keepDays = 3
    /// Each morning's Charge stays for the week's bars.
    public static let keepCharge = 14

    public static func writes(day: AppDay, records: RecordBag) -> [(key: String, value: JSONValue?)] {
        var out: [(key: String, value: JSONValue?)] = []
        if let tz = timeZoneWrite(day: day, records: records) { out.append(tz) }
        out += prune(day: day, records: records)
        return out
    }

    /// The tzByDate record with today's offset in it, or nil when it already holds it.
    public static func timeZoneWrite(day: AppDay, records: RecordBag) -> (key: String, value: JSONValue?)? {
        let offset = Double(day.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: day.nowMs / 1000)) / 60)
        var log: [String: Double] = [:]
        for m in records.object(tzKey) ?? JSONObject() where KeyCatalog.isRealDate(m.key) {
            if let n = m.value.lenientNumber { log[m.key] = n }
        }
        if log[day.today] == offset && log.count <= tzDays { return nil }
        log[day.today] = offset
        let keep = log.keys.sorted().suffix(tzDays)
        return (tzKey, .object(JSONObject(keep.map { ($0, JSONValue.number(JSONNumber(log[$0]!))) })))
    }

    /// Deletes for today-only records dated before today minus `keepDays` (or not dated at all).
    public static func prune(day: AppDay, records: RecordBag) -> [(key: String, value: JSONValue?)] {
        let cutoff = Day.shift(day.today, -keepDays)
        var out: [(key: String, value: JSONValue?)] = []
        for p in todayOnlyPrefixes {
            for k in records.keys(prefix: p) {
                let d = String(k.dropFirst(p.count).prefix(10))
                if !KeyCatalog.isRealDate(d) || d < (p == "chargeWoke:" ? Day.shift(day.today, -keepCharge) : cutoff) { out.append((k, nil)) }
            }
        }
        return out
    }
}
