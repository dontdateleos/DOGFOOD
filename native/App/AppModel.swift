import Foundation
import Observation
import SwiftData
import SwiftUI
import AppCore
import Engine
import Store
import StoreCore

/* The app's state: the store (SwiftData), the records the screens read, today, the theme, the
   open tab and sheet. Screens read through AppCore's models and write whole records back,
   through the Store's typed views where one exists (TrainingView for training:). */
@MainActor @Observable
final class AppModel {
    let container: ModelContainer
    let content: EngineContent
    private(set) var records = RecordBag()
    var tab: Tab = .train
    var logOpen = false
    var logStage: LogStage = .warmup
    /// Screenshots of the rest countdown: the log sheet logs the next set as it opens.
    var restDemo = false
    var themeOverride: StudioMode? = nil
    var clock: Launch.Clock

    enum LogStage: String { case warmup, lifts, cooldown }

    init(launch: Launch) {
        clock = launch.clock
        themeOverride = launch.theme
        let libURL = Bundle.main.url(forResource: "libraries", withExtension: "json")!
        let constURL = Bundle.main.url(forResource: "constants", withExtension: "json")
        content = try! EngineContent(librariesJSON: Data(contentsOf: libURL), constantsJSON: constURL.flatMap { try? Data(contentsOf: $0) })
        container = try! DataStore.container(inMemory: launch.inMemory)
        let ctx = container.mainContext
        #if DEBUG
        if launch.sample, let url = Bundle.main.url(forResource: "backup-sample", withExtension: "json"),
           let file = try? BackupFile(contentsOf: url) {
            // A clean copy of the sample every launch: screenshots start from the same records.
            try? ctx.delete(model: StoredRecord.self)
            try? ctx.delete(model: ImportRun.self)
            try? StoreImporter(context: ctx).importBackup(file, source: "sample")
        }
        #endif
        reload()
        if let s = launch.screen {
            switch s {
            case "log": logOpen = true; logStage = .warmup
            case "loglifts": logOpen = true; logStage = .lifts
            case "logcooldown": logOpen = true; logStage = .cooldown
            case "rest": logOpen = true; logStage = .lifts; restDemo = true
            default: tab = Tab(rawValue: s) ?? .train
            }
        }
    }

    func reload() {
        let recs = (try? StoreExporter(context: container.mainContext).records()) ?? []
        records = RecordBag(recs.map { ($0.key, $0.value) })
    }

    var day: AppDay { clock.day }
    var today: Today { Today(day: day, records: records, content: content) }

    /// studio:mode as the old app stored it, unless a launch argument says otherwise.
    var theme: Theme {
        Theme(mode: themeOverride ?? (records.string("studio:mode") == "black" ? .black : .white))
    }

    /// Writes records (nil deletes), then reads the store back.
    func write(_ changes: [(key: String, value: JSONValue?)]) {
        let ctx = container.mainContext
        let all = (try? ctx.fetch(FetchDescriptor<StoredRecord>())) ?? []
        var byKey: [String: StoredRecord] = [:]
        for r in all { byKey[r.key] = r }
        var next = (all.map(\.position).max() ?? -1) + 1
        for (key, value) in changes {
            var v = value
            // A training record goes through its typed view, as every screen's writes do.
            if key.hasPrefix("training:"), let val = value, let tv = TrainingView(val) { v = tv.value }
            if let v {
                if let r = byKey[key] { r.payload = JSONWriter.compact(v) }
                else {
                    let rec = LegacyRecord(key: key, value: v, position: next)
                    ctx.insert(StoredRecord(key: key, family: rec.family, date: rec.date, legacyId: rec.legacyId, position: next, payload: rec.payload))
                    next += 1
                }
            } else if let r = byKey[key] { ctx.delete(r) }
        }
        try? ctx.save()
        reload()
    }
}
