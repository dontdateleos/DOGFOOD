import SwiftUI
import UIKit
import AppCore
import Engine
import StoreCore

/* Quick log: paste a workout from Notes or type it, check what was read, save. The reading is
   AppCore's QuickLog; a line it can't place is marked here and stays in the note after the save. */
struct QuickLogSheet: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var yesterday = false
    @State private var log: QuickLog? = nil
    @State private var names: QuickNames? = nil
    @State private var swapped: Set<String> = []
    @State private var picking: QuickLog.Entry? = nil
    @FocusState private var typing: Bool

    private var today: Today {
        let d = yesterday ? Day.shift(app.day.today, -1) : app.day.today
        var t = QuickLog.session(day: AppDay(today: d, nowMs: app.day.nowMs, timeZone: app.day.timeZone), records: app.records, content: app.content)
        t.learned = app.learned
        return t
    }
    private func read() {
        let t = today
        let n = names ?? QuickNames(t)
        names = n
        log = QuickLog(app.quickNote, t, names: n, swapped: swapped)
    }

    var body: some View {
        @Bindable var app = app
        let theme = app.theme
        ZStack {
            StudioSheetFrame(title: "Quick log", gap: 60, titleSize: 30, close: { typing = false; close() }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            day("Today", false, theme)
                            day("Yesterday", true, theme)
                            Spacer()
                            // The system's own Paste button: no "allow paste" question each time.
                            PasteButton(payloadType: String.self) { s in
                                guard let t = s.first else { return }
                                Task { @MainActor in
                                    app.quickNote = app.quickNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? t : app.quickNote + "\n" + t
                                    typing = false
                                }
                            }
                            .labelStyle(.titleAndIcon).buttonBorderShape(.capsule)
                            // Its words are white whatever the theme, so never on cream.
                            .tint(theme.mode == .black ? Color(hex: 0x4A4A4A) : theme.ink)
                        }
                        .padding(.top, 8)
                        note($app.quickNote, theme)
                        if let log { rows(log, theme) }
                    }
                    .padding(.bottom, 44)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .bottom) { BottomScrim(theme: theme, height: 36, solid: 1) }
                let n = log?.ready.count ?? 0
                PillButton(title: log?.button ?? "Save", theme: theme, size: .wide, action: save)
                    .opacity(n == 0 ? 0.35 : 1).disabled(n == 0)
                    .padding(.top, 12)
            }
            if let e = picking {
                SheetScrim { picking = nil }
                PickListSheet(title: "Which lift?", lead: "\u{201C}\(e.typed)\u{201D} will be remembered.", items: lifts, search: true,
                              pick: { keep(e.typed, as: $0.title); picking = nil }, close: { picking = nil })
                    .transition(.move(edge: .bottom))
            }
        }
        .onAppear { read() }
        .task(id: app.quickNote) {
            // A moment after the last key, so long notes don't slow the typing.
            try? await Task.sleep(for: .milliseconds(180))
            if !Task.isCancelled { read() }
        }
    }

    private var lifts: [PickListSheet.Item] {
        (log.map { LogSheet($0.today).liftNames } ?? []).map { .init(id: $0, title: $0, sub: "") }
    }

    private func day(_ label: String, _ on: Bool, _ theme: Theme) -> some View {
        Button { yesterday = on; names = nil; read() } label: { ChipLabel(label: label, on: yesterday == on, theme: theme) }
            .buttonStyle(.studio)
            .accessibilityAddTraits(yesterday == on ? [.isSelected] : [])
    }

    private func note(_ text: Binding<String>, _ theme: Theme) -> some View {
        TextEditor(text: text)
            .font(Inter.font(17, 400)).foregroundStyle(theme.ink).tint(theme.ink)
            .scrollContentBackground(.hidden)
            .autocorrectionDisabled()
            .focused($typing)
            .frame(minHeight: 150, maxHeight: 260)
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text("Bench 80kg 3x8\nSquat 100x5, 100x5, 105x3\nPull ups 10, 8, 6")
                        .font(Inter.font(17, 400)).foregroundStyle(theme.dim)
                        .padding(.top, 8).padding(.leading, 5).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .padding(10)
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(theme.line, lineWidth: 1))
            .padding(.top, 14)
            .accessibilityLabel("Your workout")
    }

    @ViewBuilder private func rows(_ log: QuickLog, _ theme: Theme) -> some View {
        if !log.entries.isEmpty {
            Text("CHECK IT").micro().foregroundStyle(theme.ink).padding(.top, 26).padding(.bottom, 8)
            Rule(theme: theme)
            ForEach(log.entries) { e in
                row(e, log, theme)
                Rule(theme: theme)
            }
        }
        if !log.skipped.isEmpty {
            Text("Left out: " + log.skipped.joined(separator: " \u{00B7} ")).studio(13, 400).foregroundStyle(theme.dim)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
    }

    private func row(_ e: QuickLog.Entry, _ log: QuickLog, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(e.lift ?? e.typed).studio(19, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            if let p = e.problem {
                Text(p).studio(13, 500).foregroundStyle(theme.bad)
            } else {
                Text(log.line(e) + (e.replaces ? " \u{00B7} replaces what you logged" : "")).studio(14, 400).foregroundStyle(theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if e.lift == nil {
                TrainChipLayout(spacing: 6) {
                    if case .maybe(let m) = e.match {
                        Button { keep(e.typed, as: m) } label: { ChipLabel(label: m + "?", on: true, theme: theme) }.buttonStyle(.studio)
                            .accessibilityLabel("Yes, \(m)")
                    }
                    Button { typing = false; picking = e } label: { ChipLabel(label: "Pick lift", on: false, theme: theme, marked: true) }.buttonStyle(.studio)
                }
                .padding(.top, 8)
            }
            if let o = e.other, e.problem == nil {
                Button {
                    if swapped.contains(e.raw) { swapped.remove(e.raw) } else { swapped.insert(e.raw) }
                    Haptics.play(.tick); read()
                } label: { ChipLabel(label: "Or " + log.line(o, bodyweight: e.bodyweight) + "?", on: false, theme: theme) }
                    .buttonStyle(.studio).padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
    }

    private func keep(_ typed: String, as lift: String) {
        app.write([QuickNames.remember(typed, as: lift, records: app.records)])
        Haptics.play(.tick)
        names = nil; read()
    }

    private func save() {
        read()   // the last keys typed
        guard let q = log, !q.ready.isEmpty else { return }
        typing = false
        let sr = app.readings.sr
        let live = !yesterday
        let writes = q.save(nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(), morningScore: live && sr.available ? sr.shown : nil)
        app.write(writes)
        Haptics.play(.success)
        if live { app.logRest = nil; app.logRestPicked = nil; app.logOpenedAt = [:]; LiveSession.end() }
        // What could not be read stays in the note, to fix and save.
        let left = q.entries.filter { !$0.ready }
        swapped = []; names = nil
        if !left.isEmpty {
            app.quickNote = left.map(\.raw).joined(separator: "\n")
            read()
            app.showToast("Saved \(q.ready.count). \(left.count) left to fix.")
            return
        }
        app.quickNote = ""
        close()
        if live { app.trainAfterSave("strength"); app.showSessionDone(writes.first { $0.key.hasPrefix("training:") }?.key) } else { app.showToast("Saved to yesterday") }
        if let monday = TrainWeek.weekDone(day: app.day, records: app.records) {
            app.celebrateOnce(Celebration.weekKey(monday: monday), say: "Every planned session done this week")
        }
    }
}
