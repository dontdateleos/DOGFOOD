import SwiftUI
import AppCore

/* The pieces Fuel and Recover share (the current app's s3 panels): the chips under the header,
   the Today / Week pill, the band pill before a line, the rows with a value at the right, the
   week's bars and the colophon. Measured off the current app at 390 pt wide. */

/// Underlined words to switch between views (Plan's Overview · Skills · Body), drawn as the
/// Charge · Sleep chips are.
struct UnderlineTabs: View {
    let theme: Theme
    let labels: [String]
    let selected: Int
    let pick: (Int) -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(labels.indices, id: \.self) { i in
                let on = i == selected
                let mark = theme.ink
                Button { pick(i) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(labels[i]).studio(13, 500, tracking: 0.13).lineBox(15.6)
                            .foregroundStyle(on ? mark : theme.ink).opacity(on ? 1 : 0.88)
                        Rectangle().fill(on ? mark : .clear).frame(height: 2).padding(.top, 4)
                    }
                    .fixedSize()
                    .padding(.vertical, 12).contentShape(Rectangle()).padding(.vertical, -12)
                }
                .buttonStyle(.studio)
                .accessibilityLabel(labels[i])
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
    }
}

/// Today / Week: a hairline pill, the open half filled.
struct DaySeg: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    @Binding var week: Bool
    var body: some View {
        let edge = theme.ink
        HStack(spacing: 0) {
            ForEach(["Today", "Week"], id: \.self) { w in
                let on = (w == "Week") == week
                Button { week = (w == "Week"); app.markFresh() } label: {
                    Text(w.uppercased()).studio(10, 500, tracking: 1)
                        .foregroundStyle(on ? theme.paper : theme.ink)
                        .frame(width: w == "Today" ? 57 : 51, height: 20)
                        .background(Capsule().fill(on ? edge : .clear))
                        // A 44 pt tall target round the 20 pt pill.
                        .padding(.vertical, 12).contentShape(Rectangle()).padding(.vertical, -12)
                }
                .buttonStyle(.studio)
                .accessibilityLabel(w)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(1)
        .overlay(Capsule().strokeBorder(edge, lineWidth: 1))
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Today or week")
    }
}

/// The band pill (Low, On target, Settling in …): white words on the band's colour, 21 pt tall.
/// `dot` puts a white dot before the word; `outline` draws it in the band's colour on the paper.
struct BandPill: View {
    let mark: Band.Mark
    let theme: Theme
    var dot = false
    var outline = false

    /// The one colour table for the bands.
    static func color(_ k: String) -> Color? {
        switch k {
        case "strong": return Color(hex: 0x0F8F68)
        case "good": return Color(hex: 0x5AA97F)
        case "normal": return Color(hex: 0x5F5F5F)  // dark enough for white words in White
        case "below": return Color(hex: 0xD4851A)
        case "low": return Color(hex: 0xE5322D)
        default: return nil
        }
    }

    private var tone: Color? { Self.color(mark.k) }
    /// On a band the pill is white with its colour in the words (red on orange would not read).
    private var lifted: Bool { theme.ground != nil && !outline }
    private var words: Color {
        guard let t = tone else { return theme.ink }
        if lifted { return t.mixed(with: Color(hex: 0x111111), amount: 0.25) }
        return outline ? t : Color.white
    }
    private var fill: Color { outline || tone == nil ? Color.clear : lifted ? Color.white : tone! }
    private var edge: Color {
        guard let t = tone else { return theme.ink }
        return outline ? t : Color.clear
    }

    var body: some View {
        HStack(spacing: 6) {
            if dot { Circle().fill(words).frame(width: 6, height: 6) }
            Text(mark.label).studio(11, 500)
        }
        .foregroundStyle(words)
        .padding(.horizontal, 12).frame(height: 21)
        .background(Capsule().fill(fill))
        .overlay(Capsule().strokeBorder(edge, lineWidth: 1))
    }
}

/// The line under a figure (stIns): the pill, then the words.
struct InsightLine: View {
    let text: String
    let mark: Band.Mark?
    let theme: Theme
    var body: some View {
        HStack(alignment: .center, spacing: 13) {
            if let m = mark { BandPill(mark: m, theme: theme) }
            Text(text).studio(14, 500).lineSpacing(2.7).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 1.35)
        }
        .frame(maxWidth: 318, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A row: the title in capitals, a line under it, a value at the right; a hairline above. With no
/// action it is a plain row (not a button).
struct PillarRow: View {
    let theme: Theme
    let title: String
    let sub: String
    let value: String?
    /// False right under another line.
    var rule = true
    var action: (() -> Void)? = nil
    var body: some View {
        if let action {
            Button(action: action) { face }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voice(title, sub, value))
                .accessibilityAddTraits(.isButton)
        } else {
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voice(title, sub, value))
        }
    }
    private var face: some View {
        VStack(spacing: 0) {
            Rule(theme: theme).opacity(rule ? 1 : 0)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title.uppercased()).studio(11, 500, tracking: 0.99).lineBox(11)
                    Text(sub).studio(12, 500).lineBox(15.6).padding(.top, 2)
                }
                .padding(.top, 12)
                Spacer(minLength: 0)
                if let v = value, !v.isEmpty {
                    Text(v).studio(15, 500).opacity(0.75).lineBox(19).padding(.top, 18)
                }
            }
            .foregroundStyle(theme.ink)
            .lineBox(55, alignment: .top)
        }
        .contentShape(Rectangle())
    }
}

