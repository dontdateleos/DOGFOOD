import SwiftUI
import AppCore

/* A session's card on Train: its day, its name and its buttons over the contour lines. A tap opens it
   where it sits to what is in it, or what you did (PlanCardBack.swift); another tap closes it. */
struct DayFace: Equatable {
    var id: String
    /// "TODAY \u{00B7} WED", and across from it "44 min \u{00B7} 4 lifts".
    var label: String, right: String
    var title: String
    var lines: [TodayCard.Line]
    var setsDone = 0, setsTotal = 0
    /// A lift's name opens How to.
    var lifts = false
    /// The lifts can be changed here.
    var edits = false
    /// Under the list, when it is the plan and not what was logged ("As planned").
    var note = ""
    /// The coach's words for the session, over the list.
    var said = ""
    var spoken: String, hint: String
}

struct DayCard<Actions: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var textSize
    let face: DayFace
    let theme: Theme
    let open: Bool
    let tap: () -> Void
    /// Logs today's lifts as they stand, when nothing has been entered.
    let planned: (() -> Void)?
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        let c = theme.lit
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if textSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { small(face.label); small(face.right) } }
                else { HStack { small(face.label); Spacer(minLength: 8); small(face.right) } }
            }
            .still()
            Text(face.title).studio(44, 300, tracking: -2).lineLimit(2).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10).padding(.leading, -2).still()
            if open { CardLines(face: face, words: c.words, planned: planned).padding(.top, 12).transition(.opacity) }
            else { Spacer(minLength: 24) }
            if face.setsTotal > 0 { ticks(c.words).padding(.vertical, 14).still() }
            ChipFlow(spacing: 8) { actions() }.padding(.top, open ? 14 : 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 206, alignment: .topLeading)
        .foregroundStyle(c.words)
        .background {
            // The card itself is the button; its own buttons sit over it.
            Button(action: tap) {
                ZStack {
                    c.ground
                    if app.records.string("studio:contours") != "off" {
                        CardContours().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).opacity(open ? 0.12 : 0.3)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .disabled(face.lines.isEmpty && face.said.isEmpty)
            .accessibilityLabel(face.spoken)
            .accessibilityValue(face.lines.isEmpty && face.said.isEmpty ? "" : open ? "Open" : "Closed")
            .accessibilityHint(open ? "Closes it" : face.hint)
            .accessibilityIdentifier("card-\(face.id)")
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        // The card has lines of its own: the page's stop at its edge.
        .aboveLines(corner: 22)
    }

    private func small(_ s: String) -> some View { Text(s.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1).minimumScaleFactor(0.8) }

    /// A tick a set, solid once done.
    private func ticks(_ ink: Color) -> some View {
        HStack(spacing: face.setsTotal > 16 ? 2 : 4) {
            ForEach(0..<face.setsTotal, id: \.self) { i in
                Capsule().fill(ink.opacity(i < face.setsDone ? 1 : 0.25)).frame(height: 3)
            }
        }
    }
}

/// A button on a session's card: filled for the one that starts or opens it, outlined for the rest.
struct CardPill: View {
    let title: String
    var spoken: String? = nil
    let theme: Theme
    var filled = false
    let action: () -> Void
    var body: some View {
        let c = theme.lit
        Button(action: action) {
            Text(title.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1).foregroundStyle(filled ? c.onButton : c.words)
                .padding(.horizontal, 16).lineBox(36)
                .background { if filled { Capsule().fill(c.button) } }
                .overlay { if !filled { Capsule().strokeBorder(c.words.opacity(0.55), lineWidth: 1) } }
                .tapArea(4)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(spoken ?? title)
    }
}

extension View {
    /// Drawn on the card, not touched or read: the card under it is the button.
    func still() -> some View { allowsHitTesting(false).accessibilityHidden(true) }
}

/// The mark's four lines, large, running off the card's right side.
struct CardContours: Shape {
    func path(in r: CGRect) -> Path {
        ContourMarkShape.centrelines(in: CGRect(x: r.width - 237, y: -21, width: 386, height: 325))
    }
}
