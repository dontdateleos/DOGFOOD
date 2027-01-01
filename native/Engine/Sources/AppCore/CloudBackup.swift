import Foundation
import StoreCore

/* Account backup, as the old app's PACEMADE CLOUD BACKUP does it (index.html ~60785). Optional:
   signed out, nothing here runs. Signed in, every saved key is copied to the account's user_data
   table key by key, and keys changed on another phone are copied back. The phone's own records
   are still the ones the app reads. The newest edit to a key wins; a delete leaves a marker so it
   syncs instead of being undone.

   This is the part with no network: which keys go, the change list (`ts`: key -> when it last
   changed here and whether that was a delete), the rows a push sends, what a pulled row does to
   the records, and the first link on a phone that already has data. The app's SyncClient does the
   requests; the login lives only in the Keychain, and sync:cloud:session never goes anywhere.

   A row's value is the stored string, as the old app's localStorage holds it: JSON as
   JSON.stringify writes it, a bare string as it is. So both apps can share one account. */
public enum CloudBackup {
    /// Device-only keys never leave the phone (the old app's DEVICE pattern).
    static let device = SampleKeys.device

    /// Account backup waits while sample data is on (SampleData): no pass, no push.
    public static func paused(_ records: RecordBag) -> Bool { SampleData.isOn(records) }

    /// synced(k): a "family:" key that is not device-only. Keys this app's store does not keep
    /// (KeyCatalog's drop and skip) are left alone too.
    public static func synced(_ k: String) -> Bool {
        guard let i = k.firstIndex(of: ":"), i > k.startIndex else { return false }
        if device.firstMatch(in: k, range: NSRange(k.startIndex..., in: k)) != nil { return false }
        return KeyCatalog.family(of: k).disposition.imported
    }

    /// A row of user_data.
    public struct Row: Equatable, Sendable {
        public var k: String
        public var v: String?
        public var deleted: Bool
        public var updatedAt: String
        public var syncedAt: String?
        public init(k: String, v: String?, deleted: Bool, updatedAt: String, syncedAt: String? = nil) {
            self.k = k; self.v = v; self.deleted = deleted; self.updatedAt = updatedAt; self.syncedAt = syncedAt
        }
        public init?(_ o: JSONObject) {
            guard let k = o.string("k") else { return nil }
            self.init(k: k, v: o.string("v"), deleted: o["deleted"] == .bool(true), updatedAt: o.string("updated_at") ?? "", syncedAt: o.string("synced_at"))
        }
    }

    /// When a key last changed here (epoch ms) and whether that was a delete: the old app's [ms, 0|1].
    public struct Stamp: Codable, Equatable, Sendable {
        public var ms: Double
        public var deleted: Bool
        public init(_ ms: Double, _ deleted: Bool) { self.ms = ms; self.deleted = deleted }
    }

    /// The bookkeeping, device state (the old app's bk:ts and bk:meta).
    public struct State: Codable, Equatable, Sendable {
        public var ts: [String: Stamp] = [:]
        /// The account this phone is linked to; another account means a first link again.
        public var uid: String?
        /// The newest synced_at pulled, and when the last push started (ms).
        public var pulledAt: String?
        public var pushedAt: Double?
        /// When the last pass finished (ms): "Last backed up".
        public var at: Double?
        /// True once every key has gone up encrypted (BackupSeal). nil on phones that backed up
        /// before encryption: the next pass sends everything again, sealed.
        public var sealed: Bool?
        /// True after a password change until every key has gone up under the new key: the old key
        /// is kept ("backup-key-old") so rows not yet sent again still open.
        public var rekeying: Bool?
        /// Deletes the account asked for that were too many to make unasked (CloudBackup.massDelete):
        /// key -> when the account deleted it (ms). They wait here, nothing is removed, until
        /// Back up now says go ahead; an edit here after that time takes the key off the list.
        public var held: [String: Double]?
        /// Everything this account holds is known to be sealed (a full sealed push went through, or
        /// the account was all sealed when this phone linked): from then on a plain row is not one
        /// of ours and is not read (BackupSeal.ours). `sealed` alone is set before that push.
        public var sealedOnly: Bool?
        /// For the days two phones both add to (CloudBackup.joined): the edit time last agreed with the account,
        /// sent or taken. An account row with another time, met by an edit here since, is another phone's.
        public var agreed: [String: Double]?
        public init() {}

