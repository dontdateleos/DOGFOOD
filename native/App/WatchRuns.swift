import SwiftUI
import AppCore
import WorkoutKit
import HealthKit

/* Planned runs on Apple Watch: today's and the next six days' are handed to Apple's own Workout app
   (WorkoutKit), with their warm-up, repeats, pace and cooldown (AppCore WatchRun). Asked for once, from the
   row under a planned run on Train; sent again whenever the plan changes. The switch is this phone's. */
@MainActor @Observable
final class WatchRuns {
    static let shared = WatchRuns()
    private static let onKey = "pm.watchRuns", sentKey = "pm.watchRunsSent"
    private(set) var on = UserDefaults.standard.bool(forKey: WatchRuns.onKey)
    private(set) var denied = false
    @ObservationIgnored private var sending: Task<Int, Never>? = nil
    @ObservationIgnored private var timer: Task<Void, Never>? = nil

    /// -PMScreen trainday: the row as a phone with a watch shows it.
    private static let shot = MotionShots.screen == "trainday"
    var supported: Bool { Self.shot || WorkoutScheduler.isSupported }

    func words(_ date: String, today: String) -> String {
        if Self.shot { return WatchRun.ready(date, today: today) }
        if denied { return "Not allowed" }
        return on ? WatchRun.ready(date, today: today) : "Send my runs"
    }

    /// The row's tap: on (asking the first time), or off again.
    func toggle(_ app: AppModel) async {
        if on { set(false); await send(app); app.showToast("Runs no longer go to your watch"); return }
        let state = await WorkoutScheduler.shared.requestAuthorization()
        guard state == .authorized else {
            denied = true
            app.showToast("Turn on Uptempo in the Watch app, under Workout")
            return
        }
        denied = false
        set(true)
        let sent = await send(app)
        app.showToast(SampleData.isOn(app.records) ? "On. Sample runs are not sent" : sent == 0 ? "On. No runs in the next week yet" : "Your runs are in Workout on your watch")
    }
    private func set(_ v: Bool) { on = v; UserDefaults.standard.set(v, forKey: Self.onKey) }

    /// The plan changed, or the app opened: sent a moment later, once.
    func changed(_ app: AppModel) {
        guard on else { return }
        timer?.cancel()
        timer = Task { @MainActor [weak app] in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled, let app else { return }
            await self.send(app)
        }
    }

    /// One at a time: two at once would each put their own copy on the watch. How many runs are there now.
    @discardableResult private func send(_ app: AppModel) async -> Int {
        let before = sending
        let mine = Task { @MainActor in _ = await before?.value; return await self.sendNow(app) }
        sending = mine
        return await mine.value
    }
    private func sendNow(_ app: AppModel) async -> Int {
        // Never made-up runs.
        guard !SampleData.isOn(app.records), !app.coachOff, WorkoutScheduler.isSupported else { return 0 }
        let mi = Units(app.records).mi
        let runs = on ? WatchRun.ahead(day: app.day, records: app.records) : []
        let now = "\(mi)" + runs.map { String(describing: $0) }.joined(separator: "|")
        guard now != UserDefaults.standard.string(forKey: Self.sentKey) else { return runs.count }
        let s = WorkoutScheduler.shared
        if on {
            guard await s.authorizationState == .authorized else { denied = true; return 0 }
        }
        await s.removeAllWorkouts()
        for r in runs.prefix(WorkoutScheduler.maxAllowedScheduledWorkoutCount) {
            let p = r.date.split(separator: "-").compactMap { Int($0) }
            guard p.count == 3 else { continue }
            // On its day from early morning: it is started whenever you go.
            var at = DateComponents(year: p[0], month: p[1], day: p[2], hour: r.slot == "pm" ? 12 : 5)
            // Today and already past that: a few minutes from now.
            let cal = Calendar.current
            if let d = cal.date(from: at), d < Date() { at = cal.dateComponents([.year, .month, .day, .hour, .minute], from: Date().addingTimeInterval(120)) }
            await s.schedule(WorkoutPlan(.custom(Self.workout(r, mi: mi)), id: UUID()), at: at)
        }
        UserDefaults.standard.set(now, forKey: Self.sentKey)
        return runs.count
    }

    // MARK: AppCore's run as WorkoutKit's

    private static func workout(_ r: WatchRun, mi: Bool) -> CustomWorkout {
        let steps: [IntervalStep] = r.steps.map { s in
            IntervalStep(s.easy ? .recovery : .work, goal: goal(s.goal, mi), alert: s.pace.map(alert))
        }
        return CustomWorkout(activity: .running, location: .outdoor, displayName: r.title,
                             warmup: r.warmup.map { WorkoutStep(goal: goal($0, mi), alert: nil) },
                             blocks: [IntervalBlock(steps: steps, iterations: max(1, r.times))],
                             cooldown: r.cooldown.map { WorkoutStep(goal: goal($0, mi), alert: nil) })
    }
    private static func goal(_ g: WatchRun.Goal, _ mi: Bool) -> WorkoutGoal {
        switch g {
        case .km(let k): return mi ? .distance((k / Units.kmPerMi * 100).rounded() / 100, .miles) : .distance(k, .kilometers)
        case .seconds(let s): return .time(s, .seconds)
        case .open: return .open
        }
    }
    /// About 5% either side of the pace.
    private static func alert(_ minPerKm: Double) -> any WorkoutAlert {
        let v = 1000 / (minPerKm * 60)
        let slow = Measurement(value: v * 0.95, unit: UnitSpeed.metersPerSecond), fast = Measurement(value: v * 1.05, unit: UnitSpeed.metersPerSecond)
        return SpeedRangeAlert(target: slow...fast, metric: .current)
    }
}

/// Under a planned run on Train: whether it is on your watch.
struct WatchRunRow: View {
    @Environment(AppModel.self) private var app
    let date: String
    let theme: Theme
    var body: some View {
        let w = WatchRuns.shared
        VStack(spacing: 0) {
            Button { Haptics.play(.tap); Task { await w.toggle(app) } } label: {
                HStack {
                    Text("On your Apple Watch").studio(16, 500)
                    Spacer()
                    Text(w.words(date, today: app.day.today)).studio(14, 400).foregroundStyle(theme.dim)
                }
                .foregroundStyle(theme.ink).lineBox(56).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityHint(w.on ? "Stops sending your runs" : "Sends your planned runs to the Workout app")
            Rule(theme: theme)
        }
    }
}
