import SwiftUI
import AppCore
import StoreCore

/* HOW TO (lfOpenTips, lfSheet): a lift's name on Train, or How-to in a lift's menu in the log
   sheet, opens this from the bottom: the title and Close in small capitals on the tab's colour,
   the lift's figure as a 240 pt hero. First it stands at the start with the set-up notes pointing
   at the body; a tap starts the rep. Then the three cues light in time with the move, a track
   under the figure shows where in the rep it is and can be dragged (it plays on at half speed),
   and the breath for this part is filled. Right / Common fault shows the lift's own fault with
   the joint ringed (HowToStage chooses the view), and Side / Front, where a front view teaches
   something, shows the one thing to look for with its guide lines. Then the library's note.
   It comes up on the sheets' spring; the scrim behind it closes it too. */
struct HowToSheet: View {
    @Environment(AppModel.self) private var app
    let name: String
    /// Opened from Train's session rows: today's planned lift gets Swap (LiftSwap writes the plan).
    var swappable = false
    let close: () -> Void
    @State private var choosing = false
    /// Right (0) or the common fault (1).
    @State private var mode = 0
    @State private var front = false
    /// The set-up frame shows first; a tap on the figure starts the rep.
    @State private var started = HowToShot.name != "howtosetup" ? HowToShot.on : false
    /// The loop is timed from here, so the figure, the track and the lit cue keep one clock.
    @State private var epoch = Date()
    @State private var speed = 1.0
    /// Where a finger on the track has the figure.
    @State private var dragK: Double? = nil
    @State private var shotSet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if choosing, let it = swapItem { swapList(it) } else { guide }
    }

    /// Today's planned lift by this name, when the sheet may swap it.
    private var swapItem: LiftSwap.Item? {
        guard swappable else { return nil }
        let today: String = app.day.today
        return LiftSwap.upcoming(day: app.day, records: app.records).first { $0.date == today && $0.name == name }
    }

    private func swapList(_ it: LiftSwap.Item) -> some View {
        let idx = app.model("liftIndex") { LiftSwap.index(records: $0.records, content: $0.content) }
        let rows: [LiftSwap.Row] = LiftSwap.choices(idx, for: it, query: "", records: app.records, content: app.content)
        let items: [PickListSheet.Item] = rows.map { PickListSheet.Item(id: $0.key, title: $0.name, sub: $0.sub) }
        return PickListSheet(title: "Swap " + it.name, lead: nil, items: items, search: true,
                             pick: { p in doSwap(it, to: p.title) }, close: { choosing = false })
    }

    /// The pick writes today's plan; the toast has Undo (what each key held before).
    private func doSwap(_ it: LiftSwap.Item, to newName: String) {
        guard let s = LiftSwap.swap(it, to: newName, records: app.records, content: app.content) else { close(); return }
        let before: [RecordWrite] = s.writes.map { w in (key: w.key, value: app.records[w.key]) }
        app.write(PlanKeep.marking(s.writes))
        close()
        app.showToast(s.say, undo: { [app] in app.write(before) })
    }

    @ViewBuilder private var guide: some View {
        let theme = app.theme
        let t = HowTo(name: name, content: app.content)
        let fig = Figures.bundled?.figure(for: name)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t.title.uppercased()).studio(11, 500, tracking: 0.99).sheetTitleRise()
                Spacer()
                RoundIconButton(kind: .close, theme: theme.on(.train), action: close)
            }
            .foregroundStyle(theme.on(.train).ink)
            .bandTop(theme.band(.train), paper: theme.paper, inset: 16, foot: 4, fade: 50, bleed: gutter)
            .padding(.bottom, 26)
            if swapItem != nil {
                OutlinePill(title: "Swap", theme: theme) { withAnimation { choosing = true } }
                    .accessibilityHint("Pick another lift for today")
                    .padding(.bottom, 10)
            }
            // At large text on a small phone the words scroll; the title and Close stay.
            ViewThatFits(in: .vertical) {
                words(t, fig, theme)
                ScrollView { words(t, fig, theme) }.scrollIndicators(.hidden)
            }
        }
        .padding(.top, 16).padding(.horizontal, gutter).padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.paper.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(theme.ink).frame(height: 1) }
        .onAppear { presetForShot() }
    }

    /// -PMScreen howtofault / howtofront open on that state (the pictures).
    private func presetForShot() {
        guard !shotSet else { return }
        shotSet = true
        if HowToShot.name == "howtofault" { mode = 1 }
        if HowToShot.name == "howtofront" { front = true }
    }

    /// What the fault shows, for this lift's figure.
    private func stage(_ t: HowTo, _ fig: String) -> HowToStage? {
        guard let tables = Figures.bundled else { return nil }
        return HowToStage(howTo: t, figure: fig, tables: tables)
    }

    /// The figure stands still here (nil: it plays).
    private func stillK(_ t: HowTo) -> Double? {
        if mode == 0 && !started && hasSetup(t) { return 0 }
        if let dragK { return dragK }
        if reduceMotion || FigureView.heldForShots { return 1 }
        return nil
    }
    private func hasSetup(_ t: HowTo) -> Bool { !t.setup.isEmpty || t.setupLine != nil }
    private func settingUp(_ t: HowTo) -> Bool { mode == 0 && !started && hasSetup(t) }

    private func restart() { epoch = Date(); speed = 1; dragK = nil }

    private func words(_ t: HowTo, _ fig: String?, _ theme: Theme) -> some View {
        let st: HowToStage? = fig.flatMap { stage(t, $0) }
        return VStack(alignment: .leading, spacing: 0) {
            if let fig, let st {
                figureBox(t, fig, st, theme)
                if !settingUp(t) { track(t, theme).padding(.bottom, 14) }
                switches(st, theme).padding(.bottom, 18)
            }
            if mode == 1 && fig != nil { faultWords(t, theme) }
            else if settingUp(t) && fig != nil { setupWords(t, theme) }
            else { rightWords(t, fig != nil ? st : nil, theme) }
            // No figure, so no switch to it: a catalogue lift's own common mistake goes under its cues.
            if fig == nil, app.content.catalog[name] != nil { faultWords(t, theme).padding(.top, 24) }
            if let w = t.why {
                Text(w).studio(12, 400).foregroundStyle(theme.ink).opacity(0.7).padding(.top, 16).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func figureBox(_ t: HowTo, _ fig: String, _ st: HowToStage, _ theme: Theme) -> some View {
        let fault: Bool = mode == 1
        let view: Figures.View = fault ? st.faultView : (front && st.hasFront ? .front : .side)
        let form: Figures.Form = fault && st.faultPosed ? .fault : .right
        let look: Bool = !fault && !settingUp(t) && (view == .front ? t.front != nil : t.side != nil)
        return HowToFigure(id: fig, theme: theme, view: view, form: form, still: stillK(t), speed: speed, epoch: epoch,
                           ring: fault ? st.faultJoint : nil, guides: look, callouts: settingUp(t) ? t.setup : [])
            .padding(.top, 10).padding(.bottom, 26).padding(.horizontal, 16)
            .frame(maxWidth: .infinity).frame(height: 240)
            .background(RoundedRectangle(cornerRadius: 18).fill(figureWell.opacity(0.07)))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .contentShape(Rectangle())
            .onTapGesture { if settingUp(t) { Haptics.play(.tap); started = true; restart() } }
            .accessibilityAddTraits(settingUp(t) ? .isButton : [])
            .accessibilityLabel(settingUp(t) ? "Set-up. Tap to start the rep." : (fault ? "The fault: " + t.fault.name : name))
            .padding(.top, 2).padding(.bottom, 12)
    }

    private func track(_ t: HowTo, _ theme: Theme) -> some View {
        HowToTrack(theme: theme, ends: t.ends, still: stillK(t), speed: speed, epoch: epoch,
                   drag: { k in dragK = k },
                   release: { k in
                       // Plays on from where the finger left it, at half speed.
                       speed = 0.5
                       epoch = Date().addingTimeInterval(-Figures.time(forK: k, returning: false) / 0.5)
                       dragK = nil
                   })
    }

    private func switches(_ st: HowToStage, _ theme: Theme) -> some View {
        HStack(spacing: 8) {
            HowToSwitch(labels: ["Right", "Common fault"], selected: mode, theme: theme) { i in
                if i != mode { Haptics.play(.tick); mode = i; restart() }
            }
            Spacer(minLength: 8)
            if st.hasFront && mode == 0 {
                HowToSwitch(labels: ["Side", "Front"], selected: front ? 1 : 0, theme: theme) { i in
                    if (i == 1) != front { Haptics.play(.tick); front = i == 1; started = true; restart() }
                }
            }
        }
    }

    private func setupWords(_ t: HowTo, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("BEFORE YOU START").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
            Rectangle().fill(theme.ink.opacity(0.3)).frame(height: 1).padding(.top, 10)
            if let l = t.setupLine {
                Text(app.units.text(l)).studio(17, 400).lineSpacing(5).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            Text("Tap the figure to start the rep.").studio(13, 400).foregroundStyle(theme.ink).opacity(0.7).padding(.top, 14)
        }
    }

    private func faultWords(_ t: HowTo, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("COMMON FAULT").studio(11, 500, tracking: 1.1).foregroundStyle(theme.bad)
            Text(t.fault.name).studio(28, 400, tracking: -0.6).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            Rectangle().fill(theme.ink.opacity(0.3)).frame(height: 1).padding(.top, 14)
            Text("THE FIX").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 14)
            Text(app.units.text(t.fault.fix)).studio(16, 400).lineSpacing(5).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if let c = t.fault.cause {
                Text(app.units.text(c)).studio(13, 400).lineSpacing(4).foregroundStyle(theme.ink).opacity(0.7)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            }
        }
    }

    /// The cues in time, the breath, and what to look for in this view.
    private func rightWords(_ t: HowTo, _ st: HowToStage?, _ theme: Theme) -> some View {
        let look: HowTo.Look? = st == nil ? nil : ((front && (st?.hasFront ?? false)) ? t.front : t.side)
        let cues: [String] = t.cues.map { app.units.text($0.text) }
        let held: [String] = t.held.map { app.units.text($0) }
        return VStack(alignment: .leading, spacing: 0) {
            if st == nil {
                HowToCues(theme: theme, cues: cues, labels: t.phaseLabels, held: held, breath: t.breath, at: nil, dragging: false)
            } else if let k = stillK(t) {
                // Held by a finger: what is true here. Held for Reduce Motion: every cue in full.
                HowToCues(theme: theme, cues: cues, labels: t.phaseLabels, held: held, breath: t.breath,
                          at: dragK == nil ? nil : (k, false), dragging: dragK != nil)
            } else {
                TimelineView(.periodic(from: .now, by: Figures.frame)) { tl in
                    let l = Figures.loop(at: tl.date.timeIntervalSince(epoch), speed: speed)
                    HowToCues(theme: theme, cues: cues, labels: t.phaseLabels, held: held, breath: t.breath, at: (l.k, l.returning), dragging: false)
                }
            }
            Text(t.breathLine).studio(13, 400).lineSpacing(4).foregroundStyle(theme.ink).opacity(0.7)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            if let look {
                Rectangle().fill(theme.ink.opacity(0.3)).frame(height: 1).padding(.top, 16)
                Text("WHAT TO LOOK FOR").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 14)
                Text(look.title).studio(22, 400, tracking: -0.4).foregroundStyle(theme.ink).padding(.top, 4)
                Text(app.units.text(look.line)).studio(14, 400).lineSpacing(4).foregroundStyle(theme.ink).opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
        }
    }
}

