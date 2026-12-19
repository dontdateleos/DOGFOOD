import SwiftUI
import UniformTypeIdentifiers
import AppCore
import Engine
import Store
import StoreCore

/* Settings: the old app's Studio settings (the gear), minus cut features (CUTS.md). The list,
   then a page per row: Devices & recovery, Display, Notifications, Backup & data (Export all
   data through the share sheet, Restore from a file, Report a problem, Sync (personal), Start
   fresh), About. Words from AppCore's SettingsScreen. Sync (personal) shows once switched on: five
   taps on the Backup & data title, as in the old app. */
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @State private var toast: String? = nil
    @State private var exporting = false
    @State private var exportDoc: BackupDocument? = nil
    @State private var importing = false
    @State private var confirmFresh = false
    @State private var taps = 0
    @State private var picking = false
    @State private var email = ""
    @State private var password = ""
    @State private var syncMsg = ""
    @State private var pasteOpen = false
    @State private var pasteText = ""
    @State private var proposal: String? = nil
    @State private var bmHeight = ""
    @State private var bmFat = ""
    @State private var bmYear = ""
    @State private var bmNote: String? = nil
    @State private var accountMsg = ""
    @State private var confirmDelete = false
    /// A backup file picked for Restore, waiting for the confirmation.
    @State private var restoreURL: URL? = nil
    /// Legal's open folds ("Terms", "Privacy policy") and the notes opened past "Read more".
    @State private var folds: Set<String> = []

    var body: some View {
        let theme = app.theme
        let page = app.settingsPath.last ?? ""
        let s: SettingsScreen = {
            var s = SettingsScreen(records: app.records)
            if page == "about" {
                s.scoreLogSummary = ScoreReadouts.summary(app.scoreLog)
                s.weightsSummary = weightsReadout.summary
            }
            return s
        }()
        Group {
            switch page {
            case "": mainPage(theme)
            case "devices", "display", "about": rowsPage(page, s, theme)
            case "notifications": notifications(s, theme)
            case "backup": backup(s, theme)
            case "sync": sync(theme)
            case "appearance": AppearancePage(topInset: topInset, back: close)
            case "units": units(s, theme)
            case "bodymetrics": bodyMetrics(theme)
            case "health": healthPage(theme)
            case "account": account(theme)
            case "scorelog": scoreLogPage(theme)
            case "weights": weightsPage(theme)
            case "push": choice(page, "How hard to push", SettingsScreen.goalProfiles.map { ($0.key, $0.label) }, s.goalProfile, theme) { v in
                app.write([("settings:goalProfile", .string(v))]) }
            default: textPage(page, theme)
            }
        }
        // An opened section slides 44 pt in from the side it opens to (340 ms).
        .sectionSlide(depth: app.settingsPath.count)
        .overlay(alignment: .bottom) { if let t = toast { Toast(text: t, theme: theme) } }
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: "dogfood-backup-\(app.day.today).json") { r in
            if case .success = r { app.lastExportMs = app.day.nowMs; show("Exported") }
        }
        // One file picker for both: a backup file to restore, or the sync folder.
        .fileImporter(isPresented: Binding(get: { importing || picking }, set: { if !$0 { importing = false; picking = false } }),
                      allowedContentTypes: picking ? [.folder] : [.json, .plainText]) { r in
            let folder = picking
            importing = false; picking = false
            guard case .success(let url) = r else { return }
            if folder {
                do { try SyncClient.shared.setFolder(url); syncMsg = ""; show("Folder chosen") } catch { syncMsg = error.localizedDescription }
            } else { restoreURL = url }
        }
        .confirmationDialog(RestoreUndo.title, isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }), titleVisibility: .visible) {
            Button("Restore") { if let u = restoreURL { restoreURL = nil; show(app.importBackup(u)) } }
            Button("Cancel", role: .cancel) { restoreURL = nil }
        } message: { Text(RestoreUndo.message) }
        .confirmationDialog("Start fresh?", isPresented: $confirmFresh, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { app.startFresh(); app.settingsPath = []; show("Started fresh") }
        } message: { Text("This deletes everything on this phone for good. Export a backup first.") }
        .sheet(isPresented: $pasteOpen) { pasteSheet(theme) }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                Task {
                    do { try await SyncClient.shared.deleteAccount(); accountMsg = ""; show("Account deleted") }
                    catch { accountMsg = (error as? SyncError)?.text ?? error.localizedDescription }
                }
            }
        } message: { Text("This permanently deletes your account and every backup of your data on our server. The data on this phone is not touched.") }
        .sheet(isPresented: Binding(get: { proposal != nil }, set: { if !$0 { proposal = nil } })) { proposalSheet(theme) }
    }

    /// The Devices screenshot shows the connected state, as the web shot does (the simulator has no Health).
    #if DEBUG
    private static let healthShot = UserDefaults.standard.string(forKey: "PMScreen") == "health"
    #else
    private static let healthShot = false
    #endif
    @State private var healthDetails = false

    private func close() { if app.settingsPath.isEmpty { app.settingsOpen = false } else { app.settingsPath.removeLast() } }
    private func open(_ p: String) { app.settingsPath.append(p) }
    private func show(_ t: String) {
        toast = t
        Task { try? await Task.sleep(nanoseconds: 2_400_000_000); if toast == t { toast = nil } }
    }

    private func page<C: View>(_ title: String, subtitle: String? = nil, _ theme: Theme, @ViewBuilder _ c: @escaping () -> C) -> some View {
        BigPage(theme: theme, band: settingsBand, title: title, subtitle: subtitle, topInset: topInset, back: close, content: c)
    }

    private func mainPage(_ theme: Theme) -> some View {
        page("Settings", subtitle: "Your setup,\nyour way.", theme) {
            VStack(spacing: 0) {
                ForEach(SettingsScreen.main) { r in
                    ChevronRow(theme: theme, title: r.title, sub: r.sub, height: 64, subWeight: 500, lift: 4) { open(r.id) }
                }
            }
            .padding(.horizontal, gutter).padding(.top, 65)
        }
    }

    private func rowsPage(_ id: String, _ s: SettingsScreen, _ theme: Theme) -> some View {
        page(SettingsScreen.title(id), theme) {
            VStack(spacing: 0) {
                // The old app's .group-head: 12 pt capitals spaced 1.44, the line under in 15 pt at 78 %;
                // 73 pt tall, 53 without a line under.
                ForEach(s.rows(id)) { r in
                    let hasSub = !(r.sub ?? "").isEmpty
                    ChevronRow(theme: theme, title: r.title, sub: r.sub, height: hasSub ? 73 : 53, subSize: 15, subOpacity: 0.78,
                               lift: hasSub ? 0 : 2.5, titleSize: 12, titleTracking: 1.44, gap: 5) { open(r.id) }
                }
            }
            .padding(.horizontal, gutter).padding(.top, id == "devices" ? 56 : 85)
        }
    }

    private func notifications(_ s: SettingsScreen, _ theme: Theme) -> some View {
        page("Notifications", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                toggle("Workout reminders", "7:00 on days with a session.", s.workoutReminders, theme) {
                    // As the web's toggle: turning it on asks for notifications, and it stays on
                    // only if they are allowed; on, the next week's 7:00 nudges are scheduled (ReminderTimes.workouts).
                    let want = !s.workoutReminders
                    Task {
                        let on = want ? await Reminders.shared.permission(ask: true).granted : false
                        app.write([("settings:workoutReminders", .string(on ? "1" : "0"))])
                        show(on ? "Workout reminders enabled" : "Workout reminders are off")
                        NativeBridge.refresh(app, now: true)
                    }
                }
                toggle("Smart rest", "Rest time set by the lift.", s.smartRest, theme) {
                    app.write([("settings:smartRest", .string(s.smartRest ? "off" : "on"))]) }
            }
            .padding(.horizontal, gutter).padding(.top, 98)
        }
    }

    private func toggle(_ title: String, _ note: String, _ on: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: tap) {
                HStack(spacing: 18) { TickCircle(on: on, theme: theme); Text(title).studio(14, 500).foregroundStyle(theme.ink) }
            }
            .buttonStyle(.studio).padding(.top, 14)
            Text(note).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 26)
        }
    }

    private func backup(_ s: SettingsScreen, _ theme: Theme) -> some View {
        let sync = SyncClient.shared
        return page("Backup & data", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Copies all your data, to move or keep.").studio(14, 500).foregroundStyle(theme.ink)
                PillButton(title: "Export all data", theme: theme, height: 48, padding: 24, size: 11.5, tracking: 2.3) {
                    // The share sheet, as the old app's Backup plugin: Files, iCloud Drive, AirDrop or Mail.
                    if let d = app.exportData() {
                        ShareSheet.share(d, filename: "dogfood-backup-\(app.day.today).json") { saved in
                            if saved { app.lastExportMs = app.day.nowMs; show("Backup saved") }
                            else { show("Not saved as a file: tap Export again and choose Save to Files") }
                        }
                    }
                }
                .padding(.top, 16)
                Text(SettingsScreen.lastExport(app.lastExportMs, nowMs: app.day.nowMs)).studio(13, 400).foregroundStyle(theme.ink.opacity(0.75)).padding(.top, 30)
                ChevronRow(theme: theme, title: "Restore", sub: "Choose a backup file", height: 73, subSize: 13.5, subOpacity: 0.8) { importing = true }
                    .padding(.top, 4)
                if app.canUndoRestore {
                    ChevronRow(theme: theme, title: "Undo last restore", sub: "Put back what was here before it", height: 73, subSize: 13.5, subOpacity: 0.8) {
                        show(app.undoRestore())
                    }
                }
                ChevronRow(theme: theme, title: "Account & backup", sub: "Optional \u{00B7} not signed in", height: 73, subSize: 13.5, subOpacity: 0.8) { open("account") }
                ChevronRow(theme: theme, title: "Report a problem", sub: "Copy diagnostics \u{00B7} nothing is sent", height: 73, subSize: 13.5, subOpacity: 0.8) {
                    UIPasteboard.general.string = s.diagnostics(version: app.version, day: app.day); show("Diagnostics copied")
                }
                if sync.state.enabled {
                    ChevronRow(theme: theme, title: "Sync (personal)", sub: "On \u{00B7} " + (sync.session?.email.map { "signed in as " + $0 } ?? "not signed in"),
                               height: 73, subSize: 13.5, subOpacity: 0.8) { open("sync") }
                }
                Rule(theme: theme)
                HStack(spacing: 10) {
                    Button { confirmFresh = true } label: { Text("Start fresh\u{2026}").studio(13.5, 500).underline().foregroundStyle(Color(hex: 0xD4301C)) }
                        .buttonStyle(.studio)
                    Text(s.counts).studio(13.5, 400).foregroundStyle(theme.ink.opacity(0.7)).fixedSize()
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, gutter).padding(.top, 101)
        }
        .overlay(alignment: .topLeading) {
            // The hidden switch: five taps on the title turn personal sync on (and off).
            Color.clear.frame(width: 300, height: 70).contentShape(Rectangle()).offset(x: 20, y: topInset + 62)
                .onTapGesture {
                    taps += 1
                    if taps >= 5 {
                        taps = 0
                        var st = sync.state; st.enabled.toggle(); sync.state = st
                        show(st.enabled ? "Sync (personal) on" : "Sync (personal) off")
                    }
                }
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
            .padding(.horizontal, gutter).padding(.top, 98)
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
                Rule(theme: theme)
                ForEach(opts, id: \.0) { o in pickRow(o.1, now == o.0, theme) { set(o.0) } }
            }
            .padding(.horizontal, gutter).padding(.top, 98)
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
    }

    // MARK: Body metrics, Apple Health, Account & backup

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
        return page("Body metrics", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                formRow("Height (cm)", theme) {
                    TextField("", text: $bmHeight).keyboardType(.decimalPad).font(Inter.font(16.5, 500)).foregroundStyle(theme.ink)
                }
                formRow("Year born", theme) {
                    TextField("", text: $bmYear, prompt: Text("optional").foregroundColor(theme.ink.opacity(0.35)))
                        .keyboardType(.numberPad).font(Inter.font(16.5, 500)).foregroundStyle(theme.ink)
                        .onChange(of: bmYear) { if let y = Int(bmYear), y > 1900, String(y) != r.string("settings:birthYear") { app.write([("settings:birthYear", .string(String(y)))]) } }
                }
                .padding(.top, 4)
                formRow("Strength\nstandard", theme) {
                    Menu {
                        Button("Male") { app.write([("settings:strengthStandardSex", .string("male"))]) }
                        Button("Female") { app.write([("settings:strengthStandardSex", .string("female"))]) }
                    } label: {
                        HStack { Text(std == "female" ? "Female" : "Male").studio(16.5, 500); Spacer(); Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)) }
                            .foregroundStyle(theme.ink)
                    }
                }
                .padding(.top, 4)
                Text("Used to size a goal you leave blank.").studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 14)
                formRow("Body fat %", theme) {
                    TextField("", text: $bmFat, prompt: Text("optional").foregroundColor(theme.ink.opacity(0.35)))
                        .keyboardType(.decimalPad).font(Inter.font(16.5, 500)).foregroundStyle(theme.ink)
                }
                .padding(.top, 8)
                Text(bmNote ?? BodyMetrics.note(r, today: today)).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 14)
                PillButton(title: "Save", theme: theme, height: 48, padding: 24, size: 11.5, tracking: 2.3) {
                    guard let w = BodyMetrics.save(height: bmHeight, bodyFat: bmFat, records: r, today: today) else { show("Enter your height"); return }
                    app.write([w]); bmNote = nil; show("Body metrics updated")
                }
                .padding(.top, 18)
            }
            .padding(.horizontal, gutter).padding(.top, 100)
            .onAppear {
                let l = BodyMetrics.latest(r, asOf: today)
                bmHeight = l?.number("height").map(JS.str) ?? ""
                bmFat = l?.number("bodyFat").map(JS.str) ?? ""
                bmYear = r.string("settings:birthYear") ?? ""
            }
        }
    }

    private func healthPage(_ theme: Theme) -> some View {
        let h = HealthReader.shared
        let last = h.lastSync.map { Date(timeIntervalSince1970: $0 / 1000).formatted(.dateTime.weekday(.abbreviated).hour().minute()) }
        let connected = h.connected || Self.healthShot
        return page("Devices", theme) {
            VStack(alignment: .leading, spacing: 12) {
                Rule(theme: theme).padding(.bottom, 10)
                Image(systemName: "apple.logo").font(.system(size: 24)).foregroundStyle(theme.ink).padding(.leading, 15)
                    .overlay(alignment: .topTrailing) { Circle().fill(connected ? Color(hex: 0x2F9A62) : theme.line).frame(width: 7, height: 7).offset(x: 6, y: -4) }
                if connected {
                    // As the old app's #deviceDetails: the icon row is the normal view; what was last
                    // read and the buttons sit behind "Connection details & troubleshooting".
                    Button { withAnimation(Motion.collapse.animation) { healthDetails.toggle() } } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "triangle.fill").font(.system(size: 7)).opacity(0.65).rotationEffect(.degrees(healthDetails ? 180 : 90))
                            Text("Connection details & troubleshooting").studio(13, 500)
                        }
                        .foregroundStyle(theme.ink).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio).padding(.top, 24)
                    .accessibilityAddTraits(healthDetails ? .isSelected : [])
                    if healthDetails {
                    Text("Apple Health \u{00B7} connected" + (last.map { " \u{00B7} last read \($0)" } ?? "")).studio(13.5, 500)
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
                        .foregroundStyle(theme.ink).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    if HealthWriter.shared.denied {
                        Text("Health is not letting Uptempo save workouts. Turn on Workouts and Active Energy in the Health app \u{2192} your profile \u{2192} Apps \u{2192} Uptempo.").studio(13.5, 400)
                    }
                    PillButton(title: h.busy ? "Reading\u{2026}" : "Read Apple Health now", theme: theme, height: 40, padding: 18) {
                        Task { let say = await h.sync(app, days: 14); show(say ?? "Read Apple Health") }
                    }
                    }
                } else {
                    Text("Apple Health").studio(13.5, 500)
                    Text("Let Uptempo read your sleep, heart rate, breathing rate, steps and runs from Apple Health, including what your Oura and Garmin apps put there. It fills days you have not logged yourself, and saves the workouts you log here to Health so they count toward your rings.").studio(13.5, 400)
                    PillButton(title: "Connect Apple Health", theme: theme, height: 40, padding: 18) {
                        Task { await h.connect(); if h.connected { await h.sync(app, days: 30) } }
                    }
                }
                if let m = h.message { Text(m).studio(12, 400).foregroundStyle(theme.dim) }
            }
            .foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, gutter).padding(.top, 84)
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
        return page("Account", theme) {
            VStack(alignment: .leading, spacing: 0) {
                if let s = c.session {
                    line("Signed in", s.email ?? "", theme)
                    line("Last backed up", app.backupBusy ? "Syncing\u{2026}" : (c.backup.at.map { Date(timeIntervalSince1970: $0 / 1000).formatted(.dateTime.day().month(.abbreviated).hour().minute()) } ?? "not yet"), theme)
                    if !app.backupMessage.isEmpty { Text(app.backupMessage).studio(13, 500).foregroundStyle(Color(hex: 0xC0392B)).padding(.top, 8) }
                    HStack(spacing: 8) {
                        small("Back up now", theme) { Task { await app.backupRun(); show(app.backupMessage.isEmpty ? "Backed up" : "Could not back up") } }
                        small("Sign out", theme) { c.signOut(); app.backupMessage = ""; accountMsg = ""; show("Signed out. Your data stays on this phone.") }
                        // Hidden while account backup is off: the account holds the old app's
                        // backup, the only copy of the data off this phone (AUDIT should-fix 1).
                        if AppModel.backupOn { small("Delete account", theme) { confirmDelete = true } }
                    }
                    .padding(.top, 14)
                } else {
                    accountField("Email", $email, secure: false, theme)
                    accountField("Password (8+ characters)", $password, secure: true, theme).padding(.top, 6)
                    if !accountMsg.isEmpty { Text(accountMsg).studio(13, 500).foregroundStyle(Color(hex: 0xC0392B)).padding(.top, 8) }
                    HStack(spacing: 0) {
                        PillButton(title: "Sign in", theme: theme, height: 48, padding: 50, size: 11.5, tracking: 2.3) { Task { await accountSignIn(create: false) } }
                        Spacer()
                        Button { Task { await accountSignIn(create: true) } } label: {
                            Text("Create account").studio(15, 500).underline().foregroundStyle(theme.ink)
                        }
                        .buttonStyle(.studio).padding(.trailing, 27)
                    }
                    .padding(.top, 20)
                    Text("The app works fully without one.").studio(11, 500).foregroundStyle(theme.ink.opacity(0.8)).padding(.top, 8)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 83)
        }
    }

    private func accountField(_ ph: String, _ t: Binding<String>, secure: Bool, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            Group {
                if secure { SecureField("", text: t, prompt: Text(ph).foregroundColor(theme.ink.opacity(0.45))) }
                else { TextField("", text: t, prompt: Text(ph).foregroundColor(theme.ink.opacity(0.45))).keyboardType(.emailAddress).textInputAutocapitalization(.never).textContentType(.emailAddress) }
            }
            .font(Inter.font(15, 500)).foregroundStyle(theme.ink).padding(.leading, 10).frame(height: 42)
            Rule(theme: theme)
        }
    }

    private func accountSignIn(create: Bool) async {
        let e = email.trimmingCharacters(in: .whitespaces)
        guard !e.isEmpty, password.count >= 8 else { accountMsg = "Enter your email and a password of 8+ characters"; return }
        if let m = await SyncClient.shared.signIn(email: e, password: password, create: create) { accountMsg = m; return }
        password = ""; accountMsg = ""; show("Signed in")
        await app.backupRun()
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
            Button { withAnimation(Motion.collapse.animation) { _ = folds.insert(key) } } label: {
                Text("Read more").studio(14, 500).underline().foregroundStyle(theme.ink)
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
                Button {
                    Haptics.play(.tick)
                    withAnimation(Motion.collapse.animation) { if open { folds.remove(name) } else { folds.insert(name) } }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrowtriangle.right.fill").font(.system(size: 9)).rotationEffect(.degrees(open ? 90 : 0))
                        Text(name).studio(16, 500)
                        Spacer()
                    }
                    .foregroundStyle(theme.ink).frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 18)
                .accessibilityAddTraits(open ? .isSelected : [])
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

    private var weightsReadout: ScoreReadouts.Weights {
        ScoreReadouts.weights(Readings.inputs(day: app.day, records: app.records, content: app.content), today: app.day.today,
                              labels: app.content.componentLabels)
    }

    /// Why the score moved: each time today's number moved, when, from what to what, and why.
    private func scoreLogPage(_ theme: Theme) -> some View {
        let moves = ScoreReadouts.moves(app.scoreLog, timeZone: app.day.timeZone)
        return page("Score changes", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme).padding(.bottom, moves.isEmpty ? 12 : 4)
                if moves.isEmpty {
                    Text("The score has not changed today.").studio(14, 500).lineSpacing(2.6)
                } else {
                    ForEach(Array(moves.enumerated()), id: \.offset) { i, m in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.when).studio(12, 500)
                            Text(m.what).studio(12, 500)
                        }
                        .padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) { if i < moves.count - 1 { Rule(theme: theme) } }
                    }
                }
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 96.5)
        }
    }

    /// What the score is made of: each part's weight now, against where it started.
    private func weightsPage(_ theme: Theme) -> some View {
        let w = weightsReadout
        return page("The score", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme).padding(.bottom, 13)
                ForEach(w.rows ?? [], id: \.key) { r in
                    HStack(spacing: 8) {
                        Text(r.label).studio(13, 500).opacity(0.75)
                        Spacer()
                        Text("\(r.pct)%").studio(13, 500)
                        Text(r.arrow).studio(13, 500).frame(width: 14)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.line)
                            Capsule().fill(theme.ink).frame(width: g.size.width * CGFloat(r.toPct) / 100)
                            Rectangle().fill(theme.ink).frame(width: 1, height: 9).offset(x: g.size.width * CGFloat(r.fromPct) / 100)
                        }
                    }
                    .frame(height: 3).padding(.top, 3).padding(.bottom, 9)
                }
                Text(w.note).studio(14, 500).lineSpacing(2.6).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, w.rows == nil ? 0 : 8)
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 83)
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
            case "version": return ("Version", [(nil, "Uptempo \u{03B2} \(app.version)"), (nil, "The Swift app, built beside the current one.")])
            case "account": return ("Account & backup", [(nil, "Optional. Keeps a copy for a new phone.")])
            case "health": return ("Connect devices", [(nil, "Apple Health is not connected in the Swift app yet. Your mornings come from what you log.")])
            case "bodymetrics": return ("Body metrics", [(nil, "Height, year born and body fat are kept from your backup. Editing them is not in the Swift app yet.")])
            default: return (id, [])
            }
    }

    // MARK: Sync (personal)

    private func sync(_ theme: Theme) -> some View {
        let c = SyncClient.shared
        let st = c.state
        return page("Sync (personal)", theme) {
            VStack(alignment: .leading, spacing: 12) {
                if let s = c.session {
                    line("Cloud", s.email ?? "signed in", theme)
                } else {
                    line("Cloud sign-in", c.cloudConfigured ? "" : "not set up in this build", theme)
                    if c.cloudConfigured {
                        TextField("Email", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                            .font(Inter.font(15, 400)).padding(10).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line))
                        SecureField("Password (8+ characters)", text: $password).textContentType(.password)
                            .font(Inter.font(15, 400)).padding(10).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line))
                        HStack(spacing: 10) {
                            small("Sign in", theme) { Task { await signIn(create: false) } }
                            small("Create account", theme) { Task { await signIn(create: true) } }
                        }
                    }
                    line("Or a OneDrive folder", c.folderName ?? "No folder chosen", theme)
                }
                if !syncMsg.isEmpty { Text(syncMsg).studio(13, 500).foregroundStyle(Color(hex: 0xD4301C)) }
                if let at = st.lastExportAt {
                    line("Last export", Date(timeIntervalSince1970: at / 1000).formatted(date: .abbreviated, time: .shortened), theme)
                }
                FlowButtons {
                    if c.session == nil { small(c.folderName == nil ? "Choose folder" : "Change folder", theme) { picking = true } }
                    small("Export now", theme) { Task { await exportNow() } }
                    small("Check for plan", theme) { Task { await checkPlan() } }
                    small("Paste a plan", theme) { pasteOpen = true }
                    if c.session != nil { small("Sign out", theme) { c.signOut(); syncMsg = ""; show("Signed out") } }
                    small("Turn off", theme) { var s = c.state; s.enabled = false; c.state = s; app.settingsPath.removeLast(); show("Sync (personal) off") }
                }
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 98)
        }
    }

    private func line(_ a: String, _ b: String, _ theme: Theme) -> some View {
        HStack { Text(a).studio(14, 400); Spacer(); Text(b).studio(14, 500) }.foregroundStyle(theme.ink)
    }
    private func small(_ t: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).studio(13, 500).foregroundStyle(theme.ink).padding(.horizontal, 14).frame(height: 34)
                .overlay(Capsule().strokeBorder(theme.ink.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.studio)
    }

    private func signIn(create: Bool) async {
        if let m = await SyncClient.shared.signIn(email: email, password: password, create: create) { syncMsg = m; return }
        password = ""; syncMsg = ""; show("Signed in")
        await checkPlan(); await exportNow()
    }

    private func exportNow() async {
        let c = SyncClient.shared
        let v = PersonalSync.buildExport(state: c.state, day: app.day, records: app.records, content: app.content,
                                         nowISO: ISO8601DateFormatter().string(from: app.clock.now))
        do { try await c.writeExport(v); syncMsg = ""; show("Exported") } catch { syncMsg = (error as? SyncError)?.text ?? error.localizedDescription }
    }

    private func checkPlan() async {
        let c = SyncClient.shared
        do {
            guard let text = try await c.readPlan() else { show("No plan yet"); return }
            take(text)
        } catch { syncMsg = (error as? SyncError)?.text ?? error.localizedDescription }
    }

    /// A plan's text: checked, then shown as a proposal if it is new.
    private func take(_ text: String) {
        let c = SyncClient.shared
        var st = c.state
        if let why = PersonalSync.check(text, state: &st) { c.state = st; syncMsg = why; return }
        c.state = st
        if let p = st.pending { syncMsg = ""; proposal = p } else { show("No new plan") }
    }

    private func pasteSheet(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste a plan").studio(22, 400)
            Text("Paste the plan JSON your coach wrote. It is checked first, then shown as a proposal you can accept or revert.").studio(13, 400)
            TextEditor(text: $pasteText).font(.system(size: 12, design: .monospaced)).frame(height: 200)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line))
            HStack {
                small("Check plan", theme) { pasteOpen = false; take(pasteText) }
                small("Cancel", theme) { pasteOpen = false }
            }
        }
        .foregroundStyle(theme.ink).padding(gutter).presentationDetents([.large])
    }

    private func proposalSheet(_ theme: Theme) -> some View {
        let c = SyncClient.shared
        let plan = proposal.flatMap { try? JSONParser.parse($0).object }
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(plan?.string("title") ?? "New plan").studio(22, 400)
                if let n = plan?.string("change_note"), !n.isEmpty { Text(n).studio(13, 400) }
                ForEach(plan.map { PersonalSync.summary($0, today: app.day.today) } ?? [], id: \.self) { Text($0).studio(13, 400) }
                HStack {
                    small("Accept", theme) {
                        guard let plan else { return }
                        var st = c.state
                        let prev = st.accepted.flatMap { try? JSONParser.parse($0).object }
                        let a = PersonalSync.accept(plan, previous: prev, day: app.day, records: app.records, content: app.content)
                        app.write(a.writes)
                        st.accepted = proposal; st.pending = nil; st.proposal = "accepted"
                        st.acceptedId = plan.string("id"); st.acceptedUpdatedAt = plan.string("updated_at"); st.acceptedRevision = plan.number("revision")
                        c.state = st; proposal = nil
                        show("\(a.applied) session\(a.applied == 1 ? "" : "s") planned")
                    }
                    small("Not now", theme) { proposal = nil }
                    small("Reject", theme) {
                        var st = c.state; st.rejectedUpdatedAt = plan?.string("updated_at"); st.pending = nil; st.proposal = "rejected"; c.state = st; proposal = nil
                    }
                }
                Text("Accept changes today and the days ahead. Past days and today\u{2019}s finished session are never touched.").studio(12, 400).opacity(0.7)
            }
            .foregroundStyle(theme.ink).padding(gutter)
        }
    }
}

/// Buttons that wrap onto the next line.
struct FlowButtons<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        FlowLayout(spacing: 8) { content() }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 346
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x + z.width > w, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += z.width + spacing; row = max(row, z.height)
        }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x + z.width > b.maxX, x > b.minX { x = b.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += z.width + spacing; row = max(row, z.height)
        }
    }
}

/// The backup as a file for the share sheet / Files.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
