import Foundation
import ActivityKit
import AppIntents

/*
 THE TWO BUTTONS ON THE SESSION'S LIVE ACTIVITY: Log the next set, and +30 s on the rest.

 Compiled into both the app and the widget extension, like SessionActivityAttributes: the widget
 draws the buttons with these intents (Button(intent:)), and because they are LiveActivityIntents
 the system runs perform() in the app's process, starting the app in the background if it is not
 in memory. What a press does is the app's (App/LockSession.swift), reached through
 SessionIntentHooks, which the app fills in as it starts. The extension never fills them in and
 never runs perform().

 A press names its set (day, slot, lift, set), so the app logs that set and no other.
*/
@MainActor
enum SessionIntentHooks {
    static var log: ((_ day: String, _ slot: String, _ lift: String, _ set: Int) async -> Void)?
    static var addThirty: (() async -> Void)?

    /// The app fills these in at launch; a press that arrives first waits a moment for it.
    static func ready() async {
        var tries = 0
        while log == nil && tries < 30 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            tries += 1
        }
    }
}

struct LogSetIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Log set"
    static var description: IntentDescription? = IntentDescription("Logs the next planned set of the session under way.")
    /// Only the Live Activity's button runs it: it means nothing without a session.
    static var isDiscoverable: Bool = false

    @Parameter(title: "Day") var day: String
    @Parameter(title: "Slot") var slot: String
    @Parameter(title: "Lift") var lift: String
    @Parameter(title: "Set") var index: Int

    init() {}
    init(day: String, slot: String, lift: String, index: Int) {
        self.day = day
        self.slot = slot
        self.lift = lift
        self.index = index
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await SessionIntentHooks.ready()
        await SessionIntentHooks.log?(day, slot, lift, index)
        return .result()
    }
}

struct AddRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Add 30 seconds"
    static var description: IntentDescription? = IntentDescription("Adds 30 seconds to the rest that is running.")
    static var isDiscoverable: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await SessionIntentHooks.ready()
        await SessionIntentHooks.addThirty?()
        return .result()
    }
}
