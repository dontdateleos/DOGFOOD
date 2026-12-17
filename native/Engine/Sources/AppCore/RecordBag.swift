import Foundation
import StoreCore

/* What the screens read: the store's records as the old app's keys and values (a bare string as
   {"__raw": …}, as the export file holds it), with readers that decode them into the Engine's
   own input types. Pure Swift, so every screen model is tested on Linux against the sample. */
public struct RecordBag {
    public private(set) var values: [String: JSONValue] = [:]
    /// Keys in store order (the order the old app's export had them).
    public private(set) var keys: [String] = []

    public init(_ pairs: [(key: String, value: JSONValue)] = []) {
        for p in pairs { set(p.key, p.value) }
    }
    public init(file: BackupFile) {
        self.init(file.entries.members.map { ($0.key, $0.value) })
    }

    public subscript(_ key: String) -> JSONValue? { values[key] }
    public mutating func set(_ key: String, _ value: JSONValue?) {
        if let value {
            if values[key] == nil { keys.append(key) }
            values[key] = value
        } else if values.removeValue(forKey: key) != nil {
            keys.removeAll { $0 == key }
        }
    }

    public func object(_ key: String) -> JSONObject? { values[key]?.object }
    /// A bare string setting ({"__raw": "on"}) or a JSON string.
    public func string(_ key: String) -> String? {
        guard let v = values[key] else { return nil }
        return BackupFile.rawString(v) ?? v.string ?? v.lenientString
    }
    /// Keys with a prefix, sorted as the old app's storage lists them (by key).
    public func keys(prefix: String) -> [String] { keys.filter { $0.hasPrefix(prefix) }.sorted() }

    /// The value decoded as one of the Engine's input types.
    public func decode<T: Decodable>(_ key: String, as: T.Type = T.self) -> T? {
        values[key].flatMap { Self.decode($0, as: T.self) }
    }
    /// A value as the old app would hold it after localStorage.setItem(key, value): a bare string
    /// at the top (the web stores `off`, `balanced`, `2026-06-17` unquoted) becomes what its export
    /// file holds for that text ({"__raw": "off"}, or the number for "1" and "1990"), so a
    /// Restore into the old app, and the account backup, carry the same bytes the web writes.
    /// Anything else is left as it is.
    public static func storedForm(_ v: JSONValue) -> JSONValue {
        if case .string(let s) = v { return BackupFile.backupValue(fromStorage: s) }
        return v
    }

    public static func decode<T: Decodable>(_ v: JSONValue, as: T.Type = T.self) -> T? {
        try? JSONDecoder().decode(T.self, from: Data(JSONWriter.compact(v).utf8))
    }
}
