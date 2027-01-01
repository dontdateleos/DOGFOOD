import SwiftUI
import UniformTypeIdentifiers
import AppCore

/* The first run (the old app's fr-steps), on Train while nothing is set up. First the first
   screen (FirstScreen, below): what the app is, Get started, and "I have an account or a backup" for
   someone who is not new. Then the questions: what you train for, how far you can run or which muscles
   to bring up, how often (the days it picks, which you can change, and two a day), how long, and what you
   have to train with; then male or female, your weight (optional) and Build my first week. The steps and
   the records they write are AppCore's Onboarding; the week comes from the planner, and the tour
   (TourView.swift) follows it. All of it is light on a dark violet ground, whatever the theme. */

/// Violet near black to the tab's violet, with the contour lines: the ground of the whole first run.
struct FirstRunGround: View {
    @Environment(AppModel.self) private var app
    var lines = true
    var body: some View {
        LinearGradient(stops: [.init(color: Color(hex: 0x0A0414), location: 0), .init(color: Color(hex: 0x210E4A), location: 0.4),
                               .init(color: Color(hex: 0x4F2C9A), location: 0.8), .init(color: Color(hex: 0x6F4BC0), location: 1)], startPoint: .top, endPoint: .bottom)
            .overlay {
                let mode = ContourRules.mode(app.records.string("studio:contours"))
                if lines, mode != "off" { ContourLayer(theme: Theme(mode: .black), seed: ContourRules.seed("train"), amp: app.contourAmp, mode: mode, ink: .white, opacity: 0.1) }
            }
            .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The top of that ground, so a long question never scrolls under the clock.
struct FirstRunStrip: View {
    let height: CGFloat
    var body: some View {
        Color.clear.frame(height: max(0, height)).frame(maxWidth: .infinity)
            .overlay(alignment: .top) { FirstRunGround(lines: false).frame(height: UIScreen.main.bounds.height) }.clipped()
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The first run's one wide button, in acid.
private struct FirstRunButton: View {
    let title: String
    let tap: () -> Void
    var body: some View {
        Button { Haptics.play(.tap); tap() } label: {
            Text(title.uppercased()).studio(13, 500, tracking: 1.4).foregroundStyle(Theme.onAcid)
                .frame(maxWidth: .infinity).frame(height: 54).background(Capsule().fill(Theme.acid))
        }
        .buttonStyle(.studioPill).accessibilityLabel(title)
    }
}

struct OnboardingPanel: View {
    @Environment(AppModel.self) private var app
    @State private var o = MotionShots.screen == "firstdone" ? Onboarding.demo : MotionShots.screen == "firstplace" ? Onboarding.demoPlace : Onboarding()
    @State private var weight = ""
    @State private var result: String? = nil
    private var health: HealthReader { HealthReader.shared }

    private let theme = Theme(mode: .black)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                let at = (o.order.firstIndex(of: o.step) ?? 0) + 1
                Text(o.step == .done ? "Last step" : "\(at) of \(o.order.count - 1)").studio(13, 500).opacity(0.8).accessibilityLabel(o.progress)
                Spacer()
                // From the first question it goes back to the first screen.
                Button { Haptics.play(.tap); if o.step == .goal { app.firstRunStarted = false } else { o.back() } } label: {
                    Text("Back").studio(13, 500).tapArea(14)
                }
                .buttonStyle(.studio)
            }
            .frame(height: 30)
            if o.step == .done { done } else { question }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, gutter + 2).padding(.top, 20)
    }

    private func heading(_ s: String) -> some View {
        Text(s).studio(38, 300, tracking: -1.6).lineSpacing(-4).fixedSize(horizontal: false, vertical: true).padding(.top, 22).accessibilityAddTraits(.isHeader)
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(Onboarding.questions[o.step] ?? "")
            if let h = Onboarding.hints[o.step] {
                Text(h).studio(14, 500).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Onboarding.answers[o.step] ?? [], id: \.value) { a in
                    let on = o.picked[o.step] == a.value
                    Button { Haptics.play(.tick); withAnimation(Motion.sectionSlide.animation) { o.pick(a.value, today: app.day.today) } } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(app.units.dose(a.label)).studio(22, 300, tracking: -0.5)
                                if !a.line.isEmpty { Text(a.line).studio(13, 500).opacity(0.75) }
                            }
                            Spacer(minLength: 8)
                            RowChevron(theme: theme)
                        }
                        .opacity(o.picked[o.step] == nil || on ? 1 : 0.5)
                        .frame(maxWidth: .infinity, minHeight: a.line.isEmpty ? 58 : 74, alignment: .leading).contentShape(Rectangle())
                        .overlay(alignment: .top) { line }
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(voice(app.units.dose(a.label), a.line))
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
                line
            }
            .padding(.top, 28)
            // An empty first run: a quiet way to see the whole app filled in with made-up data.
            if o.step == .goal && app.sampleOffered {
                Button { app.loadSample() } label: { Text("Look around with sample data first").studio(14, 500).opacity(0.9).frame(minHeight: 48).contentShape(Rectangle()) }
                    .buttonStyle(.studio).padding(.top, 8)
                    .accessibilityHint("Fills the app with made-up history. Clear it in Settings.")
            }
            if o.step == .muscles {
                Text("Pick single muscles any time in Plan \u{203A} Plan the week.").studio(13, 500).opacity(0.75).padding(.top, 18)
            }
            if o.step == .often, o.picked[.often] != nil { daysAside.padding(.top, 24) }
        }
    }
    private var line: some View { Rectangle().fill(theme.ink.opacity(0.22)).frame(height: 1) }

    private var daysAside: some View {
        VStack(alignment: .leading, spacing: 16) {
            (Text(o.daysSaid).bold() + Text(". Tap to change.")).font(Inter.font(14, 500))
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
                HStack(spacing: 12) { TickCircle(on: o.twoSessionOk, theme: theme); Text("Two sessions in one day is fine").studio(14, 500); Spacer(minLength: 0) }.frame(minHeight: 24).tapArea(10)
            }
            .buttonStyle(.studio)
            .accessibilityAddTraits(o.twoSessionOk ? [.isSelected] : [])
            FirstRunButton(title: o.days.isEmpty ? "Pick a day to continue" : "Continue") { withAnimation(Motion.sectionSlide.animation) { o.next() } }
                .disabled(o.days.isEmpty).opacity(o.days.isEmpty ? 0.5 : 1)
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("A little about you.")
            HStack(spacing: 8) {
                ForEach([("male", "Male"), ("female", "Female")], id: \.0) { v, word in choice(word, o.body == v) { o.body = o.body == v ? nil : v } }
            }
            .padding(.top, 26)
            HStack(spacing: 8) {
                TextField("", text: $weight, prompt: Text("Your weight").foregroundStyle(theme.ink.opacity(0.6))).keyboardType(.decimalPad).font(Inter.font(16, 500)).tint(theme.ink).accessibilityLabel("Your weight")
                    .padding(.horizontal, 18).frame(height: 44).overlay(Capsule().strokeBorder(theme.ink.opacity(0.45), lineWidth: 1))
                choice("kg", !units.lb) { app.firstRunLb = false }.accessibilityLabel("Kilograms")
                choice("lb", units.lb) { app.firstRunLb = true }.accessibilityLabel("Pounds")
            }
            .padding(.top, 12)
            Text("Both optional. They set your calories, your strength score and the figure on Train.").studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            // One tap: sleep, heart, runs and weight come by themselves. Read once the week is built, so nothing
            // it brings can end the first run early.
            if health.available {
                line.padding(.top, 28)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Apple Health").studio(17, 500)
                        Text(health.connected ? "Connected. Sleep, heart rate, runs and weight come from it." : "Brings your sleep, heart rate, runs and weight.").studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if !health.connected { OutlinePill(title: "Connect", theme: theme) { Task { await health.connect(recover: Sections.recoverOn(app.records)) } }.accessibilityLabel("Connect Apple Health") }
                }
                .frame(minHeight: 84)
                line
            }
            FirstRunButton(title: "Build my first week") { build() }.padding(.top, 30)
            Text("You can change any of it later.").studio(13, 500).opacity(0.75).padding(.top, 14)
            if let r = result { Text(r).studio(13.5, 500).padding(.top, 10) }
        }
    }

    private func choice(_ word: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tick); tap() } label: {
            Text(word).studio(14, 500).foregroundStyle(on ? theme.paper : theme.ink).padding(.horizontal, 20).frame(height: 44)
                .background(Capsule().fill(on ? theme.ink : .clear)).overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 1 : 0.45), lineWidth: 1))
        }
        .buttonStyle(.studioPill).accessibilityAddTraits(on ? [.isSelected] : [])
    }

    /// kg or lb as picked here, else as the phone's region has it (saved with the week, so not in the records yet).
    private var units: Units { var u = app.units; u.lb = app.firstRunWeightsLb; return u }

    private func build() {
        var x = o
        x.lb = app.firstRunWeightsLb
        x.weight = units.kg(fromInput: weight)
        let b = x.build(day: app.day, records: app.records, content: app.content)
        result = b.message
        guard !b.writes.isEmpty else { return }
        app.write(b.writes)
        app.startTour(after: 1)
        if health.connected { Task { [app] in await HealthReader.shared.sync(app, days: 30) } }
    }
}

