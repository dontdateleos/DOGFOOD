import Foundation
import UIKit
import UserNotifications
import WidgetKit
import AppCore
import Engine
import StoreCore

/* THE PHONE AROUND THE APP: what the current app's AppDelegate, SceneDelegate, WidgetBridgePlugin
   and RemindersPlugin did, ported.

   - The widget (native/Widget, the same one as the current app's): today's Charge, what the next
     session will cost, the last session's score and tonight's bedtime, written to the App Group
     (group.com.touringgroup.dogfood, key chargeSnapshot, the same bytes the old plugin wrote)
     whenever the records change or the app comes back, and WidgetKit asked to redraw. A build
     without the App Group writes to the app's own defaults, which no widget reads.
   - Reminders (local notifications only, nothing through a server): the bedtime nudge half an
     hour before tonight's bedtime once you have said yes to it, the Sunday 19:00 week recap and
     the 7:00 workout reminders, and on a Low Charge morning one note with the one thing that helps
     (AppCore LowChargeMorning), sent the first time the morning's Charge is worked out with last
     night's sleep in: on opening the app, or when Apple Health wakes it with new data. Nothing is
     scheduled before notifications are allowed.
   - Taps: dogfood://today, session, review and recover, from the widget, the Live Activity or a
     reminder, land where the web's handleWidgetLink sent them. */
@MainActor
enum NativeBridge {
    // MARK: launch and coming back

    private static var lastPass: Date? = nil
    private static var healthLoop: Task<Void, Never>? = nil

