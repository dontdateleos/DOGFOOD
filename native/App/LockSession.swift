import Foundation
import ActivityKit
import AppCore
import Engine
import StoreCore

/* THE LIVE ACTIVITY'S TWO BUTTONS, in the app (Shared/SessionIntents.swift has the intents; the
   system runs them here, starting the app in the background when it is not in memory).

   Log: the set the button named is ticked through the same code as the log sheet's tick
   (AppCore LockLog.log, which is LogSheet.tick), the draft is written exactly as the sheet writes
   it (logdraft:<date>:<slot>, and logging:<date> with the first set), the rest the set calls for
   starts, and the Lock Screen is drawn again from what the store now holds. Nothing is kept only in
   memory: the session is read from the records each time, so a press works after the app was
   closed, and the log sheet opened later shows every set logged from the Lock Screen.

   +30 s: the running rest ends 30 seconds later, as the log bar's own +30 s. */
@MainActor
enum LockSession {
    /// Called once as the app starts.
    static func install(_ app: AppModel) {
        SessionIntentHooks.log = { [weak app] day, slot, lift, set in
            guard let app else { return }
            await log(app, day: day, slot: slot, lift: lift, set: set)
        }
        SessionIntentHooks.addThirty = { [weak app] in
            guard let app else { return }
            await addThirty(app)
        }
    }

    /// The session the press belongs to, as the log sheet builds it for that day and slot.
    private static func session(_ app: AppModel, day: String, slot: String) -> Today? {
        let d: AppDay = day == app.day.today ? app.day : AppDay(today: day, nowMs: app.day.nowMs, timeZone: app.day.timeZone)
        guard var t = LockLog.today(day: d, records: app.records, content: app.content, slot: slot) else { return nil }
        t.learned = app.learned
        if day == app.day.today { t.charge = app.chargeNow; t.readiness = app.srNow }
        return t
    }

    static func log(_ app: AppModel, day: String, slot: String, lift: String, set: Int) async {
        guard app.storeError == nil else { return }
        let pressed = Date()
        // A second press within half a second is the same press, whichever button it came from.
        guard !LockLog.isRepeat(nowMs: pressed.timeIntervalSince1970 * 1000, lastMs: app.setLoggedAt.timeIntervalSince1970 * 1000) else { return }
        guard let t = session(app, day: day, slot: slot) else { return }
        let nowMs: Double = app.clock.now.timeIntervalSince1970 * 1000
        let done = LockLog.log(t, lift: lift, set: set, nowMs: nowMs.rounded(), picked: app.logRestPicked)
        if let done {
            app.setLoggedAt = pressed
            app.write(done.writes)
        }
        // What the store now holds: the Lock Screen never says more than was kept.
        guard let after = session(app, day: day, slot: slot) else { return }
        let shown = LockLog.shown(after, lift: lift, set: set)
        if let done, shown.isIn {
            // The rest the set calls for, as the sheet's tick starts it (nil stops an older one).
            app.logRest = done.restSeconds.map { RestTimer(seconds: $0, nowMs: nowMs) }
            if app.logRest != nil { app.logRestClosed = true }
            // An open log sheet reads its draft again, and its log bar goes to the same next set.
            app.lockUp = (day: day, slot: slot, lift: shown.nextLift, set: shown.nextSet)
            app.lockLogged += 1
        }
        if let lines = shown.lines {
            LiveSession.set(lines, title: shown.title, lock: shown.lock, rest: app.logRest, charge: NativeBridge.lastCharge)
        } else {
            LiveSession.follow(shown.lock, rest: app.logRest, charge: NativeBridge.lastCharge)
        }
        await LiveSession.pending?.value
    }

    static func addThirty(_ app: AppModel) async {
        let nowMs: Double = app.clock.now.timeIntervalSince1970 * 1000
        if var r = app.logRest {
            guard LockLog.addThirty(endsMs: r.endsAtMs, nowMs: nowMs) != nil else { return }
            r.addThirty()
            app.logRest = r
            LiveSession.push(rest: r, charge: NativeBridge.lastCharge)
        } else if let current = Activity<SessionActivityAttributes>.activities.first {
            // The app was not in memory: the rest is the one the Lock Screen is counting down.
            let state = current.content.state
            guard let ends = state.restEnds, let to = LockLog.addThirty(endsMs: ends.timeIntervalSince1970 * 1000, nowMs: Date().timeIntervalSince1970 * 1000) else { return }
            let startMs: Double = (state.restStarted ?? Date()).timeIntervalSince1970 * 1000
            let r = RestTimer(seconds: (to - startMs) / 1000, nowMs: startMs)
            // Setting it moves the rest-end alert too (AppModel.restChanged).
            app.logRest = r
            app.logRestClosed = true
            LiveSession.moveRest(r)
        }
        await LiveSession.pending?.value
    }
}
