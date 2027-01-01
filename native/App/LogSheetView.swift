import SwiftUI
import AppCore
import Engine
import StoreCore

/* The log sheet: today's session over everything else. Warm-up, Lifts and Cooldown as steps;
   each lift's sets as rows to tick (kg and reps in boxes, last time beside them); Log set for
   the next one; Save writes the training record. Layout and copy from the current app's
   Studio log sheet, measured off its screenshots at 390 pt wide. */
struct LogSheetView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// MOTION 13: when Log set was last tapped (its pill closes into a tick).
    @State private var morphAt: Date? = nil
    @State private var sheet: LogSheet?
    /// A set's kg or reps on the wheel (kg by the plate jump); the change fills the later sets.
    @State private var wheel: WheelRequest? = nil
    /// The rest, its countdown folded to the bar, and a picked length: AppModel's, so they outlive
    /// the sheet (closed and reopened, a running rest is still there, as on the Live Activity).
    private var rest: RestTimer? {
        get { app.logRest }
        nonmutating set { app.logRest = newValue }
    }
    private var restClosed: Bool {
        get { app.logRestClosed }
        nonmutating set { app.logRestClosed = newValue }
    }
    private var restPicked: Double? {
        get { app.logRestPicked }
        nonmutating set { app.logRestPicked = newValue }
    }
    /// The card after a lift's last set; it goes by itself or on a tap.
    @State private var summary: LiftSummary? = nil
    /// Superset: after a set of one half, the sheet jumps to the other half (__s2pickByName), and the
    /// log bar logs that lift's next set until it is done.
    @State private var jump: (lift: Int, set: Int)? = nil
    /// Each warm-up and cool-down row's exercise figure, by the row's key (FigureView.swift).
    @State private var drillFigs: [String: String] = [:]
    /// The lift whose ⋯ menu is open; How-to over the sheet;
    /// the last deleted set, for Undo; a short line (Next time, Paired …).
    @State private var moreOpen: Int? = nil
    /// The lift card in front (Lifts); one past the last lift is the whole session's card.
    @State private var page: Int? = nil
    /// A row was held until it deleted: the finger lifting off its button does nothing more.
    @State private var holdFired = false
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var howTo: String? = nil
    /// The warm-up or cool-down move whose how-to words are open (one at a time).
    @State private var openDrill: String? = nil
    @State private var undoSet: (lift: Int, set: Int, row: LogSheet.SetRow, name: String)? = nil
    @State private var stretchCount = 0
    /// Counts deleted sets, so each Undo gets its own time.
    @State private var undoCount = 0
    @State private var note: String? = nil
    /// The set type menu's set, and the list sheets (Swap lift, Add a lift, Edit tags).
    @State private var typeMenu: (lift: Int, set: Int)? = nil
    /// The set last typed into and not yet logged: moving on to a later one logs it.
    @State private var typedSet: (lift: Int, set: Int)? = nil
    @State private var pick: LogPick? = nil
    @State private var removed: (lift: LogSheet.Lift, at: Int)? = nil
    /// A stretch row taken out, for Undo.
    @State private var removedStretch: (row: StretchLog.Row, at: Int)? = nil
    /// A run's form and a stretch session's (LogFormsView.swift), with the guided card's state.
    @State private var runLog: RunLog? = nil
    @State private var stretchLog: StretchLog? = nil
    /// Cardio other than a run.
    @State private var cardioLog: CardioLog? = nil
    /// The typed draft waiting to be written (draftSoon), and whether the minutes were typed.
    @State private var draftTask: Task<Void, Never>? = nil
    @State private var draftMinutes: Bool? = nil
    /// One set at a time (LogOneView.swift): the logged set opened from its row, the last set logged (for
    /// Undo and its line), and the lift just finished, whose reps left are asked on the next page.
    @State private var onePick: Int? = nil
    @State private var oneLast: (name: String, set: Int)? = nil
    @State private var oneAsked: String? = nil
    @State private var flow = StretchFlow(auto: UserDefaults.standard.string(forKey: "flow:auto") != "off")

    var body: some View {
        live
        .confirmationDialog("This set", isPresented: Binding(get: { typeMenu != nil }, set: { if !$0 { typeMenu = nil } }), titleVisibility: .visible) {
            if let m = typeMenu { typeButtons(m.lift, m.set) }
        }
        .confirmationDialog(moreTitle, isPresented: Binding(get: { cards && moreOpen != nil }, set: { if !$0 { moreOpen = nil } }), titleVisibility: .visible) {
            if let li = moreOpen { moreButtons(li) }
        }
        .wheelPicker($wheel)
    }
    private var moreTitle: String { moreOpen.flatMap { i in sheet?.lifts[safe: i]?.name } ?? "" }
    @ViewBuilder private func typeButtons(_ li: Int, _ si: Int) -> some View {
        let kinds: [(String, String)] = [("n", "Normal"), ("w", "Warm-up"), ("d", "Drop set"), ("f", "Failure")]
        // On the cards a set has no tick of its own: logged out of turn, or taken back, from here.
        if cards, let x = sheet?.lifts[safe: li]?.sets[safe: si] {
            Button(x.done ? "Not done yet" : "Log this set") { toggleSet(li, si); typeMenu = nil }
        }
        ForEach(kinds, id: \.0) { k, t in
            Button(t) { change { $0.setType(lift: li, set: si, k) }; typeMenu = nil }
        }
        Button("Delete set", role: .destructive) { deleteSet(li, si); typeMenu = nil }
    }

    /// The screen itself, in layers (split up: the compiler gives up on it in one piece).
    private var layers: some View {
        let theme = app.theme
        return GeometryReader { geo in
            ZStack(alignment: .bottom) {
                theme.paper.ignoresSafeArea()
                if let s = sheet, oneOn {
                    onePage(s, foot: geo.safeAreaInsets.bottom).transition(.opacity)
                } else if let s = sheet, cards {
                    cardsPage(s, theme, top: geo.safeAreaInsets.top)
                } else if let s = sheet {
                    longPage(s, theme, geo)
                }
                if let s = sheet, !oneOn {
                    bars(s, theme)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .overlay { restOver(theme) }
            .overlay(alignment: .bottom) { setNote(theme) }
            .overlay(alignment: .bottom) { goneNote(theme) }
            .overlay(alignment: .bottom) { pickOver(theme) }
            .overlay(alignment: .bottom) { howToOver(theme) }
            .overlay { summaryOver(theme) }
        }
    }

    /// The layers with what they answer to: opening, closing, typing, the rest clock.
    private var live: some View {
        let theme = app.theme
        return layers
        .task(id: summary?.kicker) {
            // Under VoiceOver the card waits for Close.
            guard summary != nil, !UIAccessibility.isVoiceOverRunning else { return }
            try? await Task.sleep(for: .milliseconds(4500))
            if !Task.isCancelled { withAnimation(Motion.liftSummaryIn.animation) { summary = nil } }
        }
        .onChange(of: rest?.endsAtMs) { _, _ in LiveSession.push(rest: rest, charge: NativeBridge.lastCharge) }
        // A set logged from the Lock Screen while this sheet was open behind it: the draft read again.
        .onChange(of: app.lockLogged) { _, _ in lockLoggedHere() }
        .preferredColorScheme(theme.mode == .black ? .dark : .light)
        // The form's draft, as the web's input events write it (saveLogDraftSoon).
        // Typing writes the draft 400 ms after the last key, not on every key (each write is a fetch,
        // a save and a widget refresh); closing the sheet writes what is pending.
        .onChange(of: runLog?.minutes) { old, _ in
            if old != nil, runLog != nil { draftSoon(minutesTyped: true) }
        }
        .onChange(of: runLog.map { [$0.distance, $0.runType, $0.notes] }) { old, _ in
            if old != nil, runLog != nil { draftSoon(minutesTyped: false) }
        }
        // Any change to a stretch row, a tick too, and to the cardio form: the whole form is kept.
        .onChange(of: stretchLog?.rows) { old, new in
            if old != nil, new != nil { draftSoon(minutesTyped: false) }
        }
        .onChange(of: cardioLog?.typed) { old, new in
            if old != nil, new != nil { draftSoon(minutesTyped: false) }
        }
        .onDisappear {
            flushDraft()
            dropEditDraft()
            // Not when the sheet is already open again (a fast close and reopen): that one's target stays.
            if !app.logOpen { app.logDate = nil; app.logType = nil; app.logSlot = nil; app.logEditKey = nil }
        }
        .onAppear {
            if sheet == nil {
                let t = app.logToday
                sheet = makeSheet(); drillFigs = Self.figures(sheet!)
                if let k = clockKey, app.logOpenedAt[k] == nil { app.logOpenedAt[k] = app.clock.now }
                // The session actually opened stays put, so a rebuild (a drill ticked) keeps it. (An
                // empty card's Start is not pinned: that sheet is the card's kind, whatever the slot holds.)
                if t.block != nil { app.logSlot = t.slot }
                if t.sessionType == "run" { runLog = RunLog(t) } else if t.sessionType == "mobility" { stretchLog = StretchLog(t) }
                if t.sessionType == "cardio" { cardioLog = CardioLog(t, machine: app.cardioMachine) }
                app.cardioMachine = nil
                // Practise on a skill: its rung's row at the top.
                if var st = stretchLog, let seed = app.stretchSeed { st.seed(seed); stretchLog = st }
                app.stretchSeed = nil
                #if DEBUG
                // -PMScreen logrun / logstretch: the run typed in, the first stretch done.
                if app.formDemo, var r = runLog { r.pick("tempo"); r.distance = "5"; r.minutes = "27:30"; runLog = r }
                if app.formDemo, var st = stretchLog { flow.act("done", &st, nowMs: nowMs); stretchLog = st }
                app.formDemo = false
                #endif
            }
            // A first session ever starts on the simplest page; All sets is one tap away, and the last choice is kept.
            if MotionShots.screen == nil, UserDefaults.standard.string(forKey: "log:view") == nil, firstLifts { app.logOne = true }
            if app.logOneDemo { app.logOneDemo = false; oneAct() }
            // Screenshots of the countdown: log the next set as the sheet opens.
            if app.restDemo, let n = sheet?.next { app.restDemo = false; toggleSet(n.lift, n.set) }
        }
    }

    /// Runs, stretch sessions and the largest text sizes: one long page.
    private func longPage(_ s: LogSheet, _ theme: Theme, _ geo: GeometryProxy) -> some View {
                    ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            head(s, theme.on(.train))
                                .bandTop(theme.band(.train), paper: theme.paper, inset: geo.safeAreaInsets.top)
                                .padding(.bottom, 20)
                            if runLog != nil, let b = Binding($runLog) {
                                // The run's own warm-up and cooldown, as the lifts have theirs.
                                let own: Bool = isToday && !isEditing && (s.warmup != nil || s.cooldown != nil)
                                if own { stages(s, theme).padding(.top, 19) }
                                else { Rule(theme: theme).padding(.horizontal, gutter).padding(.top, 22) }
                                if own, app.logStage == .warmup, let w = s.warmup { prep(w, theme, list: "warmup") }
                                else if own, app.logStage == .cooldown, let c = s.cooldown { prep(c, theme, list: "cooldown") }
                                else { RunLogPanel(theme: theme, log: b) }
                            } else if cardioLog != nil, let b = Binding($cardioLog) {
                                Rule(theme: theme).padding(.horizontal, gutter).padding(.top, 22)
                                CardioLogPanel(theme: theme, log: b)
                            } else if stretchLog != nil, let b = Binding($stretchLog) {
                                StretchLogPanel(theme: theme, log: b, flow: $flow, nowMs: { nowMs }, onRemove: { r, i in stretchCount += 1; removedStretch = (r, i) })
                            } else {
                            // A correction is the lifts alone: the warm-up and cooldown are today's.
                            if !isEditing { stages(s, theme).padding(.top, 19) }
                            switch app.logStage {
                            case .warmup: if let w = s.warmup { prep(w, theme, list: "warmup") }
                            case .cooldown: if let c = s.cooldown { prep(c, theme, list: "cooldown") }
                            case .lifts: lifts(s, theme)
                            }
                            }
                            Spacer(minLength: 170)
                        }
                        // Never wider than the screen, whatever a row asks for: the ticks sit at the right edge.
                        .frame(width: geo.size.width, alignment: .leading)
                        .padding(.top, geo.safeAreaInsets.top)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .ignoresSafeArea(edges: .top)
                    .overlay(alignment: .top) { StatusBarStrip(color: theme.band(.train), height: geo.safeAreaInsets.top).ignoresSafeArea(edges: .top) }
                    .onChange(of: jump?.lift) { _, li in
                        guard let li else { return }
                        withAnimation(reduce ? nil : Motion.collapse.animation) { proxy.scrollTo("lift-\(li)", anchor: .top) }
                    }
                    #if DEBUG
                    .task {
                        // -PMScreen loghero: the lift being logged, its figure in the middle of the screen.
                        if app.logMenuDemo {
                            // -PMScreen logmenu: the first lift's ⋯ open, in the middle of the screen.
                            app.logMenuDemo = false
                            moreOpen = 0
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo("lf-menu", anchor: .center)
                            return
                        }
                        if app.logWheelDemo {
                            // -PMScreen logreps: the reps wheel open on the first set.
                            app.logWheelDemo = false
                            try? await Task.sleep(for: .milliseconds(600))
                            startEdit(0, 0, "reps", 12)
                            return
                        }
                        guard FigureSheet.heroShot else { return }
                        try? await Task.sleep(for: .milliseconds(400))
                        proxy.scrollTo("lf-hero", anchor: .center)
                    }
                    #endif
                    }
    }

    /// The bar at the foot: a form's Save, or Log set, Next and Finish.
    @ViewBuilder private func bars(_ s: LogSheet, _ theme: Theme) -> some View {
                    // The paper behind the bar, so rows scrolling under it never show round it.
                    if hasBar(s), !(cards && app.logStage == .lifts) { BottomScrim(theme: theme, height: 150) }
                    if runLog != nil, app.logStage != .lifts {
                        // The run's warm-up or cooldown: its Save waits on the form.
                        EmptyView()
                    } else if let r = runLog {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            FormBar(theme: theme, title: "Run", line: r.barLine(clock: isToday ? elapsed() : nil), button: isAhead ? "Save plan" : "Save run") { saveForm(r.save(nowMs: nowMs, planOnly: isAhead)) }
                        }
                        .padding(.bottom, 22).padding(.horizontal, gutter)
                    } else if let c = cardioLog {
                        FormBar(theme: theme, title: c.kind.label, line: c.barLine(), button: "Save") {
                            // A machine has no place in the plan: it is logged on its day.
                            if isAhead { note = "Log this on the day"; Haptics.play(.warning) } else { saveForm(c.save(nowMs: nowMs)) }
                        }
                            .padding(.bottom, 22).padding(.horizontal, gutter)
                    } else if let st = stretchLog {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            if isAhead {
                                let n: Int = st.rows.count
                                FormBar(theme: theme, title: "Mobility", line: "\(n) stretch\(n == 1 ? "" : "es")", button: "Save plan") { flow.mode = .idle; saveForm(st.save(nowMs: nowMs, planOnly: true)) }
                            } else if let b = st.bar(clock: isToday ? elapsed() : nil) {
                                FormBar(theme: theme, title: b.title, line: b.line, button: "Save") { flow.mode = .idle; saveForm(st.save(nowMs: nowMs)) }
                            }
                        }
                        .padding(.bottom, 22).padding(.horizontal, gutter)
                    } else if cards, app.logStage == .lifts { cardBar(s, theme).padding(.bottom, 22).padding(.horizontal, gutter) }
                    else if app.logStage == .lifts, let n = barSet(s) { logBar(s, n, theme).padding(.bottom, 22).padding(.horizontal, gutter) }
                    else if app.logStage == .lifts, s.totalSets > 0 { finishBar(s, theme).padding(.bottom, 22).padding(.horizontal, gutter) }
    }

    @ViewBuilder private func restOver(_ theme: Theme) -> some View {
                if let r = rest, !restClosed, !isEditing {
                    TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                        RestView(theme: theme, timer: r, nowMs: nowMs, next: sheet.flatMap { $0.restNext(frontSet($0)) },
                                 close: { restClosed = true },
                                 addThirty: { rest?.addThirty() },
                                 skip: { rest = nil; restClosed = false },
                                 smartRest: app.records.string("settings:smartRest") != "off" && restPicked == nil,
                                 smartWords: LogSheet.smartRestWords(on: app.records.string("settings:smartRest") != "off", picked: restPicked),
                                 toggleSmart: {
                                     // A length you picked gives way to the switch.
                                     if restPicked != nil { restPicked = nil; app.write([("settings:smartRest", .string("on"))]); return }
                                     let on = app.records.string("settings:smartRest") != "off"
                                     app.write([("settings:smartRest", .string(on ? "off" : "on"))])
                                 })
                    }
                    // It waits for the Log set tick (320 ms from the tap), then rises 24 pt over 260 ms.
                    .transition(reduce ? AnyTransition.identity : AnyTransition.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: Motion.restInFrom)).animation(Motion.restIn.animation.delay(Motion.restWaitMs / 1000)),
                        removal: .identity))
                }
    }

    @ViewBuilder private func setNote(_ theme: Theme) -> some View {
                // Set deleted · Undo (4 s), and the sheet's own short notes.
                if let u = undoSet {
                    ToastPill(text: "Set deleted", theme: theme) {
                        Button {
                            // The lift may have moved since (another one removed or swapped).
                            if var s = sheet, let li = s.lifts.indices.contains(u.lift) && s.lifts[u.lift].name == u.name ? u.lift : s.lifts.firstIndex(where: { $0.name == u.name }) {
                                s.insertSet(u.row, lift: li, at: min(u.set, s.lifts[li].sets.count)); sheet = s; writeDraft(s)
                            }
                            undoSet = nil
                        } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper).padding(14).contentShape(Rectangle()).padding(-14) }
                        .buttonStyle(.studio)
                    }
                    .padding(.bottom, 100)
                    .id(undoCount)
                    .task { try? await Task.sleep(for: .seconds(AppModel.undoSeconds)); if !Task.isCancelled { undoSet = nil } }
                } else if let n = note {
                    ToastPill(text: n, theme: theme).padding(.bottom, 100).id(n)
                        .task { try? await Task.sleep(for: .milliseconds(Int(Motion.toastMs))); if note == n { note = nil } }
                }
    }

    @ViewBuilder private func goneNote(_ theme: Theme) -> some View {
                if let r = removed {
                    ToastPill(text: "\(r.lift.name) removed", theme: theme) {
                        Button {
                            if var s = sheet { s.insertLift(r.lift, at: r.at); sheet = s; writeDraft(s) }
                            removed = nil
                        } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper).padding(14).contentShape(Rectangle()).padding(-14) }
                        .buttonStyle(.studio)
                    }
                    .padding(.bottom, secondPillBottom)
                    .id(r.lift.name)
                    .task { try? await Task.sleep(for: .seconds(AppModel.undoSeconds)); if !Task.isCancelled { removed = nil } }
                } else if let r = removedStretch {
                    ToastPill(text: "\(r.row.displayName) removed", theme: theme) {
                        Button {
                            if var st = stretchLog { let at = min(r.at, st.rows.count); st.rows.insert(r.row, at: at); flow.rowInserted(at); stretchLog = st }
                            removedStretch = nil
                        } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper).padding(14).contentShape(Rectangle()).padding(-14) }
                        .buttonStyle(.studio)
                    }
                    .padding(.bottom, secondPillBottom)
                    .id(stretchCount)
                    .task { try? await Task.sleep(for: .seconds(AppModel.undoSeconds)); if !Task.isCancelled { removedStretch = nil } }
                }
    }

    @ViewBuilder private func pickOver(_ theme: Theme) -> some View {
                if let p = pick, let s = sheet {
                    ZStack(alignment: .bottom) {
                        SheetScrim { pick = nil }.transition(.scrim(reduce: reduce))
                        pickSheet(p, s).transition(.sheet(reduce: reduce))
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                }
    }

    @ViewBuilder private func howToOver(_ theme: Theme) -> some View {
                // How-to, from the lift's ⋯ menu, on the sheet spring over the log sheet.
                if let n = howTo {
                    ZStack(alignment: .bottom) {
                        SheetScrim { howTo = nil }.transition(.scrim(reduce: reduce))
                        HowToSheet(name: n) { howTo = nil }.transition(.sheet(reduce: reduce))
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                }
    }

    @ViewBuilder private func summaryOver(_ theme: Theme) -> some View {
                if let sm = summary {
                    LiftSummaryView(theme: theme, s: sm) { withAnimation(Motion.liftSummaryIn.animation) { summary = nil } }
                        .transition(reduce ? AnyTransition.opacity : AnyTransition.move(edge: .bottom))
                }
    }

    /// Lifts as cards, one at a time: a strength session, at every text size but the largest (those
    /// keep the one long page).
    private var cards: Bool { runLog == nil && stretchLog == nil && cardioLog == nil && !textSize.isAccessibilitySize }

    // MARK: the top: back, Hurt something, the session's name and clock

    private func head(_ s: LogSheet, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                RoundIconButton(kind: .back, theme: theme) { app.logOpen = false }
                    .padding(.leading, 14).padding(.top, 12)
                Spacer()
                // #pickInjury: the sheet goes down (the session stays on the bar, its draft kept), then Log an injury comes up.
                Button {
                    app.logOpen = false
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        app.trainSheet = .injuryLog
                    }
                } label: {
                    Text("Log an injury".uppercased()).kicker().foregroundStyle(theme.ink)
                        .accessibilityLabel("Log an injury")
                        .padding(.top, 22).padding(.trailing, gutter).padding(.leading, 12).padding(.bottom, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
            }
            // The title as every page has it (BigPageTop's height, then BigPageTitle).
            .frame(height: 58, alignment: .top)
            BigPageTitle(theme: theme, title: headTitle(s)).padding(.bottom, 4)
            if isEditing {
                // A saved session corrected: no clock, the day it was.
                Text(editLine).studio(14, 500, tracking: 0.56).foregroundStyle(theme.dim)
                    .padding(.leading, gutter)
            } else {
            HStack(spacing: 9) {
                // The clock until a time is typed; another day's session says which day instead.
                if isToday, runLog?.mins == nil {
                    BreathingDot(color: theme.ink).accessibilityHidden(true)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(elapsed()).studio(14, 500, tracking: 0.56).foregroundStyle(theme.dim)
                    }
                } else {
                    Text(ProgramMore.dateWords(app.logDate ?? app.day.today, today: app.day.today)).studio(14, 500, tracking: 0.56).foregroundStyle(theme.dim)
                }
            }
            .padding(.leading, gutter).padding(.top, 0)
            }
            // A day with two sessions: each by its name, the open one in ink (the old app's AM and PM
            // in the date row). The other re-opens the sheet there (goToLogSession).
            // Not while correcting a saved session: the sheet stays on that record.
            let names = Today.slotNames(app.records, date: s.today.day.today)
            if !isEditing, names.allSatisfy({ !$0.empty }) {
                HStack(spacing: 18) {
                    ForEach(names.indices, id: \.self) { i in
                        let n = names[i]
                        Button { if n.slot != s.today.slot { switchSlot(n.slot) } } label: {
                            Text(n.label.uppercased()).kicker()
                                .foregroundStyle(n.slot == s.today.slot ? theme.ink : theme.dim)
                                .lineLimit(1).padding(.vertical, 8).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel("\(n.label), \(n.slot == "pm" ? "afternoon" : "morning")")
                        .accessibilityAddTraits(n.slot == s.today.slot ? .isSelected : [])
                    }
                }
                .padding(.leading, gutter).padding(.top, 6)
            }
        }
    }

    /// goToLogSession(date, slot): the sheet built again for the other session on the day. The
    /// draft is already written on every change, so nothing typed is lost.
    private func switchSlot(_ slot: String) {
        flushDraft()
        if app.logDate == nil { app.logDate = app.day.today }
        app.logEditKey = nil
        app.logSlot = slot
        app.logType = nil
        rest = nil; restClosed = false; summary = nil; jump = nil; moreOpen = nil; page = nil
        undoSet = nil; note = nil; pick = nil; removed = nil; typeMenu = nil; typedSet = nil; wheel = nil
        oneClear()
        let t = app.logToday
        let st = makeSheet()
        sheet = st; drillFigs = Self.figures(st)
        if let k = clockKey, app.logOpenedAt[k] == nil { app.logOpenedAt[k] = app.clock.now }
        runLog = t.sessionType == "run" ? RunLog(t) : nil
        stretchLog = t.sessionType == "mobility" ? StretchLog(t) : nil
        cardioLog = t.sessionType == "cardio" ? CardioLog(t) : nil
        if t.sessionType != "strength" || app.logStage != .lifts { app.logStage = .lifts }
        Haptics.play(.tick)
    }

    /// A correction left without saving leaves no draft behind (Save has already cleared it).
    private func dropEditDraft() {
        guard isEditing, let s = sheet else { return }
        let key: String = "logdraft:\(s.today.day.today):\(s.today.slot)"
        if app.records[key] != nil { app.write([(key: key, value: nil)]) }
    }
    /// The sheet is on today, or on a day still ahead (its Save keeps the plan alone).
    private var isToday: Bool { (app.logDate ?? app.day.today) == app.day.today }
    private var isAhead: Bool { !isEditing && (app.logDate ?? app.day.today) > app.day.today }
    /// Correcting a saved session (Progress' Edit).
    private var isEditing: Bool { app.logEditKey != nil }
    /// "Editing · 15 Jun"
    private var editLine: String {
        let d: String = app.logDate ?? app.day.today
        return "Editing \u{00B7} " + ProgramMore.dateWords(d, today: app.day.today)
    }

    /// The open session's key for its clock ("date|slot").
    private var clockKey: String? { sheet.map { "\($0.today.day.today)|\($0.today.slot)" } }
    /// When the session's clock started: logging:<date>.at once a set is in (what the save keeps),
    /// else when its sheet was first opened. Both outlive the sheet, so reopening it keeps the time.
    private var sessionStart: Date {
        if let s = sheet, let at = LogSheet.startedAt(app.records, date: s.today.day.today, slot: s.today.slot) {
            return Date(timeIntervalSince1970: at / 1000)
        }
        return clockKey.flatMap { app.logOpenedAt[$0] } ?? app.clock.now
    }
    private func elapsed() -> String {
        let secs = max(0, Int(app.clock.now.timeIntervalSince(sessionStart)))
        return "\(secs / 60):" + String(format: "%02d", secs % 60)
    }

    private func stages(_ s: LogSheet, _ theme: Theme) -> some View {
        let list: [(AppModel.LogStage, String)] = [(.warmup, s.warmup.map { _ in "Warm-up" + (isPrepDone("warmup") ? " ✓" : "") }), (.lifts, runLog != nil ? "Run" : "Lifts"),
                                                    (.cooldown, s.cooldown.map { _ in "Cooldown" + (isPrepDone("cooldown") ? " ✓" : "") })]
            .compactMap { st, t in t.map { (st, $0) } }
        let labels: [String] = list.map { $0.1 }
        let selected: Int = list.firstIndex { $0.0 == app.logStage } ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            UnderlineTabs(theme: theme, labels: labels, selected: selected) { i in app.logStage = list[i].0 }
                .padding(.top, 8)
            Rule(theme: theme)
        }
        .padding(.horizontal, gutter)
    }

    // MARK: warm-up and cooldown

    /// Warm-up or cooldown: how long, its moves as cards to tick, then one button on to the lifts.
    private func prep(_ st: LogSheet.Stage, _ theme: Theme, list: String) -> some View {
        let big = st.big
        let warm = list == "warmup", done = isPrepDone(list)
        return VStack(alignment: .leading, spacing: 0) {
            Text(st.name.uppercased()).studio(11, 500, tracking: 1.0).foregroundStyle(theme.ink).padding(.top, 18)
            Text("\(big.value) \(big.unit)").studio(56, 300, tracking: -2.8).foregroundStyle(theme.ink).padding(.top, 2)
                .accessibilityLabel("\(big.value) \(big.unit)")
            VStack(spacing: 8) {
                ForEach(Array(st.drills.enumerated()), id: \.offset) { i, d in
                    drillRow(d, theme, list: list, figure: drillFigs[d.key], index: i)
                        .padding(.horizontal, 16).modifier(TileGround(theme: theme))
                }
            }
            .padding(.top, 22)
            PillButton(title: warm ? (runLog != nil ? "Start run" : "Start lifts") : done ? "Cooldown done \u{2713}" : "Cooldown done", theme: theme, size: .wide) {
                if warm { if !done { markPrepDone(list) }; app.logStage = .lifts } else { markPrepDone(list) }
            }
            .padding(.top, 22)
            if warm, !done {
                Button { app.logStage = .lifts } label: {
                    Text("Skip the warm-up").studio(14, 500).underline().foregroundStyle(theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 6)
            }
        }
        .padding(.horizontal, gutter)
    }

    /// The rows' figures, on every row that has one.
    static func figures(_ s: LogSheet) -> [String: String] {
        guard let t = Figures.bundled else { return [:] }
        var out: [String: String] = [:]
        for (st, figs) in [(s.warmup, s.warmupFigures(t)), (s.cooldown, s.cooldownFigures(t))] {
            guard let st, figs.count == st.drills.count else { continue }
            for (d, f) in zip(st.drills, figs) { if let f { out[d.key] = f } }
        }
        return out
    }

    private func drillRow(_ d: LogSheet.Drill, _ theme: Theme, list: String, figure: String? = nil, index: Int = 0) -> some View {
        let done = isDrillDone(d, list: list)
        // How to do it: its picture (or the word "How") opens the words in place, under the row.
        let how = DrillWords.how(d.text, content: app.content), open = how != nil && openDrill == d.key
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Button { toggleDrill(d, list: list) } label: {
                    HStack(alignment: .center, spacing: 14) {
                        ZStack {
                            Circle().strokeBorder(theme.ink, lineWidth: 1.5)
                            if done { Circle().fill(theme.ink); TickMark().stroke(theme.paper, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14) }
                        }
                        .frame(width: 26, height: 26)
                        // The name, then its dose on its own quieter line (one place for every row).
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.units.dose(d.text)).studio(17, 500).lineSpacing(0.65).foregroundStyle(theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            if let dose = d.dose {
                                Text(app.units.dose(dose)).studio(13, 500, tracking: 0.52).foregroundStyle(theme.dim)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(app.units.dose(d.text) + (d.dose.map { ", " + app.units.dose($0) } ?? ""))
                .accessibilityValue(done ? "done" : "not done")
                .accessibilityAddTraits(done ? [.isButton, .isSelected] : [.isButton])
                if figure != nil || how != nil {
                    Button { guard how != nil else { return }; Haptics.play(.tap); withAnimation(Motion.collapse.calm) { openDrill = open ? nil : d.key } } label: {
                        Group {
                            if let figure {
                                FigureView(id: figure, small: true, offset: Double(index % 3) * 0.4, theme: theme)
                                    .frame(width: 52, height: 52)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(figureWell.opacity(0.08)))
                            } else {
                                Text("How").studio(13, 500).underline().foregroundStyle(theme.ink).frame(width: 52, height: 52)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .disabled(how == nil)
                    .accessibilityHidden(how == nil)
                    .accessibilityLabel("How to do \(app.units.dose(d.text))")
                    .accessibilityValue(open ? "Open" : "Closed")
                }
            }
            if open, let how {
                Text(how).studio(15, 400).lineSpacing(3).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 40).padding(.bottom, 16)
                    .accessibilityLabel(how)
            }
        }
        .popWhen(done)
    }

    // MARK: lifts

    private func lifts(_ s: LogSheet, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // One block a set, grouped by lift: ink when done. The marks share the width: a long
            // session's (26 sets) get thinner rather than pushing the page wider than the screen.
            let gap: CGFloat = s.lifts.reduce(0) { $0 + $1.sets.count } > 14 ? 5 : 11
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(s.lifts.enumerated()), id: \.offset) { li, l in
                    if li > 0 { Color.clear.frame(width: gap - 2, height: 1) }
                    ForEach(Array(l.sets.enumerated()), id: \.offset) { _, x in
                        StickMark(done: x.done, color: theme.ink)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 16, alignment: .bottom)
            .padding(.top, 16)
            .accessibilityHidden(true)
            Text(s.progressLine.uppercased()).studio(10.5, 500, tracking: 1.05).foregroundStyle(theme.ink).lineLimit(1).padding(.top, 9)
            ForEach(Array(s.lifts.enumerated()), id: \.offset) { li, l in
                liftCard(li, l, s, theme).id("lift-\(li)").padding(.top, li == 0 ? 30.3 : 24)
            }
            // Add a lift, after the last lift (a session added from Day options starts empty).
            Button { withAnimation { pick = .add } } label: {
                HStack {
                    Text("Add a lift").studio(17, 500)
                    Spacer()
                    Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(theme.ink).frame(minHeight: 56).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .overlay(alignment: .bottom) { Rule(theme: theme) }
            .padding(.top, 30)
            restRow(theme).padding(.top, 24)
            PillButton(title: isAhead ? "Save plan" : "Save", theme: theme, size: .wide) { save() }
                .padding(.top, 28)
        }
        .padding(.horizontal, gutter)
    }

    private func liftCard(_ li: Int, _ l: LogSheet.Lift, _ s: LogSheet, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            // The name opens Swap exercise.
            Button { withAnimation { pick = .swap(li) } } label: {
                Text(Words.sentence(l.name)).studio(30, 400, tracking: -0.45).foregroundStyle(theme.ink)
                    .multilineTextAlignment(.leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .padding(.top, 23.4)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Swap exercise")
            // The lift being logged shows its figure, moving (lf-hero: 168 high, a faint well).
            let hero = s.next?.lift == li ? Figures.bundled.flatMap { LogSheet.liftFigure(l.name, $0) } : nil
            if let hero {
                // The figure opens How-to (the How-to link under the lift says the same to VoiceOver).
                FigureView(id: hero, theme: theme)
                    .frame(maxWidth: .infinity).frame(height: 168)
                    .background(RoundedRectangle(cornerRadius: 18).fill(figureWell.opacity(0.07)))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation { howTo = l.name } }
                    .accessibilityHidden(true)
                    .id("lf-hero")
                    .padding(.top, 16)
            }
            if let res = LiftSummary(s, lift: li) {
                HStack(spacing: 6) {
                    Text("\u{2713}").studio(13, 500).accessibilityHidden(true)
                    Text(app.units.dose(res.line)).studio(13, 500).lineLimit(2).minimumScaleFactor(0.8)
                }
                .foregroundStyle(theme.ink)
                .padding(.top, 10)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Done, " + res.line)
            }
            Text(app.units.dose(l.aim)).studio(12, 500, tracking: 0.36).foregroundStyle(theme.ink).opacity(0.6).fixedSize(horizontal: false, vertical: true).padding(.top, hero != nil ? 19.3 : 17.3)
            // Where today's weight came from (AppCore WhyLine).
            if let w = l.whyNow {
                Text("Why: " + w).studio(12, 500).foregroundStyle(theme.ink).opacity(0.6).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            if let c = l.coach {
                Text("Your coach: " + c).studio(12, 500).foregroundStyle(theme.ink).opacity(0.6).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            // Last time's sets ("Last time 97.5 kg × 5, 5, 5"); the aim line above has today's change.
            if let lt = l.lastTimeLine {
                Text(lt).studio(12, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            VStack(spacing: 0) {
                ForEach(Array(l.sets.enumerated()), id: \.offset) { si, x in
                    setRow(li, si, l, x, theme)
                    Rule(theme: theme)
                    Spacer().frame(height: 6)
                }
            }
            .padding(.top, 16.5)
            if let p = l.plates(min: s.plateJump / 2) {
                Text(p).studio(12, 500).foregroundStyle(theme.ink).padding(.top, 12.5)
            }
            if let ld = l.lastDone {
                Text("Set \(ld + 1): how many more reps could you do?").studio(12, 500).foregroundStyle(theme.ink).padding(.top, 20)
                HStack(spacing: 8) {
                    ForEach(0..<4) { r in
                        let on = l.rir == r
                        Button { setRir(li, r) } label: {
                            Text(r == 3 ? "3+" : "\(r)").studio(16, 500).foregroundStyle(on ? theme.paper : theme.ink)
                                .frame(width: 74, height: 46)
                                .background(Capsule().fill(on ? theme.ink : .clear))
                                .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1)).contentShape(Capsule())
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel(r == 3 ? "3 or more reps" : r == 1 ? "1 more rep" : "\(r) more reps")
                        .accessibilityAddTraits(on ? [.isSelected] : [])
                    }
                }
                .padding(.top, 12)
            }
            if let fe = l.feltEasy(jump: s.plateJump) {
                let nk = s.nextKg(lift: li, today: s.today.day.today)
                let set = nk.map { app.records.object($0.key)?.number("kg") == $0.kg && app.records.object($0.key)?.string("date") == s.today.day.today } ?? false
                let nextText: String = "Next time: " + (nk.map { app.units.weight($0.kg) } ?? "\u{2013}")
                HStack {
                    Text(set ? nextText : fe).studio(13, 500)
                    Spacer()
                    if set { Text("\u{2713}").studio(13, 500) } else {
                        Button {
                            guard let nk else { return }
                            app.write([(nk.key, nk.value)]); note = "Next time: \(app.units.weight(nk.kg))"
                        } label: { Text("Yes").studio(13, 500).lineBox(38).contentShape(Rectangle()) }
                        .buttonStyle(.studio)
                    }
                }
                .foregroundStyle(theme.ink)
                .frame(height: 38)
                .calloutRule(theme)
                .padding(.top, 18)
            }
            liftActions(li, l, theme).padding(.top, 6)
        }
    }

    /// "+ Add set · Swap · How-to" as links, and the lift's ⋯ for the rarer things (warm-up sets,
    /// superset, tags, remove), as the old app's st-acts and lf-menu.
    private func liftActions(_ li: Int, _ l: LogSheet.Lift, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                Button { change { $0.addSet(lift: li) } } label: { actLink("+ Add set", theme) }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Add set to \(l.name)")
                Button { withAnimation { pick = .swap(li) } } label: { actLink("Swap", theme) }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Swap \(l.name)")
                Button { withAnimation { howTo = l.name } } label: { actLink("How to", theme) }
                    .buttonStyle(.studio)
                    .accessibilityLabel("How-to for \(l.name)")
                Spacer(minLength: 0)
                Button { withAnimation(Motion.collapse.calm) { moreOpen = moreOpen == li ? nil : li } } label: {
                    Text("\u{22EF}").studio(20, 500).foregroundStyle(theme.dim).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel("More for \(l.name)")
            }
            if moreOpen == li {
                VStack(spacing: 0) {
                    Rule(theme: theme)
                    if sheet?.canWarm(lift: li) == true { menuRow("Add warm-up sets", theme) { change { $0.addWarmupSets(lift: li) }; moreOpen = nil } }
                    if sheet?.pairOf(lift: li) != nil {
                        menuRow("Unpair superset", theme) { change { _ = $0.toggleSuperset(lift: li) }; moreOpen = nil }
                    } else if sheet?.canPair(lift: li) == true {
                        menuRow("Superset with next", theme) {
                            var t: String? = nil
                            change { t = $0.toggleSuperset(lift: li) }
                            moreOpen = nil
                            if let t { note = t }
                        }
                    }
                    menuRow("Edit tags", theme) { moreOpen = nil; withAnimation { pick = .tags(li) } }
                    menuRow("Remove lift", theme, color: theme.bad) {
                        moreOpen = nil
                        guard var s = sheet, let gone = s.removeLift(li) else { return }
                        sheet = s; writeDraft(s); removed = (gone, li)
                    }
                }
                .transition(.opacity)
                .id(li == 0 ? "lf-menu" : "lf-menu-\(li)")
            }
        }
    }

    /// A lift's link: small spaced capitals, 44 pt tall to the finger.
    private func actLink(_ t: String, _ theme: Theme) -> some View {
        Text(t.uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim)
            .frame(minHeight: 44).contentShape(Rectangle())
    }

    private func menuRow(_ t: String, _ theme: Theme, color: Color? = nil, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            // lf-menu: small capitals, no rules between, as the old app.
            Text(t.uppercased()).studio(12, 500, tracking: 1.44).foregroundStyle(color ?? theme.ink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(t)
    }

    /// Add a lift's list: the lifts you log, most often first, then every other one we have.
    private var addable: [PickListSheet.Item] {
        app.model("liftIndex") { LiftSwap.index(records: $0.records, content: $0.content) }
            .map { .init(id: $0.key, title: $0.name, sub: $0.sub, also: $0.haystack) }
    }
    /// A lift added under a name we do not have: that name alone, only when switched on (AppCore LiftWanted).
    private func wantLift(_ it: PickListSheet.Item) {
        guard !MotionShots.still, UserDefaults.standard.bool(forKey: LiftWanted.key),
              let name = LiftWanted.name(for: it.title, content: app.content) else { return }
        Task { await SyncClient.shared.wantLift(name) }
    }

    /// Swap lift, Add a lift and Edit tags, as list sheets over the log sheet.
    @ViewBuilder private func pickSheet(_ p: LogPick, _ s: LogSheet) -> some View {
        switch p {
        case .swap(let li):
            let a = s.alternatives(lift: li, limit: 60)
            let here = Set(s.lifts.map { Today.histKey($0.name) })
            let near: [PickListSheet.Item] = a.list.filter { !here.contains(Today.histKey($0.name)) }.map { .init(id: $0.id, title: $0.name, sub: $0.sub) }
            let names: Set<String> = Set(near.map { $0.title } + [s.lifts[safe: li]?.name ?? ""])
            let rest: [PickListSheet.Item] = s.liftNames.filter { !names.contains($0) && !here.contains(Today.histKey($0)) }.map { .init(id: $0, title: $0, sub: "") }
            // A lift the library does not know has no neighbours: the whole library.
            PickListSheet(title: "Swap exercise", lead: a.lead, items: near.isEmpty ? rest : near, search: true,
                          pick: { it in pick = nil; swapFor(li, it.title) },
                          close: { pick = nil }, pinnable: !near.isEmpty, using: true, more: near.isEmpty ? [] : rest)
        case .add:
            PickListSheet(title: "Add a lift", lead: nil, items: addable.filter { x in !s.lifts.contains { Today.histKey($0.name) == Today.histKey(x.title) } }, search: true,
                          pick: { it in change { $0.addLift(it.title) }; pick = nil; page = max(0, (sheet?.lifts.count ?? 1) - 1); wantLift(it) },
                          close: { pick = nil })
        case .tags(let li):
            let e = s.lifts[li].exercise
            let areas = app.content.planConstants["BODY_AREAS"].entries.map { (key: $0.0, label: $0.1.str ?? $0.0) }
            TagsSheet(name: s.lifts[li].name, areas: areas, movements: app.content.planConstants["MOVEMENT_TYPES"].entries.map { (key: $0.0, label: $0.1.str ?? $0.0) },
                      area: e.string("area") ?? "", movement: e.string("movement") ?? "",
                      save: { a, m in change { $0.lifts[li].exercise["area"] = .string(a); $0.lifts[li].exercise["movement"] = .string(m) }; pick = nil },
                      close: { pick = nil })
        }
    }

    /// Swap a lift, with Undo: the sets already ticked on the old one come back with it.
    private func swapFor(_ li: Int, _ name: String) {
        guard var s = sheet, let old = s.swapLift(li, to: name) else { return }
        sheet = s; writeDraft(s)
        let slot: String = s.today.slot, day: String = s.today.day.today
        app.showToast("Swapped to \(name)", undo: {
            guard app.logOpen, var now = sheet, now.today.slot == slot, now.today.day.today == day, now.lifts[safe: li]?.name == name else { return }
            now.unswap(old, at: li)
            sheet = now; writeDraft(now)
        })
    }

    private func change(_ f: (inout LogSheet) -> Void) {
        guard var s = sheet else { return }
        f(&s); sheet = s; writeDraft(s)
        followLock(s)
    }

    /// The set the Lock Screen's button logs: where the sheet jumped for a superset, else the set in front.
    private func lockTarget(_ s: LogSheet) -> (lift: Int, set: Int)? {
        if let j = jump, s.lifts.indices.contains(j.lift), s.lifts[j.lift].sets.indices.contains(j.set), !s.lifts[j.lift].sets[j.set].done { return j }
        return frontSet(s)
    }
    /// A weight, a set or a lift changed on the sheet: the Lock Screen's button says the same.
    private func followLock(_ s: LogSheet) {
        guard !isEditing, s.today.sessionType == "strength" else { return }
        LiveSession.follow(s.lockState(lockTarget(s)), rest: rest, charge: NativeBridge.lastCharge)
    }
    /// Sets were logged from the Lock Screen (LockSession.swift): this sheet shows them. The draft
    /// holds the whole sheet and is written at every change, so reading it again loses nothing.
    private func lockLoggedHere() {
        guard let was = sheet, !isEditing, runLog == nil, stretchLog == nil, cardioLog == nil else { return }
        // Only the session the press was for.
        guard let up = app.lockUp, up.day == was.today.day.today, up.slot == was.today.slot else { return }
        var st: LogSheet
        if was.today.day.today == app.day.today { st = makeSheet() } else {
            // Past midnight: still the session it began as, not the new day's.
            var t = Today(day: was.today.day, records: app.records, content: app.content, sessionType: "strength", slot: was.today.slot)
            t.learned = was.today.learned
            st = LogSheet(t)
        }
        sheet = st
        summary = nil; undoSet = nil
        oneClear()
        if let l = up.lift, let n = up.set, st.lifts.indices.contains(l), st.lifts[l].sets.indices.contains(n) {
            // The log bar logs the same set next; the cards follow to its lift (onChange of jump).
            jump = (lift: l, set: n)
        } else {
            jump = nil
            // Every set in: the whole session's card, where Finish is.
            if cards, st.next == nil { go(st.lifts.count) }
        }
    }

    /// "drop set", "to failure", or nil for a normal set.
    static func typeWord(_ t: String?) -> String? {
        if t == "d" { return "drop set" }
        if t == "f" { return "to failure" }
        return nil
    }

    private func setRow(_ li: Int, _ si: Int, _ l: LogSheet.Lift, _ x: LogSheet.SetRow, _ theme: Theme) -> some View {
        HStack(spacing: 0) {
            let wi = sheet?.workIndex(lift: li)[safe: si] ?? si
            // The set number opens the set type menu: Normal, Warm-up, Drop set, Failure (W, D, F).
            Button { free { typeMenu = (li, si) } } label: {
                HStack(spacing: 5) {
                    Text(x.badge(wi)).studio(13, 500, tracking: 1.04).foregroundStyle(theme.ink).opacity(0.6)
                    Triangle().fill(theme.ink).frame(width: 8, height: 5).opacity(0.7 * 0.6)
                }
                .frame(width: 42, height: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel(typeSpoken(l, si))
            .accessibilityHint("Normal, warm-up, drop set or failure")
            VStack(alignment: .leading, spacing: 3.1) {
                if x.warm { Text("warm-up").studio(14, 500, tracking: 0.14).foregroundStyle(theme.ink) } else {
                    if let r = l.range { Text(Dose.tidy(r)).studio(14, 500, tracking: 0.14).foregroundStyle(theme.ink) }
                    // A drop set or a set to failure says so under its D or F (last time's sets are
                    // in the line over the rows, so a row no longer repeats them).
                    if let w = Self.typeWord(x.type) {
                        Text(w).studio(11, 500).foregroundStyle(theme.dim)
                    }
                }
            }
            // Narrow phones (and larger text) take the room from here first, so the tick always fits.
            .frame(minWidth: 40, maxWidth: 83, alignment: .leading)
            box(loadNumber(l, x), theme, done: x.done, spoken: "Set \(si + 1) " + (l.resultUnit == nil ? "weight" : "result"), unit: loadSpoken(l)) { free { startEdit(li, si, "kg", x.weight) } }
            Spacer(minLength: 8).frame(maxWidth: 14)
            box(fmt(x.reps), theme, done: x.done, spoken: "Set \(si + 1) " + (l.isHold ? "seconds" : "reps"), unit: l.isHold ? "seconds" : "reps") { free { startEdit(li, si, "reps", x.reps) } }
            Spacer(minLength: 8)
            Button { free { toggleSet(li, si) } } label: {
                ZStack {
                    Circle().fill(theme.ink).scaleEffect(x.done ? 1 : 0.001)
                        .animation(reduce ? nil : Motion.rowTick.animation, value: x.done)
                    Circle().strokeBorder(theme.ink, lineWidth: 1)
                    TickMark().stroke(x.done ? theme.paper : theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 16, height: 16)
                        .animation(reduce ? nil : .easeInOut(duration: 0.15).delay(0.1), value: x.done)
                }
                .frame(width: 40, height: 40)
                .popWhen(x.done)
                .fixedSize()
                .padding(2).contentShape(Rectangle()).padding(-2)
            }
            .buttonStyle(.studio)
            .accessibilityLabel(setSpoken(si, l, x))
            .accessibilityValue(x.done ? "done" : "not done")
            .accessibilityAddTraits(x.done ? [.isSelected] : [])
            // The hold to delete, for VoiceOver.
            .accessibilityAction(named: "Delete set") { deleteSet(li, si) }
        }
        .frame(minHeight: 68)
        // Logged: the row takes a light shade, so a done set reads at a glance.
        .background {
            RoundedRectangle(cornerRadius: 12).fill(theme.ink.opacity(x.done ? 0.06 : 0))
                .padding(.horizontal, -10).padding(.vertical, 4)
                .animation(reduce ? nil : .easeOut(duration: 0.2), value: x.done)
        }
        .holdToDelete(theme) { holdDelete(li, si) } released: { releaseHold() }
    }

    private func setSpoken(_ si: Int, _ l: LogSheet.Lift, _ x: LogSheet.SetRow) -> String {
        var s: String = "Set \(si + 1) of \(l.name)"
        if x.weight != nil { s += ", " + loadNumber(l, x) + " " + loadSpoken(l) }
        if let r = x.reps { s += " for " + fmt(r) + (l.isHold ? " seconds" : r == 1 ? " rep" : " reps") }
        return s
    }
    /// A set's weight in your unit, or a jump's or a throw's own cm or m.
    private func loadNumber(_ l: LogSheet.Lift, _ x: LogSheet.SetRow) -> String {
        guard let w = x.weight else { return "\u{2013}" }
        return l.resultUnit == nil ? app.units.weightNumber(w) : fmt(w)
    }
    private func loadSpoken(_ l: LogSheet.Lift) -> String {
        guard let u = l.resultUnit else { return app.units.wSpoken }
        return u == "cm" ? "centimetres" : u == "m" ? "metres" : u
    }
    /// "Set 1 of 4, normal"
    private func typeSpoken(_ l: LogSheet.Lift, _ si: Int) -> String {
        let x: LogSheet.SetRow? = l.sets[safe: si]
        return l.setWords(si) + (x?.warm == true ? "" : ", " + (Self.typeWord(x?.type) ?? "normal"))
    }

    private func deleteSet(_ li: Int, _ si: Int) {
        guard var s = sheet else { return }
        guard let gone = s.deleteSet(lift: li, set: si) else {
            // The only set: the lift itself goes from its menu.
            note = "The only set. Remove the lift from its \u{22EF} menu."
            return
        }
        sheet = s; writeDraft(s)
        Haptics.play(.thud)
        undoCount += 1
        undoSet = (li, si, gone, sheet?.lifts[safe: li]?.name ?? "")
    }

    private func box(_ text: String, _ theme: Theme, done: Bool = false, spoken: String, unit: String, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            // A logged set's numbers in full ink and a touch heavier; still to do, grey.
            Text(text).studio(20, done ? 500 : 400, tracking: -0.2).foregroundStyle(done ? theme.ink : theme.dim)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
                .frame(minWidth: 58, maxWidth: 78, minHeight: 44, maxHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(theme.field))
        }
        .buttonStyle(.studio)
        .accessibilityLabel(spoken)
        .accessibilityValue(text == "\u{2013}" ? "empty" : "\(text) \(unit)")
        .accessibilityHint("Double tap to pick. Later sets not yet done follow it.")
    }

    private func logBar(_ s: LogSheet, _ n: (lift: Int, set: Int), _ theme: Theme) -> some View {
        HStack(spacing: 10) {
            if let r = rest {
                restInBar(r, s, n, theme)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    // The whole name: two lines, then a touch smaller, never "…".
                    Text(Words.sentence(s.lifts[n.lift].name)).studio(17, 500).lineLimit(2).minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                    // Its own clock, so it moves every second (not only when something else redraws).
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(barClockLine(s, set: n.set)).studio(11, 500, tracking: 0.66).opacity(0.65).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .foregroundStyle(theme.paper)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                logNext(n.lift, n.set)
            } label: {
                LogSetPill(theme: theme, morphAt: morphAt)
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Log set \(n.set + 1) of \(s.lifts[n.lift].name)")
        }
        .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 8)
        .frame(minHeight: 64)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(theme.ink))
    }

    /// The run form's picked kind names the sheet ("Tempo run"); otherwise the session's title.
    private func headTitle(_ s: LogSheet) -> String {
        if let r = runLog, let t = r.title { return t }
        if let c = cardioLog { return c.kind.label }
        return s.title
    }
    /// Whether a bar floats at the bottom (the run's, the stretch session's, Log set or Finish).
    private func hasBar(_ s: LogSheet) -> Bool {
        if stretchLog != nil || cardioLog != nil { return true }
        if runLog != nil { return app.logStage == .lifts }
        return app.logStage == .lifts && (barSet(s) != nil || s.totalSets > 0)
    }

    /// The lift or stretch Undo pill sits above the set one (or a note) when both are up.
    private var secondPillBottom: CGFloat { undoSet != nil || note != nil ? 156 : 100 }

    private func barClockLine(_ s: LogSheet, set: Int) -> String { LogSheet.barLine(set: set, clock: elapsed(), done: s.doneSets, total: s.totalSets) }

    /// Resting: the countdown (it opens the full rest timer) and +30s, beside Log set.
    private func restInBar(_ r: RestTimer, _ s: LogSheet, _ n: (lift: Int, set: Int), _ theme: Theme) -> some View {
        HStack(spacing: 8) {
            Button { restClosed = false } label: {
                HStack(spacing: 8) {
                    Image(systemName: "timer").font(.system(size: 17, weight: .regular)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text(r.clock(nowMs)).studio(22, 300, steady: true).monospacedDigit()
                        }
                        Text(restBarLine(s, n)).studio(10, 500, tracking: 0.8).opacity(0.65).lineLimit(2).minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .foregroundStyle(theme.paper)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Rest, \(r.clock(nowMs)) left")
            .accessibilityHint("Opens the rest timer")
            Button { rest?.addThirty() } label: {
                Text("+30S").studio(12, 500, tracking: 1.2).foregroundStyle(theme.paper)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .overlay(Capsule().strokeBorder(theme.paper.opacity(0.45), lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Add 30 seconds")
        }
    }
    private func restBarLine(_ s: LogSheet, _ n: (lift: Int, set: Int)) -> String {
        LogSheet.restBarLine(name: s.lifts[n.lift].name, set: n.set)
    }

    /// Every set done: the bar finishes the session (Save).
    private func finishBar(_ s: LogSheet, _ theme: Theme) -> some View {
        Button { save() } label: {
            Text(finishWords(s)).studio(13, 500, tracking: 1.56).foregroundStyle(theme.paper)
                .frame(maxWidth: .infinity).frame(height: 64)
                .background(Capsule().fill(theme.ink))
                .contentShape(Capsule())
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel("Finish, \(s.doneSets) of \(s.totalSets) sets done")
    }
    private func finishWords(_ s: LogSheet) -> String {
        let n: String = "\(s.doneSets) OF \(s.totalSets)"
        let lead: String = isEditing ? "SAVE CHANGES" : isAhead ? "SAVE PLAN" : "FINISH"
        return lead + " \u{00B7} " + n
    }

    private func fmt(_ v: Double?) -> String {
        guard let v else { return "\u{2013}" }
        return v == v.rounded() ? String(Int(v)) : String(format: "%g", (v * 100).rounded() / 100)
    }

    // MARK: changes

    /// Whose warm-up and cooldown the sheet shows: its own session's, or (on another day) today's.
    private var prepSlot: String {
        if let s = sheet, s.today.day.today == app.day.today { return s.today.slot }
        return app.today.slot
    }
    private func isPrepDone(_ list: String) -> Bool { LogSheet.prepDone(app.records, list: list, date: app.day.today, slot: prepSlot) }
    /// Mark done toggles: done again takes it back (wirePrepChecks).
    private func markPrepDone(_ list: String) {
        let done = isPrepDone(list)
        app.write([LogSheet.prepWrite(app.records, list: list, date: app.day.today, slot: prepSlot, nowMs: nowMs.rounded())])
        let word = list == "warmup" ? "Warm-up" : "Cooldown"
        app.showToast(done ? "\(word) marked not done" : "\(word) complete")
    }
    private func doneIds(_ list: String) -> [String] { LogSheet.drillIds(app.records, list: list, date: app.day.today, slot: prepSlot) }
    private func isDrillDone(_ d: LogSheet.Drill, list: String) -> Bool { doneIds(list).contains(d.key) }
    private func toggleDrill(_ d: LogSheet.Drill, list: String) {
        guard let st = list == "cooldown" ? sheet?.cooldown : sheet?.warmup else { return }
        app.write(LogSheet.toggleDrill(d, list: list, stage: st, records: app.records, today: app.day.today, slot: prepSlot))
        // Only the two lists are read again: the lifts stay as they are on the sheet.
        let fresh = makeSheet()
        sheet?.warmup = fresh.warmup; sheet?.cooldown = fresh.cooldown
    }
    /// The sheet on its day. Another day's has no warm-up or cooldown: ticking them would go on today.
    private func makeSheet() -> LogSheet {
        var s = LogSheet(app.logToday)
        if app.logDate != nil, app.logDate != app.day.today { s.warmup = nil; s.cooldown = nil }
        return s
    }
    /// The rest row under the lifts (#restTimer): Rest or Stop, the clock, and the four lengths.
    private func restRow(_ theme: Theme) -> some View {
        // With nothing picked, the rest the lift in front calls for, and no length marked.
        let front: (lift: Int, set: Int)? = sheet.flatMap { frontSet($0) }
        let own: Double? = front.flatMap { f in sheet?.restSeconds(lift: f.lift, picked: nil, warm: sheet?.lifts[f.lift].sets[f.set].warm ?? false, set: f.set) }
        let chosen: Double = restPicked ?? own ?? RestTimer.defaultSeconds
        let running = rest != nil
        return VStack(spacing: 0) {
            Rectangle().fill(theme.line).frame(height: 1)
            HStack(spacing: 14) {
                Button {
                    if running { rest = nil; restClosed = false }
                    else { rest = RestTimer(seconds: chosen, nowMs: nowMs); restClosed = true }
                } label: {
                    Text(running ? "STOP" : "REST").studio(12, 500, tracking: 1.44).foregroundStyle(theme.ink)
                        .padding(14).contentShape(Rectangle()).padding(-14)
                }
                .buttonStyle(.studio)
                .accessibilityLabel(running ? "Stop rest" : "Start rest")
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(rest.map { $0.clock(nowMs) } ?? RestTimer.clockText(chosen * 1000)).studio(28, 300, steady: true).monospacedDigit().foregroundStyle(theme.ink)
                }
                Spacer()
                ForEach(RestTimer.presets, id: \.self) { sec in
                    Button {
                        // Tapped again, it goes back to the lift's own rest.
                        if restPicked == sec { restPicked = nil; return }
                        restPicked = sec
                        if rest != nil { rest = RestTimer(seconds: sec, nowMs: nowMs) }
                    } label: {
                        Text(Int(sec) % 60 == 0 ? "\(Int(sec) / 60)M" : "\(Int(sec))S").studio(12, 500, tracking: 0.72)
                            .foregroundStyle(sec == restPicked ? theme.ink : theme.dim).padding(.vertical, 7)
                            .padding(.vertical, 8).padding(.horizontal, 7).contentShape(Rectangle()).padding(.vertical, -8).padding(.horizontal, -7)
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(Int(sec) % 60 == 0 ? "\(Int(sec) / 60) minute rest" : "\(Int(sec)) second rest")
                    .accessibilityAddTraits(sec == restPicked ? [.isSelected] : [])
                }
            }
            .padding(.top, 14)
        }
    }

    /// Log set on the bar: it moves on to the next set at once, so a second tap within half a
    /// second is the same tap.
    private func logNext(_ li: Int, _ si: Int) {
        let now = Date()
        guard !LockLog.isRepeat(nowMs: now.timeIntervalSince1970 * 1000, lastMs: app.setLoggedAt.timeIntervalSince1970 * 1000) else { return }
        app.setLoggedAt = now
        if !reduce { morphAt = now }
        toggleSet(li, si)
    }
    private func toggleSet(_ li: Int, _ si: Int) {
        guard var s = sheet, s.lifts.indices.contains(li), s.lifts[li].sets.indices.contains(si) else { return }
        // A set taken back: the lock screen goes to the last one still in, and offers this one again.
        if s.lifts[li].sets[si].done {
            dropEasy(li, s)
            s.lifts[li].sets[si].done = false
            sheet = s
            writeDraft(s)
            guard !isEditing else { return }
            let up = s.upNext(after: li)
            if let last = s.lifts[li].lastDone, let lines = s.liveLines(lift: li, set: last, next: up) {
                LiveSession.change(lines, lock: s.lockState(up), rest: rest, charge: NativeBridge.lastCharge)
            } else if s.doneSets == 0 { LiveSession.end() } else { followLock(s) }
            return
        }
        // Ticked: the one path the Lock Screen's button takes too (AppCore LogSheet.tick). It writes
        // the draft and says what rest the set calls for and what comes next.
        guard let k = s.tick(lift: li, set: si, nowMs: nowMs.rounded(), picked: restPicked, live: app.records) else { return }
        sheet = s
        app.write(k.writes)
        // Ticking a set starts the rest it calls for (restNow); unticking leaves the clock alone.
        // A correction ticks quietly: no rest, best or lock-screen set for a session already done.
        if !isEditing {
            let l = s.lifts[li], w: Double? = l.resultUnit == nil ? l.sets[si].weight : nil
            if LogSheet.isNewBest(weight: w, best: LogSheet.bestKg(l.name, records: app.records, before: app.day.today)) {
                app.celebrateOnce(Celebration.bestKey(lift: l.name, day: app.day.today),
                                  say: Celebration.bestLine(lift: l.name, kg: w ?? 0, reps: Int(l.sets[si].reps ?? 0), units: app.units))
            }
            if let secs = k.restSeconds {
                // The rest runs in the log bar; its clock opens the full countdown.
                rest = RestTimer(seconds: secs, nowMs: nowMs)
                restClosed = true
            } else {
                // Straight on to the other half, or nothing left to do: an older rest stops too.
                rest = nil
            }
            // The lock screen and the Dynamic Island: this set, the next one and its Log button, the rest (LiveSession).
            if let lines = k.lines {
                LiveSession.set(lines, title: s.title, lock: k.lock, rest: rest, charge: NativeBridge.lastCharge)
            }
            // A superset: on to the other half, 350 ms on, as the web (the first half rests no time).
            if let o = s.pairOf(lift: li), let to = s.nextAfter(lift: li), s.lifts[to.lift].name == o {
                Task { try? await Task.sleep(for: .milliseconds(350)); jump = to }
            } else { jump = nil }
            // A finished lift keeps a one-line result in its card; the full card only for a new best.
            if let sm = LiftSummary(s, lift: li), LogSheet.liftSetBest(s.lifts[li], records: app.records, before: app.day.today) {
                Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(Motion.liftSummaryIn.animation) { summary = sm } }
            }
        }
    }
    /// The set the log bar logs: the superset's other half when the sheet jumped there, else the next.
    private func barSet(_ s: LogSheet) -> (lift: Int, set: Int)? {
        if let j = jump, s.lifts.indices.contains(j.lift), s.lifts[j.lift].sets.indices.contains(j.set), !s.lifts[j.lift].sets[j.set].done { return j }
        return s.next
    }
    /// The set the screen is on: the card in front's next (or the one its Next goes to); on the long
    /// page, the log bar's.
    private func frontSet(_ s: LogSheet) -> (lift: Int, set: Int)? {
        guard cards, let p = page else { return barSet(s) }
        if let si = s.nextSet(lift: p) { return (p, si) }
        let to = s.liftAfter(p)
        return s.nextSet(lift: to).map { (to, $0) }
    }
    private var nowMs: Double { app.clock.now.timeIntervalSince1970 * 1000 }
    /// More weight next time was for the lift as it stood: a set or an answer changed takes it back.
    private func dropEasy(_ li: Int, _ s: LogSheet) {
        guard let nk = s.nextKg(lift: li, today: s.today.day.today), easyTaken(nk) else { return }
        app.write([(nk.key, nil)])
    }
    private func setRir(_ li: Int, _ r: Int) {
        guard var s = sheet else { return }
        dropEasy(li, s)
        s.lifts[li].rir = s.lifts[li].rir == r ? nil : r
        sheet = s
        writeDraft(s)
    }
    private func startEdit(_ li: Int, _ si: Int, _ field: String, _ v: Double?) {
        logTyped(movingTo: li, si)
        guard let s = sheet else { return }
        guard let l = s.lifts[safe: li] else { return }
        var w: Wheel = field == "kg" ? s.kgWheel(lift: li) : s.repsWheel(lift: li)
        // An empty box opens at nothing (a jump at its best), or at the bottom of the range.
        w.opens = field == "kg" ? (l.best ?? 0) : (l.repLow ?? w.min)
        // The weight wheel turns in your unit (kg or lb); the set keeps kg.
        let text: String = v.map { field == "kg" && l.resultUnit == nil ? app.units.weightNumber($0).replacingOccurrences(of: ",", with: "") : fmt($0) } ?? ""
        wheel = WheelRequest(wheel: w, field: text) { t in commitWheel(li, si, field, t, was: v) }
    }
    /// The wheel's value into the set, and every later set of the lift not yet ticked.
    private func commitWheel(_ li: Int, _ si: Int, _ field: String, _ t: String, was: Double?) {
        let v: Double? = field == "kg" && sheet?.lifts[safe: li]?.resultUnit == nil ? app.units.kg(fromInput: t, was: was) : Double(t)
        if v == was { return }
        change { $0.setValue(lift: li, set: si, field: field, v) }
        // (One set at a time has its own Log set for that.)
        if cards, !oneOn, !isEditing, sheet?.lifts[safe: li]?.sets[safe: si]?.done == false { typedSet = (li, si) }
    }
    /// Typed into a set, then on to one further down: the typed one is logged, as if by Log set.
    private func logTyped(movingTo li: Int, _ si: Int) {
        guard cards, let t = typedSet else { return }
        guard LogSheet.movedOn(from: t, to: (li, si)) else { return }
        typedSet = nil
        guard let x = sheet?.lifts[safe: t.lift]?.sets[safe: t.set], !x.done, x.reps != nil else { return }
        toggleSet(t.lift, t.set)
    }
    /// A typed change: the form's draft goes 400 ms after the last one.
    private func draftSoon(minutesTyped: Bool) {
        draftMinutes = (draftMinutes ?? false) || minutesTyped
        draftTask?.cancel()
        draftTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            flushDraft()
        }
    }
    /// The pending form draft, written now.
    private func flushDraft() {
        guard let typed = draftMinutes else { return }
        draftTask?.cancel(); draftTask = nil; draftMinutes = nil
        if let r = runLog { app.write(r.draftRecords(nowMs: nowMs, records: app.records, minutesTyped: typed)) }
        else if let st = stretchLog { app.write(st.draftRecords(nowMs: nowMs, records: app.records)) }
        else if let c = cardioLog { app.write(c.draftRecords(nowMs: nowMs, records: app.records)) }
    }
    /// Saved: nothing pending is written after the save.
    private func dropPendingDraft() { draftTask?.cancel(); draftTask = nil; draftMinutes = nil }

    /// The draft as it stands; logging:<date> with the first set ticked (it is when the session started).
    private func writeDraft(_ s: LogSheet) {
        app.write(s.draftRecords(nowMs: nowMs.rounded(), live: app.records))
    }
    /// A run's or a stretch session's Save: an error keeps the sheet open with its note; else the
    /// sheet goes, and a logged session gets the Session done page.
    private func saveForm(_ r: FormSave) {
        guard app.logOpen else { return }          // a second tap while the sheet goes
        if r.isError { note = r.toast; Haptics.play(.warning); return }
        let dayWas: String = app.logDate ?? app.day.today
        let kind: String = runLog != nil ? "run" : cardioLog != nil ? "cardio" : "mobility"
        dropPendingDraft()
        let editing: Bool = isEditing, here: Bool = isToday
        app.write(r.writes)
        app.logOpen = false
        if editing { app.showToast(r.toast); return }
        // Another day's session leaves today's clock and rest alone, and is said in a line, not
        // with today's Session done page.
        if here { endSessionClock(); LiveSession.end() }
        app.showToast(r.logged && !here ? "Saved to " + ProgramMore.dateWords(dayWas, today: app.day.today) : r.toast)
        if r.logged {
            if here {
                app.trainAfterSave(kind)
                app.showSessionDone(r.writes.first { $0.key.hasPrefix("training:") }?.key)
            }
            if let monday = TrainWeek.weekDone(day: app.day, records: app.records) {
                app.celebrateOnce(Celebration.weekKey(monday: monday), say: "Every planned session done this week")
            }
        }
    }

    /// Saved: the rest, its alert and the session's clock go with the sheet.
    private func endSessionClock() {
        rest = nil; restPicked = nil
        app.logOpenedAt = [:]
    }

    private func save() {
        guard app.logOpen, let s = sheet else { return }
        let sr = app.readings.sr
        let editing: Bool = isEditing
        let writes = s.saveRecords(nowMs: (app.clock.now.timeIntervalSince1970 * 1000).rounded(), morningScore: sr.available ? sr.shown : nil, live: app.records)
        if isAhead {
            // A day still ahead: its plan, and nothing logged.
            let d: String = s.today.day.today
            app.write(writes.filter { $0.key.hasPrefix("weekplan:\(d):") || $0.key == "planned_session:\(d)" || $0.key.hasPrefix("logdraft:\(d):") || $0.key == "logging:\(d)" })
            app.logOpen = false
            app.showToast("Plan saved")
            return
        }
        let here: Bool = isToday, dayWas: String = app.logDate ?? app.day.today
        app.write(writes)
        app.logOpen = false
        // A correction: back to the session's page, which reads the record again.
        if editing { app.showToast("Session updated"); return }
        if here {
            endSessionClock()
            LiveSession.end()
            app.trainAfterSave("strength")
            app.showSessionDone(writes.first { $0.key.hasPrefix("training:") }?.key)
        } else { app.showToast("Saved to " + ProgramMore.dateWords(dayWas, today: app.day.today)) }
        // CELEBRATE: the last planned session of the week, once a week.
        if let monday = TrainWeek.weekDone(day: app.day, records: app.records) {
            app.celebrateOnce(Celebration.weekKey(monday: monday), say: "Every planned session done this week")
        }
    }
}

/// A small caret pointing down.
/// The faint grey well behind a figure (rgba(127,127,127,…) on the web).
let figureWell = Color(red: 127 / 255, green: 127 / 255, blue: 127 / 255)

// MARK: one lift a card

extension LogSheetView {
    /// The strength session: a short head (back, name, clock, the stages, a line a lift), then the
    /// stage under it. Lifts are cards swiped sideways; warm-up and cooldown stay lists to tick.
    fileprivate func cardsPage(_ s: LogSheet, _ theme: Theme, top: CGFloat) -> some View {
        VStack(spacing: 0) {
            cardsHead(s, theme.on(.train))
                .bandTop(theme.band(.train), paper: theme.paper, inset: top, foot: 6, fade: 190)
            switch app.logStage {
            case .lifts: pager(s, theme).padding(.top, 16).padding(.bottom, 104)
            case .warmup:
                ScrollView { if let w = s.warmup { prep(w, theme, list: "warmup").padding(.top, 8).padding(.bottom, 60) } }.scrollIndicators(.hidden)
            case .cooldown:
                ScrollView { if let c = s.cooldown { prep(c, theme, list: "cooldown").padding(.top, 8).padding(.bottom, 60) } }.scrollIndicators(.hidden)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { if page == nil { page = firstPage(s) } }
        .onChange(of: jump?.lift) { _, li in if let li { go(li) } }
        #if DEBUG
        .task {
            // -PMScreen addlift, addliftfind: Add a lift open (and something typed).
            if (FoodStore.shot ?? "").hasPrefix("addlift") { try? await Task.sleep(for: .milliseconds(600)); pick = .add; return }
            // -PMScreen logmenu and logreps: the first lift's menu, and the reps wheel on its first set (logweight, logtype: its weight's).
            if app.logMenuDemo { app.logMenuDemo = false; page = 0; try? await Task.sleep(for: .milliseconds(700)); moreOpen = 0 }
            if let d = app.logCardDemo {
                app.logCardDemo = nil
                try? await Task.sleep(for: .milliseconds(600))
                if d == "logafter", var s = sheet, !s.lifts.isEmpty { for i in s.lifts[0].sets.indices { s.lifts[0].sets[i].done = true }; s.lifts[0].rir = nil; sheet = s; page = 0 }
                else { page = sheet?.lifts.count }
            }
            if app.logWheelDemo { app.logWheelDemo = false; try? await Task.sleep(for: .milliseconds(600)); MotionShots.screen == "logreps" ? startEdit(0, 0, "reps", 12) : startEdit(0, 0, "kg", 60) }
        }
        #endif
    }

    /// Where the cards open: the lift with the next set, or the session once all are in.
    private func firstPage(_ s: LogSheet) -> Int { barSet(s)?.lift ?? (s.lifts.isEmpty ? 0 : s.doneSets > 0 ? s.lifts.count : 0) }
    private func go(_ i: Int) {
        if reduce { page = i } else { withAnimation(.easeInOut(duration: 0.38)) { page = i } }
    }

    private func cardsHead(_ s: LogSheet, _ on: Theme) -> some View {
        var list: [(AppModel.LogStage, String)] = []
        if !isEditing {
            if s.warmup != nil { list.append((.warmup, "Warm-up" + (isPrepDone("warmup") ? " \u{2713}" : ""))) }
            list.append((.lifts, "Lifts"))
            if s.cooldown != nil { list.append((.cooldown, "Cooldown" + (isPrepDone("cooldown") ? " \u{2713}" : ""))) }
        }
        let stages = list
        let names = Today.slotNames(app.records, date: s.today.day.today)
        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Text(headTitle(s)).studio(24, 300, tracking: -0.7).foregroundStyle(on.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 74).accessibilityAddTraits(.isHeader)
                HStack {
                    RoundIconButton(kind: .back, theme: on) { app.logOpen = false }.padding(.leading, -8)
                    Spacer()
                    if isEditing { Text(ProgramMore.dateWords(app.logDate ?? app.day.today, today: app.day.today)).studio(13, 500).foregroundStyle(on.ink) } else {
                        VStack(alignment: .trailing, spacing: 1) {
                            if isToday { TimelineView(.periodic(from: .now, by: 1)) { _ in Text(elapsed()).studio(15, 500).monospacedDigit().foregroundStyle(on.ink) } }
                            if let d = app.logDate, d != app.day.today { Text(ProgramMore.dateWords(d, today: app.day.today)).studio(11, 500).foregroundStyle(on.dim) }
                        }
                    }
                }
            }
            .frame(height: 54)
            // A day with two sessions: the other one, a tap away.
            if !isEditing, names.allSatisfy({ !$0.empty }) {
                HStack(spacing: 18) {
                    ForEach(names.indices, id: \.self) { i in
                        let n = names[i], open = n.slot == s.today.slot
                        Button { if !open { switchSlot(n.slot) } } label: {
                            Text(n.label.uppercased()).kicker().foregroundStyle(on.ink).opacity(open ? 1 : 0.8).underline(open)
                                .lineLimit(1).padding(.vertical, 15).contentShape(Rectangle()).padding(.vertical, -7)
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel("\(n.label), \(n.slot == "pm" ? "afternoon" : "morning")")
                        .accessibilityAddTraits(open ? .isSelected : [])
                    }
                }
            }
            HStack(alignment: .top) {
                if !stages.isEmpty {
                    let at: Int = stages.firstIndex { $0.0 == app.logStage } ?? 0
                    UnderlineTabs(theme: on, labels: stages.map { $0.1 }, selected: at) { i in app.logStage = stages[i].0 }
                }
                Spacer(minLength: 8)
            }
            .padding(.top, 12)
            // A line a lift, filling as its sets go in.
            if app.logStage == .lifts, !s.lifts.isEmpty {
                HStack(spacing: s.lifts.count > 7 ? 4 : 6) {
                    ForEach(s.lifts.indices, id: \.self) { i in
                        let part: CGFloat = donePart(s.lifts[i])
                        Capsule().fill(on.ink.opacity(0.32)).frame(height: 3)
                            .overlay { GeometryReader { g in Capsule().fill(on.ink).frame(width: g.size.width * part) } }
                            .animation(reduce ? nil : .easeOut(duration: 0.3), value: part)
                    }
                }
                .padding(.top, 18)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(s.doneSets) of \(s.totalSets) sets done")
            }
            // The same session, a set to a page.
            if canOne {
                Button { openOne() } label: {
                    Text("One set at a time").studio(13, 500).underline().foregroundStyle(on.ink)
                        .padding(.vertical, 14).padding(.trailing, 14).contentShape(Rectangle()).padding(.vertical, -14)
                }
                .buttonStyle(.studio)
                .padding(.top, 14)
                .accessibilityHint("Shows the set to do on its own page")
            }
        }
        .padding(.horizontal, gutter).padding(.bottom, 8)
    }

    private func donePart(_ l: LogSheet.Lift) -> CGFloat {
        l.sets.isEmpty ? 0 : CGFloat(l.sets.filter { $0.done }.count) / CGFloat(l.sets.count)
    }

    /// The sheet goes down (its draft kept), then Log an injury comes up.
    private func logInjury() {
        app.logOpen = false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            app.trainSheet = .injuryLog
        }
    }

    private func pager(_ s: LogSheet, _ theme: Theme) -> some View {
        GeometryReader { geo in
            let side: CGFloat = 34, w = max(200, geo.size.width - 2 * side), h = max(200, geo.size.height)
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(0...s.lifts.count, id: \.self) { i in
                        Group {
                            if s.lifts.indices.contains(i) { card(i, s.lifts[i], s, theme, height: h) } else { sessionCard(s, theme) }
                        }
                        .frame(width: w, height: h, alignment: .top)
                        .foregroundStyle(theme.ink)
                        .background(theme.card(lead: false).ground)
                        .clipped()
                        .id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, side, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $page, anchor: .center)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        // The cards are laid out to the point: up to the large sizes, then the long page takes over.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func card(_ li: Int, _ l: LogSheet.Lift, _ s: LogSheet, _ theme: Theme, height: CGFloat) -> some View {
        let done = !l.sets.isEmpty && l.sets.allSatisfy(\.done)
        let figure = Figures.bundled.flatMap { LogSheet.liftFigure(l.name, $0) }
        // What the figure may take: the card less its words, its sets and its foot.
        let why: String? = done ? nil : l.whyNow
        let words: CGFloat = (l.name.count > 17 ? 256 : 218) + (why == nil ? 0 : 19)
        let spare: CGFloat = height - words - CGFloat(l.sets.count) * 51
        return VStack(alignment: .leading, spacing: 0) {
            cardTop(li, s, done)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Words.sentence(l.name)).studio(38, 300, tracking: -1.8).lineSpacing(-5).lineLimit(2).minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 6).accessibilityAddTraits(.isHeader)
                    if !done, let figure, spare >= 72 {
                        // Only the card in front and its neighbours move.
                        Group { if abs(li - (page ?? 0)) <= 1 { FigureView(id: figure, animate: li == (page ?? 0), theme: theme) } else { Color.clear } }
                            .frame(maxWidth: .infinity).frame(height: min(150, spare))
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation { howTo = l.name } }
                            .accessibilityHidden(true)
                            .padding(.top, 6)
                    }
                    if done, let res = LiftSummary(s, lift: li) {
                        Text("\u{2713} " + app.units.dose(res.line)).studio(14, 500).padding(.top, 12).accessibilityLabel("Done, " + res.line)
                    }
                    // Every set in, the aim has done its work and makes room for the questions.
                    // The aim, and where today's weight came from (AppCore WhyLine), as one line.
                    if !done { Text(app.units.dose(l.aim) + (why.map { ". " + $0 } ?? "")).studio(12, 500, tracking: 0.2).opacity(0.66).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
                    if let lt = l.lastTimeLine { Text(lt).studio(12, 500).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
                    VStack(spacing: 0) {
                        ForEach(l.sets.indices, id: \.self) { si in
                            if si > 0 { Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1) }
                            cardSet(li, si, l, l.sets[si], theme)
                        }
                    }
                    .padding(.top, 8)
                    if let p = l.plates(min: s.plateJump / 2) { Text(p).studio(12, 500).padding(.top, 6) }
                    if done { after(li, l, s, theme) }
                }
                .padding(.bottom, 14)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            cardFoot(li, l, theme)
        }
        .padding(.horizontal, 16)
    }

    private func cardTop(_ li: Int, _ s: LogSheet, _ done: Bool) -> some View {
        HStack(alignment: .top) {
            Text(String(format: "%02d", li + 1)).studio(17, 500).padding(.top, 11)
            Spacer()
            Text((done ? "Done" : "Of \(s.lifts.count)").uppercased()).studio(12, 500, tracking: 1.44).padding(.top, 14)
        }
    }

    @ViewBuilder private func cardFoot(_ li: Int, _ l: LogSheet.Lift, _ theme: Theme) -> some View {
        Dashes().stroke(theme.ink.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1).padding(.horizontal, -16)
        HStack(spacing: 0) {
            foot("Swap", "Swap \(l.name)") { withAnimation { pick = .swap(li) } }
            Spacer().frame(width: 24)
            foot("How to", "How-to for \(l.name)") { withAnimation { howTo = l.name } }
            Spacer()
            foot("More", "More for \(l.name)") { moreOpen = li }
        }
        .frame(height: 48)
    }

    private func foot(_ t: String, _ spoken: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { Text(t.uppercased()).studio(11, 500, tracking: 1.2).frame(minHeight: 48).contentShape(Rectangle()) }
            .buttonStyle(.studio).accessibilityLabel(spoken)
    }

    /// A set on its card: its number (log it, take it back, its type, Delete), the weight, the reps.
    /// A set that is in has dark boxes; the bar below logs the next one.
    private func cardSet(_ li: Int, _ si: Int, _ l: LogSheet.Lift, _ x: LogSheet.SetRow, _ theme: Theme) -> some View {
        let wi = sheet?.workIndex(lift: li)[safe: si] ?? si
        return HStack(spacing: 10) {
            Button { free { typeMenu = (li, si) } } label: {
                Text(x.badge(wi)).studio(14, 500).opacity(0.66).frame(width: 26, height: 50, alignment: .leading)
                    .padding(.leading, 12).padding(.trailing, 8).contentShape(Rectangle()).padding(.leading, -12).padding(.trailing, -8)
            }
            .buttonStyle(.studio)
            .accessibilityLabel(typeSpoken(l, si))
            .accessibilityValue(x.done ? "done" : "not done")
            .accessibilityHint("Log it, take it back, its type, or delete it")
            .accessibilityAction(named: x.done ? "Not done yet" : "Log this set") { toggleSet(li, si) }
            .accessibilityAction(named: "Delete set") { deleteSet(li, si) }
            cardBox(loadNumber(l, x), l.resultUnit ?? app.units.w, theme, done: x.done, spoken: "Set \(si + 1) " + (l.resultUnit == nil ? "weight" : "result"), unit: loadSpoken(l)) { free { startEdit(li, si, "kg", x.weight) } }
                .accessibilityIdentifier("set-load-\(li)-\(si)")
            cardBox(fmt(x.reps), l.isHold ? "s" : x.reps == 1 ? "rep" : "reps", theme, done: x.done, spoken: "Set \(si + 1) " + (l.isHold ? "seconds" : "reps"), unit: l.isHold ? "seconds" : "reps") { free { startEdit(li, si, "reps", x.reps) } }
                .accessibilityIdentifier("set-reps-\(li)-\(si)")
        }
        .frame(height: 50)
        .holdToDelete(theme) { holdDelete(li, si) } released: { releaseHold() }
    }

    private func cardBox(_ v: String, _ unit: String, _ theme: Theme, done: Bool, spoken: String, unit say: String, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(v).studio(19, done ? 500 : 400, tracking: -0.2)
                Text(unit).studio(11, 500).opacity(0.7)
            }
            .foregroundStyle(done ? theme.card(lead: false).ground : theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 9).fill(done ? theme.ink : theme.field))
            .animation(reduce ? nil : Motion.rowTick.animation, value: done)
            .frame(height: 50).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(spoken)
        .accessibilityValue(v == "\u{2013}" ? "empty" : "\(v) \(say)")
        .accessibilityHint("Double tap to pick. Later sets not yet done follow it.")
    }

    /// Every set in: how much was left, and more weight next time if it was easy.
    @ViewBuilder private func after(_ li: Int, _ l: LogSheet.Lift, _ s: LogSheet, _ theme: Theme) -> some View {
        Text("How many more reps could you do?").studio(14, 500).padding(.top, 14)
        HStack(spacing: 8) {
            ForEach(0..<4) { r in
                let on = l.rir == r
                Button {
                    setRir(li, r)
                    // Answered, with nothing more to ask: on to the next lift.
                    if let n = sheet, n.lifts[li].rir != nil, n.lifts[li].feltEasy(jump: n.plateJump) == nil { onward(from: li) }
                } label: {
                    Text(r == 3 ? "3+" : "\(r)").studio(16, 500).foregroundStyle(on ? theme.paper : theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Capsule().fill(on ? theme.ink : .clear))
                        .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1)).contentShape(Capsule())
                }
                .buttonStyle(.studio)
                .accessibilityLabel(r == 3 ? "3 or more reps" : r == 1 ? "1 more rep" : "\(r) more reps")
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(.top, 10)
        if let fe = l.feltEasy(jump: s.plateJump) {
            let nk = s.nextKg(lift: li, today: s.today.day.today)
            let set = easyTaken(nk)
            HStack {
                Text(set ? "Next time: " + (nk.map { app.units.weight($0.kg) } ?? "\u{2013}") + " \u{2713}" : fe).studio(13, 500)
                Spacer()
                if !set {
                    Button {
                        takeEasy(li); onward(from: li)
                    } label: { Text("Yes").studio(13, 500).underline().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.studio)
                }
            }
            .padding(.top, 8)
        }
    }

    /// The next card with a set to do, a moment after an answer (never away from a card just swiped to).
    private func onward(from li: Int) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            if page == li, let s = sheet { go(s.liftAfter(li)) }
        }
    }

    /// The last card: every lift and how it stands, Add a lift, and the rest timer's lengths.
    private func sessionCard(_ s: LogSheet, _ theme: Theme) -> some View {
        let left = s.totalSets - s.doneSets
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("THE SESSION").studio(12, 500, tracking: 1.44)
                Spacer()
                Text("\(s.doneSets) OF \(s.totalSets) SETS").studio(12, 500, tracking: 1.44)
            }
            .padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.lifts.isEmpty ? "No lifts yet" : left <= 0 ? "All done" : left == 1 ? "1 set to go" : "\(left) sets to go")
                        .studio(38, 300, tracking: -1.8).padding(.top, 8).padding(.bottom, 14).accessibilityAddTraits(.isHeader)
                    ForEach(s.lifts.indices, id: \.self) { i in
                        sessionRow(i, s.lifts[i], theme)
                    }
                    Button { withAnimation { pick = .add } } label: {
                        HStack {
                            Text("Add a lift").studio(16, 500)
                            Spacer()
                            Text("+").studio(24, 300).accessibilityHidden(true)
                        }
                        .frame(minHeight: 50).overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    restRow(theme).padding(.top, 14)
                }
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 16)
    }

    private func sessionRow(_ i: Int, _ l: LogSheet.Lift, _ theme: Theme) -> some View {
        let sets: [LogSheet.SetRow] = l.work, done: Int = sets.filter { $0.done }.count
        return Button { go(i) } label: {
            HStack(spacing: 12) {
                Text(Words.sentence(l.name)).studio(16, 500).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Text("\(done) of \(sets.count)").studio(14, 500).opacity(0.7).fixedSize()
                if done == sets.count, done > 0 { TickMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14) }
            }
            .frame(minHeight: 50).overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityHint("Goes to its card")
    }

    /// The bar under the cards: Log set for the card in front (its rest beside it), Next once that
    /// lift is in, Finish on the last card or when every set is done.
    @ViewBuilder fileprivate func cardBar(_ s: LogSheet, _ theme: Theme) -> some View {
        let at = min(page ?? firstPage(s), s.lifts.count)
        if s.totalSets > 0, at == s.lifts.count || s.next == nil {
            finishBar(s, theme)
        } else if at < s.lifts.count {
            let si: Int? = s.nextSet(lift: at)
            let to: Int = s.liftAfter(at), other: Int = min(to, s.lifts.count - 1)
            let n: (lift: Int, set: Int) = (at, si ?? 0)
            let after: (lift: Int, set: Int) = (other, s.nextSet(lift: other) ?? 0)
            HStack(spacing: 10) {
                if let r = rest {
                    restInBar(r, s, si != nil ? n : after, theme)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        if let si {
                            let x = s.lifts[at].sets[si]
                            Text(s.lifts[at].setWords(si)).studio(17, 500)
                            Text(barWords(s.lifts[at], x)).studio(12, 500).opacity(0.7)
                        } else {
                            Text("Next up").studio(12, 500).opacity(0.7)
                            Text(s.lifts[safe: to]?.name ?? "The session").studio(17, 500).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .foregroundStyle(theme.paper)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let si {
                    Button {
                        logNext(at, si)
                    } label: { LogSetPill(theme: theme, morphAt: morphAt) }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Log set \(si + 1) of \(s.lifts[at].name)")
                } else {
                    Button { go(to) } label: {
                        Text("NEXT").kicker().foregroundStyle(theme.ink).frame(minWidth: 100, minHeight: 44).background(Capsule().fill(theme.paper)).contentShape(Capsule())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Next, " + (s.lifts[safe: to]?.name ?? "the session"))
                }
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 8)
            .frame(minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(theme.ink))
        }
    }

    /// "85 kg × 4 reps"
    private func barWords(_ l: LogSheet.Lift, _ x: LogSheet.SetRow) -> String {
        var parts: [String] = []
        if let w = x.weight { parts.append(l.weightWords(w)) }
        if let r = x.reps { parts.append(l.repWords(r)) }
        return parts.joined(separator: " \u{00D7} ")
    }

    /// The rarer things, from a card's ⋯.
    @ViewBuilder fileprivate func moreButtons(_ li: Int) -> some View {
        Button("Add a set") { change { $0.addSet(lift: li) } }
        if sheet?.canWarm(lift: li) == true { Button("Add warm-up sets") { change { $0.addWarmupSets(lift: li) } } }
        if sheet?.pairOf(lift: li) != nil {
            Button("Unpair superset") { change { _ = $0.toggleSuperset(lift: li) } }
        } else if sheet?.canPair(lift: li) == true {
            Button("Superset with next") { var t: String? = nil; change { t = $0.toggleSuperset(lift: li) }; if let t { note = t } }
        }
        Button("Edit tags") { withAnimation { pick = .tags(li) } }
        if !isEditing { Button("Log an injury") { logInjury() } }
        Button("Remove lift", role: .destructive) {
            guard var s = sheet, let gone = s.removeLift(li) else { return }
            sheet = s; writeDraft(s); removed = (gone, li)
        }
    }

    // MARK: one set at a time (LogOneView.swift): the same sheet, logged by the same functions

    /// More weight next time, as "Felt easy" offered: kept for the lift's next session.
    private func takeEasy(_ li: Int) {
        guard let s = sheet, let nk = s.nextKg(lift: li, today: s.today.day.today) else { return }
        app.write([(nk.key, nk.value)])
    }
    private func easyTaken(_ nk: (key: String, value: JSONValue?, kg: Double)?) -> Bool {
        guard let nk, let kept = app.records.object(nk.key) else { return false }
        return kept.number("kg") == nk.kg && kept.string("date") == sheet?.today.day.today
    }

    /// Today's lifts, with a set to log: not a saved session being corrected, or a day still ahead.
    fileprivate var canOne: Bool {
        guard cards, app.logStage == .lifts, !isEditing, !isAhead else { return false }
        return (sheet?.totalSets ?? 0) > 0
    }
    /// Nothing lifted before today.
    private var firstLifts: Bool {
        sheet != nil && runLog == nil && stretchLog == nil && cardioLog == nil
            && !app.records.keys(prefix: "training:").contains { app.records.object($0)?.string("type") == "strength" }
    }
    fileprivate var oneOn: Bool { app.logOne && canOne }

    private func oneClear() { onePick = nil; oneLast = nil; oneAsked = nil }
    fileprivate func openOne() {
        guard let s = sheet else { return }
        oneClear(); typedSet = nil
        // From a lift already in, or the session's card: to the set to do.
        if let p = page, s.nextSet(lift: p) == nil { page = firstPage(s) }
        withAnimation(reduce ? nil : .easeOut(duration: 0.2)) { app.logOne = true }
    }
    private func closeOne() {
        oneClear()
        withAnimation(reduce ? nil : .easeOut(duration: 0.2)) { app.logOne = false }
    }
    /// Another lift in front (one past the last: the last page).
    private func oneGo(_ i: Int) { onePick = nil; if page != i { go(i) } }

    fileprivate func onePage(_ s: LogSheet, foot: CGFloat) -> some View {
        let li: Int? = s.oneLift(page)
        let front: LogOne? = li.flatMap { s.one(lift: $0, picked: onePick) }
        return LogOneView(
            mode: app.theme.mode, sheet: s, front: front, title: headTitle(s), day: isToday ? nil : ProgramMore.dateWords(app.logDate ?? app.day.today, today: app.day.today),
            clock: { elapsed() }, said: oneSaidNow(s, li), note: li.flatMap { s.oneNote(lift: $0) }, tip: firstLifts && s.doneSets == 0, ask: oneAskNow(s),
            rest: rest, nowMs: { nowMs }, prepared: isPrepDone("cooldown"), foot: max(foot, 14),
            actions: LogOneActions(
                back: { app.logOpen = false },
                main: { oneAct() },
                step: { field, up in oneStep(field, up) },
                edit: { field in oneEdit(field) },
                pick: { si in onePick = si },
                undo: { oneUndo() },
                tick: { si in oneTick(si) },
                answer: { r in oneAnswer(r) },
                easy: { if let i = oneAskedAt(s) { takeEasy(i) } },
                openRest: { restClosed = false },
                howTo: { if let li { withAnimation { howTo = s.lifts[li].name } } },
                swap: { if let li { withAnimation { pick = .swap(li) } } },
                add: { withAnimation { pick = .add } },
                all: { closeOne() },
                turn: { d in if let to = s.oneTurn(from: page, by: d) { oneGo(to) } },
                open: { i in oneGo(i) },
                cooldown: { app.logStage = .cooldown },
                finish: { save() }))
            .onAppear { if page == nil { page = firstPage(s) } }
            .onChange(of: jump?.lift) { _, to in if let to { oneGo(to) } }
    }

    private func oneSaidNow(_ s: LogSheet, _ li: Int?) -> String? {
        // On the same lift the wheel shows it; a tap on its tick takes it back.
        guard let last = oneLast, let i = s.lifts.firstIndex(where: { $0.name == last.name }), i != li else { return nil }
        return s.oneSaid(lift: i, set: last.set, front: li)
    }
    private func oneAskedAt(_ s: LogSheet) -> Int? { oneAsked.flatMap { n in s.lifts.firstIndex { $0.name == n } } }
    /// What is asked of the lift just finished: reps left, then more weight next time if it was easy.
    private func oneAskNow(_ s: LogSheet) -> LogOneAsk? {
        guard let i = oneAskedAt(s) else { return nil }
        if let q = s.oneAsks(lift: i) { return .reps(q) }
        guard let easy = s.lifts[i].feltEasy(jump: s.plateJump), let nk = s.nextKg(lift: i, today: s.today.day.today) else { return nil }
        return easyTaken(nk) ? .told("Next time: " + app.units.weight(nk.kg)) : .easy(easy)
    }
    private func oneAnswer(_ r: Int) {
        guard let s = sheet, let i = oneAskedAt(s) else { return }
        setRir(i, r)
    }

    /// The big button: logs the set through the log bar's own function, then shows the set that comes
    /// next as the Lock Screen names it (a superset's other half, this lift's next, the next lift).
    private func oneAct() {
        guard let s = sheet, let li = s.oneLift(page), let f = s.one(lift: li, picked: onePick) else { return }
        switch f.act {
        case .log: oneLog(li, f.set)
        case .back: onePick = nil
        case .next: oneGo(s.liftAfter(li))
        case .end: oneGo(s.lifts.count)
        }
    }
    private func oneLog(_ li: Int, _ si: Int) {
        logNext(li, si)
        // A second tap within half a second logs nothing.
        guard let now = sheet, now.lifts[li].sets[si].done else { return }
        let to: Int = now.upNext(after: li)?.lift ?? now.lifts.count
        oneLast = (now.lifts[li].name, si)
        oneAsked = now.oneAsks(lift: li) == nil ? nil : now.lifts[li].name
        if let said = now.oneSaid(lift: li, set: si, front: now.oneLift(to)) { AccessibilityNotification.Announcement(said).post() }
        page = li
        oneGo(to)
    }
    /// A set's circle on the wheel: logs that set, or takes it back (the last one's rest goes with it).
    private func oneTick(_ si: Int) {
        guard let s = sheet, let li = s.oneLift(page), s.lifts[li].sets.indices.contains(si) else { return }
        guard s.lifts[li].sets[si].done else { oneLog(li, si); return }
        if let last = oneLast, last.name == s.lifts[li].name, last.set == si { oneUndo(); return }
        page = li
        toggleSet(li, si)
        oneClear()
    }
    private func oneStep(_ field: String, _ up: Bool) {
        guard let s = sheet, let li = s.oneLift(page), let f = s.one(lift: li, picked: onePick) else { return }
        guard let v = s.stepped(lift: li, set: f.set, field: field, up: up) else { return }
        change { $0.setValue(lift: li, set: f.set, field: field, v) }
    }
    private func oneEdit(_ field: String) {
        guard let s = sheet, let li = s.oneLift(page), let f = s.one(lift: li, picked: onePick) else { return }
        let x = s.lifts[li].sets[f.set]
        startEdit(li, f.set, field, field == "kg" ? x.weight : x.reps)
    }
    /// The set just logged, taken back: the rest it started goes too.
    private func oneUndo() {
        guard let s = sheet, let last = oneLast, let i = s.lifts.firstIndex(where: { $0.name == last.name }),
              s.lifts[i].sets.indices.contains(last.set), s.lifts[i].sets[last.set].done else { return }
        rest = nil; restClosed = false
        toggleSet(i, last.set)
        jump = nil; summary = nil
        oneClear(); oneGo(i)
    }
    // MARK: hold a set to delete it

    /// A row's button, unless the finger on it has just held the set until it was deleted.
    fileprivate func free(_ act: () -> Void) { if !holdFired { act() } }
    fileprivate func holdDelete(_ li: Int, _ si: Int) {
        holdFired = true
        withAnimation(Motion.collapse.calm) { deleteSet(li, si) }
        // Should the lift of the finger never be heard (its row is gone), the buttons come back by themselves.
        Task { @MainActor in try? await Task.sleep(for: .seconds(2)); holdFired = false }
    }
    fileprivate func releaseHold() {
        guard holdFired else { return }
        Task { @MainActor in try? await Task.sleep(for: .milliseconds(120)); holdFired = false }
    }
}

/// Held, the row fills red from the left; full, it is deleted (with Undo). Let go early, or a
/// swipe, and nothing happens.
private struct HoldToDelete: ViewModifier {
    let color: Color
    let act: () -> Void
    let released: () -> Void
    @State private var down = false
    @State private var fired = false
    @State private var filling: Task<Void, Never>?

    @ViewBuilder func body(content: Content) -> some View {
        let row = content
            .background(alignment: .leading) {
                RoundedRectangle(cornerRadius: 9).fill(color.opacity(0.45))
                    .scaleEffect(x: down ? 1 : 0, anchor: .leading)
                    .animation(down ? .linear(duration: 0.5) : .easeOut(duration: 0.12), value: down)
                    .padding(.horizontal, -8)
            }
        // SwiftUI's own hold keeps the cards from swiping when the finger starts on a row, from iOS 18 on.
        if UserDefaults.standard.bool(forKey: "PMNoHold") { row }
        else if #available(iOS 18.0, *) { row.gesture(HoldPress(began: began, ended: ended)) }
        else {
            row.simultaneousGesture(
                LongPressGesture(minimumDuration: 0.2, maximumDistance: 10)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { v in
                        guard case .second(true, let d) = v else { return }
                        if let d, hypot(d.translation.width, d.translation.height) > 10 { ended() } else if !down, !fired { began() }
                    }
                    .onEnded { _ in ended() })
        }
    }

    private func began() {
        down = true; fired = false
        filling?.cancel()
        filling = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            fired = true; down = false; act()
        }
    }

    /// The finger is up, or has moved off.
    private func ended() {
        filling?.cancel(); filling = nil
        down = false
        if fired { fired = false; released() }
    }
}

/// The phone's own hold (0.2 s, then held still), which lets the cards scroll and the row's buttons work.
@available(iOS 18.0, *)
private struct HoldPress: UIGestureRecognizerRepresentable {
    let began: () -> Void
    let ended: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var from: CGPoint?
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = 0.2; g.allowableMovement = 10
        g.cancelsTouchesInView = false; g.delegate = context.coordinator
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
        let c = context.coordinator, p = g.location(in: nil)
        switch g.state {
        case .began: c.from = p; began()
        case .changed:
            // Moved: a swipe after all.
            if let f = c.from, hypot(p.x - f.x, p.y - f.y) > 10 { c.from = nil; ended() }
        case .ended, .cancelled, .failed: if c.from != nil { c.from = nil; ended() }
        default: break
        }
    }
}

private extension View {
    func holdToDelete(_ theme: Theme, _ act: @escaping () -> Void, released: @escaping () -> Void) -> some View {
        modifier(HoldToDelete(color: theme.bad, act: act, released: released))
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// lfLiftSummary: the card after a lift's last set, over everything, in paper.
struct LiftSummaryView: View {
    let theme: Theme
    let s: LiftSummary
    let done: () -> Void
    @State private var shrink = false
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.kicker.uppercased()).studio(11, 500, tracking: 1.0).foregroundStyle(theme.dim)
            Text(s.name).studio(38, 200, tracking: -1.52).lineLimit(2).padding(.top, 8).padding(.bottom, 22)
            HStack(spacing: 8) {
                let figs = [(s.sets, "Sets"), (s.moved, s.movedLabel), (s.vsLast, "Vs last")]
                ForEach(0..<3, id: \.self) { i in
                    let (v, k) = figs[i]
                    VStack(alignment: .leading, spacing: 4) {
                        Text(v).studio(30, 200, tracking: -1.2)
                        Text(k.uppercased()).micro().foregroundStyle(theme.dim)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 16)
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            HStack(alignment: .bottom, spacing: 14) {
                ForEach(Array(s.bars.enumerated()), id: \.offset) { _, b in
                    VStack(spacing: 4) {
                        GeometryReader { g in
                            let top: Double = s.top > 0 ? s.top : 1
                            ZStack(alignment: .bottom) {
                                Rectangle().fill(theme.ink).frame(width: 34, height: max(g.size.height * 0.03, g.size.height * b.value / top))
                                    .scaleEffect(x: 1, y: grown ? 1 : 0, anchor: .bottom)
                                if let l = b.last {
                                    DashLine().stroke(theme.dim, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: 50, height: 1)
                                        .offset(y: -g.size.height * l / top)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }
                        Text(b.label).studio(10, 300).foregroundStyle(theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 130).padding(.top, 24).padding(.bottom, 6)
            if let c = s.caption { Text(c).studio(11, 300).foregroundStyle(theme.dim) }
            Spacer()
            PillButton(title: s.button, theme: theme, size: .wide) { done() }
            Text("Tap anywhere to skip").studio(11, 300).foregroundStyle(theme.dim).frame(maxWidth: .infinity).padding(.top, 10)
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 24).padding(.top, 90).padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.paper)
        .overlay(alignment: .top) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(theme.line)
                    Rectangle().fill(theme.ink).frame(width: shrink ? 0 : g.size.width)
                }
            }
            .frame(height: 3)
        }
        .contentShape(Rectangle())
        .onTapGesture { done() }
        .accessibilityAction(named: "Close") { done() }
        .onAppear {
            withAnimation(.linear(duration: Motion.liftSummaryAutoMs / 1000)) { shrink = true }
            // lfgrow: the bars grow from the baseline (600 ms).
            if reduce { grown = true } else { withAnimation(Motion.liftSummaryBars.animation) { grown = true } }
        }
    }
}

/// A horizontal line across its frame.
struct DashLine: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

// MARK: motion pieces (MOTION 13)

/// Log set: the pill closes up into a tick at its right end and opens back out (480 ms); the tick
/// draws in 90 ms after the tap.
struct LogSetPill: View {
    let theme: Theme
    let morphAt: Date?
    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !running)) { ctx in
            let ms = morphAt.map { ctx.date.timeIntervalSince($0) * 1000 } ?? 1e9
            let f = ms < Motion.logMorph.ms ? Motion.logMorphFrame(ms / Motion.logMorph.ms) : (closed: 0, tickOpacity: 0, pillOpacity: 1)
            let W: CGFloat = 100, H: CGFloat = 44
            ZStack(alignment: .trailing) {
                Text("Log set".uppercased()).kicker().foregroundStyle(theme.ink)
                    .lineLimit(1).padding(.horizontal, 12)
                    .frame(minWidth: W, minHeight: H)
                    .background(Capsule().fill(theme.paper))
                    .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
                    .opacity(f.pillOpacity)
                // The paper dot the pill closes into, with its tick.
                Capsule().fill(theme.paper)
                    .frame(width: W - (W - H) * f.closed, height: H)
                    .overlay(alignment: .trailing) {
                        TickMark().trim(from: 0, to: Motion.logTickDraw.progress(atMs: ms))
                            .stroke(theme.ink, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                            .frame(width: H - 20, height: H - 20).padding(.trailing, 10)
                    }
                    .opacity(f.tickOpacity)
            }
            .frame(minWidth: W, minHeight: H)
        }
    }
    private var running: Bool { morphAt.map { Date().timeIntervalSince($0) * 1000 < Motion.logMorph.ms + 50 } ?? false }
}

/// A set's mark in the ticks row: grows to full height and fills left to right when done.
struct StickMark: View {
    let done: Bool
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(color).opacity(0.22)
            Rectangle().fill(color).scaleEffect(x: done ? 1 : 0, y: 1, anchor: .leading)
                .animation(reduce ? nil : Motion.stickFill.animation, value: done)
        }
        .frame(maxWidth: 22).frame(height: done ? 16 : 6)
        .animation(reduce ? nil : .timingCurve(0.2, 0.7, 0.2, 1, duration: 0.28), value: done)
    }
}

