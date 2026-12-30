import Foundation
import HealthKit
import UIKit
import Observation
import AppCore
import StoreCore

/* APPLE HEALTH, read the way the current app's HealthBridge reads it (ios/App/App/
   HealthBridgePlugin.swift: the same types, the same per-day fields, the same queries, copied
   from it), then merged into the records by AppCore's HealthMerge as syncNativeHealthOnce does.
   Settings > Devices & recovery > Devices > Apple Health connects it; it reads again each time the app opens.
   HealthKit never says whether reading was allowed: a refused type reads back empty. Connecting
   also asks to save the workouts logged here (HealthWriter.swift), as the old app's does. */
@MainActor @Observable
final class HealthReader {
    static let shared = HealthReader()
    var available: Bool { HKHealthStore.isHealthDataAvailable() }
    /// Asked once (the sheet was shown). Device state, as the old app's nativeHealthAuth.
    var connected: Bool = UserDefaults.standard.bool(forKey: "pm.healthConnected") {
        didSet { UserDefaults.standard.set(connected, forKey: "pm.healthConnected") }
    }
    /// When it last read, epoch ms (the old app's nativeHealthLastSync).
    var lastSync: Double? = UserDefaults.standard.object(forKey: "pm.healthLastSync") as? Double {
        didSet { UserDefaults.standard.set(lastSync, forKey: "pm.healthLastSync") }
    }
    var busy = false
    var message: String? = nil
    /// The last read could not reach Health's data (the phone was locked), or found nothing: the
    /// next time the app comes to the front reads at once.
    var lastFailed = false
    var lastEmpty = false
    /// What Health said about weight at the last read (the old app's settings:healthWeightSeen), device state.
    var weightSeen: JSONObject? = {
        guard let s = UserDefaults.standard.string(forKey: "pm.healthWeightSeen") else { return nil }
        return (try? JSONParser.parse(s))?.object
    }() {
        didSet { UserDefaults.standard.set(weightSeen.map { JSONWriter.compact(.object($0)) }, forKey: "pm.healthWeightSeen") }
    }

    /// `recover`: false leaves out what only Recover uses (Sections.recoverHealth).
    func connect(recover: Bool) async {
        guard available else { message = "Apple Health is not available on this device."; return }
        let reader = Reader(recover: recover)
        do {
            try await reader.store.requestAuthorization(toShare: HealthWriter.shareTypes, read: reader.readTypes)
            connected = true; message = nil
            UserDefaults.standard.set(Self.authVersion, forKey: "pm.healthAuth")
        } catch { message = error.localizedDescription }
    }

    /// Connect from a tab or the check-in: the first read, and what went wrong if it did.
    func connectAndRead(_ app: AppModel) async {
        await connect(recover: Sections.recoverOn(app.records))
        if connected { await sync(app, days: 30) }
        if let m = message { app.showToast(m) }
    }

    /// Recover switched on again: Health is asked for what was left out while it was off (iOS shows its
    /// sheet only for types never asked for), then the last 60 days are read, so the time off is no gap.
    func recoverBack(_ app: AppModel) async {
        guard available, connected else { return }
        await connect(recover: true)
        // A read already under way would turn this one away.
        for _ in 0..<60 where busy { try? await Task.sleep(for: .milliseconds(500)) }
        guard Sections.recoverOn(app.records) else { return }
        await sync(app, days: Sections.recoverBackDays)
    }

    // MARK: cycle days (Settings › Devices & recovery › Your normal)

    /// Asks Apple Health for cycle days. Only ever called when the person turns Follow my cycle
    /// on: the type is in no other request. False when Health is not there or the sheet failed.
    func connectCycle() async -> Bool {
        guard available, let type = HKObjectType.categoryType(forIdentifier: .menstrualFlow) else {
            message = "Apple Health is not available on this device."; return false
        }
        do {
            try await HKHealthStore().requestAuthorization(toShare: Set<HKSampleType>(), read: Set<HKObjectType>([type]))
            return true
        } catch { message = error.localizedDescription; return false }
    }

    /// Reads the days with flow and keeps only the first day of each period (CycleNormal.merged).
    /// Nothing is read unless the switch is on; nothing of it is logged or sent anywhere.
    func readCycle(_ app: AppModel) async {
        guard available, CycleNormal.isOn(app.records), !SampleData.isOn(app.records), UIApplication.shared.isProtectedDataAvailable else { return }
        let reader = Reader()
        let days = await withCheckedContinuation { (c: CheckedContinuation<[String], Never>) in
            reader.readFlowDays(CycleNormal.readDays) { c.resume(returning: $0) }
        }
        if reader.failed { return }
        if let w = CycleNormal.merged(flowDays: days, records: app.records, today: app.day.today) { app.write([w], quiet: true) }
    }

