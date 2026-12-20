import Foundation

/* Plan generation, ported from the app's generateMultiWeekProgram and everything it calls.

   The planner reads and writes loose records (blocks, exercises, goals, settings) whose shape
   varies by path, and the answer file compares whole blocks, so the port works on a JSON-like
   value that keeps JavaScript's rules: missing reads as undefined, truthiness as in JS, object
   keys in insertion order (so Object.keys and JSON.stringify order match). */
public enum Plan {}

extension Plan {
    public struct Obj: Equatable {
        public private(set) var keys: [String] = []
        public private(set) var dict: [String: V] = [:]
        public init() {}
        public subscript(_ k: String) -> V {
            get { dict[k] ?? .undef }
            set {
                if dict[k] == nil { keys.append(k) }
                dict[k] = newValue
            }
        }
        public mutating func remove(_ k: String) {
            if dict.removeValue(forKey: k) != nil { keys.removeAll { $0 == k } }
        }
        /// Keys whose value is not undefined, in order (Object.keys after JSON, and for...in).
        public var liveKeys: [String] { keys.filter { dict[$0] != .undef } }
        public var entries: [(String, V)] { liveKeys.map { ($0, dict[$0]!) } }
        public static func == (a: Obj, b: Obj) -> Bool {
            let ak = a.liveKeys, bk = b.liveKeys
            guard Set(ak) == Set(bk) else { return false }
            for k in ak where a.dict[k]! != b.dict[k]! { return false }
            return true
        }
    }

