import Foundation

/* The old app's export file (index.html, the Export button and Bulk Import, ~55806).

   It is one JSON object, key -> the stored value parsed, written by JSON.stringify(data, null, 2).
   A stored value that is not JSON (a bare string such as `balanced` or `off`) is written as
   {"__raw": "<the string>"} so it goes back exactly. The file leaves out the login key
   (sync:cloud:session) and the pre-import undo copies (snapshot:*), and sets
   settings:lastExport to the moment it was made.

   Read and written untouched, a file comes back byte for byte: key order, number text, string
   escapes and the 2-space layout are all kept. */
public struct BackupFile: Equatable, Sendable {
    public var entries: JSONObject
    /// Whitespace after the closing brace, kept so a file someone saved with a newline at the end
    /// also comes back byte for byte. The app's own export has none.
    public var trailing: String = ""
    /// A byte-order mark in front, if the file had one.
    public var hadBOM = false

    public init(entries: JSONObject = JSONObject()) { self.entries = entries }

    public enum ReadError: Error, Equatable { case notAnObject, notUTF8 }

    public init(data: Data) throws {
        var bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3); hadBOM = true }
        var end = bytes.count
        while end > 0, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[end - 1]) { end -= 1 }
        trailing = String(decoding: bytes[end...], as: UTF8.self)
        guard case .object(let o) = try JSONParser.parse(bytes: Array(bytes[..<end])) else { throw ReadError.notAnObject }
        entries = o
    }
    public init(text: String) throws { try self.init(data: Data(text.utf8)) }
    public init(contentsOf url: URL) throws { try self.init(data: Data(contentsOf: url)) }

    /// The file's text, laid out as JSON.stringify(data, null, 2).
    public func text() -> String { JSONWriter.pretty(.object(entries)) + trailing }
    public func data() -> Data { Data((hadBOM ? [0xEF, 0xBB, 0xBF] : []) + Array(text().utf8)) }

    public var keys: [String] { entries.keys }
    public subscript(_ key: String) -> JSONValue? {
        get { entries[key] }
        set { entries[key] = newValue }
    }

    // MARK: the app's two conversions

    /// backupValueFrom: a stored string as it goes in the file. JSON is parsed (with JavaScript's
    /// key order, as JSON.parse holds it); anything else is tagged {"__raw": string}.
    /// Numbers keep the text they were stored with.
    public static func backupValue(fromStorage raw: String) -> JSONValue {
        if let v = try? JSONParser.parse(raw, keyOrder: .javascript) { return v }
        return .object(JSONObject([("__raw", .string(raw))]))
    }

    /// storageValueFor: a file value as it goes back into storage.
    public static func storageString(for value: JSONValue) -> String {
        if case .object(let o) = value, case .string(let raw)? = o["__raw"] { return raw }
        return JSONWriter.compact(value)
    }

    /// The bare string inside a {"__raw": …} value, if it is one.
    public static func rawString(_ value: JSONValue) -> String? {
        if case .object(let o) = value, case .string(let raw)? = o["__raw"] { return raw }
        return nil
    }

    /// The keys the app's export never writes.
    public static func exportLeavesOut(_ key: String) -> Bool {
        key == KeyCatalog.loginKey || key.hasPrefix("snapshot:")
    }

    /// What the app's export would write for these stored strings, in this order. `exportedAt`
    /// (epoch ms) sets settings:lastExport as the app does; nil leaves the key as stored.
    public static func fromStorage(_ items: [(key: String, value: String)], exportedAt: Double? = nil) -> BackupFile {
        var f = BackupFile()
        for (k, v) in items where !exportLeavesOut(k) { f.entries[k] = backupValue(fromStorage: v) }
        if let at = exportedAt { f.entries["settings:lastExport"] = .object(JSONObject([("at", .number(at))])) }
        return f
    }
}