        /// resealAll: every backed-up key goes up again on the next push (now encrypted). The
        /// edit times are kept, so newer edits elsewhere still win.
        public mutating func resealAll(_ records: RecordBag, nowMs: Double) {
            for k in records.keys where CloudBackup.synced(k) && ts[k] == nil { ts[k] = Stamp(nowMs, false) }
            pushedAt = 0
            sealed = true
        }

        /// Signing out forgets the account, keeps the change list.
        public mutating func forgetAccount() { uid = nil; pulledAt = nil; pushedAt = nil; at = nil; sealed = nil; rekeying = nil; held = nil; sealedOnly = nil; agreed = nil }

        /// A password change went through on the server and the new key is in place: everything
        /// goes up again (resealAll runs on the next pass, under the new key) and the old key is
        /// kept until that push has gone through.
        public mutating func beginRekey() { sealed = nil; rekeying = true }

        /// Whether the next push sends every key (nothing pushed yet, or a reseal asked for it).
        public var fullPush: Bool { (pushedAt ?? 0) == 0 }

        /// After a push went through: pushedAt moves to when it started. True when the old key can
        /// go (a password change was waiting and this push was a full one).
        public mutating func pushed(startMs: Double, nowMs: Double, wasFull: Bool) -> Bool {
            pushedAt = startMs; at = nowMs
            if wasFull, sealed == true { sealedOnly = true }
            guard rekeying == true, wasFull, sealed == true else { return false }
            rekeying = nil
            return true
        }

        /// Notes the keys whose stored string changed between two sets of records (setItem and
        /// removeItem, when the value is not the same).
        public mutating func note(_ keys: [String], before: RecordBag, after: RecordBag, nowMs: Double) {
            // Sample data (loading it, using it, clearing it) is never noted: nothing made up goes up,
            // and clearing it sends no deletes.
            if SampleData.isOn(before) || SampleData.isOn(after) { return }
            for k in keys where CloudBackup.synced(k) {
                let a = before[k].map(BackupFile.storageString), b = after[k].map(BackupFile.storageString)
                if a == b { continue }
                if b != nil { ts[k] = Stamp(nowMs, false) } else if a != nil { ts[k] = Stamp(nowMs, true) }
            }
        }

        /// pushDirty, without the request: the rows changed since the last push. `startMs` becomes
        /// pushedAt once the rows are sent.
        public mutating func dirtyRows(_ records: RecordBag, uid: String, nowMs: Double) -> [JSONObject] {
            let since = pushedAt ?? 0
            var out: [JSONObject] = []
            for k in ts.keys.sorted() where CloudBackup.synced(k) && ts[k]!.ms >= since {
                // A delete of this key is waiting to be confirmed and is newer than the copy here:
                // the copy stays on the phone and does not go back up over the account's delete.
                if let h = held?[k], h > ts[k]!.ms { continue }
                // A stamp more than a day ahead (a wrong clock, or a row dated ahead) never goes up:
                // it would win over every later edit. It becomes now.
                if ts[k]!.ms > nowMs + CloudBackup.dayMs { ts[k]!.ms = nowMs }
                var d = ts[k]!.deleted
                let v = d ? nil : records[k].map(BackupFile.storageString)
                if !d && v == nil { ts[k] = Stamp(nowMs, true); d = true }
                if CloudBackup.joins(k) { agreed = agreed ?? [:]; agreed![k] = ts[k]!.ms }
                out.append(JSONObject([("user_id", .string(uid)), ("k", .string(k)), ("v", v.map { .string($0) } ?? .null),
                                       ("deleted", .bool(d)), ("updated_at", .string(CloudBackup.iso(ts[k]!.ms)))]))
            }
            return out
        }

