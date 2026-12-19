import SwiftUI
import AppCore

/* THE LINES FOLLOW THE SCROLL (the old app's scroll handler on #stContours svg): at half the speed
   of the page, so the landscape slides by under the words; a flick pushes them up to 60 pt further
   (six times the speed in pt per ms), and that extra settles back by a tenth a frame. Reduce Motion
   and the "subtle" lines keep the plain half-speed follow. A tab's ScrollView reports its offset
   with .contourScroll(); RootView draws the root layer shifted by `y`. */
@MainActor @Observable
final class ContourScroll {
    static let shared = ContourScroll()
    /// The landscape's offset: -(scroll x 0.5 + extra).
    private(set) var y: CGFloat = 0
    @ObservationIgnored private var offset: CGFloat = 0
    @ObservationIgnored private var extra: CGFloat = 0
    @ObservationIgnored private var lastY: CGFloat = 0
    @ObservationIgnored private var lastT = Date.distantPast
    @ObservationIgnored private var relaxing = false

    func update(_ off: CGFloat, flick: Bool) {
        let now = Date(), dt = max(8, now.timeIntervalSince(lastT) * 1000)
        let v = (off - lastY) / dt
        lastY = off; lastT = now; offset = off
        if flick {
            extra = max(-60, min(60, extra + v * 6))
            if !relaxing { relaxing = true; relax() }
        }
        paint()
    }

    func reset() { offset = 0; lastY = 0; extra = 0; paint() }
    /// Straight to a page's offset, no flick (a kept tab page opened again).
    func jump(_ off: CGFloat) { offset = off; lastY = off; extra = 0; paint() }

    private func paint() { y = -(offset * 0.5 + extra).rounded() }

    private func relax() {
        Task { @MainActor in
            while extra != 0 {
                try? await Task.sleep(for: .milliseconds(16))
                extra *= 0.9
                if abs(extra) < 0.3 { extra = 0 }
                paint()
            }
            relaxing = false
        }
    }
}

private struct ContourScrollReader: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(AppModel.self) private var app
    /// Only the open tab's page moves the lines; a page kept hidden or beside it in a swipe keeps
    /// its own offset and puts the lines there when it opens again (RootView keeps pages built).
    @Environment(\.tabOpen) private var open
    @State private var last: CGFloat = 0
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                    last = y
                    guard open else { return }
                    ContourScroll.shared.update(y, flick: !reduce && ContourRules.mode(app.records.string("studio:contours")) != "subtle")
                }
                .onAppear { if open { ContourScroll.shared.jump(last) } }
                .onChange(of: open) { if open { ContourScroll.shared.jump(last) } }
        } else {
            content
                .onAppear { if open { ContourScroll.shared.reset() } }
                .onChange(of: open) { if open { ContourScroll.shared.reset() } }
        }
    }
}

extension View {
    /// This ScrollView moves the contour lines (at half its speed).
    func contourScroll() -> some View { modifier(ContourScrollReader()) }
}
