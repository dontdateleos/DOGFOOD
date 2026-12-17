import Foundation
import Security
import AppCore
import StoreCore

/* Personal sync's reading and writing (AppCore's PersonalSync does the checking and the blocks).

   Two places a plan can come from and the summary can go to, as in the old app:
   - a folder you pick in Files (OneDrive or any other): plan.json is read, export.json written.
     The folder is kept as a security-scoped bookmark.
   - your own cloud account (Supabase): sign in with email and password; the session tokens are
     kept in the Keychain and nowhere else. The project's address and its public (publishable)
     key are read from the app's Info.plist (PMSyncURL, PMSyncKey); with either empty the cloud
     part says it is not set up and stays off. Nothing is hard-coded here.

   The on/off switch and the bookkeeping (PersonalSync.State) are device state in UserDefaults;
   the old app's sync:* keys are not carried over by the import. Coach keys (agent tokens) are
   not ported.

   The same account also backs up every record key by key (user_data), as the old app's cloud
   backup does: CloudBackup in AppCore keeps the books, CloudBackupRun runs the passes. */
@MainActor
final class SyncClient {
    static let shared = SyncClient()
    private let d = UserDefaults.standard

    var state: PersonalSync.State {
        get { d.data(forKey: "pm.sync.state").flatMap { try? JSONDecoder().decode(PersonalSync.State.self, from: $0) } ?? .init() }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "pm.sync.state") }
    }

    // MARK: folder

    var folderName: String? {
        guard let url = folderURL() else { return nil }
        return url.lastPathComponent
    }
    /// A folder picked in Files. iCloud Drive is refused on purpose, as in the old app's plugin.
    func setFolder(_ url: URL) throws {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        if Self.isICloud(url) { throw SyncError.message("iCloud Drive isn't used for this. Pick a OneDrive folder instead.") }
        d.set(try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil), forKey: "pm.sync.folder")
    }
    static func isICloud(_ url: URL) -> Bool {
        let p = url.path
        if p.contains("com~apple~CloudDocs") || p.contains("Mobile Documents") { return true }
        return (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true
    }
    /// The saved folder; a stale bookmark is refreshed.
    private func folderURL() -> URL? {
        guard let b = d.data(forKey: "pm.sync.folder") else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: b, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) { d.set(fresh, forKey: "pm.sync.folder") }
        }
        return url
    }
    private func inFolder<T>(_ f: (URL) throws -> T) throws -> T {
        guard let url = folderURL() else { throw SyncError.message("No folder chosen") }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        var out: Result<T, Error> = .failure(SyncError.message("Folder unavailable \u{2014} pick it again"))
        var err: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &err) { u in out = Result { try f(u) } }
        if let err { throw err }
        return try out.get()
    }

    /// Writes a file beside the old one, then swaps it in, under a writing coordinator, so a
    /// reader on the other side never sees half a file (the old plugin's writeExport).
    private func writeInFolder(_ name: String, _ data: Data) throws {
        guard let folder = folderURL() else { throw SyncError.message("No folder chosen") }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let dest = folder.appendingPathComponent(name), tmp = folder.appendingPathComponent(".\(name).\(UUID().uuidString).tmp")
        var coordError: NSError?, failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: dest, options: .forReplacing, error: &coordError) { url in
            do {
                try data.write(to: tmp, options: .atomic)
                if FileManager.default.fileExists(atPath: url.path) { _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp) }
                else { try FileManager.default.moveItem(at: tmp, to: url) }
            } catch { failure = error; try? FileManager.default.removeItem(at: tmp) }
        }
        if coordError != nil || failure != nil { throw SyncError.message("Could not write \(name)") }
    }

    // MARK: cloud

    struct Session: Codable { var access_token: String; var refresh_token: String; var expires_at: Double; var user_id: String?; var email: String? }
    var cloudConfigured: Bool { base != nil && key != nil }
    private var base: URL? { (Bundle.main.object(forInfoDictionaryKey: "PMSyncURL") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) } }
    private var key: String? { (Bundle.main.object(forInfoDictionaryKey: "PMSyncKey") as? String).flatMap { $0.isEmpty ? nil : $0 } }
    var session: Session? { Keychain.read("cloud-session").flatMap { try? JSONDecoder().decode(Session.self, from: $0) } }

    private func keep(_ j: [String: Any], email: String?) -> Session? {
        guard let at = j["access_token"] as? String, let rt = j["refresh_token"] as? String else { return nil }
        let user = j["user"] as? [String: Any]
        let exp = (j["expires_at"] as? Double) ?? Date().timeIntervalSince1970 + ((j["expires_in"] as? Double) ?? 3600)
        let s = Session(access_token: at, refresh_token: rt, expires_at: exp, user_id: (user?["id"] as? String) ?? session?.user_id,
                        email: (user?["email"] as? String) ?? email ?? session?.email)
        Keychain.write("cloud-session", (try? JSONEncoder().encode(s)) ?? Data())
        return s
    }

    private func auth(_ path: String, _ body: [String: String]) async throws -> [String: Any] {
        guard let base, let key else { throw SyncError.message("Cloud sync is not set up in this build") }
        guard let url = URL(string: base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/auth/v1/" + path) else {
            throw SyncError.message("Cloud sync is not set up in this build")
        }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: "apikey"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: r)
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (resp as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false else {
            throw SyncError.message((j["msg"] ?? j["error_description"] ?? j["message"]) as? String ?? "Sign-in failed (\((resp as? HTTPURLResponse)?.statusCode ?? 0))")
        }
        return j
    }

    /// Sign in or create the account. nil when it worked; else what to say.
    func signIn(email: String, password: String, create: Bool) async -> String? {
        guard !email.isEmpty, password.count >= 8 else { return "Enter your email and a password of 8+ characters" }
        do {
            let j = try await auth(create ? "signup" : "token?grant_type=password", ["email": email, "password": password])
            if keep(j, email: email) == nil { return "Account created. Confirm it from the email, then sign in." }
            return nil
        } catch { return (error as? SyncError)?.text ?? error.localizedDescription }
    }
    func signOut() { Keychain.delete("cloud-session"); var b = backup; b.forgetAccount(); backup = b }

    /// Account & backup's Delete account: the account and every backup of it on the server
    /// (rpc delete_my_account), then signed out. The data on this phone is not touched.
    func deleteAccount() async throws {
        _ = try await rest("/rest/v1/rpc/delete_my_account", method: "POST", body: Data("{}".utf8))
        signOut()
    }

    private func fresh() async throws -> Session {
        guard let s = session else { throw SyncError.message("Signed out") }
        if s.expires_at > Date().timeIntervalSince1970 + 60 { return s }
        do { if let n = keep(try await auth("token?grant_type=refresh_token", ["refresh_token": s.refresh_token]), email: nil) { return n } }
        catch { signOut() }
        throw SyncError.message("Signed out")
    }

    private func rest(_ path: String, method: String = "GET", body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let base, let key else { throw SyncError.message("Cloud sync is not set up in this build") }
        let s = try await fresh()
        var r = URLRequest(url: URL(string: base.absoluteString + path)!)
        r.httpMethod = method; r.httpBody = body
        r.setValue(key, forHTTPHeaderField: "apikey"); r.setValue("Bearer " + s.access_token, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
        let (data, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw SyncError.message("Cloud \(code) " + String(decoding: data.prefix(160), as: UTF8.self)) }
        return data
    }

    // MARK: account backup (AppCore's CloudBackup keeps the books)

    /// The change list and the account's bookmarks, device state in a file (it holds a line per key).
    private var backupFile: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("cloud-backup.json")
    }
    private var backupCache: CloudBackup.State?
    var backup: CloudBackup.State {
        get {
            if let b = backupCache { return b }
            let b = (try? Data(contentsOf: backupFile)).flatMap { try? JSONDecoder().decode(CloudBackup.State.self, from: $0) } ?? .init()
            backupCache = b; return b
        }
        set { backupCache = newValue; try? JSONEncoder().encode(newValue).write(to: backupFile, options: .atomic) }
    }

    /// fetchRemote: user_data rows synced after `since` (all when nil), a thousand at a time.
    func fetchRemote(since: String?) async throws -> [CloudBackup.Row] {
        var rows: [CloudBackup.Row] = []
        let from = since.flatMap { $0.isEmpty ? nil : "&synced_at=gt." + ($0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0) } ?? ""
        for page in 0..<200 {
            let data = try await rest("/rest/v1/user_data?select=k,v,deleted,updated_at,synced_at&order=synced_at.asc,k.asc&limit=1000&offset=\(page * 1000)" + from)
            let got = (try? JSONParser.parse(bytes: Array(data)))?.array?.compactMap(\.object) ?? []
            rows += got.compactMap(CloudBackup.Row.init)
            if got.count < 1000 { break }
        }
        return rows
    }

    /// Upserts rows, 200 at a time.
    func pushRows(_ rows: [JSONObject]) async throws {
        var i = 0
        while i < rows.count {
            let body = Data(JSONWriter.compact(.array(rows[i..<min(i + 200, rows.count)].map { .object($0) })).utf8)
            _ = try await rest("/rest/v1/user_data?on_conflict=user_id,k", method: "POST", body: body, prefer: "resolution=merge-duplicates,return=minimal")
            i += 200
        }
    }

    /// Every row of this account (Replace my account with this phone).
    func clearAccount(_ uid: String) async throws {
        _ = try await rest("/rest/v1/user_data?user_id=eq." + (uid.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? uid), method: "DELETE", prefer: "return=minimal")
    }

    // MARK: plan in, summary out

    /// The newest plan text, from the cloud when signed in, else the folder. nil when there is none.
    func readPlan() async throws -> String? {
        if session != nil {
            let rows = try JSONSerialization.jsonObject(with: try await rest("/rest/v1/plans?select=plan&order=received_at.desc&limit=1")) as? [[String: Any]] ?? []
            guard let p = rows.first?["plan"] else { return nil }
            return String(decoding: try JSONSerialization.data(withJSONObject: p), as: UTF8.self)
        }
        return try inFolder { u in
            let f = u.appendingPathComponent("plan.json")
            // A OneDrive file may be a placeholder: ask for it to be downloaded first.
            try? FileManager.default.startDownloadingUbiquitousItem(at: f)
            return FileManager.default.fileExists(atPath: f.path) ? try String(contentsOf: f, encoding: .utf8) : nil
        }
    }

    func writeExport(_ value: JSONValue) async throws {
        let text = JSONWriter.pretty(value)
        if let s = session {
            let row: [String: Any] = ["user_id": s.user_id ?? "", "exported_at": ISO8601DateFormatter().string(from: Date()),
                                      "data": try JSONSerialization.jsonObject(with: Data(text.utf8))]
            _ = try await rest("/rest/v1/exports?on_conflict=user_id", method: "POST", body: try JSONSerialization.data(withJSONObject: row),
                               prefer: "resolution=merge-duplicates,return=minimal")
        } else {
            try writeInFolder("export.json", Data(text.utf8))
        }
        var st = state; st.lastExportAt = Date().timeIntervalSince1970 * 1000; state = st
    }
}

enum SyncError: LocalizedError {
    case message(String)
    var text: String { if case .message(let s) = self { return s }; return "" }
    var errorDescription: String? { text }
}

/// The Keychain, for the cloud session's tokens (this device only, after first unlock).
enum Keychain {
    private static func q(_ k: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.touringgroup.dogfood.native.sync", kSecAttrAccount as String: k]
    }
    static func read(_ k: String) -> Data? {
        var q = q(k); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }
    static func write(_ k: String, _ v: Data) {
        delete(k)
        var q = q(k); q[kSecValueData as String] = v; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete(_ k: String) { SecItemDelete(q(k) as CFDictionary) }
}