        /// applyRow: what a pulled row does to the records (nil: nothing). `force` takes the
        /// account's copy whatever the dates say. With `nowMs`, a row dated more than a day ahead
        /// counts as dated now, so it cannot win over every edit made after it.
        public mutating func apply(_ row: Row, to records: inout RecordBag, force: Bool = false, nowMs: Double? = nil) -> RecordWrite? {
            let k = row.k
            guard CloudBackup.synced(k) else { return nil }
            let rms = CloudBackup.rowTime(row, nowMs: nowMs)
            if !force, CloudBackup.joins(k), !row.deleted, let mine = ts[k], !mine.deleted, let v = row.v, let here = records[k] {
                let base = agreed?[k]
                // Changed here since the last time both had the same, and there by someone else: both are kept.
                if mine.ms > (base ?? pushedAt ?? 0), base.map({ abs($0 - rms) > 1 }) ?? (rms > (pushedAt ?? 0)),
                   let both = CloudBackup.joined(here, BackupFile.backupValue(fromStorage: v), firstNewer: mine.ms >= rms),
                   both != BackupFile.backupValue(fromStorage: v) {
                    agreed = agreed ?? [:]; agreed![k] = rms
                    ts[k] = Stamp(max(nowMs ?? 0, mine.ms, rms) + 1, false)
                    guard both != here else { return nil }
                    records.set(k, both)
                    return (key: k, value: both)
                }
            }
            if !force, let mine = ts[k], mine.ms >= rms { return nil }
            if CloudBackup.joins(k) { agreed = agreed ?? [:]; agreed![k] = rms }
            if row.deleted {
                ts[k] = Stamp(rms, true)
                guard records[k] != nil else { return nil }
                records.set(k, nil)
                return (key: k, value: nil)
            }
            ts[k] = Stamp(rms, false)
            guard let v = row.v else { return nil }
            if records[k].map(BackupFile.storageString) == v { return nil }
            let value = BackupFile.backupValue(fromStorage: v)
            records.set(k, value)
            return (key: k, value: value)
        }

        /// pullNew, given the rows: the writes, and the newest synced_at kept.
        /// `guardDeletes`: when the rows (with any deletes already waiting) would delete too many
        /// records here at once (CloudBackup.massDelete), none of those deletes is made: they wait
        /// in `held` and everything else is applied. `confirmed` (Back up now, after the app kept a
        /// copy) makes them.
        public mutating func pull(_ rows: [Row], records: RecordBag, nowMs: Double? = nil,
                                  guardDeletes: Bool = false, confirmed: Bool = false) -> [RecordWrite] {
            var hold = false
            if guardDeletes && !confirmed {
                var trial = self
                let n = trial.run(rows, records: records, nowMs: nowMs, hold: false).filter { $0.value == nil }.count
                hold = CloudBackup.massDelete(n, of: records.keys.filter(CloudBackup.synced).count)
            }
            return run(rows, records: records, nowMs: nowMs, hold: hold)
        }

        private mutating func run(_ rows: [Row], records: RecordBag, nowMs: Double?, hold: Bool) -> [RecordWrite] {
            var bag = records, writes: [RecordWrite] = [], waiting = held ?? [:]
            for r in rows {
                if let s = r.syncedAt, pulledAt == nil || s > pulledAt! { pulledAt = s }
                if !r.deleted { waiting[r.k] = nil }        // written again on the account since
                if hold, r.deleted, CloudBackup.synced(r.k), bag[r.k] != nil {
                    let rms = CloudBackup.rowTime(r, nowMs: nowMs)
                    if let mine = ts[r.k], mine.ms >= rms { continue }
                    waiting[r.k] = rms
                    continue
                }
                if let w = apply(r, to: &bag, nowMs: nowMs) { writes.append(w) }
            }
            // A waiting delete goes when its record is gone or was edited here after it.
            waiting = waiting.filter { k, ms in bag[k] != nil && (ts[k].map { $0.ms < ms } ?? true) }
            if !hold {
                for k in waiting.keys.sorted() {
                    ts[k] = Stamp(waiting[k]!, true)
                    bag.set(k, nil)
                    writes.append((key: k, value: nil))
                }
                waiting = [:]
            }
            held = waiting.isEmpty ? nil : waiting
            return writes
        }

        /// How many deletes are waiting to be confirmed.
        public var heldCount: Int { held?.count ?? 0 }
    }

    // MARK: one day on two phones

    /// The records two phones both add to on one day: food and water, and the morning (check-in, sleep, Health).
    static func joins(_ k: String) -> Bool { k.hasPrefix("fuel:") || k.hasPrefix("entry:") }

