import Foundation

/* The app's stored records are loose: a set count can be 4 or "4", a flag can be true or 1.
   These read a field the way the JavaScript does (Number(x), !!x) instead of failing. */
extension KeyedDecodingContainer {
    func num(_ k: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: k) { return d }
        if let s = try? decodeIfPresent(String.self, forKey: k) { return Double(s.trimmingCharacters(in: .whitespaces)) }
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
            if let d = try? c.decode(Double.self) { out.append(d) }
            else if let s = try? c.decode(String.self) { out.append(Double(s) ?? 0) }
            else { _ = try? c.decodeNil(); out.append(0) }
        }
        return out
    }
}

struct AnyKey: CodingKey {
    var stringValue: String; var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}
