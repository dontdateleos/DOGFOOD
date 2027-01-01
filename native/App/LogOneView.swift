import SwiftUI
import AppCore

/* ONE SET AT A TIME: the other way to log the lifts, beside the cards (LogSheetView.swift), which holds the
   sheet and does everything here. The lift, its move acted out, its sets on a wheel (the one you are on in the
   middle, done ones rolled up, the next below) and one button that logs it. A tap on a number changes it,
   a tap on a circle logs that set or takes it back. The same sheet underneath, so All sets
   and back loses nothing. Words and numbers are AppCore's (LogOne.swift). White words on Train's ground:
   dark violet in White, the black one in Studio Black. Laid out to the point, as the cards are: at the
   largest text sizes the log is the one long page instead. */

/// What the page can do; each is the log sheet's own.
struct LogOneActions {
    let back: () -> Void
    let main: () -> Void
    /// "kg" or "reps", up or down.
    let step: (String, Bool) -> Void
    let edit: (String) -> Void
    let pick: (Int) -> Void
    let undo: () -> Void
    /// A set's circle: logs it, or takes it back.
    let tick: (Int) -> Void
    let answer: (Int) -> Void
    let easy: () -> Void
    let openRest: () -> Void
    let howTo: () -> Void
    let swap: () -> Void
    let add: () -> Void
    let all: () -> Void
    let turn: (Int) -> Void
    let open: (Int) -> Void
    let cooldown: () -> Void
    let finish: () -> Void
}

/// Asked of the lift just finished, or told after it.
enum LogOneAsk: Equatable { case reps(String), easy(String), told(String) }