    /// Two copies of a day as one: every meal of both, the most water, and each field from the newer copy, else the
    /// older. Nil when either is not a record.
    static func joined(_ a: JSONValue, _ b: JSONValue, firstNewer: Bool) -> JSONValue? {
        guard let x = a.object, let y = b.object else { return nil }
        let new = firstNewer ? x : y, old = firstNewer ? y : x
        func none(_ v: JSONValue?) -> Bool { v == nil || v == .null || v == .string("") }
        var out = new
        for m in old where none(out[m.key]) && !none(m.value) { out[m.key] = m.value }
        if x["meals"] != nil || y["meals"] != nil {
            var all = new.objects("meals") ?? []
            var have = all.map { JSONWriter.compact(.object($0)) }
            // The same time in both is the same meal, changed on one: the newer copy's stands.
            let old = old.objects("meals") ?? []
            func once(_ l: [JSONObject]) -> Set<Double> { Set(Dictionary(grouping: l.compactMap { $0.number("t") }) { $0 }.filter { $0.value.count == 1 }.keys) }
            let same = once(all).intersection(once(old))
            for m in old {
                if let t = m.number("t"), same.contains(t) { continue }
                let t = JSONWriter.compact(.object(m))
                if let i = have.firstIndex(of: t) { have.remove(at: i) } else { all.append(m) }
            }
            // As they were eaten.
            all = all.enumerated().sorted { let p = $0.element.number("t") ?? 0, q = $1.element.number("t") ?? 0; return p != q ? p < q : $0.offset < $1.offset }.map(\.element)
            out["meals"] = .array(all.map { .object($0) })
            if let w = [x.number("water"), y.number("water")].compactMap({ $0 }).max() { out["water"] = .number(JSONNumber(w)) }
        }
        return .object(out)
    }

    /// A day, in ms: how far ahead of now a time may be before it is not believed.
    static let dayMs: Double = 86_400_000

    /// When a pulled row says it changed (epoch ms). More than a day ahead of `nowMs`: now.
    static func rowTime(_ row: Row, nowMs: Double?) -> Double {
        let ms = parseISO(row.updatedAt) ?? 0
        if let nowMs, ms > nowMs + dayMs { return nowMs }
        return ms
    }

    /// The mass-delete rule: one pull may not, unasked, delete more than 25 records from this
    /// phone, nor 10 or more when that is over a fifth of the records it backs up.
    public static func massDelete(_ deletes: Int, of total: Int) -> Bool {
        deletes > 25 || (deletes >= 10 && Double(deletes) > Double(total) * 0.2)
    }

    /// What Account & backup says while deletes wait.
    public static func heldWords(_ n: Int) -> String {
        "Your account has deleted \(n) record\(n == 1 ? "" : "s") that \(n == 1 ? "is" : "are") still on this phone. Nothing was removed here. Tap Back up now to remove them."
    }

    /// When a record says it was written (epoch ms in its own timestamp, updatedAt or at), if it does.
    static func ownTime(_ v: JSONValue) -> Double? {
        guard let o = v.object else { return nil }
        for k in ["updatedAt", "timestamp", "at"] { if let t = o.number(k), t > 1.5e12, t < 4.1e12 { return t } }
        return nil
    }

    /// What to do on the first link when both the phone and the account have data.
    public enum LinkMode: String, Sendable { case merge, account, device }

    /// The first time on this phone: whether to ask (both sides have days or sessions).
    public static func needsAsking(remote: [Row], records: RecordBag) -> (phone: Int, account: Int)? {
        let live = remote.filter { !$0.deleted && synced($0.k) }
        let mine = records.keys.filter(synced)
        guard !live.isEmpty, dayCount(mine) > 0 else { return nil }
        return (dayCount(mine), dayCount(live.map(\.k)))
    }

