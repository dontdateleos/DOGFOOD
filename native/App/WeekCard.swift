import SwiftUI
import AppCore

/* The week on Fuel and Recover, in place of a Today / Week switch: one lit card under today. Closed it
   is the week in a sentence; a tap opens it where it is, to the days as bars, a rule between each. */
struct WeekCard<Days: View>: View {
    let theme: Theme
    let title: String
    let line: String
    @Binding var open: Bool
    @ViewBuilder let days: () -> Days
    /// The view id to scroll to (screenshots).
    static var id: String { "week-card" }

    var body: some View {
        let l = theme.lit
        VStack(alignment: .leading, spacing: 0) {
            Button { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { open.toggle() } } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("THIS WEEK").studio(11, 500, tracking: 0.99)
                        Spacer(minLength: 8)
                        Text(open ? "CLOSE" : "OPEN").studio(11, 500, tracking: 0.99).opacity(0.7)
                    }
                    Text(title).studio(34, 300, tracking: -1.4).lineSpacing(-2).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 12).padding(.leading, -1)
                    Text(line).studio(13.5, 500).opacity(0.85).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(voice("This week", title, line))
            .accessibilityHint(open ? "Closes the days" : "Shows the days")
            if open { days() }
        }
        .foregroundStyle(l.words)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
        .id(Self.id)
    }
}

/// One measure's seven days on the week card: its name, what a day asks for, and a bar a day.
struct DayBars: View {
    struct Bar {
        /// "Mo", as the charts label a day; said in full.
        var label: String
        var value: Double
        /// "82 g"; empty when there is nothing for the day.
        var text: String
        /// It reached its target: the accent.
        var hit = false
        /// It fell short: an outline.
        var hollow = false
        var today = false
        /// Opens the day; without it a tap says the number beside the name.
        var open: (() -> Void)? = nil
    }
    let theme: Theme
    let tab: Tab
    let title: String
    let note: String
    let bars: [Bar]
    /// What a full bar stands for, at least (the target, your normal).
    let full: Double
    var hint = "Opens the day"
    /// The day tapped, for its number.
    @State private var said: Int? = nil
    private static let height: CGFloat = 64

    var body: some View {
        let ink = theme.lit.words, top = max(bars.map(\.value).max() ?? 0, full, 1)
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(ink.opacity(0.22)).frame(height: 1)
            HStack {
                Text(title.uppercased()).studio(11, 500, tracking: 0.99)
                Spacer(minLength: 8)
                Text(right.uppercased()).studio(11, 500, tracking: 0.99).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.top, 16)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(bars.enumerated()), id: \.offset) { i, b in
                    Button {
                        Haptics.play(.tick)
                        if let o = b.open { o() } else { said = said == i ? nil : i }
                    } label: {
                        VStack(spacing: 7) {
                            bar(b, top, ink).frame(height: Self.height, alignment: .bottom)
                            Text(String(b.label.prefix(1))).studio(11, 500).opacity(b.today || said == i ? 1 : 0.7)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(voice(Self.name(b.label), b.text.isEmpty ? "nothing logged" : b.text))
                    .accessibilityHint(b.open == nil ? "" : hint)
                }
            }
            .padding(.top, 14)
        }
        .foregroundStyle(ink)
        .padding(.top, 18)
    }

    private static func name(_ l: String) -> String {
        ["Mo": "Monday", "Tu": "Tuesday", "We": "Wednesday", "Th": "Thursday", "Fr": "Friday", "Sa": "Saturday", "Su": "Sunday"][l] ?? l
    }
    private var right: String {
        guard let i = said, bars.indices.contains(i) else { return note }
        return Self.name(bars[i].label) + " \u{00B7} " + (bars[i].text.isEmpty ? "nothing yet" : bars[i].text)
    }

    @ViewBuilder private func bar(_ b: Bar, _ top: Double, _ ink: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        if b.value <= 0 {
            shape.fill(ink.opacity(0.18)).frame(height: 3)
        } else if b.hollow {
            shape.strokeBorder(ink, lineWidth: 1.5).frame(height: max(6, Self.height * b.value / top))
        } else {
            // The accent on black; on the light card of the Black theme it would not show, so the tab's own colour.
            shape.fill(!b.hit ? ink : theme.mode == .white ? Theme.acid : tab.band).frame(height: max(6, Self.height * b.value / top))
        }
    }
}