    /// Each time the app opens or comes back to the front.
    static func becameActive(_ app: AppModel) {
        LiveSession.endStale(minutes: 90)
        refresh(app, now: true)
        Reminders.shared.scheduleWeekRecap(app.records)
        HealthWriter.shared.watchChanges(app)
        WatchRuns.shared.changed(app)
        // What another phone changed, before anything is added here; the pass at launch counts as the first.
        if let last = lastPass, Date().timeIntervalSince(last) > 60 { lastPass = Date(); app.beginOpenPass() }
        else if lastPass == nil { lastPass = Date() }
        // Apple Health again on coming back (after 2 minutes away while last night is still
        // missing, else 5), then a quiet three-day read every ten minutes while open, as the old
        // app did; the widget is handed the new Charge each time.
        healthLoop?.cancel()
        healthLoop = Task { @MainActor [weak app] in
            if let app { await app.afterBackupPass(); await HealthReader.shared.askAgainIfNeeded(app) }
            var first = true
            while !Task.isCancelled, let app {
                let h = HealthReader.shared
                let night = app.records.object("entry:\(app.day.today)")?["durationHrs"]
                let gap = (night == nil || night == .null || night == .string("")) ? 120_000.0 : 300_000.0
                let since = Date().timeIntervalSince1970 * 1000 - (h.lastSync ?? 0)
                // A read that failed (locked) or found nothing goes again at once.
                if !first || since >= gap || h.lastFailed || h.lastEmpty {
                    if let say = await h.sync(app, days: 3) { app.showToast(say) }
                    refresh(app, now: true)
                }
                first = false
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }

    /// Off to the background: the open-app reads stop.
    static func resignedActive() { healthLoop?.cancel(); healthLoop = nil }

    // MARK: the widget and the bedtime reminder

    private static var pending: Task<Void, Never>? = nil
    /// Today's Charge as last worked out here, for the Live Activity.
    static var lastCharge: Double? = nil

    /// refreshCharge's native half: works out today's Charge and tonight's bedtime off the main
    /// thread (it reads a year of days), writes the widget's snapshot and reschedules the bedtime
    /// reminder. Records changing call it with now = false, so a burst of writes runs it once.
    /// The task is returned so a Health wake can wait for it (the Low Charge note) before telling
    /// iOS it is done.
    @discardableResult
    static func refresh(_ app: AppModel, now: Bool = false) -> Task<Void, Never> {
        pending?.cancel()
        let task: Task<Void, Never> = Task { @MainActor [weak app] in
            if !now { try? await Task.sleep(for: .seconds(2)) }
            guard !Task.isCancelled, let app else { return }
            let d = app.day, recs = app.records, content = app.content
            let sent = UserDefaults.standard.string(forKey: lowChargeDayKey)
            // Recover's model only when the morning note could be due (it reads the nights too).
            let maybeLow = LowChargeMorning.isOn(recs) && sent != d.today
                && Int(d.hour) >= LowChargeMorning.firstHour && Int(d.hour) < LowChargeMorning.lastHour
            let (snap, bed, note) = await Task.detached(priority: .utility) { () -> (JSONObject, BedtimeAdvice?, LowChargeMorning.Note?) in
                let r = Readings(day: d, records: recs, content: content)
                let a = BedtimeAdvice(day: d, records: recs, sr: r.sr)
                var n: LowChargeMorning.Note? = nil
                if maybeLow, let c = r.charge?.charge, c < 31, !r.early, !r.sessionDone {
                    n = LowChargeMorning.note(RecoverScreen(day: d, records: recs, content: content, readings: r), records: recs, day: d, lastSent: sent)
                }
                return (WidgetSnapshot.build(r, bedtime: a), a, n)
            }.value
            guard !Task.isCancelled else { return }
            lastCharge = snap["charge"]?.lenientNumber
            writeWidget(snap)
            if let n = note, await Reminders.shared.schedule(id: n.id, title: n.title, body: n.body, atMs: Date().timeIntervalSince1970 * 1000 + 3000, link: "recover") {
                UserDefaults.standard.set(d.today, forKey: lowChargeDayKey)
            }
            await Reminders.shared.scheduleBedtime(bed, records: recs, day: d)
            await Reminders.shared.scheduleWorkouts(recs, day: d)
        }
        pending = task
        return task
    }

    /// The day the Low Charge note last went (device state: notifications are this phone's).
    static let lowChargeDayKey = "pm.lowChargeDay"

    /// Pull to refresh on every tab: Apple Health read now (waiting out a read already
    /// under way), then Charge, the widget and the reminders from what came in.
    static func pullRefresh(_ app: AppModel) async {
        let h = HealthReader.shared
        var waited = 0
        while h.busy && waited < 40 { try? await Task.sleep(for: .milliseconds(250)); waited += 1 }
        let said = await h.sync(app, days: 3)
        // The coach's plan and the backup too, so a pull on any tab brings everything in.
        await app.coachRun(force: true)
        let backed = await app.backupRun()
        refresh(app, now: true)
        // The spinner can sit under a tab's band, so the pull always says it finished.
        app.showToast(said ?? (h.connected && h.lastFailed ? "Apple Health could not be read. Try again in a moment."
                               : !backed && app.backupOffline ? "Up to date. No connection for the backup."
                               : !backed && !app.backupMessage.isEmpty ? "Up to date, but not backed up. See Settings \u{203A} Account." : "Up to date"))
    }

    static var sharedDefaults: UserDefaults { UserDefaults(suiteName: WidgetSnapshot.group) ?? .standard }
    /// Whether the App Group is really in this build's signature.
    static var widgetShared: Bool { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetSnapshot.group) != nil }

    static func writeWidget(_ snap: JSONObject) {
        var o = snap
        o["updatedAt"] = .number((Date().timeIntervalSince1970 * 1000).rounded())
        sharedDefaults.set(Data(JSONWriter.compact(.object(o)).utf8), forKey: WidgetSnapshot.key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: taps

    /// A dogfood:// link from the widget, the Live Activity or a reminder.
    static func open(_ url: URL, app: AppModel) {
        guard let link = DeepLink(scheme: url.scheme, host: url.host) else { return }
        open(link, app: app)
    }

    static func open(_ link: DeepLink, app: AppModel) {
        // Before set-up a link opens nothing: the first run stays where it is, on Train.
        guard Onboarding.isSetUp(app.records) else {
            if app.tab != .train { app.tab = .train }
            return
        }
        // Whatever lies over the tabs goes, so the link is never opened behind it (a session being
        // logged stays: it is what you are doing).
        app.frontOpen = false
        app.sheet = nil; app.trainSheet = nil; app.trackPage = nil; app.buildPage = nil
        app.settingsOpen = false; app.settingsPath = []; app.reviewOpen = false; app.sessionDone = nil; app.replanOffer = nil
        switch link {
        case .recover:
            app.switchTab(.recover); app.recoverOpens += 1
        case .today, .session, .review:
            app.switchTab(.train)
            app.showDay(app.day.today)
            if link == .review {
                // The week in review over Train, as the old app opened it 450 ms on.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    app.reviewOpen = true
                }
            }
            if link == .session {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    // Through openLog, so the day, slot and stage are the session's (not a stale sheet's).
                    if !app.logOpen { app.openLogAnySlot() }
                }
            }
        }
    }
}

/* LOCAL NOTIFICATIONS (RemindersPlugin): permission, schedule and cancel by id, and the tap. */
@MainActor
final class Reminders: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Reminders()
    private let center = UNUserNotificationCenter.current()
    /// A tap that came in before the app's model was there (a cold start from a reminder).
    var pendingLink: DeepLink? = nil
    weak var app: AppModel? {
        didSet { if let app, let l = pendingLink { pendingLink = nil; NativeBridge.open(l, app: app) } }
    }