/// Which How-to picture is being taken, if any (-PMScreen howto, howtosetup, howtofault, howtofront).
enum HowToShot {
    static let name: String = UserDefaults.standard.string(forKey: "PMScreen") ?? ""
    static var on: Bool { name.hasPrefix("howto") }
}

/// The three cues with the one for this part of the rep in full ink, and the breath pills.
private struct HowToCues: View {
    let theme: Theme
    let cues: [String]
    let labels: [String]
    let held: [String]
    let breath: [HowTo.Breath]
    /// Where the rep is (nil: no part is picked out).
    let at: (k: Double, returning: Bool)?
    let dragging: Bool

    private var phase: Int? {
        guard let at else { return nil }
        if dragging { return at.k < 0.1 ? 0 : 1 }
        switch HowTo.phase(k: at.k, returning: at.returning) {
        case .setup: return 0
        case .down: return 1
        case .up: return 2
        }
    }
    private var label: String {
        if dragging { return "AT THIS POINT" }
        guard let p = phase, p < labels.count else { return "THE REP" }
        return "NOW \u{00B7} " + labels[p].uppercased()
    }
    private static func word(_ b: HowTo.Breath) -> String {
        switch b {
        case .in_: return "In"
        case .hold: return "Hold"
        case .out: return "Out"
        }
    }

