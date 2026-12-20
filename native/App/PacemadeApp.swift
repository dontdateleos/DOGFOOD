import SwiftUI

/* Pacemade: the Swift app (docs/swift/PLAN.md). It replaces the Capacitor app under the same id,
   com.touringgroup.dogfood, and on its first launch imports that app's data from WebKit's files
   (AppModel.init). NativeBridge.swift has the phone around it: the widget, the Live Activity,
   reminders and the dogfood:// links. */
@main
struct PacemadeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var app = AppModel(launch: Launch.read())
    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                // -PMScreen figures: the figure contact sheets (FigureSheet.swift).
                if FigureSheet.requested { FigureSheetScreen() } else if app.storeError != nil { StoreErrorView().environment(app) } else {
                    RootView().environment(app)
                        .onAppear { if FigureSheet.heroShot { app.logStage = .lifts; app.logOpen = true } }
                }
                #else
                if app.storeError != nil { StoreErrorView().environment(app) } else { RootView().environment(app) }
                #endif
            }
            // The phone's text size, capped where layouts still hold (Theme.swift, RootType).
            .modifier(RootType(forced: app.largeTextDemo))
            .onAppear { Reminders.shared.app = app }
            // dogfood://today, session, review, recover (the widget and the Live Activity).
            .onOpenURL { NativeBridge.open($0, app: app) }
        }
        .onChange(of: phase) { _, p in if p == .active { NativeBridge.becameActive(app) } else if p == .background { NativeBridge.resignedActive() } }
    }
}
