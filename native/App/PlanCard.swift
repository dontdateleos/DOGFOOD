import SwiftUI
import AppCore

/* The session card Train shares between Today (Strength, Cardio, Mobility) and Week (the week's
   sessions): the session's name over the owner's contour lines, and its button. A tap on Today's
   turns it over to what is in it (PlanCardBack.swift); on Week it opens the list in place.
   The card you are on is lit; the rest are plain tiles. */
struct PlanCardFace: Equatable, Identifiable {
    var id: String
    /// "STRENGTH" or "TODAY · WED", and across from it "44 min".
    var label: String, right: String
    var title: String
    var lines: [TodayCard.Line]
    /// Said in place of the list when there is none.
    var empty: String? = nil
    var setsDone = 0, setsTotal = 0
    var action: String, foot: String
    /// A lift's name opens How to.
    var lifts = false
    /// Week's: the name alone until it is tapped, then its list; what it does is a button of its own.
    var folds = false
    /// Today's: the name on the front, what is in it on the back.
    var flips = false
    /// The lifts can be changed on the back.
    var edits = false
    var spoken: String, hint: String

    /// As many lines as the card holds; past that they scroll in it.
    static let room = 4
    static let size = CGSize(width: 300, height: 324)
}

struct PlanCardView<Extra: View>: View {
    @Environment(AppModel.self) private var app
    let face: PlanCardFace
    let theme: Theme
    let lit: Bool
    /// A folding card with its list out, or a flipping one on its back.
    var out = false
    let tap: () -> Void
    /// The card's button: starts, opens or changes the session.
    var act: () -> Void = {}
    /// In the empty card, under its line (Cardio's machines).
    @ViewBuilder let extra: () -> Extra

    private var shut: Bool { face.flips || (face.folds && !out) }
    /// Stronger where no words lie over them.
    private var lines: Double { lit ? (shut ? 0.32 : 0.18) : (shut ? 0.14 : 0.08) }
    private var contours: Bool { app.records.string("studio:contours") != "off" }

    var body: some View {
        ZStack {
            front.modifier(CardSide(angle: face.flips && out ? 180 : 0, back: false))
            if face.flips {
                PlanCardBack(face: face, theme: theme, lit: lit, contours: contours, turn: tap, act: act, extra: extra)
                    .modifier(CardSide(angle: out ? 180 : 0, back: true))
            }
        }
        .frame(width: PlanCardFace.size.width, height: PlanCardFace.size.height)
        // The card has lines of its own: the page's stop at its edge.
        .aboveLines(corner: 22)
        .animation(.easeInOut(duration: 0.2), value: lit)
    }

