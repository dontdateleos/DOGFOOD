import SwiftUI

/* The Studio pieces the screens share: the mark, the settings button, the session-type icons,
   the black pill button, a hairline rule. Drawn from the current app's own SVGs. */

/// The Uptempo mark, the contour lines (ContourMarkShape, native/Shared), fitted into the rect and
/// centred, its lines never under 1.4 pt. Near square (1.19 : 1), so the header gives it 29 × 24
/// (ink 28.5 × 24, lines 1.4 pt), as the web's .st-logo.
struct LogoMark: Shape {
    func path(in r: CGRect) -> Path { ContourMarkShape().path(in: r) }
}

/// The settings button's sliders, viewBox 24 × 24.
struct SlidersIcon: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: r.minX + x * s, y: r.minY + y * s, width: w * s, height: h * s) }
        var p = Path()
        for y in [5, 10.8, 16.6] as [CGFloat] { p.addRoundedRect(in: rr(2, y, 20, 2.4), cornerSize: CGSize(width: 1.2 * s, height: 1.2 * s)) }
        for (x, y) in [(8, 6.2), (16, 12), (9, 17.8)] as [(CGFloat, CGFloat)] { p.addEllipse(in: rr(x - 3.2, y - 3.2, 6.4, 6.4)) }
        return p
    }
}

/// The session-type icons on the Strength / Run / Mobility pills, viewBox 24 × 24.
struct TypeIcon: View {
    let type: String
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 24
            func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rad: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x * s, y: y * s, width: w * s, height: h * s), cornerRadius: rad * s)
            }
            let shade = GraphicsContext.Shading.foreground
            switch type {
            case "strength":
                for p in [rr(6, 10.4, 12, 3.2, 1.6), rr(6.6, 4.6, 3.6, 14.8, 1.8), rr(13.8, 4.6, 3.6, 14.8, 1.8), rr(1.8, 8, 3, 8, 1.5), rr(19.2, 8, 3, 8, 1.5)] {
                    ctx.fill(p, with: shade)
                }
            case "kettlebell":
                // The Studio look's workout glyph (DF_GLYPHS.strength under .studio): a bell and its handle.
                func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
                var h = Path()
                h.move(to: pt(4.8, 12.8)); h.addLine(to: pt(4.8, 7.2))
                h.addArc(center: pt(7.8, 7.2), radius: 3 * s, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
                h.addLine(to: pt(16.2, 4.2))
                h.addArc(center: pt(16.2, 7.2), radius: 3 * s, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
                h.addLine(to: pt(19.2, 12.8)); h.addLine(to: pt(16.7, 12.8)); h.addLine(to: pt(16.7, 7.4))
                h.addArc(center: pt(16, 7.4), radius: 0.7 * s, startAngle: .degrees(0), endAngle: .degrees(-90), clockwise: true)
                h.addLine(to: pt(8, 6.7))
                h.addArc(center: pt(8, 7.4), radius: 0.7 * s, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
                h.addLine(to: pt(7.3, 12.8)); h.closeSubpath()
                ctx.fill(h, with: shade)
                ctx.fill(Path(ellipseIn: CGRect(x: 4.8 * s, y: 8.2 * s, width: 14.4 * s, height: 14.4 * s)), with: shade)
            case "run":
                var p = Path()
                for x0 in [5, 12.5] as [CGFloat] {
                    p.move(to: CGPoint(x: x0 * s, y: 5 * s)); p.addLine(to: CGPoint(x: (x0 + 7) * s, y: 12 * s)); p.addLine(to: CGPoint(x: x0 * s, y: 19 * s))
                }
                ctx.stroke(p, with: shade, style: StrokeStyle(lineWidth: 3.4 * s, lineCap: .round, lineJoin: .round))
            default:
                var p = Path()
                p.move(to: CGPoint(x: 4.5 * s, y: 19.5 * s))
                p.addArc(center: CGPoint(x: 19.5 * s, y: 19.5 * s), radius: 15 * s, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
                ctx.stroke(p, with: shade, style: StrokeStyle(lineWidth: 3.6 * s, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: 1.7 * s, y: 16.7 * s, width: 5.6 * s, height: 5.6 * s)), with: shade)
            }
        }
    }
}

/// A tick, viewBox 24 × 24 ("M5 12l5 5 9-10").
struct TickMark: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 5 * s, y: r.minY + 12 * s))
        p.addLine(to: CGPoint(x: r.minX + 10 * s, y: r.minY + 17 * s))
        p.addLine(to: CGPoint(x: r.minX + 19 * s, y: r.minY + 7 * s))
        return p
    }
}

/// The back chevron, viewBox 24 × 24 ("m15 5-7 7 7 7").
struct BackChevron: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 15 * s, y: r.minY + 5 * s))
        p.addLine(to: CGPoint(x: r.minX + 8 * s, y: r.minY + 12 * s))
        p.addLine(to: CGPoint(x: r.minX + 15 * s, y: r.minY + 19 * s))
        return p
    }
}

/// A full-width hairline in the theme's line colour.
struct Rule: View {
    let theme: Theme
    var body: some View { Rectangle().fill(theme.line).frame(height: 1) }
}

/// The three pill sizes: compact (in a card or a row), standard, wide (a sheet's full-width save).
enum PillSize {
    case compact, standard, wide
    var height: CGFloat {
        switch self {
        case .compact: return 38
        case .standard: return 42
        case .wide: return 54
        }
    }
    var textSize: CGFloat { self == .wide ? 13 : 11 }
    var tracking: CGFloat { self == .wide ? 1.56 : 0.99 }
    var fullWidth: Bool { self == .wide }
}

