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
    /// Settings over the open tab, and the page stack inside it.
    var settingsOpen = false
    var settingsPath: [String] = []
    /// The Build page open, if any.
    var buildPage: BuildPage? = nil
    /// Screenshots: Plan the week opens with More open, scrolled to its buttons.
    var programMore = false
    /// The sheet over the tab, if any (Add water, Log a meal, See why, the check-in).
    var sheet: AppSheet? = nil
    /// Fuel's chip: 0 Nutrition, 1 Hydration.
    var fuelChip = 0
    /// Track's view: trends, history or muscles.
    var trackView = "trends"
    /// Train's Today or Week.
    var trainWeek = false
    /// A short message at the bottom, with Undo when it can be taken back.
    var toast: String? = nil
    var toastUndo: (() -> Void)? = nil
    var clock: Launch.Clock
    /// Account backup: a pass running, what went wrong last, and the first-link question when
    /// both this phone and the account have days (days and sessions on each side).
    var backupBusy = false
    var backupMessage = ""
    var cloudAsk: (phone: Int, account: Int)? = nil
    @ObservationIgnored var backupTask: Task<Void, Never>? = nil

    // MARK: motion (MotionKit.swift, docs/swift/MOTION.md)

    /// The rows of a tab rise while this is in the future (set as a tab opens, for 500 ms).
    @ObservationIgnored var riseUntil = Date.distantPast
    var rising: Bool { Date() < riseUntil }
    /// The hero's intro, count-ups, the gauge and the bars play while the tab or view is fresh:
    /// for 1.8 s after a tab, chip or segment is picked. `freshToken` moves each time.
    @ObservationIgnored var freshUntil = Date.distantPast
    var freshToken = 0
    var fresh: Bool { Date() < freshUntil }
    /// The tab colour sweep under way (MOTION 7).
    var sweep: BandSweep? = nil
    /// The confetti falling, if any (CELEBRATE). One at a time.
    var rain: ConfettiRain.Run? = nil
    /// The Session done page, after a session is saved.
    var sessionDone: SessionDone? = nil
    /// Week in review, over everything.
    var reviewOpen = false
    /// A sheet drawn inside a tab that covers the tab bar too (Body's skill sheet).
    var barCovered = false
    /// Track's pages, joined by ">" (TrackPages.swift): "all", "prs", "metric:charge", "workout:<date>:<ts>" …
    var trackPage: String? = nil
    /// stAmp: how far the contour lines' main hill swells with today's Charge (worked out off the main thread).
    var contourAmp = 1.0
    /// Tonight's bedtime advice (bedtimeAdvice), for the note on Train.
    var bedtime: BedtimeAdvice?
    /// Today's Charge and what the score has learned (worked out with the bedtime): the ground
    /// work's band, the day options' note and the bedtime note's last line read them.
    var chargeNow: Double?
    @ObservationIgnored var learned: Readiness.Learned?
    /// This morning's readiness result, for Train's readiness cards (set before chargeNow, which redraws).
    @ObservationIgnored var srNow: Readiness.Result?
    /// Train's session-type pills: the type picked today (nil: the plan's).
    var trainType: String? = nil
    /// Train's own sheets (day options, injury check), over the tab bar.
    var trainSheet: TrainSheet? = nil
    /// Screenshots: Train scrolled to the rows under the session; the log sheet's first ⋯ open.
    var trainScrollDemo = false
    var logMenuDemo = false
    /// Screenshots: a run's form typed in, a stretch session's first stretch done.
    var formDemo = false
    /// Ticks when the launch curtain splits: the launch-in (band, lines, rows, tab bar) plays on it.
    var launchToken = 0
    /// Where a view swipes sideways itself (Track's hero), so the tab swipe leaves it alone.
    @ObservationIgnored var ownSwipe: CGRect? = nil

    enum LogStage: String { case warmup, lifts, cooldown }

    /// Set when the store would not open: the app shows StoreErrorView and writes nothing.
    let storeError: String?
    /// A quiet note when the old app's data could not be brought over this launch (it is tried
    /// again at the next one). Cleared when closed.
    var importNote: String? = nil

    init(launch: Launch) {
        clock = launch.clock
        themeOverride = launch.theme
        let libURL = Bundle.main.url(forResource: "libraries", withExtension: "json")!
        let constURL = Bundle.main.url(forResource: "constants", withExtension: "json")
        content = try! EngineContent(librariesJSON: Data(contentsOf: libURL), constantsJSON: constURL.flatMap { try? Data(contentsOf: $0) })
        // The store. If it will not open (a damaged file, or a later build's model it cannot
        // read), the file is left exactly as it is and the app opens on an error page over an
        // empty store that is not kept, rather than crashing at every launch.
        var opened: ModelContainer? = nil, failure: String? = nil
        do { opened = try DataStore.container(inMemory: launch.inMemory) } catch { failure = String(describing: error) }
        if opened == nil, let mem = try? DataStore.container(inMemory: true) { opened = mem }
        guard let opened else { fatalError("no store at all, not even in memory: \(failure ?? "")") }
        container = opened
        storeError = failure
        let ctx = container.mainContext
        // The switch: the first launch under com.touringgroup.dogfood brings the old app's data
        // over from WebKit's files (read from a copy, never changed), once.
        if failure == nil && !launch.inMemory && !launch.sample { importNote = Self.importOldApp(ctx, today: launch.clock.day.today) }
        #if DEBUG
        if launch.sample, let url = Bundle.main.url(forResource: "backup-sample", withExtension: "json"),
           let file = try? BackupFile(contentsOf: url) {
            // A clean copy of the sample every launch: screenshots start from the same records.
            try? ctx.delete(model: StoredRecord.self)
            try? ctx.delete(model: ImportRun.self)
            try? StoreImporter(context: ctx).importBackup(file, source: "sample")
            // The sample's own score log (scoreLog:<day>, device state the import drops), as the
            // old app's Bulk Import keeps it, so About reads as it does there.
            UserDefaults.standard.removeObject(forKey: Self.scoreLogKey(launch.clock.day.today))
            if let log = file.entries["scoreLog:\(launch.clock.day.today)"]?.array {
                UserDefaults.standard.set(JSONWriter.compact(.array(log)), forKey: Self.scoreLogKey(launch.clock.day.today))
            }
        }
        #endif
        reload()
        // What the first launch carried over from the old app (read before the import ran).
        lastExportMs = UserDefaults.standard.object(forKey: "pm.lastExport") as? Double
        if let s = launch.screen {
            switch s {
            case "log": logOpen = true; logStage = .warmup
            case "loglifts": logOpen = true; logStage = .lifts
            case "trainrows": trainScrollDemo = true
            case "dayopts": trainSheet = .dayOptions(launch.clock.day.today)
            case "injurycheck": trainSheet = .injuryCheck
            case "injurylog": trainSheet = .injuryLog
            case "logother": logDate = Day.shift(launch.clock.day.today, 2); logType = "run"; logOpen = true; logStage = .lifts
            case "logmenu": logOpen = true; logStage = .lifts; logMenuDemo = true
            case "logrun": trainType = "run"; logOpen = true; formDemo = true
            case "logstretch": trainType = "mobility"; logOpen = true; formDemo = true
            case "logcooldown": logOpen = true; logStage = .cooldown
            case "rest": logOpen = true; logStage = .lifts; restDemo = true
            case "settings": tab = .build; settingsOpen = true
            case "backup": tab = .build; settingsOpen = true; settingsPath = ["backup"]
            case "program": tab = .build; buildPage = .program
            case "programmore": tab = .build; buildPage = .program; programMore = true
            case "about": tab = .build; settingsOpen = true; settingsPath = ["about"]
            // Settings › About › Legal, closed and with Privacy policy open (SettingsView reads PMScreen for the fold).
            case "legal", "privacy": tab = .build; settingsOpen = true; settingsPath = ["about", "legal"]
            case "scorelog": tab = .build; settingsOpen = true; settingsPath = ["about", "scorelog"]
            case "weights": tab = .build; settingsOpen = true; settingsPath = ["about", "weights"]
            case "appearance": tab = .build; settingsOpen = true; settingsPath = ["display", "appearance"]
            case "block": tab = .build; buildPage = .block
            case "weight": tab = .build; buildPage = .weight
            // Block with its first week opened (BlockPageView reads PMScreen for the sheet).
            case "blockweek": tab = .build; buildPage = .block
            case "goaledit": tab = .build; buildPage = .goals
            case "runstart": tab = .build; buildPage = .goals
            // Body's skill boards (SkillViews.swift): Strength, Mobility, and Deep Squat's sheet.
            case "strength": tab = .build; buildPage = .skills("exercise")
            case "mobility", "skillsheet", "assessment": tab = .build; buildPage = .skills("mobility")
            case "review", "sharecard": tab = .train; trainWeek = true; reviewOpen = true
            case "allworkouts": tab = .track; trackView = "history"; trackPage = "all"
            // Track's pages (TrackPages.swift): Charge's, the 15 Jun workout and its edit form, Back Squat, Lifts, Blocks.
            case "metric": tab = .track; trackPage = "metric:charge"
            case "workout": tab = .track; trackView = "history"; trackPage = "workout:2026-06-15:"
            case "workoutedit": tab = .track; trackView = "history"; trackPage = "workout:2026-06-15:>edit:2026-06-15:"
            case "lift": tab = .track; trackView = "history"; trackPage = "lift:back squat|Back Squat"
            case "lifts": tab = .track; trackView = "history"; trackPage = "lifts"
            case "blocks": tab = .track; trackView = "history"; trackPage = "blocks"
            case "onboarding": tab = .train
            case "meal": tab = .fuel; sheet = .meal
            case "water": tab = .fuel; fuelChip = 1; sheet = .water
            case "why": tab = .recover; sheet = .why
            case "checkin": tab = .recover; sheet = .checkin(editNight: false)
            case "mind": tab = .recover; sheet = .mind
            case "howto": tab = .train; sheet = .howTo("Back Squat")
            case "trainweek": tab = .train; trainWeek = true
            case "history": tab = .track; trackView = "history"
            case "muscles": tab = .track; trackView = "muscles"
            case "bodyguide": tab = .build; buildPage = .guide
            case "bodymetrics": tab = .build; settingsOpen = true; settingsPath = ["devices", "bodymetrics"]
            case "health": tab = .build; settingsOpen = true; settingsPath = ["devices", "health"]
            case "account": tab = .build; settingsOpen = true; settingsPath = ["backup", "account"]
            // The celebration rain on Train, seeded by the fixed clock as the web's is, held at
            // 600 ms (confetti) and 1,300 ms (confettilate).
            case "confetti", "confettilate":
                tab = .train
                rain = ConfettiRain.Run(seed: launch.clock.now.timeIntervalSince1970 * 1000, theme: theme, frozenMs: s == "confetti" ? 600 : 1300)
            // The Session done page: every set of today's session ticked and saved, as the web shot
            // does with Finish workout.
            case "done":
                tab = .train
                var l = LogSheet(today)
                for i in l.lifts.indices { for j in l.lifts[i].sets.indices { l.lifts[i].sets[j].done = true } }
                let sr = Readings(day: day, records: records, content: content).sr
                write(l.saveRecords(nowMs: day.nowMs, morningScore: sr.available ? sr.shown : nil))
                sessionDone = SessionDone(day: day, records: records, content: content, charge: chargeNow)
            default: tab = Tab(rawValue: s) ?? .train
            }
        }
    }

    /// The old app's localStorage into the store, and the device state the import leaves out
    /// into this app's own (OldAppDevice). A failure is tried again at the next launch; what to
    /// say about it (nil when it worked or there was nothing to do).
    private static func importOldApp(_ ctx: ModelContext, today: String) -> String? {
        let d = UserDefaults.standard
        do {
            try StoreImporter(context: ctx).importFromOldAppOnFirstLaunch(carry: { file in
            for (k, v) in OldAppDevice.carry(file, today: today) {
                switch v {
                case .bool(let b): d.set(b, forKey: k)
                case .double(let n): d.set(n, forKey: k)
                case .string(let t): d.set(t, forKey: k)
                }
            }
            // Personal sync's Files folder, as the old plugin kept it (its key is left in place).
            if d.data(forKey: "pm.sync.folder") == nil, let b = d.data(forKey: "dogfood.sync.folderBookmark") { d.set(b, forKey: "pm.sync.folder") }
            })
            return nil
        } catch {
            ctx.rollback()
            return ImportNote.failed
        }
    }

    /// Picks a tab: the colour sweeps in from its side, the rows rise and the hero plays.
    func switchTab(_ t: Tab) {
        let from: String = settingsOpen ? "settings" : tab.rawValue, prev = tab
        settingsOpen = false; settingsPath = []; buildPage = nil; trackPage = nil; reviewOpen = false
        guard from != t.rawValue else { return }
        sweep = BandSweep(from: prev, to: t, dir: Motion.sweepDirection(from: from, to: t.rawValue), start: Date())
        riseUntil = Date().addingTimeInterval(0.5)
        markFresh()
        tab = t
        let started = sweep?.start
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if self.sweep?.start == started { self.sweep = nil }
        }
    }
    /// Session done comes up half a second after a save (the web's setTimeout(show, 500)).
    func showSessionDone() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(Motion.doneShowMs)))
            self.sessionDone = SessionDone(day: self.day, records: self.records, content: self.content, charge: self.chargeNow)
        }
    }
    func closeSessionDone() { sessionDone = nil }
    /// A chip, segment or view picked inside a tab: its hero plays again.
    func markFresh() { freshUntil = Date().addingTimeInterval(1.8); freshToken += 1 }

    /// celebrate(): the rain over the whole screen, the success buzz and the line, if there is one.
    /// Off with Reduce Motion (the line and the buzz still say it); a second call while one falls
    /// only says its line.
    func celebrate(say: String? = nil) {
        Haptics.play(.success)
        if let say { showToast(say, long: true) }
        guard rain == nil, !UIAccessibility.isReduceMotionEnabled else { return }
        rain = ConfettiRain.Run(seed: Date().timeIntervalSince1970 * 1000, theme: theme)
    }
    /// celebrateOnce(): each milestone once, by a celebrated:<key> record (the web's keys).
    func celebrateOnce(_ key: String, say: String? = nil) {
        let k = Celebration.storageKey(key)
        guard records[k] == nil else { return }
        write([(key: k, value: .string(day.today))])
        celebrate(say: say)
    }

    /// celebrateGoals (Track): a lift goal reached since it was last seen gets the rain and
    /// "Goal reached · Squat 120"; one already reached when first seen is only noted.
    func checkGoals() {
        for g in TrackScreen.goalChecks(day: day, records: records) {
            let sk = "celebrate-state:" + g.id, prev = records.string(sk)
            let st = Celebration.goalStep(prev: prev, done: g.done)
            if st.next != prev { write([(key: sk, value: .string(st.next))]) }
            if st.celebrate { celebrateOnce(g.id, say: "Goal reached \u{00B7} " + g.label) }
        }
    }

    func showToast(_ t: String, undo: (() -> Void)? = nil, long: Bool = false) {
        toast = t; toastUndo = undo
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: undo != nil ? 5_000_000_000 : UInt64((long ? Motion.toastLongMs : Motion.toastMs) * 1_000_000))
            if toast == t { toast = nil; toastUndo = nil }
        }
    }

    /// CFBundleShortVersionString (build).
    var version: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "0") (\(i?["CFBundleVersion"] as? String ?? "0"))"
    }

    /// When this phone last exported a backup (epoch ms). Device state: the import drops
    /// settings:lastExport, so it is kept here.
    var lastExportMs: Double? = UserDefaults.standard.object(forKey: "pm.lastExport") as? Double {
        didSet { UserDefaults.standard.set(lastExportMs, forKey: "pm.lastExport") }
    }

    /// The whole store as an export file the old app (and this one) can import.
    func exportData() -> Data? {
        try? StoreExporter(context: container.mainContext).backupFile(exportedAt: day.nowMs).data()
    }

    /// Restore: imports a backup file over what is here (keys in the file win). What to say.
    /// Everything here first is kept as an undo copy (the web's snapshot "before import"); no copy,
    /// no restore.
    func importBackup(_ url: URL) -> String {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let file: BackupFile
        do { file = try BackupFile(contentsOf: url) } catch { return "That file is not a backup" }
        let before = records
        do {
            try StoreExporter(context: container.mainContext).backupFile().data().write(to: Self.restoreUndoURL, options: .atomic)
        } catch { return "Could not keep a copy of this phone's data, so nothing was restored" }
        canUndoRestore = true
        do {
            let r = try StoreImporter(context: container.mainContext).importBackup(file, source: "file")
            reload()
            noteBackup(Array(Set(before.keys).union(records.keys)), before: before)
            return "Restored \(r.imported) item\(r.imported == 1 ? "" : "s")"
        } catch { container.mainContext.rollback(); reload(); return "That file could not be restored" }
    }

    /// The undo copy the last restore kept (Application Support, this phone only).
    nonisolated static var restoreUndoURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("restore-undo.json")
    }
    /// True while there is a restore to undo.
    var canUndoRestore: Bool = FileManager.default.fileExists(atPath: AppModel.restoreUndoURL.path)

    /// Puts the store back as it was before the last restore, and drops the copy.
    func undoRestore() -> String {
        guard let snap = try? BackupFile(contentsOf: Self.restoreUndoURL) else { canUndoRestore = false; return "Nothing to undo" }
        let w = RestoreUndo.writes(current: records, snapshot: snap)
        if !w.isEmpty { write(w) }
        try? FileManager.default.removeItem(at: Self.restoreUndoURL)
        canUndoRestore = false
        return "Restore undone"
    }

    /// Start fresh: every record deleted.
    func startFresh() {
        let ctx = container.mainContext
        let before = records
        try? ctx.delete(model: StoredRecord.self)
        try? ctx.save()
        // The first-launch import never brings the old app's data back after this, and an undo
        // copy from a restore goes with everything else.
        try? StoreImporter(context: ctx).noteStartFresh()
        try? FileManager.default.removeItem(at: Self.restoreUndoURL)
        canUndoRestore = false
        reload()
        noteBackup(before.keys, before: before)
        // The old app's Clear all data deletes the login with everything else.
        SyncClient.shared.signOut()
    }

    func reload() {
        let recs = (try? StoreExporter(context: container.mainContext).records()) ?? []
        records = RecordBag(recs.map { ($0.key, $0.value) })
        recordsVersion += 1
        Haptics.enabled = records.string("settings:haptics") != "off"
        recordScoreSample()
    }

    // MARK: why the score moved

    /// This launch (recordScoreSample's SCORE_LOAD_ID): a score that only moves across a restart is
    /// a different fault from one that moves while you watch.
    private static let scoreLoadId = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String(Int.random(in: 0..<1_679_616), radix: 36)
    /// Today's score samples (ScoreReadouts), kept on this phone for seven days.
    private(set) var scoreLog: [JSONObject] = []

    private static func scoreLogKey(_ day: String) -> String { "pm.scoreLog.\(day)" }
    private func loadScoreLog() -> [JSONObject] {
        guard let s = UserDefaults.standard.string(forKey: Self.scoreLogKey(day.today)), let v = try? JSONParser.parse(s) else { return [] }
        return v.array?.compactMap(\.object) ?? []
    }
    private func saveScoreLog(_ log: [JSONObject]) {
        scoreLog = log
        let d = UserDefaults.standard
        d.set(JSONWriter.compact(.array(log.map { .object($0) })), forKey: Self.scoreLogKey(day.today))
        let cutoff = Day.shift(day.today, -ScoreReadouts.keepDays)
        for k in d.dictionaryRepresentation().keys where k.hasPrefix("pm.scoreLog.") && String(k.dropFirst(12)) < cutoff { d.removeObject(forKey: k) }
    }

    /// recordScoreSample: today's score is worked out again whenever the records change; a
    /// sample that differs from the last one is kept. Off the main thread: it reads 365 days.
    private func recordScoreSample() {
        let d = day, recs = records, content = content
        Task.detached(priority: .utility) {
            let inp = Readings.inputs(day: d, records: recs, content: content)
            let s = ScoreReadouts.sample(Readiness.compute(asOf: d.today, inp), today: d.today)
            let rd = Readings(day: d, records: recs, content: content)
            let amp = ContourRules.amp(charge: rd.charge?.charge)
            let bed = BedtimeAdvice(day: d, records: recs, sr: rd.sr)
            let ch = rd.sr.available ? (rd.charge?.charge ?? rd.sr.shown) : nil
            let learned = rd.sr.learned
            let srv = rd.sr
            await MainActor.run {
                guard self.day.today == d.today else { return }
                self.learned = learned
                self.srNow = srv
                if self.chargeNow != ch { self.chargeNow = ch }
                if self.contourAmp != amp { self.contourAmp = amp }
                if self.bedtime != bed { self.bedtime = bed }
                if let next = ScoreReadouts.record(self.loadScoreLog(), s, atMs: d.nowMs, load: Self.scoreLoadId) { self.saveScoreLog(next) }
                else { self.scoreLog = self.loadScoreLog() }
            }
        }
    }

    var day: AppDay { clock.day }

    // MARK: models, kept per records version (ModelCache)

    /// Moves each time the records are read back from the store. Observed: a view that finds its
    /// model in the cache still redraws when the records change, because model() reads this.
    private(set) var recordsVersion = 0
    @ObservationIgnored let models = ModelCache()
    /// A tab's model, built once per records version and minute rather than on every redraw.
    func model<T>(_ key: String, _ make: () -> T) -> T {
        models.value(key, version: recordsVersion, stamp: ModelCache.stamp(day), make)
    }
    /// This morning's readiness and Charge, from the records.
    var readings: Readings { model("readings") { Readings(day: day, records: records, content: content) } }
    var trainWeekModel: TrainWeek { model("trainWeek") { TrainWeek(day: day, records: records, content: content) } }
    /// Today's session: the records part kept per records version and minute (it reads the whole
    /// history), this morning's Charge and readiness laid on as they stand.
    var today: Today {
        var t = model("today:\(trainType ?? "")") { Today(day: day, records: records, content: content, sessionType: trainType) }
        t.charge = chargeNow; t.readiness = srNow; t.learned = learned; return t
    }
    /// The day the log sheet is on (nil: today), the kind of session there, and its slot (nil: the
    /// card's own: the first of the kind, else a free slot). Edit on another day, the second session
    /// of a day and the floating button open the sheet on one slot, as the old app's
    /// openBlockEditor(date, slot, block).
    var logDate: String? = nil
    var logType: String? = nil
    var logSlot: String? = nil
    /// The log sheet's day and slot: Train's own Today, or that day's slot (another day gets no
    /// charge or readiness: those are today's).
    var logToday: Today {
        let d = logDate ?? day.today
        if d == day.today && logSlot == nil { return today }
        var t = Today(day: AppDay(today: d, nowMs: day.nowMs, timeZone: day.timeZone), records: records, content: content,
                      sessionType: logType ?? trainType, slot: logSlot)
        t.learned = learned
        if d == day.today { t.charge = chargeNow; t.readiness = srNow }
        return t
    }
    /// The card's Start: the log sheet from the warm-up, on the card's session.
    func openLog() { logStage = .warmup; logDate = nil; logType = nil; logSlot = nil; logOpen = true }
    /// The floating button and the strip (openLogFromAnywhere): today's session of the card's kind,
    /// else any session today, else a free slot.
    func openLogAnySlot() { logStage = .warmup; logDate = nil; logType = nil; logSlot = today.fabSlot; logOpen = true }
    /// One day's one slot (the day options' Edit and Add a session).
    func openLog(date: String, slot: String) {
        logStage = .warmup; logDate = date; logSlot = slot
        logType = records.object("weekplan:\(date):\(slot)")?.string("type")
        logOpen = true
    }
    func openLog(date: String, type: String) { logStage = .warmup; logDate = date; logType = type; logSlot = nil; logOpen = true }
    /// Edit or add a session on a day: Build's plan for the week.
    func openBuildDay(_ date: String) { tab = .build; buildPage = .program }

    /// studio:mode as the old app stored it, unless a launch argument says otherwise.
    var theme: Theme {
        Theme(mode: themeOverride ?? (records.string("studio:mode") == "black" ? .black : .white))
    }

    /// Writes records (nil deletes), then reads the store back. Changes are noted for the account
    /// backup unless they came from the account.
    func write(_ changes: [(key: String, value: JSONValue?)], fromAccount: Bool = false) {
        guard storeError == nil else { return }      // a store that would not open is never written
        let before = records
        let ctx = container.mainContext
        let all = (try? ctx.fetch(FetchDescriptor<StoredRecord>())) ?? []
        var byKey: [String: StoredRecord] = [:]
        for r in all { byKey[r.key] = r }
        var next = (all.map(\.position).max() ?? -1) + 1
        for (key, value) in changes {
            var v = value.map(RecordBag.storedForm)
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
        if !fromAccount { noteBackup(changes.map(\.key), before: before) }
        // Saved sessions to Apple Health; the widget and tonight's reminder from the new records.
        HealthWriter.shared.noteWrites(changes, app: self)
        NativeBridge.refresh(self)
    }
}
