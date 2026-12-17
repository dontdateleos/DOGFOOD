import SwiftUI

/* Pacemade β: the Swift app, built beside the current one (docs/swift/PLAN.md). */
@main
struct PacemadeApp: App {
    @State private var app = AppModel(launch: Launch.read())
    var body: some Scene {
        WindowGroup {
            RootView().environment(app)
        }
    }
}
