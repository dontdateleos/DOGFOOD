import Foundation
import SwiftData
import SwiftUI
import AppCore
import Store
import StoreCore

/* Try with sample data (AppCore SampleData): the first run's quiet link loads the bundled made-up
   history (backup-sample.json, made-up data only), moved to end this week, and Clear takes it
   away again. While it is on, account backup, Apple Health and the reminders leave it alone. */
extension AppModel {
    var sampleOn: Bool { SampleData.isOn(records) }
    /// The first run offers the link only while this phone holds nothing of its own.
    var sampleOffered: Bool {
        SampleData.offered(records) && Bundle.main.url(forResource: SampleData.resource, withExtension: "json") != nil
    }

    /// Whether the store holds the sample flag (read before the records are loaded).
    static func sampleStored(_ ctx: ModelContext) -> Bool {
        let k = SampleData.flag
        var f = FetchDescriptor<StoredRecord>(predicate: #Predicate<StoredRecord> { $0.key == k })
        f.fetchLimit = 1
        return ((try? ctx.fetch(f))?.isEmpty ?? true) == false
    }

    /// Loads the sample (only on an empty first run). Straight into the store, as a restore is,
    /// never noted for the account backup.
    func loadSample() {
        guard storeError == nil, sampleOffered,
              let url = Bundle.main.url(forResource: SampleData.resource, withExtension: "json"),
              let file = try? BackupFile(contentsOf: url) else { return }
        let demo = SampleData.rebased(file, today: day.today)
        let ctx = container.mainContext
        do { _ = try StoreImporter(context: ctx).importBackup(demo, source: "sample") } catch { ctx.rollback(); reload(); return }
        reload()
        tab = .train; trainDay = nil; trainSwap = []
        NativeBridge.refresh(self, now: true)
    }

    /// Clear: every sample record (and anything logged on top of it) goes, and the first run
    /// shows again. Nothing is noted for the account backup or sent to Apple Health.
    func clearSample() {
        guard sampleOn else { return }
        let w = SampleData.clearWrites(records)
        settingsOpen = false; settingsPath = []; buildPage = nil; trackPage = nil
        reviewOpen = false; sheet = nil; trainSheet = nil; logOpen = false; sessionDone = nil; moment = nil; momentDone = nil
        trainDay = nil; trainSwap = []; tab = .train
        write(w)
        NativeBridge.refresh(self, now: true)
        showToast("Sample data cleared")
    }
}

/// "Sample data · Clear", under the date in every tab's header while sample data is on.
struct SampleBadge: View {
    @Environment(AppModel.self) private var app
    let words: Color
    var body: some View {
        HStack(spacing: 6) {
            Text("SAMPLE DATA").studio(10.5, 500, tracking: 0.9).foregroundStyle(words.opacity(0.75))
            Text("\u{00B7}").studio(10.5, 500).foregroundStyle(words.opacity(0.75))
            Button { app.askClear = true } label: {
                LinkLabel("Clear").foregroundStyle(words)
                    .padding(.vertical, 8).contentShape(Rectangle()).padding(.vertical, -8)
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Clear sample data")
        }
        .accessibilityElement(children: .contain)
    }
}
