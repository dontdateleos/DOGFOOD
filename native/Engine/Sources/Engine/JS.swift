import Foundation

/* The few places where JavaScript's number rules differ from Swift's, written once so the
   port gives the same digits as the app. */
public enum JS {
    /// Math.round: halves go up, including for negatives (-2.5 -> -2).
    @inlinable public static func round(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// Math.max(min, Math.min(max, v)).
    @inlinable public static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { Swift.max(lo, Swift.min(hi, v)) }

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
public enum Day {
    /// Days since 1970-01-01 for a YYYY-MM-DD string.
    public static func number(_ s: String) -> Int? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        var y = p[0]; let m = p[1], d = p[2]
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
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
    public static func shift(_ s: String, _ days: Int) -> String { string(number(s)! + days) }
    public static func between(_ from: String, _ to: String) -> Int { number(to)! - number(from)! }
    /// 0 = Monday ... 6 = Sunday.
    public static func weekdayMon0(_ s: String) -> Int { ((number(s)! % 7) + 7 + 3) % 7 }
    /// The Monday of the week holding this date (getWeekStartFor).
    public static func weekStart(_ s: String) -> String { shift(s, -weekdayMon0(s)) }
    public static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
}