/// The log sheet's clock dot breathes: scale .5 and 40 % at the middle of 2.4 s.
struct BreathingDot: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        if reduce || MotionShots.still {
            Circle().fill(color).frame(width: 6, height: 6)
        } else {
            TimelineView(.animation) { ctx in
                let k = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Motion.timerBreathMs / 1000) / (Motion.timerBreathMs / 1000)
                let e = CubicBezier.easeInOut(k < 0.5 ? k / 0.5 : (1 - k) / 0.5)
                Circle().fill(color).frame(width: 6, height: 6).scaleEffect(1 - 0.5 * e).opacity(1 - 0.6 * e)
            }
        }
    }
}

/// A tick or a ticked row pops as it is ticked: .82, then 1.06 at 55 %, then rest (380 ms).
private struct PopWhen: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var trigger = 0
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 1.0, trigger: trigger) { c, k in c.scaleEffect(Motion.drillPopScale(k)) } keyframes: { _ in
                KeyframeTrack { MoveKeyframe(0.0); LinearKeyframe(1.0, duration: Motion.drillPop.seconds) }
            }
            .onChange(of: on) { was, now in if now && !was && !reduce { trigger += 1 } }
    }
}

extension View {
    func popWhen(_ on: Bool) -> some View { modifier(PopWhen(on: on)) }
}

enum LogPick: Equatable { case swap(Int), add, tags(Int) }

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
