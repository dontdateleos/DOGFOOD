import UIKit
import Foundation
import Security
import CryptoKit
import CommonCrypto
import AppCore
import StoreCore

/* Your own cloud account (Supabase) and its backup. Sign in with email and password; the session
   tokens are kept in the Keychain and nowhere else. The project's address and its public
   (publishable) key are read from the app's Info.plist (PMSyncURL, PMSyncKey); with either empty
   the account says it is not set up and stays off. Nothing is hard-coded here.

   The account backs up every record key by key (user_data), as the old app's cloud backup does:
   CloudBackup in AppCore keeps the books, CloudBackupRun runs the passes. Every value is encrypted
   on this phone before it goes up (BackupSeal: AES-GCM, with a key made from the password at sign
   in and kept in the Keychain as "backup-key"), so the server holds only sealed bytes.

   The same account carries personal sync with an outside coach (Settings › Phone and watch › Coach, CoachRun.swift):
   coach keys (agent_tokens, made and revoked by RPC), the coach's latest plan (plans), its change
   proposals (proposals) and the summary the coach reads (exports, one row, NOT encrypted so the
   coach can read it). AppCore's PersonalSync and Coach do the checking and the words. The Files
   folder way of the old app stays cut (CUTS.md). */
@MainActor
final class SyncClient {
    static let shared = SyncClient()

    // MARK: cloud

