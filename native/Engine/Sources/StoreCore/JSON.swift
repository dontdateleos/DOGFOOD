/* A JSON value that loses nothing on the way through.

   The old app's export is JSON.stringify(data, null, 2) of every stored key, so the Swift side
   must be able to read a file and write it back byte for byte. Two things a general JSON library
   throws away are kept here: the order of an object's keys, and each number exactly as it was
   written (0.1, 1e+21, 100 and 100.0 stay as they are). A number made in Swift is written the way
   JavaScript would write it, so a value the app never had looks like one it did. */

/// A number, kept as the text it was written with.
public struct JSONNumber: Hashable, Sendable, CustomStringConvertible {
    /// Exactly as written (or, for a number made in Swift, as JavaScript would write it).
    public let text: String
    /// Unchecked: the caller vouches that `text` is a JSON number.
    public init(text: String) { self.text = text }
    /// As JavaScript's Number#toString writes it. Not for NaN or infinity (JSON has neither).
    public init(_ d: Double) { text = JSNumber.format(d) }
    public init(_ i: Int) { text = String(i) }
    public var double: Double { Double(text) ?? .nan }
    public var description: String { text }
}

public indirect enum JSONValue: Hashable, Sendable, CustomStringConvertible {
    case null
    case bool(Bool)
    case number(JSONNumber)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)

    /// A Swift number as JSON.stringify would store it: NaN and infinity become null.
    public static func number(_ d: Double) -> JSONValue { d.isFinite ? .number(JSONNumber(d)) : .null }
    public static func number(_ i: Int) -> JSONValue { .number(JSONNumber(i)) }

    public var object: JSONObject? { if case .object(let o) = self { return o }; return nil }
    public var array: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    public var string: String? { if case .string(let s) = self { return s }; return nil }
    public var isNull: Bool { self == .null }
    public subscript(_ key: String) -> JSONValue? { object?[key] }

    /// Compact JSON, as JSON.stringify(value) writes it.
    public var description: String { JSONWriter.compact(self) }
}

/// An object whose keys keep the order they were read or added in.
public struct JSONObject: Hashable, Sendable, Sequence {
    public struct Member: Hashable, Sendable { public var key: String; public var value: JSONValue }
    public private(set) var members: [Member] = []
    private var index: [String: Int] = [:]

    public init() {}
    public init(_ pairs: [(String, JSONValue)]) { for (k, v) in pairs { self[k] = v } }

    public var keys: [String] { members.map(\.key) }
    public var count: Int { members.count }
    public var isEmpty: Bool { members.isEmpty }
    public func contains(_ key: String) -> Bool { index[key] != nil }
    public func makeIterator() -> IndexingIterator<[Member]> { members.makeIterator() }

    /// Setting an existing key keeps its place; a new key goes at the end; nil removes it.
    public subscript(_ key: String) -> JSONValue? {
        get { index[key].map { members[$0].value } }
        set {
            if let v = newValue {
                if let i = index[key] { members[i].value = v }
                else { index[key] = members.count; members.append(Member(key: key, value: v)) }
            } else if let i = index[key] {
                members.remove(at: i)
                index = [:]
                for (j, m) in members.enumerated() { index[m.key] = j }
            }
        }
    }

    /// Same keys, same order, same values.
    public static func == (a: JSONObject, b: JSONObject) -> Bool { a.members == b.members }
    public func hash(into h: inout Hasher) { h.combine(members) }
}

// MARK: - Numbers the JavaScript way

