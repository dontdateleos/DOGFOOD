import SwiftUI
import AppCore
import Engine

/* Fuel: the old app's Fuel panel in its Studio look. Nutrition and Hydration as chips; the line
   for the day with the band's pill, Log meal (or Add water), calories against the day's target
   with a bar, protein, then the rows (the pre-session nudge, More details); Week shows the
   week as bars. The numbers come from AppCore's FuelScreen. */
struct FuelView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    /// -PMScreen fuelweek: the week.
    @State private var week = MotionShots.screen == "fuelweek"
    @State private var more = false
    // Food search is new: a small Beta line on Nutrition opens what it is and the switch that helps it grow.
    @State private var beta = false
    @AppStorage(FoodWanted.key) private var foodNames = false

    var body: some View {
        let theme = app.theme, on = theme.on(.fuel)
        let s = app.fuelModel(peek: peek)
        let hydra = app.fuelChip == 1
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(theme: on, tab: .fuel) {
                        HStack(alignment: .center, spacing: 12) {
                            UnderlineTabs(theme: on, labels: ["Nutrition", "Hydration"], selected: app.fuelChip) { i in app.fuelChip = i; app.markFresh() }
                            // Nutrition is still being worked out: a small flag says so.
                            Text("BETA").studio(10, 500, tracking: 1.2).foregroundStyle(on.ink)
                                .padding(.horizontal, 7).frame(height: 18)
                                .overlay(Capsule().strokeBorder(on.ink, lineWidth: 1))
                                .fixedSize().offset(y: -2).accessibilityLabel("Beta")   // level with the words, not their underline
                        }
                    }
                    hero(s, hydra, on).rise(1)
                }
                .tabTop(theme, .fuel, inset: topInset)
                if week {
                    VStack(spacing: 36) {
                        ForEach(s.weekBars.filter { hydra ? $0.title == "Water" : $0.title != "Water" }, id: \.title) { b in
                            WeekBars(theme: theme, tab: .fuel, title: b.title, note: b.note, values: b.values.map { Optional($0) }, labels: b.labels,
                                     line: b.target, text: b.text, today: b.values.count - 1,
                                     open: { i in if let d = s.weekDate(i) { app.sheet = hydra ? .waterOn(d) : .mealOn(d) } })
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, BandMetrics.gap).rise(1)
                } else {
                    // Your own target under the safe floor: the warning under it.
                    if !hydra, let w = s.floorNote {
                        Text(w).studio(13, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                            .calloutRule(theme).padding(.horizontal, gutter).padding(.top, BandMetrics.gap)
                    }
                    if !hydra {
                        macroBar("Protein", s.protein, s.proteinTarget, s.proteinFraction, theme).padding(.horizontal, gutter).padding(.top, s.floorNote != nil ? 24 : BandMetrics.gap - 6).rise(3)
                        macroBar("Carbs", s.carbs, s.carbsTarget, s.carbsFraction, theme).padding(.horizontal, gutter).padding(.top, 16).rise(3)
                    }
                    VStack(spacing: 0) {
                        let rows = s.rows(hydration: hydra, more: more, health: HealthReader.shared.connected)
                        ForEach(rows, id: \.key) { r in
                            // Carbs' line is already there above the first.
                            PillarRow(theme: theme, title: r.title, sub: r.sub, value: r.value, rule: hydra || r.key != rows.first?.key, action: rowAction(r.key))
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, hydra ? BandMetrics.gap : 12).rise(4)
                    if more && !hydra { macroCard(s.macros, theme).padding(.horizontal, gutter + 4).padding(.top, 16) }
                    if !hydra, !FoodStore.list.foods.isEmpty { foodBeta(theme).padding(.horizontal, gutter).padding(.top, 8) }
                }
                Spacer(minLength: 140)
            }
            .padding(.top, topInset)
        }
        .scrollIndicators(.hidden).contourScroll()
        // Pull down to read Apple Health now; the models follow the records it writes.
        .refreshable { await NativeBridge.pullRefresh(app) }
        .background(theme.paper)
    }

    /// FOOD SEARCH, BETA: one small line; tapped, it says what the list is and offers the switch that sends
    /// the names of foods it lacks (off by default; AppCore FoodWanted, the same switch as in Settings).
    private func foodBeta(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PillarRow(theme: theme, title: "Food search \u{00B7} Beta",
                      sub: "\(groupedNumber(Double(FoodStore.list.foods.count))) foods so far. Tap to see how it grows.", value: nil) { beta.toggle() }
            if beta {
                Text("Log meal finds everyday foods as you type. When you type one it doesn\u{2019}t have, you can let the app send us that food\u{2019}s name so we can add it. Only the name goes: no account, amount, day or time.")
                    .studio(13, 400).foregroundStyle(theme.ink).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                Button { foodNames.toggle() } label: {
                    HStack(spacing: 14) {
                        TickCircle(on: foodNames, theme: theme)
                        Text("Help grow the food list").studio(15, 500).foregroundStyle(theme.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 6)
                .accessibilityAddTraits(foodNames ? .isSelected : [])
            }
        }
    }

    /// macroCard: the split as a ring (protein in Fuel's colour, carbs in its second, fat in ink) with its legend.
    private func macroCard(_ m: FuelScreen.Macros, _ theme: Theme) -> some View {
        let col: [String: Color] = ["p": theme.band(.fuel), "c": Tab.fuel.pop, "f": theme.ink]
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
                .accessibilityHidden(true)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.macrosSpoken(m))
    }

    /// Calories (or water) on the band: the figure over the day's target, what is left and what that
    /// means, then the big button with its one-tap chips. Week: the days' average, the same way.
    private func hero(_ s: FuelScreen, _ hydra: Bool, _ theme: Theme) -> some View {
        let h = week ? s.weekHero(hydration: hydra) : s.dayHero(hydration: hydra)
        return BandHero(theme: theme, label: h.label, figure: h.figure, beside: h.beside, mark: h.band, week: $week, line: h.line,
                        spoken: Self.figureSpoken(label: h.label, big: h.figure, of: h.beside, sub: nil)) {
            PillButton(title: hydra ? "Add water" : "Log meal", theme: theme) { app.sheet = hydra ? .water : .meal }
                .fixedSize().layoutPriority(1)
            // No horizontal scroll here (it would fight the tab swipe): chips past the width shrink.
            ForEach(quick(hydra), id: \.label) { q in QuickChip(label: q.label, theme: theme, action: q.tap) }
        }
    }

    static func macrosSpoken(_ m: FuelScreen.Macros) -> String {
        let parts: [String] = m.parts.map { p in "\(p.name) \(p.pct)%, \(p.grams)" }
        return "Macros. " + m.note + ". " + parts.joined(separator: ". ")
    }

    static func figureSpoken(label: String, big: String, of: String?, sub: String?) -> String {
        var s: String = label + ", " + big
        if let of { s += " of " + spoken(of) }
        if let sub { s += ". " + sub }
        return s
    }

    private func macroBar(_ name: String, _ got: String, _ target: String, _ f: Double, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(name.uppercased()).studio(11, 500, tracking: 1.32)
                Spacer()
                Text(got).studio(20, 300, tracking: -0.4)
                Text(target).studio(20, 300).opacity(0.55)
            }
            bar(f, theme).padding(.top, 8)
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(got) of \(Self.spoken(target))")
    }

    /* ONE TAP, beside the big button: the meal you usually have about now or yesterday's again, and
       a glass of water (Nutrition); a glass or a bottle (Hydration). Each writes at once, with Undo
       on the toast. */
    private struct Quick { let label: String; let tap: () -> Void }
    private func quick(_ hydra: Bool) -> [Quick] {
        let today = app.day.today, key = "fuel:\(today)"
        let before = app.records[key]
        let undo: () -> Void = { [app] in app.write([(key: key, value: before)]) }
        let water: (Double) -> Quick = { ml in
            Quick(label: "+\(JS.str(ml)) ml") {
                app.write([WaterSheet.add(ml, records: app.records, today: today).write])
                app.showToast("\(JS.str(ml)) ml added.", undo: undo)
            }
        }
        if hydra { return [water(250), water(500)] }
        let m = MealSheet(day: app.day, records: app.records)
        var out = m.usualNow.map { meal in
            Quick(label: "+ " + meal.n) {
                app.write([m.quick([meal], on: today, nowMs: Date().timeIntervalSince1970 * 1000)])
                app.showToast("\(meal.n) added, \(groupedNumber(meal.cal)) cal.", undo: undo)
            }
        }
        if !m.yesterday.isEmpty && m.meals(today).isEmpty {
            out.insert(Quick(label: "+ Yesterday") {
                app.write([m.again(on: today)])
                app.showToast("Yesterday\u{2019}s meals added.", undo: undo)
            }, at: 0)
        }
        // One meal chip, then a glass of water (the same write as Hydration's +250 ml).
        return Array(out.prefix(1)) + [water(250)]
    }

    /// "/ 2,600" or " / 140 g" as VoiceOver should say it after "of": "2,600", "140 g".
    static func spoken(_ target: String) -> String {
        target.replacingOccurrences(of: "/", with: "").trimmingCharacters(in: .whitespaces)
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

/// A one-tap chip beside a black pill: the same height, outlined.
struct QuickChip: View {
    let label: String
    let theme: Theme
    /// Shares the row equally with the others (Add water's four), the words shrinking before "…".
    var fill = false
    let action: () -> Void
    private var maxW: CGFloat? { fill ? .infinity : nil }
    private var pad: CGFloat { fill ? 6 : 16 }
    var body: some View {
        Button(action: action) {
            Text(label).studio(13, 500).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(theme.ink)
                .padding(.horizontal, pad).frame(maxWidth: maxW).frame(height: 42)
                .overlay(Capsule().strokeBorder(theme.ink.opacity(theme.ground != nil ? 1 : 0.6), lineWidth: 1))
                .contentShape(Capsule().inset(by: -4))
        }
        .buttonStyle(.studioPill)
    }
}

extension FuelView {
    /// What a row opens; nil for the rows that only say something (scores, targets).
    func rowAction(_ key: String) -> (() -> Void)? {
        switch key {
        case "more": return { withAnimation(Motion.collapse.animation) { more.toggle() } }
        case "meal", "fromhealth", "fits": return { app.sheet = .meal }
        case "plan", "targets": return { app.sheet = .targets }
        case "weight": return { app.trackPage = "metric:weight" }
        case "water": return { app.sheet = .water }
        case "health": return { app.settingsPath = ["devices", "health"]; app.settingsOpen = true }
        default: return nil
        }
    }
}
