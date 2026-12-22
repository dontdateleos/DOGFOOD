import Foundation
import ActivityKit

/*
 WHAT THE LIVE ACTIVITY CARRIES. Compiled into both the app (LiveSession.swift starts and
 updates it) and the widget extension (SessionLiveActivity draws it), so the two agree on the
 shape by construction. The same shape as the current app's, field for field.

 The rest countdown is an end time, not a number of seconds: the lock screen counts it down
 itself (Text(timerInterval:)), so it keeps time while the app is closed and nothing has to
 send an update every second.
*/
struct SessionActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var exercise: String      // the lift in hand
        var detail: String        // "Set 3 of 5 · 8 × 60 kg"
        var restEnds: Date?       // when the rest is up, if one is running
        var charge: Int?          // Charge when the set was logged
        var next: String?         // the next set as planned, "Next · 8 × 62.5 kg"

        // The set to do next and its Log button (AppCore LockState). All nil in a state made by an
        // older build, which draws as it always did.
        var restStarted: Date? = nil   // when the rest began, for the line that runs down with it
        var setLine: String? = nil     // "Set 3 of 4"
        var upLift: String? = nil      // the lift the next set belongs to
        var upNext: String? = nil      // "Next: 85 kg × 5"
        var logTitle: String? = nil    // "Log 85 × 5"
        var logSpoken: String? = nil   // what VoiceOver says for the button
        var logSet: Int? = nil         // the set's place in its lift, which the button sends back
        var day: String? = nil         // the session's day and slot, sent back with it
        var slot: String? = nil
        var done: String? = nil        // "Last set done. Open to finish."
    }
    var title: String             // the session, "Full body A"
}