    var body: some View {
        let p: Int? = phase
        VStack(alignment: .leading, spacing: 0) {
            Text(label).studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
            if dragging, let at, held.count == 3 {
                Text(held[HowTo.heldIndex(k: at.k)]).studio(20, 400, tracking: -0.3).lineSpacing(4).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(cues.indices, id: \.self) { i in
                        Text(cues[i]).studio(16, 400).lineSpacing(4).foregroundStyle(theme.ink)
                            .opacity(p == nil || p == i ? 1 : 0.32)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 8)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            }
            if breath.count == 3 {
                let lit: Int? = p
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        let on: Bool = lit == i
                        Text(Self.word(breath[i]).uppercased()).studio(10, 500, tracking: 1.1)
                            .foregroundStyle(on ? theme.paper : theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 30)
                            .background(Capsule().fill(on ? theme.ink : Color.clear))
                            .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 1 : 0.35), lineWidth: 1))
                    }
                }
                .padding(.top, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Breath: " + breath.map { Self.word($0) }.joined(separator: ", "))
            }
        }
    }
}

/// Two choices side by side: the picked one filled.
private struct HowToSwitch: View {
    let labels: [String]
    let selected: Int
    let theme: Theme
    let pick: (Int) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(labels.indices, id: \.self) { i in
                let on: Bool = i == selected
                Button { pick(i) } label: {
                    Text(labels[i].uppercased()).studio(10, 500, tracking: 1.0).lineLimit(1)
                        .foregroundStyle(on ? theme.paper : theme.ink)
                        .padding(.horizontal, 12).frame(height: 30)
                        .background(Capsule().fill(on ? theme.ink : Color.clear))
                        .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                        .tapArea(7)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(labels[i])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Where in the rep the figure is: a hairline with a dot that goes out and comes back. A finger
/// on it moves the figure by hand.
private struct HowToTrack: View {
    let theme: Theme
    let ends: [String]
    let still: Double?
    let speed: Double
    let epoch: Date
    let drag: (Double) -> Void
    let release: (Double) -> Void

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { g in
                let w: CGFloat = max(1, g.size.width)
                ZStack(alignment: .leading) {
                    Rectangle().fill(theme.ink.opacity(0.3)).frame(height: 1)
                    if let still { dot(still, w) }
                    else {
                        TimelineView(.periodic(from: .now, by: Figures.frame)) { tl in
                            dot(Figures.loop(at: tl.date.timeIntervalSince(epoch), speed: speed).k, w)
                        }
                    }
                }
                .frame(width: w, height: 32)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in drag(Self.k(v.location.x, w)) }
                    .onEnded { v in release(Self.k(v.location.x, w)) })
            }
            .frame(height: 32)
            HStack {
                Text((ends.first ?? "Start").uppercased()).studio(10, 500, tracking: 1.0)
                Spacer()
                Text("DRAG").studio(10, 500, tracking: 1.0).opacity(0.5)
                Spacer()
                Text((ends.last ?? "Finish").uppercased()).studio(10, 500, tracking: 1.0)
            }
            .foregroundStyle(theme.ink)
        }
        .accessibilityHidden(true)
    }

    private static func k(_ x: CGFloat, _ w: CGFloat) -> Double { Double(min(1, max(0, x / w))) }

    private func dot(_ k: Double, _ w: CGFloat) -> some View {
        Circle().fill(theme.ink).frame(width: 12, height: 12)
            .offset(x: CGFloat(min(1, max(0, k))) * (w - 12))
    }
}

