import Foundation
import StoreCore
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

/* The old app's storage, read straight from WebKit's files, for the final build's first launch.

   The final Swift build ships under the old app's id (com.touringgroup.dogfood), so it opens in
   the same container and can see the web view's localStorage. Capacitor's web view loads from
   capacitor://localhost (the default iOS scheme and host; capacitor.config.json sets neither).
   WebKit keeps that origin's localStorage in one SQLite file, in one of two layouts:

     older  Library/WebKit/WebsiteData/LocalStorage/capacitor_localhost_0.localstorage
     newer  Library/WebKit/WebsiteData/Default/<salted hash>/<salted hash>/LocalStorage/localstorage.sqlite3
            (the first hash folder holds an `origin` file naming the origin)

   Some systems put WebsiteData under Library/WebKit/<bundle id>/ instead; both are searched.
   Either file has ItemTable(key TEXT, value BLOB) with each value in UTF-16 little-endian.

   The file is copied (with its -wal and -shm) and the copy is read, so the original is never
   opened for writing. The login key is never read: its row is passed over before its value is
   touched. What comes out goes through the same conversion as the app's own export
   (BackupFile.fromStorage), so it feeds the same importer as an export file. */
public enum WebKitLocalStorage {
    public static let origin = "capacitor://localhost"
    public static let legacyFileName = "capacitor_localhost_0.localstorage"
    public static let currentFileName = "localstorage.sqlite3"

    public enum ReadError: Error, CustomStringConvertible {
        case open(String), query(String)
        public var description: String {
            switch self { case .open(let m): return "could not open: \(m)"; case .query(let m): return "could not read: \(m)" }
        }
    }

    /// True for every key but the login (which is never read, let alone kept).
    public static func shouldRead(key: String) -> Bool { key != KeyCatalog.loginKey }

    // MARK: finding the file

    /// The localStorage files under a Library folder that could be the old app's, best first:
    /// a newer-layout file whose origin names capacitor and localhost, then the older layout's
    /// capacitor file and any other newer-layout file holding the app's keys, newest first.
    public static func candidates(library: URL) -> [URL] {
        let fm = FileManager.default
        var roots = [library.appendingPathComponent("WebKit/WebsiteData")]
        if let kids = try? fm.contentsOfDirectory(at: library.appendingPathComponent("WebKit"), includingPropertiesForKeys: nil) {
            for k in kids where k.lastPathComponent != "WebsiteData" { roots.append(k.appendingPathComponent("WebsiteData")) }
        }
        var matched: [URL] = [], legacy: [URL] = [], other: [URL] = []
        for root in roots {
            let old = root.appendingPathComponent("LocalStorage/\(legacyFileName)")
            if fm.fileExists(atPath: old.path) { legacy.append(old) }
            let def = root.appendingPathComponent("Default")
            for top in (try? fm.contentsOfDirectory(at: def, includingPropertiesForKeys: nil)) ?? [] {
                let originMatches = originNamesCapacitor(top.appendingPathComponent("origin"))
                for frame in (try? fm.contentsOfDirectory(at: top, includingPropertiesForKeys: nil)) ?? [] {
                    let db = frame.appendingPathComponent("LocalStorage/\(currentFileName)")
                    guard fm.fileExists(atPath: db.path) else { continue }
                    let frameMatches = originNamesCapacitor(frame.appendingPathComponent("origin"))
                    if originMatches || frameMatches { matched.append(db) } else { other.append(db) }
                }
            }
        }
        // The rest, newest first: on iOS 17 and later WebKit moves the older layout's file into
        // the newer one and may leave the old file behind, stale, so a newer-layout file whose
        // origin could not be read must not lose to it. A file holding none of the app's keys
        // (another site's storage) is not a candidate at all.
        let rest = (legacy + other.filter(holdsAppKeys)).sorted { modified($0) > modified($1) }
        return matched.sorted { modified($0) > modified($1) } + rest
    }

    /// Every file the old app's storage left under a Library folder: each candidate with the "-wal" and "-shm"
    /// beside it. They hold the old app's records and its old login, so Start fresh removes them, and so does
    /// a launch long enough after the import (`leftoversDue`). The app does the removing.
    public static func leftovers(library: URL) -> [URL] { withSiblings(candidates(library: library)) }

    /// Each database followed by its write-ahead log and shared-memory file, whether or not they exist.
    public static func withSiblings(_ files: [URL]) -> [URL] {
        files.flatMap { f in [f, URL(fileURLWithPath: f.path + "-wal"), URL(fileURLWithPath: f.path + "-shm")] }
    }

