import UIKit

/* uiLastPointerY: where the last touch came down, in window points, for the toast to come from that
   side (Motion.toastOffset). A recogniser on the window that only watches: it never claims a
   touch, so every button and scroll works as before. */
@MainActor
enum TapTracker {
    static var lastY: Double? = nil
    private static var installed = false

    static let screenHeight: Double = {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return Double(scene?.screen.bounds.height ?? 844)
    }()

    static func install() {
        guard !installed else { return }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let w = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let r = TouchWatcher()
        r.cancelsTouchesInView = false
        r.delaysTouchesBegan = false
        r.delaysTouchesEnded = false
        r.delegate = TouchWatcher.both
        w.addGestureRecognizer(r)
        installed = true
    }
}

private final class TouchWatcher: UIGestureRecognizer {
    static let both = Both()
    final class Both: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = touches.first { TapTracker.lastY = Double(t.location(in: view).y) }
        state = .failed
    }
}