public enum JSNumber {
    /// Number#toString for a finite double: shortest digits that read back the same, plain
    /// notation from 1e-6 up to 1e21, exponent notation outside it (1e+21, 1e-7, 2.5e-8).
    public static func format(_ d: Double) -> String {
        precondition(d.isFinite, "JSON has no NaN or Infinity")
        if d == 0 { return "0" }   // -0 too
        // Swift's description gives the shortest round-trip digits; only the layout differs.
        let s = "\(Swift.abs(d))"
        var mantissa = Substring(s), exp = 0
        if let e = s.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            mantissa = s[..<e]
            exp = Int(s[s.index(after: e)...].replacingOccurrences(of: "+", with: ""))!
        }
        let intPart: Substring, frac: Substring
        if let dot = mantissa.firstIndex(of: ".") { intPart = mantissa[..<dot]; frac = mantissa[mantissa.index(after: dot)...] }
        else { intPart = mantissa; frac = "" }
        var digits = Array(intPart + frac)
        var n = intPart.count + exp            // value = 0.d1d2… × 10^n
        while digits.first == "0" { digits.removeFirst(); n -= 1 }
        while digits.last == "0" { digits.removeLast() }
        let k = digits.count, ds = String(digits)
        var out: String
        if k <= n && n <= 21 { out = ds + String(repeating: "0", count: n - k) }
        else if 0 < n && n <= 21 { out = String(digits[..<n]) + "." + String(digits[n...]) }
        else if -6 < n && n <= 0 { out = "0." + String(repeating: "0", count: -n) + ds }
        else {
            let e = n - 1, sign = e < 0 ? "-" : "+"
            out = (k == 1 ? ds : String(digits[0]) + "." + String(digits[1...])) + "e" + sign + String(Swift.abs(e))
        }
        return d < 0 ? "-" + out : out
    }
}

// MARK: - Reading

public struct JSONParseError: Error, CustomStringConvertible {
    public let offset: Int
    public let reason: String
    public var description: String { "JSON: \(reason) at byte \(offset)" }
}

public enum JSONParser {
    public enum KeyOrder: Sendable {
        /// Exactly as in the text. For export files, which were already written by JavaScript.
        case asWritten
        /// As JavaScript holds an object: integer-like keys ("0", "12") first in numeric order, then
        /// the rest as written. For raw stored strings, so they come out as the app's export would.
        case javascript
    }

    /// Strict JSON, the grammar JSON.parse accepts (whitespace around the value is allowed).
    /// A repeated key keeps its first place and its last value, as in JavaScript.
    public static func parse(_ text: String, keyOrder: KeyOrder = .asWritten) throws -> JSONValue {
        var p = Parser(bytes: Array(text.utf8), keyOrder: keyOrder)
        return try p.document()
    }
    public static func parse(bytes: [UInt8], keyOrder: KeyOrder = .asWritten) throws -> JSONValue {
        var p = Parser(bytes: bytes, keyOrder: keyOrder)
        return try p.document()
    }

