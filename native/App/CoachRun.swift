import Foundation
import AppCore
import Engine
import StoreCore

/* Personal sync with an outside coach (Settings › Phone and watch › Coach), as the old app's DOGFOOD SYNC ran it,
   through the account (SyncClient). AppCore's PersonalSync checks plans and makes the summary;
   Coach.swift has the keys, the change proposals and when the summary goes.

   - A check (app open, coming back to the app at most once a minute, the Coach page): the keys,
     the coach's newest plan (kept as a proposal if it is new), its change proposals, then the
     summary.
   - The summary goes ten seconds after the last change it shows, and on a check, only while a
     key that can read it exists, never in the sample demo or CI's runs, and not again when it
     says the same thing. It is not encrypted: the coach has to read it.
   - Only Accept writes: the week for a plan, the record for a change; each with Undo. */
extension AppModel {
    var coachSignedIn: Bool { SyncClient.shared.session?.user_id != nil }

    func saveCoach(_ st: PersonalSync.State) {
        coach = st
        SyncClient.shared.coachState = st
    }

    private var nowMs: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

    private func say(_ error: Error) -> String { (error as? SyncError)?.text ?? error.localizedDescription }

    /// A check: keys, plan, changes, then the summary. `force`: from the Coach page or the launch.
    func coachRun(force: Bool = false) async {
        guard !coachOff, coachSignedIn, !coachBusy else { return }
        if !force && nowMs - coachLastCheck < CoachSync.checkGapMs { return }
        coachLastCheck = nowMs
        coachBusy = true
        let c = SyncClient.shared
        do {
            let keys = try await c.coachKeys()
            coachKeys = keys
            var st = coach
            st.readKey = CoachKey.hasRead(keys)
            saveCoach(st)
            var why: String? = nil
            if let text = try await c.readPlan() {
                var s2 = coach
                why = PersonalSync.check(text, state: &s2, known: records.object(PersonalSync.acceptedKey)?.string("print"))
                saveCoach(s2)
            }
            let rows = try await c.pendingChanges()
            var s3 = coach
            s3.changes = CoachChange.keep(rows, answered: Set(answeredChanges))
            saveCoach(s3)
            coachMessage = why ?? ""
        } catch {
            coachMessage = say(error)
            coachBusy = false
            return
        }
        coachBusy = false
        await coachSend()
    }

    /// A write the summary shows: it goes ten seconds after the last such write.
    func noteCoach(_ keys: [String]) {
        guard !coachOff, coach.readKey == true, CoachSync.touchesExport(keys), coachSignedIn else { return }
        coachDebounce.note(nowMs: nowMs)
        coachTask?.cancel()
        coachTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(CoachSync.exportDelay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            if self.coachDebounce.due(nowMs: self.nowMs) { await self.coachSend() }
        }
    }

    /// Sends the summary if one may go and it says something new (`force`: Send now). true when
    /// it is on the account.
    @discardableResult
    func coachSend(force: Bool = false) async -> Bool {
        guard !coachOff, coachSignedIn, coach.readKey == true, !coachSending else { return false }
        coachSending = true
        defer { coachSending = false }
        let job = CoachExportJob(state: coach, day: day, records: records, content: content,
                                 nowISO: ISO8601DateFormatter().string(from: Date()))
        let v0: JSONValue? = await Task.detached(priority: .utility, operation: { job.run() }).value
        guard let v = v0 else { return false }
        guard CoachSync.needsSend(v, state: coach, force: force) else { coachDebounce.sent(); return true }
        do {
            try await SyncClient.shared.writeExport(v)
            var st = coach
            st.lastExportAt = nowMs
            st.lastExportPrint = CoachSync.fingerprint(v)
            saveCoach(st)
            coachDebounce.sent()
            if coachMessage.hasPrefix("Could not send") { coachMessage = "" }
            return true
        } catch {
            coachMessage = "Could not send the summary: " + say(error)
            return false
        }
    }

    // MARK: keys

    /// Make a key: the raw key (shown once), or nil with coachMessage set.
    func coachMakeKey(_ scope: CoachKey.Scope) async -> String? {
        guard coachSignedIn else { coachMessage = CoachKey.signedOut; return nil }
        do {
            let raw = try await SyncClient.shared.makeKey(scope)
            coachMessage = ""
            await coachRefreshKeys()
            if scope == .read { await coachSend(force: true) }
            return raw
        } catch {
            coachMessage = "Could not make a key: " + say(error)
            return nil
        }
    }

    func coachRevoke(_ id: String) async {
        do {
            try await SyncClient.shared.revokeKey(id)
            await coachRefreshKeys()
            // No key can read any more: the summary leaves the server too.
            if coach.readKey != true {
                do {
                    try await SyncClient.shared.deleteExport()
                    var st = coach
                    st.lastExportPrint = nil
                    saveCoach(st)
                } catch {
                    coachMessage = "Key revoked, but the summary is still on the server: " + say(error)
                    return
                }
            }
            showToast("Key revoked")
        } catch { coachMessage = "Could not revoke: " + say(error) }
    }