    struct Session: Codable { var access_token: String; var refresh_token: String; var expires_at: Double; var user_id: String?; var email: String? }
    var cloudConfigured: Bool { base != nil && key != nil }
    private var base: URL? { (Bundle.main.object(forInfoDictionaryKey: "PMSyncURL") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) } }
    private var key: String? { (Bundle.main.object(forInfoDictionaryKey: "PMSyncKey") as? String).flatMap { $0.isEmpty ? nil : $0 } }
    /// The newest session this run has seen. The Keychain can refuse a write (the phone locked
    /// during a background wake); the session the server just gave is still the one to use, because
    /// the refresh token before it no longer works.
    private var latest: Session?
    var session: Session? {
        if let latest { return latest }
        return Keychain.read("cloud-session").flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    private func keep(_ j: [String: Any], email: String?) -> Session? {
        guard let at = j["access_token"] as? String, let rt = j["refresh_token"] as? String else { return nil }
        let user = j["user"] as? [String: Any]
        let exp = (j["expires_at"] as? Double) ?? Date().timeIntervalSince1970 + ((j["expires_in"] as? Double) ?? 3600)
        let s = Session(access_token: at, refresh_token: rt, expires_at: exp, user_id: (user?["id"] as? String) ?? session?.user_id,
                        email: (user?["email"] as? String) ?? email ?? session?.email)
        latest = s
        UserDefaults.standard.removeObject(forKey: Self.droppedKey)
        // If the Keychain refuses (locked), `latest` stands for this run all the same.
        Keychain.write("cloud-session", (try? JSONEncoder().encode(s)) ?? Data())
        return s
    }

    private func auth(_ path: String, _ body: [String: String], method: String = "POST", bearer: String? = nil,
                      doing: AccountWords.Doing, timeout: TimeInterval? = nil) async throws -> [String: Any] {
        guard let base, let key else { throw SyncError.message("Cloud sync is not set up in this build") }
        guard let url = URL(string: base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/auth/v1/" + path) else {
            throw SyncError.message("Cloud sync is not set up in this build")
        }
        var r = URLRequest(url: url)
        r.httpMethod = method
        if let timeout { r.timeoutInterval = timeout }
        r.setValue(key, forHTTPHeaderField: "apikey"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let bearer { r.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await Self.send(r)
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            // The server's own words are matched, never shown (AccountWords).
            let said = (j["msg"] ?? j["error_description"] ?? j["message"]) as? String
            let name = (j["error_code"] ?? j["error"]) as? String
            throw SyncError.status(code, AccountWords.auth(status: code, code: name, said: said, doing: doing))
        }
        return j
    }

    /// Sign in or create the account. nil when it worked; else what to say.
    func signIn(email: String, password: String, create: Bool) async -> String? {
        guard !email.isEmpty, password.count >= 8 else { return "Enter your email and a password of 8+ characters" }
        do {
            // A new account's confirmation email opens the account page too (it says "Your email is
            // confirmed"); without redirect_to Supabase sends people to its Site URL instead.
            let page = Self.accountPage.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? Self.accountPage
            let j = try await auth(create ? "signup?redirect_to=" + page : "token?grant_type=password", ["email": email, "password": password],
                                   doing: create ? .signUp : .signIn)
            guard let s = keep(j, email: email) else { return "Account created. Confirm it from the email, then sign in." }
            if let uid = s.user_id { Keychain.write("backup-key", Seal.key(password: password, uid: uid)) }
            return nil
        } catch SyncError.offline { return "No connection. Try again when you're online." }
        catch { return (error as? SyncError)?.text ?? error.localizedDescription }
    }
    /// Signs out here at once, then tells the server so this phone's refresh token stops working
    /// (`revoke`; best effort, never waited for).
    /// Signed out by the server, not by you: Settings says so until the next sign in.
    static let droppedKey = "pm.signedOutByServer"
    var dropped: Bool { session == nil && UserDefaults.standard.bool(forKey: Self.droppedKey) }

    func signOut(revoke: Bool = true) {
        UserDefaults.standard.removeObject(forKey: Self.droppedKey)
        let was = session
        latest = nil
        Keychain.delete("cloud-session"); Keychain.delete("backup-key"); Keychain.delete("backup-key-old")
        var b = backup; b.forgetAccount(); backup = b
        if revoke, let was, cloudConfigured { Task { @MainActor in await self.endOnServer(was) } }
    }

    /// POST /auth/v1/logout for this phone's session only (scope local: other devices stay signed
    /// in). An access token that has run out cannot end anything, so the refresh token is spent
    /// once for one that can; that session is never kept. Any failure is let go.
    private func endOnServer(_ s: Session) async {
        var token = s.access_token
        if s.expires_at <= Date().timeIntervalSince1970 + 5 {
            guard let j = try? await auth("token?grant_type=refresh_token", ["refresh_token": s.refresh_token], doing: .refresh, timeout: 8),
                  let at = j["access_token"] as? String else { return }
            token = at
        }
        _ = try? await auth("logout?scope=local", [:], bearer: token, doing: .refresh, timeout: 8)
    }

    /// The backup's encryption key (nil: signed in before encryption, or signed out).
    var backupKey: Data? { Keychain.read("backup-key") }
    /// The key from before a password change, kept until every row has gone up again under the
    /// new one (CloudBackup.State.rekeying). Only ever used to open, never to seal.
    var oldBackupKey: Data? { Keychain.read("backup-key-old") }
    /// The old key goes once a full push under the new key went through.
    func retireOldKey() { Keychain.delete("backup-key-old") }

    /// Change password. The current one is checked by signing in with it, the server takes the new
    /// one, and only then does the backup key change: the old key is kept as "backup-key-old"
    /// and the next pass sends every row again sealed under the new key. nil when it worked;
    /// else what failed (and the key is as it was).
    func changePassword(current: String, new: String) async -> String? {
        guard let e = session?.email, let uid = session?.user_id else { return "Sign out, then sign in again" }
        if let p = PasswordChange.problem(current: current, new: new, rekeying: backup.rekeying == true, hasKey: backupKey != nil) { return p }
        let s: Session
        do {
            guard let got = keep(try await auth("token?grant_type=password", ["email": e, "password": current], doing: .checkPassword), email: e) else {
                return "Could not check your current password"
            }
            s = got
        } catch { return (error as? SyncError)?.text ?? error.localizedDescription }
        do { _ = try await auth("user", ["password": new], method: "PUT", bearer: s.access_token, doing: .newPassword) }
        catch { return "Could not change the password: " + ((error as? SyncError)?.text ?? error.localizedDescription) }
        // The server has the new password: swap the key. The old one opens rows not yet sent again.
        if let old = backupKey { Keychain.write("backup-key-old", old) }
        Keychain.write("backup-key", Seal.key(password: new, uid: uid))
        var b = backup; b.beginRekey(); backup = b
        return nil
    }

    /// Signed in from before encryption: the password once more makes the key. nil when it worked.
    func unlock(password: String) async -> String? {
        guard let e = session?.email else { return "Sign out, then sign in again" }
        return await signIn(email: e, password: password, create: false)
    }

    /// Account's Delete account: the account and every backup of it on the server
    /// (rpc delete_my_account), then signed out. The data on this phone is not touched.
    func deleteAccount() async throws {
        _ = try await rest("/rest/v1/rpc/delete_my_account", method: "POST", body: Data("{}".utf8))
        signOut(revoke: false)      // the account and its sessions are gone with it
    }

    /// The one refresh in flight: backup and coach can both ask at launch, and a refresh token
    /// works once, so the second caller waits for the first instead of spending it again.
    private var refreshing: Task<Session, Error>?

    /// A session whose access token is good for another minute. Signs out only when the server
    /// turns the refresh token down (400/401); no signal, a timeout or a server error keep the
    /// session and throw SyncError.offline (or the status), so the next pass tries again.
    private func fresh() async throws -> Session {
        guard let s = session else { throw SyncError.message("Signed out") }
        if s.expires_at > Date().timeIntervalSince1970 + 60 { return s }
        if let running = refreshing { return try await running.value }
        // A refresh token works once. Spent while the app is going to sleep, the answer can be lost
        // with the new one in it, and the next try with the old token is refused: signed out. So
        // only refresh while the app is open, and ask iOS for the time to finish.
        guard UIApplication.shared.applicationState == .active else { throw SyncError.offline }
        let token = s.refresh_token
        let t = Task<Session, Error> { @MainActor in
            let bg = UIApplication.shared.beginBackgroundTask(withName: "session-refresh")
            defer { if bg != .invalid { UIApplication.shared.endBackgroundTask(bg) } }
            do {
                let answer = try await self.auth("token?grant_type=refresh_token", ["refresh_token": token], doing: .refresh)
                // Signed out (or signed in afresh) while this was in the air: its answer is not kept.
                guard self.session?.refresh_token == token else { throw SyncError.message("Signed out") }
                guard let n = self.keep(answer, email: nil) else {
                    throw SyncError.message("Could not refresh the session")
                }
                return n
            } catch SyncError.status(let code, _) where code == 400 || code == 401 {
                // Only sign out if the session is still the one this refresh was for.
                if self.session?.refresh_token == token { self.signOut(revoke: false); UserDefaults.standard.set(true, forKey: Self.droppedKey) }
                throw SyncError.message("Signed out. Sign in again to keep backing up.")
            }
        }
        refreshing = t
        defer { refreshing = nil }
        return try await t.value
    }

    /// The one session every request goes through: nothing it gets is kept on disk (no cache, no
    /// cookies), so tokens and backup rows never sit in a cache file.
    private static let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        return URLSession(configuration: c)
    }()

    /// One request; a failure to reach the server becomes SyncError.offline.
    private static func send(_ r: URLRequest) async throws -> (Data, URLResponse) {
        do { return try await net.data(for: r) }
        catch is URLError { throw SyncError.offline }
    }

    /// A food the list lacks (AppCore FoodWanted): its tidied name alone, sent with the app's public key
    /// and no account, so nothing ties it to a person. Best effort: a failure is dropped.
    func wantFood(_ name: String) async { await want("food_want", name) }
    /// The same for a lift the app does not have (AppCore LiftWanted).
    func wantLift(_ name: String) async { await want("lift_want", name) }
    private func want(_ function: String, _ name: String) async {
        guard let base, let key, let url = URL(string: base.absoluteString + "/rest/v1/rpc/" + function) else { return }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: "apikey"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["p_name": name])
        _ = try? await Self.send(r)
    }

    private func rest(_ path: String, method: String = "GET", body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let base, let key else { throw SyncError.message("Cloud sync is not set up in this build") }
        let s = try await fresh()
        var r = URLRequest(url: URL(string: base.absoluteString + path)!)
        r.httpMethod = method; r.httpBody = body
        r.setValue(key, forHTTPHeaderField: "apikey"); r.setValue("Bearer " + s.access_token, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
        let (data, resp) = try await Self.send(r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        // The server's answer can name tables and rules: it is not shown (AccountWords).
        guard (200..<300).contains(code) else { throw SyncError.status(code, AccountWords.rest(status: code)) }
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

    /// Whether the last whole fetch (since nil) found every live row sealed.
    var fetchedAllSealed = false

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
        // The current key, then the one kept from before a password change. BackupSeal.OpenError
        // .otherPassword: none opens them (AppModel offers Start new backup).
        let keys = [backupKey, oldBackupKey].compactMap { $0 }
        // A whole fetch that is all sealed: the link that follows can hold the account to that.
        if since == nil { fetchedAllSealed = BackupSeal.allSealed(rows) }
        rows = BackupSeal.ours(rows, sealedOnly: backup.sealedOnly == true)
        return try BackupSeal.openRows(rows, keys: keys) { key, k, v in try Seal.open(v, key: key, row: k) }
    }

    /// Upserts rows, 200 at a time.
    func pushRows(_ rows: [JSONObject]) async throws {
        guard let key = backupKey else { throw SyncError.message("Enter your password to keep backing up") }
        let rows = try BackupSeal.sealRows(rows) { k, v in try Seal.seal(v, key: key, row: k) }
        var i = 0
        while i < rows.count {
            let body = Data(JSONWriter.compact(.array(rows[i..<min(i + 200, rows.count)].map { .object($0) })).utf8)
            _ = try await rest("/rest/v1/user_data?on_conflict=user_id,k", method: "POST", body: body, prefer: "resolution=merge-duplicates,return=minimal")
            i += 200
        }
    }

    // MARK: coach (personal sync)

    /// Personal sync's bookkeeping (PersonalSync.State), device state in UserDefaults.
    var coachState: PersonalSync.State {
        get { UserDefaults.standard.data(forKey: "pm.sync.state").flatMap { try? JSONDecoder().decode(PersonalSync.State.self, from: $0) } ?? .init() }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "pm.sync.state") }
    }
    /// The project's address and public key, for the coach's instructions.
    var projectURL: String? { base?.absoluteString }
    var publicKey: String? { key }

    private func parse(_ d: Data) -> JSONValue? { try? JSONParser.parse(bytes: Array(d)) }
    private func body(_ o: JSONObject) -> Data { Data(JSONWriter.compact(.object(o)).utf8) }

    /// The newest plan the coach sent (its text), or nil.
    func readPlan() async throws -> String? {
        let rows = parse(try await rest("/rest/v1/plans?select=plan&order=received_at.desc&limit=1"))?.array ?? []
        guard let p = rows.first?.object?["plan"], p.object != nil else { return nil }
        return JSONWriter.compact(p)
    }

    /// The summary, upserted as this account's one exports row (plain JSON: the coach reads it).
    func writeExport(_ v: JSONValue) async throws {
        guard let uid = session?.user_id else { throw SyncError.message("Signed out") }
        let row = JSONObject([("user_id", .string(uid)), ("exported_at", .string(ISO8601DateFormatter().string(from: Date()))), ("data", v)])
        _ = try await rest("/rest/v1/exports?on_conflict=user_id", method: "POST", body: body(row), prefer: "resolution=merge-duplicates,return=minimal")
    }

    /// This account's coach keys, newest first. Revoked ones are left out by the server, so a
    /// long history of them can never push a live key off the list.
    func coachKeys() async throws -> [CoachKey.Key] {
        CoachKey.keys(parse(try await rest("/rest/v1/agent_tokens?select=id,scope,label,created_at,last_used_at,revoked&revoked=eq.false&order=created_at.desc&limit=50")))
    }

    /// A new key: the raw key, which the server never stores (only its hash).
    func makeKey(_ scope: CoachKey.Scope) async throws -> String {
        let b = JSONObject([("p_scope", .string(scope.rawValue)), ("p_label", .string(scope.label))])
        guard let raw = CoachKey.raw(parse(try await rest("/rest/v1/rpc/create_agent_token", method: "POST", body: body(b)))) else {
            throw SyncError.message("Could not make a key")
        }
        return raw
    }

    func revokeKey(_ id: String) async throws {
        _ = try await rest("/rest/v1/rpc/revoke_agent_token", method: "POST", body: body(JSONObject([("p_id", .string(id))])))
    }

    /// The coach's change proposals still waiting, oldest first.
    func pendingChanges() async throws -> [JSONObject] {
        parse(try await rest("/rest/v1/proposals?select=id,type,note,payload,created_at&status=eq.pending&order=created_at.asc&limit=20"))?
            .array?.compactMap(\.object) ?? []
    }

    /// A change proposal answered: the coach sees it accepted or turned down (read_proposals).
    func decideChange(_ id: String, accepted: Bool) async throws {
        let b = JSONObject([("status", .string(accepted ? "accepted" : "rejected")), ("decided_at", .string(ISO8601DateFormatter().string(from: Date())))])
        let q = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? id
        _ = try await rest("/rest/v1/proposals?id=eq." + q, method: "PATCH", body: body(b), prefer: "return=minimal")
    }

    /// Every row of this account (Replace my account with this phone).
    func clearAccount(_ uid: String) async throws {
        _ = try await rest("/rest/v1/user_data?user_id=eq." + (uid.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? uid), method: "DELETE", prefer: "return=minimal")
    }

}

