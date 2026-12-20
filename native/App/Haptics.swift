import UIKit
import AudioToolbox
import AppCore

/* HAPTICS: the current app's five feels on the Taptic Engine, as its Capacitor plugin
   (ios/App/App/HapticsPlugin.swift) plays them: tap is a light impact, tick the selection
   detent, thud a medium impact, success / warning / error the notification feedback. AppCore's
   HapticGate keeps the web's "one press, one buzz" rule. Settings › Haptics (settings:haptics)
   turns it all off; iOS's own System Haptics switch silences it too. Which moments get which
   feel: docs/swift/MOTION.md. */
@MainActor
enum Haptics {
    /// settings:haptics is not "off" (AppModel keeps this in step with the records).
    static var enabled = true
    private static var gate = HapticGate()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    static func play(_ kind: Haptic) {
        guard enabled, gate.allow(kind, nowMs: CACurrentMediaTime() * 1000) else { return }
        switch kind {
        case .tap: light.impactOccurred()
        case .thud: medium.impactOccurred()
        case .tick: selection.selectionChanged()
        case .success: notice.notificationOccurred(.success)
        case .warning: notice.notificationOccurred(.warning)
        case .error: notice.notificationOccurred(.error)
        }
    }
}

/// The end of a rest, in the app: the success feel (when haptics are on) and a short chime (the
/// ring/silent switch silences it).
@MainActor
enum RestAlert {
    static func play() {
        Haptics.play(.success)
        AudioServicesPlaySystemSound(1007)
    }
}
