import SwiftUI

/* Uptempo: the Swift app (docs/swift/PLAN.md). It replaces the Capacitor app under the same id,
   com.touringgroup.dogfood, and on its first launch imports that app's data from WebKit's files
   (AppModel.init). NativeBridge.swift has the phone around it: the widget, the Live Activity,
   reminders and the dogfood:// links. */
@main
struct UptempoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var app: AppModel
    init() {
        let launch = Launch.read()
        let a = AppModel(launch: launch)
        _app = State(initialValue: a)
        // Apple Health's observers from launch, not only on coming to the front, so a wake in the
        // background for new sleep is heard (HealthWriter.watchChanges).
        HealthWriter.shared.watchChanges(a)
        // The Live Activity's Log and +30 s buttons, from launch: a press can start the app in the
        // background (LockSession.swift).
        LockSession.install(a)
        // The subscription: the products, the entitlement and Transaction.updates from launch (SubStore.swift).
        SubStore.shared.start(unlocked: launch.unlocked, lockedShot: launch.lockedShot)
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
            // Not the active app: its windows are covered, so the app switcher's picture shows nothing (PrivacyCover.swift).
            PrivacyCover.phase(p, theme: app.theme)
            if p == .active {
                NativeBridge.becameActive(app)
                app.frontIfDue()
                // Coming back: the coach's plan checked again (at most once a minute).
                Task { await app.coachRun() }
                // And the subscription (a period may have ended or renewed while away).
                Task { await SubStore.shared.refresh() }
            } else if p == .background { NativeBridge.resignedActive() }
        }
    }
}
