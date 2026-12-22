import SwiftUI
import AppCore

/* The moment screens (AppCore Moment): a flat tab colour, the figure in thin Inter and one big
   rough-edged picture rising from the bottom. The outlines are in MomentPaths.swift, written by
   tools/moment-art.py. The two people bounce their arms, the sleeper breathes, the plate is still. */
enum MomentArt {
    static let size = CGSize(width: 390, height: 844)
    /// How far up from the bottom each picture reaches, on that screen.
    static let tall: [String: CGFloat] = ["best": 422, "fuel": 214, "sleep": 196]
    /// Each layer's movement: the point it turns about, the turn and the stretch at the top of it.
    struct Move { var x = 0.5, y = 1.0, turn = 0.0, stretch = 1.0 }
    static let moves: [String: [Move]] = [
        "best": [Move(stretch: 1.012), Move(x: 76 / 390, y: 664 / 844, turn: -6), Move(x: 316 / 390, y: 664 / 844, turn: 6)],
        "sleep": [Move(), Move(stretch: 1.05)],
    ]
    static let paths: [String: [Path]] = outlines.mapValues { $0.map(path) }
    private static func path(_ text: String) -> Path {
        var p = Path()
        for ring in text.split(separator: "|") {
            let v = ring.split(separator: " ").compactMap { Double($0) }
            for k in stride(from: 0, to: v.count - 1, by: 2) {
                let pt = CGPoint(x: v[k], y: v[k + 1])
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
        return p
    }
}

private struct MomentPicture: View {
    let name: String
    let scale: CGFloat
    /// One way of the movement, in seconds; 0 stands still.
    let seconds: Double
    let ink: Color
    @State private var up = false
    var body: some View {
        let layers = MomentArt.paths[name] ?? [], moves = MomentArt.moves[name] ?? []
        ZStack {
            ForEach(layers.indices, id: \.self) { i in
                let m = i < moves.count ? moves[i] : MomentArt.Move()
                layers[i].fill(ink, style: FillStyle(eoFill: true))
                    .scaleEffect(y: up ? m.stretch : 1, anchor: .bottom)
                    .rotationEffect(.degrees(up ? m.turn : 0), anchor: UnitPoint(x: m.x, y: m.y))
            }
        }
        .frame(width: MomentArt.size.width, height: MomentArt.size.height)
        .scaleEffect(scale, anchor: .bottom)
        .onAppear {
            guard seconds > 0 else { return }
            withAnimation(.easeInOut(duration: seconds).repeatForever(autoreverses: true)) { up = true }
        }
    }
}

struct MomentView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let moment: Moment
    /// The page after a new best, for its share card.
    let done: SessionDone?
    let topInset: CGFloat
    @State private var risen = false
    private var pair: (ground: Color, words: Color, pop: Color, onPop: Color) { app.theme.moment(tab) }
    private var ink: Color { pair.words }
    private var still: Bool { reduce || MotionShots.still }

    private var tone: Color { pair.ground }
    private var tab: Tab {
        switch moment.kind {
        case .best: return .train
        case .fuel: return .fuel
        case .sleep: return .recover
        }
    }
    private var figureSize: CGFloat { moment.kind == .best ? 86 : moment.kind == .fuel ? 118 : 150 }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                tone
                    .contentShape(Rectangle())
                    // Fuel and Sleep close with a tap anywhere; a new best has two buttons.
                    .onTapGesture { if moment.kind != .best { app.closeMoment() } }
                picture(in: geo.size)
                words.padding(.horizontal, gutter).padding(.top, topInset + 24)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { app.closeMoment() }
        .onAppear {
            if moment.kind == .best { Haptics.play(.success) }
            if still { risen = true } else {
                withAnimation(.interpolatingSpring(mass: 1, stiffness: 120, damping: 17).delay(0.12)) { risen = true }
            }
        }
    }

