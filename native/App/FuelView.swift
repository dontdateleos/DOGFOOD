import SwiftUI
import AppCore
import Engine

/* Fuel, one page: calories on the band with Log meal and a glass of water; Protein, Carbs and Water
   as three cards that fill, each opening in place to what is left and what would cover it (Water to
   glasses to tap); then today's meals, the tips for before and after the session, and two rows.
   Week is one sentence and the bars it is about. The numbers come from AppCore's FuelScreen. */
struct FuelView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    /// -PMScreen fuelweek: the week.
    @State private var week = MotionShots.screen == "fuelweek"
    // Food search is new: the row at the foot opens what it is and the switch that helps it grow.
    @State private var beta = false
    @AppStorage(FoodWanted.key) private var foodNames = false
    private static let cardHeight: CGFloat = 324

    var body: some View {
        let theme = app.theme, on = theme.on(.fuel)
        let s = app.fuelModel(peek: peek)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(theme: on, tab: .fuel) {
                        HStack(alignment: .center, spacing: 12) {
                            DateWords(line: app.day.dateLine, theme: on)
                            // Nutrition is still being worked out: a small flag says so.
                            Text("BETA").studio(10, 500, tracking: 1.2).foregroundStyle(on.ink)
                                .padding(.horizontal, 7).frame(height: 18)
                                .overlay(Capsule().strokeBorder(on.ink, lineWidth: 1))
                                .fixedSize().accessibilityLabel("Beta")
                        }
                    }
                    hero(s, on).rise(1)
                }
                .tabTop(theme, .fuel, inset: topInset)
                if week { weekPage(s, theme) } else { dayPage(s, theme) }
                Spacer(minLength: 140)
            }
            .padding(.top, topInset)
        }
        .scrollIndicators(.hidden).contourScroll()
        // Pull down to read Apple Health now; the models follow the records it writes.
        .refreshable { await NativeBridge.pullRefresh(app) }
        .background(theme.paper)
    }

    // MARK: today

    @ViewBuilder private func dayPage(_ s: FuelScreen, _ theme: Theme) -> some View {
        // Your own target under the safe floor: the warning under it.
        if let w = s.floorNote {
            Text(w).studio(13, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                .calloutRule(theme).padding(.horizontal, gutter).padding(.top, BandMetrics.gap - 16)
        }
        Group {
            if let k = app.fuelOpen { opened(k, s, theme).transition(.opacity) }
            else { HStack(spacing: 11) { ForEach(s.cards, id: \.key) { fillCard($0, theme) } }.transition(.opacity) }
        }
        .frame(height: Self.cardHeight)
        .padding(.horizontal, gutter).padding(.top, s.floorNote != nil ? 18 : BandMetrics.gap - 16).rise(2)
        mealsCard(theme).padding(.horizontal, gutter).padding(.top, 11).rise(3)
        if !s.tips.isEmpty {
            HStack(alignment: .top, spacing: 11) {
                ForEach(Array(s.tips.enumerated()), id: \.offset) { _, t in
                    VStack(alignment: .leading, spacing: 9) {
                        Text(t.label.uppercased()).studio(11, 500, tracking: 0.99)
                        Text(t.text).studio(14, 400).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(theme.ink)
                    .padding(16).frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                    .modifier(TileGround(theme: theme))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 11).rise(3)
        }
        VStack(spacing: 0) {
            // No weight yet: the target is an average person's, so say so first.
            if s.targets.weight == nil && !s.targets.calOwn {
                plainRow("Add your weight", "For a target that is yours", theme) { app.trackPage = "metric:weight" }
            }
            plainRow("Your targets", s.targets.dayLabel.isEmpty ? s.targetsSub(hydration: false) : s.targets.dayLabel, theme) { app.sheet = .targets }
            if !FoodStore.list.foods.isEmpty {
                plainRow("Food list, beta", "\(groupedNumber(Double(FoodStore.list.foods.count))) foods", theme) { withAnimation(Motion.collapse.animation) { beta.toggle() } }
                if beta { foodBeta(theme) }
            }
        }
        .padding(.horizontal, gutter).padding(.top, 14).rise(4)
    }

    /// One of the three: its figure at the top, and the accent rising from the foot as it fills.
    private func fillCard(_ c: FuelScreen.Card, _ theme: Theme) -> some View {
        Button { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { app.fuelOpen = c.key } } label: {
            // The words twice, the second on the colour and seen only where it has risen: each line
            // is in the ink of what is behind it, however full the card.
            fillWords(c).foregroundStyle(theme.ink)
                .overlay {
                    FreshTimeline(ms: Motion.sparkDraw.ms) { k in
                        fillWords(c).foregroundStyle(Tab.fuel.onPop).background(Tab.fuel.pop)
                            .mask(alignment: .bottom) {
                                Rectangle().frame(height: Self.cardHeight * c.fraction * Motion.sparkDraw.curve(k))
                            }
                    }
                }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .modifier(TileGround(theme: theme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(c.spoken)
        .accessibilityHint("Shows what is left")
    }

    private func fillWords(_ c: FuelScreen.Card) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(c.label.uppercased()).studio(11, 500, tracking: 0.99)
            Text(c.figure).studio(33, 300, tracking: -1.6).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 14)
            Text(c.of).studio(12, 500).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.top, 18)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: Self.cardHeight)
    }

    /// A card opened in place: what is left, then what would cover it (Water: glasses to tap).
    private func opened(_ key: String, _ s: FuelScreen, _ theme: Theme) -> some View {
        let o = s.open(key), ink = theme.lit.words
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(o.label.uppercased()).studio(11, 500, tracking: 0.99).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { withAnimation(Motion.collapse.animation) { app.fuelOpen = nil } } label: {
                    Text("BACK").studio(11, 500, tracking: 0.99).underline().tapArea(16)
                }
                .buttonStyle(.studio).accessibilityLabel("Back")
            }
            Text(o.headline).studio(46, 300, tracking: -2.2).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8).padding(.leading, -2)
            if key == "water" { glasses(s, o.line, ink) } else { covers(key, o.line, ink) }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: Self.cardHeight, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.lit.ground).aboveLines(corner: 22))
    }

    /// Protein or Carbs opened: two of your meals that would cover most of it, a tap logs one; Log a meal.
    @ViewBuilder private func covers(_ key: String, _ line: String, _ ink: Color) -> some View {
        let m = MealSheet(day: app.day, records: app.records)
        Text(line).studio(13.5, 500).opacity(0.85).padding(.top, 2)
        VStack(spacing: 8) {
            ForEach(Array(FuelScreen.picks(key, usual: m.usual).enumerated()), id: \.offset) { _, p in
                Button { log(m, p.meal) } label: {
                    HStack(spacing: 10) {
                        Text(p.meal.n).studio(15, 500).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(p.grams).studio(15, 400).opacity(0.8)
                        Circle().fill(app.theme.lit.button).frame(width: 28, height: 28)
                            .overlay(Text("+").studio(17, 400).foregroundStyle(app.theme.lit.onButton).offset(y: -1))
                    }
                    .padding(.leading, 16).padding(.trailing, 10).frame(height: 48)
                    .background(Capsule().fill(ink.opacity(0.08)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.studio)
                .accessibilityLabel("\(p.meal.n), \(p.grams)")
                .accessibilityHint("Logs it")
            }
        }
        .padding(.top, 14)
        Spacer(minLength: 0)
        Button { app.sheet = .meal } label: {
            Text("LOG A MEAL").studio(11, 500, tracking: 1.2).foregroundStyle(app.theme.lit.onButton)
                .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(app.theme.lit.button)).tapArea(5)
        }
        .buttonStyle(.studioPill).accessibilityLabel("Log a meal")
    }

    /// Water opened: the day's target as glasses of 250 ml; a tap on any adds one.
    @ViewBuilder private func glasses(_ s: FuelScreen, _ line: String, _ ink: Color) -> some View {
        let g = s.glasses
        VStack(spacing: 6) {
            ForEach(0..<(g.count / 5), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { col in
                        let i = row * 5 + col
                        let part: Double = i < g.full ? 1 : i == g.full ? g.part : 0
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ink.opacity(0.08))
                            .overlay(alignment: .bottom) { GeometryReader { r in ink.frame(height: r.size.height * part).frame(maxHeight: .infinity, alignment: .bottom) } }
                            .overlay { if i == g.full { Text("+").studio(17, 400).foregroundStyle(ink).offset(y: part > 0.4 ? -12 : 0) } }
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .padding(.top, 10)
        .contentShape(Rectangle())
        .onTapGesture { addWater(250) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.full) of \(g.count) glasses")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Adds a glass, 250 ml")
        HStack {
            Text(line).studio(12.5, 500).opacity(0.85)
            Spacer()
            Button { app.sheet = .water } label: { Text("Other amount").studio(12.5, 500).underline().tapArea(14) }.buttonStyle(.studio)
        }
        .padding(.top, 12)
    }

    /// Today's meals in a card; a tap opens Log a meal, where each can be changed.
    private func mealsCard(_ theme: Theme) -> some View {
        let m = MealSheet(day: app.day, records: app.records)
        let ms = m.meals(app.day.today)
        // One more tap: what you usually have about now, else yesterday again on an empty day.
        let usual: MealSheet.Meal? = m.usualNow.first
        let againWords: String? = usual.map { "Add " + $0.n } ?? (ms.isEmpty && !m.yesterday.isEmpty ? "Same as yesterday" : nil)
        return VStack(alignment: .leading, spacing: 0) {
            Button { app.sheet = .meal } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("TODAY\u{2019}S MEALS").studio(11, 500, tracking: 0.99)
                        Spacer()
                        if !ms.isEmpty { Text("\(groupedNumber(ms.reduce(0) { $0 + $1.cal })) CAL").studio(11, 500, tracking: 0.99) }
                    }
                    Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1).padding(.top, 12)
                    if ms.isEmpty { Text("Nothing logged yet.").studio(14, 400).foregroundStyle(theme.dim).padding(.top, 13) }
                    ForEach(Array(ms.enumerated()), id: \.offset) { _, x in
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(x.n).studio(15, 500).lineLimit(1)
                                Text(Self.mealLine(x, app.day)).studio(12, 500).foregroundStyle(theme.dim).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Text("\(groupedNumber(x.cal)) cal").studio(15, 400)
                        }
                        .padding(.top, 12)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens Log a meal")
            if let againWords {
                Button { if let usual { log(m, usual) } else { logYesterday(m) } } label: { Text(againWords).studio(13, 500).underline().tapArea(12) }
                    .buttonStyle(.studio).padding(.top, 13)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TileGround(theme: theme))
    }

    /// "07:10 · 22 g protein, 31 g carbs".
    static func mealLine(_ x: MealSheet.Meal, _ day: AppDay) -> String {
        let macros: [String] = [x.p.map { "\(JS.str(JS.round($0))) g protein" }, x.c.map { "\(JS.str(JS.round($0))) g carbs" }].compactMap { $0 }
        return ([x.t.map(day.clock)] + [macros.isEmpty ? nil : macros.joined(separator: ", ")]).compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    /// A plain row: its name, what it stands at, and an arrow.
    private func plainRow(_ title: String, _ value: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(title).studio(15, 500)
                    Spacer(minLength: 8)
                    Text(value + " \u{203A}").studio(14, 400).foregroundStyle(theme.dim).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 6).foregroundStyle(theme.ink).frame(minHeight: 50)
                Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(voice(title, value))
    }

    // MARK: week

    /// The week in one sentence, on a lit card, then the bars it is about and the others.
    @ViewBuilder private func weekPage(_ s: FuelScreen, _ theme: Theme) -> some View {
        let say = s.weekSay, ink = theme.lit.words
        VStack(alignment: .leading, spacing: 0) {
            Text("THIS WEEK").studio(11, 500, tracking: 0.99)
            Text(say.title).studio(34, 300, tracking: -1.4).lineSpacing(-2).fixedSize(horizontal: false, vertical: true).padding(.top, 12).padding(.leading, -1)
            Text(say.line).studio(13.5, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.lit.ground).aboveLines(corner: 22))
        .accessibilityElement(children: .combine)
        .padding(.horizontal, gutter).padding(.top, BandMetrics.gap - 16).rise(2)
        let all = s.weekBars
        let first = all.filter { $0.title.lowercased() == say.measure }, rest = all.filter { $0.title.lowercased() != say.measure }
        VStack(spacing: 11) {
            ForEach(first + rest, id: \.title) { b in weekCard(b, s, theme) }
        }
        .padding(.horizontal, gutter).padding(.top, 11).rise(3)
    }

    /// A measure's seven days in a card: a bar a day (the accent where the day reached its target),
    /// today last; a tap on a day opens it.
    private func weekCard(_ b: FuelScreen.Bars, _ s: FuelScreen, _ theme: Theme) -> some View {
        let top = max(b.values.max() ?? 0, b.target, 1), water = b.title == "Water"
        let aim: String = water ? toFixed(b.target, 1) + " L" : groupedNumber(b.target) + (b.title == "Protein" ? " g" : " cal")
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(b.title.uppercased()).studio(11, 500, tracking: 0.99)
                Spacer(minLength: 8)
                Text((aim + " a day").uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.dim)
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(b.values.enumerated()), id: \.offset) { i, v in
                    let today = i == b.values.count - 1
                    Button { if let d = s.weekDate(i) { app.sheet = water ? .waterOn(d) : .mealOn(d) } } label: {
                        VStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(v <= 0 ? theme.ink.opacity(0.14) : s.weekHit(b, i) ? Tab.fuel.pop : theme.ink)
                                .frame(height: v <= 0 ? 3 : max(6, 64 * v / top))
                                .frame(height: 64, alignment: .bottom)
                            Text(String(b.labels[i].prefix(1))).studio(11, 500).foregroundStyle(today ? theme.ink : theme.dim)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(voice(b.labels[i], b.text[i].isEmpty ? "nothing logged" : b.text[i]))
                }
            }
            .padding(.top, 16)
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)
        .modifier(TileGround(theme: theme))
    }

    // MARK: the band

    /// Calories on the band: the figure over the day's target, what is left, then Log meal and a glass
    /// of water. Week: the days' average, the same way.
    private func hero(_ s: FuelScreen, _ theme: Theme) -> some View {
        let h = week ? s.weekHero(hydration: false) : s.dayHero(hydration: false)
        return BandHero(theme: theme, label: h.label, figure: h.figure, beside: h.beside, week: $week, line: h.line,
                        spoken: Self.figureSpoken(label: h.label, big: h.figure, of: h.beside, sub: nil)) {
            PillButton(title: "Log meal", theme: theme) { app.sheet = .meal }.fixedSize().layoutPriority(1)
            QuickChip(label: "+250 ml", theme: theme) { addWater(250) }
        }
    }

    // MARK: one tap

    private var undoToday: () -> Void {
        let key = "fuel:\(app.day.today)", before = app.records[key]
        return { [app] in app.write([(key: key, value: before)]) }
    }
    /// A glass: written at once, with Undo on the toast.
    private func addWater(_ ml: Double) {
        let undo = undoToday
        Haptics.play(.tap)
        app.write([WaterSheet.add(ml, records: app.records, today: app.day.today).write])
        app.showToast("\(JS.str(ml)) ml added", undo: undo)
    }
    /// One of your meals: logged now, its name on the toast with Undo.
    private func log(_ m: MealSheet, _ meal: MealSheet.Meal) {
        let undo = undoToday
        Haptics.play(.tap)
        app.write([m.quick([meal], on: app.day.today, nowMs: Date().timeIntervalSince1970 * 1000)])
        app.showToast(meal.n, undo: undo)
    }
    private func logYesterday(_ m: MealSheet) {
        let undo = undoToday
        app.write([m.again(on: app.day.today)])
        app.showToast("Yesterday\u{2019}s meals", undo: undo)
    }

    /// FOOD LIST, BETA, opened: what the list is, and the switch that sends the names of foods it
    /// lacks (off by default; AppCore FoodWanted, the same switch as in Settings).
    private func foodBeta(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Log meal finds everyday foods as you type. When you type one it doesn\u{2019}t have, you can let the app send us that food\u{2019}s name so we can add it. Only the name goes: no account, amount, day or time.")
                .studio(13, 400).foregroundStyle(theme.ink).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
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

    static func figureSpoken(label: String, big: String, of: String?, sub: String?) -> String {
        var s: String = label + ", " + big
        if let of { s += " of " + spoken(of) }
        if let sub { s += ". " + sub }
        return s
    }

    /// "/ 2,600" or " / 140 g" as VoiceOver should say it after "of": "2,600", "140 g".
    static func spoken(_ target: String) -> String {
        target.replacingOccurrences(of: "/", with: "").trimmingCharacters(in: .whitespaces)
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
