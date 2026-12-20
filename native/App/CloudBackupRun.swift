import Foundation
import AppCore
import StoreCore

/* Account backup's passes, as the old app's run, firstLink and link do them: pull what changed on
   the account, apply it (the newest edit to a key wins), push what changed here. AppCore's
   CloudBackup keeps the books; SyncClient sends the requests. Signed out, nothing runs.

   A pass runs when the app opens, four seconds after a change, after signing in, and from
   Back up now. The bookkeeping is read and written between awaits, never held across one, so a
   change made while a pass is out is not lost. */
extension AppModel {
    /// Info.plist's PMBackupOn: account backup (and Delete account) only when it is true.
    static var backupOn: Bool { (Bundle.main.object(forInfoDictionaryKey: "PMBackupOn") as? Bool) == true }

    private var nowMs: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

    /// Notes changed keys for the next push, and schedules one when signed in.
    func noteBackup(_ keys: [String], before: RecordBag) {
        let c = SyncClient.shared
        var st = c.backup
        let old = st.ts
        st.note(keys, before: before, after: records, nowMs: nowMs)
        guard st.ts != old else { return }
        c.backup = st
        guard let s = c.session, s.user_id != nil, st.uid == s.user_id else { return }
        backupTask?.cancel()
        backupTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { await self.backupRun() }
        }
    }

    /// run(): one pass. What went wrong, if anything, is left in backupMessage.
    func backupRun() async {
        let c = SyncClient.shared
        // Off in test builds until the side-by-side test (PLAN step 5): the account is shared with
        // the current app, so nothing is pulled or pushed unless Info.plist's PMBackupOn is true.
        guard Self.backupOn else {
            backupMessage = "Account backup is off in this test build"; return
        }
        guard let s = c.session, let uid = s.user_id, !backupBusy, cloudAsk == nil else { return }
        // Encrypted backup needs the key, made from the password at sign in.
        guard c.backupKey != nil else { backupMessage = "Enter your password to keep backing up"; return }
        if c.backup.uid != uid { await firstLink(uid); return }
        // A phone that backed up before encryption sends everything again, sealed.
        if c.backup.sealed != true { var st = c.backup; st.resealAll(records, nowMs: nowMs); c.backup = st }
        backupBusy = true; backupMessage = ""
        defer { backupBusy = false }
        do {
            let rows = try await c.fetchRemote(since: c.backup.pulledAt)
            var st = c.backup
            let w = st.pull(rows, records: records)
            c.backup = st
            if !w.isEmpty { write(w, fromAccount: true) }
            try await push(uid)
            if !w.isEmpty { showToast("Synced \(w.count) change\(w.count == 1 ? "" : "s") from your other device") }
        } catch { backupMessage = (error as? SyncError)?.text ?? error.localizedDescription }
    }

    /// pushDirty: what changed since the last push goes up; pushedAt moves to when it started.
    private func push(_ uid: String) async throws {
        let c = SyncClient.shared
        let start = nowMs
        var st = c.backup
        let rows = st.dirtyRows(records, uid: uid, nowMs: start)
        c.backup = st
        try await c.pushRows(rows)
        var done = c.backup
        done.pushedAt = start; done.at = nowMs
        c.backup = done
    }

    /// The first time on this phone: links straight away unless both sides have days, then asks.
    private func firstLink(_ uid: String) async {
        backupBusy = true; backupMessage = ""
        do {
            let remote = try await SyncClient.shared.fetchRemote(since: nil)
            if let ask = CloudBackup.needsAsking(remote: remote, records: records) {
                backupBusy = false
                cloudAsk = ask
                return
            }
            backupBusy = false
            try await link(.merge, uid: uid, remote: remote)
        } catch {
            backupBusy = false
            backupMessage = (error as? SyncError)?.text ?? error.localizedDescription
        }
    }

    /// The answer to the first-link question; nil is Not now.
    func answerCloudAsk(_ mode: CloudBackup.LinkMode?) async {
        cloudAsk = nil
        guard let mode, let uid = SyncClient.shared.session?.user_id else { return }
        do { try await link(mode, uid: uid, remote: nil) }
        catch { backupMessage = (error as? SyncError)?.text ?? error.localizedDescription }
    }

    /// link(mode, remote): Keep both, Replace this phone with my account, or Replace my account
    /// with this phone; then everything this phone should send goes up.
    private func link(_ mode: CloudBackup.LinkMode, uid: String, remote: [CloudBackup.Row]?) async throws {
        let c = SyncClient.shared
        backupBusy = true
        defer { backupBusy = false }
        let rows: [CloudBackup.Row]
        if let remote { rows = remote } else { rows = try await c.fetchRemote(since: nil) }
        if mode == .device { try await c.clearAccount(uid) }
        var st = c.backup
        let r = CloudBackup.link(mode, remote: rows, records: records, state: &st, uid: uid, nowMs: nowMs)
        c.backup = st
        if !r.writes.isEmpty { write(r.writes, fromAccount: true) }
        try await push(uid)
        showToast(r.changed > 0 || mode == .account ? "Backed up and synced" : "Backed up")
    }
}