    /// link(mode, remote): the writes to the records, and whether every row on the account is
    /// deleted first ("Replace my account with this phone"). The rows to push then come from
    /// `dirtyRows`.
    public static func link(_ mode: LinkMode, remote: [Row], records: RecordBag, state: inout State, uid: String, nowMs: Double)
        -> (writes: [RecordWrite], clearAccount: Bool, changed: Int) {
        var bag = records, writes: [RecordWrite] = [], n = 0
        var remote = remote
        switch mode {
        case .account:
            for k in records.keys where synced(k) { bag.set(k, nil); writes.append((key: k, value: nil)); state.ts[k] = nil }
            for r in remote where !r.deleted { if let w = state.apply(r, to: &bag, force: true, nowMs: nowMs) { writes.append(w); n += 1 } }
        case .device:
            remote = []
            for k in records.keys where synced(k) { state.ts[k] = Stamp(nowMs, false) }
        case .merge where dayCount(records.keys.filter(synced)) == 0 && remote.contains(where: { !$0.deleted && dayCount([$0.k]) > 0 }):
            // A phone just set up, joining an account with days on it: the account's plan, goals and
            // settings are the real ones, whatever the set-up here wrote a minute ago.
            let live = Set(remote.filter { !$0.deleted }.map(\.k))
            for k in records.keys where synced(k) && !live.contains(k) && ["weekplan:", "planned_session:", "planSummary:", "goals:"].contains(where: k.hasPrefix) {
                bag.set(k, nil); writes.append((key: k, value: nil)); state.ts[k] = nil
            }
            for r in remote where !r.deleted || records[r.k] == nil { if let w = state.apply(r, to: &bag, force: true, nowMs: nowMs) { writes.append(w); n += 1 } }
            for k in bag.keys where synced(k) && state.ts[k] == nil { state.ts[k] = Stamp(nowMs, false) }
        case .merge:
            // Keep both on a first link: nothing here has a stamp yet, so the account's copy is not
            // known to be newer. A record on both sides with different values keeps the phone's
            // (and sends it up) unless the phone's copy carries its own time and the account's row
            // is later; a deleted marker never deletes a record that is live here (it goes back up).
            // Signed in here before: the times kept since say which edit is newer, deletes included
            // (not a whole lot of deletes at once: massDelete).
            func newer(_ r: Row) -> Bool { state.ts[r.k].map { $0.ms > 0 && rowTime(r, nowMs: nowMs) > $0.ms } ?? false }
            let going = remote.filter { $0.deleted && synced($0.k) && records[$0.k] != nil && newer($0) }.count
            let deletes = !massDelete(going, of: records.keys.filter(synced).count)
            let have = Set(remote.map(\.k))
            var phoneWins = Set<String>()
            for r in remote {
                if synced(r.k), let mine = records[r.k] {
                    let differs = r.deleted || r.v != BackupFile.storageString(for: mine)
                    let accountNewer = r.deleted ? deletes && newer(r) : newer(r) || (ownTime(mine).map { rowTime(r, nowMs: nowMs) > $0 } ?? false)
                    if differs && !accountNewer { phoneWins.insert(r.k); continue }
                }
                if let w = state.apply(r, to: &bag, force: synced(r.k) && records[r.k] != nil, nowMs: nowMs) { writes.append(w); n += 1 }
            }
            for k in phoneWins { state.ts[k] = Stamp(nowMs, false) }
            for k in records.keys where synced(k) && state.ts[k] == nil { state.ts[k] = Stamp(have.contains(k) ? 0 : nowMs, false) }
        }
        state.uid = uid
        state.held = nil
        state.sealedOnly = nil
        if mode == .device { state.sealed = true }      // every key goes up, sealed
        state.pulledAt = remote.compactMap(\.syncedAt).max()
        state.pushedAt = mode == .account ? nowMs : 0
        // An account row deleted then written again leaves the merged write list with both: keep the last.
        var last: [String: Int] = [:]
        for (i, w) in writes.enumerated() { last[w.key] = i }
        let kept = writes.enumerated().filter { last[$0.element.key] == $0.offset }.map(\.element)
        return (kept, mode == .device, n)
    }

    /// "Start new backup", after the account's backup turned out to be locked with another
    /// password: the account's rows are cleared (the app does that) and this phone links as
    /// "Replace my account with this phone", so every key goes up sealed with this phone's key.
    public static func startNew(records: RecordBag, state: inout State, uid: String, nowMs: Double) {
        _ = link(.device, remote: [], records: records, state: &state, uid: uid, nowMs: nowMs)
    }

    /// Days and sessions among the keys (entry: and training:).
    public static func dayCount<S: Sequence>(_ keys: S) -> Int where S.Element == String {
        keys.filter { $0.hasPrefix("entry:") || $0.hasPrefix("training:") }.count
    }