/// The figure with what is drawn over it: the ring on the joint that goes wrong, the dashed guide
/// lines of the look-for, and the set-up notes with their leaders.
private struct HowToFigure: View {
    let id: String
    let theme: Theme
    let view: Figures.View
    let form: Figures.Form
    let still: Double?
    let speed: Double
    let epoch: Date
    let ring: Figures.Joint?
    let guides: Bool
    let callouts: [HowTo.Callout]

    var body: some View {
        ZStack {
            FigureView(id: id, view: view, form: form, manualK: still, speed: speed, epoch: epoch, theme: theme)
            if ring != nil || guides || !callouts.isEmpty {
                if let still { marks(still) }
                else {
                    TimelineView(.periodic(from: .now, by: Figures.frame)) { tl in
                        marks(Figures.loop(at: tl.date.timeIntervalSince(epoch), speed: speed).k)
                    }
                }
            }
        }
    }

    private func marks(_ k: Double) -> some View {
        HowToMarks(id: id, theme: theme, view: view, form: form, k: BodyShot.k(BodyShot.step(k)), ring: ring, guides: guides, callouts: callouts)
    }
}

private struct HowToMarks: View {
    let id: String
    let theme: Theme
    let view: Figures.View
    let form: Figures.Form
    let k: Double
    let ring: Figures.Joint?
    let guides: Bool
    let callouts: [HowTo.Callout]