    /// How long the old app's files stay after they were imported, in days.
    public static let keepDays = 30.0
    /// Whether the old app's files may go at this launch: only after an import that worked (its time), and
    /// only once `keepDays` have passed since. Never before an import.
    public static func leftoversDue(importedAt: Date?, now: Date) -> Bool {
        guard let at = importedAt else { return false }
        return now.timeIntervalSince(at) >= keepDays * 86_400
    }

    /// The newest write to a database: the file or its write-ahead log.
    static func modified(_ url: URL) -> Date {
        let fm = FileManager.default
        return [url.path, url.path + "-wal"].compactMap { (try? fm.attributesOfItem(atPath: $0))?[.modificationDate] as? Date }.max() ?? .distantPast
    }

    /// True when some key in the file is one the old app writes (a known key family).
    static func holdsAppKeys(_ url: URL) -> Bool {
        guard let keys = try? readKeys(at: url) else { return false }
        return keys.contains { KeyCatalog.family(of: $0).group != .unknown }
    }

    /// Every key in the file (values are not read).
    static func readKeys(at url: URL) throws -> [String] {
        try withCopy(of: url) { db in
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT key FROM ItemTable", -1, &stmt, nil) == SQLITE_OK else {
                throw ReadError.query(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(stmt) }
            var out: [String] = []
            while sqlite3_step(stmt) == SQLITE_ROW { out.append(column(stmt, 0)) }
            return out
        }
    }

    /// WebKit writes the origin as a small binary record; the scheme and host appear in it as
    /// text (UTF-8, or UTF-16 on some versions).
    static func originNamesCapacitor(_ url: URL) -> Bool {
        guard let d = try? Data(contentsOf: url) else { return false }
        let bytes = [UInt8](d)
        func has(_ s: String) -> Bool {
            let u8 = Array(s.utf8), u16 = s.utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
            return contains(bytes, u8) || contains(bytes, u16)
        }
        return has("capacitor") && has("localhost")
    }
    static func contains(_ hay: [UInt8], _ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, hay.count >= needle.count else { return false }
        for i in 0...(hay.count - needle.count) where hay[i] == needle[0] && Array(hay[i..<i + needle.count]) == needle { return true }
        return false
    }

    // MARK: reading

    /// Every (key, value) in the file, in row order, without the login key.
    public static func readItems(at url: URL) throws -> [(key: String, value: String)] {
        try withCopy(of: url) { db in
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT key, value FROM ItemTable ORDER BY rowid", -1, &stmt, nil) == SQLITE_OK else {
                throw ReadError.query(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(stmt) }
            var out: [(key: String, value: String)] = []
            while true {
                let rc = sqlite3_step(stmt)
                if rc == SQLITE_DONE { break }
                guard rc == SQLITE_ROW else { throw ReadError.query(String(cString: sqlite3_errmsg(db))) }
                let key = column(stmt, 0)
                guard shouldRead(key: key) else { continue }      // the value column is never read
                out.append((key, column(stmt, 1)))
            }
            return out
        }
    }

    /// The file as an export file: what the app's export would have written, minus
    /// settings:lastExport's refresh (the stored one, if any, is kept as is).
    public static func backupFile(at url: URL) throws -> BackupFile {
        BackupFile.fromStorage(try readItems(at: url))
    }

    /// The old app's storage under a Library folder, as an export file: the best candidate that
    /// holds at least one key the import keeps. An empty or foreign file (WebKit can leave a
    /// fresh, empty database in the newer layout beside the older one) is passed over rather
    /// than imported as "nothing", which would end the first-launch import for good. A file
    /// that cannot be read throws, so the import is tried again at the next launch instead of
    /// falling back to a staler copy. nil when no file holds the app's data.
    public static func oldAppFile(library: URL) throws -> BackupFile? {
        for url in candidates(library: library) {
            let file = try backupFile(at: url)
            if !Migration.records(from: file).records.isEmpty { return file }
        }
        return nil
    }

    /// TEXT reads as UTF-8; a BLOB as UTF-16 little-endian (how WebKit stores values, and keys
    /// in some versions).
    static func column(_ stmt: OpaquePointer?, _ i: Int32) -> String {
        if sqlite3_column_type(stmt, i) == SQLITE_TEXT, let t = sqlite3_column_text(stmt, i) {
            return String(cString: t)
        }
        let n = Int(sqlite3_column_bytes(stmt, i))
        guard n > 0, let p = sqlite3_column_blob(stmt, i) else { return "" }
        let raw = UnsafeRawBufferPointer(start: p, count: n)
        var units = [UInt16](repeating: 0, count: n / 2)
        for j in 0..<(n / 2) { units[j] = UInt16(raw[2 * j]) | UInt16(raw[2 * j + 1]) << 8 }
        return String(decoding: units, as: UTF16.self)
    }