    /// new Date(ms).toISOString().
    public static func iso(_ ms: Double) -> String {
        let sec = (ms / 1000).rounded(.down), milli = Whole.int((ms - sec * 1000).rounded(.down))
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: sec))
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ", c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!, milli)
    }

    /// Date.parse for the server's timestamps ("2026-06-17T07:30:00.123456+00:00", "…Z"): epoch ms.
    public static func parseISO(_ s: String) -> Double? {
        let re = try! NSRegularExpression(pattern: #"^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?(Z|[+-]\d{2}:?\d{2})?$"#)
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        func g(_ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
        var c = DateComponents()
        c.year = Int(g(1)!); c.month = Int(g(2)!); c.day = Int(g(3)!); c.hour = Int(g(4)!); c.minute = Int(g(5)!); c.second = Int(g(6) ?? "0")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        guard let base = cal.date(from: c) else { return nil }
        var ms = (base.timeIntervalSince1970 * 1000).rounded()
        if let f = g(7) { ms += Double(String((f + "000").prefix(3)))! }
        if let z = g(8), z != "Z" {
            let digits = z.dropFirst().replacingOccurrences(of: ":", with: "")
            let mins = Double(Int(digits.prefix(2))! * 60 + Int(digits.suffix(2))!)
            ms -= (z.hasPrefix("+") ? 1 : -1) * mins * 60000
        }
        return ms
    }
}

/* Backup encryption. Each row's value is sealed on the phone (AES-GCM, the row's key bound in as
   associated data) with a key made from the account password (PBKDF2), before it goes up; the
   server keeps only "enc1:" and the sealed bytes. The key lives in this phone's Keychain. Rows
   written before encryption are plain and still read; the next pass sends them again sealed.
   The cryptography itself is CryptoKit in the app (SyncClient); this is the format. */
public enum BackupSeal {
    public static let prefix = "enc1:"
    public static func isSealed(_ v: String) -> Bool { v.hasPrefix(prefix) }
    /// Whether every live row is sealed, and there is at least one: an account this phone can hold to
    /// sealed rows only from now on.
    public static func allSealed(_ rows: [CloudBackup.Row]) -> Bool {
        let live = rows.filter { !$0.deleted && $0.v != nil }
        return !live.isEmpty && live.allSatisfy { isSealed($0.v!) }
    }
    /// The rows as fetched, less any live plain one once the account is sealed only: nobody with the
    /// password wrote it. Deletes pass (the mass-delete guard watches those).
    public static func ours(_ rows: [CloudBackup.Row], sealedOnly: Bool) -> [CloudBackup.Row] {
        guard sealedOnly else { return rows }
        return rows.filter { $0.deleted || $0.v == nil || isSealed($0.v!) }
    }
    /// The PBKDF2 salt: per account, so the same password gives different keys on two accounts.
    public static func salt(uid: String) -> [UInt8] { Array("uptempo-backup-v1:\(uid)".utf8) }
    public static let rounds: UInt32 = 310_000

    /// Rows with each live value passed through `seal` (deleted rows carry no value).
    public static func sealRows(_ rows: [JSONObject], _ seal: (String, String) throws -> String) rethrows -> [JSONObject] {
        try rows.map { r in
            guard let k = r.string("k"), let v = r.string("v"), !isSealed(v) else { return r }
            var o = r; o["v"] = .string(try seal(k, v)); return o
        }
    }
    /// Why sealed rows could not be opened.
    public enum OpenError: Error, Equatable, LocalizedError {
        /// Signed in before encryption, or the key is gone: the password once more makes it.
        case noKey
        /// No key this phone holds opens them: they were sealed under another password (reset by
        /// email, or changed on another phone).
        case otherPassword
        public var errorDescription: String? {
            switch self {
            case .noKey: return "Enter your password to keep backing up"
            case .otherPassword: return "Your backup was locked with your old password."
            }
        }
    }

    /// Pulled rows opened with the first key that opens each one (the current key, then the one
    /// kept from before a password change). Plain rows as they are.
    public static func openRows<K>(_ rows: [CloudBackup.Row], keys: [K], _ open: (K, String, String) throws -> String) throws -> [CloudBackup.Row] {
        guard rows.contains(where: { $0.v.map(isSealed) ?? false }) else { return rows }
        guard !keys.isEmpty else { throw OpenError.noKey }
        return try rows.map { r in
            guard let v = r.v, isSealed(v) else { return r }
            for key in keys { if let plain = try? open(key, r.k, v) { var o = r; o.v = plain; return o } }
            throw OpenError.otherPassword
        }
    }

    /// Pulled rows with sealed values opened; plain ones (from before encryption) as they are.
    public static func openRows(_ rows: [CloudBackup.Row], _ open: (String, String) throws -> String) rethrows -> [CloudBackup.Row] {
        try rows.map { r in
            guard let v = r.v, isSealed(v) else { return r }
            var o = r; o.v = try open(r.k, v); return o
        }
    }
}

/// Change password's checks before anything is sent. nil: go ahead.
public enum PasswordChange {
    public static func problem(current: String, new: String, rekeying: Bool, hasKey: Bool) -> String? {
        if current.isEmpty { return "Enter your current password" }
        if new.count < 8 { return "The new password needs 8+ characters" }
        if new == current { return "The new password is the same as the current one" }
        if !hasKey { return "Unlock your backup first" }
        if rekeying { return "Back up once before changing your password again" }
        return nil
    }
}
