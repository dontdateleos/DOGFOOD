import SwiftUI
import AppCore

/* ONE SET AT A TIME: the other way to log the lifts, beside the cards (LogSheetView.swift), which holds the
   sheet and does everything here. The lift, its set, the weight and the reps as big as they go with plus and
   minus beside them, what is already in, and one button that logs it. The same sheet underneath, so All sets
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
    let takeBack: () -> Void
    let answer: (Int) -> Void
    let easy: () -> Void
    let openRest: () -> Void
    let addThirty: () -> Void
    let skipRest: () -> Void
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
    private let rowH: CGFloat = 46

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
            Text(title).studio(15, 500).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 74)
            HStack {
                RoundIconButton(kind: .back, theme: theme) { tap(actions.back) }.padding(.leading, -8)
                Spacer()
                if let day { Text(day).studio(13, 500) } else {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in Text(clock()).studio(15, 500).monospacedDigit() }
                        .accessibilityLabel("Session time").accessibilityValue(clock())
                }
            }
        }
        .frame(height: 54)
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
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    heading(f.name)
                    Text(f.line).studio(14, 500).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                    saying(f)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let id = Figures.bundled.flatMap({ LogSheet.liftFigure(sheet.lifts[f.lift].name, $0) }) { move(id, f, tight) }
            }
            Spacer(minLength: 0)
            if let load = f.load { loadBlock(f, load, tight) }
            repsBlock(f, tight).padding(.top, f.load == nil ? 0 : tight ? 0 : 8)
            if f.load == nil { addWeight }
            Spacer(minLength: 0)
            if let ask { asking(ask) }
            sets(f).layoutPriority(1)
            restRow.frame(height: 48)
            bigButton(f.button, spoken: f.act == .log ? "Log set \(f.set + 1) of \(sheet.lifts[f.lift].name)" : f.button) { actions.main() }
            links(f)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The lift acted out beside its name; a tap opens How to.
    private func move(_ id: String, _ f: LogOne, _ tight: Bool) -> some View {
        let side: CGFloat = tight ? 104 : 138
        return Button { tap(actions.howTo) } label: {
            FigureView(id: id, theme: theme).id(id).frame(width: side, height: side).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .padding(.top, 12).padding(.trailing, -14)
        .accessibilityLabel("How to do \(f.name)")
        .accessibilityIdentifier("one-how")
    }

    private func heading(_ t: String) -> some View {
        Text(t).studio(38, 400, tracking: -1.2).lineSpacing(-4).lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true).padding(.top, 20).accessibilityAddTraits(.isHeader)
    }

    /// One line: a logged set can be taken back, the last one undone; else the coach's words or the pair.
    @ViewBuilder private func saying(_ f: LogOne) -> some View {
        HStack(spacing: 14) {
            if f.logged {
                textLink("Not done yet") { actions.takeBack() }
            } else if let said {
                undoLine(said)
            } else if let note {
                Text(app.units.dose(note)).studio(14, 500).opacity(0.8).lineLimit(2).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 44)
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

    // MARK: the two numbers

    private func loadBlock(_ f: LogOne, _ load: String, _ tight: Bool) -> some View {
        let result: String? = sheet.lifts[f.lift].resultUnit
        let by: String = JS1.text(sheet.oneStep(lift: f.lift, field: "kg")) + " " + f.loadUnit
        let unit: String = result == nil ? app.units.wSpoken : result == "cm" ? "centimetres" : result == "m" ? "metres" : f.loadUnit
        return number(load, f.loadUnit, tight: tight, name: result == nil ? "Weight" : "Result", spoken: load + " " + unit, id: "one-load", field: "kg",
                      plus: "Add " + by, minus: "Take off " + by)
    }
    private func repsBlock(_ f: LogOne, _ tight: Bool) -> some View {
        let hold: Bool = sheet.lifts[f.lift].isHold
        let by: String = JS1.text(sheet.oneStep(lift: f.lift, field: "reps"))
        return number(f.reps, f.repsUnit, tight: tight, name: hold ? "Seconds" : "Reps", spoken: f.reps + (hold ? " seconds" : " reps"), id: "one-reps", field: "reps",
                      plus: hold ? "Add \(by) seconds" : "One more rep", minus: hold ? "Take off \(by) seconds" : "One rep fewer")
    }

    private func number(_ value: String, _ unit: String, tight: Bool, name: String, spoken: String, id: String, field: String, plus: String, minus: String) -> some View {
        HStack(spacing: 12) {
            Button { tap { actions.edit(field) } } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(value).studio(tight ? 82 : 104, 400, tracking: -4).lineLimit(1).minimumScaleFactor(0.45)
                    Text(unit).studio(30, 400, tracking: -0.8).opacity(0.8).lineLimit(1).fixedSize()
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: tight ? 92 : 108)
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel(name)
            .accessibilityValue(spoken)
            .accessibilityHint("Double tap to pick. Later sets not yet done follow it.")
            .accessibilityIdentifier(id)
            VStack(spacing: tight ? 2 : 8) {
                round("plus", plus) { actions.step(field, true) }
                round("minus", minus) { actions.step(field, false) }
            }
        }
    }
    private func round(_ glyph: String, _ spoken: String, _ act: @escaping () -> Void) -> some View {
        Button { tap(act) } label: {
            Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 1).frame(width: 44, height: 44)
                .overlay { Image(systemName: glyph).font(.system(size: 17, weight: .regular)).accessibilityHidden(true) }
                .contentShape(Circle())
        }
        .buttonStyle(.studioTick)
        .accessibilityLabel(spoken)
    }

    /// A move with no weight: one can still go on.
    private var addWeight: some View {
        textLink("Add weight") { actions.edit("kg") }
    }

    // MARK: what is in, and last time

    /// As many rows as fit, whole; more than that scroll, the newest in view.
    private func sets(_ f: LogOne) -> some View {
        let count: Int = f.rows.count + (f.last == nil ? 0 : 1)
        return GeometryReader { g in
            let fit: Int = min(count, Int((g.size.height + 0.5) / rowH))
            if fit > 0 {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(f.rows, id: \.set) { r in
                            Button { tap { actions.pick(r.set) } } label: { row(r.label, r.value, quiet: false, lit: f.logged && f.set == r.set) }
                                .buttonStyle(.studio)
                                .accessibilityLabel("\(r.label), \(r.value)")
                                .accessibilityHint("Opens it to change")
                        }
                        if let last = f.last {
                            row("Last time", last, quiet: true, lit: false).accessibilityElement(children: .combine)
                        }
                    }
                }
                .defaultScrollAnchor(.bottom)
                .id(count)
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: CGFloat(fit) * rowH)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(maxHeight: CGFloat(count) * rowH)
    }
    private func row(_ name: String, _ value: String, quiet: Bool, lit: Bool) -> some View {
        HStack(spacing: 12) {
            Text(name).studio(14, 500).opacity(lit ? 1 : 0.7).lineLimit(1)
            Spacer(minLength: 8)
            Text(value).studio(14, 500).underline(lit).opacity(quiet ? 0.7 : 1).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(height: rowH)
        .overlay(alignment: .top) { hairline }
        .contentShape(Rectangle())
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
        .accessibilityLabel(r == 3 ? "3 or more in reserve" : "\(r) in reserve")
    }

    // MARK: the foot

    /// Resting: the clock (it opens the full countdown), 30 seconds more, and Skip.
    @ViewBuilder private var restRow: some View {
        if let r = rest {
            HStack(spacing: 20) {
                Button { tap(actions.openRest) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("Rest").studio(14, 500).opacity(0.8)
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text(r.clock(nowMs())).studio(24, 400, steady: true).monospacedDigit()
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel("Rest, \(r.clock(nowMs())) left")
                .accessibilityHint("Opens the rest timer")
                plain("+30 s", spoken: "Add 30 seconds") { actions.addThirty() }
                plain("Skip", spoken: "Skip rest") { actions.skipRest() }
            }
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

    private func links(_ f: LogOne) -> some View {
        let name: String = sheet.lifts[f.lift].name
        return HStack {
            plain("Swap", spoken: "Swap \(name)") { actions.swap() }
            // No picture of this one: the words still have a way in.
            if Figures.bundled.flatMap({ LogSheet.liftFigure(name, $0) }) == nil { Spacer(); plain("How to", spoken: "How-to for \(name)") { actions.howTo() } }
            Spacer()
            plain("All sets", spoken: "All sets") { actions.all() }
        }
        .padding(.top, 4)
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

/// A step as it reads: "2.5", "5".
private enum JS1 {
    static func text(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%g", v) }
}