    /// Copies the database and its -wal/-shm to a fresh temporary folder, opens the copy, and
    /// removes the folder afterwards.
    static func withCopy<T>(of url: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("webkit-ls-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let copy = dir.appendingPathComponent(url.lastPathComponent)
        try fm.copyItem(at: url, to: copy)
        for ext in ["-wal", "-shm"] {
            let side = URL(fileURLWithPath: url.path + ext)
            if fm.fileExists(atPath: side.path) { try fm.copyItem(at: side, to: URL(fileURLWithPath: copy.path + ext)) }
        }
        var db: OpaquePointer?
        guard sqlite3_open_v2(copy.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let db else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "no handle"
            sqlite3_close(db)
            throw ReadError.open(msg)
        }
        defer { sqlite3_close(db) }
        return try body(db)
    }
}

/* A made-up WebKit localStorage file, for tests: the same table and encoding WebKit uses. */
public enum LocalStorageFixture {
    public enum Layout { case legacy, current }

    /// Writes `items` into a new localStorage file under `library` in the given layout and returns
    /// its URL. The newer layout gets an `origin` file naming capacitor://localhost.
    @discardableResult
    public static func write(_ items: [(key: String, value: String)], library: URL, layout: Layout) throws -> URL {
        let fm = FileManager.default
        let site = library.appendingPathComponent("WebKit/WebsiteData")
        let url: URL
        switch layout {
        case .legacy:
            let dir = site.appendingPathComponent("LocalStorage")
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            url = dir.appendingPathComponent(WebKitLocalStorage.legacyFileName)
        case .current:
            let top = site.appendingPathComponent("Default/MadeUpSaltedHashA")
            let dir = top.appendingPathComponent("MadeUpSaltedHashA/LocalStorage")
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data([0x09] + Array("capacitor".utf8) + [0x09] + Array("localhost".utf8) + [0x00]).write(to: top.appendingPathComponent("origin"))
            url = dir.appendingPathComponent(WebKitLocalStorage.currentFileName)
        }
        try? fm.removeItem(at: url)
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else { throw WebKitLocalStorage.ReadError.open(url.path) }
        defer { sqlite3_close(db) }
        let create = "CREATE TABLE ItemTable (key TEXT UNIQUE ON CONFLICT REPLACE, value BLOB NOT NULL ON CONFLICT FAIL)"
        guard sqlite3_exec(db, create, nil, nil, nil) == SQLITE_OK else { throw WebKitLocalStorage.ReadError.query(String(cString: sqlite3_errmsg(db))) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO ItemTable (key, value) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK else {
            throw WebKitLocalStorage.ReadError.query(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_exec(db, "BEGIN", nil, nil, nil)
        for (k, v) in items {
            let bytes: [UInt8] = v.utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
            sqlite3_reset(stmt)
            sqlite3_bind_text(stmt, 1, k, -1, transient)
            if bytes.isEmpty { sqlite3_bind_zeroblob(stmt, 2, 0) }
            else { _ = bytes.withUnsafeBytes { sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32(bytes.count), transient) } }
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw WebKitLocalStorage.ReadError.query(String(cString: sqlite3_errmsg(db))) }
        }
        sqlite3_exec(db, "COMMIT", nil, nil, nil)
        return url
    }
}

extension LocalStorageFixture {
    /// A connection that stays open in write-ahead-log mode, as WebKit's does while the old app
    /// runs: rows it adds sit in the -wal file, not in the database, until `close()`.
    public final class OpenWriter {
        private var db: OpaquePointer?
        public init(_ url: URL, adding items: [(key: String, value: String)]) throws {
            guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else { throw WebKitLocalStorage.ReadError.open(url.path) }
            sqlite3_exec(db, "PRAGMA journal_mode=WAL", nil, nil, nil)
            sqlite3_exec(db, "PRAGMA wal_autocheckpoint=0", nil, nil, nil)
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT INTO ItemTable (key, value) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK else {
                throw WebKitLocalStorage.ReadError.query(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(stmt) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            for (k, v) in items {
                let bytes: [UInt8] = v.utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
                sqlite3_reset(stmt)
                sqlite3_bind_text(stmt, 1, k, -1, transient)
                _ = bytes.withUnsafeBytes { sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32(bytes.count), transient) }
                guard sqlite3_step(stmt) == SQLITE_DONE else { throw WebKitLocalStorage.ReadError.query(String(cString: sqlite3_errmsg(db))) }
            }
        }
        public func close() { if let db { sqlite3_close(db) }; db = nil }
        deinit { close() }
    }
}
