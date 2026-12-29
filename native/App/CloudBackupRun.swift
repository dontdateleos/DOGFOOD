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

    /// run(): one pass. What went wrong, if anything, is left in backupMessage. true only when
    /// a pass ran to the end (false when one was already going, it asked first, or it failed),
    /// so Back up now never says "Backed up" for a pass that did not happen.
    /// `force`: Back up now, which asks the first-link question again after Not now.
    @discardableResult
    func backupRun(force: Bool = false) async -> Bool {
        let c = SyncClient.shared
        // Off in test builds until the side-by-side test (PLAN step 5): the account is shared with
        // the current app, so nothing is pulled or pushed unless Info.plist's PMBackupOn is true.
        guard Self.backupOn else {
            backupMessage = "Account backup is off in this test build"; return false
        }
        // Sample data on: nothing made up goes to the account (CloudBackup.paused).
        guard !CloudBackup.paused(records) else { backupMessage = "Backup waits while sample data is on"; return false }
        guard let s = c.session, let uid = s.user_id, !backupBusy, cloudAsk == nil, !backupLocked else { return false }
        // Encrypted backup needs the key, made from the password at sign in.
        guard c.backupKey != nil else { backupMessage = "Enter your password to keep backing up"; return false }
        if c.backup.uid != uid {
            // Not now on the first-link question: not asked again at every launch, only from Back up now.
            if !force && UserDefaults.standard.string(forKey: Self.notNowKey) == uid {
                backupMessage = "Not linked yet. Tap Back up now to choose."
                return false
            }
            return await firstLink(uid)
        }
        // A phone that backed up before encryption sends everything again, sealed.
        if c.backup.sealed != true { var st = c.backup; st.resealAll(records, nowMs: nowMs); c.backup = st }
        backupBusy = true; backupMessage = ""; backupOffline = false
        defer { backupBusy = false }
        do {
            let rows = try await c.fetchRemote(since: c.backup.pulledAt)
            var st = c.backup
            // Too many deletes at once wait (CloudBackup.massDelete). Back up now, tapped while
            // they wait, makes them, and only after a copy of this phone was kept (the restore's
            // undo copy). No await between the copy and the write.
            let confirmed = force && st.heldCount > 0
            if confirmed, !keepUndoCopy() {
                backupMessage = "Could not keep a copy of this phone's data, so nothing was removed"
                return false
            }
            let w = st.pull(rows, records: records, nowMs: nowMs, guardDeletes: true, confirmed: confirmed)
            c.backup = st
            if !w.isEmpty { write(w, fromAccount: true) }
            if confirmed { restoreDone() }
            try await push(uid)
            if st.heldCount > 0 {
                backupMessage = CloudBackup.heldWords(st.heldCount)
                if !w.isEmpty { showToast("Synced \(w.count) change\(w.count == 1 ? "" : "s") from your other device") }
                return false
            }
            let gone = w.filter { $0.value == nil }.count
            if confirmed && gone > 0 {
                showToast("Removed \(gone) record\(gone == 1 ? "" : "s") your account had deleted", undo: { [weak self] in
                    guard let self else { return }
                    self.showToast(self.undoRestore())
                }, long: true)
            } else if !w.isEmpty { showToast("Synced \(w.count) change\(w.count == 1 ? "" : "s") from your other device") }
            return true
        } catch { backupFailed(error); return false }
    }

    /// What went wrong, in backupMessage; a backup no key here opens offers Start new backup.
    private func backupFailed(_ error: Error) {
        backupOffline = (error as? SyncError)?.isOffline == true
        if let e = error as? BackupSeal.OpenError {
            backupMessage = e.localizedDescription
            if e == .otherPassword { backupLocked = true }
        } else {
            backupMessage = (error as? SyncError)?.text ?? error.localizedDescription
        }
        // Backup has stopped, and nothing else on screen would say so.
        if SyncClient.shared.dropped { showToast("Signed out. Sign in again in Settings to keep backing up.", long: true) }
    }

    /// Start new backup (Account & backup, after the backup turned out locked with another
    /// password, and only from that tap): the account's rows are deleted and every key on this
    /// phone goes up sealed with this phone's key.
    func startNewBackup() async {
        let c = SyncClient.shared
        guard Self.backupOn, !CloudBackup.paused(records), let uid = c.session?.user_id, c.backupKey != nil, !backupBusy else { return }
        backupLocked = false; backupMessage = ""
        backupBusy = true
        defer { backupBusy = false }
        do {
            try await c.clearAccount(uid)
            var st = c.backup
            CloudBackup.startNew(records: records, state: &st, uid: uid, nowMs: nowMs)
            c.backup = st
            try await push(uid)
            showToast("New backup started")
        } catch { backupFailed(error) }
    }

    /// The pass that runs as the app opens, for whatever should wait for it (Apple Health): what the account has comes
    /// in before anything is added here. Not waited for more than six seconds.
    func afterBackupPass() async {
        if !openPassBegun { beginOpenPass() }
        let until = Date().addingTimeInterval(6)
        while !openPassDone, Date() < until, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
    }
    func beginOpenPass() {
        openPassBegun = true; openPassDone = false
        Task { @MainActor in _ = await backupRun(); openPassDone = true }
    }

    /// pushDirty: what changed since the last push goes up; pushedAt moves to when it started.
    private func push(_ uid: String) async throws {
        let c = SyncClient.shared
        let start = nowMs
        var st = c.backup
        let full = st.fullPush
        let rows = st.dirtyRows(records, uid: uid, nowMs: start)
        c.backup = st
        try await c.pushRows(rows)
        var done = c.backup
        // After a password change, the old key goes once everything is up under the new one.
        if done.pushed(startMs: start, nowMs: nowMs, wasFull: full) { c.retireOldKey() }
        c.backup = done
    }

    /// The first time on this phone: links straight away unless both sides have days, then asks.
    /// true when it linked.
    private func firstLink(_ uid: String) async -> Bool {
        backupBusy = true; backupMessage = ""; backupOffline = false
        do {
            let remote = try await SyncClient.shared.fetchRemote(since: nil)
            if let ask = CloudBackup.needsAsking(remote: remote, records: records) {
                backupBusy = false
                cloudAsk = ask
                return false
            }
            backupBusy = false
            try await link(.merge, uid: uid, remote: remote)
            return true
        } catch {
            backupBusy = false
            backupFailed(error)
            return false
        }
    }

    /// Not now on the first-link question, for this account (device state).
    static let notNowKey = "pm.cloudAskNotNow"

    /// The answer to the first-link question; nil is Not now.
    func answerCloudAsk(_ mode: CloudBackup.LinkMode?) async {
        cloudAsk = nil
        let uid = SyncClient.shared.session?.user_id
        guard let mode else {
            if let uid { UserDefaults.standard.set(uid, forKey: Self.notNowKey) }
            backupMessage = "Not linked yet. Tap Back up now to choose."
            return
        }
        UserDefaults.standard.removeObject(forKey: Self.notNowKey)
        guard !CloudBackup.paused(records), let uid else { return }
        // Replace this phone: a copy of what is here first (the restore's undo copy), so it can be put back.
        if mode == .account {
            guard keepUndoCopy() else { backupMessage = "Could not keep a copy of this phone's data, so nothing was replaced"; return }
        }
        do {
            try await link(mode, uid: uid, remote: nil)
            if mode == .account {
                restoreDone(account: uid)
                showToast("This phone now has your account\u{2019}s data", undo: { [weak self] in
                    guard let self else { return }
                    self.showToast(self.undoRestore())
                }, long: true)
            }
        }
        catch { backupFailed(error) }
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
        // An account that was all sealed stays so: this phone only ever sends sealed rows.
        if mode != .device, c.fetchedAllSealed { st.sealedOnly = true }
        c.backup = st
        if !r.writes.isEmpty { write(r.writes, fromAccount: true) }
        try await push(uid)
        showToast(r.changed > 0 || mode == .account ? "Backed up and synced" : "Backed up")
    }
}
