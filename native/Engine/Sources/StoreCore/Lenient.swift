import Foundation

/* Lenient reads and careful writes on a JSON object.

   Reads forgive the shapes the old app actually stored: a number written as a string
   ("45"), a flag stored as 1 or true, null for absent. Writes touch only the field written:
   setting a number to the value it already has keeps the text it had, a new field goes at the
   end, and every field the Swift side does not know about stays where it was. */

public enum FieldType: Sendable, Equatable {
    case number, string, bool, array, object
    /// Anything at all (a field whose shape varies by path).
    case any
    indirect case arrayOf(FieldType)
}

extension JSONValue {
    /// A number, or a string that is one ("45", " 7.5 ").
    public var lenientNumber: Double? {
        switch self {
        case .number(let n): return n.double.isFinite ? n.double : nil
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? nil : plainDecimal(t)
        default: return nil
        }
    }
    /// A string, or a number's text.
    public var lenientString: String? {
        switch self {
        case .string(let s): return s
        case .number(let n): return n.text
        default: return nil
        }
    }
    /// true/false, 1/0, "true"/"false", "1"/"0", "on"/"off".
    public var lenientBool: Bool? {
        switch self {
        case .bool(let b): return b
        case .number(let n): return n.double != 0
        case .string(let s):
            switch s { case "true", "1", "on": return true; case "false", "0", "off", "": return false; default: return nil }
        default: return nil
        }
    }

    /// True if this value reads as `type` (null always does: every field is optional).
    public func fits(_ type: FieldType) -> Bool {
        if self == .null { return true }
        switch type {
        case .any: return true
        case .number: return lenientNumber != nil
        case .string: return lenientString != nil
        case .bool: return lenientBool != nil
        case .array: return array != nil
        case .object: return object != nil
        case .arrayOf(let t): return array.map { $0.allSatisfy { $0.fits(t) } } ?? false
        }
    }
}

/// A whole number from a stored or coach-supplied one. `Int(_:)` stops the app on a number too big for it
/// (1e30) or on one that is not a number; this keeps to `range` instead, and reads not-a-number as 0 (or the
/// nearest end of the range). It drops the fraction the way `Int(_:)` does.
public enum Whole {
    /// Wide enough for a time in milliseconds, small enough that sums and minutes-to-seconds cannot overflow.
    public static let wide = -1_000_000_000_000_000...1_000_000_000_000_000
    public static func int(_ d: Double, _ range: ClosedRange<Int> = wide) -> Int {
        let lo = Double(max(range.lowerBound, wide.lowerBound)), hi = Double(min(range.upperBound, wide.upperBound))
        if d.isNaN { return Int(Swift.max(lo, Swift.min(hi, 0))) }
        return Int(Swift.max(lo, Swift.min(hi, d.rounded(.towardZero))))
    }
}

extension JSONObject {
    public func number(_ k: String) -> Double? { self[k]?.lenientNumber }
    public func int(_ k: String) -> Int? { number(k).flatMap { Int(exactly: $0) } }
    public func string(_ k: String) -> String? { self[k]?.lenientString }
    public func bool(_ k: String) -> Bool? { self[k]?.lenientBool }
    public func numbers(_ k: String) -> [Double]? { self[k]?.array?.compactMap(\.lenientNumber) }
    public func strings(_ k: String) -> [String]? { self[k]?.array?.compactMap(\.lenientString) }
    public func object(_ k: String) -> JSONObject? { self[k]?.object }
    public func objects(_ k: String) -> [JSONObject]? { self[k]?.array?.compactMap(\.object) }

    /// nil removes the field. The same number as before keeps its text (and its type, if it was a string).
    public mutating func setNumber(_ k: String, _ v: Double?) {
        guard let v else { self[k] = nil; return }
        if let old = self[k]?.lenientNumber, old == v { return }
        self[k] = .number(v)
    }
    public mutating func setString(_ k: String, _ v: String?) {
        guard let v else { self[k] = nil; return }
        if case .string(let old)? = self[k], old == v { return }
        self[k] = .string(v)
    }
    /// Keeps a 1/0 flag a 1/0 flag if that is how it was stored.
    public mutating func setBool(_ k: String, _ v: Bool?) {
        guard let v else { self[k] = nil; return }
        if let old = self[k]?.lenientBool, old == v { return }
        if case .number? = self[k] { self[k] = .number(v ? 1 : 0) } else { self[k] = .bool(v) }
    }
    public mutating func setStrings(_ k: String, _ v: [String]?) {
        guard let v else { self[k] = nil; return }
        if strings(k) == v, self[k]?.array?.count == v.count { return }
        self[k] = .array(v.map { .string($0) })
    }
}

/// Decimal text as a finite number ("45", "-7.5", ".5", "1e3"): nil for "nan", "inf",
/// "infinity", hex ("0x1p10") and anything else Double(String) would also accept.
public func plainDecimal(_ s: String) -> Double? {
    var seenDigit = false, seenDot = false, seenE = false, prev: UInt8 = 0
    for (i, b) in s.utf8.enumerated() {
        switch b {
        case 48...57: seenDigit = true
        case 43, 45: guard i == 0 || prev == 101 || prev == 69 else { return nil }
        case 46: guard !seenDot && !seenE else { return nil }; seenDot = true
        case 101, 69: guard seenDigit && !seenE else { return nil }; seenE = true
        default: return nil
        }
        prev = b
    }
    guard seenDigit, let d = Double(s), d.isFinite else { return nil }
    return d
}
