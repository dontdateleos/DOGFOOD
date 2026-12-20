import SwiftUI

/* Pacemade: the Swift app (docs/swift/PLAN.md). It replaces the Capacitor app under the same id,
   com.touringgroup.dogfood, and on its first launch imports that app's data from WebKit's files
   (AppModel.init). NativeBridge.swift has the phone around it: the widget, the Live Activity,
   reminders and the dogfood:// links. */
@main
struct PacemadeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var app: AppModel
    init() {
        let a = AppModel(launch: Launch.read())
        _app = State(initialValue: a)
        // Apple Health's observers from launch, not only on coming to the front, so a wake in the
        // background for new sleep is heard (HealthWriter.watchChanges).
        HealthWriter.shared.watchChanges(a)
        // Uptempo Plus: the products, the entitlement and Transaction.updates from launch (PlusStore.swift).
        PlusStore.shared.start()
    }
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
        .onChange(of: phase) { _, p in
            if p == .active {
                NativeBridge.becameActive(app)
                // Coming back: the coach's plan checked again (at most once a minute).
                Task { await app.coachRun() }
            } else if p == .background { NativeBridge.resignedActive() }
        }
    }
}
