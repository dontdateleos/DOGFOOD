import SwiftUI
import AppCore

/* The week on Fuel and Recover, opened in its row (OpenRow.swift): a bar a day for each measure, a rule between
   them, in ink straight on the page. */
/// One measure's seven days: its name, what a day asks for, and a bar a day.
struct DayBars: View {
    struct Bar {
        /// "Mo", as the charts label a day; said in full.
        var label: String
        var value: Double
        /// "82 g"; empty when there is nothing for the day.
        var text: String
        /// It reached its target: full ink, the others fainter.
        var hit = false
        /// It fell short: an outline.
        var hollow = false
        var today = false
        /// Opens the day; without it a tap says the number beside the name.
        var open: (() -> Void)? = nil
    }
    let theme: Theme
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
        let ink = theme.ink, top = max(bars.map(\.value).max() ?? 0, full, 1)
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
            // Where days are measured against a target, the ones that reached it stand out.
            shape.fill(ink.opacity(b.hit || !bars.contains { $0.hit } ? 0.95 : 0.4)).frame(height: max(6, Self.height * b.value / top))
        }
    }
}
