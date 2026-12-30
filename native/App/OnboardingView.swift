import SwiftUI
import UniformTypeIdentifiers
import AppCore

/* The first run (the old app's fr-steps), on Train while nothing is set up. First the first
   screen (FirstScreen, below): the name, kg or lb as the phone's region has it, Get started, and
   "I have an account or a backup" for someone who is not new. Then the questions: what you train for,
   how far you can run or which muscles to bring up, how often (the days it picks, which you can
   change, and two a day), how long, then your weight (optional) and Build my first week. The
   steps and the records they write are AppCore's Onboarding; the week comes from the planner. */
struct OnboardingPanel: View {
    @Environment(AppModel.self) private var app
    @State private var o = MotionShots.screen == "firstdone" ? Onboarding.demo : Onboarding()
    @State private var weight = ""
    @State private var result: String? = nil
    private var health: HealthReader { HealthReader.shared }

    var body: some View {
        let theme = app.theme.on(.train)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(o.progress.uppercased()).kicker().foregroundStyle(theme.ink)
                Spacer()
                // A 44 pt target round the small word. From the first question it goes back to the first screen.
                Button { if o.step == .goal { app.firstRunStarted = false } else { o.back() } } label: {
                    Text("\u{2039} BACK").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).accessibilityLabel("Back")
                        .padding(.vertical, 14).padding(.horizontal, 12).contentShape(Rectangle())
                        .padding(.vertical, -14).padding(.horizontal, -12)
                }
                .buttonStyle(.studio)
            }
            if o.step == .done { done(theme) } else { question(theme) }
        }
        .padding(.horizontal, gutter).padding(.top, 17)
    }

    private func question(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Onboarding.questions[o.step] ?? "").studio(27, 300, tracking: -0.4).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 23)
            if let h = Onboarding.hints[o.step] {
                Text(h).studio(15, 400).foregroundStyle(theme.ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Onboarding.answers[o.step] ?? [], id: \.value) { a in
                    let on = o.picked[o.step] == a.value
                    Button { o.pick(a.value, today: app.day.today) } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.right").font(.system(size: 22, weight: .medium)).accessibilityHidden(true)
                            Text(app.units.dose(a.label)).studio(27, 300, tracking: -0.4)
                        }
                        .foregroundStyle(theme.ink).opacity(o.picked[o.step] == nil || on ? 1 : 0.45)
                        .lineBox(33.5)
                        .padding(.vertical, 6).contentShape(Rectangle()).padding(.vertical, -6)
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(app.units.dose(a.label))
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            .padding(.top, 22).padding(.leading, 2)
            // An empty first run: a quiet way to see the whole app filled in with made-up data.
            if o.step == .goal && app.sampleOffered {
                Button { app.loadSample() } label: {
                    LinkLabel("Try with sample data").foregroundStyle(theme.dim)
                        .padding(.vertical, 10).contentShape(Rectangle()).padding(.vertical, -10)
                }
                .buttonStyle(.studio)
                .padding(.top, 26)
                .accessibilityHint("Fills the app with made-up history. Clear it in Settings.")
            }
            if o.step == .muscles {
                Text("Pick single muscles any time in Plan \u{203A} Plan the week.").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 18)
            }
            if o.step == .often, o.picked[.often] != nil { daysAside(theme).padding(.top, 26) }
        }
    }

    private func daysAside(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            (Text(o.daysSaid).bold() + Text(". Tap to change.")).font(Inter.font(14, 500)).foregroundStyle(theme.ink)
            HStack(spacing: 6) {
                ForEach(ProgramSetup.weekdays, id: \.self) { d in
                    let on = o.days.contains(d)
                    Button { o.toggle(d) } label: {
                        Text(d).studio(12, 500).foregroundStyle(on ? theme.paper : theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 34).background(Capsule().fill(on ? theme.ink : .clear))
                            .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 1 : 0.4), lineWidth: 1))
                            .padding(.vertical, 5).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(d)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            Button { o.twoSessionOk.toggle() } label: {
                HStack(spacing: 12) { TickCircle(on: o.twoSessionOk, theme: theme); Text("Two sessions in one day is fine").studio(14, 500).foregroundStyle(theme.ink); Spacer(minLength: 0) }.frame(minHeight: 24).tapArea(10)
            }
            .buttonStyle(.studio)
            .accessibilityAddTraits(o.twoSessionOk ? [.isSelected] : [])
            PillButton(title: o.days.isEmpty ? "Pick a day to continue" : "Continue", theme: theme) { o.next() }
                .disabled(o.days.isEmpty).opacity(o.days.isEmpty ? 0.5 : 1)
        }
    }

    private func done(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("That is everything.").studio(27, 300, tracking: -0.4).foregroundStyle(theme.ink).padding(.top, 34)
            // One tap: sleep, heart, runs and weight come by themselves. Read once the week is built, so nothing
            // it brings can end the first run early.
            if health.available {
                Text("Let your watch fill in the rest.").studio(15, 500).foregroundStyle(theme.ink).padding(.top, 26)
                Text(health.connected ? "Connected. Sleep, heart rate, runs and weight come from Apple Health." : "Sleep, heart rate, runs and weight, from Apple Health.")
                    .studio(12.5, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                if !health.connected {
                    OutlinePill(title: "Connect Apple Health", theme: theme) { Task { await health.connect(recover: Sections.recoverOn(app.records)) } }.padding(.top, 12)
                }
            }
            Text("And roughly what do you weigh?").studio(15, 500).foregroundStyle(theme.ink).padding(.top, 26)
            HStack(spacing: 12) {
                TextField("", text: $weight, prompt: Text(units.w).foregroundStyle(theme.dim)).keyboardType(.decimalPad).font(Inter.font(16, 500)).foregroundStyle(theme.ink).tint(theme.ink).frame(width: 90)
                    .padding(.horizontal, 12).frame(height: 40).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line))
                Text("optional, for strength standards").studio(12.5, 500).foregroundStyle(theme.dim)
            }
            .padding(.top, 10)
            PillButton(title: "Build my first week", theme: theme) { build() }.padding(.top, 26)
            Text("You can change this plan later in Plan \u{203A} Plan the week.").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 14)
            if let r = result { Text(r).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 10) }
        }
    }

    /// kg or lb as the first screen has it (saved with the week, so not in the records yet).
    private var units: Units { var u = app.units; u.lb = app.firstRunWeightsLb; return u }

    private func build() {
        var x = o
        x.lb = app.firstRunWeightsLb
        x.weight = units.kg(fromInput: weight)
        let b = x.build(day: app.day, records: app.records, content: app.content)
        result = b.message
        guard !b.writes.isEmpty else { return }
        app.write(b.writes)
        if health.connected { Task { [app] in await HealthReader.shared.sync(app, days: 30) } }
    }
}