/// The backup's cryptography (the format is AppCore's BackupSeal).
enum Seal {
    /// PBKDF2-SHA256 of the password, salted per account: 32 bytes.
    static func key(password: String, uid: String) -> Data {
        var out = [UInt8](repeating: 0, count: 32)
        let salt = BackupSeal.salt(uid: uid)
        _ = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count, salt, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), BackupSeal.rounds, &out, out.count)
        return Data(out)
    }
    /// AES-GCM with the row's key as associated data, so a sealed value can't be moved to another row.
    static func seal(_ v: String, key: Data, row: String) throws -> String {
        let box = try AES.GCM.seal(Data(v.utf8), using: SymmetricKey(data: key), authenticating: Data(row.utf8))
        guard let c = box.combined else { throw SyncError.message("Could not encrypt the backup") }
        return BackupSeal.prefix + c.base64EncodedString()
    }
    static func open(_ v: String, key: Data, row: String) throws -> String {
        guard let d = Data(base64Encoded: String(v.dropFirst(BackupSeal.prefix.count))) else { throw SyncError.message("Unreadable backup row") }
        let plain = try AES.GCM.open(try AES.GCM.SealedBox(combined: d), using: SymmetricKey(data: key), authenticating: Data(row.utf8))
        return String(decoding: plain, as: UTF8.self)
    }
}