    public indirect enum V: Equatable, CustomStringConvertible {
        case undef, null, bool(Bool), num(Double), str(String), arr([V]), obj(Obj)

        public static func == (a: V, b: V) -> Bool {
            switch (a, b) {
            case (.undef, .undef), (.null, .null): return true
            case let (.bool(x), .bool(y)): return x == y
            case let (.num(x), .num(y)): return x == y || (x.isNaN && y.isNaN)
            case let (.str(x), .str(y)): return x == y
            case let (.arr(x), .arr(y)): return x == y
            case let (.obj(x), .obj(y)): return x == y
            default: return false
            }
        }

        // MARK: reading
        public subscript(_ k: String) -> V {
            get { if case .obj(let o) = self { return o[k] }; return .undef }
            set {
                if case .obj(var o) = self { o[k] = newValue; self = .obj(o) }
                else if case .undef = self { var o = Obj(); o[k] = newValue; self = .obj(o) }
            }
        }
        public subscript(_ i: Int) -> V {
            get { if case .arr(let a) = self, i >= 0, i < a.count { return a[i] }; return .undef }
            set { if case .arr(var a) = self, i >= 0, i < a.count { a[i] = newValue; self = .arr(a) } }
        }
        public var truthy: Bool {
            switch self {
            case .undef, .null: return false
            case .bool(let b): return b
            case .num(let d): return d != 0 && !d.isNaN
            case .str(let s): return !s.isEmpty
            default: return true
            }
        }
        public var isNullish: Bool { self == .undef || self == .null }
        public var isUndef: Bool { self == .undef }
        /// The number, if this is one.
        public var num: Double? { if case .num(let d) = self { return d }; return nil }
        /// Number(x): strings parse, booleans are 0/1, null is 0, anything else NaN.
        public var number: Double {
            switch self {
            case .num(let d): return d
            case .bool(let b): return b ? 1 : 0
            case .null: return 0
            case .str(let s):
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { return 0 }
                return plainDecimal(t) ?? .nan
            default: return .nan
            }
        }
        /// x || 0 for a number field.
        public var n0: Double { let d = number; return truthy && !d.isNaN ? d : 0 }
        /// A stored count as a whole number: NaN or out of range (text that is not a number,
        /// a corrupt record) reads as 0 rather than trapping, as JS would carry on with NaN.
        public var int0: Int { let d = number; return d.isFinite && abs(d) < 1e9 ? Int(d) : 0 }
        public var str: String? { if case .str(let s) = self { return s }; return nil }
        /// String(x) for a value used as text.
        public var text: String {
            switch self {
            case .undef: return "undefined"
            case .null: return "null"
            case .bool(let b): return b ? "true" : "false"
            case .num(let d): return JS.str(d)
            case .str(let s): return s
            case .arr(let a): return a.map { $0.isNullish ? "" : $0.text }.joined(separator: ",")
            case .obj: return "[object Object]"
            }
        }
        public var arr: [V] { if case .arr(let a) = self { return a }; return [] }
        public var isArr: Bool { if case .arr = self { return true }; return false }
        public var obj: Obj? { if case .obj(let o) = self { return o }; return nil }
        public var isObj: Bool { if case .obj = self { return true }; return false }
        public var keys: [String] { obj?.liveKeys ?? [] }
        public var entries: [(String, V)] { obj?.entries ?? [] }
        public var count: Int { arr.count }
        public var strs: [String] { arr.compactMap { $0.str } }
        public func has(_ k: String) -> Bool { obj.map { $0[k] != .undef } ?? false }
        /// a || b
        public func or(_ b: V) -> V { truthy ? self : b }
        /// a ?? b
        public func nc(_ b: V) -> V { isNullish ? b : self }

        public mutating func append(_ v: V) { if case .arr(var a) = self { a.append(v); self = .arr(a) } else if self == .undef { self = .arr([v]) } }
        public mutating func remove(_ k: String) { if case .obj(var o) = self { o.remove(k); self = .obj(o) } }
        /// {...this, ...other}
        public func merged(_ other: V) -> V {
            var o = obj ?? Obj()
            for (k, v) in other.entries { o[k] = v }
            return .obj(o)
        }
        public func with(_ pairs: KeyValuePairs<String, V>) -> V {
            var o = obj ?? Obj()
            for (k, v) in pairs { o[k] = v }
            return .obj(o)
        }

        public var description: String { json }
        public var json: String {
            switch self {
            case .undef: return "undefined"
            case .null: return "null"
            case .bool(let b): return b ? "true" : "false"
            case .num(let d): return d.isFinite ? JS.str(d) : "null"
            case .str(let s): return V.quote(s)
            case .arr(let a): return "[" + a.map { $0 == .undef ? "null" : $0.json }.joined(separator: ",") + "]"
            case .obj(let o): return "{" + o.entries.map { V.quote($0.0) + ":" + $0.1.json }.joined(separator: ",") + "}"
            }
        }
        static func quote(_ s: String) -> String {
            var out = "\""
            for u in s.unicodeScalars {
                switch u {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "\r": out += "\\r"
                case "\t": out += "\\t"
                default:
                    if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
                }
            }
            return out + "\""
        }
    }
}

extension Plan.V: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
                  ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral, ExpressibleByNilLiteral {
    public init(stringLiteral s: String) { self = .str(s) }
    public init(integerLiteral i: Int) { self = .num(Double(i)) }
    public init(floatLiteral d: Double) { self = .num(d) }
    public init(booleanLiteral b: Bool) { self = .bool(b) }
    public init(arrayLiteral a: Plan.V...) { self = .arr(a) }
    public init(nilLiteral: ()) { self = .null }
    public init(dictionaryLiteral pairs: (String, Plan.V)...) {
        var o = Plan.Obj()
        for (k, v) in pairs { o[k] = v }
        self = .obj(o)
    }
}

extension Plan.V {
    public init(_ d: Double) { self = .num(d) }
    public init(_ i: Int) { self = .num(Double(i)) }
    public init(_ s: String?) { self = s.map { .str($0) } ?? .null }
    public init(_ b: Bool) { self = .bool(b) }
    public init(_ a: [String]) { self = .arr(a.map { .str($0) }) }
    public init(_ a: [Double]) { self = .arr(a.map { .num($0) }) }