// MARK: - The very first screen

extension AppModel {
    /// "Weights in" on the first screen: what was tapped, else the unit already saved, else the
    /// phone's region (pounds where it measures the American way).
    var firstRunWeightsLb: Bool {
        firstRunLb ?? Onboarding.presetLb(usMeasure: Locale.current.measurementSystem == .us, records: records)
    }

    /// The first run is over (a week built, a backup restored, an account's data pulled). If the
    /// first screen had opened Account, Settings closes and Train shows.
    func firstRunEnded() {
        firstRunStarted = false; firstRunLb = nil
        guard firstRunDoor else { return }
        firstRunDoor = false
        settingsOpen = false; settingsShortcut = false; settingsPath = []
        tab = .train; trainDay = nil
    }
}

/// The first screen of the first run, in the launch screen's cream on ink whatever the theme:
/// the name, "Weights in" KG or LB, Get started, and a second, outlined way in for someone with
/// an account or a backup file (Settings' own sign-in page, and its Restore).
struct FirstScreen: View {
    @Environment(AppModel.self) private var app
    @State private var choosing = false
    @State private var importing = false
    @State private var restoreURL: URL? = nil
    @State private var restoring = false
    /// Cream on ink, as Studio Black draws its buttons.
    private let theme = Theme(mode: .black)

