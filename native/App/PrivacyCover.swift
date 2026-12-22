import SwiftUI
import UIKit

/* THE APP SWITCHER'S PICTURE. While the app is not the active one (the app switcher, Control Centre,
   a system sheet over it) its windows are covered with the theme's paper and the mark, so the picture
   iOS keeps of the app shows no Charge, weight or note. It lies over everything in the window, pages
   and sheets alike, and goes with a quick fade the moment the app is active again. Never before the
   app has been active once (the launch curtain is left alone), and never in CI's screenshots. */
@MainActor
enum PrivacyCover {
    private static var covers: [UIView] = []
    private static var beenActive = false

    static func phase(_ p: ScenePhase, theme: Theme) {
        if p == .active { beenActive = true; hide(); return }
        guard beenActive, !MotionShots.still else { return }
        if covers.isEmpty { show(paper: UIColor(theme.paper), ink: UIColor(theme.ink)) }
        // In the background the picture is taken: whole by then, not part way through its fade.
        if p == .background { for v in covers { v.layer.removeAllAnimations(); v.alpha = 1 } }
    }

    private static func show(paper: UIColor, ink: UIColor) {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows {
                let v = UIView(frame: w.bounds)
                v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                v.backgroundColor = paper
                v.isUserInteractionEnabled = false
                let mark = CAShapeLayer()
                mark.path = LogoMark().path(in: CGRect(x: w.bounds.midX - 32, y: w.bounds.midY - 27, width: 64, height: 54)).cgPath
                mark.fillColor = ink.cgColor
                v.layer.addSublayer(mark)
                v.alpha = 0
                w.addSubview(v)
                covers.append(v)
            }
        }
        let shown = covers
        UIView.animate(withDuration: 0.12) { for v in shown { v.alpha = 1 } }
    }

    private static func hide() {
        let old = covers
        guard !old.isEmpty else { return }
        covers = []
        UIView.animate(withDuration: 0.12, animations: { for v in old { v.alpha = 0 } },
                       completion: { _ in for v in old { v.removeFromSuperview() } })
    }
}
