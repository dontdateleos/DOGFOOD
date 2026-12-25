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
    /// What the first half is called: a chart by the day is not "Today".
    var day = "Today"
    var body: some View {
        let edge = theme.ink
        HStack(spacing: 0) {
            ForEach([day, "Week"], id: \.self) { w in
                let on = (w == "Week") == week
                Button { week = (w == "Week"); app.markFresh() } label: {
                    Text(w.uppercased()).studio(10, 500, tracking: 1)
                        .foregroundStyle(on ? theme.paper : theme.ink)
                        .frame(width: w == "Week" ? 51 : 57, height: 20)
                        .background { if on { Capsule().fill(edge).aboveLines() } }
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
        .accessibilityLabel("\(day) or week")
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
    /// A soft band behind the bars (Charge: your normal range).
    var band: (lo: Double, hi: Double)? = nil
    /// Bars drawn as outlines (Sleep: the short nights).
    var hollow: [Bool] = []
    /// The chart in a sentence, for VoiceOver.
    var spoken: String? = nil
    @State private var barTip: Int? = nil
    var body: some View {
        let top = max((values.compactMap { $0 }.max() ?? 0), line ?? 0, band?.hi ?? 0, 1) * 1.15
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased()).studio(11, 500, tracking: 1.32)
                Spacer()
                Text(note).studio(12, 400).opacity(0.55)
            }
            .foregroundStyle(theme.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken ?? voice(title, note))
            ZStack(alignment: .bottom) {
                if let b = band, b.hi > b.lo {
                    Rectangle().fill(theme.ink.opacity(0.1)).frame(height: CGFloat((b.hi - b.lo) / top) * 120)
                        .padding(.bottom, CGFloat(b.lo / top) * 120).accessibilityHidden(true)
                }
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(values.indices, id: \.self) { i in
                        let v = values[i] ?? 0, h = max(v > 0 ? 2 : 0, CGFloat(v / top) * 120)
                        VStack(spacing: 4) {
                            Spacer(minLength: 0)
                            Text(text[i]).studio(9.5, 500).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                            WeekBar(color: theme.bar(tab), hollow: i < hollow.count && hollow[i]).opacity(i == today ? 1 : 0.6)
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

/// One bar of the week: solid, or an outline (a short night).
private struct WeekBar: View {
    let color: Color
    let hollow: Bool
    var body: some View {
        if hollow { Rectangle().strokeBorder(color, lineWidth: 1.5) } else { Rectangle().fill(color) }
    }
}

/// Last night as one bar (RecoverScreen.NightBar): asleep to woke on a time axis, the times awake
/// cut out, your usual bed and wake times as two marks. A tap opens the night to change it.
struct NightBarView: View {
    let theme: Theme
    let night: RecoverScreen.NightBar
    let edit: () -> Void
    var body: some View {
        Button(action: edit) {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in bar(geo.size.width) }.frame(height: 40)
                HStack(alignment: .firstTextBaseline) {
                    Text(night.asleep).studio(12, 500)
                    Spacer(minLength: 4)
                    if let n = night.note { Text(n).studio(12, 400).opacity(0.6) }
                    Spacer(minLength: 4)
                    Text(night.woke).studio(12, 500)
                }
                if let u = night.usual { Text(u).studio(12, 400).opacity(0.6) }
            }
            .foregroundStyle(theme.ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(night.spoken).accessibilityHint("Changes last night").accessibilityAddTraits(.isButton)
    }

    /// The axis as a faint track, the night on it, the gaps in paper, the usual times as marks
    /// that stand a little above and below.
    private func bar(_ w: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(theme.ink.opacity(0.1)).frame(width: w, height: 28).offset(y: 6)
            Rectangle().fill(theme.bar(.recover)).frame(width: max(2, w * CGFloat(night.to - night.from)), height: 28)
                .offset(x: w * CGFloat(night.from), y: 6)
            ForEach(Array(night.gaps.enumerated()), id: \.offset) { _, g in
                Rectangle().fill(theme.paper).frame(width: max(2, w * CGFloat(g.to - g.from)), height: 28).offset(x: w * CGFloat(g.from), y: 6)
            }
            ForEach(Array([night.usualBed, night.usualWake].compactMap { $0 }.enumerated()), id: \.offset) { _, u in
                Rectangle().fill(theme.ink).frame(width: 1.5, height: 40).offset(x: min(w - 1.5, max(0, w * CGFloat(u) - 0.75)))
            }
        }
        .frame(width: w, height: 40, alignment: .topLeading)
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
        Text("UPTEMPO (ADJ.) \u{2014} AT A QUICKER PACE THAN BEFORE.").studio(10, 500, tracking: 1.6).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, gutter)
            .foregroundStyle(theme.ink).opacity(0.32).frame(height: 12).frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}