enum SyncError: LocalizedError {
    case message(String)
    /// The server answered with this status; the words are ours for it (AccountWords).
    case status(Int, String)
    /// The server could not be reached (no signal, a timeout). The session is kept.
    case offline
    var text: String {
        switch self {
        case .message(let s): return s
        case .status(_, let s): return s
        case .offline: return "Offline. Trying again when you're back online."
        }
    }
    var isOffline: Bool { if case .offline = self { return true }; return false }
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
    /// Updates in place (a failed write never leaves nothing behind); true when it was kept.
    @discardableResult
    static func write(_ k: String, _ v: Data) -> Bool {
        let attrs: [String: Any] = [kSecValueData as String: v, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let up = SecItemUpdate(q(k) as CFDictionary, attrs as CFDictionary)
        if up == errSecSuccess { return true }
        guard up == errSecItemNotFound else { return false }
        var add = q(k); add.merge(attrs) { $1 }
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
    static func delete(_ k: String) { SecItemDelete(q(k) as CFDictionary) }
}

extension SyncClient {
    /// The page the reset and confirmation emails open (docs/account.html on GitHub Pages). It must
    /// also be in Supabase's Redirect URLs list, or Supabase falls back to the Site URL.
    static let accountPage = "https://dontdateleos.github.io/dogfood/account.html"

    /// Forgot password, with the email's link sent back to the account page. nil when it was sent.
    func recover(email: String, redirect: String) async -> String? {
        guard !email.isEmpty else { return "Enter your email first" }
        let to = redirect.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? redirect
        do { _ = try await auth("recover?redirect_to=" + to, ["email": email], doing: .recover); return nil }
        catch { return (error as? SyncError)?.text ?? error.localizedDescription }
    }

    /// The coach summary (this account's exports row) deleted, once no key can read it.
    func deleteExport() async throws {
        guard let uid = session?.user_id else { throw SyncError.message("Signed out") }
        _ = try await rest("/rest/v1/exports?user_id=eq." + (uid.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? uid),
                           method: "DELETE", prefer: "return=minimal")
    }
}
