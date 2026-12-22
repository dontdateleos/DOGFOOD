import SwiftUI
import AppCore
import Engine
import StoreCore

/* Plan's second group (docs/swift/FEATURES-2.md): a replan read before it is taken, and the rows
   Program gains for a length a day and a locked day. Words and rules are AppCore's (ReplanPreview,
   PlanLock, ProgramSetup). */

/// A replan waiting to be read. `use` is the page's own way of taking it (Program keeps its Undo);
/// without one the app writes it and offers Undo in its toast. `after` runs once it is settled.
struct ReplanOffer: Identifiable {
    enum Host { case plan, program, goals }
    let id = UUID()
    var host: Host
    var preview: ReplanPreview
    var writes: [(key: String, value: JSONValue?)]
    var use: (() -> Void)? = nil
    var after: (() -> Void)? = nil
}

extension View {
    /// Shows the replan this page asked for, over it.
    func replanCover(_ app: AppModel, host: ReplanOffer.Host) -> some View {
        fullScreenCover(isPresented: Binding(get: { app.replanOffer?.host == host },
                                             set: { on in if !on, app.replanOffer?.host == host { app.settleReplan(use: false) } })) {
            ReplanPreviewView().toastsOver(app).environment(app)
        }
    }
}

/// "3 days change. Nothing is saved yet.": each day from today, what it was and what it will be
/// (a day that stays is dimmer), what is kept, then Use this week or Keep what I have.
struct ReplanPreviewView: View {
    @Environment(AppModel.self) private var app
    /// The offer as it opened: the page keeps its rows while it closes.
    @State private var held: ReplanOffer? = nil

    var body: some View {
        let theme = app.theme
        let pv = (held ?? app.replanOffer)?.preview
        SheetPage(theme: theme, band: Tab.build.band, title: "Replan", back: { app.settleReplan(use: false) }) {
            if let pv { page(pv, theme) }
        }
        .onAppear { if held == nil { held = app.replanOffer } }
    }

    private func page(_ pv: ReplanPreview, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(pv.headline).studio(14, 500).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 20) {
                Text("WAS").kicker().frame(maxWidth: .infinity, alignment: .leading)
                Text("WILL BE").kicker().frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 26).padding(.bottom, 10).accessibilityHidden(true)
            ForEach(pv.rows, id: \.date) { row($0, theme) }
            Rule(theme: theme)
            keptLines(pv, theme)
            PillButton(title: "Use this week", theme: theme, size: .wide) { Haptics.play(.success); app.settleReplan(use: true) }
                .padding(.top, 24)
            OutlinePill(title: "Keep what I have", theme: theme) { Haptics.play(.tap); app.settleReplan(use: false) }
                .padding(.top, 10)
            if !pv.later.isEmpty { laterRows(pv, theme) }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, gutter)
    }

    @ViewBuilder private func keptLines(_ pv: ReplanPreview, _ theme: Theme) -> some View {
        ForEach(pv.kept, id: \.self) { line in
            Text(line).studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    /// The weeks after this one: only the days that change.
    private func laterRows(_ pv: ReplanPreview, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("AFTER THIS WEEK").kicker()
                Spacer()
                Text("\(pv.later.count) DAY\(pv.later.count == 1 ? "" : "S")").kicker()
            }
            .padding(.top, 40).padding(.bottom, 10)
            ForEach(pv.later, id: \.date) { row($0, theme) }
            Rule(theme: theme)
        }
    }

    private func row(_ r: ReplanPreview.Row, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(r.name).studio(11, 500, tracking: 1.32).opacity(0.7).padding(.top, 12)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(app.units.text(r.was)).studio(15, 500).strikethrough(r.changed).opacity(r.changed ? 0.55 : 1)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text(r.changed ? "\u{203A}" : " ").studio(15, 500).frame(width: 12)
                Text(app.units.text(r.willBe)).studio(15, 500).opacity(r.changed ? 1 : 0.45)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 4).padding(.bottom, 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.units.text(r.spoken))
    }
}

/// Program's Session length: the one picker, or with "Different length each day" ticked a row of
/// 30, 60 and 90 for each day you train. The tick is off until you tap it.
struct SessionLengthRows<One: View>: View {
    let setup: ProgramSetup
    let theme: Theme
    let edit: ((inout ProgramSetup) -> Void) -> Void
    @ViewBuilder let picker: () -> One

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if setup.perDay { days } else { picker() }
            Button { Haptics.play(.tick); edit { $0.setPerDay(!$0.perDay) } } label: {
                HStack(spacing: 14) {
                    TickCircle(on: setup.perDay, theme: theme)
                    Text("Different length each day").studio(13, 500).foregroundStyle(theme.ink)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 28).tapArea(8)
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Different length each day")
            .accessibilityAddTraits(setup.perDay ? [.isSelected] : [])
            .padding(.top, 20)
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("SESSION LENGTH").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.bottom, 12)
            ForEach(setup.dayRows, id: \.day) { r in
                Rule(theme: theme)
                HStack(spacing: 8) {
                    Text(r.day).studio(16, 500).foregroundStyle(theme.ink)
                    Spacer(minLength: 8)
                    ForEach(ProgramSetup.lengths, id: \.value) { l in chip(r.day, l.value, on: r.length == l.value) }
                }
                .frame(minHeight: 60)
            }
            Rule(theme: theme)
            Text(setup.dayRows.isEmpty ? "Pick the days you train above, then a length for each." : "About that many minutes. Short days keep the main lifts.")
                .studio(13, 500).foregroundStyle(theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    private func chip(_ day: String, _ value: String, on: Bool) -> some View {
        Button { Haptics.play(.tick); edit { $0.dayLengths[day] = value } } label: {
            ChipLabel(label: value, on: on, theme: theme, fill: true, pad: 0).frame(width: 58)
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(day), about \(value) minutes")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// The small filled tag on a locked day.
struct LockedTag: View {
    let theme: Theme
    var body: some View {
        Text("LOCKED").studio(10, 500, tracking: 1).foregroundStyle(theme.paper)
            .padding(.horizontal, 10).frame(height: 22)
            .background(Capsule().fill(theme.ink))
            .accessibilityLabel("Locked")
    }
}
