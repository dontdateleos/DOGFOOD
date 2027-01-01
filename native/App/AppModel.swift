import Foundation
import Observation
import os
import SwiftData
import SwiftUI
import UserNotifications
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
    /// Where Recover's bedtime slider is: a drag that starts there moves the time, not the tabs.
    @ObservationIgnored var bedSwipe: CGRect? = nil
    /// Settings over the open tab, and the page stack inside it.
    var settingsOpen = false
    var settingsPath: [String] = []
    /// The Build page open, if any.
    var buildPage: BuildPage? = nil
    /// Plan's tab: 0 Overview, 1 Skills, 2 Body.
    var planTab = 0
    /// A skill page opened from Plan's Skills (back goes to Plan, not Body), and the ladder to open on it.
    var skillFromPlan = false
    /// Goals opened from Program: closing it goes back there.
    var goalsFromProgram = false
    /// Plan's Change goal: Goals opens on the main goal's numbers.
    var goalChange = false
    var skillOpen: String? = nil
    /// Practise on a mobility skill: the stretch log opens with this skill row at the top.
    var stretchSeed: JSONObject? = nil
    /// The mobility test, open over Plan (its one home: Plan › Skills & tests).
    var planAssessing = false
    /// Screenshots: Plan the week opens with More open, scrolled to its buttons.
    var programMore = false
    /// Program opened with its Sport rows open (the screenshot of them).
    var programSport = false
    /// Plan the week opened with When, or What, already open (the screenshot routes).
    var programWhen = false
    var programWhat = false
    /// The sheet over the tab, if any (Add water, Log a meal, See why, the check-in).
    var sheet: AppSheet? = nil
    /// Fuel: the card opened in place ("protein", "carbs", "water"); nil shows all three.
    var fuelOpen: String? = nil
    /// Track's view: trends, history or muscles.
    var trackView = "trends"
    /// The muscle the Body guide opens on, when it was opened from one.
    var guideArea: String? = nil
    /// The day Train is on (nil: today; read it as `shownDay`), and while a day is being swapped,
    /// the days it can trade with (TrainDays.swift).
    var trainDay: String? = nil
    var trainSwap: [String] = []
    /// A short message at the bottom, with Undo when it can be taken back.
    var toast: String? = nil
    var toastUndo: (() -> Void)? = nil
    var clock: Launch.Clock
    /// Account backup: a pass running, what went wrong last, and the first-link question when
    /// both this phone and the account have days (days and sessions on each side).
    var backupBusy = false
    var backupMessage = ""
    /// The last pass could not reach the server: backupMessage is a quiet note, not an error.
    var backupOffline = false
    var cloudAsk: (phone: Int, account: Int)? = nil
    /// The account's backup is sealed with a password this phone has no key for (reset by email):
    /// Account offers Start new backup. Passes wait until it is answered.
    var backupLocked = false
    @ObservationIgnored var backupTask: Task<Void, Never>? = nil
    /// Settings › Phone and watch › Coach (CoachRun.swift): personal sync's bookkeeping (saved through saveCoach),
    /// the account's coach keys (nil until read), a check running, what went wrong last.
    var coach = PersonalSync.State()
    var coachKeys: [CoachKey.Key]? = nil
    var coachBusy = false
    var coachMessage = ""
    /// Not now on Train's card when it shows only the coach's changes (until the next launch).
    var coachCardHidden = false
    @ObservationIgnored var coachSending = false
    @ObservationIgnored var coachTask: Task<Void, Never>? = nil
    @ObservationIgnored var coachDebounce = CoachSync.Debounce()
    @ObservationIgnored var coachLastCheck = 0.0
    /// CI's sample and in-memory runs never talk to the coach.
    @ObservationIgnored var coachOff = false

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
    /// A moment screen (MomentView.swift), and the Session done page that follows a new best.
    var moment: Moment? = nil
    var momentDone: SessionDone? = nil
    /// Week in review, over everything.
    var reviewOpen = false
    /// A sheet drawn inside a tab that covers the tab bar too (Body's skill sheet).
    var barCovered = false
    /// Track's pages, joined by ">" (TrackPages.swift): "all", "prs", "metric:charge", "workout:<date>:<ts>" …
    var trackPage: String? = nil
    /// stAmp: how far the contour lines' main hill swells with today's Charge (worked out off the main thread).
    var contourAmp = 1.0
    /// How far down the phone Train's white has turned to black (the top of its row of numbers), and whether
    /// the page has scrolled so far that the black is under the clock.
    var washTurn: CGFloat = 0.61 * UIScreen.main.bounds.height
    var trainDark = false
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
    /// The day `trainType` was picked on.
    @ObservationIgnored private var typeDay: String? = nil
    /// The injury check card whose sheet is open: answered when the sheet saves.
    var injuryCard: TrainMore.Card? = nil
    /// What the injury just logged replaced, for Undo after its plan question.
    @ObservationIgnored var injuryUndo: [RecordWrite] = []
    /// The machine picked under Train's Cardio pill, for the log sheet to open on.
    var cardioMachine: String? = nil
    /// Train's own sheets (day options, injury check), over the tab bar.
    var trainSheet: TrainSheet? = nil
    /// Train's first screen: the session open to what is in it; the seven days open.
    var trainLead = false
    var trainWeekOpen = false
    /// The tour's step (TourView.swift), the tabs whose one line is still to come, and where the things it points at are.
    var tour: Int? = nil
    var tourTips: [String] = AppModel.tipsLeft
    @ObservationIgnored var tourSpots: [TourSpot: CGRect] = [:]
    /// The tour's numbers are made up: there are none of your own yet.
    var tourExample = false
    /// The flow player, open over Train (FlowPlayerView). `flowDemo` is a screenshot's page: "", "play", "night", "nightplay", "back" (upper back, at night), "backplay" (upper back, morning, playing).
    var flowOpen = false
    var flowDemo: String? = nil
    /// The player is on screen (a screenshot's route waits for it).
    @ObservationIgnored var flowShown = false
    /// Quick log's note, kept while the app is open so closing the sheet loses nothing.
    var quickNote: String = UserDefaults.standard.string(forKey: "train:quickNote") ?? "" {
        didSet { UserDefaults.standard.set(quickNote.isEmpty ? nil : quickNote, forKey: "train:quickNote") }
    }
    /// Screenshots: Train scrolled to the rows under the session; the log sheet's first ⋯ open.
    var trainScrollDemo = false
    var logCardDemo: String? = nil
    var logMenuDemo = false
    /// Screenshots of one set at a time: the set in front logged as the sheet opens.
    var logOneDemo = false
    /// The lifts shown one set at a time (LogOneView.swift) rather than all at once: the last choice, kept
    /// on this phone. A page opened for a picture or a tap check starts from all sets and keeps nothing.
    var logOne: Bool = MotionShots.screen == nil && UserDefaults.standard.string(forKey: "log:view") == "one" {
        didSet { if MotionShots.screen == nil { UserDefaults.standard.set(logOne ? "one" : "all", forKey: "log:view") } }
    }
    var logWheelDemo = false
    /// Screenshots: the whole app at the largest text size it follows (largetext).
    var largeTextDemo = false
    /// Screenshots: a run's form typed in, a stretch session's first stretch done.
    var formDemo = false
    /// Ticks when the launch curtain splits: the launch-in (band, lines, rows, tab bar) plays on it.
    var launchToken = 0
    /// The curtain has opened, been tapped away or (Reduce Motion) faded.
    var launched = false
    /// Train's figure has come in since the app opened (LiveFigure.swift): after that it only breathes.
    var figureArrived = false
    /// Goes up as Train's figure starts to breathe in: the lines behind it swell with it.
    var breaths = 0
    /// Clear sample data was tapped: the question is RootView's.
    var askClear = false
    /// Settings opened straight on a page from Train: Back goes back there.
    var settingsShortcut = false
    /// The first run: Get started was tapped (the first screen gives way to the questions).
    var firstRunStarted = false
    /// The first screen's "Weights in", once tapped (nil: as the phone's region has it).
    var firstRunLb: Bool? = nil
    /// The first screen opened Account: once data arrives, Settings closes and Train shows.
    var firstRunDoor = false
    /// Screenshots: the first screen with its account-or-backup choice open.
    var firstRunHaveDemo = false
    /// A reminder or the widget opened Recover: it shows Charge, today, whatever it showed last.
    var recoverOpens = 0
    /// Counted up to open tonight's bedtime on Recover's first screen (from What would help).
    var recoverTonight = 0
    /// Where a view swipes sideways itself (Track's hero), so the tab swipe leaves it alone.
    @ObservationIgnored var ownSwipe: CGRect? = nil

    enum LogStage: String { case warmup, lifts, cooldown }

    /// Set when the store would not open: the app shows StoreErrorView and writes nothing.
    let storeError: String?
    /// A quiet note when the old app's data could not be brought over this launch (it is tried
    /// again at the next one). Cleared when closed.
    var importNote: String? = nil

    /// Real launches only: CI's sample and in-memory runs skip "Before you start".
    var askDisclaimer = false

    init(launch: Launch) {
        clock = launch.clock
        askDisclaimer = !launch.sample && !launch.inMemory && launch.screen == nil
        themeOverride = launch.theme
        let libURL = Bundle.main.url(forResource: "libraries", withExtension: "json")!
        let constURL = Bundle.main.url(forResource: "constants", withExtension: "json")
        content = try! EngineContent(librariesJSON: Data(contentsOf: libURL), constantsJSON: constURL.flatMap { try? Data(contentsOf: $0) },
                                     exercisesJSON: Bundle.main.url(forResource: "exercises", withExtension: "json").flatMap { try? Data(contentsOf: $0) })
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
        // Not while sample data is on: the old app's history is never mixed into the made-up one.
        if failure == nil && !launch.inMemory && !launch.sample && !Self.sampleStored(ctx) { importNote = Self.importOldApp(ctx, today: launch.clock.day.today) }
        // Long after that import worked, the old app's own files go: they still hold its old login.
        if failure == nil && !launch.inMemory && !launch.sample && StoreImporter(context: ctx).oldAppFilesDue() { Self.removeOldAppFiles() }
        Self.tidyFiles()
        canUndoRestore = FileManager.default.fileExists(atPath: Self.restoreUndoURL.path)
        #if DEBUG
        if launch.sample, let url = Bundle.main.url(forResource: "backup-sample", withExtension: "json"),
           let file = try? BackupFile(contentsOf: url) {
            // A clean copy of the sample every launch: screenshots start from the same records.
            try? ctx.delete(model: StoredRecord.self)
            try? ctx.delete(model: ImportRun.self)
            try? StoreImporter(context: ctx).importBackup(file, source: "sample")
        }
        #endif
        Self.dropCutDeviceState()
        coachOff = launch.sample || launch.inMemory
        coach = SyncClient.shared.coachState
        registerTabs()
        reload()
        startClock()
        // What the first launch carried over from the old app (read before the import ran).
        lastExportMs = UserDefaults.standard.object(forKey: "pm.lastExport") as? Double
        // -PMStore YES: the App Store pictures' ordinary week, on any screen (names starting with store).
        if launch.sample, launch.screen != nil, UserDefaults.standard.bool(forKey: "PMStore") { write(StoreDemo.writes(records: records, day: day), quiet: true) }
        // -PMLarge YES: any screen at the largest text size the app follows (the job's names ending in xl).
        largeTextDemo = launch.screen != nil && UserDefaults.standard.bool(forKey: "PMLarge")
        if let s = launch.screen {
            switch s {
            case "log": logOpen = true; logStage = .warmup
            // The lift card with its line saying where today's weight came from.
            case "loglifts", "logwhy": logOpen = true; logStage = .lifts
            // Train's card open, its first lift open with its why line (trainback: none open).
            case "trainwhy": tab = .train; trainLead = true
            // Back after 24 days off: the sample without its last lifting sessions (made-up data).
            case "welcomeback": tab = .train; write(WelcomeBack.demo(Today(day: day, records: records, content: content, sessionType: "strength")), quiet: true)
            case "trainrows": trainScrollDemo = true
            // The contour lines on (the sample has them off).
            case "trainlines", "trainback", "trainbackmore", "tracklines", "buildlines":
                tab = s == "trainlines" || s.hasPrefix("trainback") ? .train : s == "tracklines" ? .track : .build
                trainLead = s.hasPrefix("trainback")
                write([(key: "studio:contours", value: .string("on"))], quiet: true)
                // Six lifts: the open card grows with them.
                if s == "trainbackmore" {
                    for n in ["Pull-up", "Plank"] {
                        if let o = CardEdit.apply(.add(n), lift: 0, name: "", to: liftToday, nowMs: day.nowMs) { write(o.writes, quiet: true) }
                    }
                }
            // A lift with every set in, and the whole session's card.
            case "logafter", "logsession": logOpen = true; logStage = .lifts; logCardDemo = s
            // One set at a time: a weight, a hold, resting, the next lift, every set in (made-up sessions, AppCore LogOneDemo).
            case "logone", "logonehold", "logonerest", "logonenext", "logonedone":
                write(LogOneDemo.writes(s, day: day, records: records, content: content), quiet: true)
                logOneDemo = s == "logonerest" || s == "logonenext"
                logOne = true; logOpen = true; logStage = .lifts
            case "dayopts": trainSheet = .dayOptions(launch.clock.day.today)
            case "injurycheck": trainSheet = .injuryCheck
            case "injurylog": trainSheet = .injuryLog
            // A full day (8 lifts, 26 sets): everything still inside the screen; and the reps wheel on it.
            case "loglong", "logreps", "logweight", "logtype":
                let names = ["Lat Pulldown", "Barbell Row", "Seated Cable Row", "Face Pull", "Reverse Fly", "Bicep Curl", "Hammer Curl", "Hanging Leg Raise"]
                let ex: [JSONValue] = names.enumerated().map { i, n in
                    .object(JSONObject([("name", .string(n)), ("sets", .number(Double(i % 4 == 0 ? 4 : 3))), ("repLow", .number(Double(8))), ("repHigh", .number(Double(12))), ("coachKg", .number(Double(61)))]))
                }
                let block = JSONObject([("type", .string("strength")), ("details", .object(JSONObject([("workoutTag", .string("pull")), ("exercises", .array(ex))])))])
                write([(key: "weekplan:\(day.today):am", value: .object(block)), (key: "logdraft:\(day.today):am", value: nil)], quiet: true)
                logWheelDemo = s != "loglong"; logOpen = true; logStage = .lifts
            case "quicklog": quickNote = QuickLog.demo; trainSheet = .quickLog
            case "flow", "flowplay", "flownight", "flownightplay", "flowback", "flowbackplay": tab = .train; flowDemo = String(s.dropFirst(4))
                // Opened once Train is on screen: a cover asked for at the very start is sometimes not shown.
                // Asked again until the player says it is on screen.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(900))
                    for _ in 0..<3 where !flowShown {
                        flowOpen = true
                        // A slow Mac takes a while to show it: closing too early is what kept it shut.
                        for _ in 0..<30 where !flowShown { try? await Task.sleep(for: .milliseconds(100)) }
                        if !flowShown { flowOpen = false; try? await Task.sleep(for: .milliseconds(300)) }
                    }
                }
            case "logother": logDate = Day.shift(launch.clock.day.today, 2); logType = "run"; logOpen = true; logStage = .lifts
            case "logmenu": logOpen = true; logStage = .lifts; logMenuDemo = true
            case "logrun": trainType = "run"; logOpen = true; formDemo = true
            // The colour half way across, Train to Fuel, held (BandSweepLayer.heldMs).
            case "sweep": tab = .fuel; sweep = BandSweep(from: .train, to: .fuel, dir: 1, start: Date())
            // The Cardio pill with its machines, the stair climber's form, and Progress › Cardio (made-up sessions).
            case "traincardio": trainType = "run"
            case "logcardio": write(CardioDemo.writes(day: day), quiet: true); trainType = "cardio"; cardioMachine = "stairs"; logOpen = true
            case "cardio": write(CardioDemo.writes(day: day), quiet: true); tab = .track; trackPage = "cardio"
            case "logstretch": trainType = "mobility"; logOpen = true; formDemo = true
            case "logcooldown": logOpen = true; logStage = .cooldown
            case "rest": logOpen = true; logStage = .lifts; restDemo = true
            case "settings", "settingsfoot": tab = .build; settingsOpen = true
            // The locked paywall over Train, as after the trial (SubStore shuts the gate for it; made-up prices).
            case "paywall": tab = .train
            case "backup", "setdata": tab = .build; settingsOpen = true; settingsPath = ["backup"]
            // Settings' other pages (the front's five rows): You, Phone and watch, Look, Account.
            case "setyou": tab = .build; settingsOpen = true; settingsPath = ["bodymetrics"]
            case "setphone": tab = .build; settingsOpen = true; settingsPath = ["devices"]
            case "setlook": tab = .build; settingsOpen = true; settingsPath = ["display"]
            case "setaccount": tab = .build; settingsOpen = true; settingsPath = ["about"]
            case "program": tab = .build; buildPage = .program
            // Plan's second group, on made-up records (AppCore PlanDemo): a length for each day and a
            // locked day on Program, a replan held to be read, a half marathon 47 days off (the
            // countdown, and the goal page's long run) and one run yesterday (the question).
            case "daylengths": write(PlanDemo.lengths(day: day, records: records, content: content), quiet: true); tab = .build; buildPage = .program
            case "lockedday": write(PlanDemo.locked(day: day, records: records, content: content), quiet: true); tab = .build; buildPage = .program
            case "replanpreview":
                let demo = PlanDemo.replan(day: day, records: records, content: content)
                write(demo.now, quiet: true); tab = .build
                offerReplan(demo.held, host: .plan)
            case "racecountdown": write(PlanDemo.runner(raceIn: 47, day: day, records: records, content: content), quiet: true); tab = .build
            case "longrun": write(PlanDemo.runner(raceIn: 47, day: day, records: records, content: content), quiet: true); tab = .build; buildPage = .goal
            case "afterrace": write(PlanDemo.runner(raceIn: -1, day: day, records: records, content: content), quiet: true); tab = .build
            case "programmore": tab = .build; buildPage = .program; programMore = true
            case "homebar":
                var o = records.object("settings:trainingSetup") ?? JSONObject()
                o["bodyweightAll"] = .bool(true); o["pullupBar"] = .bool(true)
                write([("settings:trainingSetup", .object(o))], quiet: true); tab = .build; buildPage = .program; programWhen = true
            case "homedays": write(PlanDemo.sport(day: day, records: records, content: content), quiet: true); tab = .build; buildPage = .program; programWhen = true
            case "programwhat": tab = .build; buildPage = .program; programWhat = true
            case "sportdays": write(PlanDemo.sport(day: day, records: records, content: content), quiet: true); tab = .build; buildPage = .program; programSport = true
            case "about": tab = .build; settingsOpen = true; settingsPath = ["about"]
            // Settings › Account › Legal, closed and with Privacy policy open (SettingsView reads PMScreen for the fold).
            case "legal", "privacy": tab = .build; settingsOpen = true; settingsPath = ["about", "legal"]
            case "appearance": tab = .build; settingsOpen = true; settingsPath = ["display", "appearance"]
            case "block": tab = .build; buildPage = .block
            case "weight": tab = .build; trackPage = "metric:weight"
            // Block with its first week open (BlockPageView reads PMScreen).
            case "blockweek": tab = .build; buildPage = .block
            case "goaledit", "goalwant": tab = .build; buildPage = .goals
            // A running goal with a race day: a half marathon 47 days off.
            case "goalrun": write(PlanDemo.runner(raceIn: 47, day: day, records: records, content: content), quiet: true); tab = .build; buildPage = .goals
            case "runstart": tab = .build; buildPage = .goals
            // Body's skill boards (SkillViews.swift): Strength, Mobility, and Deep Squat's page, closed and with every level open.
            case "strength": tab = .build; buildPage = .skills("exercise")
            case "skillsheet", "skilllevels": write(SkillDemo.writes(day: day), quiet: true); tab = .build; buildPage = .skills("mobility")
            case "mobility": tab = .build; buildPage = .skills("mobility")
            case "assessment": tab = .build; planAssessing = true
            case "review", "sharecard": tab = .train; reviewOpen = true
            case "allworkouts": tab = .train; trackPage = "all"
            // Track's pages (TrackPages.swift): Charge's, the 15 Jun workout and its Edit (the log sheet on it), Back Squat, Lifts, Blocks.
            case "metric": tab = .track; trackPage = "metric:charge"
            case "metricweight": tab = .track; trackPage = "metric:weight"
            // The Weight page at its chart, and with a day tapped (three months of made-up weigh-ins);
            // Progress › Running (eight weeks of made-up runs with heart rate).
            case "weightchart", "weighttap":
                let demo = ProgressDemo.weighIns(day: day), keep = Set(demo.map { $0.key })
                let gone: [RecordWrite] = records.keys(prefix: "bodymetrics:").filter { !keep.contains($0) }.map { (key: $0, value: nil) }
                write(gone + demo, quiet: true); tab = .track; trackPage = "metric:weight"
            case "running": write(ProgressDemo.runs(day: day), quiet: true); tab = .track; trackPage = "running"
            case "workout": tab = .train; trackPage = "workout:2026-06-15:"
            case "workoutedit":
                tab = .train; trackPage = "workout:2026-06-15:"
                if let f = WorkoutPage.find(records, date: "2026-06-15", timestamp: nil) { openLog(editing: f.key) }
            case "lift": tab = .train; trackPage = "lift:back squat|Back Squat"
            case "lifts": tab = .train; trackPage = "lifts"
            case "blocks": tab = .train; trackPage = "blocks"
            case "onboarding": tab = .train
            case "firsthave": tab = .train; firstRunHaveDemo = true
            // The tour's three steps on a first week just built; a tab's one line.
            case "tourone", "tourtwo", "tourthree", "dayone", "newfuel", "newrecover", "newplan", "newprogress":
                tab = s == "newfuel" ? .fuel : s == "newrecover" ? .recover : s == "newplan" ? .build : s == "newprogress" ? .track : .train; write(Onboarding.demo.build(day: day, records: records, content: content).writes, quiet: true)
                if s.hasPrefix("tour") { tour = s == "tourone" ? 0 : s == "tourtwo" ? 1 : 2 }
            case "tipfuel", "tiprecover", "tipplan", "tipprogress":
                tab = s == "tipfuel" ? .fuel : s == "tiprecover" ? .recover : s == "tipplan" ? .build : .track; tourTips = [tab.rawValue]
            case "firstgoal", "firstplace", "firstdone": tab = .train; firstRunStarted = true
            // Try with sample data, loaded as the first run's link does (launched with -PMInMemory).
            case "sampledemo": loadSample()
            case "meal", "mealfood", "mealpick": tab = .fuel; sheet = .meal
            // Fuel with made-up Apple Health food, a long warm run and usual meals (AppCore FuelDemo).
            case "fuelplus", "hydration", "mealplus":
                tab = .fuel; fuelOpen = s == "hydration" ? "water" : nil
                write(FuelDemo.writes(records: records, day: day), quiet: true)
                if s == "mealplus" { sheet = .meal }
            case "planweek": tab = .build; sheet = .planWeek
            case "water": tab = .fuel; sheet = .water
            // Fuel with Protein opened in place (the same made-up day as fuelplus).
            case "fuelprotein": tab = .fuel; fuelOpen = "protein"; write(FuelDemo.writes(records: records, day: day), quiet: true)
            case "mealtype", "mealmatch", "mealscan": tab = .fuel; sheet = .meal
            case "mealday": tab = .fuel; sheet = .mealOn(Day.shift(day.today, -1))
            case "fueltargets": tab = .fuel; sheet = .targets
            case "recovermore": tab = .recover
            // Sleep with last night as one bar (made-up bed and wake times, AppCore RecoverDemo); its week.
            case "recoversleep": tab = .recover; write(RecoverDemo.night(records: records, day: day), quiet: true)
            case "sleepweek": tab = .recover; write(RecoverDemo.shortWeek(records: records, day: day), quiet: true)
            // A nap after a short night: the Nap row on Charge, and See why with the nap and a run.
            case "recovernap": tab = .recover; write(RecoverDemo.nap(records: records, day: day), quiet: true)
            case "napwhy": tab = .recover; write(RecoverDemo.napAndRun(records: records, day: day), quiet: true); sheet = .why
            // Recover at the largest text size the app follows (RootType in Theme.swift).
            case "largetext": tab = .recover; largeTextDemo = true
            // The Charge page; How Charge works open on it (whyhow); before there is a Charge (whynew).
            case "why", "whyhow": tab = .recover; sheet = .why
            // Recover and Fuel scrolled to their rows: all closed, last night open, Today open (the views read PMScreen);
            // and as someone with nothing logged finds them.
            case "recoverrows", "recoverlast": tab = .recover; write(RecoverDemo.night(records: records, day: day), quiet: true)
            case "fuelrows": tab = .fuel; write(FuelDemo.writes(records: records, day: day), quiet: true)
            case "newrecoverrows", "newfuelrows", "whynew":
                let old: [RecordWrite] = PageRow.emptied(records)
                write(old, quiet: true)
                write(Onboarding.demo.build(day: day, records: records, content: content).writes, quiet: true)
                tab = s == "newfuelrows" ? .fuel : .recover
                if s == "whynew" { sheet = .why }
            // Recover › Sleep › Flying soon?: the sheet with London typed in; then a plan running (made-up, RecoverDemo).
            case "flightsheet": tab = .recover; write(RecoverDemo.night(records: records, day: day), quiet: true); sheet = .flight
            case "flightplan": tab = .recover; write(RecoverDemo.flight(records: records, day: day), quiet: true)
            case "checkin": tab = .recover; sheet = .checkin(editNight: false)
            case "howto", "howtosetup", "howtofault", "howtofront": tab = .train; sheet = .howTo("Back Squat")
            case "howtomore": tab = .train; sheet = .howTo("Machine Row")
            case "addlift", "addliftfind": logOpen = true; logStage = .lifts
            // Train on Friday's run, asked which day to swap it with, on a rest day, with Add open, on Monday's done
            // session; then the week page (on Progress).
            case "trainday", "trainswap", "trainrest", "weekdone":
                tab = .train
                let d = day.weekDates[s == "weekdone" ? 0 : s == "trainrest" ? 3 : 4]
                trainDay = d; trainLead = true
                if s == "trainswap" { trainSwap = TrainMore.swapDays(d, day: day, records: records, content: content) }
            case "trainadd", "trainmore": tab = .train; trainSheet = .add
            // Monday's session missed; Not feeling 100%, and Train once the plan has eased.
            case "trainmissed": tab = .train; write(EaseDemo.missed(records: records, day: day), quiet: true)
            case "trainease": tab = .train; trainSheet = .ease
            case "trainresting": tab = .train; write(EaseOff.plan(.unwell, days: 4, day: day, records: records, content: content).writes, quiet: true)
            // No gym for a few days: the sheet, Train while it lasts; a run on a hot day; a Hevy file read.
            case "nogym", "nogymbar": tab = .train; trainSheet = .noGym
            case "trainnogym": tab = .train; write(NoGym.plan(.nothing, last: Day.shift(day.today, 5), day: day, records: records, content: content).outcome.writes, quiet: true)
            case "hotrun": tab = .train; write(HotRun.demoWrites(day: day, records: records), quiet: true)
            case "bringhistory", "bringlist": tab = .build; settingsOpen = true; settingsPath = ["backup", "bringhistory"]
            // The import brought in already, so the page offers to take it out.
            case "broughtin":
                if let h = try? HistoryImport(HistoryImport.demo(day: day), day: day, records: records, content: content) { write(h.save(day: day, records: records, content: content).writes, quiet: true) }
                tab = .build; settingsOpen = true; settingsPath = ["backup", "bringhistory"]
            // A race too soon to build to; the week of one; no night from the watch.
            case "racesoon": write(PlanDemo.runner(raceIn: 18, day: day, records: records, content: content) + PlanDemo.shortRuns(day: day), quiet: true); tab = .build
            case "raceweek": write(PlanDemo.runner(raceIn: 4, day: day, records: records, content: content), quiet: true); tab = .train
            case "recovernonight": write(RecoverDemo.noNight(records: records, day: day), quiet: true); tab = .recover
            case "trainweek": tab = .track; trackPage = "week"
            case "fuelweek": tab = .fuel
            case "recoverweek": tab = .recover
            case "history", "historymore": tab = .track; trackPage = "week"
            case "trendsmore": tab = .track
            case "muscles": tab = .track; trackView = "muscles"
            // A made-up usual week: the body, its back, one muscle on target, the one most behind, the whole list; then nobody yet.
            case "musclesbody", "musclesback", "musclesopen", "musclesshort", "musclesall":
                write(MusclesDemo.writes(records: records, day: day), quiet: true); tab = .track; trackView = "muscles"
            case "musclesnew": write(MusclesDemo.none(records: records), quiet: true); tab = .track; trackView = "muscles"
            case "bodyguide": tab = .build; buildPage = .guide
            // Plan's Skills tab and its Body tab.
            case "planmid": tab = .build; planTab = 1
            case "planlow": tab = .build; planTab = 2
            // Plan with the sample's main goal reached (Back Squat 120 at 122.5): the finish line,
            // with the rain held at 900 ms over it.
            case "goalreached":
                tab = .build
                rain = ConfettiRain.Run(seed: launch.clock.now.timeIntervalSince1970 * 1000, theme: theme, frozenMs: 900)
            // Settings › Phone and watch › Notifications: Workout reminders and Low Charge mornings.
            case "notifications": tab = .build; settingsOpen = true; settingsPath = ["notifications"]
            // Train's watch card and test-due card (made-up records, AppCore TrainDemo), scrolled to
            // the rows; the log sheet's lifts with last time on each set.
            case "watchmatch": tab = .train; trainScrollDemo = true; write(TrainDemo.watch(records: records, day: day), quiet: true)
            case "testdue": tab = .train; trainScrollDemo = true; write(TrainDemo.testDue(records: records, day: day), quiet: true)
            case "lasttime": logOpen = true; logStage = .lifts
            case "bodymetrics": tab = .build; settingsOpen = true; settingsPath = ["bodymetrics"]
            case "health": tab = .build; settingsOpen = true; settingsPath = ["devices", "health"]
            // Settings › Phone and watch › Your normal: Follow my cycle on, with made-up cycles (AppCore RecoverDemo).
            case "cyclesetting":
                tab = .build; settingsOpen = true; settingsPath = ["devices", "cycle"]
                write(RecoverDemo.cycle(records: records, day: day), quiet: true)
            case "account": tab = .build; settingsOpen = true; settingsPath = ["about", "account"]
            case "coach": tab = .build; settingsOpen = true; settingsPath = ["coach"]
            // The celebration rain on Train, seeded by the fixed clock as the web's is, held at
            // 600 ms (confetti) and 1,300 ms (confettilate).
            case "confetti", "confettilate":
                tab = .train
                rain = ConfettiRain.Run(seed: launch.clock.now.timeIntervalSince1970 * 1000, theme: theme, frozenMs: s == "confetti" ? 600 : 1300)
            // The Session done page: every set of today's session ticked and saved, as the web shot
            // does with Finish workout.
            case "done", "sharebest":
                if s == "sharebest" { write(MomentDemo.best(records: records, day: day), quiet: true) }
                tab = .train
                var l = LogSheet(today)
                for i in l.lifts.indices { for j in l.lifts[i].sets.indices { l.lifts[i].sets[j].done = true } }
                let sr = Readings(day: day, records: records, content: content).sr
                write(l.saveRecords(nowMs: day.nowMs, morningScore: sr.available ? sr.shown : nil))
                sessionDone = SessionDone(day: day, records: records, content: content, charge: chargeNow)
            // The moment screens, from the sample's own numbers (the best is a heavier squat today).
            case "momentbest":
                tab = .train
                write(MomentDemo.best(records: records, day: day), quiet: true)
                momentDone = SessionDone(day: day, records: records, content: content, charge: chargeNow)
                moment = Moment(bestIn: records, content: content, day: day)
            case "momentfuel":
                tab = .fuel
                write(MomentDemo.fuel(day: day, target: FuelScreen(day: day, records: records, content: content).targets), quiet: true)
                moment = Moment(fuel: FuelScreen(day: MomentDemo.evening(day), records: records, content: content))
            // Train's first screen: a man's figure, a woman's, and before that has been answered.
            case "front", "frontwoman", "frontask", "frontlive", "frontarrive":
                tab = .train
                write([(FrontPage.bodyKey, s == "frontask" ? nil : .string(s == "front" || s == "frontarrive" ? "male" : "female")), ("studio:contours", nil)], quiet: true)
            case "momentsleep": tab = .recover; moment = Moment(sleep: RecoverScreen(day: day, records: records, content: content))
            default: if !openSectionsShot(s) { tab = Tab(rawValue: s) ?? .train }
            }
        }
    }

    /// Device state of features that were cut (CUTS.md, December trims), cleared once: personal
    /// sync's Files folder, a meditation timer's run and its bell, the score readouts' samples.
    /// Records are not touched, and neither is the account's session (the Keychain's
    /// cloud-session, which account backup uses). Personal sync's bookkeeping (pm.sync.state)
    /// is kept: personal sync came back (Settings › Phone and watch › Coach, 2026-12-20).
    private static func dropCutDeviceState() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "pm.cutTrim1") else { return }
        for k in ["pm.sync.folder", "pm.mindRun"] { d.removeObject(forKey: k) }
        for k in d.dictionaryRepresentation().keys where k.hasPrefix("pm.scoreLog.") { d.removeObject(forKey: k) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["mind"])
        d.set(true, forKey: "pm.cutTrim1")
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
            })
            return nil
        } catch {
            ctx.rollback()
            return ImportNote.failed
        }
    }

    /// The old app's own storage (WebKit's files and their logs): its records and its old login, removed for good.
    private static func removeOldAppFiles() {
        guard let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else { return }
        for u in StoreImporter.oldAppLeftovers(library: lib) { try? FileManager.default.removeItem(at: u) }
    }

    /// Plain copies of the data that have outstayed their use: a restore's undo copy after a week, and any
    /// backup the share sheet left in the temporary folder (the app was closed while it was up).
    private static func tidyFiles() {
        let fm = FileManager.default
        let undo = restoreUndoURL
        if fm.fileExists(atPath: undo.path) {
            let at = (try? fm.attributesOfItem(atPath: undo.path))?[.modificationDate] as? Date
            if RestoreUndo.expired(writtenAt: at, now: Date()) { try? fm.removeItem(at: undo) }
        }
        let tmp = fm.temporaryDirectory
        for name in (try? fm.contentsOfDirectory(atPath: tmp.path)) ?? [] where RestoreUndo.isExportLeftover(name) {
            try? fm.removeItem(at: tmp.appendingPathComponent(name))
        }
    }

    /// Picks a tab: the colour sweeps in from its side, the rows rise and the hero plays.
    /// `landed`: a swipe brought the page in under the finger, already drawn, so none of that plays
    /// on it, nor on a chip picked in the next 2.2 s (the web's __noIntroUntil).
    func switchTab(_ t: Tab, landed: Bool = false) {
        // A tab that is switched off (a reminder's or the widget's link) opens Train instead.
        let t = tabs.contains(t) ? t : .train
        let from: String = settingsOpen ? "settings" : tab.rawValue, prev = tab
        settingsOpen = false; settingsPath = []; buildPage = nil; trackPage = nil; reviewOpen = false
        guard from != t.rawValue else { return }
        if landed {
            sweep = nil; riseUntil = .distantPast; freshUntil = .distantPast
            noIntroUntil = Date().addingTimeInterval(2.2)
            tab = t
            return
        }
        noIntroUntil = .distantPast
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
    /// `saved`: the training record just written, so the page is about that session.
    func showSessionDone(_ saved: String? = nil) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(Motion.doneShowMs)))
            let done = SessionDone(day: self.day, records: self.records, content: self.content, charge: self.chargeNow, saved: saved)
            // A new best in the session just saved has its own screen first.
            if let done, let best = Moment(bestIn: self.records, content: self.content, day: self.day, saved: saved) { self.momentDone = done; self.moment = best }
            else { self.sessionDone = done }
        }
    }
    func closeSessionDone() { sessionDone = nil }
    /// A chip, segment or view picked inside a tab: its hero plays again.
    func markFresh() {
        guard Date() >= noIntroUntil else { return }
        freshUntil = Date().addingTimeInterval(1.8); freshToken += 1
    }
    /// Until when a swiped-in tab plays no intro (switchTab(landed:)).
    @ObservationIgnored var noIntroUntil = Date.distantPast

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
            if st.next != prev { write([(key: sk, value: .string(st.next))], quiet: true) }
            if st.celebrate { celebrateOnce(g.id, say: "Goal reached \u{00B7} " + g.label) }
        }
    }

    /// Plan's main goal reached: the rain once per goal (celebrated:<key>), and not again for a
    /// lift goal Progress already rained on (its own key), nor for one reached weeks ago.
    func celebrateFinish(_ f: PlanBoard.Finish, title: String) {
        let k = Celebration.storageKey(f.key)
        guard records[k] == nil else { return }
        if !f.celebrate || f.alsoKey.map({ records[Celebration.storageKey($0)] != nil }) == true {
            write([(key: k, value: .string(day.today))], quiet: true)
            return
        }
        celebrateOnce(f.key, say: "Goal reached \u{00B7} " + title)
        if let a = f.alsoKey { write([(key: Celebration.storageKey(a), value: .string(day.today))], quiet: true) }
    }

    /// How long a toast stays: 5 s with Undo (10 s under VoiceOver), else the toast's own time.
    static func toastMs(undo: Bool, long: Bool) -> Double {
        if undo { return UIAccessibility.isVoiceOverRunning ? 10_000 : 5_000 }
        return long ? Motion.toastLongMs : Motion.toastMs
    }
    /// The time an Undo pill on a sheet stays (4 s, 10 s under VoiceOver).
    static var undoSeconds: Double { UIAccessibility.isVoiceOverRunning ? 10 : 4 }

    /// Counts toasts, so the timer of an earlier one (even with the same words) never clears a later one.
    @ObservationIgnored private var toastSerial = 0
    func showToast(_ t: String, undo: (() -> Void)? = nil, long: Bool = false) {
        toast = t; toastUndo = undo
        toastSerial += 1
        let mine = toastSerial
        // VoiceOver says it, and an Undo stays twice as long while VoiceOver is on.
        AccessibilityNotification.Announcement(t).post()
        let ms: Double = Self.toastMs(undo: undo != nil, long: long)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(ms * 1_000_000))
            if toastSerial == mine { toast = nil; toastUndo = nil }
        }
    }

    /// A goals or skills save: the goals written and said in one line. When they ask for another
    /// week, the days ahead are not written: the replan is shown first (ReplanPreviewView, on the
    /// page named by `host`) and written only if taken. True when a replan was offered.
    @discardableResult
    func saveGoals(_ r: GoalSave.Saved, host: ReplanOffer.Host = .plan, after: (() -> Void)? = nil) -> Bool {
        write(r.goalWrites)
        let first = r.toasts.first ?? "Goals saved"
        if r.rebuilt > 0, !r.planWrites.isEmpty, offerReplan(r.planWrites, host: host, after: after) {
            showToast(first)
            return true
        }
        if r.result.contains("target") { showToast(r.result, long: true) }     // "2 targets set from your recent training."
        else { showToast(first) }
        return false
    }

    /// A replan held until it has been read: what it would change, and who shows it.
    var replanOffer: ReplanOffer? = nil

    /// False, with nothing held or written, when the replan would leave every day as it is.
    @discardableResult
    func offerReplan(_ writes: [(key: String, value: JSONValue?)], host: ReplanOffer.Host, use: (() -> Void)? = nil, after: (() -> Void)? = nil) -> Bool {
        let preview = ReplanPreview(day: day, records: records, writes: writes)
        guard preview.changed > 0 else { return false }
        replanOffer = ReplanOffer(host: host, preview: preview, writes: writes, use: use, after: after)
        return true
    }

    /// "Use this week" writes what was shown, with Undo; "Keep what I have" drops it.
    func settleReplan(use: Bool) {
        guard let o = replanOffer else { return }
        replanOffer = nil
        if use, let own = o.use { own() }
        else if use {
            let before: [(key: String, value: JSONValue?)] = o.writes.map { (key: $0.key, value: records[$0.key]) }
            write(o.writes)
            let n = o.preview.changed
            showToast(n == 1 ? "1 day replanned" : "\(n) days replanned", undo: { [weak self] in
                self?.write(before); self?.showToast("Put back as it was")
            }, long: true)
        } else { showToast("Your week stays as it was") }
        if let a = o.after {
            Task { @MainActor in try? await Task.sleep(for: .milliseconds(450)); a() }
        }
    }

    /// About's line: "2026.11.30 · build 412".
    var versionLine: String {
        let i = Bundle.main.infoDictionary
        return SettingsScreen.versionLine(short: i?["CFBundleShortVersionString"] as? String ?? "0", build: i?["CFBundleVersion"] as? String ?? "0")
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
        // A file far bigger than any backup is not read at all.
        if RestoreUndo.refuses(bytes: (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize) { return RestoreUndo.tooBig }
        let file: BackupFile
        do { file = try BackupFile(contentsOf: url) } catch { return "That file is not a backup" }
        let before = records
        guard keepUndoCopy() else { return "Could not keep a copy of this phone's data, so nothing was restored" }
        do {
            let r = try StoreImporter(context: container.mainContext).importBackup(file, source: "file")
            reload()
            noteBackup(Array(Set(before.keys).union(records.keys)), before: before)
            restoreDone()
            afterReplace()
            return "Restored \(r.imported) item\(r.imported == 1 ? "" : "s")"
        } catch let refused as RestoreRefused {
            // Refused for a reason it can say (a file saved in sample mode): its own words.
            container.mainContext.rollback(); reload(); return refused.reason
        } catch { container.mainContext.rollback(); reload(); return "That file could not be restored" }
    }

    /// Everything here as the undo copy (Restore, Replace this phone with my account). false: no copy.
    func keepUndoCopy() -> Bool {
        // Readable only while the phone is unlocked, and never part of an iCloud or computer backup.
        do { try StoreExporter(context: container.mainContext).backupFile().data().write(to: Self.restoreUndoURL, options: [.atomic, .completeFileProtection]) }
        catch { return false }
        var copy = Self.restoreUndoURL
        var keep = URLResourceValues()
        keep.isExcludedFromBackup = true
        try? copy.setResourceValues(keep)
        canUndoRestore = true
        return true
    }

    /// The backup pass of this opening (afterBackupPass).
    @ObservationIgnored var openPassBegun = false
    @ObservationIgnored var openPassDone = false
    /// When the last restore was done (ms), and the account that replaced this phone's records, if that was it.
    static let restoreDoneKey = "pm.restoreDoneAt", replacedByKey = "pm.restoreWasAccount"
    /// The restore is through: whatever is written from now on is newer than it.
    func restoreDone(account: String? = nil) {
        UserDefaults.standard.set(Date().timeIntervalSince1970 * 1000, forKey: Self.restoreDoneKey)
        UserDefaults.standard.set(account, forKey: Self.replacedByKey)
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
        // Logged or changed since the restore: it stays. (The restore's own writes carry its time.)
        let at = UserDefaults.standard.double(forKey: Self.restoreDoneKey), ts = SyncClient.shared.backup.ts
        let w = RestoreUndo.writes(current: records, snapshot: snap, since: { k in at > 0 && (ts[k]?.ms ?? 0) > at })
        // After Replace this phone with my account, the account keeps what it has: the phone is unlinked from it,
        // and none of this goes up as deletes.
        let account = UserDefaults.standard.string(forKey: Self.replacedByKey)
        if !w.isEmpty { write(w, fromAccount: account != nil) }
        if let uid = account {
            var st = SyncClient.shared.backup
            st.forgetAccount(); st.ts = [:]
            SyncClient.shared.backup = st
            UserDefaults.standard.set(uid, forKey: Self.notNowKey)
            backupMessage = "Not linked. Tap Back up now to choose."
        }
        UserDefaults.standard.removeObject(forKey: Self.replacedByKey)
        try? FileManager.default.removeItem(at: Self.restoreUndoURL)
        canUndoRestore = false
        return "Restore undone"
    }

    /// Start fresh: every record deleted.
    @discardableResult
    func startFresh() -> Bool {
        let ctx = container.mainContext
        do { try ctx.delete(model: StoredRecord.self); try ctx.save() } catch { ctx.rollback(); reload(); return false }
        // The first-launch import never brings the old app's data back after this, and an undo
        // copy from a restore goes with everything else.
        try? StoreImporter(context: ctx).noteStartFresh()
        // The old app's own files go too: Start fresh leaves nothing of the old data, or its login, behind.
        Self.removeOldAppFiles()
        try? FileManager.default.removeItem(at: Self.restoreUndoURL)
        canUndoRestore = false
        reload()
        // The old app's Clear all data deletes the login with everything else. The backup's change
        // list goes too: noting every key as deleted here would, linked again with Keep both,
        // delete the account's rows (AUDIT 7). An empty phone has nothing to send.
        SyncClient.shared.signOut()
        SyncClient.shared.backup = .init()
        // Device state that belonged to the old data (Health's last read, the last export).
        let d = UserDefaults.standard
        for k in ["pm.healthLastSync", "pm.healthWeightSeen", "pm.lastExport"] { d.removeObject(forKey: k) }
        quickNote = ""
        // And the coach's bookkeeping (signed out, nothing more is sent).
        coachForget()
        afterReplace()
        return true
    }

    /// Signed out or the account deleted: its coach goes from this phone too.
    func coachForget() {
        coachTask?.cancel(); coachKeys = nil; coachMessage = ""; coachCardHidden = false
        saveCoach(PersonalSync.State())
    }

    /// Everything on the phone replaced (Restore, Start fresh): a session in progress, its rest and
    /// the reminders built from the old data go; the widget and the reminders are worked out again.
    func afterReplace() {
        logOpen = false
        logRest = nil
        logOpenedAt = [:]
        LiveSession.end()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        Reminders.clearTonight()
        NativeBridge.refresh(self, now: true)
        Reminders.shared.scheduleWeekRecap(records)
    }

    func reload() {
        let recs = (try? StoreExporter(context: container.mainContext).records()) ?? []
        records = RecordBag(recs.map { ($0.key, $0.value) })
        recordsChanged(byUser: true)
    }

    /// After every change to the records: a new version, and every tab's model worked out again in
    /// the background. A change the user made (a save, a restore) is never shown stale: a screen
    /// that asks for its model before the background pass lands builds it there and then. One the
    /// app made on its own (Apple Health, the account, a rule) is shown as it was until it lands.
    private func recordsChanged(byUser: Bool) {
        recordsVersion += 1
        if byUser { models.floor = recordsVersion }
        Haptics.enabled = records.string("settings:haptics") != "off"
        // Nothing set up any more (Start fresh, an undone restore): only Train is there, so no other tab stays
        // open behind the first run, where neither the tab bar nor a swipe could leave it.
        if tab != .train, !MotionShots.still, !Onboarding.isSetUp(records) { tab = .train; buildPage = nil; trackPage = nil; reviewOpen = false }
        refreshModels(recordsChanged: true)
    }


    /// The background pass (replaces the old recordScoreSample, which it still does): this
    /// morning's readings once, the score sample when the records changed, the numbers the screens
    /// read beside their models (Charge, the contour swell, the bedtime note), then every kept model:
    /// the open tab's first, the rest after. Nothing here runs on the main thread but the landing.
    func refreshModels(recordsChanged: Bool = false, also: [String] = []) {
        // A new day opens on what it holds, not on the kind picked yesterday.
        if typeDay != day.today, !logOpen { if typeDay != nil { trainType = nil }; typeDay = day.today }
        let d = day, recs = records, content = content, v = recordsVersion
        let stamp = ModelStamp(version: v, day: d)
        if !recordsChanged, let r = refreshStamp, r >= stamp {
            // A pass for these records and this minute is under way: it takes these keys too.
            pendingAlso.formUnion(also); return
        }
        refreshStamp = stamp
        // A clock tick on the same records reuses the readiness window (Readings(reusing:)).
        let prev = models.current("readings", version: v, as: Readings.self)
        let first = Self.tabKeys(tab, trainType: trainType, trackView: trackView)
        let extra = Array(pendingAlso.union(also)); pendingAlso = []
        let (charge, readiness, learned) = (chargeNow, srNow, self.learned)
        let models = models
        refreshTask?.cancel()
        refreshTask = Task.detached(priority: .userInitiated) {
            var inp = ModelInputs(day: d, records: recs, content: content, version: v, reusing: prev,
                                  charge: charge, readiness: readiness, learned: learned)
            let rd = inp.readings
            models.store("readings", rd, at: inp.stamp)
            if recordsChanged {
                // What the screens read beside the models, whenever the records change.
                let amp = ContourRules.amp(charge: rd.charge?.charge)
                let bed = BedtimeAdvice(day: d, records: recs, sr: rd.sr)
                let ch = rd.sr.available ? (rd.charge?.charge ?? rd.sr.shown) : nil
                let lr = rd.sr.learned, srv = rd.sr
                inp.charge = ch; inp.readiness = srv; inp.learned = lr
                Contours.prewarm(amp: amp)
                await MainActor.run {
                    guard self.day.today == d.today, self.scoreStamp.map({ $0 <= stamp }) ?? true else { return }
                    self.scoreStamp = stamp
                    self.learned = lr
                    self.srNow = srv
                    if self.chargeNow != ch { self.chargeNow = ch }
                    if self.contourAmp != amp { self.contourAmp = amp }
                    if self.bedtime != bed { self.bedtime = bed }
                }
            }
            // The open tab's models first, landed at once; then the rest.
            let due = models.due(at: inp.stamp, also: extra)
            let now = due.filter { first.contains($0) }
            if !now.isEmpty, !models.refresh(now, inp, cancelled: { Task.isCancelled }).isEmpty {
                await MainActor.run { self.modelsTick += 1 }
            }
            let built = models.refresh(due.filter { !first.contains($0) }, inp, cancelled: { Task.isCancelled })
            await MainActor.run {
                if !built.isEmpty { self.modelsTick += 1 }
                if self.refreshStamp == stamp { self.refreshStamp = nil }
                if !self.pendingAlso.isEmpty { self.refreshModels(also: []) }
            }
        }
    }
    @ObservationIgnored private var refreshTask: Task<Void, Never>? = nil
    /// The records and minute the pass under way is for, and keys asked for while it runs.
    @ObservationIgnored private var refreshStamp: ModelStamp? = nil
    @ObservationIgnored private var pendingAlso: Set<String> = []
    /// The records and minute the numbers beside the models (chargeNow …) were last worked out for.
    @ObservationIgnored private var scoreStamp: ModelStamp? = nil

    /// The keys a tab shows (built first in a pass).
    static func tabKeys(_ t: Tab, trainType: String?, trackView: String) -> [String] {
        switch t {
        case .train: return ["trainWeek", "today:\(trainType ?? "")", "trainRows:\(trainType ?? "")", "today:", "today:strength", "today:run", "today:mobility"]
        case .fuel: return ["fuel"]
        case .recover: return ["recover"]
        case .build: return ["build"]
        case .track: return trackView == "muscles" ? ["muscles"] : ["track"]
        }
    }

    /// A new minute moves Charge: every kept model is redone in the background (the readiness
    /// window reused), and the screens keep the last ones until the new ones land. Only while the
    /// app is in front, and not with a clock that stands still (screenshots).
    private func startClock() {
        guard clock.fixed == nil else { return }
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let t = Date().timeIntervalSince1970
                try? await Task.sleep(for: .seconds(60 - t.truncatingRemainder(dividingBy: 60) + 0.05))
                guard let self else { return }
                if UIApplication.shared.applicationState == .active { self.refreshModels() }
            }
        }
        activeObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // Today's time zone for jet lag, and old today-only records out (AppCore DayOpen).
                // Before that, a session left unfinished on an earlier day is saved to its day.
                self?.saveUnfinished()
                if let s = self { let w = DayOpen.writes(day: s.day, records: s.records); if !w.isEmpty { s.write(w, quiet: true) } }
                self?.refreshModels()
            }
        }
    }
    /// Sets ticked on an earlier day and never finished: saved there, with Undo (UnfinishedSession).
    private func saveUnfinished() {
        guard !logOpen, let f = UnfinishedSession.find(day: day, records: records, content: content) else { return }
        write(f.writes)
        // After the launch curtain, so the Undo can be seen.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(2500))
            self?.showToast(f.say, undo: { [weak self] in self?.write(f.undo) })
        }
    }
    @ObservationIgnored private var clockTask: Task<Void, Never>? = nil
    @ObservationIgnored private var activeObserver: NSObjectProtocol? = nil

    var day: AppDay { clock.day }

    // MARK: models, kept per records version (ModelCache)

    /// Moves each time the records change. Observed: a view redraws when the records change,
    /// because model() reads this, and again when a model lands (modelsTick).
    private(set) var recordsVersion = 0
    private(set) var modelsTick = 0
    /// Every screen's model, kept ready off the main thread (ModelCache.swift).
    @ObservationIgnored let models = ModelStore()
    /// A screen's model: looked up, never worked out on a tab switch (see ModelStore). `build` reads
    /// only its inputs, so it can run off the main thread. `keep`: a tab's own model, redone in every
    /// background pass. `peek`: the tab swipe's next page, which only glances.
    func model<T>(_ key: String, keep: Bool = false, peek: Bool = false, _ build: @escaping @Sendable (ModelInputs) -> T) -> T {
        _ = modelsTick
        let built = models.syncBuilds, t0 = DispatchTime.now().uptimeNanoseconds
        let r = models.value(key, at: ModelStamp(version: recordsVersion, day: day), keep: keep, peek: peek, inputs: { self.modelInputs() }, build: build)
        if models.syncBuilds != built {
            // Built on the main thread (a save on this screen, or the first seconds after launch):
            // visible in Instruments (Points of Interest) and the console, to check on a phone.
            let ms = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
            Self.signposter.emitEvent("Model built on the main thread", "\(key) \(Int(ms)) ms")
            if ms > 16 { Self.log.notice("model \(key, privacy: .public) built on the main thread: \(Int(ms)) ms") }
        }
        if r.stale { revalidate(key) }
        return r.value
    }
    private static let signposter = OSSignposter(subsystem: "com.touringgroup.dogfood", category: .pointsOfInterest)
    private static let log = Logger(subsystem: "com.touringgroup.dogfood", category: "models")
    /// The model for `key` only if it was made from the records as they are now (what a screen
    /// writes back must come from those).
    func currentModel<T>(_ key: String, as: T.Type = T.self) -> T? {
        _ = modelsTick
        return models.current(key, version: recordsVersion, as: T.self)
    }
    /// The inputs as they stand, for a model built where it is asked for.
    func momentInputs() -> ModelInputs { modelInputs() }
    private func modelInputs() -> ModelInputs {
        ModelInputs(day: day, records: records, content: content, version: recordsVersion,
                    reusing: models.current("readings", version: recordsVersion, as: Readings.self),
                    charge: chargeNow, readiness: srNow, learned: learned)
    }
    /// A model was served from an earlier minute or version: redo it in the background (after
    /// this redraw, which must not change what it reads).
    private func revalidate(_ key: String) {
        pendingAlso.insert(key)
        guard !revalidating else { return }
        revalidating = true
        Task { @MainActor in
            self.revalidating = false
            self.refreshModels()
        }
    }
    @ObservationIgnored private var revalidating = false

    // Each tab's model and how it is built (from its inputs only, so off the main thread). The
    // tabs read them through these; registerTabs() lets the first pass after launch build them all.
    static let buildRecover: @Sendable (ModelInputs) -> RecoverScreen = { RecoverScreen(day: $0.day, records: $0.records, content: $0.content, readings: $0.readings) }
    static let buildFuel: @Sendable (ModelInputs) -> FuelScreen = { FuelScreen(day: $0.day, records: $0.records, content: $0.content) }
    static let buildBuild: @Sendable (ModelInputs) -> BuildScreen = { BuildScreen(day: $0.day, records: $0.records, content: $0.content) }
    static let buildTrack: @Sendable (ModelInputs) -> TrackScreen = { TrackScreen(day: $0.day, records: $0.records, content: $0.content, readings: $0.readings) }
    static let buildTrackHistory: @Sendable (ModelInputs) -> TrackHistory = { TrackHistory(day: $0.day, records: $0.records, content: $0.content) }
    static let buildMuscles: @Sendable (ModelInputs) -> MusclesScreen = { MusclesScreen(day: $0.day, records: $0.records, content: $0.content) }
    static let buildTrainWeek: @Sendable (ModelInputs) -> TrainWeek = { TrainWeek(day: $0.day, records: $0.records, content: $0.content, readings: $0.readings) }
    static func buildToday(_ type: String?) -> @Sendable (ModelInputs) -> Today {
        { Today(day: $0.day, records: $0.records, content: $0.content, sessionType: type) }
    }
    /// Train's rows under the session (the alert, Warm-up, Cooldown): they read the log sheet and the planner.
    static func buildTrainRows(_ type: String?) -> @Sendable (ModelInputs) -> [TrainMore.Row?] {
        { inp in
            var t = Today(day: inp.day, records: inp.records, content: inp.content, sessionType: type)
            t.charge = inp.charge; t.readiness = inp.readiness; t.learned = inp.learned
            let l = LogSheet(t)
            return [TrainMore.alertRow(t), TrainMore.warmupRow(t, l), TrainMore.cooldownRow(t, l)]
        }
    }
    /// Train's watch card and test-due card (AppCore TrainPrompts): they read the plan and the history.
    static let buildTrainPrompts: @Sendable (ModelInputs) -> TrainPrompts = {
        TrainPrompts(watch: WatchMatch.card(day: $0.day, records: $0.records), test: TestDue.card(day: $0.day, records: $0.records, content: $0.content))
    }
    func trainPrompts(peek: Bool = false) -> TrainPrompts { model("trainPrompts", keep: true, peek: peek, Self.buildTrainPrompts) }
    private func registerTabs() {
        models.register("readings") { $0.readings }
        models.register("trainPrompts", build: Self.buildTrainPrompts)
        models.register("today:", build: Self.buildToday(nil))
        for k in TodayCard.kinds { models.register("today:" + k, build: Self.buildToday(k)) }
        models.register("trainRows:", build: Self.buildTrainRows(nil))
        // The week board reads the day and the readiness inputs, not the minute.
        models.register("trainWeek", clockFree: true, build: Self.buildTrainWeek)
        models.register("recover", build: Self.buildRecover)
        models.register("fuel", build: Self.buildFuel)
        models.register("build", build: Self.buildBuild)
        models.register("track", build: Self.buildTrack)
        models.register("trackHistory", build: Self.buildTrackHistory)
        models.register("muscles", build: Self.buildMuscles)
    }
    func recoverModel(peek: Bool = false) -> RecoverScreen { model("recover", keep: true, peek: peek, Self.buildRecover) }
    func fuelModel(peek: Bool = false) -> FuelScreen { model("fuel", keep: true, peek: peek, Self.buildFuel) }
    func buildModel(peek: Bool = false) -> BuildScreen { model("build", keep: true, peek: peek, Self.buildBuild) }
    func trackModel(peek: Bool = false) -> TrackScreen { model("track", keep: true, peek: peek, Self.buildTrack) }
    func trackHistoryModel(peek: Bool = false) -> TrackHistory { model("trackHistory", keep: true, peek: peek, Self.buildTrackHistory) }
    func musclesModel(peek: Bool = false) -> MusclesScreen { model("muscles", keep: true, peek: peek, Self.buildMuscles) }
    func trainRows(peek: Bool = false) -> [TrainMore.Row?] {
        model("trainRows:\(trainType ?? "")", keep: true, peek: peek, Self.buildTrainRows(trainType))
    }
    /// This morning's readiness and Charge, from the records.
    var readings: Readings { model("readings", keep: true) { $0.readings } }
    var trainWeekModel: TrainWeek { model("trainWeek", keep: true, Self.buildTrainWeek) }
    /// Today's session: the records part kept per records version and minute (it reads the whole
    /// history), this morning's Charge and readiness laid on as they stand.
    var today: Today { today(trainType) }
    /// Today's plan for each kind of session.
    var todayCards: [TodayCard] {
        TodayCard.all([today("strength"), today(Cardio.pillType(records, today: day.today)), today("mobility")])
    }
    /// Today's lifting session, for the back of its card.
    var liftToday: Today { today("strength") }
    /// A change made there, with Undo (as long as nothing has been entered over it since).
    func editCard(_ c: CardEdit.Change, lift: Int = 0, name: String = "") {
        guard let o = CardEdit.apply(c, lift: lift, name: name, to: liftToday, nowMs: (clock.now.timeIntervalSince1970 * 1000).rounded()) else {
            Haptics.play(.warning); return
        }
        let before: [RecordWrite] = o.writes.map { w in (key: w.key, value: records[w.key]) }
        write(o.writes)
        Haptics.play(.tick)
        let after: [JSONValue?] = o.writes.map { w in records[w.key] }
        showToast(o.say, undo: { [self] in
            guard !logOpen, zip(before, after).allSatisfy({ records[$0.0.key] == $0.1 }) else { return }
            write(before)
        })
    }
    private func today(_ type: String?) -> Today {
        var t = model("today:\(type ?? "")", keep: true, Self.buildToday(type))
        t.charge = chargeNow; t.readiness = srNow; t.learned = learned; return t
    }
    /// Train's card stack as last built (TrainView builds it off the main thread), kept here so a
    /// return to Train shows it at once rather than after the build.
    var stackCards: [TrainMore.Card] = []
    @ObservationIgnored var stackKey: String? = nil
    /// The day the log sheet is on (nil: today), the kind of session there, and its slot (nil: the
    /// card's own: the first of the kind, else a free slot). Edit on another day, the second session
    /// of a day and the floating button open the sheet on one slot, as the old app's
    /// openBlockEditor(date, slot, block).
    var logDate: String? = nil
    var logType: String? = nil
    var logSlot: String? = nil
    /// A saved session corrected in place (Progress' Edit): the training record Save writes back to.
    var logEditKey: String? = nil
    /// The log sheet's day and slot: Train's own Today, or that day's slot (another day gets no
    /// charge or readiness: those are today's).
    var logToday: Today {
        let d = logDate ?? day.today
        if d == day.today && logSlot == nil && logType == nil { return today }
        var t = Today(day: AppDay(today: d, nowMs: day.nowMs, timeZone: day.timeZone), records: records, content: content,
                      sessionType: logType ?? trainType, slot: logSlot, editing: logEditKey)
        t.learned = learned
        if d == day.today { t.charge = chargeNow; t.readiness = srNow }
        return t
    }
    /// The log sheet's rest, kept here rather than in the sheet so closing and reopening the sheet
    /// keeps a running rest (as the Live Activity does). Setting it schedules the rest-end alert:
    /// a haptic and a sound in the app, a notification when the app is in the background; a new
    /// rest, Stop or Skip cancels the last one.
    var logRest: RestTimer? = nil {
        didSet { if logRest != oldValue { restChanged() } }
    }
    /// The full countdown folded to the log bar.
    var logRestClosed = false
    /// When a set was last logged from the log bar or the Lock Screen: a second press within half a
    /// second is the same press (AppCore LockLog.isRepeat).
    @ObservationIgnored var setLoggedAt = Date.distantPast
    /// Sets logged from the Lock Screen (LockSession.swift): an open log sheet reads its draft again
    /// at each, and its log bar goes to `lockUp`, the set the Lock Screen shows next.
    var lockLogged = 0
    @ObservationIgnored var lockUp: (day: String, slot: String, lift: Int?, set: Int?)? = nil
    /// A rest length picked from the presets: every set's rest uses it from then on.
    var logRestPicked: Double? = nil
    /// When each session's sheet was first opened ("date|slot"): its clock before the first set.
    /// From the first set on, the clock runs from logging:<date>.at, the start the save keeps.
    var logOpenedAt: [String: Date] = [:]
    @ObservationIgnored private var restEndTask: Task<Void, Never>? = nil
    static let restNoteId = "restEnd"
    static let restAskedKey = "restNotifyAsked"

    private func restChanged() {
        restEndTask?.cancel(); restEndTask = nil
        Reminders.shared.cancel(Self.restNoteId)
        guard let r = logRest else { logRestClosed = false; return }
        let nowMs = clock.now.timeIntervalSince1970 * 1000
        // In the background, the notification; in the app it is not shown (Reminders.willPresent).
        // The first rest ever asks to allow them, once: without it a locked phone stays silent.
        let ask: Bool = clock.fixed == nil && !UserDefaults.standard.bool(forKey: Self.restAskedKey)
        if ask { UserDefaults.standard.set(true, forKey: Self.restAskedKey) }
        Task {
            if ask { _ = await Reminders.shared.permission(ask: true); guard logRest == r else { return } }
            await Reminders.shared.schedule(id: Self.restNoteId, title: "Rest is up", body: "Time for your next set.", atMs: r.endsAtMs, link: "session")
        }
        let left = max(0, r.leftMs(nowMs))
        restEndTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(left)))
            guard let self, !Task.isCancelled, self.logRest == r else { return }
            let late = Date().timeIntervalSince1970 * 1000 - r.endsAtMs
            // Only on time and in the app: back from the background later, the notification has said it.
            if late < 2000 && UIApplication.shared.applicationState == .active { RestAlert.play() }
            self.logRest = nil
        }
    }

    /// The card's Start: the log sheet from the warm-up, on the card's session.
    func openLog() { logDate = nil; logType = nil; logSlot = nil; logEditKey = nil; logStage = firstLogStage(); logOpen = true }
    /// Where the log opens: the lifts once the warm-up is marked done, a set is ticked, or there is no
    /// warm-up; else the warm-up.
    func firstLogStage() -> LogStage {
        let t = logToday
        // A run, a stretch session and a machine open on their form.
        guard t.sessionType == "strength" else { return .lifts }
        let s = LogSheet(t)
        if s.warmup == nil { return .lifts }
        if LogSheet.prepDone(records, list: "warmup", date: day.today, slot: s.today.day.today == day.today ? s.today.slot : today.slot) { return .lifts }
        for l in s.lifts {
            if l.sets.contains(where: { $0.done }) { return .lifts }
        }
        return .warmup
    }
    /// The floating button, the widget and the reminders: the session Train shows.
    func openLogAnySlot() { openLog() }
    /// A machine's form. Train keeps the kind it shows until the session is saved.
    func openCardio(_ machine: String) {
        logDate = nil; logType = "cardio"; logSlot = nil; logEditKey = nil
        cardioMachine = machine
        logStage = .lifts; logOpen = true
    }
    /// A session of today's saved: Train goes to what is still to do, else stays on the kind done.
    func trainAfterSave(_ type: String) {
        let next = Today(day: day, records: records, content: content)
        if next.block != nil, next.anyLoggedKey == nil { trainType = nil }
        else { trainType = type == "run" || type == "cardio" ? Cardio.pillType(records, today: day.today) : type }
    }
    /// One day's one slot (the day options' Edit and Add a session).
    func openLog(date: String, slot: String) {
        logDate = date; logSlot = slot; logEditKey = nil
        logType = records.object("weekplan:\(date):\(slot)")?.string("type")
        logStage = firstLogStage()
        logOpen = true
    }
    /// One day's one slot of a given kind (Practise on a mobility skill), on the lifts for a lift session.
    func openLog(date: String, slot: String, type: String) {
        logDate = date; logSlot = slot; logType = type; logEditKey = nil
        logStage = type == "strength" ? .lifts : firstLogStage()
        logOpen = true
    }
    /// A logged session corrected in place (Progress' Edit): the sheet on that record, its day,
    /// slot and kind, on the lifts. The draft left by an edit not saved goes first, so the sheet
    /// starts from the session as saved.
    func openLog(editing key: String) {
        guard let t = WorkoutPage.logTarget(records: records, key: key) else { return }
        let draft: String = "logdraft:\(t.date):\(t.slot)"
        if records[draft] != nil { write([(key: draft, value: nil)]) }
        logDate = t.date; logSlot = t.slot; logType = t.type; logEditKey = key
        logStage = .lifts
        logOpen = true
    }
    func openLog(date: String, type: String) { logDate = date; logType = type; logSlot = nil; logEditKey = nil; logStage = firstLogStage(); logOpen = true }

    /// studio:mode as the old app stored it, unless a launch argument says otherwise.
    /// kg or lb, km or miles (settings:units): every weight and distance shown or typed goes
    /// through it (AppCore's Units); what is stored stays kg and km.
    var units: Units { Units(records) }

    var theme: Theme {
        Theme(mode: themeOverride ?? (records.string("studio:mode") == "black" ? .black : .white))
    }

    /// Writes records (nil deletes), then reads back the keys written. Changes are noted for the
    /// account backup unless they came from the account. `quiet`: a change the app makes on its own
    /// (Apple Health, a write a screen keeps as it is drawn, a rule): the screens keep their models
    /// until the background pass lands, rather than building them on the main thread.
    func write(_ given: [(key: String, value: JSONValue?)], fromAccount: Bool = false, quiet: Bool = false) {
        guard storeError == nil else { return }      // a store that would not open is never written
        // A few days without a gym: a lift session put on one of them is made from what you have.
        let given = !fromAccount && records[NoGym.key] != nil ? NoGym.settled(given, day: day, records: records, content: content) : given
        // One write a key, the last one given: a delete and then a set of the same key in one
        // batch would otherwise set the row just deleted, and the set would be lost.
        var lastAt: [String: Int] = [:]
        for (i, c) in given.enumerated() { lastAt[c.key] = i }
        var changes: [(key: String, value: JSONValue?)] = []
        for (i, c) in given.enumerated() where lastAt[c.key] == i { changes.append(c) }
        let before = records
        let ctx = container.mainContext
        // Only the records written are fetched (a long history is thousands of rows).
        let keys = Array(Set(changes.map(\.key)))
        let found = (try? ctx.fetch(FetchDescriptor<StoredRecord>(predicate: #Predicate<StoredRecord> { keys.contains($0.key) }))) ?? []
        var byKey: [String: StoredRecord] = [:]
        for r in found { byKey[r.key] = r }
        var last = FetchDescriptor<StoredRecord>(sortBy: [SortDescriptor(\.position, order: .reverse)])
        last.fetchLimit = 1
        var next = ((try? ctx.fetch(last))?.first?.position ?? -1) + 1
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
        do { try ctx.save() }
        catch {
            // Not saved: what is on screen goes back to what the store holds, and it says so.
            ctx.rollback()
            Self.log.error("store save failed: \(error.localizedDescription, privacy: .public)")
            showToast("Could not save that change. Try again.")
            return
        }
        // The records as the store now holds them: the keys written read back, the rest as they were
        // (what reload() would give, without parsing every record again).
        let after = (try? ctx.fetch(FetchDescriptor<StoredRecord>(predicate: #Predicate<StoredRecord> { keys.contains($0.key) }))) ?? []
        var now: [String: JSONValue] = [:]
        for r in after { now[r.key] = r.value }
        var bag = records, seen = Set<String>()
        for c in changes where seen.insert(c.key).inserted { bag.set(c.key, now[c.key]) }
        records = bag
        recordsChanged(byUser: !quiet && !fromAccount)
        if !fromAccount { noteBackup(changes.map(\.key), before: before) }
        // The coach's summary, ten seconds after the last change it shows (CoachRun.swift).
        noteCoach(changes.map(\.key))
        // Saved sessions to Apple Health (never sample data, nor clearing it); the widget and
        // tonight's reminder from the new records.
        if !SampleData.isOn(before) && !SampleData.isOn(records) { HealthWriter.shared.noteWrites(changes, app: self) }
        if changes.contains(where: { $0.key.hasPrefix("weekplan:") || $0.key.hasPrefix("training:") }) { WatchRuns.shared.changed(self) }
        NativeBridge.refresh(self)
    }
}