    /// Bumped when a new type is read or written (the old app's NATIVE_HEALTH_AUTH_V, 8: writes
    /// workouts): a connected phone is asked again once, so the new type is offered.
    static let authVersion = "8"
    func askAgainIfNeeded(_ app: AppModel) async {
        guard available, connected, UserDefaults.standard.string(forKey: "pm.healthAuth") != Self.authVersion else { return }
        await connect(recover: Sections.recoverOn(app.records))
    }

    /// Reads the last `days` days and merges them in. What to say, if anything.
    /// 30 on connecting: every average starts from a full month.
    @discardableResult
    func sync(_ app: AppModel, days: Int = 14) async -> String? {
        // Not during the first run's questions: a run it brought would count as set up and end them early.
        guard !(app.firstRunStarted && !Onboarding.isSetUp(app.records)) else { return nil }
        // Never into sample data: Clear would take real nights away with it.
        guard available, connected, !busy, !SampleData.isOn(app.records) else { return nil }
        // Locked: Health's data is encrypted and every query would come back empty. Not a read;
        // the next one (coming back to the app) tries again.
        guard UIApplication.shared.isProtectedDataAvailable else { lastFailed = true; return nil }
        busy = true; defer { busy = false }
        // Recover off: its types are not even asked for.
        let reader = Reader(recover: Sections.recoverOn(app.records))
        // Once: the last 60 days again, for the days whose steps and sleep were kept half read.
        let mended = "pm.healthMended", whole = UserDefaults.standard.string(forKey: mended) != "1"
        let raw = await withCheckedContinuation { (c: CheckedContinuation<[[String: Any]], Never>) in
            reader.readDays(whole ? 60 : days) { c.resume(returning: $0) }
        }
        if reader.failed { lastFailed = true; return nil }
        lastFailed = false
        let list = raw.map { Sections.healthDay(Self.json($0), app.records) }
        let r = HealthMerge.merge(days: list, records: app.records, day: app.day)
        var writes = r.writes
        // VO2 max, once a day: what a watch wrote for the last year, kept as it came.
        if HealthMerge.vo2Due(app.records, day: app.day) {
            let vo2 = Reader()
            let samples = await withCheckedContinuation { (c: CheckedContinuation<[[String: Any]], Never>) in
                vo2.readVO2(365) { c.resume(returning: $0) }
            }
            if !vo2.failed { writes.append((key: "health:vo2", value: HealthMerge.vo2Record(samples.map(Self.json), day: app.day))) }
        }
        if let seen = r.weightSeen { weightSeen = seen }
        if !writes.isEmpty { app.write(writes, quiet: true) }
        // Every day asked for comes back with its date: one with more than that has something in it.
        let nothing = !raw.contains { $0.count > 1 }
        if whole, !nothing { UserDefaults.standard.set("1", forKey: mended) }
        lastSync = Date().timeIntervalSince1970 * 1000
        // Nothing at all for the days asked: read again on coming back, as after a failed read.
        lastEmpty = nothing
        // Cycle days, only with Follow my cycle on.
        await readCycle(app)
        // Heart rate for sessions logged here, from whatever was on the wrist.
        await HealthWriter.shared.fillSessionHR(app)
        return r.freshRun
    }

    /// A day from the reader as JSON, its fields in the bridge's order.
    nonisolated static func json(_ d: [String: Any]) -> JSONObject {
        func val(_ v: Any) -> JSONValue {
            switch v {
            case let s as String: return .string(s)
            case let i as Int: return .number(i)
            case let n as Double: return .number(n)
            case let a as [[String: Any]]: return .array(a.map { .object(json($0)) })
            case let a as [Double]: return .array(a.map { .number($0) })
            case let o as [String: Any]: return .object(json(o))
            default: return .null
            }
        }
        let order = ["date", "value", "restingHR", "sleepingHR", "hrNadirFrac", "respiratoryRate", "wristTempC", "weightKg", "bodyFatPct", "steps",
                     "activeCalories", "sleepHours", "deepMin", "remMin", "coreMin", "awakeMin", "bedStart", "wakeAt", "sleepSource",
                     "mindfulMin", "dietaryKcal", "dietaryProteinG", "dietaryCarbsG", "dietaryFatG", "dietaryWaterMl", "dietaryTimes", "spo2",
                     "start", "end", "durationMin", "distanceKm", "kind", "kcal", "avgHR", "maxHR", "tempC", "source", "runs", "workouts",
                     "at", "min", "s", "sleepGaps", "sleepStages", "naps"]
        let keys = d.keys.sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }
        return JSONObject(keys.map { ($0, val(d[$0]!)) })
    }
}

