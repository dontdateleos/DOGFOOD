import SwiftUI
import AppCore
import Engine

/* Fuel, one page. The first screen (TabFront.swift): the calories left, Protein, Carbs and Water as three
   tanks that fill, each opening in place to what is left and what would cover it (Water to glasses to
   tap; its plus adds one), and Log. Under it, plain rows (OpenRow.swift), each opening where it is: today's meals
   with one-tap buttons, the week, what would help, your targets and the food list. The numbers and words come from
   AppCore's FuelScreen (PageRows.swift). */
struct FuelView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The row that is open under the first screen (-PMScreen fuelweek, fuelrows).
    @State private var row: String? = FuelView.shotRow
    private static var shotRow: String? { MotionShots.screen == "fuelweek" ? "week" : MotionShots.screen == "fuelrows" ? "today" : nil }
    @AppStorage(FoodWanted.key) private var foodNames = false
    private static let cardHeight: CGFloat = 324

    var body: some View {
        let theme = app.theme.washed(.fuel), on = theme.on(.fuel)
        let s = app.fuelModel(peek: peek)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TabFirst(theme: theme, tab: .fuel, front: s.front, topInset: topInset, opened: app.fuelOpen != nil,
                         actionTap: { app.sheet = .meal }, actionButton: { app.sheet = .meal }) {
                    HStack(alignment: .center, spacing: 12) {
                        DateWords(line: app.day.dateLine, theme: on)
                        // Nutrition is still being worked out: a small flag says so.
                        Text("BETA").studio(10, 500, tracking: 1.2).foregroundStyle(on.ink)
                            .padding(.horizontal, 7).frame(height: 18)
                            .overlay(Capsule().strokeBorder(on.ink, lineWidth: 1))
                            .fixedSize().accessibilityLabel("Beta")
                    }
                } middle: {
                    if let k = app.fuelOpen { opened(k, s, theme).padding(.horizontal, gutter).transition(.opacity) } else { tanks(s, theme).transition(.opacity) }
                }
                rows(s, theme)
                Spacer(minLength: 140)
            }
            .padding(.top, topInset)
        }
        .overlay(alignment: .top) { TabStrip(theme: theme, tab: .fuel, height: topInset) }
        .scrollIndicators(.hidden).contourScroll()
        .openRows(proxy, reduce: reduce)
        // Pull down to read Apple Health now; the models follow the records it writes.
        .refreshable { await NativeBridge.pullRefresh(app) }
        .task {
            guard let to = Self.shotRow ?? (MotionShots.screen == "newfuelrows" ? "today" : nil) else { return }
            try? await Task.sleep(for: .milliseconds(600))
            proxy.scrollTo(OpenRowPlace.id(to), anchor: OpenRowPlace.anchor)
        }
        }
        .background { PageGround(theme: theme, tab: .fuel).ignoresSafeArea() }
    }

    // MARK: the rows

    /// Each row, and what opens under it or where it leads.
    private func rows(_ s: FuelScreen, _ theme: Theme) -> some View {
        let m = MealSheet(day: app.day, records: app.records)
        return VStack(spacing: 0) {
            ForEach(s.pageRows(meals: m, foods: FoodStore.list.foods.count), id: \.key) { r in
                if r.goes {
                    OpenRow(theme: theme, row: r, hint: r.key == "today" ? "Opens Log a meal" : r.key == "weight" ? "Opens your weight" : "Changes them") {
                        switch r.key {
                        case "today": app.sheet = .meal
                        case "weight": app.trackPage = "metric:weight"
                        default: app.sheet = .targets
                        }
                    }
                } else {
                    OpenRow(theme: theme, row: r, open: $row) { inside(r.key, s, m, theme) }
                }
            }
        }
        .padding(.horizontal, gutter + 2).padding(.top, 6).rise(3)
    }

    @ViewBuilder private func inside(_ key: String, _ s: FuelScreen, _ m: MealSheet, _ theme: Theme) -> some View {
        switch key {
        case "today": today(s, m, theme)
        case "week": week(s, theme)
        case "help": help(s, m, theme)
        default: foodBeta(theme)
        }
    }

    /// Protein, carbs and water as three tanks filling, a dot at each one's level, their numbers under them.
    /// A tap opens one; the plus on Water adds a glass.
    private func tanks(_ s: FuelScreen, _ theme: Theme) -> some View {
        let front = s.front
        return VStack(spacing: 20) {
            HStack(spacing: 12) {
                ForEach(s.cards, id: \.key) { c in
                    tank(c, front.numbers.first { $0.key == c.key }?.standing)
                        .overlay(alignment: .top) { if c.key == "water" { glassButton } }
                }
            }
            // Short while there is nothing in them.
            .frame(minHeight: 110, maxHeight: s.cards.contains { $0.fraction > 0 } ? 290 : 130)
            .padding(.horizontal, gutter)
            // The tanks say the numbers to VoiceOver.
            FrontNumbers(numbers: front.numbers, theme: theme, leading: true, gap: 12) { open($0) }.accessibilityHidden(true)
            if !s.cards.contains(where: { $0.fraction > 0 }) { Spacer(minLength: 0) }
        }
    }

    private func open(_ key: String) { withAnimation(Motion.collapse.animation) { app.fuelOpen = key } }

    private func tank(_ c: FuelScreen.Card, _ standing: Standing?) -> some View {
        Button { Haptics.play(.tap); open(c.key) } label: {
            GeometryReader { g in
                FreshTimeline(ms: Motion.sparkDraw.ms) { k in
                    let level: CGFloat = g.size.height * c.fraction * Motion.sparkDraw.curve(k)
                    ZStack(alignment: .bottom) {
                        Color.white.opacity(0.25)
                        LinearGradient(colors: [.white, .white.opacity(0.6)], startPoint: .top, endPoint: .bottom).frame(height: level)
                        // Just under the level, on the white, where all three colours read.
                        if let standing, level > 30 { Circle().fill(standing.level.color).frame(width: 9, height: 9).offset(y: -(level - 20)) }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .background(Color.clear.aboveLines(corner: 26))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(voice(c.spoken, standing?.word))
        .accessibilityHint("Shows what is left")
    }

    /// A glass of water in one tap.
    private var glassButton: some View {
        Button { addWater(250) } label: {
            Text("+").studio(19, 400).foregroundStyle(.white).offset(y: -1)
                .frame(width: 34, height: 34).background(Circle().fill(Theme.onAcid)).tapArea(6)
        }
        .buttonStyle(.studioPill).padding(.top, 6).accessibilityLabel("Add 250 ml of water")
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
                pick(p, m, words: ink, button: app.theme.lit.button, onButton: app.theme.lit.onButton)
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

    /// A food that covers some of what is left: a tap logs it.
    private func pick(_ p: (meal: MealSheet.Meal, grams: String), _ m: MealSheet, words: Color, button: Color, onButton: Color) -> some View {
        Button { log(m, p.meal) } label: {
            HStack(spacing: 10) {
                Text(p.meal.n).studio(15, 500).lineLimit(1)
                Spacer(minLength: 6)
                Text(p.grams).studio(15, 400).opacity(0.8)
                Circle().fill(button).frame(width: 28, height: 28)
                    .overlay(Text("+").studio(17, 400).foregroundStyle(onButton).offset(y: -1))
            }
            .foregroundStyle(words)
            .padding(.leading, 16).padding(.trailing, 10).frame(height: 48)
            .background(Capsule().fill(words.opacity(0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(.studio)
        .accessibilityLabel("\(p.meal.n), \(p.grams)")
        .accessibilityHint("Logs it")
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

    /// Today: what is logged (a tap opens Log a meal, where each can be changed), then one tap for yesterday again
    /// or what you usually have about now.
    private func today(_ s: FuelScreen, _ m: MealSheet, _ theme: Theme) -> some View {
        let ms = m.meals(app.day.today), outside = m.outside(s.caloriesEaten)
        return VStack(alignment: .leading, spacing: 18) {
            if !ms.isEmpty || outside > 0 {
                Button { app.sheet = .meal } label: {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(Array(ms.enumerated()), id: \.offset) { _, x in mealRow(x.n, Self.mealLine(x, app.day), x.cal, theme) }
                        if outside > 0 { mealRow("From Apple Health", "", outside, theme) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens Log a meal")
            }
            ChipFlow {
                ForEach(Array(m.oneTap.enumerated()), id: \.offset) { _, a in
                    QuickChip(label: a.label, theme: theme) { add(a, m) }.accessibilityLabel(a.spoken)
                }
                QuickChip(label: "Log a meal", theme: theme) { app.sheet = .meal }
            }
        }
        .foregroundStyle(theme.ink)
    }
    private func mealRow(_ name: String, _ line: String, _ cal: Double, _ theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).studio(15, 500).lineLimit(2).multilineTextAlignment(.leading)
                if !line.isEmpty { Text(line).studio(12, 500).foregroundStyle(theme.dim).lineLimit(2).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 8)
            Text("\(groupedNumber(cal)) cal").studio(15, 400)
        }
    }
    private func add(_ a: MealSheet.Again, _ m: MealSheet) {
        switch a.what {
        case .yesterday: logYesterday(m)
        case .meal(let x): log(m, x)
        }
    }

    /// What would help: what today's session asks for, and what is left of the protein with two foods that cover it.
    private func help(_ s: FuelScreen, _ m: MealSheet, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(Array(s.tips.enumerated()), id: \.offset) { _, t in
                VStack(alignment: .leading, spacing: 5) {
                    Text(t.label).studio(13, 500).foregroundStyle(theme.dim)
                    Text(t.text).studio(15, 500).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if s.caloriesEaten > 0, let left = s.proteinLeft {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(groupedNumber(left)) g protein to go").studio(13, 500).foregroundStyle(theme.dim)
                    ForEach(Array(FuelScreen.picks("protein", usual: m.usual).enumerated()), id: \.offset) { _, p in
                        pick(p, m, words: theme.ink, button: theme.pill, onButton: theme.pillWords)
                    }
                }
            }
        }
        .foregroundStyle(theme.ink)
    }

    /// "07:10 · 22 g protein, 31 g carbs".
    static func mealLine(_ x: MealSheet.Meal, _ day: AppDay) -> String {
        let macros: [String] = [x.p.map { "\(JS.str(JS.round($0))) g protein" }, x.c.map { "\(JS.str(JS.round($0))) g carbs" }].compactMap { $0 }
        return ([x.t.map(day.clock)] + [macros.isEmpty ? nil : macros.joined(separator: ", ")]).compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    // MARK: week

    /// The last seven days: its line, then a bar a day for each measure with something in it, the one the
    /// line is about first. A tap on a day opens it.
    private func week(_ s: FuelScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.weekSay.line).studio(14, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            ForEach(s.weekShown, id: \.title) { b in
                weekDays(b, s, theme)
                if b.title == "Calories", let avg = s.weekAverage {
                    Text(avg).studio(13, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                }
            }
        }
        .foregroundStyle(theme.ink)
    }

    private func weekDays(_ b: FuelScreen.Bars, _ s: FuelScreen, _ theme: Theme) -> some View {
        let water = b.title == "Water"
        let aim: String = water ? toFixed(b.target, 1) + " L" : groupedNumber(b.target) + (b.title == "Protein" ? " g" : "")
        let bars: [DayBars.Bar] = b.values.indices.map { i in
            DayBars.Bar(label: b.labels[i], value: b.values[i], text: b.text[i], hit: s.weekHit(b, i), today: i == b.values.count - 1,
                        open: { if let d = s.weekDate(i) { app.sheet = water ? .waterOn(d) : .mealOn(d) } })
        }
        return DayBars(theme: theme, title: b.title, note: aim + " a day", bars: bars, full: b.target)
    }

    // MARK: one tap

    /// Writes to today's food, and gives back the Undo for just that.
    private func add(_ w: RecordWrite) -> () -> Void {
        let before = app.records[w.key]
        app.write([w])
        return { [app] in app.write([FuelUndo.write(w.key, was: before, wrote: w.value, now: app.records[w.key])]) }
    }
    /// A glass: written at once, with Undo on the toast.
    private func addWater(_ ml: Double) {
        Haptics.play(.tap)
        let undo = add(WaterSheet.add(ml, records: app.records, today: app.day.today).write)
        app.showToast("\(JS.str(ml)) ml added", undo: undo)
    }
    /// One of your meals: logged now, its name on the toast with Undo.
    private func log(_ m: MealSheet, _ meal: MealSheet.Meal) {
        Haptics.play(.tap)
        let undo = add(m.quick([meal], on: app.day.today, nowMs: Date().timeIntervalSince1970 * 1000))
        app.showToast(meal.n, undo: undo)
    }
    private func logYesterday(_ m: MealSheet) {
        let undo = add(m.again(on: app.day.today))
        app.showToast("Yesterday\u{2019}s meals", undo: undo)
    }

    /// Food list, beta, opened: what the list is, and the switch that sends the names of foods it
    /// lacks (off by default; AppCore FoodWanted, the same switch as in Settings).
    private func foodBeta(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Log meal finds everyday foods as you type. When you type one it doesn\u{2019}t have, you can let the app send us that food\u{2019}s name so we can add it. Only the name goes: no account, amount, day or time.")
                .studio(13, 400).foregroundStyle(theme.ink).opacity(0.8).fixedSize(horizontal: false, vertical: true)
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