// MARK: - The very first screen

extension AppModel {
    /// The last step's kg or lb: what was tapped, else the unit already saved, else the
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

/// The first screen of the first run: the name, what the app is for, Get started, and a second way in for
/// someone with an account or a backup file (Settings' own sign-in page, and its Restore).
struct FirstScreen: View {
    @Environment(AppModel.self) private var app
    @State private var choosing = false
    @State private var importing = false
    @State private var restoreURL: URL? = nil
    @State private var restoring = false
    private let theme = Theme(mode: .black)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            UptempoLogo().scaleEffect(0.5, anchor: .topLeading).frame(height: 26, alignment: .topLeading)
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: -8) {
                ForEach(["Training that", "fits how you", "feel today."], id: \.self) { Text($0).studio(46, 300, tracking: -2).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Training that fits how you feel today.").accessibilityAddTraits(.isHeader)
            Text("A plan for lifting, running and mobility that changes with your sleep and recovery.").studio(16, 500).lineSpacing(4).opacity(0.85)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320, alignment: .leading).padding(.top, 20)
            Spacer(minLength: 24)
            FirstRunButton(title: "Get started") { start() }
            haveButton.padding(.top, 6)
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, gutter + 2).padding(.top, 84).padding(.bottom, 44)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(FirstRunGround().ignoresSafeArea())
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

    private var haveButton: some View {
        Button { Haptics.play(.tap); choosing = true } label: {
            Text("I have an account or a backup").studio(14, 500).frame(maxWidth: .infinity, minHeight: 50).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .confirmationDialog("Bring your data back", isPresented: $choosing, titleVisibility: .visible) {
            Button("Sign in") { signIn() }
            Button("Restore a backup file") { importing = true }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Sign in to the account you back up to, or choose a backup file you exported.") }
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