/// The queries, as the bridge has them.
private final class Reader: @unchecked Sendable {
    let store = HKHealthStore()
    /// False with Recover off: sleep and the night's figures are neither asked for nor read.
    let recover: Bool
    init(recover: Bool = true) { self.recover = recover }
    private let lock = NSLock()
    private var _failed = false
    /// A query could not read Health (the phone was locked, so Health's data was encrypted): what
    /// came back is not "no data" and must not count as a read.
    var failed: Bool { lock.lock(); defer { lock.unlock() }; return _failed }
    func note(_ error: Error?) {
        guard let e = error as? HKError, e.code == .errorDatabaseInaccessible else { return }
        lock.lock(); _failed = true; lock.unlock()
    }

    var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()
        // Heart rate stays with Recover off: workouts show theirs.
        let ids: [HKQuantityTypeIdentifier] = (recover ? [.restingHeartRate, .respiratoryRate, .oxygenSaturation] : []) + [
            .heartRate, .stepCount, .activeEnergyBurned,
            .bodyMass, .bodyFatPercentage, .vo2Max,
            .dietaryEnergyConsumed, .dietaryProtein, .dietaryCarbohydrates, .dietaryFatTotal, .dietaryWater
        ]
        for id in ids {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        if recover, #available(iOS 16.0, *) {
            if let t = HKObjectType.quantityType(forIdentifier: .appleSleepingWristTemperature) { types.insert(t) }
        }
        if recover, let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(t) }
        types.insert(HKObjectType.workoutType())
        return types
    }


    func readDays(_ days: Int, _ done: @escaping ([[String: Any]]) -> Void) {
        let days = max(1, min(60, days))
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let group = DispatchGroup()
        var results: [String: [String: Any]] = [:]

        let keyFormatter = DateFormatter()
        keyFormatter.calendar = cal
        keyFormatter.locale = Locale(identifier: "en_US_POSIX")
        keyFormatter.timeZone = TimeZone.current
        keyFormatter.dateFormat = "yyyy-MM-dd"
        let iso = ISO8601DateFormatter()

        func set(_ key: String, _ field: String, _ value: Any?) {
            guard let value = value else { return }
            if let d = value as? Double, !d.isFinite { return }
            self.lock.lock()
            var day = results[key] ?? ["date": key]
            day[field] = value
            results[key] = day
            self.lock.unlock()
        }

        for offset in 0..<days {
            guard let dayStart = cal.date(byAdding: .day, value: -offset, to: todayStart),
                  let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart),
                  // The night that ends on this morning: 6pm the evening before until 2pm.
                  let nightStart = cal.date(byAdding: .hour, value: -6, to: dayStart),
                  let nightEnd = cal.date(byAdding: .hour, value: 14, to: dayStart) else { continue }
            let key = keyFormatter.string(from: dayStart)
            set(key, "date", key)

            let perMinute = HKUnit.count().unitDivided(by: HKUnit.minute())
            if recover {
                average(.restingHeartRate, perMinute, dayStart, dayEnd, group) { value in set(key, "restingHR", value) }
                average(.respiratoryRate, perMinute, nightStart, nightEnd, group) { value in set(key, "respiratoryRate", value) }
            }
            if recover, #available(iOS 16.0, *) {
                average(.appleSleepingWristTemperature, HKUnit.degreeCelsius(), nightStart, nightEnd, group) { value in set(key, "wristTempC", value) }
            }
            sum(.stepCount, HKUnit.count(), dayStart, dayEnd, group) { total in
                if let total = total { set(key, "steps", Int(total.rounded())) }
            }
            sum(.activeEnergyBurned, HKUnit.kilocalorie(), dayStart, dayEnd, group) { total in
                if let total = total { set(key, "activeCalories", Int(total.rounded())) }
            }
            // What was eaten and drunk that day, as MyFitnessPal and other food apps write it to Health.
            sum(.dietaryEnergyConsumed, HKUnit.kilocalorie(), dayStart, dayEnd, group) { total in
                if let total = total, total > 0 { set(key, "dietaryKcal", Int(total.rounded())) }
            }
            sum(.dietaryProtein, HKUnit.gram(), dayStart, dayEnd, group) { total in
                if let total = total, total > 0 { set(key, "dietaryProteinG", Int(total.rounded())) }
            }
            sum(.dietaryCarbohydrates, HKUnit.gram(), dayStart, dayEnd, group) { total in
                if let total = total, total > 0 { set(key, "dietaryCarbsG", Int(total.rounded())) }
            }
            sum(.dietaryFatTotal, HKUnit.gram(), dayStart, dayEnd, group) { total in
                if let total = total, total > 0 { set(key, "dietaryFatG", Int(total.rounded())) }
            }
            sum(.dietaryWater, HKUnit.literUnit(with: .milli), dayStart, dayEnd, group) { total in
                if let total = total, total > 0 { set(key, "dietaryWaterMl", Int(total.rounded())) }
            }
            // When each food entry was logged, so a meal logged here as well is not counted twice (Pillars.effective).
            foodTimes(dayStart, dayEnd, group) { times in
                if !times.isEmpty { set(key, "dietaryTimes", times) }
            }
            // The day's FIRST weigh-in: the morning one, before food and water move it.
            firstSample(.bodyMass, HKUnit.gramUnit(with: .kilo), dayStart, dayEnd, group) { v in
                if let v = v { set(key, "weightKg", (v * 10).rounded() / 10) }
            }
            firstSample(.bodyFatPercentage, HKUnit.percent(), dayStart, dayEnd, group) { v in
                if let v = v { set(key, "bodyFatPct", (v * 1000).rounded() / 10) }
            }
            // To 6 pm: after a night shift, sleep can run past 2 pm (HealthMerge.night leaves naps out).
            if recover { readSleep(nightStart, nightStart.addingTimeInterval(86400), group, { fields in
                for (field, value) in fields {
                    if field == "bedStart" || field == "wakeAt", let d = value as? Date {
                        set(key, field, iso.string(from: d))
                    } else {
                        set(key, field, value)
                    }
                }
            }, { bed, wake in
                self.lowestHeartRate(bed, wake, group) { value, frac in
                    set(key, "sleepingHR", value)
                    set(key, "hrNadirFrac", frac)
                }
            }) }
            // Blood oxygen overnight (Whoop writes one each morning; Apple Watch writes several), as a percent.
            if recover { average(.oxygenSaturation, HKUnit.percent(), nightStart, nightEnd, group) { value in
                if let v = value, v > 0 { set(key, "spo2", (v * 1000).rounded() / 10) }
            } }
            readOthers(dayStart, dayEnd, group) { list in
                // Nil: Health would not say. Empty: it has none, so one deleted there goes here too.
                if let list {
                    set(key, "workouts", list.map { o -> [String: Any] in
                        var out: [String: Any] = ["start": iso.string(from: o.start), "end": iso.string(from: o.end), "durationMin": o.durationMin, "kind": o.kind, "source": o.source]
                        if let k = o.kcal { out["kcal"] = k }
                        if let h = o.avgHR { out["avgHR"] = h }
                        if let h = o.maxHR { out["maxHR"] = h }
                        if let c = o.tempC { out["tempC"] = c }
                        return out
                    })
                }
            }
            readRuns(dayStart, dayEnd, group) { list in
                if let list {
                    set(key, "runs", list.map { run -> [String: Any] in
                        var out: [String: Any] = ["start": iso.string(from: run.start), "durationMin": run.durationMin, "source": run.source]
                        if let km = run.distanceKm { out["distanceKm"] = km }
                        if let hr = run.avgHR { out["avgHR"] = hr }
                        if let c = run.tempC { out["tempC"] = c }
                        return out
                    })
                }
            }
        }

        group.notify(queue: .main) {
            done(results.keys.sorted().compactMap { results[$0] })
        }
    }

    /* CYCLE DAYS: the local dates in the last `days` that have menstrual flow (any amount; "none"
       is not flow: raw value 5). Only the dates leave this function, and the caller keeps only the
       first day of each period. */
    func readFlowDays(_ days: Int, _ done: @escaping ([String]) -> Void) {
        guard HKHealthStore.isHealthDataAvailable(), let type = HKObjectType.categoryType(forIdentifier: .menstrualFlow) else { done([]); return }
        let cal = Calendar.current
        let end = Date()
        guard let start = cal.date(byAdding: .day, value: -max(1, days), to: cal.startOfDay(for: end)) else { done([]); return }
        let f = DateFormatter()
        f.calendar = cal; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone.current; f.dateFormat = "yyyy-MM-dd"
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
            self.note(error)
            var out = Set<String>()
            for case let s as HKCategorySample in samples ?? [] where s.value != 5 { out.insert(f.string(from: s.startDate)) }
            let list = out.sorted()
            done(list)
        }
        store.execute(query)
    }

    /* VO2 MAX, as the bridge's readVO2: every sample in the last `days`, oldest first,
       [{date: "YYYY-MM-DD", value: ml/kg/min, source}]. */
    func readVO2(_ days: Int, _ done: @escaping ([[String: Any]]) -> Void) {
        guard HKHealthStore.isHealthDataAvailable(), let type = HKQuantityType.quantityType(forIdentifier: .vo2Max) else { done([]); return }
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let unit = HKUnit(from: "ml/kg*min")
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            done((samples as? [HKQuantitySample] ?? []).map { s in
                ["date": fmt.string(from: s.startDate), "value": s.quantity.doubleValue(for: unit), "source": s.sourceRevision.source.name]
            })
        }
        store.execute(query)
    }

    // MARK: - Queries

    private func average(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ start: Date, _ end: Date,
                         _ group: DispatchGroup, _ done: @escaping (Double?) -> Void) {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return }
        group.enter()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                      options: .discreteAverage) { _, stats, error in
            self.note(error)
            done(stats?.averageQuantity()?.doubleValue(for: unit))
            group.leave()
        }
        store.execute(query)
    }

    /* The earliest sample of a type in the span, for things measured once a day on a scale
       (a Withings writes weight and body fat to Health). The first, not the mean: a second
       weigh-in after breakfast is a different body from the morning one. */
    private func firstSample(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ start: Date, _ end: Date,
                             _ group: DispatchGroup, _ done: @escaping (Double?) -> Void) {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return }
        group.enter()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            let q = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
            done(q)
            group.leave()
        }
        store.execute(query)
    }

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ start: Date, _ end: Date,
                     _ group: DispatchGroup, _ done: @escaping (Double?) -> Void) {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return }
        group.enter()
        // What Uptempo wrote itself (a logged workout's calories) is left out: the app counts its own sessions already.
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate), notMine])
        // cumulativeSum merges overlapping sources (iPhone + Watch steps) the way the Health app does.
        let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { _, stats, error in
            self.note(error)
            done(stats?.sumQuantity()?.doubleValue(for: unit))
            group.leave()
        }
        store.execute(query)
    }

    /* ONE SOURCE PER NIGHT. A ring and a watch worn to bed both write the night, a few minutes
       apart at each end, and merging them makes the night longer than either device saw. So the
       samples are grouped by the app that wrote them and one source is kept: the one that
       wrote sleep stages (a ring's staging is the better instrument), then the one with more
       time asleep. Within that source each stage is still the UNION of its intervals, because
       one app can write the same span twice. Raw values, not the enum cases, so this compiles
       the same against the pre-iOS 16 names:
       0 inBed, 1 asleep (unspecified), 2 awake, 3 core, 4 deep, 5 REM.
       `window` hands the asleep span on, for the overnight heart-rate read. */
    private func readSleep(_ start: Date, _ end: Date, _ group: DispatchGroup,
                           _ done: @escaping ([String: Any]) -> Void,
                           _ window: @escaping (Date, Date) -> Void) {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return }
        group.enter()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            var bySource: [String: [HKCategorySample]] = [:]
            var names: [String: String] = [:]
            for case let s as HKCategorySample in samples ?? [] {
                let id = s.sourceRevision.source.bundleIdentifier
                bySource[id, default: []].append(s)
                names[id] = s.sourceRevision.source.name
            }
            var best: (id: String, staged: Bool, secs: Double, parts: [Int: [(Date, Date)]])? = nil
            // Sleep outside the night, by source: the naps (never in the night's figures).
            var napsBy: [String: [(from: Double, to: Double, asleep: Double)]] = [:]
            let midnight = start.addingTimeInterval(6 * 3600).timeIntervalSince1970
            for (id, list) in bySource {
                var parts: [Int: [(Date, Date)]] = [:]
                for s in list {
                    let span = (max(s.startDate, start), min(s.endDate, end))
                    if span.0 >= span.1 { continue }
                    parts[s.value, default: []].append(span)
                }
                // The night's own stretch: a nap after it (or before) is left out of every figure.
                let zero = start.addingTimeInterval(6 * 3600).timeIntervalSince1970
                let all = [1, 3, 4, 5].flatMap { v in parts[v] ?? [] }
                let rel = all.map { ($0.0.timeIntervalSince1970 - zero, $0.1.timeIntervalSince1970 - zero) }
                let kept = HealthMerge.night(rel)
                napsBy[id] = HealthMerge.naps(rel)
                if let a = kept.map(\.0).min(), let b = kept.map(\.1).max() {
                    parts = parts.mapValues { $0.filter { $0.1.timeIntervalSince1970 - zero > a && $0.0.timeIntervalSince1970 - zero < b } }
                }
                let asleep = [1, 3, 4, 5].flatMap { v in parts[v] ?? [] }
                let secs = Reader.unionSeconds(asleep)
                if secs <= 0 { continue }
                let staged = !(parts[3] ?? []).isEmpty || !(parts[4] ?? []).isEmpty || !(parts[5] ?? []).isEmpty
                if let b = best {
                    if (staged && !b.staged) || (staged == b.staged && secs > b.secs) { best = (id, staged, secs, parts) }
                } else {
                    best = (id, staged, secs, parts)
                }
            }
            var out: [String: Any] = [:]
            if let b = best {
                let asleep = [1, 3, 4, 5].flatMap { v in b.parts[v] ?? [] }
                out["sleepHours"] = (b.secs / 3600 * 100).rounded() / 100
                out["sleepSource"] = names[b.id] ?? b.id
                let first = asleep.map({ span in span.0 }).min()
                let last = asleep.map({ span in span.1 }).max()
                if let first = first { out["bedStart"] = first }
                if let last = last { out["wakeAt"] = last }
                let mins = { (v: Int) -> Int? in
                    guard let spans = b.parts[v], !spans.isEmpty else { return nil }
                    return Int((Reader.unionSeconds(spans) / 60).rounded())
                }
                if let m = mins(4) { out["deepMin"] = m }
                if let m = mins(5) { out["remMin"] = m }
                if let m = mins(3) { out["coreMin"] = m }
                if let m = mins(2) { out["awakeMin"] = m }
                // The times awake inside the night, in minutes from falling asleep (Recover draws them).
                let gaps = HealthMerge.gaps(asleep.map { ($0.0.timeIntervalSince1970, $0.1.timeIntervalSince1970) })
                if !gaps.isEmpty {
                    let list: [[String: Any]] = gaps.map { g in ["at": Int((g.at / 60).rounded()), "min": Int((g.secs / 60).rounded())] }
                    out["sleepGaps"] = list
                }
                // When each stage came, in minutes from falling asleep (3 core, 4 deep, 5 REM), for
                // Recover's picture of the night. Only a source that tells the stages apart has them.
                if let first = first {
                    var stages: [[String: Any]] = []
                    for v in [3, 4, 5] {
                        for span in b.parts[v] ?? [] {
                            let at = Int((span.0.timeIntervalSince(first) / 60).rounded()), min = Int((span.1.timeIntervalSince(span.0) / 60).rounded())
                            if at >= 0, min >= 1 { stages.append(["at": at, "min": min, "s": v]) }
                        }
                    }
                    if !stages.isEmpty { out["sleepStages"] = stages.sorted { ($0["at"] as? Int ?? 0) < ($1["at"] as? Int ?? 0) } }
                }
                // The day's naps from the same source: when each began and the minutes asleep.
                let iso = ISO8601DateFormatter()
                let naps: [[String: Any]] = (napsBy[b.id] ?? []).map { n in
                    ["start": iso.string(from: Date(timeIntervalSince1970: midnight + n.from)), "min": Int((n.asleep / 60).rounded())]
                }
                if !naps.isEmpty { out["naps"] = naps }
                if let first = first, let last = last { window(first, last) }
            } else if let naps = napsBy.values.max(by: { a, b in a.reduce(0) { $0 + $1.asleep } < b.reduce(0) { $0 + $1.asleep } }), !naps.isEmpty {
                // No night was recorded, only sleep in the day: naps, never the night.
                let iso = ISO8601DateFormatter()
                out["naps"] = naps.map { n in ["start": iso.string(from: Date(timeIntervalSince1970: midnight + n.from)), "min": Int((n.asleep / 60).rounded())] as [String: Any] }
            }
            done(out)
            group.leave()
        }
        store.execute(query)
    }

    /* THE LOWEST HALF HOUR ASLEEP. Every app writes heart rate, few write a resting figure, so
       this is worked out the way the rings work theirs: the lowest mean over any 30 minutes
       between falling asleep and waking. A window needs five readings, so a watch that samples
       every few minutes still counts and one stray low reading does not. All sources together:
       a beat per minute is the same beat whichever device heard it. */
    private func lowestHeartRate(_ start: Date, _ end: Date, _ group: DispatchGroup,
                                 _ done: @escaping (Double?, Double?) -> Void) {
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else { return }
        group.enter()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let unit = HKUnit.count().unitDivided(by: HKUnit.minute())
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            let points: [(Date, Double)] = (samples ?? []).compactMap { s in
                guard let q = s as? HKQuantitySample else { return nil }
                return (q.startDate, q.quantity.doubleValue(for: unit))
            }
            // Two pointers: [i, j) is every reading within 30 minutes of reading i.
            var lowest: Double? = nil
            var lowestAt: Date? = nil
            var j = 0
            var total: Double = 0
            for i in 0..<points.count {
                if j < i { j = i; total = 0 }
                while j < points.count && points[j].0.timeIntervalSince(points[i].0) < 1800 {
                    total += points[j].1
                    j += 1
                }
                let n = j - i
                if n >= 5 {
                    let mean = total / Double(n)
                    if lowest == nil || mean < lowest! {
                        lowest = mean
                        // The middle of the lowest half hour, for WHEN the night bottomed out.
                        lowestAt = points[i].0.addingTimeInterval(points[j - 1].0.timeIntervalSince(points[i].0) / 2)
                    }
                }
                total -= points[i].1
            }
            /* Where in the night the low came, 0 at falling asleep and 1 at waking. A low that
               arrives late, near waking, is the body still working through something: a drink,
               a late meal, a hard day, a bug. */
            let span = end.timeIntervalSince(start)
            let frac = lowestAt.flatMap { t in span > 0 ? ((t.timeIntervalSince(start) / span) * 100).rounded() / 100 : nil }
            done(lowest.map { v in (v * 10).rounded() / 10 }, frac)
            group.leave()
        }
        store.execute(query)
    }

    private struct Run { let start: Date; let end: Date; let durationMin: Double; let distanceKm: Double?; let source: String; let avgHR: Double?; var tempC: Double? = nil }
    private struct Other { let start: Date; let end: Date; let durationMin: Double; let kind: String; let kcal: Double?; let avgHR: Double?; let maxHR: Double?; let source: String; var tempC: Double? = nil }

    /// The weather a watch saved with an outdoor workout, in °C to a tenth (Fuel's water target).
    private static func temperature(_ w: HKWorkout) -> Double? {
        guard let q = w.metadata?[HKMetadataKeyWeatherTemperature] as? HKQuantity, q.is(compatibleWith: .degreeCelsius()) else { return nil }
        return (q.doubleValue(for: .degreeCelsius()) * 10).rounded() / 10
    }

    /* FOOD TIMES: when each food entry from another app was logged that day (epoch ms, one a
       minute at most, 60 at most). Read with the samples, not the statistics, as only they carry a time. */
    private func foodTimes(_ start: Date, _ end: Date, _ group: DispatchGroup, _ done: @escaping ([Double]) -> Void) {
        guard let type = HKQuantityType.quantityType(forIdentifier: .dietaryEnergyConsumed) else { return }
        group.enter()
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate), notMine])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            var out: [Double] = []
            for s in samples ?? [] {
                let ms = (s.startDate.timeIntervalSince1970 / 60).rounded(.down) * 60_000
                if out.last != ms { out.append(ms) }
            }
            done(Array(out.prefix(60)))
            group.leave()
        }
        store.execute(query)
    }

    /* Anything Uptempo saved itself. Every reader skips it, so a session logged here and sent to Health
       never comes back as if a watch had recorded it. */
    private var notMine: NSPredicate {
        NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: HKSource.default()))
    }

    private func kindName(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining: return "strength"
        case .highIntensityIntervalTraining, .crossTraining, .mixedCardio, .jumpRope, .kickboxing, .boxing: return "conditioning"
        case .cycling, .handCycling: return "cycle"
        case .walking, .hiking: return "walk"
        case .swimming: return "swim"
        case .rowing, .elliptical, .stairClimbing, .stairs: return "cardio"
        case .yoga, .flexibility, .pilates, .mindAndBody, .cooldown: return "mobility"
        case .soccer, .basketball, .tennis, .rugby, .americanFootball, .australianFootball, .hockey, .volleyball, .squash, .badminton, .racquetball, .handball, .lacrosse, .cricket, .baseball, .softball: return "sport"
        default: return "other"
        }
    }

    /* EVERY OTHER WORKOUT: rides, classes, strength sessions and sport a watch or ring recorded, so a hard day
       outside the app still counts as training. Overlapping copies of one workout are kept once. */
    private func readOthers(_ start: Date, _ end: Date, _ group: DispatchGroup, _ done: @escaping ([Other]?) -> Void) {
        group.enter()
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate), notMine])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: predicate,
                                  limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            var kept: [Other] = []
            let bpm = HKUnit.count().unitDivided(by: HKUnit.minute())
            for case let w as HKWorkout in samples ?? [] where w.workoutActivityType != .running && w.duration >= 300 {
                var kcal: Double? = nil, hr: Double? = nil, mx: Double? = nil
                if #available(iOS 16.0, *) {
                    if let t = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned), let q = w.statistics(for: t)?.sumQuantity() {
                        kcal = q.doubleValue(for: .kilocalorie()).rounded()
                    }
                    if let t = HKQuantityType.quantityType(forIdentifier: .heartRate), let st = w.statistics(for: t) {
                        if let q = st.averageQuantity() { hr = q.doubleValue(for: bpm).rounded() }
                        if let q = st.maximumQuantity() { mx = q.doubleValue(for: bpm).rounded() }
                    }
                } else {
                    kcal = w.totalEnergyBurned?.doubleValue(for: .kilocalorie()).rounded()
                }
                let o = Other(start: w.startDate, end: w.endDate, durationMin: (w.duration / 60).rounded(), kind: self.kindName(w.workoutActivityType),
                              kcal: kcal, avgHR: hr, maxHR: mx, source: w.sourceRevision.source.name, tempC: Self.temperature(w))
                if let i = kept.firstIndex(where: { k in
                    let overlap = min(k.end, o.end).timeIntervalSince(max(k.start, o.start))
                    let shorter = min(k.end.timeIntervalSince(k.start), o.end.timeIntervalSince(o.start))
                    return shorter > 0 && overlap > shorter / 2
                }) {
                    if (o.avgHR != nil && kept[i].avgHR == nil) || o.durationMin > kept[i].durationMin { kept[i] = o }
                } else { kept.append(o) }
            }
            done(error == nil ? kept : nil)
            group.leave()
        }
        store.execute(query)
    }

    private func readRuns(_ start: Date, _ end: Date, _ group: DispatchGroup, _ done: @escaping ([Run]?) -> Void) {
        group.enter()
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate), notMine])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let query = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: predicate,
                                  limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, error in
            self.note(error)
            var all: [Run] = []
            for case let w as HKWorkout in samples ?? [] where w.workoutActivityType == .running {
                var km: Double? = nil
                if #available(iOS 16.0, *) {
                    if let t = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning),
                       let q = w.statistics(for: t)?.sumQuantity() {
                        km = q.doubleValue(for: HKUnit.meterUnit(with: .kilo))
                    }
                } else {
                    km = w.totalDistance?.doubleValue(for: HKUnit.meterUnit(with: .kilo))
                }
                let roundedKm = km.flatMap { v in v > 0 ? (v * 100).rounded() / 100 : nil }
                // The run's average heart rate, which Garmin writes with the workout: speed per
                // heartbeat is the app's measure of how fit you ran.
                var hr: Double? = nil
                if #available(iOS 16.0, *) {
                    if let t = HKQuantityType.quantityType(forIdentifier: .heartRate),
                       let q = w.statistics(for: t)?.averageQuantity() {
                        hr = (q.doubleValue(for: HKUnit.count().unitDivided(by: HKUnit.minute())) * 10).rounded() / 10
                    }
                }
                all.append(Run(start: w.startDate, end: w.endDate, durationMin: (w.duration / 60 * 10).rounded() / 10,
                               distanceKm: roundedKm, source: w.sourceRevision.source.name, avgHR: hr, tempC: Self.temperature(w)))
            }
            let better = { (a: Run, b: Run) -> Bool in
                if (a.distanceKm != nil) != (b.distanceKm != nil) { return a.distanceKm != nil }
                if (a.avgHR != nil) != (b.avgHR != nil) { return a.avgHR != nil }
                return a.durationMin > b.durationMin
            }
            var kept: [Run] = []
            for run in all {
                if let i = kept.firstIndex(where: { k in
                    let overlap = min(k.end, run.end).timeIntervalSince(max(k.start, run.start))
                    let shorter = min(k.end.timeIntervalSince(k.start), run.end.timeIntervalSince(run.start))
                    return shorter > 0 && overlap > shorter / 2
                }) {
                    if better(run, kept[i]) { kept[i] = run }
                } else {
                    kept.append(run)
                }
            }
            done(error == nil ? kept : nil)
            group.leave()
        }
        store.execute(query)
    }

    private static func unionSeconds(_ spans: [(Date, Date)]) -> Double {
        let sorted = spans.sorted { a, b in a.0 < b.0 }
        var total: Double = 0
        var current: (Date, Date)? = nil
        for span in sorted {
            if let c = current, span.0 <= c.1 {
                current = (c.0, max(c.1, span.1))
            } else {
                if let c = current { total += c.1.timeIntervalSince(c.0) }
                current = span
            }
        }
        if let c = current { total += c.1.timeIntervalSince(c.0) }
        return total
    }
}
