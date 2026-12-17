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

    var body: some View {
        let theme = app.theme
        let s = SettingsScreen(records: app.records)
        let page = app.settingsPath.last ?? ""
        Group {
            switch page {
            case "": mainPage(theme)
            case "devices", "display", "about": rowsPage(page, s, theme)
            case "notifications": notifications(s, theme)
            case "backup": backup(s, theme)
            case "sync": sync(theme)
            case "appearance": choice(page, "Appearance", [("white", "White"), ("black", "Studio Black")], s.theme, theme) { v in
                app.themeOverride = nil; app.write([("studio:mode", .string(v))]) }
            case "units": units(s, theme)
            case "push": choice(page, "How hard to push", SettingsScreen.goalProfiles.map { ($0.key, $0.label) }, s.goalProfile, theme) { v in
                app.write([("settings:goalProfile", .string(v))]) }
            default: textPage(page, theme)
            }
        }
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
            } else { show(app.importBackup(url)) }
        }
        .confirmationDialog("Start fresh?", isPresented: $confirmFresh, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { app.startFresh(); app.settingsPath = []; show("Started fresh") }
        } message: { Text("This deletes everything on this phone for good. Export a backup first.") }
        .sheet(isPresented: $pasteOpen) { pasteSheet(theme) }
        .sheet(isPresented: Binding(get: { proposal != nil }, set: { if !$0 { proposal = nil } })) { proposalSheet(theme) }
    }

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
                    ChevronRow(theme: theme, title: r.title, sub: r.sub, height: 64) { open(r.id) }
                }
            }
            .padding(.horizontal, gutter).padding(.top, 61)
        }
    }

    private func rowsPage(_ id: String, _ s: SettingsScreen, _ theme: Theme) -> some View {
        page(SettingsScreen.title(id), theme) {
            VStack(spacing: 0) {
                ForEach(s.rows(id)) { r in
                    ChevronRow(theme: theme, title: r.title, sub: r.sub, height: 73, subOpacity: 0.8) { open(r.id) }
                }
            }
            .padding(.horizontal, gutter).padding(.top, id == "devices" ? 72 : 110)
        }
    }

    private func notifications(_ s: SettingsScreen, _ theme: Theme) -> some View {
        page("Notifications", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                toggle("Workout reminders", "A nudge on days with a session.", s.workoutReminders, theme) {
                    app.write([("settings:workoutReminders", .string(s.workoutReminders ? "off" : "on"))]) }
                toggle("Smart rest", "Rest time set by the lift.", s.smartRest, theme) {
                    app.write([("settings:smartRest", .string(s.smartRest ? "off" : "on"))]) }
            }
            .padding(.horizontal, gutter).padding(.top, 117)
        }
    }

    private func toggle(_ title: String, _ note: String, _ on: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: tap) {
                HStack(spacing: 18) { TickCircle(on: on, theme: theme); Text(title).studio(14, 500).foregroundStyle(theme.ink) }
            }
            .buttonStyle(.plain).padding(.top, 14)
            Text(note).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 26)
        }
    }

    private func backup(_ s: SettingsScreen, _ theme: Theme) -> some View {
        let sync = SyncClient.shared
        return page("Backup & data", theme) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Copies all your data, to move or keep.").studio(14, 500).foregroundStyle(theme.ink)
                PillButton(title: "Export all data", theme: theme, height: 48, padding: 24, size: 11.5, tracking: 2.3) {
                    if let d = app.exportData() { exportDoc = BackupDocument(data: d); exporting = true }
                }
                .padding(.top, 16)
                Text(SettingsScreen.lastExport(app.lastExportMs, nowMs: app.day.nowMs)).studio(13, 400).foregroundStyle(theme.ink.opacity(0.75)).padding(.top, 30)
                ChevronRow(theme: theme, title: "Restore", sub: "Choose a backup file", height: 73, subSize: 14.5, subOpacity: 0.8) { importing = true }
                    .padding(.top, 4)
                ChevronRow(theme: theme, title: "Account & backup", sub: "Optional \u{00B7} not signed in", height: 73, subSize: 14.5, subOpacity: 0.8) { open("account") }
                ChevronRow(theme: theme, title: "Report a problem", sub: "Copy diagnostics \u{00B7} nothing is sent", height: 73, subSize: 14.5, subOpacity: 0.8) {
                    UIPasteboard.general.string = s.diagnostics(version: app.version, day: app.day); show("Diagnostics copied")
                }
                if sync.state.enabled {
                    ChevronRow(theme: theme, title: "Sync (personal)", sub: "On \u{00B7} " + (sync.session?.email.map { "signed in as " + $0 } ?? "not signed in"),
                               height: 73, subSize: 14.5, subOpacity: 0.8) { open("sync") }
                }
                Rule(theme: theme)
                HStack(spacing: 10) {
                    Button { confirmFresh = true } label: { Text("Start fresh\u{2026}").studio(13.5, 500).underline().foregroundStyle(Color(hex: 0xD4301C)) }
                        .buttonStyle(.plain)
                    Text(s.counts).studio(13.5, 400).foregroundStyle(theme.ink.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, gutter).padding(.top, 117)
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
            .padding(.horizontal, gutter).padding(.top, 117)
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
            .padding(.horizontal, gutter).padding(.top, 117)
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
        .buttonStyle(.plain)
    }

    /// Pages that are words: where your data goes, legal, the version; and what is not ported.
    private func textPage(_ id: String, _ theme: Theme) -> some View {
        let (title, paras) = textContent(id)
        return page(title, theme) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(paras.enumerated()), id: \.offset) { _, p in
                    if let h = p.0 { Text(h.uppercased()).studio(11, 500, tracking: 1.32).padding(.top, 8) }
                    if !p.1.isEmpty { Text(p.1).studio(14, 400).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
                }
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 60)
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
            case "version": return ("Version", [(nil, "Pacemade \u{03B2} \(app.version)"), (nil, "The Swift app, built beside the current one.")])
            case "account": return ("Account & backup", [(nil, "The cloud backup account is not in the Swift app yet. Export all data keeps a copy in the meantime.")])
            case "health": return ("Connect devices", [(nil, "Apple Health is not connected in the Swift app yet. Your mornings come from what you log.")])
            case "bodymetrics": return ("Body metrics", [(nil, "Height, year born and body fat are kept from your backup. Editing them is not in the Swift app yet.")])
            case "scorelog", "weights": return (id == "scorelog" ? "Why the score moved" : "What the score is made of",
                                                 [(nil, "The score readouts are not in the Swift app yet.")])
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
            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 117)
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
        .buttonStyle(.plain)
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