    /// As wide as the screen; smaller on a short one, so it stays under the buttons.
    private func picture(in size: CGSize) -> some View {
        let name = moment.kind.rawValue, tall = MomentArt.tall[name] ?? 0
        let room = size.height - topInset - 24 - (moment.kind == .sleep ? 350 : 290)
        let k = max(0.4, min(size.width / MomentArt.size.width, room / tall))
        return MomentPicture(name: name, scale: k, seconds: still ? 0 : moment.kind == .best ? 0.42 : moment.kind == .sleep ? 3.2 : 0,
                             ink: pair.pop)
            .offset(y: risen ? 0 : tall * k + 40)
            .frame(width: size.width, height: size.height, alignment: .bottom)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(moment.label.uppercased()).studio(12, 500, tracking: 1.44).lineLimit(1).minimumScaleFactor(0.7)
                Text(moment.figure).studio(figureSize, 300, tracking: -figureSize * 0.06).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.leading, -figureSize * 0.03)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(moment.lines, id: \.self) { Text($0).studio(17, 500, tracking: -0.17).fixedSize(horizontal: false, vertical: true) }
                }
            }
            .foregroundStyle(ink)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voice(moment.label, moment.figure, moment.lines.joined(separator: " ")))
            HStack(spacing: 10) {
                Button { app.closeMoment() } label: { pill(moment.button, solid: true) }
                    .buttonStyle(.studioPill).accessibilityLabel(moment.button)
                if let d = done {
                    ShareLink(item: ShareCardItem(card: .done(d, today: app.day.today), app: app), preview: SharePreview("New best")) { pill("Share", solid: false) }
                        .buttonStyle(.studioPill).accessibilityLabel("Share")
                }
            }
            .padding(.top, 22)
            if moment.kind == .sleep {
                // The two things a watch can't know, without opening the check-in.
                HStack(spacing: 10) { answer("Had a drink", "alcohol"); answer("Unwell", "unwell") }.padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Tapped on, tapped off: the same answers as the check-in's.
    private func answer(_ t: String, _ field: String) -> some View {
        let on = (app.records.object("entry:\(app.day.today)")?.number(field) ?? 0) > 0
        return Button {
            Haptics.play(.tick)
            app.write([MorningCheckIn.set([(field, on ? "0" : "1")], records: app.records, today: app.day.today)])
        } label: {
            Text(t.uppercased()).studio(12, 500, tracking: 1.44).foregroundStyle(on ? tone : ink)
                .padding(.horizontal, 20).frame(height: 46)
                .background { if on { Capsule().fill(ink) } else { Capsule().strokeBorder(ink, lineWidth: 1) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.studioPill).accessibilityLabel(t).accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func pill(_ t: String, solid: Bool) -> some View {
        Text(t.uppercased()).studio(12, 500, tracking: 1.44).foregroundStyle(solid ? pair.onPop : ink)
            .padding(.horizontal, 26).frame(height: 46)
            .background { if solid { Capsule().fill(pair.pop) } else { Capsule().strokeBorder(ink, lineWidth: 1) } }
            .contentShape(Capsule())
    }
}

// MARK: when they show

extension AppModel {
    /// Closed: a new best goes on to its Session done page.
    func closeMoment() {
        let next = momentDone
        moment = nil; momentDone = nil
        if let next { sessionDone = next }
    }

    /// Nothing else is on the screen: no sheet, page, log, Settings, first run, note or paywall.
    private var momentFree: Bool {
        moment == nil && !reviewOpen && sheet == nil && trainSheet == nil && !logOpen && sessionDone == nil && trackPage == nil
            && buildPage == nil && !settingsOpen && rain == nil && cloudAsk == nil && launchToken > 0
            && !(askDisclaimer && records["settings:disclaimer"] == nil)
            && Onboarding.isSetUp(records) && SubStore.shared.access.open
    }

    /// The app has just come to the front: Fuel or Sleep if one is due. Looked for over a few
    /// seconds, while Apple Health brings last night in, and only while nothing has been opened.
    func momentOnOpen() async {
        if MotionShots.still { return }
        #if DEBUG
        // The tap check runs on the sample at half past seven: Sleep would open over its taps.
        if UserDefaults.standard.bool(forKey: "PMSample") { return }
        #endif
        let from = tab
        for _ in 0..<8 {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, tab == from, UIApplication.shared.applicationState == .active else { return }
            guard momentFree else { if launchToken > 0 { return }; continue }
            guard let kind = Moment.due(day: day, records: records) else { continue }
            let input = momentInputs()
            let made = await Task.detached(priority: .userInitiated) {
                kind == .fuel ? Moment(fuel: Self.buildFuel(input)) : Moment(sleep: Self.buildRecover(input))
            }.value
            guard let made, momentFree, tab == from, !Task.isCancelled else { return }
            write([Moment.seen(kind, day: day, records: records)], quiet: true)
            moment = made
            return
        }
    }
}

private struct MomentTicker: ViewModifier {
    let app: AppModel
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content.task(id: phase) { if phase == .active { await app.momentOnOpen() } }
    }
}

extension View {
    func moments(_ app: AppModel) -> some View { modifier(MomentTicker(app: app)) }
}
