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

    /// What `decode` has decoded, shared by copies of this bag until one of them changes.
    private var decoded = DecodeCache()

    public subscript(_ key: String) -> JSONValue? { values[key] }
    public mutating func set(_ key: String, _ value: JSONValue?) {
        // A changed bag keeps what it decoded for every other key; its copies keep all of theirs.
        // Always a cache of its own, even an empty one: a copy still holding the old value would
        // otherwise fill the shared cache with it, and this bag would read the old value back.
        decoded = decoded.copy(dropping: key)
        if let value, !Self.readable(key, value) {
            // A record whose date cannot be read (an old file, a restore, a row from outside):
            // left out of what the screens see, never a crash. The store keeps it as it is.
            if values.removeValue(forKey: key) != nil { keys.removeAll { $0 == key } }
            return
        }
        if let value {
            if values[key] == nil { keys.append(key) }
            values[key] = value
        } else if values.removeValue(forKey: key) != nil {
            keys.removeAll { $0 == key }
        }
    }

    /// False for a dated key whose date is not a real date, and for a dated record whose own
    /// "date" is text that is not one (a timestamp, "", "17/06/2026"). Anything else that should
    /// be a date and is not is read by Day's total helpers.
    static func readable(_ key: String, _ value: JSONValue) -> Bool {
        if KeyCatalog.hasBadDate(key) { return false }
        if case .object(let o) = value, case .string(let d)? = o["date"], !KeyCatalog.isRealDate(d),
           KeyCatalog.family(of: key).pattern.contains("<date>") { return false }
        return true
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
    /// Decoded once per bag (a value type decodes to the same answer every time; the screens'
    /// models read the same records again and again, each read was a JSON round trip).
    public func decode<T: Decodable>(_ key: String, as: T.Type = T.self) -> T? {
        guard let v = values[key] else { return nil }
        let id = DecodeCache.ID(key: key, type: ObjectIdentifier(T.self))
        if let hit = decoded.get(id) { return hit as? T }
        let t = Self.decode(v, as: T.self)
        decoded.put(id, t as Any)
        return t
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

/// RecordBag.decode's answers, by key and type. Thread-safe: the main thread and the background
/// model builds read the same bag.
final class DecodeCache: @unchecked Sendable {
    struct ID: Hashable { let key: String; let type: ObjectIdentifier }
    private let lock = NSLock()
    private var map: [ID: Any] = [:]
    init(_ map: [ID: Any] = [:]) { self.map = map }
    var isEmpty: Bool { lock.lock(); defer { lock.unlock() }; return map.isEmpty }
    func get(_ id: ID) -> Any? { lock.lock(); defer { lock.unlock() }; return map[id] }
    func put(_ id: ID, _ v: Any) { lock.lock(); map[id] = v; lock.unlock() }
    func copy(dropping key: String) -> DecodeCache {
        lock.lock(); defer { lock.unlock() }
        return DecodeCache(map.filter { $0.key.key != key })
    }
}
