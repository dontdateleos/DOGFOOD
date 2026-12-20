import Foundation

/* The app's stored records are loose: a set count can be 4 or "4", a flag can be true or 1.
   These read a field the way the JavaScript does (Number(x), !!x) instead of failing. */
extension KeyedDecodingContainer {
    func num(_ k: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: k) { return d.isFinite ? d : nil }
        if let s = try? decodeIfPresent(String.self, forKey: k) { return plainDecimal(s.trimmingCharacters(in: .whitespaces)) }
        if let b = try? decodeIfPresent(Bool.self, forKey: k) { return b ? 1 : 0 }
        return nil
    }
    func str(_ k: Key) -> String? {
        if let s = try? decodeIfPresent(String.self, forKey: k) { return s }
        if let d = try? decodeIfPresent(Double.self, forKey: k) { return JS.str(d) }
        return nil
    }
    /// JavaScript truthiness for a field: missing, false, 0, "" and null are false.
    func truthy(_ k: Key) -> Bool {
        if let b = try? decodeIfPresent(Bool.self, forKey: k) { return b }
        if let d = try? decodeIfPresent(Double.self, forKey: k) { return d != 0 && !d.isNaN }
        if let s = try? decodeIfPresent(String.self, forKey: k) { return !s.isEmpty }
        if (try? decodeNil(forKey: k)) == true { return false }
        return contains(k)   // an object or array is truthy
    }
    func numList(_ k: Key) -> [Double]? {
        guard var c = try? nestedUnkeyedContainer(forKey: k) else { return nil }
        var out: [Double] = []
        while !c.isAtEnd {
            // Every branch moves past the item: one that is none of these (true, an object, an
            // array) is read as anything and counted 0, so the loop always ends.
            let at = c.currentIndex
            if let d = try? c.decode(Double.self) { out.append(d.isFinite ? d : 0) }
            else if let s = try? c.decode(String.self) { out.append(plainDecimal(s.trimmingCharacters(in: .whitespaces)) ?? 0) }
            else if (try? c.decodeNil()) == true { out.append(0) }
            else { _ = try? c.decode(Skip.self); out.append(0) }
            if c.currentIndex == at { break }
        }
        return out
    }
}

/// Reads any JSON value and keeps nothing.
struct Skip: Decodable { init(from decoder: Decoder) throws {} }

/// Decimal text as a finite number ("45", "-7.5", ".5", "1e3"): nil for "nan", "inf",
/// "infinity", hex ("0x1p10") and anything else Double(String) would also accept.
func plainDecimal(_ s: String) -> Double? {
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

struct AnyKey: CodingKey {
    var stringValue: String; var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}