    private var front: some View {
        let c = theme.planCard(lit: lit)
        return ZStack(alignment: .topLeading) {
            // The card itself is the button; only a lift's name (and a machine) sits over it.
            Button(action: tap) {
                ZStack {
                    c.ground
                    if contours { CardContours().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).opacity(lines) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel(out && face.folds ? voice(face.spoken, listed) : face.spoken)
            .accessibilityHint(face.hint)
            .accessibilityAddTraits(lit ? .isSelected : [])
            .accessibilityIdentifier("card-\(face.id)")
            words(c.words, c.ground)
        }
        .foregroundStyle(c.words)
        .frame(width: PlanCardFace.size.width, height: PlanCardFace.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func words(_ ink: Color, _ ground: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                small(face.label)
                Spacer(minLength: 8)
                small(face.right)
            }
            .still()
            if shut {
                Text(face.title).studio(52, 300, tracking: -2.6).lineLimit(3).minimumScaleFactor(0.5).lineSpacing(-6)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 14).padding(.leading, -2).still()
            } else {
                Text(face.title).studio(38, 300, tracking: -1.7).lineLimit(1).minimumScaleFactor(0.55)
                    .frame(height: 46, alignment: .leading).padding(.top, 8).padding(.bottom, 10).padding(.leading, -2).still()
                list(ink)
            }
            Spacer(minLength: 0)
            // An open week card has no room for them over its button; its count says it.
            if face.setsTotal > 0, shut || !face.folds { ticks(ink).padding(.bottom, 14).still() }
            foot(ink, ground)
        }
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
    }

    /// What VoiceOver reads of the list.
    private var listed: String { face.lines.map { voice($0.name, $0.dose) }.joined(separator: ", ") }

    @ViewBuilder private func list(_ ink: Color) -> some View {
            if face.lines.isEmpty {
                line(ink)
                if let e = face.empty { Text(e).studio(14, 500).opacity(0.75).padding(.top, 10).still() }
                extra().padding(.top, 10)
            } else if face.folds, face.lines.count > PlanCardFace.room {
                // Nothing lists the rest under a week's card: they scroll in it.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { rows(face.lines, ink) }
                        .contentShape(Rectangle()).onTapGesture(perform: tap).fadeContent()
                }
                .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).fadesMore().padding(.bottom, 10)
            } else { rows(Array(face.lines.prefix(PlanCardFace.room)), ink) }
    }

    private func rows(_ ls: [TodayCard.Line], _ ink: Color) -> some View {
        ForEach(Array(ls.enumerated()), id: \.offset) { _, l in
            line(ink)
            row(l)
        }
    }

    private func foot(_ ink: Color, _ ground: Color) -> some View {
        HStack {
            if lit { CardButton(title: face.action, spoken: voice(face.action, face.title), ink: ink, ground: ground, act: act) } else { small(face.action).still() }
            Spacer(minLength: 8)
            // On a card that turns over, what is on its back.
            small(face.foot).underline(face.flips && lit).opacity(0.7).still()
        }
        .frame(height: 34)
    }

    private func small(_ s: String) -> some View { Text(s.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1) }

    private func line(_ ink: Color) -> some View { Rectangle().fill(ink.opacity(0.25)).frame(height: 1).still() }

    private func row(_ l: TodayCard.Line) -> some View {
        HStack(spacing: 10) {
            // Only the lit card's names open anything: a tap on another card brings it in.
            if face.lifts && lit {
                Button { app.sheet = .howTo(l.name) } label: { name(l).frame(height: 40).contentShape(Rectangle()) }
                    .buttonStyle(.studio)
                    .accessibilityLabel(voice(l.name, l.dose, l.weight)).accessibilityHint("Opens how to do it")
            } else { name(l).still() }
            Spacer(minLength: 4)
            Text(app.units.dose(l.dose)).studio(14, 500).opacity(0.72).fixedSize().still()
        }
        .frame(height: 40)
    }
    private func name(_ l: TodayCard.Line) -> some View { Text(l.name).studio(14, 500).lineLimit(1).truncationMode(.tail) }

    /// A tick a set, solid once done.
    private func ticks(_ ink: Color) -> some View {
        HStack(spacing: face.setsTotal > 16 ? 2 : 4) {
            ForEach(0..<face.setsTotal, id: \.self) { i in
                Capsule().fill(ink.opacity(i < face.setsDone ? 1 : 0.25)).frame(height: 3)
            }
        }
    }
}

/// The filled button on a lit card.
struct CardButton: View {
    let title: String, spoken: String
    let ink: Color, ground: Color
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            Text(title.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1).foregroundStyle(ground)
                .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(ink)).tapArea(5)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(spoken)
    }
}