    /// True for a canonical array index ("0", "7", "4294967294"): JavaScript lists these first.
    static func isArrayIndex(_ k: String) -> Bool {
        let u = k.utf8
        guard let f = u.first, u.count <= 10, u.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return false }
        if f == 48 { return u.count == 1 }
        return UInt64(k)! < 4_294_967_295
    }

    struct Parser {
        let bytes: [UInt8]
        let keyOrder: KeyOrder
        var i = 0
        /// How many objects and arrays are open. A file nested deeper than `maxDepth` is refused, so a long run of
        /// "[" cannot run the stack out.
        var depth = 0
        static let maxDepth = 64

        mutating func nested(_ body: (inout Parser) throws -> JSONValue) throws -> JSONValue {
            depth += 1
            defer { depth -= 1 }
            if depth > Parser.maxDepth { throw fail("nested too deep") }
            return try body(&self)
        }

        mutating func document() throws -> JSONValue {
            skipWS()
            let v = try value()
            skipWS()
            if i != bytes.count { throw fail("unexpected text after the value") }
            return v
        }

        func fail(_ r: String) -> JSONParseError { JSONParseError(offset: i, reason: r) }

        mutating func skipWS() {
            while i < bytes.count, bytes[i] == 0x20 || bytes[i] == 0x09 || bytes[i] == 0x0A || bytes[i] == 0x0D { i += 1 }
        }

        mutating func value() throws -> JSONValue {
            guard i < bytes.count else { throw fail("unexpected end") }
            switch bytes[i] {
            case UInt8(ascii: "{"): return try nested { try $0.object() }
            case UInt8(ascii: "["): return try nested { try $0.array() }
            case UInt8(ascii: "\""): return .string(try string())
            case UInt8(ascii: "t"): try literal("true"); return .bool(true)
            case UInt8(ascii: "f"): try literal("false"); return .bool(false)
            case UInt8(ascii: "n"): try literal("null"); return .null
            default: return .number(try number())
            }
        }

        mutating func literal(_ s: String) throws {
            let u = Array(s.utf8)
            guard i + u.count <= bytes.count, Array(bytes[i..<i + u.count]) == u else { throw fail("bad literal") }
            i += u.count
        }

        mutating func object() throws -> JSONValue {
            i += 1
            var o = JSONObject()
            skipWS()
            if i < bytes.count, bytes[i] == UInt8(ascii: "}") { i += 1; return .object(o) }
            while true {
                skipWS()
                guard i < bytes.count, bytes[i] == UInt8(ascii: "\"") else { throw fail("expected a key") }
                let k = try string()
                skipWS()
                guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { throw fail("expected ':'") }
                i += 1
                skipWS()
                o[k] = try value()
                skipWS()
                guard i < bytes.count else { throw fail("unexpected end in object") }
                if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
                if bytes[i] == UInt8(ascii: "}") { i += 1; break }
                throw fail("expected ',' or '}'")
            }
            if keyOrder == .javascript, o.keys.contains(where: JSONParser.isArrayIndex) {
                let idx = o.members.filter { JSONParser.isArrayIndex($0.key) }.sorted { UInt64($0.key)! < UInt64($1.key)! }
                let rest = o.members.filter { !JSONParser.isArrayIndex($0.key) }
                var r = JSONObject()
                for m in idx + rest { r[m.key] = m.value }
                o = r
            }
            return .object(o)
        }

        mutating func array() throws -> JSONValue {
            i += 1
            var a: [JSONValue] = []
            skipWS()
            if i < bytes.count, bytes[i] == UInt8(ascii: "]") { i += 1; return .array(a) }
            while true {
                skipWS()
                a.append(try value())
                skipWS()
                guard i < bytes.count else { throw fail("unexpected end in array") }
                if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
                if bytes[i] == UInt8(ascii: "]") { i += 1; break }
                throw fail("expected ',' or ']'")
            }
            return .array(a)
        }

        mutating func number() throws -> JSONNumber {
            let start = i
            func digit(_ b: UInt8) -> Bool { b >= 48 && b <= 57 }
            if i < bytes.count, bytes[i] == UInt8(ascii: "-") { i += 1 }
            guard i < bytes.count, digit(bytes[i]) else { throw fail("bad number") }
            if bytes[i] == 48 { i += 1 } else { while i < bytes.count, digit(bytes[i]) { i += 1 } }
            if i < bytes.count, bytes[i] == UInt8(ascii: ".") {
                i += 1
                guard i < bytes.count, digit(bytes[i]) else { throw fail("bad fraction") }
                while i < bytes.count, digit(bytes[i]) { i += 1 }
            }
            if i < bytes.count, bytes[i] == UInt8(ascii: "e") || bytes[i] == UInt8(ascii: "E") {
                i += 1
                if i < bytes.count, bytes[i] == UInt8(ascii: "+") || bytes[i] == UInt8(ascii: "-") { i += 1 }
                guard i < bytes.count, digit(bytes[i]) else { throw fail("bad exponent") }
                while i < bytes.count, digit(bytes[i]) { i += 1 }
            }
            return JSONNumber(text: String(decoding: bytes[start..<i], as: UTF8.self))
        }

        mutating func hex4() throws -> UInt16 {
            guard i + 4 <= bytes.count else { throw fail("short \\u escape") }
            var v: UInt16 = 0
            for _ in 0..<4 {
                let b = bytes[i]; i += 1
                let d: UInt16
                switch b {
                case 48...57: d = UInt16(b - 48)
                case 65...70: d = UInt16(b - 55)
                case 97...102: d = UInt16(b - 87)
                default: throw fail("bad \\u escape")
                }
                v = v << 4 | d
            }
            return v
        }

        /// A lone surrogate (legal in JavaScript, impossible in a Swift String) reads as U+FFFD.
        mutating func string() throws -> String {
            i += 1
            var out: [UInt8] = []
            var runStart = i
            while true {
                guard i < bytes.count else { throw fail("unterminated string") }
                let b = bytes[i]
                if b == UInt8(ascii: "\"") { out += bytes[runStart..<i]; i += 1; break }
                if b < 0x20 { throw fail("control character in string") }
                if b != UInt8(ascii: "\\") { i += 1; continue }
                out += bytes[runStart..<i]
                i += 1
                guard i < bytes.count else { throw fail("unterminated escape") }
                let e = bytes[i]; i += 1
                switch e {
                case UInt8(ascii: "\""): out.append(0x22)
                case UInt8(ascii: "\\"): out.append(0x5C)
                case UInt8(ascii: "/"): out.append(0x2F)
                case UInt8(ascii: "b"): out.append(0x08)
                case UInt8(ascii: "f"): out.append(0x0C)
                case UInt8(ascii: "n"): out.append(0x0A)
                case UInt8(ascii: "r"): out.append(0x0D)
                case UInt8(ascii: "t"): out.append(0x09)
                case UInt8(ascii: "u"):
                    let u = try hex4()
                    var scalar: Unicode.Scalar = "\u{FFFD}"
                    if UTF16.isLeadSurrogate(u) {
                        let save = i
                        if i + 1 < bytes.count, bytes[i] == 0x5C, bytes[i + 1] == UInt8(ascii: "u") {
                            i += 2
                            let lo = try hex4()
                            if UTF16.isTrailSurrogate(lo) {
                                scalar = Unicode.Scalar(0x10000 + (UInt32(u - 0xD800) << 10) + UInt32(lo - 0xDC00))!
                            } else { i = save }
                        }
                    } else if !UTF16.isTrailSurrogate(u) {
                        scalar = Unicode.Scalar(u)!
                    }
                    out += Array(String(scalar).utf8)
                default: throw fail("bad escape")
                }
                runStart = i
            }
            return String(decoding: out, as: UTF8.self)
        }
    }
}

