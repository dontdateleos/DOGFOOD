import Foundation

/* The few places where JavaScript's number rules differ from Swift's, written once so the
   port gives the same digits as the app. */
public enum JS {
    /// Math.round: halves go up, including for negatives (-2.5 -> -2).
    @inlinable public static func round(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// Math.max(min, Math.min(max, v)).
    @inlinable public static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { Swift.max(lo, Swift.min(hi, v)) }

    /// A whole number from one that may be anything a stored record holds. `Int(_:)` stops the app on a number
    /// too big for it (1e30) or on NaN; this stops at a thousand million million either way (past any time in
    /// milliseconds) and reads NaN as 0. Inside that it drops the fraction as `Int(_:)` does, so no answer changes.
    public static func int(_ d: Double) -> Int {
        if d.isNaN { return 0 }
        return Int(Swift.max(-1e15, Swift.min(1e15, d.rounded(.towardZero))))
    }

    /// How a number prints inside a template string: 100 not 100.0, 61.25, 57.5.
    public static func str(_ x: Double) -> String {
        if x.isNaN { return "NaN" }
        if x.isInfinite { return x > 0 ? "Infinity" : "-Infinity" }
        if x == x.rounded(), Swift.abs(x) < 9e18 { return String(Int64(x)) }
        if x == x.rounded(), Swift.abs(x) < 1e21 { return String(format: "%.0f", x) }
        return "\(x)"
    }

    /// medianOf: null for an empty list, the mean of the middle two for an even count.
    public static func median(_ a: [Double]) -> Double? {
        guard !a.isEmpty else { return nil }
        let v = a.sorted(), m = v.count >> 1
        return v.count % 2 == 1 ? v[m] : (v[m - 1] + v[m]) / 2
    }

    /// madSigma: 1.4826 x the median absolute deviation, a robust sigma.
    public static func madSigma(_ a: [Double]) -> Double? {
        guard let mu = median(a), let d = median(a.map { Swift.abs($0 - mu) }) else { return nil }
        return 1.4826 * d
    }
}

/* Calendar dates as the app uses them: local YYYY-MM-DD strings. `new Date('YYYY-MM-DD')`
   parses as UTC midnight, so differences between two such dates are whole days. */
extension JS {
    /// s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), without Foundation's
    /// trimming when neither end is white space (nearly always: exercise names, read per set).
    public static func trimLower(_ s: String) -> String {
        guard let f = s.unicodeScalars.first, let l = s.unicodeScalars.last else { return "" }
        let ws = CharacterSet.whitespacesAndNewlines
        if ws.contains(f) || ws.contains(l) { return s.trimmingCharacters(in: ws).lowercased() }
        return s.lowercased()
    }
}

public enum Day {
    /// Days since 1970-01-01 for a YYYY-MM-DD string.
    public static func number(_ s: String) -> Int? {
        // The usual "YYYY-MM-DD" read straight from its bytes (the readiness window reads dates
        // hundreds of thousands of times); anything else goes the long way, with the same answer.
        if let n = fastNumber(s) { return n }
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return civil(p[0], p[1], p[2])
    }
    @inline(__always) private static func fastNumber(_ s: String) -> Int? {
        var s = s
        return s.withUTF8 { b -> Int? in
            guard b.count == 10, b[4] == 45, b[7] == 45 else { return nil }
            func dg(_ i: Int) -> Int? { let c = b[i]; return c >= 48 && c <= 57 ? Int(c - 48) : nil }
            guard let y0 = dg(0), let y1 = dg(1), let y2 = dg(2), let y3 = dg(3), let m0 = dg(5), let m1 = dg(6),
                  let d0 = dg(8), let d1 = dg(9) else { return nil }
            return civil(y0 * 1000 + y1 * 100 + y2 * 10 + y3, m0 * 10 + m1, d0 * 10 + d1)
        }
    }
    private static func civil(_ year: Int, _ m: Int, _ d: Int) -> Int {
        var y = year
        y -= m <= 2 ? 1 : 0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }
    public static func string(_ n: Int) -> String {
        let z = n + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        let y = yoe + era * 400 + (m <= 2 ? 1 : 0)
        if y >= 0 && y <= 9999 {
            // String(format:) is slow, and this runs for every day of every window.
            let digits: [UInt8] = [UInt8(48 + y / 1000), UInt8(48 + y / 100 % 10), UInt8(48 + y / 10 % 10), UInt8(48 + y % 10), 45,
                                   UInt8(48 + m / 10), UInt8(48 + m % 10), 45, UInt8(48 + d / 10), UInt8(48 + d % 10)]
            return String(decoding: digits, as: UTF8.self)
        }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
    /// `number`, also reading the date at the front of a timestamp ("2026-06-17T10:00:00Z").
    /// Nil for anything else ("", "17/06/2026", "today").
    public static func lenientNumber(_ s: String) -> Int? {
        if let n = number(s) { return n }
        guard s.utf8.count > 10 else { return nil }
        let after = s.utf8[s.utf8.index(s.utf8.startIndex, offsetBy: 10)]
        guard after == 84 || after == 32 else { return nil }   // "T" or " "
        return fastNumber(String(s.prefix(10)))
    }
    /// A real calendar date written YYYY-MM-DD (no 2026-02-30, no timestamp).
    public static func isValid(_ s: String) -> Bool {
        guard let n = fastNumber(s) else { return false }
        return string(n) == s
    }

    /* The helpers below are total: a stored date that is not a date (an old file, a restore, a
       row from outside) must never stop the app. A date that cannot be read counts as
       1970-01-01 for `shift` (so a loop stepping a day at a time still moves on and ends), as
       0 days for `between`, and as a Monday. */
    public static func shift(_ s: String, _ days: Int) -> String { string((lenientNumber(s) ?? 0) + days) }
    public static func between(_ from: String, _ to: String) -> Int {
        guard let a = lenientNumber(from), let b = lenientNumber(to) else { return 0 }
        return b - a
    }
    /// 0 = Monday ... 6 = Sunday.
    public static func weekdayMon0(_ s: String) -> Int { guard let n = lenientNumber(s) else { return 0 }; return ((n % 7) + 7 + 3) % 7 }
    /// The Monday of the week holding this date (getWeekStartFor).
    public static func weekStart(_ s: String) -> String { shift(s, -weekdayMon0(s)) }
    public static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
}
