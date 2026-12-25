import Foundation
import HealthKit
import AppCore
import StoreCore

/* APPLE HEALTH: WHAT PACEMADE WRITES, AND THE HEART RATE IT READS BACK FOR SESSIONS.

   The current app's HealthBridge saveWorkout / deleteWorkout / readHR / watchChanges, and the web's
   healthWorkouts wrapper around storage, ported. Every lift, run, mobility session or
   conditioning piece saved here becomes a workout in Apple Health with an estimate of its active
   calories (AppCore HealthWorkout.plan), so it counts toward the Activity rings. The session key
   is the workout's external id: saving again replaces it, deleting the session removes it, and a
   wipe of more than three sessions at once leaves Health alone. Runs that came from Health are
   never written back. Settings › Apple Health has the switch (settings:healthWrite = "off").
   Nothing is written until Apple Health is connected. */
@MainActor
final class HealthWriter {
    static let shared = HealthWriter()
    private let store = HKHealthStore()
    private var timers: [String: Task<Void, Never>] = [:]
    private var deletes: [String] = []
    private var deleteTimer: Task<Void, Never>? = nil
    /// Set while records are written by the app itself for bookkeeping (heart rate filled in):
    /// those writes are not re-sent.
    var mute = false

    /// Health refused the last save (the old app's settings:healthWriteDenied), device state.
    var denied: Bool {
        get { UserDefaults.standard.bool(forKey: "pm.healthWriteDenied") }
        set { UserDefaults.standard.set(newValue, forKey: "pm.healthWriteDenied") }
    }