// MARK: - Writing

public enum JSONWriter {
    /// JSON.stringify(value).
    public static func compact(_ v: JSONValue) -> String {
        var s = ""
        write(v, into: &s, indent: nil, level: 0)
        return s
    }
    /// JSON.stringify(value, null, spaces): the layout of the app's export file.
    public static func pretty(_ v: JSONValue, spaces: Int = 2) -> String {
        var s = ""
        write(v, into: &s, indent: String(repeating: " ", count: spaces), level: 0)
        return s
    }

    static func write(_ v: JSONValue, into s: inout String, indent: String?, level: Int) {
        switch v {
        case .null: s += "null"
        case .bool(let b): s += b ? "true" : "false"
        case .number(let n): s += n.text
        case .string(let str): quote(str, into: &s)
        case .array(let a):
            if a.isEmpty { s += "[]"; return }
            s += "["
            for (j, x) in a.enumerated() {
                if j > 0 { s += "," }
                newline(&s, indent, level + 1)
                write(x, into: &s, indent: indent, level: level + 1)
            }
            newline(&s, indent, level)
            s += "]"
        case .object(let o):
            if o.isEmpty { s += "{}"; return }
            s += "{"
            for (j, m) in o.members.enumerated() {
                if j > 0 { s += "," }
                newline(&s, indent, level + 1)
                quote(m.key, into: &s)
                s += indent == nil ? ":" : ": "
                write(m.value, into: &s, indent: indent, level: level + 1)
            }
            newline(&s, indent, level)
            s += "}"
        }
    }

    static func newline(_ s: inout String, _ indent: String?, _ level: Int) {
        guard let indent else { return }
        s += "\n"
        for _ in 0..<level { s += indent }
    }

    /// JavaScript's QuoteJSONString: escapes " and \, the short forms \b \f \n \r \t, any other
    /// control character as \u00xx in lower case, and nothing else ('/', non-ASCII, U+2028 and
    /// U+2029 and DEL go through as they are).
    public static func quote(_ str: String, into s: inout String) {
        s += "\""
        for u in str.unicodeScalars {
            switch u {
            case "\"": s += "\\\""
            case "\\": s += "\\\\"
            case "\u{08}": s += "\\b"
            case "\u{0C}": s += "\\f"
            case "\n": s += "\\n"
            case "\r": s += "\\r"
            case "\t": s += "\\t"
            default:
                if u.value < 0x20 {
                    let h = String(u.value, radix: 16)
                    s += "\\u" + String(repeating: "0", count: 4 - h.count) + h
                } else { s.unicodeScalars.append(u) }
            }
        }
        s += "\""
    }
}