    /// JSON text to a value, keeping each object's key order as written.
    public static func parse(_ text: String) throws -> Plan.V {
        var p = Parser(Array(text.utf8))
        p.ws()
        let v = try p.value()
        return v
    }
    public static func parse(data: Data) throws -> Plan.V { try parse(String(decoding: data, as: UTF8.self)) }

    struct Parser {
        let b: [UInt8]; var i = 0
        init(_ b: [UInt8]) { self.b = b }
        struct Bad: Error { let at: Int }
        mutating func ws() { while i < b.count, b[i] == 0x20 || b[i] == 0x0A || b[i] == 0x0D || b[i] == 0x09 { i += 1 } }
        mutating func value() throws -> Plan.V {
            guard i < b.count else { throw Bad(at: i) }
            switch b[i] {
            case UInt8(ascii: "{"):
                i += 1; ws(); var o = Plan.Obj()
                if b[i] == UInt8(ascii: "}") { i += 1; return .obj(o) }
                while true {
                    ws(); let k = try string(); ws()
                    guard b[i] == UInt8(ascii: ":") else { throw Bad(at: i) }
                    i += 1; ws(); o[k] = try value(); ws()
                    if b[i] == UInt8(ascii: ",") { i += 1; continue }
                    if b[i] == UInt8(ascii: "}") { i += 1; return .obj(o) }
                    throw Bad(at: i)
                }
            case UInt8(ascii: "["):
                i += 1; ws(); var a: [Plan.V] = []
                if b[i] == UInt8(ascii: "]") { i += 1; return .arr(a) }
                while true {
                    ws(); a.append(try value()); ws()
                    if b[i] == UInt8(ascii: ",") { i += 1; continue }
                    if b[i] == UInt8(ascii: "]") { i += 1; return .arr(a) }
                    throw Bad(at: i)
                }
            case UInt8(ascii: "\""): return .str(try string())
            case UInt8(ascii: "t"): i += 4; return .bool(true)
            case UInt8(ascii: "f"): i += 5; return .bool(false)
            case UInt8(ascii: "n"): i += 4; return .null
            default:
                let s = i
                while i < b.count, let c = Optional(b[i]), (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x2B || c == 0x2E || c == 0x65 || c == 0x45 { i += 1 }
                guard let d = Double(String(decoding: b[s..<i], as: UTF8.self)) else { throw Bad(at: s) }
                return .num(d)
            }
        }
        mutating func string() throws -> String {
            guard b[i] == UInt8(ascii: "\"") else { throw Bad(at: i) }
            i += 1
            var out = [UInt8]()
            var scalars = String.UnicodeScalarView()
            func flush() { if !out.isEmpty { scalars.append(contentsOf: String(decoding: out, as: UTF8.self).unicodeScalars); out.removeAll() } }
            while b[i] != UInt8(ascii: "\"") {
                if b[i] == UInt8(ascii: "\\") {
                    i += 1
                    let c = b[i]; i += 1
                    switch c {
                    case UInt8(ascii: "n"): out.append(0x0A)
                    case UInt8(ascii: "t"): out.append(0x09)
                    case UInt8(ascii: "r"): out.append(0x0D)
                    case UInt8(ascii: "b"): out.append(0x08)
                    case UInt8(ascii: "f"): out.append(0x0C)
                    case UInt8(ascii: "u"):
                        var code = UInt32(String(decoding: b[i..<i + 4], as: UTF8.self), radix: 16)!; i += 4
                        if code >= 0xD800 && code < 0xDC00, b[i] == UInt8(ascii: "\\"), b[i + 1] == UInt8(ascii: "u") {
                            let lo = UInt32(String(decoding: b[i + 2..<i + 6], as: UTF8.self), radix: 16)!
                            i += 6
                            code = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00)
                        }
                        flush(); scalars.append(Unicode.Scalar(code) ?? "?")
                    default: out.append(c)
                    }
                } else { out.append(b[i]); i += 1 }
            }
            i += 1; flush()
            return String(scalars)
        }
    }
}

/// Shorthand used throughout the port.
typealias PV = Plan.V
