import Foundation
import ActivityKit
import AppCore
import Engine

/* THE SESSION ON THE LOCK SCREEN AND IN THE DYNAMIC ISLAND (the current app's LiveActivityPlugin
   and liveSession* in index.html). Started by the first set you tick on today's session, not by
   opening it to look; updated on every set and every rest; ended when the session is saved.
   A session left open comes down by itself: when the app opens or comes back after 90 minutes
   without a set, whatever is still up is ended. When Live Activities are switched off in
   Settings, nothing happens. The widget extension draws it (native/Widget/SessionLiveActivity). */
@MainActor
enum LiveSession {
    /// The same UserDefaults key as the old plugin, so endStale reads across the switch.
    static let lastKey = "liveActivityLastUpdate"
    private static var title = ""
    private static var lines: LiveSessionText.Lines? = nil
    private static var on = false

    /// liveSessionSet: a set was ticked.
    static func set(_ l: LiveSessionText.Lines, title t: String, restEndsMs: Double?, charge: Double?) {
        lines = l
        if title.isEmpty { title = t.isEmpty ? "Session" : t }
        push(restEndsMs: restEndsMs, charge: charge)
    }

    /// A set taken back: the text follows, when the session is up.
    static func change(_ l: LiveSessionText.Lines, restEndsMs: Double?, charge: Double?) {
        guard lines != nil else { return }
        lines = l
        push(restEndsMs: restEndsMs, charge: charge)
    }

    /// liveSessionPush: the rest started, changed or stopped (nil), or a set was ticked.
    static func push(restEndsMs: Double?, charge: Double?) {
        guard let l = lines, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let ends = restEndsMs.flatMap { $0 > Date().timeIntervalSince1970 * 1000 ? Date(timeIntervalSince1970: $0 / 1000) : nil }
        let state = SessionActivityAttributes.ContentState(exercise: l.exercise, detail: l.detail, restEnds: ends,
                                                           charge: charge.map { Int(JS.round($0)) }, next: l.next)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastKey)
        // Stale when the rest is up, so iOS redraws it then ("Go" rather than 0:00); with no rest
        // running, stale after 90 minutes without a set (a session left open).
        let content = ActivityContent(state: state, staleDate: ends ?? Date().addingTimeInterval(90 * 60))
        on = true
        if let current = Activity<SessionActivityAttributes>.activities.first {
            Task { await current.update(content) }
            return
        }
        _ = try? Activity.request(attributes: SessionActivityAttributes(title: title), content: content, pushType: nil)
    }

    /// liveSessionEnd: the session was saved.
    static func end() {
        let was = on
        title = ""; lines = nil; on = false
        guard was || !Activity<SessionActivityAttributes>.activities.isEmpty else { return }
        Task { for a in Activity<SessionActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
    }

    /// endStale: no set for `minutes`, so whatever is still on the lock screen comes down.
    static func endStale(minutes: Double = 90) {
        let last = UserDefaults.standard.double(forKey: lastKey)
        let idle = last > 0 ? Date().timeIntervalSince1970 - last : .infinity
        guard idle > minutes * 60 else { return }
        // The next session starts with its own name.
        title = ""; lines = nil
        guard !Activity<SessionActivityAttributes>.activities.isEmpty else { return }
        on = false
        Task { for a in Activity<SessionActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
