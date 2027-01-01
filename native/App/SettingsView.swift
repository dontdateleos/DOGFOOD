import SwiftUI
import UniformTypeIdentifiers
import AppCore
import Engine
import Store
import StoreCore

/* Settings (the gear): five rows that say what is inside, and two quiet links (owner, 1 January 2027).
   You (bodymetrics), Phone and watch (devices: Apple Health, notifications, the coach, your normal), Look
   (display: theme, lines, haptics, the tabs shown), Your data (backup: export, restore, bring your
   history, clear) and Account (about: subscription, sign in, legal, version). The page ids are older than
   the names, so every link still lands.
   Words from AppCore's SettingsScreen. The score readouts and the Smart rest switch here were cut
   or moved (CUTS.md); Smart rest is in the rest timer. */
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(FoodWanted.key) private var foodNames = false
    @AppStorage(LiftWanted.key) private var liftNames = false
    let topInset: CGFloat
    @State private var askUndoRestore = false
    @State private var importing = false
    @State private var confirmFresh = false
    /// Clear the plan (it was Clear everything under Plan the week), asked first.
    @State private var confirmClear = false
    /// Report a problem: says what is copied before it is.
    @State private var askReport = false
    @State private var email = ""
    @State private var password = ""
    @State private var bmHeight = ""
    @State private var bmFat = ""
    @State private var bmYear = ""
    @State private var accountMsg = ""
    /// Account's Change password form, open, and its new password.
    @State private var changingPassword = false
    @State private var newPassword = ""
    /// Not now on Start new backup: the question folds to a link until asked again.
    @State private var lockNotNow = false
    @State private var confirmDelete = false
    /// Sign out asks first: it removes this phone's backup key (the password makes it again).
    @State private var confirmSignOut = false
    /// A backup file picked for Restore, waiting for the confirmation.
    @State private var restoreURL: URL? = nil
    /// Legal's open folds ("Terms", "Privacy policy") and the notes opened past "Read more".
    @State private var folds: Set<String> = []
    /// A restore or a sign-in under way: a spinner, and the buttons wait.
    @State private var restoring = false
    /// Whether notifications are allowed (the Notifications page's note), read when it opens.
    @State private var notifStatus: (granted: Bool, denied: Bool)? = nil
    @State private var signingIn = false

    var body: some View {
        let theme = app.theme
        let page = app.settingsPath.last ?? ""
        let s = SettingsScreen(records: app.records)
        Group {
            switch page {
            case "": mainPage(theme)
            case "devices": rowsPage(page, s, theme)
            case "display": look(s, theme)
            case "about": accountPage(s, theme)
            case "notifications": notifications(s, theme)
            case "sections": sectionsPage(theme)
            case "backup": backup(s, theme)
            case "appearance": AppearancePage(topInset: topInset, back: close)
            case "coach": CoachPage(topInset: topInset, back: close)
            case "bringhistory": ImportPage(topInset: topInset, back: close)
            case "subscription": SubscriptionPage(topInset: topInset, back: close)
            case "units": units(s, theme)
            case "bodymetrics": bodyMetrics(theme)
            case "health": healthPage(theme)
            case "cycle": cyclePage(theme)
            case "account": account(theme)
            case "push": choice(page, "How hard to push", SettingsScreen.goalProfiles.map { ($0.key, $0.label) }, s.goalProfile, theme) { v in
                app.write([("settings:goalProfile", .string(v))]) }
            default: textPage(page, theme)
            }
        }
        // An opened section slides 44 pt in from the side it opens to (340 ms).
        .sectionSlide(depth: app.settingsPath.count)
        .overlay { if restoring { BusyOverlay(text: "Restoring\u{2026}", theme: theme) } }
        // A backup file to restore.
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { r in
            importing = false
            guard case .success(let url) = r else { return }
            restoreURL = url
        }
        .confirmationDialog(RestoreUndo.title, isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }), titleVisibility: .visible) {
            Button("Restore") { if let u = restoreURL { restoreURL = nil; restore(u) } }
            Button("Cancel", role: .cancel) { restoreURL = nil }
        } message: { Text(RestoreUndo.message) }
        .confirmationDialog("Clear the whole plan?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear the plan", role: .destructive) {
                let o = ProgramMore.clearAll(day: app.day, records: app.records, content: app.content)
                guard !o.writes.isEmpty else { show(o.message); return }
                app.write(o.writes)
                let back = o.undo
                app.showToast(o.message, undo: { [app] in app.write(back); app.showToast("Plan restored") })
            }
        } message: { Text("Every session from today on goes, except a coach\u{2019}s. You can undo it straight after.") }
        .confirmationDialog("Start fresh?", isPresented: $confirmFresh, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { if app.startFresh() { app.settingsPath = []; show("Started fresh") } else { show("Could not erase. Nothing was deleted.") } }
        } message: { Text("This deletes everything on this phone for good. Export a backup first.") }
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                SyncClient.shared.signOut(); app.coachForget(); app.backupMessage = ""; app.backupOffline = false; app.backupLocked = false
                accountMsg = ""; changingPassword = false
                show("Signed out. Your data stays on this phone.")
            }
        } message: { Text("Backup stops until you sign in again with your password. Nothing on this phone is deleted.") }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                once {
                    do { try await SyncClient.shared.deleteAccount(); app.coachForget(); accountMsg = ""; show("Account deleted") }
                    catch { show("Account not deleted. " + ((error as? SyncError)?.text ?? error.localizedDescription)) }
                }
            }
        } message: { Text("This permanently deletes your account and every backup of your data on our server. The data on this phone is not touched.") }
    }

    /// The Devices screenshot shows the connected state, as the web shot does (the simulator has no Health).
    #if DEBUG
    private static let healthShot = UserDefaults.standard.string(forKey: "PMScreen") == "health"
    #else
    private static let healthShot = false
    #endif
    @State private var healthDetails = false

    private func close() {
        if app.settingsPath.isEmpty || (app.settingsShortcut && app.settingsPath.count == 1) {
            app.settingsOpen = false; app.settingsShortcut = false; app.settingsPath = []
        } else { app.settingsPath.removeLast() }
    }
    /// One at a time: a second tap while the account is being asked does nothing.
    private func once(_ run: @escaping () async -> Void) {
        guard !signingIn else { return }
        signingIn = true
        Task { await run(); signingIn = false }
    }
    private func open(_ p: String) { app.settingsPath.append(p) }
    /// A switch that sends only a name we lack: a tick, what it is, and what goes.
    private func growRow(_ title: String, _ sub: String, _ on: Binding<Bool>, _ theme: Theme) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            HStack(spacing: 18) {
                TickCircle(on: on.wrappedValue, theme: theme)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).studio(16, 500).foregroundStyle(theme.ink)
                    Text(sub).studio(13.5, 400).foregroundStyle(theme.ink).opacity(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8).frame(minHeight: 73).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }

    private func show(_ t: String) {
        app.showToast(t)
    }

    private func page<C: View>(_ title: String, subtitle: String? = nil, _ theme: Theme, @ViewBuilder _ c: @escaping () -> C) -> some View {
        BigPage(theme: theme, band: settingsBand, title: title, subtitle: subtitle, topInset: topInset, back: close, content: c)
    }

    static let sampleSub = "Clear, and start your own"

    private func mainPage(_ theme: Theme) -> some View {
        BigPage(theme: theme, band: settingsBand, title: "Settings", subtitle: nil, topInset: topInset, back: close,
                scrollTo: MotionShots.screen == "settingsfoot" ? "studio-foot" : nil) {
            VStack(spacing: 0) {
                // Sample data on: the first row clears it (back to an empty first run).
                if app.sampleOn {
                    PlainRow(theme: theme, title: "Sample data", sub: Self.sampleSub, big: true) { app.askClear = true }
                }
                ForEach(SettingsScreen.main) { r in
                    PlainRow(theme: theme, title: r.title, sub: r.sub, big: true) { open(r.id) }
                }
                Rule(theme: theme)
                HStack {
                    // The tour of Train again (TourView.swift).
                    if Onboarding.isSetUp(app.records) {
                        QuietLink(title: "How it works", color: theme.ink) {
                            app.settingsPath = []; app.settingsOpen = false; app.switchTab(.train); app.startTour(after: 0.7)
                        }
                    }
                    Spacer(minLength: 8)
                    QuietLink(title: "Report a problem", color: theme.ink) { askReport = true }
                }
                .padding(.top, 10)
                .confirmationDialog("Report a problem", isPresented: $askReport, titleVisibility: .visible) {
                    Button("Copy the summary") { copyReport(SettingsScreen(records: app.records)) }
                    Button("Cancel", role: .cancel) {}
                } message: { Text(SettingsScreen.report) }
                // The foot: the studio's crest, who made the app, the version (StudioCrest.swift).
                StudioFoot(theme: theme, version: app.version).padding(.top, 44).padding(.bottom, 8).id("studio-foot")
            }
            .padding(.horizontal, gutter).padding(.top, 40)
        }
    }

    private func copyReport(_ s: SettingsScreen) {
        // This phone only (no Universal Clipboard), gone after ten minutes.
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: s.diagnostics(version: app.version, day: app.day)]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
        show("Summary copied")
    }

    private func rows(_ id: String, _ s: SettingsScreen, _ theme: Theme) -> some View {
        ForEach(s.rows(id)) { r in PlainRow(theme: theme, title: r.title, sub: r.sub) { open(r.id) } }
    }

    private func rowsPage(_ id: String, _ s: SettingsScreen, _ theme: Theme) -> some View {
        page(SettingsScreen.title(id), theme) {
            VStack(spacing: 0) {
                rows(id, s, theme)
                Rule(theme: theme)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    private func look(_ s: SettingsScreen, _ theme: Theme) -> some View {
        page(SettingsScreen.title("display"), theme) {
            VStack(alignment: .leading, spacing: 0) {
                AppearanceRows(theme: theme)
                rows("display", s, theme).padding(.top, 14)
                Rule(theme: theme)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Text size").studio(17, 500)
                    Text(SettingsScreen.textSize).studio(13.5, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(theme.ink).padding(.vertical, 14)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    private func accountPage(_ s: SettingsScreen, _ theme: Theme) -> some View {
        page(SettingsScreen.title("about"), theme) {
            VStack(alignment: .leading, spacing: 0) {
                // The subscription: its status, Manage, Restore purchases, Redeem code (PaywallView.swift).
                PlainRow(theme: theme, title: "Subscription", sub: SubscriptionPage.line(SubStore.shared, timeZone: app.day.timeZone)) { open("subscription") }
                accountRow(theme)
                rows("about", s, theme)
                Rule(theme: theme)
                Text("Version " + app.versionLine).studio(13.5, 500).foregroundStyle(theme.dim).padding(.top, 18)
                // The credit the food list's licence asks for.
                if !FoodStore.list.foods.isEmpty, let licence = URL(string: FoodList.licence) {
                    Link(destination: licence) {
                        Text(FoodList.credit).studio(12, 400).foregroundStyle(theme.ink).opacity(0.7).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 18)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    /// Sign in, or the account once you have: on Account, and on Your data (where its backup is).
    private func accountRow(_ theme: Theme) -> some View {
        let r = SettingsScreen.accountRow(email: SyncClient.shared.session?.email, dropped: SyncClient.shared.dropped)
        return PlainRow(theme: theme, title: r.title, sub: r.sub) { open("account") }
    }

    private func notifications(_ s: SettingsScreen, _ theme: Theme) -> some View {
        let r = app.records
        let bedOn = ReminderTimes.bedtimeOn(r)
        let recapOn = ReminderTimes.weekRecapOn(r)
        let recoverOn = Sections.recoverOn(r)
        return page("Notifications", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                toggle("Session reminders", "07:00 on days with a session.", s.workoutReminders, theme) {
                    // As the web's toggle: turning it on asks for notifications, and it stays on
                    // only if they are allowed; on, the next week's 7:00 nudges are scheduled (ReminderTimes.workouts).
                    let want = !s.workoutReminders
                    Task {
                        let p = await askIf(want)
                        app.write([("settings:workoutReminders", .string(p.granted ? "1" : "0"))])
                        show(p.granted ? "Session reminders on" : p.denied ? Self.deniedLine : "Session reminders off")
                        NativeBridge.refresh(app, now: true)
                    }
                }
                // Charge's two notes only while Recover is on (Tabs shown).
                if recoverOn {
                    Rule(theme: theme).padding(.top, 22)
                    toggle("Low Charge mornings", "Only on low mornings.", s.lowChargeMornings, theme) {
                        // On by default. Turning it on asks for notifications, as the reminders do; it
                        // stays on either way, and goes out once they are allowed (LowChargeMorning).
                        let want = !s.lowChargeMornings
                        Task {
                            let p = await askIf(want)
                            app.write([(LowChargeMorning.key, .string(want ? "1" : "0"))])
                            if !want { Reminders.shared.cancel(LowChargeMorning.id) }
                            show(!want ? "Low Charge mornings off" : p.denied ? Self.deniedLine : "Low Charge mornings on")
                        }
                    }
                }
                if recoverOn {
                    Rule(theme: theme).padding(.top, 22)
                    toggle("Bedtime reminder", "Half an hour before bedtime, before a hard day.", bedOn, theme) {
                        let want = !bedOn
                        Task {
                            let p = await askIf(want)
                            let on = want && p.granted
                            let o = JSONObject([("on", .bool(on)), ("at", .number((Date().timeIntervalSince1970 * 1000).rounded()))])
                            app.write([(key: ReminderTimes.bedtimeKey, value: .object(o))])
                            if !on { Reminders.shared.cancel("bedtime") }
                            show(on ? "Bedtime reminder on" : p.denied ? Self.deniedLine : "Bedtime reminder off")
                            NativeBridge.refresh(app, now: true)
                        }
                    }
                }
                Rule(theme: theme).padding(.top, 22)
                toggle("Sunday recap", "Sunday 19:00, your week in review.", recapOn, theme) {
                    let want = !recapOn
                    Task {
                        let p = await askIf(want)
                        app.write([("settings:weekRecap", .string(want ? "on" : "off"))])
                        if want { Reminders.shared.scheduleWeekRecap(app.records) } else { Reminders.shared.cancel("weekRecap") }
                        show(!want ? "Sunday recap off" : p.denied ? Self.deniedLine : "Sunday recap on")
                    }
                }
                notificationsNote(theme).padding(.top, 26)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
            .task { notifStatus = await Reminders.shared.permission(ask: false) }
        }
    }

    // MARK: Your normal (CycleNormal): a baseline that follows the cycle, off unless turned on

    private func cyclePage(_ theme: Theme) -> some View {
        let r = app.records, on = CycleNormal.isOn(r)
        return page("Your normal", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                toggle(CycleNormal.title, CycleNormal.note, on, theme) { cycleTap(on) }
                if let st = CycleNormal.status(r, today: app.day.today) {
                    Text(st).studio(13.5, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                }
                Rule(theme: theme).padding(.top, 22)
                Text(CycleNormal.explain).studio(13.5, 400).lineSpacing(2).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
                if let c = CycleNormal.chart(r, today: app.day.today) { CycleChartView(theme: theme, chart: c).padding(.top, 30) }
                Text(CycleNormal.privacy).studio(13.5, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 22)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    /// On: Apple Health is asked for cycle days (only now), then they are read. Off: the dates kept go.
    private func cycleTap(_ on: Bool) {
        if on {
            app.write([CycleNormal.set(on: false, records: app.records)])
            show("Your normal no longer follows your cycle")
            return
        }
        // Never into sample data: there is no cycle of yours to read there.
        guard !SampleData.isOn(app.records) else { show("Clear the sample data first"); return }
        once {
            let h = HealthReader.shared
            guard await h.connectCycle() else { show(h.message ?? "Apple Health is not available on this device."); return }
            app.write([CycleNormal.set(on: true, records: app.records)])
            await h.readCycle(app)
            show(CycleNormal.learned(app.records) ? "Your normal follows your cycle" : "On. Still learning your cycle")
        }
    }

    static let deniedLine = "Notifications are off for Uptempo. Turn them on in the iPhone\u{2019}s Settings."

    /// Asks only when a switch is being turned on.
    private func askIf(_ want: Bool) async -> (granted: Bool, denied: Bool) {
        guard want else { return (false, false) }
        return await askNotifications()
    }

    /// Asks for notifications (once; after that iOS answers for itself) and keeps the answer for the note.
    private func askNotifications() async -> (granted: Bool, denied: Bool) {
        let p = await Reminders.shared.permission(ask: true)
        let now = await Reminders.shared.permission(ask: false)
        notifStatus = now
        return (p.granted, now.denied)
    }

    /// Under the switches: why nothing arrives, with the way to fix it (Low Charge mornings is on
    /// from the start, but nothing goes out before notifications are allowed).
    @ViewBuilder private func notificationsNote(_ theme: Theme) -> some View {
        if let st = notifStatus, !st.granted {
            VStack(alignment: .leading, spacing: 10) {
                Text(st.denied ? Self.deniedLine : "Reminders need notifications.")
                    .studio(13, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                if st.denied {
                    small("Open iPhone Settings", theme) {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                    }
                } else {
                    small("Allow notifications", theme) {
                        Task { _ = await askNotifications(); NativeBridge.refresh(app, now: true) }
                    }
                }
            }
        }
    }

    private func toggle(_ title: String, _ note: String, _ on: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: tap) {
                HStack(spacing: 18) { TickCircle(on: on, theme: theme); Text(title).studio(13, 500).foregroundStyle(theme.ink); Spacer(minLength: 0) }.frame(minHeight: 24).tapArea(10)
            }
            .buttonStyle(.studio).accessibilityAddTraits(on ? [.isSelected] : []).padding(.top, 14)
            Text(note).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 26)
        }
    }

    private func backup(_ s: SettingsScreen, _ theme: Theme) -> some View {
        page(SettingsScreen.title("backup"), theme) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Copies all your data, to move or keep.").studio(14, 500).foregroundStyle(theme.ink)
                PillButton(title: "Export all data", theme: theme) {
                    // The share sheet, as the old app's Backup plugin: Files, iCloud Drive, AirDrop or Mail.
                    if let d = app.exportData() {
                        ShareSheet.share(d, filename: "uptempo-backup-\(app.day.today).json") { saved in
                            if saved { app.lastExportMs = app.day.nowMs; show("Backup saved") }
                            else { show("Not saved as a file: tap Export again and choose Save to Files") }
                        }
                    } else { show("Could not make the backup file. Try again.") }
                }
                .padding(.top, 16)
                Text(sentenceCase(SettingsScreen.lastExport(app.lastExportMs, nowMs: app.day.nowMs))).studio(13, 400).foregroundStyle(theme.ink.opacity(0.75)).padding(.top, 30)
                PlainRow(theme: theme, title: "Restore", sub: "Choose a backup file") { importing = true }
                    .padding(.top, 4)
                PlainRow(theme: theme, title: "Bring your history", sub: "From Hevy or Strong") { open("bringhistory") }
                if app.canUndoRestore {
                    PlainRow(theme: theme, title: "Undo last restore", sub: "Put back what was here before it") {
                        askUndoRestore = true
                    }
                    .confirmationDialog(RestoreUndo.undoTitle, isPresented: $askUndoRestore, titleVisibility: .visible) {
                        Button("Undo the restore", role: .destructive) { show(app.undoRestore()) }
                    } message: { Text(RestoreUndo.undoMessage) }
                }
                accountRow(theme)
                Rule(theme: theme)
                // Off unless switched on: the names of foods typed by hand that the list lacks (AppCore FoodWanted).
                if !FoodStore.list.foods.isEmpty {
                    growRow("Help grow the food list", "Sends only the names of foods it doesn\u{2019}t have yet", $foodNames, theme)
                }
                // The same for lifts added by typing a name the app does not know (AppCore LiftWanted).
                growRow("Help grow the exercise list", "Sends only the names of lifts it doesn\u{2019}t have yet", $liftNames, theme)
                PlainRow(theme: theme, title: "Clear the plan", sub: "Every session from today on \u{00B7} you can undo it") {
                    confirmClear = true
                }
                Rule(theme: theme)
                // What Start fresh would delete, on its own line, then the button in the red: never cut short.
                Text(s.counts).studio(13.5, 400).foregroundStyle(theme.ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                Button { confirmFresh = true } label: { LinkLabel("Start fresh").foregroundStyle(theme.bad) }
                    .buttonStyle(.studio).padding(.top, 12)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    private func units(_ s: SettingsScreen, _ theme: Theme) -> some View {
        page("Units", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                ForEach([("kg", "Kilograms"), ("lb", "Pounds")], id: \.0) { u in
                    pickRow(u.1, s.units.w == u.0, theme) { setUnits(w: u.0, d: s.units.d) }
                }
                ForEach([("km", "Kilometres"), ("mi", "Miles")], id: \.0) { u in
                    pickRow(u.1, s.units.d == u.0, theme) { setUnits(w: s.units.w, d: u.0) }
                }
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }
    /// The common choices sit on You itself (the pages stay for links).
    private func inlineHead(_ t: String, _ theme: Theme) -> some View {
        Text(t.uppercased()).studio(12, 500, tracking: 1.44).foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }
    private func youChoices(_ s: SettingsScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 40) { unitsInline(s, theme); pushInline(s, theme) }.padding(.top, 44)
    }
    private func unitsInline(_ s: SettingsScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            inlineHead("Units", theme)
            Rule(theme: theme)
            ForEach([("kg", "Kilograms"), ("lb", "Pounds")], id: \.0) { u in
                pickRow(u.1, s.units.w == u.0, theme) { setUnits(w: u.0, d: s.units.d) }
            }
            ForEach([("km", "Kilometres"), ("mi", "Miles")], id: \.0) { u in
                pickRow(u.1, s.units.d == u.0, theme) { setUnits(w: s.units.w, d: u.0) }
            }
        }
    }
    private func pushInline(_ s: SettingsScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            inlineHead("How hard to push", theme)
            Text(SettingsScreen.pushLine).studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14)
            Rule(theme: theme)
            ForEach(SettingsScreen.goalProfiles, id: \.key) { o in
                pickRow(o.label, s.goalProfile == o.key, theme) { app.write([("settings:goalProfile", .string(o.key))]) }
            }
        }
    }
    private func setUnits(w: String, d: String) {
        var o = app.records.object("settings:units") ?? JSONObject()
        o.setString("w", w); o.setString("d", d)
        app.write([("settings:units", .object(o))])
    }

    private func choice(_ id: String, _ title: String, _ opts: [(String, String)], _ now: String, _ theme: Theme, _ set: @escaping (String) -> Void) -> some View {
        page(title, theme) {
            VStack(alignment: .leading, spacing: 0) {
                if id == "push" { Text(SettingsScreen.pushLine).studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14) }
                Rule(theme: theme)
                ForEach(opts, id: \.0) { o in pickRow(o.1, now == o.0, theme) { set(o.0) } }
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    private func pickRow(_ label: String, _ on: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 0) {
                HStack(spacing: 18) { TickCircle(on: on, theme: theme); Text(label).studio(15, 500); Spacer() }
                    .foregroundStyle(theme.ink).frame(height: 56)
                Rule(theme: theme)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    // MARK: You, Apple Health, Account

    /// A label in capitals on the left, the value on a hairline to the right.
    private func formRow<C: View>(_ label: String, _ theme: Theme, @ViewBuilder _ field: () -> C) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Text(label.uppercased()).studio(12, 500, tracking: 1.0).foregroundStyle(theme.ink).frame(width: 122, alignment: .leading)
            VStack(spacing: 0) {
                field().frame(maxWidth: .infinity, minHeight: 40, alignment: .leading).padding(.leading, 8)
                Rule(theme: theme)
            }
        }
        .frame(minHeight: 48)
    }

    private func bodyMetrics(_ theme: Theme) -> some View {
        let r = app.records
        let today = app.day.today
        let std = r.string("settings:strengthStandardSex") ?? "male"
        return page(SettingsScreen.title("bodymetrics"), theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                formRow("Height (cm)", theme) {
                    TextField("", text: $bmHeight).accessibilityLabel("Height, centimetres").keyboardType(.decimalPad).font(Inter.font(16.5, 500)).foregroundStyle(theme.ink)
                }
                formRow("Year born", theme) {
                    TextField("", text: $bmYear, prompt: Text("optional").foregroundColor(theme.ink.opacity(0.35)))
                        .accessibilityLabel("Year born").keyboardType(.numberPad).font(Inter.font(16.5, 500)).foregroundStyle(theme.ink)
                        .onChange(of: bmYear) { birthYearTyped(r, today: today) }
                }
                .padding(.top, 4)
                formRow("Male or\nfemale", theme) {
                    Menu {
                        Button("Male") { app.write([("settings:strengthStandardSex", .string("male"))]) }
                        Button("Female") { app.write([("settings:strengthStandardSex", .string("female"))]) }
                    } label: {
                        HStack { Text(std == "female" ? "Female" : "Male").studio(16.5, 500); Spacer(); Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)) }
                            .foregroundStyle(theme.ink).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Male or female").accessibilityValue(std == "female" ? "Female" : "Male")
                }
                .padding(.top, 4)
                Text("Sets the figure on Train, your calories, your strength score, and a starting target when a goal has no number.").studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 14)
                formRow("Body fat %", theme) {
                    TextField("", text: $bmFat, prompt: Text("optional").foregroundColor(theme.ink.opacity(0.35))).accessibilityLabel("Body fat, percent")
                        .keyboardType(.decimalPad).font(Inter.font(16.5, 500)).foregroundStyle(theme.ink)
                }
                .padding(.top, 8)
                Text(BodyMetrics.note(r, today: today)).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 14)
                PillButton(title: "Save", theme: theme) {
                    guard let w = BodyMetrics.save(height: bmHeight, bodyFat: bmFat, records: r, today: today) else { show("Enter your height"); return }
                    let y = bmYear.trimmingCharacters(in: .whitespaces), now = Int(today.prefix(4)) ?? 2026
                    if !y.isEmpty, !(1900...(now - 10)).contains(Int(y) ?? 0) { show("Enter a year from 1900 to \(now - 10)"); return }
                    app.write([w]); show("Saved")
                }
                .padding(.top, 18)
                youChoices(SettingsScreen(records: r), theme)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
            .onAppear {
                let l = BodyMetrics.latest(r, asOf: today)
                bmHeight = l?.number("height").map(JS.str) ?? ""
                bmFat = l?.number("bodyFat").map(JS.str) ?? ""
                bmYear = r.string("settings:birthYear") ?? ""
            }
        }
    }

    /// Year born: a plausible year (1900 to ten years ago) is kept; cleared, the stored one goes.
    private func birthYearTyped(_ r: RecordBag, today: String) {
        let t = bmYear.trimmingCharacters(in: .whitespaces)
        let stored = r.string("settings:birthYear")
        if t.isEmpty {
            if stored != nil { app.write([("settings:birthYear", nil)]) }
            return
        }
        let now = Int(today.prefix(4)) ?? 2026
        guard let y = Int(t), y >= 1900, y <= now - 10, String(y) != stored else { return }
        app.write([("settings:birthYear", .string(String(y)))])
    }

    private func healthPage(_ theme: Theme) -> some View {
        let h = HealthReader.shared
        // The screenshot reads as a phone that read Health this morning (made-up time).
        let lastMs: Double? = h.lastSync ?? (Self.healthShot ? app.day.nowMs - 88 * 60_000 : nil)
        let last = lastMs.map { Date(timeIntervalSince1970: $0 / 1000).formatted(.verbatim("\(weekday: .abbreviated) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)", timeZone: .current, calendar: .current)) }
        let connected = h.connected || Self.healthShot
        return page("Apple Health", theme) {
            VStack(alignment: .leading, spacing: 12) {
                Rule(theme: theme).padding(.bottom, 10)
                // The device: its name, whether it is connected and when it was last read, then what is read.
                HStack(alignment: .center, spacing: 16) {
                    Image(systemName: "apple.logo").font(.system(size: 24)).foregroundStyle(theme.ink).frame(width: 30)
                        .overlay(alignment: .topTrailing) { Circle().fill(connected ? Color(hex: 0x2F9A62) : theme.line).frame(width: 7, height: 7).offset(x: 4, y: -4) }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DevicesPage.name).studio(17, 500)
                        Text(DevicesPage.status(connected: connected, lastRead: last)).studio(13.5, 500).foregroundStyle(theme.dim)
                    }
                }
                .accessibilityElement(children: .combine)
                if connected { Text(DevicesPage.reads).studio(13.5, 400) }
                if connected {
                    // As the old app's #deviceDetails: the icon row is the normal view; what was last
                    // read and the buttons sit behind "Connection details & troubleshooting".
                    DisclosureRow(theme: theme, title: "Connection details & troubleshooting", open: healthDetails) {
                        withAnimation(Motion.collapse.calm) { healthDetails.toggle() }
                    }
                    .padding(.top, 10)
                    if healthDetails {
                    Text("Read every time you open the app. To change what Uptempo can see, go to the Health app \u{2192} your profile \u{2192} Apps \u{2192} Uptempo.").studio(13.5, 400)
                    if let src = healthSources() { Text(src).studio(13.5, 400) }
                    if let scale = HealthMerge.scaleNote(app.records, seen: h.weightSeen, day: app.day) { Text(scale).studio(13.5, 400) }
                    // healthWriteToggle: settings:healthWrite, "on" or "off" (HealthWriter.swift).
                    let writeOn = HealthWorkout.on(app.records)
                    Button {
                        app.write([(key: HealthWorkout.settingKey, value: .object(JSONObject([("__raw", .string(writeOn ? "off" : "on"))])))])
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: writeOn ? "checkmark.square.fill" : "square").font(.system(size: 16, weight: .light))
                            Text("Send my workouts to Apple Health (counts toward Activity rings)").studio(13.5, 400).multilineTextAlignment(.leading)
                        }
                        .foregroundStyle(theme.ink).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio).accessibilityAddTraits(writeOn ? [.isSelected] : [])
                    if HealthWriter.shared.denied {
                        Text("Health is not letting Uptempo save workouts. Turn on Workouts and Active Energy in the Health app \u{2192} your profile \u{2192} Apps \u{2192} Uptempo.").studio(13.5, 400)
                    }
                    PillButton(title: h.busy ? "Reading\u{2026}" : "Read Apple Health now", theme: theme, size: .compact) {
                        readHealthNow(h)
                    }
                    }
                } else {
                    Text("Let Uptempo read your sleep, heart rate, breathing rate, steps and runs from Apple Health, including what your watch, ring and other apps put there. It fills days you have not logged yourself, and saves the workouts you log here to Health so they count toward your rings.").studio(13.5, 400)
                    PillButton(title: "Connect Apple Health", theme: theme, size: .compact) {
                        Task { await h.connect(recover: Sections.recoverOn(app.records)); if h.connected { await h.sync(app, days: 30) } }
                    }
                }
                if let m = h.message { Text(m).studio(12, 400).foregroundStyle(theme.dim) }
            }
            .foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    /// Read Apple Health now: says what happened (not "Read" for a read that was already going or
    /// could not reach Health).
    private func readHealthNow(_ h: HealthReader) {
        guard !h.busy else { show("Already reading Apple Health"); return }
        Task {
            let say = await h.sync(app, days: 14)
            if let say { show(say) }
            else if h.lastFailed { show("Could not read Apple Health. Unlock your phone and try again.") }
            else { show("Read Apple Health") }
        }
    }

    /// Which app wrote the last night that had one, and the apps behind the last week's runs.
    private func healthSources() -> String? {
        var sleep: String? = nil, runs: [String] = []
        for i in 0..<7 {
            let d = Day.shift(app.day.today, -i)
            guard let e = app.records.object("entry:\(d)") else { continue }
            if sleep == nil, let s = e.string("sleepSource") {
                sleep = "Sleep from \(s)" + (d == app.day.today ? " last night" : "") + (e.number("sleepingHR").map { ", lowest heart rate asleep \(JS.str(JS.round($0)))" } ?? "")
            }
            for r in e.objects("appleRuns") ?? [] { if let s = r.string("source"), !runs.contains(s) { runs.append(s) } }
        }
        var bits: [String] = []
        if let sleep { bits.append(sleep) }
        if !runs.isEmpty { bits.append("Runs from " + runs.joined(separator: ", ")) }
        return bits.isEmpty ? nil : bits.joined(separator: ". ") + "."
    }

    private func account(_ theme: Theme) -> some View {
        let c = SyncClient.shared
        return page(c.session == nil ? "Sign in" : "Account & backup", theme) {
            VStack(alignment: .leading, spacing: 0) {
                if let s = c.session {
                    line("Signed in", s.email ?? "", theme)
                    line("Last backed up", app.backupBusy ? "Syncing\u{2026}" : (c.backup.at.map { Date(timeIntervalSince1970: $0 / 1000).formatted(.dateTime.day().month(.abbreviated).hour().minute()) } ?? "not yet"), theme)
                    if !app.backupMessage.isEmpty {
                        // Offline is a quiet note (the session is kept and the next pass tries again).
                        Text(app.backupMessage).studio(13, 500).foregroundStyle(app.backupOffline ? theme.dim : theme.bad).padding(.top, 8)
                    }
                    HStack(spacing: 8) {
                        small("Back up now", theme) { backUpNow() }
                        small("Sign out", theme) { confirmSignOut = true }
                        // Hidden while account backup is off: the account holds the old app's
                        // backup, the only copy of the data off this phone (AUDIT should-fix 1).
                        if AppModel.backupOn { small("Delete account", theme, tint: theme.bad) { confirmDelete = true } }
                    }
                    .padding(.top, 14)
                    // The backup on the server is sealed with a password this phone has no key for
                    // (reset by email): nothing is deleted without the Start new backup tap.
                    if app.backupLocked {
                        if lockNotNow {
                            Button { lockNotNow = false } label: {
                                LinkLabel("Start a new backup\u{2026}").foregroundStyle(theme.ink)
                            }
                            .buttonStyle(.studio).padding(.top, 14)
                        } else {
                            Text("Your backup was locked with your old password. Start a new backup from this phone?")
                                .studio(14, 500).foregroundStyle(theme.ink).padding(.top, 16)
                            Text("This deletes the old backup on the server. The data on this phone is not touched. Changed your password on another phone? Sign out and sign in with the new one instead.")
                                .studio(12, 500).foregroundStyle(theme.ink.opacity(0.8)).padding(.top, 6)
                            HStack(spacing: 8) {
                                OutlinePill(title: "Start new backup", theme: theme, tint: theme.bad) {
                                    once {
                                        await app.startNewBackup()
                                        if !app.backupMessage.isEmpty { show("Could not back up") }
                                    }
                                }
                                small("Not now", theme) { lockNotNow = true }
                            }
                            .padding(.top, 10)
                        }
                    }
                    // Change password: the current one, then the new; the backup is sealed again.
                    if c.backupKey != nil && !app.backupLocked {
                        if changingPassword {
                            accountField("Current password", $password, secure: true, theme).padding(.top, 16)
                            accountField("New password (8+ characters)", $newPassword, secure: true, theme, kind: .newPassword).padding(.top, 6)
                            if !accountMsg.isEmpty { Text(accountMsg).studio(13, 500).foregroundStyle(theme.bad).padding(.top, 8) }
                            HStack(spacing: 8) {
                                small("Save new password", theme) {
                                    once {
                                        if let m = await c.changePassword(current: password, new: newPassword) { accountMsg = m; return }
                                        password = ""; newPassword = ""; accountMsg = ""; changingPassword = false
                                        await app.backupRun()
                                        show(app.backupMessage.isEmpty ? "Password changed" : "Password changed. The backup finishes next time.")
                                    }
                                }
                                small("Cancel", theme) { password = ""; newPassword = ""; accountMsg = ""; changingPassword = false }
                            }
                            .padding(.top, 10)
                        } else {
                            small("Change password", theme) { accountMsg = ""; changingPassword = true }.padding(.top, 10)
                        }
                    }
                    // Signed in before backup encryption: the password once more makes the key.
                    if c.backupKey == nil {
                        Text("Your backup is now encrypted with your password. Enter it once to keep backing up.")
                            .studio(13, 500).foregroundStyle(theme.ink.opacity(0.8)).padding(.top, 16)
                        accountField("Password", $password, secure: true, theme).padding(.top, 8)
                        if !accountMsg.isEmpty { Text(accountMsg).studio(13, 500).foregroundStyle(theme.bad).padding(.top, 8) }
                        small("Unlock backup", theme) {
                            once {
                                if let m = await c.unlock(password: password) { accountMsg = m; return }
                                password = ""; accountMsg = ""
                                await app.backupRun()
                                show(app.backupMessage.isEmpty ? "Backup encrypted" : "Could not back up")
                            }
                        }
                        .padding(.top, 10)
                    }
                } else {
                    accountField("Email", $email, secure: false, theme)
                    accountField("Password (8+ characters)", $password, secure: true, theme).padding(.top, 6)
                    // "Account created. Confirm it…" is good news: ink, not red.
                    if !accountMsg.isEmpty { Text(accountMsg).studio(13, 500).foregroundStyle(accountMsg.hasPrefix("Account created") ? theme.ink : theme.bad).padding(.top, 8) }
                    HStack(spacing: 0) {
                        PillButton(title: signingIn ? "Signing in\u{2026}" : "Sign in", theme: theme) { Task { await accountSignIn(create: false) } }
                            .disabled(signingIn)
                        if signingIn { BlinkHead(theme: theme, size: 30).padding(.leading, 12) }
                        Spacer()
                        Button { Task { await accountSignIn(create: true) } } label: {
                            LinkLabel("Create account").foregroundStyle(theme.ink)
                        }
                        .buttonStyle(.studio).padding(.trailing, 27)
                        .disabled(signingIn)
                    }
                    .padding(.top, 20)
                    Button { once { await forgotPassword() } } label: {
                        LinkLabel("Forgot password?").foregroundStyle(theme.ink)
                    }
                    .buttonStyle(.studio).padding(.top, 14)
                    Text("You don\u{2019}t need an account to use the app. Your backup is encrypted with your password; if you forget it, the backup can\u{2019}t be read.").studio(11, 500).foregroundStyle(theme.ink.opacity(0.8)).padding(.top, 8)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    /// Restore: the spinner is drawn first (the import runs on the main thread), then the file goes in.
    private func restore(_ u: URL) {
        guard !restoring else { return }
        restoring = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            let say = app.importBackup(u)
            restoring = false
            show(say)
        }
    }

    /// Back up now: says "Backed up" only for a pass that ran; one already going is left to finish.
    private func backUpNow() {
        guard !app.backupBusy else { show("Already backing up"); return }
        Task {
            let ok = await app.backupRun(force: true)
            if ok { show("Backed up") }
            else if app.cloudAsk != nil { return }
            else if app.backupOffline { show("Offline. Will try again later.") }
            else { show(app.backupMessage.isEmpty ? "Could not back up" : app.backupMessage) }
        }
    }

    private func accountField(_ ph: String, _ t: Binding<String>, secure: Bool, _ theme: Theme, kind: UITextContentType = .password) -> some View {
        VStack(spacing: 0) {
            Group {
                // The content type lets Passwords fill the sign-in and suggest a strong new password.
                if secure { SecureField("", text: t, prompt: Text(ph).foregroundColor(theme.ink.opacity(0.45))).textContentType(kind) }
                else { TextField("", text: t, prompt: Text(ph).foregroundColor(theme.ink.opacity(0.45))).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username) }
            }
            .font(Inter.font(15, 500)).foregroundStyle(theme.ink).padding(.leading, 10).frame(height: 44).accessibilityLabel(ph)
            Rule(theme: theme)
        }
    }

    private func accountSignIn(create: Bool) async {
        guard !signingIn else { return }
        let e = email.trimmingCharacters(in: .whitespaces)
        guard !e.isEmpty, password.count >= 8 else { accountMsg = "Enter your email and a password of 8+ characters"; return }
        signingIn = true
        let m = await SyncClient.shared.signIn(email: e, password: password, create: create)
        signingIn = false
        if let m { accountMsg = m; return }
        password = ""; accountMsg = ""; app.backupLocked = false; lockNotNow = false; show("Signed in")
        await app.backupRun()
    }

    /// Forgot password: Supabase emails a reset link that opens the account page (docs/account.html),
    /// where a new password is set. A password set there
    /// can't open the old encrypted backup; after signing in with it, Start new backup is offered.
    private func forgotPassword() async {
        let e = email.trimmingCharacters(in: .whitespaces)
        if let m = await SyncClient.shared.recover(email: e, redirect: SyncClient.accountPage) { accountMsg = m; return }
        accountMsg = ""; show("Check your email for a reset link.")
    }

    /// Pages that are words: where your data goes, legal, the version; and what is not ported.
    /// A note of 170 characters or more folds behind "Read more", as the old app's Settings does.
    private func textPage(_ id: String, _ theme: Theme) -> some View {
        let (title, paras) = textContent(id)
        return page(title, theme) {
            VStack(alignment: .leading, spacing: 12) {
                if id == "legal" {
                    legalPage(theme)
                } else {
                    ForEach(Array(paras.enumerated()), id: \.offset) { i, p in
                        if let h = p.0 { Text(h.uppercased()).studio(11, 500, tracking: 1.32).padding(.top, 8) }
                        if !p.1.isEmpty { readMore("\(id).\(i)", p.1, theme) }
                    }
                }
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 60)
        }
    }

    /// The old app's fold for a long Settings note: "Read more", underlined, opens it in place.
    @ViewBuilder private func readMore(_ key: String, _ text: String, _ theme: Theme) -> some View {
        if text.count < 170 || folds.contains(key) {
            Text(text).studio(14, 400).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        } else {
            Button { withAnimation(Motion.collapse.calm) { _ = folds.insert(key) } } label: {
                LinkLabel("Read more").foregroundStyle(theme.ink)
            }
            .buttonStyle(.studio)
        }
    }

    /// Legal: the note, then Terms and Privacy policy, each a fold that opens to the whole text
    /// in a ruled box (the old app's <details>).
    private func legalPage(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0).onAppear {
                #if DEBUG
                if UserDefaults.standard.string(forKey: "PMScreen") == "privacy" { folds.insert("Privacy policy") }
                #endif
            }
            Text(SettingsScreen.legalNote).studio(14, 400).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            let parts = [("Terms", SettingsScreen.terms), ("Privacy policy", SettingsScreen.privacy)]
            ForEach(parts.indices, id: \.self) { k in
                let name = parts[k].0, paras = parts[k].1
                let open = folds.contains(name)
                DisclosureRow(theme: theme, title: name, open: open) {
                    Haptics.play(.tick)
                    withAnimation(Motion.collapse.calm) { if open { folds.remove(name) } else { folds.insert(name) } }
                }
                .padding(.top, 12)
                if open {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(SettingsScreen.legalEffective).italic().studio(11, 500).opacity(0.7).padding(.vertical, 4)
                            ForEach(Array(paras.enumerated()), id: \.offset) { _, p in
                                Text(p.0).studio(13, 500).padding(.top, 10)
                                Text(p.1).studio(13, 500).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .foregroundStyle(theme.ink).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 400)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(theme.dim, lineWidth: 1))
                    .padding(.top, 8)
                }
            }
        }
    }

    private func legal() -> [(String?, String)] {
        var out: [(String?, String)] = [(nil, SettingsScreen.legalNote), ("Terms", "")]
        for t in SettingsScreen.terms { out.append((t.0, t.1)) }
        out.append(("Privacy", ""))
        for t in SettingsScreen.privacy { out.append((t.0, t.1)) }
        return out
    }

    private func textContent(_ id: String) -> (String, [(String?, String)]) {
            switch id {
            case "datagoes": return ("Where your data goes", SettingsScreen.dataGoes.map { (String?.none, $0) })
            case "legal": return ("Legal", legal())
            case "version": return ("Version", [(nil, "\(appName) \(app.version)")])
            default: return (id, [])
            }
    }

    /// The name on the Home Screen ("Uptempo", or "Uptempo β" for the side-by-side build).
    private var appName: String {
        let i = Bundle.main.infoDictionary
        return (i?["CFBundleDisplayName"] as? String) ?? (i?["CFBundleName"] as? String) ?? "Uptempo"
    }

    private func line(_ a: String, _ b: String, _ theme: Theme) -> some View {
        HStack { Text(a).studio(14, 400); Spacer(); Text(b).studio(14, 500) }.foregroundStyle(theme.ink)
    }
    private func small(_ t: String, _ theme: Theme, tint: Color? = nil, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).studio(13, 500).foregroundStyle(tint ?? theme.ink).padding(.horizontal, 14).frame(height: 34)
                .overlay(Capsule().strokeBorder(tint ?? theme.ink.opacity(0.5), lineWidth: 1)).tapArea(5)
        }
        .buttonStyle(.studio)
    }

}

/// A spinner over the page while something that takes a moment runs.
struct BusyOverlay: View {
    let text: String
    let theme: Theme
    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 12) {
                BlinkHead(theme: theme, size: 48)
                Text(text).studio(13, 500).foregroundStyle(theme.ink)
            }
            .padding(.horizontal, 26).padding(.vertical, 20)
            .background(RoundedRectangle(cornerRadius: 16).fill(theme.paper))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/* Settings › Look › Tabs shown: Fuel and Recover, each switched off by someone who does not plan to use it
   (AppCore Sections; SectionsApp.swift does the flip). Train, Plan and Progress have no switch. */
extension SettingsView {
    func sectionsPage(_ theme: Theme) -> some View {
        let fuel = Sections.fuelOn(app.records), recover = Sections.recoverOn(app.records)
        return page(Sections.title, theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                toggle("Fuel", Sections.fuelNote, fuel, theme) { app.setFuelSection(!fuel) }
                Rule(theme: theme).padding(.top, 22)
                toggle("Recover", Sections.recoverNote, recover, theme) { app.setRecoverSection(!recover) }
                Rule(theme: theme).padding(.top, 22)
                Text(Sections.keepNote).studio(13, 500).foregroundStyle(theme.dim)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 22)
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }
}

/// Resting heart rate over four weeks as dots, on a band that steps with the cycle (CycleNormal.Chart).
struct CycleChartView: View {
    let theme: Theme
    let chart: CycleNormal.Chart
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("RESTING HEART RATE \u{00B7} FOUR WEEKS").studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink)
            GeometryReader { geo in plot(geo.size.width, 96) }.frame(height: 96)
            Text("The band is your normal, which moves with the cycle.").studio(13.5, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chart.spoken)
    }

    private func plot(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(chart.bands.enumerated()), id: \.offset) { _, b in
                Rectangle().fill(theme.ink.opacity(0.22))
                    .frame(width: max(1, w * CGFloat(b.to - b.from)), height: max(4, h * CGFloat(b.hi - b.lo)))
                    .offset(x: w * CGFloat(b.from), y: h * CGFloat(1 - b.hi))
            }
            ForEach(Array(chart.dots.enumerated()), id: \.offset) { _, d in
                Circle().fill(theme.ink).frame(width: 5, height: 5).offset(x: w * CGFloat(d.x) - 2.5, y: h * CGFloat(1 - d.y) - 2.5)
            }
        }
        .frame(width: w, height: h, alignment: .topLeading)
    }
}
