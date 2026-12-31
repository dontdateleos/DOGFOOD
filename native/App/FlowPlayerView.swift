import SwiftUI
import AudioToolbox
import AppCore

/* THE FLOW PLAYER: a guided mobility session, one move at a time (docs/swift/FLOW.md; the owner
   approved the drawing on 2026-12-26). Two pages in one cover.
   Start: one headline, one line, five of its moves as small figures, one Start. The app picks
   Morning or Night by the time of day; the switch is there for the other. Shorter and Longer
   change the length. Night is the Black theme whatever the app is set to, so it is calm in a dim room.
   Playing: the moving figure, its name, how to do it in a line, one big number (seconds or reps
   left), what is next. It moves on by itself; a tap on the wrist and a soft sound at each change.
   Pause, back and skip. Leaving early asks whether to save what was done. It logs itself as a
   mobility session. AppCore FlowPlayer.swift has the facts. */
extension FlowLibrary {
    /// spec/flow.json, bundled with the app, read on first use.
    static let bundled: FlowLibrary? = {
        guard let url = Bundle.main.url(forResource: "flow", withExtension: "json"), let d = try? Data(contentsOf: url) else { return nil }
        return try? FlowLibrary(json: d)
    }()
}

struct FlowPlayerView: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var part: FlowDay.Part = .morning
    @State private var minutes = 8
    @State private var focus: FlowDay.Focus = .full
    @State private var session: FlowSession?
    @State private var clock: FlowClock?
    /// Playing: the moment that counts as second 0 (it moves on skip, back and resume).
    @State private var zero: Date?
    @State private var pausedAt: Date?
    @State private var beganMs: Double?
    @State private var leaving = false
    @State private var ready = false
    /// Steps skipped, which are not logged, and the day it was begun on.
    @State private var skipped: Set<Int> = []
    @State private var date = ""
    @Environment(\.scenePhase) private var phase

    private var theme: Theme { Theme(mode: part == .night ? .black : .white) }

    var body: some View {
        let theme = theme
        ZStack {
            theme.paper.ignoresSafeArea()
            if let clock, let zero { playing(clock, zero, theme) } else { start(theme) }
        }
        .onAppear { app.flowShown = true; setUp() }
        .onDisappear { app.flowShown = false; UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("Stop here?", isPresented: $leaving, titleVisibility: .visible) {
            if doneNow > 0 { Button("Save what you did") { finish(early: true) } }
            Button("Stop without saving", role: .destructive) { close() }
            Button("Keep going", role: .cancel) { resume() }
        }
        // A call, or the phone put away: it waits where it was.
        .onChange(of: phase) { _, now in if now == .background, clock != nil, pausedAt == nil { pausedAt = Date() } }
        .preferredColorScheme(part == .night ? .dark : .light)
    }

    // MARK: start

    private func start(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                RoundIconButton(kind: .close, theme: theme) { close() }
                Spacer()
                partSwitch(theme)
            }
            .padding(.top, 8)
            focusMenu(theme).padding(.top, 34)
            Text(FlowDay.headline(part)).studio(46, 300, tracking: -1).foregroundStyle(theme.ink).padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
            if let s = session {
                Text(FlowDay.line(part, focus: focus, minutes: s.minutes)).studio(18, 400).foregroundStyle(theme.dim).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
                // One picture: the session's first move, as large as the page has room for.
                Group {
                    if let name = FlowDay.strip(s).first, let id = Figures.bundled?.idFor(name) {
                        FigureView(id: id, small: false, animate: false, theme: theme)
                    } else { Color.clear }
                }
                .frame(maxWidth: .infinity, maxHeight: 300)
                .padding(.top, 18)
                .accessibilityHidden(true)
                if let lib = FlowLibrary.bundled {
                    Text(FlowDay.meta(s, library: lib)).studio(14, 400).foregroundStyle(theme.dim).padding(.top, 10)
                }
            } else {
                Text("This session could not be put together. Try the other length.").studio(18, 400).foregroundStyle(theme.dim).padding(.top, 8)
            }
            Spacer(minLength: 20)
            Button(action: begin) {
                Text("START").studio(13, 500, tracking: 1.56).foregroundStyle(Theme.onAcid)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(Capsule().fill(Theme.acid))
            }
            .buttonStyle(.studioPill)
            .disabled(session == nil)
            .opacity(session == nil ? 0.4 : 1)
            HStack(spacing: 18) {
                lengthLink("Shorter", longer: false, theme)
                lengthLink("Longer", longer: true, theme)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14).padding(.bottom, 18)
        }
        .padding(.horizontal, gutter)
    }

    private func partSwitch(_ theme: Theme) -> some View {
        HStack(spacing: 0) {
            ForEach([FlowDay.Part.morning, .night], id: \.rawValue) { p in
                let on = p == part
                Button { pick(p) } label: {
                    Text(p == .morning ? "Morning" : "Night").studio(13, 500)
                        .foregroundStyle(on ? theme.paper : theme.ink)
                        .padding(.horizontal, 14).frame(height: 34)
                        .background(Capsule().fill(on ? theme.ink : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.studio)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
    }

    /// What the session is for: the line above the headline, tapped to choose another.
    private func focusMenu(_ theme: Theme) -> some View {
        Menu {
            ForEach(FlowDay.Focus.allCases, id: \.rawValue) { f in
                Button { pick(f) } label: { if f == focus { Label(f.title, systemImage: "checkmark") } else { Text(f.title) } }
            }
        } label: {
            HStack(spacing: 6) {
                Text(focus.title.uppercased()).kicker()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(theme.ink.opacity(0.75))
            .frame(height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Focus, \(focus.title)")
    }

    private func pick(_ f: FlowDay.Focus) {
        guard f != focus else { return }
        Haptics.play(.tick)
        focus = f
        app.write([FlowDay.keep(f, app.records)], quiet: true)
        build()
    }

    private func lengthLink(_ title: String, longer: Bool, _ theme: Theme) -> some View {
        let to = FlowDay.step(part, from: minutes, longer: longer)
        return Button {
            guard let to else { return }
            Haptics.play(.tick)
            minutes = to
            app.write([FlowDay.keep(part, minutes: to, app.records)], quiet: true)
            build()
        } label: {
            Text(title).studio(14, 400).underline().foregroundStyle(theme.ink.opacity(to == nil ? 0.3 : 0.85))
                .frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .disabled(to == nil)
        .accessibilityLabel(to.map { "\(title), \($0) minutes" } ?? title)
    }

    // MARK: playing

    private func playing(_ clock: FlowClock, _ zero: Date, _ theme: Theme) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { tl in
            let m = clock.moment(at: (pausedAt ?? tl.date).timeIntervalSince(zero))
            page(clock, m, theme)
                .onChange(of: "\(m.index)|\(m.ready)|\(m.finished)") { _, _ in beat(m) }
        }
    }

    private func page(_ clock: FlowClock, _ m: FlowClock.Moment, _ theme: Theme) -> some View {
        let steps = clock.session.steps, s = steps[m.index]
        let next: FlowStep? = m.index + 1 < steps.count ? steps[m.index + 1] : nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.ink.opacity(0.25))
                        Capsule().fill(theme.ink).frame(width: max(3, g.size.width * m.progress))
                    }
                }
                .frame(height: 3)
                .accessibilityLabel("\(Int((m.progress * 100).rounded())) percent done")
                RoundIconButton(kind: .close, theme: theme) { stop() }
            }
            .padding(.top, 8)
            Text("\(m.index + 1) OF \(steps.count)").kicker().foregroundStyle(theme.ink.opacity(0.75))
                .frame(maxWidth: .infinity).padding(.top, 6)
            Group {
                if let id = Figures.bundled?.idFor(s.name) { FigureView(id: id, animate: pausedAt == nil, theme: theme).id(id) } else { Color.clear }
            }
            .frame(maxWidth: .infinity).frame(height: 280)
            .accessibilityHidden(true)
            Text(FlowDay.title(s)).studio(28, 400, tracking: -0.5).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(FlowDay.cue(s)).studio(17, 400).foregroundStyle(theme.dim).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(m.ready ? m.left : (m.repsLeft ?? m.left))").studio(88, 300, tracking: -3, steady: true).monospacedDigit()
                Text(m.ready ? "get ready" : m.repsLeft != nil ? "reps left" : "s").studio(18, 400).opacity(0.7)
            }
            .foregroundStyle(theme.ink).padding(.top, 6)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Rule(theme: theme)
            HStack(spacing: 12) {
                if let next {
                    Group {
                        if let id = Figures.bundled?.idFor(next.name) { FigureView(id: id, small: true, animate: false, theme: theme) } else { Color.clear }
                    }
                    .frame(width: 44, height: 50).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("NEXT").kicker().foregroundStyle(theme.ink.opacity(0.75))
                        Text(FlowDay.title(next) + " \u{00B7} " + FlowDay.dose(next)).studio(15, 400).foregroundStyle(theme.ink).lineLimit(1)
                    }
                } else {
                    Text("LAST ONE").kicker().foregroundStyle(theme.ink.opacity(0.75)).frame(height: 50)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 10)
            HStack {
                control("chevron.left", "Back", theme) { back(clock, m) }
                Spacer()
                Button { pausedAt == nil ? pause() : resume() } label: {
                    Image(systemName: pausedAt == nil ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.onAcid).frame(width: 60, height: 60).background(Circle().fill(Theme.acid))
                }
                .buttonStyle(.studio)
                .accessibilityLabel(pausedAt == nil ? "Pause" : "Carry on")
                Spacer()
                control("chevron.right", "Skip", theme) { skip(clock, m) }
            }
            .padding(.top, 12).padding(.bottom, 14)
        }
        .padding(.horizontal, gutter)
    }

    private func control(_ icon: String, _ label: String, _ theme: Theme, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 22, weight: .regular)).foregroundStyle(theme.ink)
                .frame(width: 56, height: 56).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(label)
    }

    // MARK: what the buttons do

    private func setUp() {
        guard !ready else { return }
        ready = true
        var cal = Calendar(identifier: .gregorian); cal.timeZone = app.day.timeZone
        part = FlowDay.part(hour: cal.component(.hour, from: app.clock.now))
        let demo = app.flowDemo ?? ""
        if demo.hasPrefix("night") || demo == "back" { part = .night } else if !demo.isEmpty { part = .morning }
        minutes = FlowDay.minutes(part, app.records)
        focus = demo.hasPrefix("back") ? .upperBack : FlowDay.focus(app.records)
        build()
        // -PMScreen flowplay / flownightplay: part-way through a move, held still.
        if demo.hasSuffix("play"), let c = session.map(FlowClock.init), c.session.steps.count > 3 {
            let i = part == .night ? min(11, c.session.steps.count - 2) : 2, s = c.session.steps[i]
            let now = Date()
            clock = c; pausedAt = now
            zero = now.addingTimeInterval(-(c.starts[i] + Double(s.ready) + Double(s.secs) * 0.4))
        }
    }

    private func build() {
        session = FlowLibrary.bundled.flatMap { FlowDay.session(part, focus: focus, date: app.day.today, minutes: minutes, records: app.records, library: $0) }
        if let s = session, s.minutes != minutes { minutes = s.minutes }
    }

    private func pick(_ p: FlowDay.Part) {
        guard p != part else { return }
        Haptics.play(.tick)
        part = p
        minutes = FlowDay.minutes(p, app.records)
        build()
    }

    private func begin() {
        guard let s = session else { return }
        Haptics.play(.thud)
        clock = FlowClock(s)
        zero = Date(); pausedAt = nil; skipped = []; date = app.day.today
        beganMs = (Date().timeIntervalSince1970 * 1000).rounded()
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private var elapsed: Double { zero.map { (pausedAt ?? Date()).timeIntervalSince($0) } ?? 0 }
    private var doneNow: Int { let n = clock?.done(at: elapsed) ?? 0; return n - skipped.filter { $0 < n }.count }

    /// A change of part: a light tick as the get-ready begins, a thud and a soft sound as the move starts.
    private func beat(_ m: FlowClock.Moment) {
        if m.finished { finish(early: false); return }
        guard pausedAt == nil else { return }
        if m.ready {
            Haptics.play(.tick)
            if let s = clock?.session.steps[m.index] { AccessibilityNotification.Announcement("\(FlowDay.title(s)). \(FlowDay.dose(s)). \(FlowDay.cue(s))").post() }
        } else { Haptics.play(.thud); AudioServicesPlaySystemSound(1057) }
    }

    private func pause() { Haptics.play(.tap); pausedAt = Date() }
    private func resume() {
        guard let p = pausedAt, let z = zero else { return }
        Haptics.play(.tap)
        zero = z.addingTimeInterval(Date().timeIntervalSince(p)); pausedAt = nil
    }
    private func stop() {
        if pausedAt == nil { pausedAt = Date() }
        leaving = true
    }
    /// To the start of a step, paused or not.
    private func jump(_ clock: FlowClock, to i: Int) {
        let now = Date()
        zero = now.addingTimeInterval(-clock.starts[i])
        skipped.remove(i)
        if pausedAt != nil { pausedAt = now }
    }
    private func skip(_ clock: FlowClock, _ m: FlowClock.Moment) {
        Haptics.play(.tap)
        skipped.insert(m.index)
        if m.index + 1 < clock.session.steps.count { jump(clock, to: m.index + 1) } else { finish(early: true) }
    }
    /// Back: this move again, or the one before when it has only just begun.
    private func back(_ clock: FlowClock, _ m: FlowClock.Moment) {
        Haptics.play(.tap)
        let into = elapsed - clock.starts[m.index]
        jump(clock, to: into > 3 || m.index == 0 ? m.index : m.index - 1)
    }

    private func finish(early: Bool) {
        guard let c = clock, let lib = FlowLibrary.bundled else { close(); return }
        let n = early ? c.done(at: elapsed) : c.session.steps.count
        let now = (Date().timeIntervalSince1970 * 1000).rounded()
        let writes = FlowDay.record(c.session, part: part, done: n, skipped: skipped, date: date.isEmpty ? app.day.today : date, nowMs: now, startedMs: beganMs, library: lib)
        clock = nil; zero = nil
        guard !writes.isEmpty else { close(); return }
        app.write(writes)
        close()
        app.trainAfterSave("mobility")
        app.showSessionDone(writes.first { $0.key.hasPrefix("training:") }?.key)
    }
}