    var body: some View {
        let lb = app.firstRunWeightsLb
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 24)
            UptempoLogo()
            Text("At a quicker pace than before.").studio(17, 400).padding(.top, 20)
            Spacer(minLength: 24)
            weights(lb)
            Spacer(minLength: 24)
            PillButton(title: "Get started", theme: theme, size: .wide) { start() }
            haveButton.padding(.top, 12)
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, gutter).padding(.top, 60).padding(.bottom, 44)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color(hex: UptempoMark.ink).ignoresSafeArea())
        .overlay { if restoring { BusyOverlay(text: "Restoring\u{2026}", theme: theme) } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        // A backup file to restore: Settings \u{203A} Backup's own Restore.
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { r in
            importing = false
            guard case .success(let url) = r else { return }
            // An empty phone has nothing to replace, so nothing to ask.
            if SampleData.offered(app.records) { restore(url) } else { restoreURL = url }
        }
        .confirmationDialog(RestoreUndo.title, isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }), titleVisibility: .visible) {
            Button("Restore") { if let u = restoreURL { restoreURL = nil; restore(u) } }
            Button("Cancel", role: .cancel) { restoreURL = nil }
        } message: { Text(RestoreUndo.message) }
        .onAppear { if app.firstRunHaveDemo { app.firstRunHaveDemo = false; choosing = true } }
    }

    private func weights(_ lb: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("WEIGHTS IN").kicker().opacity(0.7).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                unit("kg", "Kilograms", on: !lb) { pick(false) }
                unit("lb", "Pounds", on: lb) { pick(true) }
            }
            .padding(.top, 14)
            Text(app.firstRunLb == nil ? "Set from your phone\u{2019}s region. Change it any time in Settings." : "Change it any time in Settings.")
                .studio(13, 500).opacity(0.7).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
    }

    private func unit(_ word: String, _ spoken: String, on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(word.uppercased()).studio(12, 500, tracking: 1.4)
                .foregroundStyle(on ? theme.paper : theme.ink)
                .frame(width: 76, height: 48)
                .background(Capsule().fill(on ? theme.ink : .clear))
                .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    /// The second way in, outlined, the main button's size.
    private var haveButton: some View {
        Button { Haptics.play(.tap); choosing = true } label: {
            Text("I HAVE AN ACCOUNT OR A BACKUP").studio(13, 500, tracking: 1.56).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 54)
                .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel("I have an account or a backup")
        .confirmationDialog("Bring your data back", isPresented: $choosing, titleVisibility: .visible) {
            Button("Sign in") { signIn() }
            Button("Restore a backup file") { importing = true }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Sign in to the account you back up to, or choose a backup file you exported.") }
    }

    private func pick(_ lb: Bool) {
        Haptics.play(.tick)
        app.firstRunLb = lb
    }

    private func start() {
        if UIAccessibility.isReduceMotionEnabled { app.firstRunStarted = true }
        else { withAnimation(.easeOut(duration: 0.25)) { app.firstRunStarted = true } }
        app.markFresh()
    }

    /// Settings \u{203A} Backup \u{203A} Account, opened straight on its sign-in. When the account's data
    /// lands the first run is over and AppModel.firstRunEnded closes Settings.
    private func signIn() {
        app.firstRunDoor = true
        app.settingsPath = ["account"]; app.settingsShortcut = true; app.settingsOpen = true
    }

    /// Restore, as Settings does it: the spinner is drawn first, then the file goes in. Said in a
    /// line; with the file's data here the first run is over and Train shows.
    private func restore(_ u: URL) {
        guard !restoring else { return }
        restoring = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            let say = app.importBackup(u)
            restoring = false
            app.showToast(say)
        }
    }
}
