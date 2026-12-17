import Foundation

/* HAPTICS: which feel each moment gets, and the web's "one press, one buzz" rule, so the SwiftUI
   app (native/App/Haptics.swift) buzzes exactly when the current app does.

   The current app's five feels (haptic() in index.html) and what the Capacitor plugin
   (ios/App/App/HapticsPlugin.swift) plays for each:
     tap      a light press: buttons, cards, anything you can click      UIImpactFeedbackGenerator .light
     tick     the picker detent: tabs, toggles, segments, a drag target  UISelectionFeedbackGenerator
     thud     a medium knock: a hold landing, a pull or swipe committing UIImpactFeedbackGenerator .medium
     success  a save, as the toast says it saved; a celebration         UINotificationFeedbackGenerator .success
     error    a failure, as the toast says it failed                    UINotificationFeedbackGenerator .error
   Settings › Haptics off (settings:haptics = "off") silences all of it; so does iOS's own switch. */
public enum Haptic: String, Sendable, CaseIterable {
    case tap, tick, thud, success, warning, error
    /// success, warning and error are notices: they have their own, longer, gate.
    public var isNotice: Bool { self == .success || self == .warning || self == .error }
}

/// "Two presses within a moment are one": a press that sets off a second in code (Log set ticks
/// the row, the row starts the rest) buzzes once, and a save toast straight after a celebration
/// does not buzz twice. Presses: 120 ms after any buzz. Notices: 400 ms after the same notice.
public struct HapticGate: Sendable {
    public static let pressGapMs: Double = 120
    public static let noticeGapMs: Double = 400
    private var lastMs: Double = -1e12
    private var lastKind: Haptic? = nil
    public init() {}
    /// Whether `kind` at `nowMs` should play; if so it is remembered as the last buzz.
    public mutating func allow(_ kind: Haptic, nowMs: Double) -> Bool {
        if !kind.isNotice && nowMs - lastMs < Self.pressGapMs { return false }
        if kind.isNotice && kind == lastKind && nowMs - lastMs < Self.noticeGapMs { return false }
        lastMs = nowMs; lastKind = kind
        return true
    }
}