    /// permission({ ask }): asks only when `ask` is true and the question has not been answered.
    func permission(ask: Bool) async -> (granted: Bool, denied: Bool) {
        let s = await center.notificationSettings()
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return (true, false)
        case .denied: return (false, true)
        default:
            guard ask else { return (false, false) }
            let ok = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            return (ok, false)
        }
    }

    /// schedule({ id, title, body, at, link }): replaces any pending one with the same id.
    /// Only once notifications are allowed; a time less than a second away is not scheduled.
    @discardableResult
    func schedule(id: String, title: String, body: String, atMs: Double, link: String?) async -> Bool {
        guard await permission(ask: false).granted else { return false }
        let interval = Date(timeIntervalSince1970: atMs / 1000).timeIntervalSinceNow
        guard interval > 1 else { return false }
        let content = UNMutableNotificationContent()
        content.title = title.isEmpty ? "Uptempo" : title
        content.body = body
        content.sound = .default
        if let link { content.userInfo = ["link": link] }
        let req = UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
        return (try? await center.add(req)) != nil
    }

    func cancel(_ id: String) { center.removePendingNotificationRequests(withIdentifiers: [id]) }

    /// scheduleWeekRecap: Sunday 19:00, opening the week; off with settings:weekRecap = "off".
    func scheduleWeekRecap(_ records: RecordBag) {
        guard ReminderTimes.weekRecapOn(records) else { cancel("weekRecap"); return }
        let at = ReminderTimes.weekRecap(nowMs: Date().timeIntervalSince1970 * 1000, timeZone: .current)
        Task {
            cancel("weekRecap")
            await schedule(id: "weekRecap", title: ReminderTimes.weekRecapText.title, body: ReminderTimes.weekRecapText.body, atMs: at, link: "review")
        }
    }

    /// Workout reminders (ReminderTimes.workouts): the next seven days' 7:00 nudges, scheduled afresh.
    func scheduleWorkouts(_ records: RecordBag, day: AppDay) async {
        center.removePendingNotificationRequests(withIdentifiers: ReminderTimes.workoutIds(day))
        for n in ReminderTimes.workouts(records, day: day) {
            await schedule(id: n.id, title: n.title, body: n.body, atMs: n.atMs, link: "today")
        }
    }

    /// scheduleBedtimeReminder: once switched on, half an hour before tonight's bedtime before a
    /// hard day, replacing the last; cancelled on a night with no hard session tomorrow.
    func scheduleBedtime(_ a: BedtimeAdvice?, records: RecordBag, day: AppDay) async {
        guard ReminderTimes.bedtimeOn(records) else { cancel("bedtime"); return }
        cancel("bedtime")
        // Tonight's was already asked for on Recover: one is enough.
        if Self.tonightSet(day.today) != nil { return }
        guard let a else { return }
        let at = ReminderTimes.bedtime(a, day: day)
        guard at > Date().timeIntervalSince1970 * 1000 else { return }
        let t = ReminderTimes.bedtimeText(a)
        await schedule(id: "bedtime", title: t.title, body: t.body, atMs: at, link: "today")
    }

    private static let tonightKey = "pm.bedTonight"
    static func clearTonight() { UserDefaults.standard.removeObject(forKey: tonightKey) }
    /// The clock tonight's own reminder is set for ("22:05"), if it is.
    static func tonightSet(_ today: String) -> String? {
        let p = (UserDefaults.standard.string(forKey: tonightKey) ?? "").split(separator: "|").map(String.init)
        return p.count == 2 && p[0] == today ? p[1] : nil
    }
    /// Remind me, beside Tonight on Recover: tonight's bedtime, once. A second tap takes it back.
    func remindTonight(bed: String, day: AppDay) async -> String {
        if Self.tonightSet(day.today) != nil {
            cancel("bedtimeTonight"); UserDefaults.standard.removeObject(forKey: Self.tonightKey)
            return "Reminder off"
        }
        guard let t = ReminderTimes.tonight(bed: bed, day: day), t.atMs > Date().timeIntervalSince1970 * 1000 + 1000 else { return "It is nearly bedtime already" }
        let r = await permission(ask: true)
        guard r.granted else { return r.denied ? "Notifications are off for Uptempo: turn them on in the iPhone\u{2019}s Settings" : "No reminder set" }
        cancel("bedtime")
        guard await schedule(id: "bedtimeTonight", title: "Bed by \(bed)", body: "Half an hour to go.", atMs: t.atMs, link: "today") else { return "No reminder set" }
        UserDefaults.standard.set("\(day.today)|\(t.clock)", forKey: Self.tonightKey)
        return "Reminder set for \(t.clock)"
    }

    /// The "Remind me at hh:mm" offer: asks, and on yes switches the bedtime reminder on and
    /// schedules tonight's. What to say.
    func turnOnBedtime(_ app: AppModel) async -> String {
        let r = await permission(ask: true)
        guard r.granted else { return r.denied ? "Notifications are off for Uptempo: turn them on in the iPhone\u{2019}s Settings" : "No reminder set" }
        app.write([(key: ReminderTimes.bedtimeKey, value: .object(JSONObject([("on", .bool(true)), ("at", .number((Date().timeIntervalSince1970 * 1000).rounded()))])))])
        NativeBridge.refresh(app, now: true)
        return "Reminder set, and before each hard day from now on"
    }

    // MARK: UNUserNotificationCenterDelegate

    /// While the app is open, a reminder is not shown (the old plugin's willPresent), except the
    /// Low Charge note: it goes once a morning, often just as the app opens and reads last night.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.identifier == LowChargeMorning.id ? [.banner, .list, .sound] : []
    }

    /// A tap on a reminder: its link goes the way a widget tap does.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let s = response.notification.request.content.userInfo["link"] as? String,
              let link = DeepLink(scheme: DeepLink.scheme, host: s) else { return }
        await MainActor.run {
            if let app = self.app { NativeBridge.open(link, app: app) } else { self.pendingLink = link }
        }
    }
}

/* The app delegate: the notification delegate has to be in place before launch finishes, so a
   tap on a reminder that starts the app is not lost. */
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = Reminders.shared
        return true
    }
}

/* BACKUP TO A FILE (the old app's BackupPlugin.share): the export written to a file and handed to
   the share sheet, so it can go to Files, iCloud Drive, AirDrop or Mail. `done` says whether it
   went anywhere. */
@MainActor
enum ShareSheet {
    static func share(_ data: Data, filename: String, done: @escaping (Bool) -> Void) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        // The plain copy lives only while the sheet is up: removed once it closes, sent or not.
        let gone: () -> Void = { try? FileManager.default.removeItem(at: url) }
        guard (try? data.write(to: url, options: [.atomic, .completeFileProtection])) != nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              var top = scene.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene.windows.first?.rootViewController else { gone(); done(false); return }
        while let p = top.presentedViewController { top = p }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        sheet.completionWithItemsHandler = { _, completed, _, _ in gone(); done(completed) }
        top.present(sheet, animated: true)
    }
}
