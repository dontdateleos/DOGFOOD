import Foundation
import Engine
import StoreCore

/* TRY WITH SAMPLE DATA: the first run's quiet link loads the made-up history CI screenshots use
   (spec/backup-sample.json, made-up data only), moved so it ends this week, and marks the phone
   settings:sampleMode "1" (device-only: it never goes to the account). While it is on, account
   backup does not run, nothing is written to Apple Health or read from it, and no reminder or Low
   Charge note is scheduled from it. Clear deletes every record but this phone's own display and
   device settings, and the first run shows again.

   The move (rebased): whole weeks, so weekdays, Mondays (weekmeta:, the block's anchor) and the
   week plan's days stay as the sample has them. The sample's last day (its newest entry:) lands
   on today or up to six days before; the nights between are filled with the nights a week
   earlier, so Charge has last night. Every date in a key, a value or an object's member name
   (YYYY-MM-DD, also inside "2026-06-16T21:30:00.000Z" or "workout:2026-06-15:"), and every epoch
   millisecond time (numbers and 13-digit strings between 2017 and 2036, as in injury ids and
   training:<date>:<ms> keys) moves by the same number of days. */
public enum SampleData {
    public static let flag = "settings:sampleMode"
    public static let resource = "backup-sample"

    public static func isOn(_ records: RecordBag) -> Bool {
        guard let s = records.string(flag) else { return false }
        return s == "1" || s == "true"
    }

    /// The link shows on an empty first run only: nothing this phone would back up.
    public static func offered(_ records: RecordBag) -> Bool {
        !isOn(records) && !records.keys.contains { CloudBackup.synced($0) && !phoneOwn($0) }
    }

    /// Keys of the sample that are not brought in: this phone's own state in the sample (backup
    /// bookkeeping, display, Health and reminder switches, the install's id), so the phone keeps
    /// its own look and nothing turns on by itself.
    static let leftOut: Set<String> = ["installKey", "dev", "shell2:off", "firstLightSeen", "mind:run", "df_sess0",
                                       "settings:updateValidator", "settings:healthWrite", "settings:healthWriteDenied",
                                       "settings:weekRecap", "settings:lowChargeMornings"]
    static func keep(_ k: String) -> Bool {
        if leftOut.contains(k) || k.hasPrefix("logdraft:") || k.hasPrefix("logging:") { return false }
        return !phoneOwn(k)
    }
    /// This phone's own display and device settings: the backup's device-only keys, appearance.
    static func phoneOwn(_ k: String) -> Bool {
        k.hasPrefix("appearance:") || CloudBackup.device.firstMatch(in: k, range: NSRange(k.startIndex..., in: k)) != nil
    }

    /// The sample's last day: its newest night (entry:YYYY-MM-DD).
    public static func lastDay(_ file: BackupFile) -> String? {
        file.keys.compactMap { k -> String? in
            guard k.hasPrefix("entry:") else { return nil }
            let d = String(k.dropFirst(6))
            return Day.number(d) != nil && d.count == 10 ? d : nil
        }.max()
    }

    /// Days to move by: whole weeks, so the last day lands on today or up to six days before.
    public static func shiftDays(lastDay: String, today: String) -> Int {
        let gap = Day.between(lastDay, today)
        return Int((Double(gap) / 7).rounded(.down)) * 7
    }

    /// The sample moved to end this week, without the keys left out, with the nights up to today
    /// filled and the flag set: ready for the store's importer.
    public static func rebased(_ file: BackupFile, today: String) -> BackupFile {
        let last = lastDay(file) ?? today
        let days = shiftDays(lastDay: last, today: today)
        var out = BackupFile()
        for m in file.entries where keep(m.key) && m.key != flag {
            out.entries[shift(key: m.key, days: days)] = shift(value: m.value, days: days)
        }
        // The nights between the moved last day and today, as the week before had them.
        let movedLast = Day.shift(last, days)
        var d = Day.shift(movedLast, 1)
        while Day.between(d, today) >= 0 {
            if case .object(var o)? = out.entries["entry:" + Day.shift(d, -7)] {
                o["date"] = .string(d)
                out.entries["entry:" + d] = .object(o)
            }
            d = Day.shift(d, 1)
        }
        out.entries[flag] = .object(JSONObject([("__raw", .string("1"))]))
        return out
    }

    /// Clear: every record goes (what was logged on top of the sample too) but this phone's own
    /// display and device settings and the switches the sample leaves alone; the flag goes too.
    public static func clearWrites(_ records: RecordBag) -> [(key: String, value: JSONValue?)] {
        records.keys.filter { $0 == flag || !(phoneOwn($0) || leftOut.contains($0)) }.map { (key: $0, value: nil) }
    }

    // MARK: the move

    static let msLow = 1_500_000_000_000.0, msHigh = 2_100_000_000_000.0

    static func shift(key: String, days: Int) -> String {
        guard days != 0 else { return key }
        let parts = key.split(separator: ":", omittingEmptySubsequences: false).map { p -> String in
            let s = String(p)
            if let ms = msString(s) { return msText(ms + Double(days) * 86_400_000) }
            return shift(text: s, days: days)
        }
        return parts.joined(separator: ":")
    }

    static func shift(value: JSONValue, days: Int) -> JSONValue {
        guard days != 0 else { return value }
        switch value {
        case .string(let s):
            if let ms = msString(s) { return .string(msText(ms + Double(days) * 86_400_000)) }
            return .string(shift(text: s, days: days))
        case .number(let n):
            let v = n.double
            if v >= msLow && v <= msHigh && v == v.rounded() { return .number(v + Double(days) * 86_400_000) }
            return value
        case .array(let a):
            return .array(a.map { shift(value: $0, days: days) })
        case .object(let o):
            var out = JSONObject()
            for m in o { out[shift(text: m.key, days: days)] = shift(value: m.value, days: days) }
            return .object(out)
        default:
            return value
        }
    }

    /// A 13-digit epoch millisecond time in a string, if it is one.
    static func msString(_ s: String) -> Double? {
        guard s.count == 13, s.allSatisfy({ $0.isASCII && $0.isNumber }), let v = Double(s), v >= msLow, v <= msHigh else { return nil }
        return v
    }
    static func msText(_ v: Double) -> String { String(Int64(v)) }

    /// Every YYYY-MM-DD in a text moved by `days` (one not followed or led by another digit).
    static func shift(text: String, days: Int) -> String {
        let b = Array(text.utf8)
        guard b.count >= 10 else { return text }
        var out: [UInt8] = []
        out.reserveCapacity(b.count)
        var i = 0
        func digit(_ j: Int) -> Bool { j >= 0 && j < b.count && b[j] >= 48 && b[j] <= 57 }
        while i < b.count {
            if i + 10 <= b.count, !digit(i - 1), !digit(i + 10), b[i + 4] == 45, b[i + 7] == 45,
               (0..<10).allSatisfy({ $0 == 4 || $0 == 7 || digit(i + $0) }) {
                let s = String(decoding: b[i..<(i + 10)], as: UTF8.self)
                let p = s.split(separator: "-").compactMap { Int($0) }
                if p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]), let n = Day.number(s), Day.string(n) == s {
                    out.append(contentsOf: Array(Day.string(n + days).utf8))
                    i += 10
                    continue
                }
            }
            out.append(b[i]); i += 1
        }
        return String(decoding: out, as: UTF8.self)
    }
}
