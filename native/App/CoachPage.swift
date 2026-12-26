import SwiftUI
import UniformTypeIdentifiers
import AppCore
import Engine
import StoreCore

/* Settings › Coach: personal sync with an outside coach (CoachRun.swift). Needs the account
   (Account & backup). The coach key (make one, read or plans-only; the raw key shown once with
   Copy; the keys with Revoke), when the summary was last sent and that it is not encrypted, and
   what the coach sent: a plan (Accept / Not now / Turn it down) and change proposals (Accept /
   Turn down). Words from AppCore's CoachKey and CoachSync. */
struct CoachPage: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    let back: () -> Void
    @State private var scope: CoachKey.Scope = .read
    /// The key just made (shown once) and the scope it was made with.
    @State private var raw: String? = nil
    @State private var rawScope: CoachKey.Scope = .read
    @State private var making = false
    @State private var revoking: CoachKey.Key? = nil


    var body: some View {
        let theme = app.theme
        BigPage(theme: theme, band: settingsBand, title: "Coach", topInset: topInset, back: back) {
            VStack(alignment: .leading, spacing: 0) {
                if app.coachSignedIn {
                    signedIn(theme)
                } else {
                    signedOut(theme)
                }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, gutter).padding(.top, 48)
        }
        .task { await app.coachRun(force: true) }
        .confirmationDialog("Revoke this key?", isPresented: revokeShown, titleVisibility: .visible) {
            Button("Revoke", role: .destructive) { revokeNow() }
            Button("Cancel", role: .cancel) { revoking = nil }
        } message: { Text("Your coach can no longer send plans or read your summary with it.") }
    }

    private var revokeShown: Binding<Bool> {
        Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } })
    }
    private func revokeNow() {
        guard let k = revoking else { return }
        revoking = nil
        Task { await app.coachRevoke(k.id) }
    }

    // MARK: signed out

    private func signedOut(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CoachKey.signedOut + ".").studio(15, 500).fixedSize(horizontal: false, vertical: true)
            Text(CoachKey.intro).studio(14, 400).opacity(0.8).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            OutlinePill(title: "Account & backup", theme: theme) { app.settingsPath = ["backup", "account"] }.padding(.top, 14)
        }
    }

    // MARK: signed in

    @ViewBuilder private func signedIn(_ theme: Theme) -> some View {
        Text(CoachKey.intro).studio(14, 400).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        if !app.coachMessage.isEmpty {
            Text(app.coachMessage).studio(13, 500).foregroundStyle(theme.bad).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        heading("Coach key", theme)
        if let r = raw { shownKey(r, theme) } else { makeKey(theme) }
        keyList(theme)
        heading("Summary", theme)
        line("Last summary sent", lastSent, theme)
        Text(CoachKey.notEncrypted).studio(13, 400).opacity(0.8).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        if app.coach.readKey == true {
            small("Send now", theme) { sendNow() }.padding(.top, 12)
        }
        heading("From your coach", theme)
        fromCoach(theme)
    }

    private var lastSent: String {
        if app.coachBusy { return "Checking\u{2026}" }
        return CoachSync.lastSent(app.coach, day: app.day)
    }

    private func sendNow() {
        Task {
            let ok = await app.coachSend(force: true)
            app.showToast(ok ? "Summary sent" : "Could not send")
        }
    }

    private func heading(_ t: String, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(t.uppercased()).studio(12, 500, tracking: 1.44).padding(.top, 14)
        }
        .padding(.top, 26)
    }

    // MARK: the key

    private func makeKey(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(CoachKey.Scope.allCases, id: \.self) { s in
                scopeRow(s, theme)
            }
            PillButton(title: making ? "Making\u{2026}" : "Make a key", theme: theme) { make() }
                .padding(.top, 12)
                .disabled(making)
        }
        .padding(.top, 6)
    }

    private func scopeRow(_ s: CoachKey.Scope, _ theme: Theme) -> some View {
        Button { scope = s } label: {
            HStack(spacing: 14) {
                TickCircle(on: scope == s, theme: theme)
                Text(s.choice).studio(15, 500)
                Spacer(minLength: 0)
            }
            .frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityAddTraits(scope == s ? .isSelected : [])
    }

    private func make() {
        let s = scope
        making = true
        Task {
            let r = await app.coachMakeKey(s)
            making = false
            if let r { rawScope = s; raw = r }
        }
    }

    private func shownKey(_ r: String, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CoachKey.shownOnce).studio(13, 500).padding(.top, 10)
            Text(r).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(theme.dim, lineWidth: 1))
                .padding(.top, 8)
            Text(CoachKey.pasteLine(rawScope)).studio(13, 500).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            HStack(spacing: 8) {
                PillButton(title: "Copy", theme: theme, size: .compact) { copy(r) }
                small("Done", theme) { raw = nil }
            }
            .padding(.top, 12)
        }
    }

    /// The key and how to call with it, so the coach has everything in one paste.
    private func copy(_ r: String) {
        let c = SyncClient.shared
        // This phone only (no Universal Clipboard), gone after ten minutes.
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: CoachKey.instructions(raw: r, scope: rawScope, url: c.projectURL ?? "", apiKey: c.publicKey ?? "")]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
        app.showToast("Copied")
    }

    @ViewBuilder private func keyList(_ theme: Theme) -> some View {
        let keys = app.coachKeys ?? []
        if keys.isEmpty {
            Text(app.coachKeys != nil ? "No keys yet." : app.coachMessage.isEmpty ? "Reading your keys\u{2026}" : "Could not read your keys.").studio(13, 500).opacity(0.7).padding(.top, 14)
        } else {
            VStack(spacing: 0) {
                ForEach(keys) { k in keyRow(k, theme) }
            }
            .padding(.top, 14)
        }
    }

    private func keyRow(_ k: CoachKey.Key, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            Rule(theme: theme)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(k.scope.title).studio(14, 500)
                    Text(CoachKey.sub(k, day: app.day)).studio(12, 500).opacity(0.7)
                }
                Spacer(minLength: 0)
                small("Revoke", theme) { revoking = k }
            }
            .frame(minHeight: 58)
        }
    }

    // MARK: what the coach sent

    @ViewBuilder private func fromCoach(_ theme: Theme) -> some View {
        let plan = app.coach.pendingPlan
        let changes = app.coach.pendingChanges
        if let plan { planBlock(plan, theme) }
        ForEach(Array(changes.enumerated()), id: \.offset) { _, row in
            changeBlock(row, theme)
        }
        if plan == nil && changes.isEmpty {
            Text("Nothing waiting.").studio(14, 500).opacity(0.8).padding(.top, 10)
        }
        small(checkTitle, theme) { Task { await app.coachRun(force: true) } }.padding(.top, 14)
    }

    private var checkTitle: String { app.coachBusy ? "Checking\u{2026}" : "Check now" }

    private func planLines(_ plan: JSONObject) -> [String] {
        Array(PersonalSync.preview(plan, previous: app.coach.acceptedPlan, day: app.day, records: app.records, content: app.content).prefix(16))
    }
    private func note(_ plan: JSONObject) -> String? {
        guard let n = plan.string("change_note"), !n.isEmpty else { return nil }
        return n
    }

    private func planBlock(_ plan: JSONObject, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Plan from your coach").studio(11, 500, tracking: 1.32).opacity(0.6).padding(.top, 10)
            Text(plan.string("title") ?? "New plan").studio(24, 300, tracking: -0.6).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if let n = note(plan) {
                Text(n).studio(14, 500).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            ForEach(Array(planLines(plan).enumerated()), id: \.offset) { _, l in
                Text(l).studio(13, 400).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            HStack(spacing: 8) {
                PillButton(title: "Accept", theme: theme, size: .compact) { app.coachAcceptPlan() }
                small("Not now", theme) { app.coachSnooze(); app.showToast("It stays here") }
            }
            .padding(.top, 14)
            Button { app.coachRejectPlan() } label: {
                LinkLabel("Turn it down")
            }
            .buttonStyle(.studio).padding(.top, 12)
            Text("Accept changes today and the days ahead. Past days and today\u{2019}s finished session are never touched. Matches and days you locked stay.")
                .studio(12, 400).opacity(0.7).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
    }

    private func built(_ row: JSONObject) -> CoachChange.Change {
        CoachChange.build(row, records: app.records, today: app.day.today, nowMs: (Date().timeIntervalSince1970 * 1000).rounded(), content: app.content)
    }

    private func changeBlock(_ row: JSONObject, _ theme: Theme) -> some View {
        let c = built(row)
        return VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme).padding(.top, 14)
            Text(c.title).studio(16, 500).padding(.top, 12)
            if !c.note.isEmpty {
                Text(c.note).studio(13, 500).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            if let bad = c.bad {
                Text("Can\u{2019}t be applied: " + bad).studio(13, 500).foregroundStyle(theme.bad).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            } else {
                ForEach(Array(c.lines.enumerated()), id: \.offset) { _, l in
                    Text(l).studio(13, 400).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
            }
            HStack(spacing: 8) {
                if c.bad == nil {
                    PillButton(title: "Accept", theme: theme, size: .compact) { answer(row, accept: true) }
                }
                small("Turn down", theme) { answer(row, accept: false) }
            }
            .padding(.top, 12)
        }
    }

    /// Built again at the tap, so the writes carry the time of the tap.
    private func answer(_ row: JSONObject, accept: Bool) {
        let c = built(row)
        Task { await app.coachAnswer(c, accept: accept) }
    }

    // MARK: bits

    private func line(_ a: String, _ b: String, _ theme: Theme) -> some View {
        HStack { Text(a).studio(14, 400); Spacer(); Text(b).studio(14, 500) }.padding(.top, 12)
    }
    private func small(_ t: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).studio(13, 500).foregroundStyle(theme.ink).padding(.horizontal, 14).frame(height: 34)
                .overlay(Capsule().strokeBorder(theme.ink.opacity(0.5), lineWidth: 1)).tapArea(5)
        }
        .buttonStyle(.studio)
    }
}
