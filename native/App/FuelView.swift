import SwiftUI
import AppCore

/* Fuel: the old app's Fuel panel in its Studio look. Nutrition and Hydration as chips; the line
   for the day with the band's pill, Log meal (or Add water), calories against the day's target
   with a bar, protein, then the rows (the pre-session nudge, More details); Week shows the
   week as bars. The numbers come from AppCore's FuelScreen. */
struct FuelView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @State private var week = false
    @State private var more = false

    var body: some View {
        let theme = app.theme
        let s = app.model("fuel") { FuelScreen(day: app.day, records: app.records, content: app.content) }
        let hydra = app.fuelChip == 1
        let chip = Binding(get: { app.fuelChip }, set: { app.fuelChip = $0 })
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(theme: theme, tab: .fuel, dateLine: "")
                PillarTop(theme: theme, tab: .fuel, chips: ["Nutrition", "Hydration"], chip: chip, week: $week).rise(0)
                if week {
                    VStack(spacing: 36) {
                        ForEach(s.weekBars.filter { hydra ? $0.title == "Water" : $0.title != "Water" }, id: \.title) { b in
                            WeekBars(theme: theme, title: b.title, note: b.note, values: b.values.map { Optional($0) }, labels: b.labels,
                                     line: b.target, text: b.text, today: b.values.count - 1)
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, 36).rise(1)
                } else {
                    let ins = s.insight(hydration: hydra)
                    InsightLine(text: ins.text, mark: ins.band, theme: theme)
                        .padding(.horizontal, gutter).padding(.top, 36).heroIntro(0).rise(1)
                    PillButton(title: hydra ? "Add water" : "Log meal", theme: theme, padding: 18) { app.sheet = hydra ? .water : .meal }
                        .padding(.leading, gutter).padding(.top, 34).heroIntro(1).rise(1)
                    figure(label: hydra ? s.waterTitle : "Calories", big: hydra ? s.waterDrunk : s.calories,
                           of: hydra ? nil : s.calorieTarget, fraction: hydra ? s.waterFraction : s.calorieFraction,
                           sub: hydra ? nil : s.calorieSub, theme: theme)
                        .padding(.horizontal, gutter).padding(.top, 46).rise(2)
                    if !hydra { protein(s, theme).padding(.horizontal, gutter).padding(.top, 20).rise(3) }
                    VStack(spacing: 0) {
                        ForEach(s.rows(hydration: hydra, more: more, health: HealthReader.shared.connected), id: \.key) { r in
                            PillarRow(theme: theme, title: r.title, sub: r.sub, value: r.value) {
                                switch r.key {
                                case "more": withAnimation(Motion.collapse.animation) { more.toggle() }
                                case "meal": app.sheet = .meal
                                case "water": app.sheet = .water
                                case "health": app.settingsPath = ["devices", "health"]; app.settingsOpen = true
                                default: break
                                }
                            }
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, 20).rise(4)
                    if more && !hydra { macroCard(s.macros, theme).padding(.horizontal, gutter + 4).padding(.top, 16) }
                }
                Spacer(minLength: 140)
            }
            .padding(.top, topInset)
            .background(alignment: .top) {
                BandBackground(color: theme.band(.fuel), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
            }
        }
        .scrollIndicators(.hidden).contourScroll()
        .background(theme.paper)
    }

    /// macroCard: the split as a ring (protein blue, carbs lime, fat orange) with its legend.
    private func macroCard(_ m: FuelScreen.Macros, _ theme: Theme) -> some View {
        let col: [String: Color] = ["p": Color(hex: 0x0A84FF), "c": Color(hex: 0xC8F031), "f": Color(hex: 0xFF9F0A)]
        return VStack(alignment: .leading, spacing: 0) {
            Text("MACROS").studio(13, 500, tracking: 1.56)
            Text(m.note).studio(13, 400).opacity(0.7).padding(.top, 2)
            HStack(spacing: 18) {
                ZStack {
                    let C = 2 * Double.pi * 42
                    ForEach(Array(m.parts.enumerated()), id: \.offset) { i, p in
                        let start = m.parts.prefix(i).reduce(0) { $0 + $1.share }
                        let len = C * p.share, gap = len > 3 ? 1.6 : 0
                        Circle().trim(from: start, to: start + max(0, len - gap) / C)
                            .stroke(col[p.key]!, lineWidth: 16 * 104 / 120)
                            .rotationEffect(.degrees(-90))
                    }
                }
                .frame(width: 42 * 2 * 104 / 120, height: 42 * 2 * 104 / 120).frame(width: 104, height: 104)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(m.parts, id: \.key) { p in
                        HStack(alignment: .top, spacing: 8) {
                            RoundedRectangle(cornerRadius: 3).fill(col[p.key]!).frame(width: 12, height: 12).padding(.top, 3)
                            VStack(alignment: .leading, spacing: 0) {
                                (Text(p.name).fontWeight(.semibold) + Text(" \(p.pct)%")).studio(14, 400)
                                Text(p.grams).studio(13, 400).opacity(0.75)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 10)
        }
        .foregroundStyle(theme.ink)
    }

    /// The label, the big number with the target beside it, the bar and what is left.
    private func figure(label: String, big: String, of: String?, fraction: Double, sub: String?, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label.uppercased()).studio(11, 500, tracking: 1.32).frame(height: 11).heroIntro(2)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                CountUp(text: big) { Text($0).studio(74.1, 300, tracking: -5.56).frame(height: 66.69) }
                if let of { Text(of).studio(27.3, 300, tracking: -1.09).opacity(0.55) }
            }
            .padding(.leading, -3).padding(.top, 8).heroIntro(3)
            bar(fraction, theme).padding(.top, 16)
            if let sub { Text(sub).studio(12, 400).opacity(0.55).frame(height: 12).padding(.top, 7) }
        }
        .foregroundStyle(theme.ink)
    }

    private func protein(_ s: FuelScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("PROTEIN").studio(11, 500, tracking: 1.32)
                Spacer()
                Text(s.protein).studio(20, 300, tracking: -0.4)
                Text(s.proteinTarget).studio(20, 300).opacity(0.55)
            }
            bar(s.proteinFraction, theme).padding(.top, 8)
        }
        .foregroundStyle(theme.ink)
    }

    /// A hairline with the part done drawn over it, 3 pt thick.
    private func bar(_ f: Double, _ theme: Theme) -> some View {
        Rectangle().fill(theme.line).frame(height: 1)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Rectangle().fill(theme.ink).frame(width: g.size.width * (f * 100).rounded() / 100, height: 3).offset(y: -1)
                }
            }
    }
}