/// One side of a card that turns over: there only while it faces you. (Kept hidden behind the other,
/// the back's scrolling list stayed deaf to touches once it came round.)
struct CardSide: ViewModifier, Animatable {
    var angle: Double
    let back: Bool
    var animatableData: Double { get { angle } set { angle = newValue } }
    private var facing: Bool { back ? angle >= 90 : angle < 90 }
    func body(content: Content) -> some View {
        ZStack { if facing { content.transition(.identity) } }
            .frame(width: PlanCardFace.size.width, height: PlanCardFace.size.height)
            .rotation3DEffect(.degrees(back ? angle - 180 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }
}

extension View {
    /// Drawn on the card, not touched or read: the card under it is the button.
    func still() -> some View { allowsHitTesting(false).accessibilityHidden(true) }
}

/// A list that scrolls in a card fades out at the foot while there is more of it below, and at the
/// top while there is more above.
/// `.fadeContent()` goes on what scrolls, `.fadesMore()` on its ScrollView.
private struct FadeEnd: PreferenceKey {
    struct Span: Equatable { var top: CGFloat = 0, end: CGFloat = 0 }
    static let defaultValue = Span()
    static func reduce(value: inout Span, nextValue: () -> Span) {
        let n = nextValue()
        value = Span(top: min(value.top, n.top), end: max(value.end, n.end))
    }
}
private struct FadesMore: ViewModifier {
    @State private var span = FadeEnd.Span()
    @State private var height: CGFloat = 0
    private var more: Bool { height > 0 && span.end > height + 4 }
    private var above: Bool { span.top < -4 }
    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: "cardScroll")
            .onPreferenceChange(FadeEnd.self) { span = $0 }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(above ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: 30)
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(more ? 0 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 44)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: more)
            .animation(.easeInOut(duration: 0.2), value: above)
    }
}
extension View {
    func fadesMore() -> some View { modifier(FadesMore()) }
    func fadeContent() -> some View {
        background(GeometryReader { g in
            let f = g.frame(in: .named("cardScroll"))
            Color.clear.preference(key: FadeEnd.self, value: FadeEnd.Span(top: f.minY, end: f.maxY))
        })
    }
}

/// The mark's four lines, large, running off the card's right side.
struct CardContours: Shape {
    func path(in r: CGRect) -> Path {
        ContourMarkShape.centrelines(in: CGRect(x: r.width - 237, y: -21, width: 386, height: 325))
    }
}

/// The cards in a row, swiped side by side: `at` is the one you are on. Today's sit on the page's
/// left edge, the week's in the middle.
struct PlanCards<Extra: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let faces: [PlanCardFace]
    let theme: Theme
    var centred = false
    /// The card to open on.
    let first: String?
    @Binding var at: String?
    let open: (String) -> Void
    @ViewBuilder let extra: (String) -> Extra

    /// The card with its list out or on its back (-PMScreen weekopen, trainback, trainwhy: the one it opens on).
    @State private var out: String?
    private var lit: String? { at ?? first }

    var body: some View {
        GeometryReader { geo in
            let spare: CGFloat = max(gutter, geo.size.width - PlanCardFace.size.width - gutter)
            let middle: CGFloat = max(gutter, (geo.size.width - PlanCardFace.size.width) / 2)
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(faces) { f in
                        PlanCardView(face: f, theme: theme, lit: f.id == lit, out: f.id == out, tap: { tapped(f) }, act: { open(f.id) }) { extra(f.id) }
                    }
                }
                .scrollTargetLayout()
            }
            // As content margins, not padding: a card snaps to its place, not to the row's edge.
            .contentMargins(.leading, centred ? middle : gutter, for: .scrollContent)
            .contentMargins(.trailing, centred ? middle : spare, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $at, anchor: centred ? .center : .leading)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .frame(height: PlanCardFace.size.height)
        // Laid out to the point: stays at the default text size (VoiceOver reads it).
        .dynamicTypeSize(.large)
        // Set once the cards are there: a place given before they are laid out is not scrolled to.
        .onAppear {
            if at == nil { at = first }
            if ["weekopen", "trainback", "trainbackmore", "trainbackend", "trainwhy"].contains(MotionShots.screen ?? "") { out = first }
        }
        .onChange(of: at) { if at != out { out = nil } }
    }

    /// The card you are on shows what is in it and hides it again (with nothing in it, it opens);
    /// another one comes in first.
    private func tapped(_ f: PlanCardFace) {
        let id = f.id
        if id == lit, f.folds || f.flips, !f.lines.isEmpty {
            Haptics.play(.tap)
            withAnimation(reduce ? nil : .easeInOut(duration: f.flips ? 0.45 : 0.25)) { out = out == id ? nil : id }
        } else if id == lit { open(id) } else { withAnimation(reduce ? nil : .easeInOut(duration: 0.3)) { at = id } }
    }
}
