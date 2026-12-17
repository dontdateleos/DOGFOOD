import SwiftUI

/* Pacemade β: the Swift app, built beside the current one (docs/swift/PLAN.md). */
@main
struct PacemadeApp: App {
    @State private var app = AppModel(launch: Launch.read())
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // -PMScreen figures: the figure contact sheets (FigureSheet.swift).
            if FigureSheet.requested { FigureSheetScreen() } else {
                RootView().environment(app)
                    .onAppear { if FigureSheet.heroShot { app.logStage = .lifts; app.logOpen = true } }
            }
            #else
            RootView().environment(app)
            #endif
        }
    }
}