    /// What it writes: workouts, with the calories and distance that belong to them.
    static var shareTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = [HKObjectType.workoutType()]
        if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) { types.insert(t) }
        if let t = HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning) { types.insert(t) }
        return types
    }

    private var on: Bool { HKHealthStore.isHealthDataAvailable() && HealthReader.shared.connected }

    /// AppModel.write calls this with every key it wrote or deleted.
    func noteWrites(_ changes: [(key: String, value: JSONValue?)], app: AppModel) {
        guard !mute else { return }
        for c in changes where c.key.hasPrefix("training:") {
            timers[c.key]?.cancel(); timers[c.key] = nil
            if c.value != nil {
                let key = c.key
                timers[key] = Task { @MainActor [weak app] in
                    try? await Task.sleep(for: .milliseconds(1500))
                    guard !Task.isCancelled, let app else { return }
                    self.timers[key] = nil
                    await self.send(key, app: app)
                }
            } else {
                deletes.append(c.key)
                deleteTimer?.cancel()
                deleteTimer = Task { @MainActor [weak app] in
                    try? await Task.sleep(for: .milliseconds(2000))
                    guard !Task.isCancelled, let app else { return }
                    self.flushDeletes(app)
                }
            }
        }
    }

    private func send(_ key: String, app: AppModel) async {
        guard on, HealthWorkout.on(app.records),
              let w = HealthWorkout.workout(key: key, records: app.records, today: app.day.today) else { return }
        let (saved, reason) = await save(w)
        if !saved && reason == "not allowed" { denied = true } else { denied = false }
    }

    private func flushDeletes(_ app: AppModel) {
        let list = HealthWorkout.deletesToSend(deletes)
        deletes = []
        guard on, HealthWorkout.on(app.records) else { return }
        for k in list { Task { _ = await removeOwn(k) } }
    }

    // MARK: HealthKit

    private func activityType(_ kind: String) -> HKWorkoutActivityType {
        switch kind {
        case "run": return .running
        case "strength": return .traditionalStrengthTraining
        case "mobility": return .flexibility
        case "conditioning": return .highIntensityIntervalTraining
        case "walk": return .walking
        case "cycle": return .cycling
        case "stairs": return .stairClimbing
        case "row": return .rowing
        case "elliptical": return .elliptical
        case "swim": return .swimming
        default: return .mixedCardio
        }
    }

    /// Everything this app wrote for one session: the workout and the samples saved with it.
    private func removeOwn(_ id: String) async -> Int {
        let pred = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: [id])])
        var n = 0
        for t in Self.shareTypes where store.authorizationStatus(for: t) == .sharingAuthorized {
            n += await withCheckedContinuation { (c: CheckedContinuation<Int, Never>) in
                store.deleteObjects(of: t, predicate: pred) { _, count, _ in c.resume(returning: count) }
            }
        }
        return n
    }

    /// saveWorkout: replaces any earlier copy of the same session.
    private func save(_ w: HealthWorkout.Workout) async -> (Bool, String?) {
        guard w.endMs > w.startMs else { return (false, "bad input") }
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return (false, "not allowed") }
        let start = Date(timeIntervalSince1970: w.startMs / 1000), end = Date(timeIntervalSince1970: w.endMs / 1000)
        let meta: [String: Any] = [HKMetadataKeyExternalUUID: w.id]
        _ = await removeOwn(w.id)
        let config = HKWorkoutConfiguration()
        config.activityType = activityType(w.kind)
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            var samples: [HKSample] = []
            if w.kcal > 0, let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned), store.authorizationStatus(for: t) == .sharingAuthorized {
                samples.append(HKQuantitySample(type: t, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: w.kcal), start: start, end: end, metadata: meta))
            }
            if w.km > 0, w.kind == "run" || w.kind == "walk", let t = HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning),
               store.authorizationStatus(for: t) == .sharingAuthorized {
                samples.append(HKQuantitySample(type: t, quantity: HKQuantity(unit: .meter(), doubleValue: w.km * 1000), start: start, end: end, metadata: meta))
            }
            if !samples.isEmpty { try await builder.addSamples(samples) }
            try await builder.addMetadata(meta)
            try await builder.endCollection(at: end)
            return (try await builder.finishWorkout() != nil, nil)
        } catch {
            return (false, error.localizedDescription)
        }
    }

    // MARK: heart rate for sessions logged here (fillSessionHR)

    private var hrBusy = false

    /// Whatever was on the wrist during each recent session's minutes goes on the session as
    /// avgHR and maxHR. Garmin uploads late, so a session with none yet is tried again after each
    /// Health read, up to five times.
    func fillSessionHR(_ app: AppModel) async {
        guard on, !hrBusy else { return }
        hrBusy = true; defer { hrBusy = false }
        for w in HealthWorkout.heartRateDue(records: app.records, today: app.day.today, nowMs: Date().timeIntervalSince1970 * 1000) {
            let r = await readHR(startMs: w.startMs, endMs: w.endMs)
            guard let cur = app.records.object(w.id) else { continue }
            mute = true
            app.write([(key: w.id, value: .object(HealthWorkout.withHeartRate(cur, n: r.n, avg: r.avg, max: r.max)))], quiet: true)
            mute = false
        }
    }

    /// readHR: heart rate in a window, from anything but this app; n = 0 when nothing was worn.
    func readHR(startMs: Double, endMs: Double) async -> (n: Int, avg: Double, max: Double) {
        guard HKHealthStore.isHealthDataAvailable(), endMs > startMs, let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else { return (0, 0, 0) }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: Date(timeIntervalSince1970: startMs / 1000), end: Date(timeIntervalSince1970: endMs / 1000), options: []),
            NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: HKSource.default()))])
        return await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let bpm = HKUnit.count().unitDivided(by: HKUnit.minute())
                let v = (samples ?? []).compactMap { ($0 as? HKQuantitySample)?.quantity.doubleValue(for: bpm) }.filter { $0 > 30 && $0 < 230 }
                c.resume(returning: v.isEmpty ? (0, 0, 0) : (v.count, (v.reduce(0, +) / Double(v.count)).rounded(), v.max() ?? 0))
            }
            store.execute(q)
        }
    }

    // MARK: watchChanges

    private var watching = false
    private var watchers: [HKObserverQuery] = []

    /// Recover switched off or on: only what may be read is watched.
    func watchAgain(_ app: AppModel) {
        for q in watchers { store.stop(q) }
        watchers = []; watching = false
        watchChanges(app)
    }

    /// Asks Health to say when sleep, heart rate, weight, steps or workouts change; each change is
    /// read (three days) and the widget is handed the new Charge, at most once a minute (new sleep
    /// always). Started at launch (UptempoApp.init), so a background wake is heard: with the
    /// background-delivery entitlement, Health wakes the app as soon as sleep arrives and the Low
    /// Charge note can go while the app is closed (NativeBridge.refresh). iOS is told the wake is
    /// done once, always: when the read and the note are through, or after 25 s, or at once on an error.
    func watchChanges(_ app: AppModel) {
        guard HKHealthStore.isHealthDataAvailable(), HealthReader.shared.connected, !watching else { return }
        watching = true
        var types: [HKSampleType] = []
        for id in [HKQuantityTypeIdentifier.stepCount, .bodyMass] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.append(t) }
        }
        // Recover's: with it off, Health no longer wakes the app for them (a workout still does).
        var nights: [HKSampleType] = []
        for id in [HKQuantityTypeIdentifier.restingHeartRate, .heartRate] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { nights.append(t) }
        }
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { nights.append(t) }
        if Sections.recoverOn(app.records) { types += nights }
        else { for t in nights { store.disableBackgroundDelivery(for: t) { _, _ in } } }
        types.append(HKObjectType.workoutType())
        for t in types {
            let sleep = t.identifier == HKCategoryTypeIdentifier.sleepAnalysis.rawValue
            let q = HKObserverQuery(sampleType: t, predicate: nil) { [weak app] _, done, error in
                let finish = ObserverDone(done)
                DispatchQueue.global().asyncAfter(deadline: .now() + 25) { finish.call() }
                guard error == nil else { finish.call(); return }
                Task { @MainActor in
                    defer { finish.call() }
                    guard let app, sleep || Date().timeIntervalSince(self.lastWake) > 60 else { return }
                    self.lastWake = Date()
                    _ = await HealthReader.shared.sync(app, days: 3)
                    await NativeBridge.refresh(app, now: true).value
                }
            }
            store.execute(q); watchers.append(q)
            store.enableBackgroundDelivery(for: t, frequency: sleep ? .immediate : .hourly) { _, _ in }
        }
    }
    private var lastWake = Date.distantPast
}

/// An observer query's completion handler, called once whichever path gets there first.
private final class ObserverDone: @unchecked Sendable {
    private let lock = NSLock()
    private var done: (() -> Void)?
    init(_ done: @escaping () -> Void) { self.done = done }
    func call() {
        lock.lock(); let d = done; done = nil; lock.unlock()
        d?()
    }
}