    private func coachRefreshKeys() async {
        guard let keys = try? await SyncClient.shared.coachKeys() else { return }
        coachKeys = keys
        var st = coach
        st.readKey = CoachKey.hasRead(keys)
        saveCoach(st)
    }

    // MARK: answers

    /// The changes already answered on this phone.
    var answeredChanges: [String] {
        get { UserDefaults.standard.stringArray(forKey: "pm.coachAnswered") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "pm.coachAnswered") }
    }

    /// Accept the coach's plan: its sessions from today on (today's finished one kept), with Undo.
    func coachAcceptPlan() {
        guard let plan = coach.pendingPlan else { return }
        let a = PersonalSync.accept(plan, previous: coach.acceptedPlan, day: day, records: records, content: content)
        let all = a.writes + [PersonalSync.acceptedWrite(plan)]
        let undo: [RecordWrite] = all.map { (key: $0.key, value: records[$0.key]) }
        let before = coach
        write(all)
        var st = coach
        st.markAccepted(plan)
        saveCoach(st)
        let n = a.applied
        showToast("Plan accepted \u{00B7} \(n) session\(n == 1 ? "" : "s") set" + (a.kept > 0 ? ", \(a.kept) kept" : ""), undo: { [weak self] in
            self?.write(undo)
            self?.saveCoach(before)
        })
        Task { await coachSend() }
    }

    /// Turn it down: this plan isn't offered again (a newer one from the coach is).
    func coachRejectPlan() {
        guard let plan = coach.pendingPlan else { return }
        let before = coach
        var st = coach
        st.markRejected(plan)
        saveCoach(st)
        showToast("Plan turned down \u{00B7} your week is unchanged", undo: { [weak self] in self?.saveCoach(before) })
        Task { await coachSend() }
    }

    /// Not now on Train's card: it goes until something new comes; the Coach page keeps it.
    func coachSnooze() {
        if coach.planCardShown {
            var st = coach
            st.snooze()
            saveCoach(st)
        } else {
            coachCardHidden = true
        }
    }

    /// A change proposal: Accept writes it (with Undo), either way the coach is told.
    func coachAnswer(_ c: CoachChange.Change, accept: Bool) async {
        let before = coach
        guard before.pendingChanges.contains(where: { $0.string("id") == c.id }) else { return }
        if accept {
            guard c.bad == nil else { return }
            if let goals = c.goals {
                // Goals are saved as the Goals page saves them: first targets, timelines, and the
                // days ahead planned again, which is read first before it is taken.
                let r = GoalSave.save(goals, day: day, records: records, content: content)
                if r.refused { Haptics.play(.error); showToast(r.toasts.first ?? "Those goals could not be saved"); return }
                _ = saveGoals(r)
            } else if let g = c.generate {
                // The app's own Generate, run now with the goals and setup it has now.
                let r = CoachChange.run(g, day: day, records: records, content: content)
                if r.failed { Haptics.play(.error); showToast(r.message); return }
                let undo: [RecordWrite] = r.writes.map { (key: $0.key, value: records[$0.key]) }
                write(r.writes)
                showToast(r.message, undo: { [weak self] in self?.write(undo); self?.answeredChanges.removeAll { $0 == c.id }; self?.saveCoach(before) })
            } else {
                let undo: [RecordWrite] = c.writes.map { (key: $0.key, value: records[$0.key]) }
                write(c.writes)
                // One workout changed: the plan you are on has it too, so the coach's next one is read against that.
                if c.type == "workout", let pl = before.pendingChanges.first(where: { $0.string("id") == c.id })?.object("payload"),
                   let p = PersonalSync.patched(before.acceptedPlan, with: pl) {
                    var s = coach
                    s.acceptedPrint = s.acceptedPrint ?? before.acceptedPlan.map(PersonalSync.mark)
                    s.accepted = JSONWriter.compact(.object(p))
                    saveCoach(s)
                }
                showToast(c.title + " applied", undo: { [weak self] in self?.write(undo); self?.answeredChanges.removeAll { $0 == c.id }; self?.saveCoach(before) })
            }
        }
        // Kept, so one the coach could not be told about is not offered a second time.
        answeredChanges = Array((answeredChanges + [c.id]).suffix(50))
        var st = coach
        st.dropChange(c.id)
        saveCoach(st)
        do { try await SyncClient.shared.decideChange(c.id, accepted: accept) }
        catch { coachMessage = "Could not tell your coach: " + say(error) }
        if !accept { showToast("Turned down") }
    }
}