    var body: some View {
        Canvas { ctx, size in
            guard let t = Figures.bundled, let box = t.bodyBox(id, view: view), box.width > 0, box.height > 0 else { return }
            // The figure's own placing (SVGPainter): fitted and centred.
            let s: CGFloat = min(size.width / box.width, size.height / box.height)
            let ox: CGFloat = (size.width - box.width * s) / 2 - box.minX * s
            let oy: CGFloat = (size.height - box.height * s) / 2 - box.minY * s
            func place(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * s, y: oy + p.y * s) }
            let red: Color = theme.bad

            if guides {
                for g in t.bodyGuides(id, k: k, view: view, form: form) {
                    var line = Path()
                    line.move(to: place(g.0)); line.addLine(to: place(g.1))
                    ctx.stroke(line, with: .color(red), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                }
            }
            if let ring, let p = t.bodyPoint(id, ring, k: k, view: view, form: form) {
                let c: CGPoint = place(p)
                let r: CGFloat = 17
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(red), lineWidth: 1.6)
            }
            // Set-up notes: the first on the left, the rest on the right, each level with its joint
            // and moved down where two would touch.
            var lastLeft: CGFloat = -100, lastRight: CGFloat = -100
            let colW: CGFloat = min(118, size.width * 0.34)
            for (i, c) in callouts.prefix(3).enumerated() {
                guard let j = Figures.Joint(rawValue: c.joint), let p0 = t.bodyPoint(id, j, k: k, view: view, form: form) else { continue }
                let p: CGPoint = place(p0)
                let left: Bool = i == 0
                let text = ctx.resolve(Text(c.text).font(Inter.font(12, 500)).foregroundStyle(theme.ink))
                let m: CGSize = text.measure(in: CGSize(width: colW, height: 200))
                var y: CGFloat = min(max(0, p.y - m.height / 2), max(0, size.height - m.height))
                let last: CGFloat = left ? lastLeft : lastRight
                if y < last + 8 { y = last + 8 }
                let x: CGFloat = left ? 0 : size.width - m.width
                ctx.draw(text, in: CGRect(x: x, y: y, width: m.width, height: m.height))
                if left { lastLeft = y + m.height } else { lastRight = y + m.height }
                var lead = Path()
                let from: CGPoint = CGPoint(x: left ? m.width + 6 : size.width - m.width - 6, y: y + m.height / 2)
                let to: CGPoint = CGPoint(x: p.x + (left ? -7 : 7), y: p.y)
                if (left && to.x > from.x) || (!left && to.x < from.x) {
                    lead.move(to: from); lead.addLine(to: to)
                    ctx.stroke(lead, with: .color(theme.ink), lineWidth: 0.8)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