struct LogOneView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let mode: StudioMode
    let sheet: LogSheet
    /// Nil: every set is in, the last page.
    let front: LogOne?
    let title: String
    /// Another day's session says which day in the clock's place.
    let day: String?
    let clock: () -> String
    let said: String?
    let note: String?
    /// Nothing ever logged yet: say how a number is changed.
    let tip: Bool
    let ask: LogOneAsk?
    let rest: RestTimer?
    let nowMs: () -> Double
    /// The cooldown is marked done.
    let prepared: Bool
    let foot: CGFloat
    let actions: LogOneActions
    /// When a finger last swiped: letting go on a button then is not a tap.
    @State private var swiped = Date.distantPast

    private let theme = Theme(mode: .black)

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                head
                pieces.padding(.top, 8)
                ZStack(alignment: .top) {
                    Group {
                        if let f = front { setPage(f, tight: geo.size.height < 720) } else { endPage }
                    }
                    .id(front?.lift ?? -1)
                    .transition(reduce ? AnyTransition.identity : AnyTransition.opacity)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, gutter).padding(.bottom, foot)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .contentShape(Rectangle())
            .simultaneousGesture(swipe)
        }
        .foregroundStyle(Color.white)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .background { ground.ignoresSafeArea() }
    }

    @ViewBuilder private var ground: some View {
        if mode == .white { FirstRunGround() } else {
            let lines = ContourRules.mode(app.records.string("studio:contours"))
            TrainGround()
                .overlay { if lines != "off" { ContourLayer(theme: theme, seed: ContourRules.seed("train"), amp: app.contourAmp, mode: lines, ink: .white, opacity: 0.09) } }
                .clipped().allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    // MARK: the swipe between lifts

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { v in
                if abs(v.translation.width) > 24, Date().timeIntervalSince(swiped) > 0.1 { swiped = Date() }
            }
            .onEnded { v in
                let x = v.translation.width, y = v.translation.height
                guard abs(x) > 60, abs(x) > abs(y) * 1.6 else { return }
                swiped = Date()
                actions.turn(x < 0 ? 1 : -1)
            }
    }
    private func tap(_ act: () -> Void) { if Date().timeIntervalSince(swiped) > 0.25 { act() } }

    // MARK: the top

    private var head: some View {
        ZStack {
            Text([title, day].compactMap { $0 }.joined(separator: " \u{00B7} ")).studio(15, 500).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 56)
            HStack {
                RoundIconButton(kind: .back, theme: theme) { tap(actions.back) }.padding(.leading, -8)
                Spacer()
                if let f = front { more(f) }
            }
        }
        .frame(height: 54)
    }

    /// What is wanted now and then: how long it has been, another lift, the words, and the full list.
    private func more(_ f: LogOne) -> some View {
        // By the minute, so an open menu is left alone.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            Menu {
                Section(day == nil ? soFar : "") {
                    Button("Swap this lift") { actions.swap() }
                    Button("How to") { actions.howTo() }
                    if f.load == nil && !f.asksLoad { Button("Add weight") { actions.edit("kg") } }
                    Button("All sets") { actions.all() }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 20, weight: .regular)).frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .tint(.white)
            .accessibilityLabel("More")
            .accessibilityIdentifier("one-more")
        }
        .padding(.trailing, -12)
    }
    private var soFar: String {
        let m = Int(clock().split(separator: ":").first ?? "") ?? 0
        return m < 1 ? "Just started" : "\(m) min so far"
    }

    /// A piece a lift, filling as its sets go in; the one in front a little brighter.
    private var pieces: some View {
        HStack(spacing: sheet.lifts.count > 7 ? 4 : 6) {
            ForEach(sheet.lifts.indices, id: \.self) { i in piece(i) }
        }
        .frame(height: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sheet.doneSets) of \(sheet.totalSets) sets done")
        .accessibilityValue(front.map { "Lift \($0.lift + 1) of \(sheet.lifts.count)" } ?? "")
        .accessibilityHint("Swipe up or down for another lift")
        .accessibilityAdjustableAction { d in actions.turn(d == .increment ? 1 : -1) }
    }
    private func piece(_ i: Int) -> some View {
        let sets = sheet.lifts[i].sets, done = sets.filter(\.done).count
        let part: CGFloat = sets.isEmpty ? 0 : CGFloat(done) / CGFloat(sets.count)
        return Capsule().fill(Color.white.opacity(front?.lift == i ? 0.5 : 0.26))
            .overlay { GeometryReader { g in Capsule().fill(Color.white).frame(width: g.size.width * part) } }
            .animation(reduce ? nil : .easeOut(duration: 0.3), value: part)
    }

    // MARK: a set

    private func setPage(_ f: LogOne, tight: Bool) -> some View {
        VStack(spacing: 0) {
            heading(f.name, center: true)
            Text(f.line).studio(14, 500).opacity(0.8).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            saying(f)
            Group { if let id = Figures.bundled.flatMap({ LogSheet.liftFigure(sheet.lifts[f.lift].name, $0) }) { move(id, f) } else { Color.clear } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            SetWheel(f: f, tip: tip && f.set == 0, swiped: $swiped, pick: actions.pick, tick: actions.tick, edit: actions.edit, step: actions.step)
                .padding(.top, tight ? 0 : 8)
            if let ask { asking(ask).padding(.top, 8) }
            bigButton(f.button, spoken: f.act == .log ? "\(f.button) of \(sheet.lifts[f.lift].name)" : f.button) { actions.main() }
                .padding(.top, tight ? 4 : 12)
            restLine.frame(height: 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The lift acted out, as large as its place allows; a tap opens How to.
    private func move(_ id: String, _ f: LogOne) -> some View {
        GeometryReader { g in
            if g.size.height > 70, let r = Figures.bundled?.bodyFill(id) {
                let side: CGFloat = min(g.size.height / r.height, g.size.width / r.width)
                FigureView(id: id, theme: theme).id(id).frame(width: side, height: side)
                    .position(x: g.size.width / 2 - (r.midX - 0.5) * side, y: g.size.height - (r.maxY - 0.5) * side)
                    .allowsHitTesting(false)
                    .mask { Rectangle().padding(.horizontal, -gutter) }
                    .accessibilityHidden(true)
                Button { tap(actions.howTo) } label: { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("How to do \(f.name)")
                    .accessibilityIdentifier("one-how")
            }
        }
    }

    private func heading(_ t: String, center: Bool = false) -> some View {
        Text(t).studio(38, 400, tracking: -1.2).lineSpacing(-4).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(center ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true).padding(.top, 20).accessibilityAddTraits(.isHeader)
    }

    /// One line: the lift just left, which can be undone; else the coach's words or the pair; else, before
    /// the first set, what was done last time.
    private func saying(_ f: LogOne) -> some View {
        HStack(spacing: 14) {
            if let said {
                undoLine(said)
            } else if let note {
                Text(app.units.dose(note)).studio(14, 500).opacity(0.8).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
            } else if let last = f.last, !f.rows.contains(where: \.done) {
                Text("Last time " + last).studio(14, 500).opacity(0.8)
            }
        }
        .frame(height: 34)
    }
    @ViewBuilder private func undoLine(_ said: String) -> some View {
        Text(said).studio(14, 500).lineLimit(2).minimumScaleFactor(0.8)
        textLink("Undo") { actions.undo() }
    }
    private func textLink(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button { tap(act) } label: {
            Text(t).studio(14, 500).underline().fixedSize().frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
    }
    private var hairline: some View { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1) }

    // MARK: the lift just finished

    @ViewBuilder private func asking(_ a: LogOneAsk) -> some View {
        switch a {
        case .reps(let q):
            VStack(alignment: .leading, spacing: 6) {
                Text(q).studio(14, 500).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 8) { ForEach(0..<4) { r in answer(r) } }
            }
            .padding(.bottom, 10)
        case .easy(let t):
            HStack {
                Text(t).studio(14, 500)
                Spacer(minLength: 8)
                textLink("Yes") { actions.easy() }
            }
            .padding(.bottom, 4)
        case .told(let t):
            Text(t).studio(14, 500).frame(height: 44).padding(.bottom, 4)
        }
    }
    private func answer(_ r: Int) -> some View {
        Button { tap { actions.answer(r) } } label: {
            Text(r == 3 ? "3+" : "\(r)").studio(16, 500).frame(maxWidth: .infinity).frame(height: 44)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.4), lineWidth: 1)).contentShape(Capsule())
        }
        .buttonStyle(.studioTick)
        .accessibilityLabel(r == 3 ? "3 or more reps" : r == 1 ? "1 more rep" : "\(r) more reps")
    }

    // MARK: the foot

    /// Resting: the clock, which opens the full countdown with its 30 seconds more and Skip.
    @ViewBuilder private var restLine: some View {
        if let r = rest {
            Button { tap(actions.openRest) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Rest").studio(15, 500).opacity(0.8)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in Text(r.clock(nowMs())).studio(15, 500).monospacedDigit() }
                }
                .frame(minWidth: 120, minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Rest, \(r.clock(nowMs())) left")
            .accessibilityHint("Opens the rest timer")
            .accessibilityIdentifier("one-rest")
        } else { Color.clear }
    }

    private func bigButton(_ t: String, spoken: String, _ act: @escaping () -> Void) -> some View {
        Button { tap(act) } label: {
            Text(t.uppercased()).studio(14, 500, tracking: 1.4).foregroundStyle(Theme.onAcid)
                .frame(maxWidth: .infinity).frame(height: 60).background(Capsule().fill(Theme.acid)).contentShape(Capsule())
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel(spoken)
    }

    private func plain(_ t: String, spoken: String, _ act: @escaping () -> Void) -> some View {
        Button { tap(act) } label: {
            Text(t).studio(14, 500).opacity(0.9).fixedSize().frame(minWidth: 44, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(spoken)
    }

    // MARK: every set in

    /// The last page: the cooldown if there is one, every lift (a tap goes back to it), and Finish.
    private var endPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("All done")
            Text(sheet.oneEnd).studio(14, 500).opacity(0.8).padding(.top, 2)
            HStack(spacing: 14) { if let said { undoLine(said) }; Spacer(minLength: 0) }.frame(height: 44)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(sheet.lifts.indices, id: \.self) { i in liftRow(i) }
                    if let c = sheet.cooldown { cooldownRow(c) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .padding(.top, 12)
            if let ask { asking(ask).padding(.top, 12) }
            bigButton("Finish", spoken: "Finish, \(sheet.doneSets) of \(sheet.totalSets) sets done") { actions.finish() }
                .padding(.top, 14)
            HStack {
                plain("Add a lift", spoken: "Add a lift") { actions.add() }
                Spacer()
                plain("All sets", spoken: "All sets") { actions.all() }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func cooldownRow(_ c: LogSheet.Stage) -> some View {
        let n: Int = c.total
        let state: String = prepared ? "Done" : n == 1 ? "1 move to do" : "\(n) moves to do"
        return endRow("Cooldown", state) { actions.cooldown() }
    }
    private func liftRow(_ i: Int) -> some View {
        let l = sheet.lifts[i], work = l.work, done: Int = work.filter(\.done).count
        return endRow(Words.sentence(l.name), "\(done) of \(work.count)") { actions.open(i) }
    }
    private func endRow(_ name: String, _ state: String, _ act: @escaping () -> Void) -> some View {
        Button { tap(act) } label: {
            HStack(spacing: 12) {
                Text(name).studio(16, 500).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(state).studio(14, 500).opacity(0.7).fixedSize()
            }
            .frame(height: 52).overlay(alignment: .top) { hairline }.contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(name), \(state)")
    }
}

/* THE SETS ON A WHEEL: the one you are on in the middle, large; the rest smaller and fainter above and
   below. It rolls on when a set goes in, and a finger spins it to any set. Spinning never changes a number:
   the two that can be tapped are underlined. With Reduce Motion it changes without rolling. */
private struct SetWheel: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let f: LogOne
    let tip: Bool
    @Binding var swiped: Date
    let pick: (Int) -> Void
    let tick: (Int) -> Void
    let edit: (String) -> Void
    let step: (String, Bool) -> Void
    /// Where the wheel stands, in sets.
    @State private var at: Double = 0
    /// Where it stood when the finger took hold.
    @State private var held: Double? = nil
    @State private var ready = false

    static let height: CGFloat = 172

    var body: some View {
        ZStack {
            WheelRows(at: ready ? at : Double(f.set), f: f, tap: tap, pick: pick, tick: tick, edit: edit, step: step)
            if tip {
                Text("Tap a number to change it").studio(14, 500).opacity(0.85).offset(x: -WheelRows.ring / 2, y: -58).allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity).frame(height: Self.height)
        .contentShape(Rectangle())
        .simultaneousGesture(spin)
        .onAppear { at = Double(f.set); ready = true }
        .onChange(of: f.set) { old, new in
            guard held == nil else { return }
            // A set just logged shows its tick before it rolls away.
            let logged = f.rows.indices.contains(old) && f.rows[old].done && new > old && at == Double(old)
            withAnimation(reduce ? nil : .spring(duration: 0.55, bounce: 0.18).delay(logged ? 0.28 : 0)) { at = Double(new) }
        }
    }

    private var spin: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { v in
                let x = v.translation.width, y = v.translation.height
                if held == nil {
                    guard abs(y) > abs(x), f.rows.count > 1 else { return }
                    held = at
                }
                guard let h = held else { return }
                swiped = Date()
                let top = Double(f.rows.count - 1), was = at.rounded()
                var to = h - Double(y / WheelRows.pitch)
                // Past either end it gives a little.
                if to < 0 { to *= 0.3 } else if to > top { to = top + (to - top) * 0.3 }
                at = to
                if at.rounded() != was { Haptics.play(.tick) }
            }
            .onEnded { v in
                guard let h = held else { return }
                swiped = Date()
                let flung = h - Double(v.predictedEndTranslation.height / WheelRows.pitch)
                let to = Int(min(max((at + max(-1, min(1, flung - at)) * 0.6).rounded(), 0), Double(f.rows.count - 1)))
                held = nil
                withAnimation(reduce ? nil : .spring(duration: 0.4, bounce: 0.15)) { at = Double(to) }
                if to != f.set { pick(to) }
            }
    }
    private func tap(_ act: () -> Void) { if Date().timeIntervalSince(swiped) > 0.25 { act() } }
}

/// The wheel's lines where they stand at `at`, redrawn each frame as it rolls.
private struct WheelRows: View, Animatable {
    var at: Double
    let f: LogOne
    let tap: (() -> Void) -> Void
    let pick: (Int) -> Void
    let tick: (Int) -> Void
    let edit: (String) -> Void
    let step: (String, Bool) -> Void
    var animatableData: Double { get { at } set { at = newValue } }

    static let pitch: CGFloat = 58, ring: CGFloat = 42

    var body: some View {
        ZStack {
            ForEach(f.rows, id: \.set) { r in
                let d = Double(r.set) - at, a = abs(d)
                if a < 1.95 { line(r, near: max(0, 1 - a)).offset(y: Self.y(d)).opacity(Self.seen(a)) }
            }
        }
    }
    /// How far from the middle a line sits, and how strongly it shows.
    static func y(_ d: Double) -> CGFloat {
        let a = CGFloat(abs(d)), side: CGFloat = d < 0 ? -1 : 1
        return side * (min(a, 1) * pitch + max(0, a - 1) * 34)
    }
    static func seen(_ a: Double) -> Double {
        if a < 1 { return 1 - 0.4 * a }
        return max(0, 0.6 - 0.6 * (a - 1) / 0.7)
    }

    private func line(_ r: LogOne.Row, near: Double) -> some View {
        let mine: Bool = r.set == f.set
        let load: String = r.load.map { $0 + " " + r.loadUnit + ", " } ?? ""
        let said: String = load + r.reps + " " + r.repsUnit
        return HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                if let load = r.load { number(load, r.loadUnit, r, "kg", near) } else if mine && f.asksLoad { addLoad(r.loadUnit) }
                number(r.reps, r.repsUnit, r, "reps", near)
            }
            .scaleEffect(0.57 + 0.43 * near)
            .frame(maxWidth: .infinity)
            Button { tap { tick(r.set) } } label: {
                ZStack {
                    Circle().strokeBorder(Color.white, lineWidth: 2)
                    Circle().fill(Color.white).opacity(r.done ? 1 : 0)
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(red: 0.1, green: 0.04, blue: 0.22)).opacity(r.done ? 1 : 0)
                }
                .frame(width: Self.ring, height: Self.ring)
                .scaleEffect(0.7 + 0.3 * near)
                .animation(.easeOut(duration: 0.18), value: r.done)
                .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.studioTick)
            .accessibilityLabel(r.label + ", " + said)
            .accessibilityValue(r.done ? "done" : "not done")
            .accessibilityHint(r.done ? "Takes it back" : "Logs it")
            .accessibilityIdentifier("one-tick-\(r.set)")
        }
        .frame(height: 52)
        .accessibilityElement(children: .contain)
        .zIndex(mine ? 1 : 0)
    }

    private func addLoad(_ unit: String) -> some View {
        Button { tap { edit("kg") } } label: {
            Text("Add " + unit).studio(22, 400, tracking: -0.4).underline().fixedSize().frame(height: 52).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel("Add weight")
        .accessibilityIdentifier("one-load")
    }

    /// On the set you are on it opens the number to change; on another it brings that set to the middle.
    private func number(_ value: String, _ unit: String, _ r: LogOne.Row, _ field: String, _ near: Double) -> some View {
        let mine = r.set == f.set
        return Button { tap { if mine { edit(field) } else { pick(r.set) } } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).studio(44, 400, tracking: -1.4).lineLimit(1).minimumScaleFactor(0.5)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.55)).frame(height: 1.5).offset(y: 1).opacity(near * near) }
                Text(unit).studio(22, 400, tracking: -0.4).opacity(0.8).lineLimit(1).fixedSize()
            }
            .frame(height: 52).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityHidden(!mine)
        .accessibilityLabel(field == "kg" ? (unit == "kg" || unit == "lb" ? "Weight" : "Result") : unit == "s" || unit == "seconds" ? "Seconds" : "Reps")
        .accessibilityValue(value + " " + unit)
        .accessibilityHint("Double tap to change. Later sets not yet done follow it.")
        .accessibilityAdjustableAction { d in step(field, d == .increment) }
        .accessibilityIdentifier(mine ? (field == "kg" ? "one-load" : "one-reps") : "one-other")
    }
}
