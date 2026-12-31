import SwiftUI
import AppCore

/* Week in review on its own, once a week (the old app's __weeklyReview.tick): nine seconds after
   the app opens and every twenty after that, and soon after it comes back to the front. AppCore's
   WeekReviewAuto says whether a week is due; it opens only when the screen is free (no sheet,
   page, log, finished session, Settings or rain) and, on a set-up morning not yet checked in, not
   in the first minute, which is the check-in's turn. */
extension AppModel {
    static let openedAt = Date()

    func weekReviewTick() {
        if MotionShots.still { return }
        if frontOpen || reviewOpen || sheet != nil || trainSheet != nil || logOpen || sessionDone != nil || moment != nil || trackPage != nil
            || buildPage != nil || settingsOpen || rain != nil || !Onboarding.isSetUp(records) { return }
        guard let key = WeekReviewAuto.due(day: day, records: records) else { return }
        if records["morningAsked:\(day.today)"] == nil && Date().timeIntervalSince(Self.openedAt) < 60 { return }
        write([(key: key, value: .string(day.today))])
        reviewOpen = true
    }
}

private struct WeekReviewAutoTicker: ViewModifier {
    let app: AppModel
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content
            .task { @MainActor in
                _ = AppModel.openedAt
                try? await Task.sleep(for: .seconds(9))
                while !Task.isCancelled {
                    if phase == .active { app.weekReviewTick() }
                    try? await Task.sleep(for: .seconds(20))
                }
            }
            .onChange(of: phase) { _, p in
                guard p == .active else { return }
                Task { @MainActor in try? await Task.sleep(for: .seconds(2.5)); app.weekReviewTick() }
            }
    }
}

extension View {
    func weekReviewAuto(_ app: AppModel) -> some View { modifier(WeekReviewAutoTicker(app: app)) }
}