/// The week as bars: a title and note, a bar a day with its value over it, a target line.
struct WeekBars: View {
    let theme: Theme
    let tab: Tab
    let title: String
    let note: String
    let values: [Double?]
    let labels: [String]
    let line: Double?
    let text: [String]
    var today: Int? = nil
    /// A tap on a day opens it (Fuel); without one, a tap says the number.
    var open: ((Int) -> Void)? = nil
    var openHint = "Opens the day"
    @State private var barTip: Int? = nil
    var body: some View {
        let top = max((values.compactMap { $0 }.max() ?? 0), line ?? 0, 1) * 1.15
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased()).studio(11, 500, tracking: 1.32)
                Spacer()
                Text(note).studio(12, 400).opacity(0.55)
            }
            .foregroundStyle(theme.ink)
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(values.indices, id: \.self) { i in
                        let v = values[i] ?? 0, h = max(v > 0 ? 2 : 0, CGFloat(v / top) * 120)
                        VStack(spacing: 4) {
                            Spacer(minLength: 0)
                            Text(text[i]).studio(9.5, 500).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                            Rectangle().fill(theme.bar(tab)).opacity(i == today ? 1 : 0.6)
                                .frame(height: h)
                                .growBar(i, of: values.count)
                        }
                        .frame(maxWidth: .infinity)
                        // Tap a bar: "Mon · 2,140 kcal", or "Mon · nothing logged".
                        .modifier(DayBar(open: i > (today ?? 6) ? nil : open.map { o in { o(i) } }, hint: openHint, tip: (i < labels.count ? labels[i] : "") + " \u{00B7} " + (text[i].isEmpty ? "nothing logged" : text[i]), index: i, selected: $barTip,
                                dip: 150 - h + min(h, 40) - 4))
                    }
                }
                .barTipSpace()
                if let l = line, l > 0 {
                    Rectangle().fill(theme.line).frame(height: 1).padding(.bottom, CGFloat(l / top) * 120)
                }
            }
            .frame(height: 150).padding(.top, 14)
            Rule(theme: theme)
            HStack(spacing: 10) {
                ForEach(labels.indices, id: \.self) { i in
                    Text(labels[i].uppercased()).studio(9.5, 500).foregroundStyle(theme.ink).opacity(i == today ? 1 : 0.62).frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 6)
            .accessibilityHidden(true)
        }
    }
}

/// A day's bar: opens the day, or says its number.
private struct DayBar: ViewModifier {
    let open: (() -> Void)?
    let hint: String
    let tip: String
    let index: Int
    @Binding var selected: Int?
    let dip: CGFloat
    func body(content: Content) -> some View {
        if let open {
            Button { Haptics.play(.tick); open() } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tip).accessibilityHint(hint).accessibilityAddTraits(.isButton)
        } else {
            content.barTip(tip, index: index, selected: $selected, dip: dip)
        }
    }
}

/// "uptempo (adj.) — at a quicker pace than before." at the foot of a panel.
struct Colophon: View {
    let theme: Theme
    var body: some View {
        Text("UPTEMPO (ADJ.) \u{2014} AT A QUICKER PACE THAN BEFORE.").studio(10, 500, tracking: 1.6)
            .foregroundStyle(theme.ink).opacity(0.32).frame(height: 12).frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}
