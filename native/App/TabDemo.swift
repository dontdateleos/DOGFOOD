import SwiftUI
import QuartzCore
import AppCore

/* TAB SWITCH CHECK (debug builds; launch argument -PMTabDemo YES, with -PMSample YES).
   Once the launch curtain has gone, the app switches tabs by itself, by tap and by swipe, through
   the same code the tab bar and the swipe use, while CI records the simulator
   (.github/workflows/native.yml, job tabs). Before each input a 44 pt square in the top left
   corner turns from green to magenta or back, and the input follows exactly `lead` later, so the
   recording shows when it happened (tools/tab-switch-frames.py measures from there). A display
   link notes every frame, and each step's longest frame and late frames go to
   Documents/tabdemo.txt. */
#if DEBUG
enum TabDemo {
    static let on = UserDefaults.standard.bool(forKey: "PMTabDemo")
    /// From the corner square's change to the input.
    static let lead = 0.12

    enum Step {
        case tap(Tab)
        /// A sideways drag: dx < 0 goes to the next tab, released at `velocity` pt per ms.
        case swipe(dx: Double, velocity: Double)
        /// A short slow drag that goes back to its place.
        case nudge(dx: Double)
        var name: String {
            switch self {
            case .tap(let t): "tap \(t.rawValue)"
            case .swipe(let dx, _): dx < 0 ? "swipe next" : "swipe back"
            case .nudge: "nudge"
            }
        }
    }
    /// Train, then by tap to Recover and Build, swipes both ways, and back by tap.
    static let steps: [Step] = [
        .tap(.fuel), .tap(.recover), .tap(.build),
        .swipe(dx: -150, velocity: -0.9), .swipe(dx: 150, velocity: 0.9), .swipe(dx: 150, velocity: 0.9),
        .swipe(dx: -230, velocity: -0.2), .nudge(dx: -80), .tap(.track), .tap(.build), .tap(.recover),
    ]

    struct Driver {
        let tap: (Tab) -> Void
        let drag: (Double) -> Void
        let release: (Double, Double) -> Void
        let mark: () -> Void
    }

    @MainActor static func run(_ d: Driver) async {
        try? await Task.sleep(for: .seconds(6))
        let meter = FrameMeter(); meter.start()
        var out = ["# tab switch check: step, input at (s, display link clock), longest frame (ms), frames over 25 ms in the next second"]
        for s in steps {
            // A drag first (a finger moving 16 ms apart, ten moves), then the mark, then the release or tap.
            switch s {
            case .swipe(let dx, _), .nudge(let dx):
                for i in 1...10 { d.drag(dx * Double(i) / 10); try? await Task.sleep(for: .milliseconds(16)) }
            case .tap: break
            }
            d.mark()
            try? await Task.sleep(for: .milliseconds(Int(lead * 1000)))
            let t0 = CACurrentMediaTime()
            switch s {
            case .tap(let t): d.tap(t)
            case .swipe(let dx, let v): d.release(dx, v)
            case .nudge(let dx): d.release(dx, 0)
            }
            try? await Task.sleep(for: .milliseconds(1800))
            let r = meter.report(from: t0, seconds: 1)
            out.append("\(s.name)\t\(String(format: "%.3f", t0))\t\(String(format: "%.1f", r.longest))\t\(r.late)")
        }
        meter.stop()
        out.append("# done")
        let text = out.joined(separator: "\n") + "\n"
        print(text)
        if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? text.write(to: dir.appendingPathComponent("tabdemo.txt"), atomically: true, encoding: .utf8)
        }
    }
}

/// Every frame's time, from a display link.
@MainActor final class FrameMeter: NSObject {
    private var link: CADisplayLink?
    private var times: [CFTimeInterval] = []
    func start() {
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }
    func stop() { link?.invalidate(); link = nil }
    @objc private func tick(_ l: CADisplayLink) { times.append(l.timestamp) }
    /// The longest gap between frames and the gaps over 25 ms, from `t0` for `seconds`.
    func report(from t0: CFTimeInterval, seconds: Double) -> (longest: Double, late: Int) {
        let w = times.filter { $0 >= t0 - 0.05 && $0 <= t0 + seconds }
        var longest = 0.0, late = 0
        for i in w.indices.dropFirst() {
            let g = (w[i] - w[i - 1]) * 1000
            longest = max(longest, g); if g > 25 { late += 1 }
        }
        return (longest, late)
    }
}

/// The corner square the recording is measured from.
struct TabDemoMark: View {
    let on: Bool
    var body: some View {
        Rectangle().fill(on ? Color(red: 1, green: 0, blue: 1) : Color(red: 0, green: 1, blue: 0)).frame(width: 44, height: 44)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}
#endif