/// The black pill: ink with paper words (paper with ink words in Black), capitals, letter-spaced.
struct PillButton: View {
    let title: String
    let theme: Theme
    var size: PillSize = .standard
    /// The side padding: less where three share a row.
    var pad: CGFloat = 22
    let action: () -> Void
    private var maxWidth: CGFloat? { size.fullWidth ? .infinity : nil }
    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .studio(size.textSize, 500, tracking: size.tracking)
                .foregroundStyle(theme.pillWords).lineLimit(1)
                .padding(.horizontal, pad)
                .frame(maxWidth: maxWidth)
                .frame(height: size.height)
                .background(Capsule().fill(theme.pill).aboveLines())
                .tapArea(max(0, (44 - size.height) / 2))
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel(title)
    }
}

extension View {
    /// More room for the finger above and below, without changing the layout (inside a button's label).
    func tapArea(_ extra: CGFloat) -> some View {
        padding(.vertical, extra).contentShape(Rectangle()).padding(.vertical, -extra)
    }
}

/// VoiceOver text: the parts that are there and not empty, joined with ", ".
func voice(_ parts: String?...) -> String {
    let kept: [String] = parts.compactMap { $0 }.filter { !$0.isEmpty }
    return kept.joined(separator: ", ")
}

/// The round back or close button every page and sheet uses: a 44 pt hairline circle, a 20 pt glyph.
struct RoundIconButton: View {
    enum Kind { case back, close }
    let kind: Kind
    let theme: Theme
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Circle().strokeBorder(theme.line, lineWidth: 1).frame(width: 44, height: 44)
                .overlay(glyph)
                .contentShape(Circle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(kind == .back ? "Back" : "Close")
    }

    private var stroke: StrokeStyle { StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round) }

    @ViewBuilder private var glyph: some View {
        switch kind {
        case .back:
            BackChevron().stroke(theme.ink, style: stroke).frame(width: 20, height: 20)
        case .close:
            CloseMark().stroke(theme.ink, style: stroke).frame(width: 20, height: 20)
        }
    }
}

/// A text link: small capitals, spaced, with " ›" ("SEE ALL ›"), 44 pt tall to the finger. VoiceOver reads just the words.
struct LinkLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased() + " \u{203A}").studio(11, 500, tracking: 1.1)
            // 44 pt tall to the finger without changing the layout.
            .padding(.vertical, 15).contentShape(Rectangle()).padding(.vertical, -15)
            .accessibilityLabel(text)
    }
}

/// The one chip: a 36 pt capsule, a hairline when off, ink with paper words when on; 13 pt words
/// in sentence case. `fill` stretches it to share a row; `marked` gives it an ink edge (last time's pick).
struct ChipLabel: View {
    let label: String
    let on: Bool
    let theme: Theme
    var fill = false
    var pad: CGFloat = 14
    var marked = false
    private var words: Color { on ? theme.paper : theme.ink }
    private var back: Color { on ? theme.ink : Color.clear }
    private var edge: Color { on || marked ? theme.ink : theme.line }
    private var edgeWidth: CGFloat { marked && !on ? 1.5 : 1 }
    private var maxW: CGFloat? { fill ? .infinity : nil }
    var body: some View {
        Text(label).studio(13, 500).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(words)
            .padding(.horizontal, pad).frame(maxWidth: maxW).frame(height: 36)
            .background(Capsule().fill(back))
            .overlay(Capsule().strokeBorder(edge, lineWidth: edgeWidth))
            .tapArea(4)
    }
}

/// A chip that is its own button.
struct ChipButton: View {
    let label: String
    let on: Bool
    let theme: Theme
    var fill = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { ChipLabel(label: label, on: on, theme: theme, fill: fill) }
            .buttonStyle(.studio)
            .accessibilityLabel(label)
            .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

// MARK: - Keyboard

/// Puts the keyboard away (the number and decimal pads have no return key).
@MainActor func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// A Done button over every keyboard in this window, so a number pad can always be put away.
/// Once per window root (RootView, and each full-screen cover): more than one draws it twice.
struct KeyboardDone: ViewModifier {
    @Environment(AppModel.self) private var app
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button { hideKeyboard() } label: { Text("Done").font(Inter.font(16, 600)) }
                    .tint(app.theme.ink)
            }
        }
    }
}

extension View {
    /// See KeyboardDone.
    func keyboardDone() -> some View { modifier(KeyboardDone()) }
}

/// True while the keyboard is up: a sheet's scrim puts the keyboard away first, rather than closing
/// the sheet and dropping what was typed.
struct KeyboardUp: ViewModifier {
    @Binding var up: Bool
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in up = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in up = false }
    }
}

/// The paper behind a floating bottom bar or pill: clear at the top, solid from `solid` down, so
/// rows that scroll under the bar never show round it. Takes no taps; scroll views that have one
/// also keep a bottom inset at least this tall, so their last row can scroll clear.
struct BottomScrim: View {
    let theme: Theme
    var height: CGFloat = 130
    /// Where the fade ends and the paper is solid, from the top (0…1).
    var solid: CGFloat = 0.4
    var body: some View {
        LinearGradient(stops: [.init(color: theme.paper.opacity(0), location: 0),
                               .init(color: theme.paper, location: solid),
                               .init(color: theme.paper, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A line with its first letter in capitals ("never exported" → "Never exported").
func sentenceCase(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
/// "Knees caving in" → "knees caving in" after a colon; leaves "RDL …" and "I …" alone.
func afterColon(_ s: String) -> String {
    let a = Array(s)
    guard a.count > 1, a[0].isUppercase, a[1].isLowercase else { return s }
    return a[0].lowercased() + String(a.dropFirst())
}
