import Foundation
import ActivityKit
import AppCore
import Engine

/* THE SESSION ON THE LOCK SCREEN AND IN THE DYNAMIC ISLAND (the current app's LiveActivityPlugin
   and liveSession* in index.html). Started by the first set you tick on today's session, not by
   opening it to look; updated on every set and every rest; ended when the session is saved.
   A session left open comes down by itself: when the app opens or comes back after 90 minutes
   without a set, whatever is still up is ended. When Live Activities are switched off in
   Settings, nothing happens. The widget extension draws it (native/Widget/SessionLiveActivity).
   It also carries the set to do next and its Log button (AppCore LockState); a press comes back
   through LockSession.swift. */
@MainActor
enum LiveSession {
    /// The same UserDefaults key as the old plugin, so endStale reads across the switch.
    static let lastKey = "liveActivityLastUpdate"
    private static var title = ""
    private static var lines: LiveSessionText.Lines? = nil
    /// The set to do next, for the Log button (nil: an activity without one).
    private static var lock: LockState? = nil
    private static var on = false
    /// The last update on its way to the system: a Lock Screen press waits for it before it returns.
    static var pending: Task<Void, Never>? = nil

    /// liveSessionSet: a set was ticked.
    static func set(_ l: LiveSessionText.Lines, title t: String, lock k: LockState?, rest: RestTimer?, charge: Double?) {
        lines = l; lock = k
        if title.isEmpty { title = t.isEmpty ? "Session" : t }
        push(rest: rest, charge: charge)
    }

    /// A set taken back: the text follows, when the session is up.
    static func change(_ l: LiveSessionText.Lines, lock k: LockState?, rest: RestTimer?, charge: Double?) {
        guard lines != nil else { return }
        lines = l; lock = k
        push(rest: rest, charge: charge)
    }

    /// The sheet changed under the Lock Screen's button (a weight, a set added or deleted, a swap):
    /// the button follows, when the session is up.
    static func follow(_ k: LockState?, rest: RestTimer?, charge: Double?) {
        guard lines != nil, lock != k else { return }
        // Only the session the activity is up for: another day's sheet leaves its button alone.
        if let was = lock, let k, was.day != k.day || was.slot != k.slot { return }
        lock = k
        push(rest: rest, charge: charge)
    }

    /// liveSessionPush: the rest started, changed or stopped (nil), or a set was ticked.
    static func push(rest: RestTimer?, charge: Double?) {
        guard let l = lines, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let nowMs = Date().timeIntervalSince1970 * 1000
        let running: RestTimer? = rest.flatMap { $0.endsAtMs > nowMs ? $0 : nil }
        let ends = running.map { Date(timeIntervalSince1970: $0.endsAtMs / 1000) }
        var state = SessionActivityAttributes.ContentState(exercise: l.exercise, detail: l.detail, restEnds: ends,
                                                           charge: charge.map { Int(JS.round($0)) }, next: l.next)
        state.restStarted = running.map { Date(timeIntervalSince1970: ($0.endsAtMs - $0.totalMs) / 1000) }
        if let k = lock {
            state.day = k.day; state.slot = k.slot; state.done = k.done
            if let up = k.up {
                state.setLine = up.setLine; state.upLift = up.lift; state.upNext = up.next
                state.logTitle = up.button; state.logSpoken = up.spoken; state.logSet = up.set
            }
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastKey)
        // Stale when the rest is up, so iOS redraws it then ("Go" rather than 0:00); with no rest
        // running, stale after 90 minutes without a set (a session left open).
        let content = ActivityContent(state: state, staleDate: ends ?? Date().addingTimeInterval(90 * 60))
        on = true
        if let current = Activity<SessionActivityAttributes>.activities.first {
            // In order: an update never lands before the one sent ahead of it.
            let before = pending
            pending = Task { await before?.value; await current.update(content) }
            return
        }
        _ = try? Activity.request(attributes: SessionActivityAttributes(title: title), content: content, pushType: nil)
    }

    /// +30 s pressed on the Lock Screen when the app had been out of memory: the activity's own
    /// state, with the rest moved. (With a session in memory, `push` does it.)
    static func moveRest(_ rest: RestTimer) {
        guard lines == nil else { push(rest: rest, charge: NativeBridge.lastCharge); return }
        guard let current = Activity<SessionActivityAttributes>.activities.first else { return }
        var state = current.content.state
        let ends = Date(timeIntervalSince1970: rest.endsAtMs / 1000)
        state.restEnds = ends
        state.restStarted = Date(timeIntervalSince1970: (rest.endsAtMs - rest.totalMs) / 1000)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastKey)
        let content = ActivityContent(state: state, staleDate: ends)
        let before = pending
        pending = Task { await before?.value; await current.update(content) }
    }

    /// liveSessionEnd: the session was saved.
    static func end() {
        let was = on
        title = ""; lines = nil; lock = nil; on = false
        guard was || !Activity<SessionActivityAttributes>.activities.isEmpty else { return }
        Task { for a in Activity<SessionActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
    }

    /// endStale: no set for `minutes`, so whatever is still on the lock screen comes down.
    static func endStale(minutes: Double = 90) {
        let last = UserDefaults.standard.double(forKey: lastKey)
        let idle = last > 0 ? Date().timeIntervalSince1970 - last : .infinity
        guard idle > minutes * 60 else { return }
        // The next session starts with its own name.
        title = ""; lines = nil; lock = nil
        guard !Activity<SessionActivityAttributes>.activities.isEmpty else { return }
        on = false
        Task { for a in Activity<SessionActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
