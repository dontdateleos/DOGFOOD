import SwiftUI
import ObjectiveC

/* The clock and the battery follow the words under them: white on every colour, black on Plan's lime,
   and the theme's own on plain paper (Settings). SwiftUI
   only ties them to the whole screen's light or dark, so the window's root controller is given a
   subclass of its own class whose one change is the status bar's style. */
@MainActor enum StatusBarWords {
    private static var words = UIStatusBarStyle.default
    private static let suffix = "_StatusBarWords"

    static func show(_ style: UIStatusBarStyle) {
        words = style
        refresh()
    }

    /// Asked again when a page covers the screen: that page's own controller speaks for the clock then.
    static func refresh() {
        Task { @MainActor in
            // At launch the window comes a moment after the first view.
            for _ in 0..<20 {
                if let root = root {
                    var top: UIViewController? = root
                    while let c = top { patch(c); c.setNeedsStatusBarAppearanceUpdate(); top = c.presentedViewController }
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private static var root: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first { $0.windowLevel == .normal && $0.rootViewController != nil }?.rootViewController
    }

    private static func patch(_ c: UIViewController) {
        guard let was: AnyClass = object_getClass(c) else { return }
        let name = NSStringFromClass(was)
        if name.hasSuffix(suffix) { return }
        if let made = NSClassFromString(name + suffix) { object_setClass(c, made); return }
        guard let new = objc_allocateClassPair(was, name + suffix, 0) else { return }
        let style = #selector(getter: UIViewController.preferredStatusBarStyle)
        let child = #selector(getter: UIViewController.childForStatusBarStyle)
        guard let m = class_getInstanceMethod(UIViewController.self, style), let n = class_getInstanceMethod(UIViewController.self, child) else { return }
        let says: @convention(block) (AnyObject) -> Int = { _ in
            MainActor.assumeIsolated { words.rawValue }
        }
        let none: @convention(block) (AnyObject) -> AnyObject? = { _ in nil }
        class_addMethod(new, style, imp_implementationWithBlock(says), method_getTypeEncoding(m))
        class_addMethod(new, child, imp_implementationWithBlock(none), method_getTypeEncoding(n))
        objc_registerClassPair(new)
        object_setClass(c, new)
    }
}
