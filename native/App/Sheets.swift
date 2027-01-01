import SwiftUI
import AppCore
import Engine
import StoreCore

/* The sheets behind the big buttons, in the old app's Studio look: the short sheet from the bottom
   (Add water, Log a meal: paper, round top corners, a small title in capitals and a round close
   button), and the whole pages in Recover's colour (today's Charge, why it is what it is; This morning: the
   check-in). What they show and write comes from AppCore (WaterSheet, MealSheet, ChargeWhy,
   MorningCheckIn). */
enum AppSheet: Equatable { case meal, water, targets, mealOn(String), waterOn(String), why, checkin(editNight: Bool), night(String), howTo(String), flight, planWeek }

struct SheetHost: View {
    @Environment(AppModel.self) private var app
    let sheet: AppSheet

    var body: some View {
        let theme = app.theme
        ZStack(alignment: .bottom) {
            // The scrim is RootView's (SheetScrim), so it fades while the panel springs.
            Color.clear
            switch sheet {
            case .water: BottomSheet(title: "Add water", theme: theme) { WaterSheetView() }
            case .meal: BottomSheet(title: "Log a meal", theme: theme, tall: true) { MealSheetView() }
            // A day tapped in Fuel's Week.
            case .mealOn(let d): BottomSheet(title: MealSheet.dayTitle(d, today: app.day.today), theme: theme, tall: true) { MealSheetView(opened: d) }
            case .waterOn(let d): BottomSheet(title: "Water \u{00B7} " + MealSheet.dayTitle(d, today: app.day.today), theme: theme) { WaterSheetView(on: d) }
            case .targets: BottomSheet(title: "Your targets", theme: theme, tall: true) { TargetsSheetView() }
            case .planWeek: BottomSheet(title: "Plan my week", theme: theme, tall: true) { PlanWeekSheetView() }
            case .why: ChargeWhyView()
            // Recover › Sleep › Flying soon? (FlightViews.swift).
            case .flight: BottomSheet(title: "Flying soon?", theme: theme, tall: true) { FlightSheetView() }
            case .checkin(let edit): CheckInView(editNight: edit)
            case .night(let d): CheckInView(editNight: true, date: d)
            case .howTo(let name): HowToSheet(name: name, swappable: true) { app.sheet = nil }
            }
        }
        // Paper under the panel, so the spring's overshoot never lifts it clear of the bottom edge.
        .background(alignment: .bottom) { theme.paper.frame(height: 64).offset(y: 64).ignoresSafeArea() }
    }
}

/// Brings a part of a tall sheet to its top, by id.
private struct SheetScrollKey: EnvironmentKey { static let defaultValue: @MainActor (String) -> Void = { _ in } }
extension EnvironmentValues {
    var sheetScroll: @MainActor (String) -> Void { get { self[SheetScrollKey.self] } set { self[SheetScrollKey.self] = newValue } }
}

/// Paper from the bottom, round top corners, the title in capitals and a round close button.
struct BottomSheet<Content: View>: View {
    @Environment(AppModel.self) private var app
    let title: String
    let theme: Theme
    var tall = false
    /// Space under the content.
    var bottom: CGFloat = 37
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).sheetTitleRise()
                Spacer()
                CloseButton(theme: theme) { app.sheet = nil }
            }
            .padding(.top, 16).padding(.horizontal, gutter)
            if tall {
                ScrollViewReader { proxy in
                    ScrollView {
                        content().padding(.horizontal, gutter).padding(.bottom, 40)
                            .environment(\.sheetScroll) { id in withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: .top) } }
                    }
                    .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                }
            } else {
                content().padding(.horizontal, gutter).padding(.bottom, bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: tall ? 704.5 : nil, alignment: .top)
        .background(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30).fill(theme.paper).ignoresSafeArea(edges: .bottom))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30).stroke(theme.ink.opacity(0.12), lineWidth: 1).ignoresSafeArea(edges: .bottom))
    }
}

/// The sheets' close button: the shared round button with a cross.
struct CloseButton: View {
    let theme: Theme
    let action: () -> Void
    var body: some View { RoundIconButton(kind: .close, theme: theme, action: action) }
}

struct CrossMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        return p
    }
}

struct StarShape: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        let pts: [(Double, Double)] = [(12, 3.5), (14.6, 8.8), (20.5, 9.7), (16.2, 13.8), (17.2, 19.6), (12, 16.9), (6.8, 19.6), (7.8, 13.8), (3.5, 9.7), (9.4, 8.8)]
        var p = Path()
        for (i, q) in pts.enumerated() {
            let c = CGPoint(x: r.minX + q.0 * s, y: r.minY + q.1 * s)
            if i == 0 { p.move(to: c) } else { p.addLine(to: c) }
        }
        p.closeSubpath()
        return p
    }
}

// MARK: Add water

struct WaterSheetView: View {
    @Environment(AppModel.self) private var app
    /// The day (nil: today).
    var on: String? = nil
    var body: some View {
        let theme = app.theme, day = on ?? app.day.today
        let water = app.records.object("fuel:\(day)")?.number("water") ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(day == app.day.today ? WaterSheet.today(Pillars(day: app.day, records: app.records, content: app.content)) : toFixed(water / 1000, 2) + " L added here").studio(15, 500).foregroundStyle(theme.ink).padding(.top, 11)
            HStack(spacing: 8) {
                ForEach(WaterSheet.picks, id: \.self) { a in
                    QuickChip(label: Self.label(a), theme: theme, fill: true) {
                        let r = WaterSheet.add(a, records: app.records, today: day)
                        app.write([r.write])
                    }
                }
            }
            .padding(.top, 12)
        }
    }

    /// "+250 ml", or "−250 ml" to take some off.
    static func label(_ a: Double) -> String {
        let sign = a < 0 ? "\u{2212}" : "+"
        return sign + JS.str(abs(a)) + " ml"
    }
}

// MARK: Log a meal

struct MealSheetView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.sheetScroll) private var scrollTo
    /// Opened on a day from Week: its meals come first, and new ones go on it.
    var opened: String? = nil
    @State private var typed = ["mealtype": "2 eggs, toast, 250 g chicken, dragon stew", "mealmatch": "2 eggs, toast, chick"][MotionShots.screen ?? ""] ?? ""
    @State private var scan = MotionShots.screen == "mealscan"
    @State private var name = ""
    @State private var cal = ""
    @State private var pro = ""
    @State private var carb = ""
    @State private var fat = ""
    @State private var more = false
    @State private var dayPick: String? = nil
    @State private var editIdx: Int? = nil
    @State private var msg: String? = nil
    /// The numbers typed by hand, opened from the link (or to change a logged meal).
    @State private var hand = false
    /// Half, one or double, for each usual meal's card.
    @State private var mults: [String: Double] = [:]
    /// The size picked for each food the typed line did not know.
    @State private var sized: [String: Double] = [:]
    /// Foods taken from the suggestions under the typing box.
    @State private var adds: [MealSheet.Meal] = []
    /// More or less of one line, by what was typed (FoodLine.takenKey for a food taken from the suggestions).
    @State private var amounts: [String: Double] = [:]
    // Food search (AppCore FoodList): the food picked, which of its serves, how many, and the foods
    // already added to this meal.
    @State private var picked: Food? = nil
    @State private var serve = 0
    @State private var count = 1.0
    @State private var parts: [MealSheet.Meal] = []

    var body: some View {
        let theme = app.theme
        let m = MealSheet(day: app.day, records: app.records)
        let day = dayPick ?? opened ?? app.day.today
        let ms = m.meals(day)
        let typing = !typed.trimmingCharacters(in: .whitespaces).isEmpty || !adds.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            if opened != nil { loggedList(m, day, ms, theme) }
            if scan {
                BarcodeScan(theme: theme, add: { quick(m, [$0]) }, byHand: { name = $0; scan = false; hand = true; scrollTo("mealForm") }, close: { scan = false })
            } else if editIdx == nil {
                if !typing { usuals(m, theme) }
                typeBox(typing, theme)
                if typing { matches(m, theme); soFar(m, theme) }
                else if !m.yesterday.isEmpty {
                    Button { put(m.again(on: day), "Yesterday\u{2019}s meals") } label: {
                        Text("Same as yesterday, " + groupedNumber(m.yesterday.reduce(0) { $0 + $1.cal }) + " cal").studio(13, 500).foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 46).overlay(Capsule().strokeBorder(theme.ink.opacity(0.6), lineWidth: 1)).contentShape(Capsule())
                    }
                    .buttonStyle(.studioPill).padding(.top, 11)
                }
            }
            if let h = m.healthLine(day) { Text(h).studio(13, 400).foregroundStyle(theme.dim).padding(.top, 14) }
            if hand || editIdx != nil { numbers(m, day, theme) }
            else if !scan {
                Button { hand = true; scrollTo("mealForm") } label: { Text("Know the numbers? Type them in.").studio(13, 500).underline().foregroundStyle(theme.ink).tapArea(12) }
                    .buttonStyle(.studio).padding(.top, 16)
            }
            if opened == nil { loggedList(m, day, ms, theme) }
        }
        .onAppear {
            // For the screenshots: something typed in the form, or a food picked.
            if FoodStore.shot == "mealfood" { hand = true; name = "chicken" }
            if FoodStore.shot == "mealpick", let f = FoodStore.list.search("flat white").first { hand = true; pick(f) }
        }
    }

    /// Your usual meals as cards to swipe: what you have about now first, then the saved and the recent.
    /// Half, One or Double, then Log it.
    @ViewBuilder private func usuals(_ m: MealSheet, _ theme: Theme) -> some View {
        let now = m.usualNow
        let rest = (m.saved + m.recent).filter { r in !now.contains { $0.favKey == r.favKey } }
        let all = Array((now + rest).prefix(6))
        if !all.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 11) {
                    ForEach(Array(all.enumerated()), id: \.offset) { i, u in
                        usualCard(m, u, label: i < now.count ? "Your usual " + m.defaultName.lowercased() : "Also", lead: i == 0, theme)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, gutter)
            }
            .scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
            .padding(.horizontal, -gutter).padding(.top, 14)
            Text("SOMETHING ELSE").studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).padding(.top, 22)
        }
    }

    private func usualCard(_ m: MealSheet, _ u: MealSheet.Meal, label: String, lead: Bool, _ theme: Theme) -> some View {
        let ink: Color = lead ? theme.lit.words : theme.ink
        let l = theme.lit
        let k = mults[u.favKey] ?? 1
        return VStack(alignment: .leading, spacing: 0) {
            Text(label.uppercased()).studio(11, 500, tracking: 0.99)
            Text(u.n).studio(34, 300, tracking: -1.4).lineLimit(2).minimumScaleFactor(0.6).lineSpacing(-3)
                .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading).padding(.top, 12).padding(.leading, -1)
            Text(Self.scaled(u, k).macros).studio(13, 500).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 6)
            Spacer(minLength: 12)
            Text("How much?").studio(12, 500).opacity(0.75)
            HStack(spacing: 6) {
                ForEach([(0.5, "Half"), (1.0, "One"), (2.0, "Double")], id: \.0) { v, t in
                    Button { mults[u.favKey] = v } label: {
                        Text(t).studio(13, 500).foregroundStyle(k == v ? (lead ? l.onButton : theme.paper) : ink)
                            .frame(maxWidth: .infinity).frame(height: 34)
                            .background(Capsule().fill(k == v ? (lead ? l.button : ink) : .clear))
                            .overlay(Capsule().strokeBorder(ink.opacity(k == v ? 1 : 0.7), lineWidth: 1)).contentShape(Capsule())
                    }
                    .buttonStyle(.studio)
                    .accessibilityAddTraits(k == v ? .isSelected : [])
                }
            }
            .padding(.top, 8)
            Button { quick(m, [Self.scaled(u, k)]) } label: {
                Text("LOG IT").studio(11, 500, tracking: 1.2).foregroundStyle(lead ? l.onButton : theme.paper)
                    .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(lead ? l.button : ink)).tapArea(5)
            }
            .buttonStyle(.studioPill).padding(.top, 12)
            .accessibilityLabel("Log \(u.n)")
        }
        .foregroundStyle(ink)
        .padding(18).frame(width: 276, alignment: .topLeading).frame(minHeight: 292, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(lead ? l.ground : theme.card(lead: false).ground))
    }

    /// A usual meal at half or double: its name says so, its numbers follow.
    static func scaled(_ u: MealSheet.Meal, _ k: Double) -> MealSheet.Meal {
        guard k != 1 else { return u }
        func x(_ v: Double?) -> Double? { v.map { JS.round($0 * k) } }
        return MealSheet.Meal(n: MealSheet.foodName(u.n, k), cal: JS.round(u.cal * k), p: x(u.p), c: x(u.c), f: x(u.f))
    }

    /// The typing box: a meal written like a note. Scan sits in it until something is typed.
    private func typeBox(_ typing: Bool, _ theme: Theme) -> some View {
        HStack(alignment: .center, spacing: 10) {
            TextField("", text: $typed, prompt: Text("Type it: 2 eggs, toast").foregroundColor(theme.ink.opacity(0.45)), axis: .vertical)
                .font(Inter.font(typing ? 24 : 17, typing ? 300 : 400)).foregroundStyle(theme.ink).lineLimit(1...4)
                .autocorrectionDisabled().accessibilityLabel("Type a meal")
            if !typing {
                Button { scan = true } label: {
                    Text("SCAN").studio(11, 500, tracking: 1.2).foregroundStyle(theme.paper)
                        .padding(.horizontal, 16).frame(height: 36).background(Capsule().fill(theme.ink)).tapArea(4)
                }
                .buttonStyle(.studioPill).accessibilityLabel("Scan a barcode")
            }
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10).frame(minHeight: 56)
        .modifier(TileGround(theme: theme))
        .padding(.top, 11)
    }

    /// What is typed so far, added up: each food it read, the foods picked from the list, and a size to
    /// pick for each one it does not know; then one button for all of it.
    @ViewBuilder private func soFar(_ m: MealSheet, _ theme: Theme) -> some View {
        let plain = FoodLine(typed, own: m.known, list: FoodStore.list), ink = theme.lit.words
        let read = plain.scaled(amounts)
        let taken = adds.enumerated().map { FoodLine.scaled($0.element, amounts[FoodLine.takenKey($0.offset)] ?? 1) }
        let meals = read.meals(parts: taken, sized: sized)
        let cal = meals.reduce(0) { $0 + $1.cal }, pro = meals.reduce(0) { $0 + ($1.p ?? 0) }
        // Still being typed, with foods offered above it: new only if it is none of those.
        let offered = read.items.last.flatMap { $0.name == nil && !FoodStore.list.search(Self.lastPart(typed), limit: 1).isEmpty ? $0.typed : nil }
        ForEach(read.unknown, id: \.typed) { u in
            VStack(alignment: .leading, spacing: 0) {
                Text(u.typed == offered ? "NOT ONE OF THESE?" : "NEW TO THE APP").studio(11, 500, tracking: 0.99)
                Text(FoodLine.title(u.typed)).studio(26, 300, tracking: -0.8).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8)
                Text("How big was it?").studio(12, 500).foregroundStyle(theme.dim).padding(.top, 10)
                HStack(spacing: 6) {
                    ForEach(FoodLine.howBig, id: \.label) { s in
                        let on = (sized[u.typed] ?? FoodLine.howBig[1].cal) == s.cal
                        Button { sized[u.typed] = s.cal } label: {
                            VStack(spacing: 2) {
                                Text(s.label).studio(14, 500)
                                Text("~\(groupedNumber(s.cal)) cal").studio(11.5, 400).opacity(0.8)
                            }
                            .foregroundStyle(on ? Tab.fuel.onPop : theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Tab.fuel.pop : theme.ink.opacity(0.06)))
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel("\(s.label), about \(groupedNumber(s.cal)) calories")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.top, 8)
            }
            .foregroundStyle(theme.ink)
            .padding(18).modifier(TileGround(theme: theme)).padding(.top, 11)
        }
        if !meals.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(read.unknown.isEmpty ? "SO FAR" : "THAT\u{2019}S ABOUT").studio(11, 500, tracking: 0.99)
                    Spacer()
                    if pro > 0 { Text("\(JS.str(JS.round(pro))) G PROTEIN").studio(11, 500, tracking: 0.99) }
                }
                Text("\(groupedNumber(JS.round(cal))) cal").studio(40, 300, tracking: -1.8).padding(.top, 6).padding(.leading, -2)
                ForEach(Array(read.known.enumerated()), id: \.offset) { _, x in
                    soFarRow(x.name ?? x.typed, groupedNumber(JS.round(x.cal)), ink, key: x.typed, remove: nil)
                }
                ForEach(Array(taken.enumerated()), id: \.offset) { i, x in
                    soFarRow(x.n, groupedNumber(JS.round(x.cal)), ink, key: FoodLine.takenKey(i)) { amounts = FoodLine.removing(i, of: adds.count, from: amounts); adds.remove(at: i) }
                }
                Button { logTyped(m, read, meals) } label: {
                    Text("LOG \(groupedNumber(JS.round(cal))) CAL").studio(11, 500, tracking: 1.2).foregroundStyle(theme.lit.onButton)
                        .frame(maxWidth: .infinity).frame(height: 46).background(Capsule().fill(theme.lit.button))
                }
                .buttonStyle(.studioPill).padding(.top, 14)
                .accessibilityLabel("Log \(groupedNumber(JS.round(cal))) calories")
            }
            .foregroundStyle(ink)
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.lit.ground))
            .padding(.top, 11)
        }
        if !read.unknown.isEmpty {
            Text("It remembers a new food by its name, so next time it just works.").studio(12.5, 400).foregroundStyle(theme.dim)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    /// Straight under what is typed: foods that match the words after the last comma, your own meals first,
    /// then the list. One row that swipes, so nothing under it moves as you type.
    @ViewBuilder private func matches(_ m: MealSheet, _ theme: Theme) -> some View {
        let last = Self.lastPart(typed)
        let own = last.count < 2 ? [] : m.usual.filter { $0.n.lowercased().hasPrefix(last.lowercased()) }.prefix(2)
        let found = FoodStore.list.search(last, limit: 4)
        if !own.isEmpty || !found.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(own.enumerated()), id: \.offset) { _, o in
                        suggest(o.n, theme) { take(o) }
                    }
                    ForEach(found, id: \.id) { f in
                        suggest(f.name, theme) { if let s = f.options.first { var a = f.amount(grams: s.g); a.n = f.label(serve: s, count: 1); take(a) } }
                    }
                }
                .padding(.horizontal, gutter)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -gutter)
            .padding(.top, 11)
        }
    }

    /// One food of the meal: its name, minus and plus for more or less of it, its calories.
    private func soFarRow(_ name: String, _ cal: String, _ ink: Color, key: String, remove: (() -> Void)?) -> some View {
        let now = amounts[key] ?? 1
        return VStack(spacing: 0) {
            Rectangle().fill(ink.opacity(0.2)).frame(height: 1)
            HStack(spacing: 2) {
                Text(name).studio(14, 500).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                amountStep("minus", "Less of \(name)", ink, off: now <= 0.5) { amounts[key] = FoodLine.step(now, up: false) }
                amountStep("plus", "More of \(name)", ink, off: now >= 5) { amounts[key] = FoodLine.step(now, up: true) }
                Text(cal).studio(14, 400).monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                if let remove {
                    Button(action: remove) {
                        CrossMark().stroke(ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(width: 9, height: 9).frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio).accessibilityLabel("Remove \(name)")
                }
            }
            .frame(height: 44)
        }
        .padding(.top, 2)
    }

    private func amountStep(_ symbol: String, _ label: String, _ ink: Color, off: Bool, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tick); tap() } label: {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(ink)
                .frame(width: 28, height: 28).overlay(Circle().strokeBorder(ink.opacity(0.35), lineWidth: 1))
                .frame(width: 40, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio).disabled(off).opacity(off ? 0.3 : 1).accessibilityLabel(label)
    }

    private func suggest(_ t: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).studio(13, 500).foregroundStyle(theme.ink).lineLimit(1)
                .padding(.horizontal, 16).frame(height: 38)
                .modifier(TileGround(theme: theme, corner: 19)).contentShape(Capsule())
        }
        .buttonStyle(.studio)
        .accessibilityHint("Adds it")
    }

    /// The words after the last comma: what is being typed now.
    static func lastPart(_ s: String) -> String {
        (s.components(separatedBy: CharacterSet(charactersIn: ",;+\n")).last ?? "").trimmingCharacters(in: .whitespaces)
    }
    /// A suggestion tapped: it joins the meal, and the words that found it leave the line.
    private func take(_ meal: MealSheet.Meal) {
        adds.append(meal)
        if let cut = typed.lastIndex(where: { ",;+\n".contains($0) }) { typed = String(typed[...cut]) + " " } else { typed = "" }
    }
    /// Log what is typed: everything read as one meal, each new food as its own.
    private func logTyped(_ m: MealSheet, _ read: FoodLine, _ meals: [MealSheet.Meal]) {
        // A food the list lacks: its name alone, only when switched on (AppCore FoodWanted).
        if !FoodStore.list.foods.isEmpty, !MotionShots.still, UserDefaults.standard.bool(forKey: FoodWanted.key) {
            for u in read.unknown { if let want = FoodWanted.name(for: u.typed, list: FoodStore.list) { Task { await SyncClient.shared.wantFood(want) } } }
        }
        quick(m, meals)
    }

    /// The numbers typed by hand (and a logged meal being changed): its name, with the food list under
    /// it as you type, calories, protein, and the rest behind More.
    @ViewBuilder private func numbers(_ m: MealSheet, _ day: String, _ theme: Theme) -> some View {
        field("What was it?", m.defaultName, $name, .default, theme).id("mealForm").padding(.top, 21)
        if editIdx == nil {
            if let f = picked {
                pickedFood(f, theme)
            } else {
                let found = FoodStore.list.search(name)
                if !found.isEmpty { foodResults(found, theme) }
            }
        }
        field("Calories", "e.g. 600", $cal, .numberPad, theme).padding(.top, 17)
        if let msg { Text(msg).studio(13, 500).foregroundStyle(theme.bad).padding(.top, 6) }
        field("Protein, g (optional)", "e.g. 35", $pro, .numberPad, theme).padding(.top, 17)
        if more {
            field("Carbs, g (optional)", "", $carb, .numberPad, theme).padding(.top, 17)
            field("Fat, g (optional)", "", $fat, .numberPad, theme).padding(.top, 17)
            VStack(alignment: .leading, spacing: 6) {
                Text("Day").studio(13, 500).foregroundStyle(theme.ink)
                Picker("Day", selection: Binding(get: { day }, set: { dayPick = $0 })) {
                    ForEach(m.dayOptions(), id: \.date) { Text($0.label).tag($0.date) }
                }
                .pickerStyle(.menu).tint(theme.ink).disabled(editIdx != nil)
            }
            .padding(.top, 17)
        } else {
            Button { more = true } label: {
                LinkLabel("More: carbs, fat, day").foregroundStyle(theme.ink.opacity(0.75))
            }
            .buttonStyle(.studio).padding(.top, 13)
        }
        Button { save(m, day) } label: {
            Text((editIdx != nil ? "Save changes" : "Save meal").uppercased()).kicker()
                .foregroundStyle(theme.paper).frame(maxWidth: .infinity).frame(height: 54)
                .background(Capsule().fill(theme.ink))
        }
        .buttonStyle(.studio).padding(.top, 15)
        Button { if editIdx != nil { stopEditing() } else { hand = false } } label: { LinkLabel("Cancel").foregroundStyle(theme.ink) }.buttonStyle(.studio).padding(.top, 13)
    }

    @ViewBuilder private func loggedList(_ m: MealSheet, _ day: String, _ ms: [MealSheet.Meal], _ theme: Theme) -> some View {
        if !ms.isEmpty {
            label(day == app.day.today ? "Logged today" : "Logged that day", theme).padding(.top, 25)
            VStack(spacing: 8) {
                ForEach(Array(ms.enumerated()), id: \.offset) { i, x in logged(m, day, i, x, theme) }
            }
            .padding(.top, 9)
        } else if opened != nil {
            Text("Nothing logged here that day.").studio(15, 400).foregroundStyle(theme.dim).padding(.top, 21)
        }
    }

    private func label(_ t: String, _ theme: Theme) -> some View {
        Text(t.uppercased()).kicker().foregroundStyle(theme.dim)
    }
    /// The foods matching what is typed: tap one and its numbers fill in.
    private func foodResults(_ found: [Food], _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            ForEach(found, id: \.id) { f in
                Button { pick(f) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(f.name).studio(15, 500).foregroundStyle(theme.ink).lineLimit(1)
                            Text(f.line).studio(12, 400).foregroundStyle(theme.dim)
                        }
                        Spacer(minLength: 0)
                        Text("+").studio(20, 300).foregroundStyle(theme.ink)
                    }
                    .frame(height: 54).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                Rectangle().fill(theme.line).frame(height: 1)
            }
        }
        .padding(.top, 4)
    }
    /// The food picked: its serves, how many, and adding another food to the same meal.
    private func pickedFood(_ f: Food, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ChipFlow(spacing: 8) {
                ForEach(Array(f.options.enumerated()), id: \.offset) { i, s in
                    Button { serve = i; applyPicked() } label: {
                        Text(s.name).studio(14, 500).foregroundStyle(serve == i ? theme.paper : theme.ink)
                            .padding(.horizontal, 16).frame(height: 38)
                            .background(Capsule().fill(serve == i ? theme.ink : .clear))
                            .overlay(Capsule().strokeBorder(serve == i ? theme.ink : theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.studio)
                    .accessibilityAddTraits(serve == i ? .isSelected : [])
                }
            }
            HStack(spacing: 16) {
                stepButton("\u{2212}", theme) { count = max(0.5, ((count - 0.5) * 10).rounded() / 10); applyPicked() }
                Text("\u{00D7}" + JS.str(count)).studio(15, 500).foregroundStyle(theme.ink)
                stepButton("+", theme) { count = ((count + 0.5) * 10).rounded() / 10; applyPicked() }
                Spacer(minLength: 0)
                Button { addAnother() } label: { LinkLabel("Add another food").foregroundStyle(theme.ink.opacity(0.75)) }
                    .buttonStyle(.studio)
            }
            .padding(.top, 12)
            if !parts.isEmpty {
                Text("With " + parts.map(\.n).joined(separator: " \u{00B7} ")).studio(12, 400).foregroundStyle(theme.dim).padding(.top, 10)
            }
        }
        .padding(.top, 12)
    }
    private func stepButton(_ t: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).studio(18, 500).foregroundStyle(theme.ink).frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(theme.line, lineWidth: 1))
                // 44 pt to tap round the 36 pt circle.
                .padding(4).contentShape(Rectangle()).padding(-4)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(t == "+" ? "More servings" : "Fewer servings")
    }
    private func field(_ title: String, _ placeholder: String, _ text: Binding<String>, _ kb: UIKeyboardType, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).kicker().foregroundStyle(theme.dim)
            TextField("", text: text, prompt: Text(placeholder).foregroundColor(theme.ink.opacity(0.45)))
                .font(Inter.font(17, 400)).foregroundStyle(theme.ink).keyboardType(kb)
                .padding(.horizontal, 14).frame(height: 45).accessibilityLabel(title)
            Rectangle().fill(theme.line).frame(height: 1)
        }
    }
    private func logged(_ m: MealSheet, _ day: String, _ i: Int, _ x: MealSheet.Meal, _ theme: Theme) -> some View {
        HStack(spacing: 0) {
            Button { edit(i, x) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(x.n).studio(15, 500)
                    Text(x.macros).studio(12.5, 500).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            Button { app.write([m.toggleFav(x)]) } label: {
                StarShape().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                    .background(StarShape().fill(m.isFav(x) ? theme.ink : .clear)).frame(width: 18, height: 18).frame(width: 46, height: 46)
            }
            .buttonStyle(.studio)
            .accessibilityLabel(m.isFav(x) ? "Remove \(x.n) from favourites" : "Add \(x.n) to favourites")
            .accessibilityAddTraits(m.isFav(x) ? [.isSelected] : [])
            Button { remove(m, day, i) } label: {
                CrossMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round)).frame(width: 11, height: 11).frame(width: 46, height: 46)
            }
            .buttonStyle(.studio)
            .accessibilityLabel("Remove \(x.n)")
        }
        .padding(.leading, 13).padding(.trailing, 2).padding(.vertical, 6).frame(minHeight: 56)
        .background(RoundedRectangle(cornerRadius: 14).fill(theme.mode == .white ? Color.white : theme.ink.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(theme.ink.opacity(0.08), lineWidth: 1))
        .background(editIdx == i ? RoundedRectangle(cornerRadius: 14).stroke(theme.ink, lineWidth: 2) : nil)
    }

    private func pick(_ f: Food) {
        picked = f; serve = 0; count = 1
        applyPicked()
    }
    /// The picked food at its serve and count, with the foods already added: into the fields, which stay editable.
    private func applyPicked() {
        guard let f = picked else { return }
        let s = f.options[min(serve, f.options.count - 1)]
        var now = f.amount(grams: s.g * count)
        now.n = f.label(serve: s, count: count)
        guard let t = FoodList.total(parts + [now]) else { return }
        name = t.n; cal = JS.str(t.cal); pro = t.p.map(JS.str) ?? ""; carb = t.c.map(JS.str) ?? ""; fat = t.f.map(JS.str) ?? ""; msg = nil
    }
    /// Keep this food in the meal and search for the next one.
    private func addAnother() {
        guard let f = picked else { return }
        let s = f.options[min(serve, f.options.count - 1)]
        var now = f.amount(grams: s.g * count)
        now.n = f.label(serve: s, count: count)
        parts.append(now); picked = nil; name = ""
    }
    /// Tapped again, or Cancel: the form is empty for a new meal.
    private func stopEditing() {
        editIdx = nil; name = ""; cal = ""; pro = ""; carb = ""; fat = ""; msg = nil
    }
    private func edit(_ i: Int, _ x: MealSheet.Meal) {
        if editIdx == i { stopEditing(); return }
        editIdx = i; name = x.n; cal = JS.str(x.cal); pro = x.p.map(JS.str) ?? ""; carb = x.c.map(JS.str) ?? ""; fat = x.f.map(JS.str) ?? ""
        if x.c != nil || x.f != nil { more = true }
        msg = nil
        scrollTo("mealForm")
    }
    /// Logged in one tap: the toast is the meal's name, with Undo.
    private func quick(_ m: MealSheet, _ add: [MealSheet.Meal]) {
        guard let first = add.first else { return }
        put(m.quick(add, on: dayPick ?? opened ?? app.day.today, nowMs: Date().timeIntervalSince1970 * 1000), add.count > 1 ? first.n + " + \(add.count - 1) more" : first.n)
    }
    private func put(_ w: RecordWrite, _ say: String) {
        // Undo takes back this and nothing logged since.
        let old: JSONValue? = app.records[w.key]
        let before = FuelScreen(day: app.day, records: app.records, content: app.content)
        app.write([w])
        app.sheet = nil
        // CELEBRATE: a log that crosses the day's Fuel target, once a day.
        let after = FuelScreen(day: app.day, records: app.records, content: app.content)
        if w.key == "fuel:\(app.day.today)", after.targetHit, !before.targetHit, after.caloriesEaten > before.caloriesEaten {
            app.celebrateOnce(Celebration.fuelKey(day: app.day.today), say: "Fuel target hit for today")
        }
        app.showToast(say, undo: { [app] in app.write([FuelUndo.write(w.key, was: old, wrote: w.value, now: app.records[w.key])]) })
    }
    private func remove(_ m: MealSheet, _ day: String, _ i: Int) {
        guard let old = m.stored(at: i, on: day) else { return }
        app.write([m.remove(at: i, on: day)])
        if editIdx == i { editIdx = nil; name = ""; cal = ""; pro = ""; carb = ""; fat = "" } else if let e = editIdx, e > i { editIdx = e - 1 }
        app.showToast("Meal removed.", undo: { [app] in
            app.write([MealSheet(day: app.day, records: app.records).restore(old, at: i, on: day)])
        })
    }
    private func save(_ m: MealSheet, _ day: String) {
        guard let v = Int(cal.trimmingCharacters(in: .whitespaces)), v >= 1, v <= 5000 else {
            msg = MealSheet.caloriesProblem(cal); return
        }
        func opt(_ s: String) -> Double? { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")).flatMap { $0 >= 0 && $0 <= 5000 ? $0 : nil } }
        let n = name.trimmingCharacters(in: .whitespaces)
        // No name typed after adding foods: the foods' own names.
        let meal = MealSheet.Meal(n: n.isEmpty ? (FoodList.total(parts)?.n ?? m.defaultName) : n, cal: Double(v), p: opt(pro), c: opt(carb), f: opt(fat))
        let wasEdit = editIdx != nil
        // A food typed by hand that the list lacks: its name alone, only when switched on (AppCore FoodWanted).
        if !FoodStore.list.foods.isEmpty, !wasEdit, picked == nil, parts.isEmpty, !MotionShots.still, UserDefaults.standard.bool(forKey: FoodWanted.key),
           let want = FoodWanted.name(for: n, list: FoodStore.list) {
            Task { await SyncClient.shared.wantFood(want) }
        }
        let before = FuelScreen(day: app.day, records: app.records, content: app.content)
        app.write([m.save(meal, on: day, replacing: editIdx, nowMs: Date().timeIntervalSince1970 * 1000)])
        app.sheet = nil
        // CELEBRATE: a log that crosses the day's Fuel target (not a target moved onto it), once a day.
        let after = FuelScreen(day: app.day, records: app.records, content: app.content)
        if day == app.day.today, after.targetHit, !before.targetHit, after.caloriesEaten > before.caloriesEaten {
            app.celebrateOnce(Celebration.fuelKey(day: app.day.today), say: "Fuel target hit for today")
        }
        let label = m.dayOptions().first { $0.date == day }?.label ?? day
        app.showToast(wasEdit ? "Meal updated." : day == app.day.today ? meal.n : "Meal saved to " + (day == Day.shift(app.day.today, -1) ? "yesterday" : label) + ".")
    }
}

// MARK: Your targets

/// Lose, Hold or Gain in one tap; under it, boxes for a number of your own (empty: worked out).
struct TargetsSheetView: View {
    @Environment(AppModel.self) private var app
    @State private var cal: String? = nil
    @State private var pro: String? = nil
    @State private var wat: String? = nil
    @State private var msg: String? = nil

    /// The number being typed: "cal", "protein" or "water".
    @State private var editing: String? = nil

    var body: some View {
        let theme = app.theme, ink = theme.lit.words
        let s = TargetsSheet(day: app.day, records: app.records, content: app.content)
        let ownCal = !(cal ?? s.cal).isEmpty, ownPro = !(pro ?? s.protein).isEmpty, ownWat = !(wat ?? s.water).isEmpty
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(TargetsSheet.goals, id: \.key) { g in goalPill(g.key, g.label, on: g.key == s.goal, theme) }
            }
            .padding(.top, 16)
            // Calories, on a lit card: worked out for you unless you set your own.
            Button { open("cal") } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("CALORIES TODAY").studio(11, 500, tracking: 0.99)
                        Spacer(minLength: 8)
                        Text(ownCal ? "YOURS" : "WORKED OUT FOR YOU").studio(11, 500, tracking: 0.99)
                    }
                    Text(ownCal ? (cal ?? s.cal) : groupedNumber(s.targets.cal)).studio(56, 300, tracking: -3).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 10).padding(.leading, -3)
                    Text(s.goalLine).studio(13.5, 500).opacity(0.85).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
                .foregroundStyle(ink)
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.lit.ground))
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio).padding(.top, 11)
            .accessibilityHint("Sets your own calories")
            HStack(spacing: 11) {
                box("Protein", ownPro ? (pro ?? s.protein) : JS.str(s.targets.protein), "g a day", ownPro, theme) { open("protein") }
                box("Carbs", groupedNumber(s.targets.carbs), "g today", false, theme, tap: nil)
                box("Water", ownWat ? (wat ?? s.water) : toFixed(s.targets.water / 1000, 1), ownWat ? "L a day" : "L today", ownWat, theme) { open("water") }
            }
            .padding(.top, 11)
            if editing == "cal" { field("Your own calories a day", "Automatic, " + groupedNumber(s.targets.cal), typedBox($cal, s.cal), .numberPad, theme).padding(.top, 19) }
            if editing == "protein" { field("Your own protein, g", "Automatic, " + JS.str(s.targets.protein), typedBox($pro, s.protein), .numberPad, theme).padding(.top, 19) }
            if editing == "water" { field("Your own water, L", "Automatic, " + toFixed(s.targets.water / 1000, 1), typedBox($wat, s.water), .decimalPad, theme).padding(.top, 19) }
            if let msg { Text(msg).studio(13, 500).foregroundStyle(theme.bad).padding(.top, 8) }
            Text(editing == nil ? "Tap a box to set your own number, or to put it back to automatic." : "Leave it empty and it is worked out for you.")
                .studio(13, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            Text(s.learnedLine).studio(13, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            PillButton(title: "Done", theme: theme, size: .wide) { save(s) }.padding(.top, 20)
        }
    }

    private func open(_ k: String) { withAnimation(Motion.collapse.animation) { editing = editing == k ? nil : k } }

    /// One of the three: its number, what it is in, and whether it is yours or worked out.
    private func box(_ title: String, _ value: String, _ unit: String, _ own: Bool, _ theme: Theme, tap: (() -> Void)?) -> some View {
        Button { tap?() } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(title.uppercased()).studio(11, 500, tracking: 0.99)
                Text(value).studio(31, 300, tracking: -1.4).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 14)
                Text(unit).studio(12, 500).foregroundStyle(theme.dim).padding(.top, 2)
                Text(own ? "Yours" : "Automatic").studio(12, 500).foregroundStyle(own ? theme.ink : theme.dim).padding(.top, 14)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 14).padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TileGround(theme: theme))
            .overlay { if editing == title.lowercased() { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(theme.ink, lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio).disabled(tap == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(title), \(value) \(unit), \(own ? "yours" : "automatic")")
    }

    private func typedBox(_ v: Binding<String?>, _ kept: String) -> Binding<String> {
        Binding<String>(get: { v.wrappedValue ?? kept }, set: { v.wrappedValue = $0; msg = nil })
    }
    private func goalPill(_ key: String, _ label: String, on: Bool, _ theme: Theme) -> some View {
        Button {
            app.write([TargetsSheet.setGoal(key, today: app.day.today)])
        } label: {
            Text(label).studio(15, 500).foregroundStyle(on ? theme.paper : theme.ink)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Capsule().fill(on ? theme.ink : .clear))
                .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.studioPill)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
    private func field(_ title: String, _ placeholder: String, _ text: Binding<String>, _ kb: UIKeyboardType, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).kicker().foregroundStyle(theme.dim)
            TextField("", text: text, prompt: Text(placeholder).foregroundColor(theme.ink.opacity(0.45)))
                .font(Inter.font(17, 400)).foregroundStyle(theme.ink).keyboardType(kb)
                .padding(.horizontal, 14).frame(height: 45)
                .accessibilityLabel(title)
            Rectangle().fill(theme.line).frame(height: 1)
        }
    }
    private func save(_ s: TargetsSheet) {
        let c: String = cal ?? s.cal, p: String = pro ?? s.protein, w: String = wat ?? s.water
        if let bad = TargetsSheet.problem(cal: c, protein: p, water: w) { msg = bad; Haptics.play(.warning); return }
        let write: RecordWrite = s.save(cal: c, protein: p, water: w)
        let old: JSONValue? = app.records[write.key]
        app.write([write])
        app.sheet = nil
        app.showToast("Targets saved.", undo: { [app] in app.write([(key: write.key, value: old)]) })
    }
}

/// Chips that wrap onto the next line.
/// Fuel's food list (Resources/foods.json; AppCore FoodList), read once. Until our own list is in the
/// app there is no file: the list is empty, and food search, its Beta row and its switch stay hidden.
enum FoodStore {
    static let list: FoodList = {
        guard let url = Bundle.main.url(forResource: "foods", withExtension: "json"), let data = try? Data(contentsOf: url) else { return FoodList() }
        return FoodList(json: data)
    }()
    #if DEBUG
    /// -PMScreen mealfood: "oat" typed; mealpick: its first result picked (for the screenshots).
    static let shot = UserDefaults.standard.string(forKey: "PMScreen")
    #else
    static let shot: String? = nil
    #endif
}

struct ChipFlow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 354
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0 && x + z.width > w { x = 0; y += row + spacing; row = 0 }
            x += z.width + spacing; row = max(row, z.height)
        }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x > 0 && x + z.width > b.width { x = 0; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: b.minX + x, y: b.minY + y), proposal: ProposedViewSize(z))
            x += z.width + spacing; row = max(row, z.height)
        }
    }
}

// MARK: See why

/// Today's Charge, a whole page in Recover's colour: the number and its word, what took from it and what put some
/// back as one sentence, the same as one bar, then rows (OpenRow.swift): what would help, tomorrow, and how Charge
/// works, which has every part of the day and the morning. The sentence and the bar are AppCore's ChargeStory.
struct ChargeWhyView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The row that is open (-PMScreen whyhow: How Charge works).
    @State private var row: String? = MotionShots.screen == "whyhow" ? "how" : nil

    var body: some View {
        let theme = app.theme.washed(.recover)
        let s = app.recoverModel(), w = s.why
        let story = ChargeStory(w, wait: RecoverScreen.chargeWaitLine(records: app.records, day: app.day, health: HealthReader.shared.connected))
        GeometryReader { geo in
            let inset = geo.safeAreaInsets.top
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        RoundIconButton(kind: .back, theme: theme.on(.recover)) { app.sheet = nil }.padding(.top, 9)
                        figure(story, theme).padding(.top, 20)
                        sentence(story, theme).padding(.top, 34)
                        rows(s, w, story, theme).padding(.top, 30)
                        Spacer(minLength: 60)
                    }
                    .padding(.horizontal, gutter + 2)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .tabBand(theme, .recover, inset: inset)
                    .padding(.top, inset)
                }
                .scrollIndicators(.hidden)
                .overlay(alignment: .top) { TabStrip(theme: theme, tab: .recover, height: inset) }
                .openRows(proxy, reduce: reduce)
                .ignoresSafeArea(edges: .top)
            }
        }
        .background { PageGround(theme: theme, tab: .recover).ignoresSafeArea() }
    }

    /// The number, large, with its word; before there is one, that.
    @ViewBuilder private func figure(_ story: ChargeStory, _ theme: Theme) -> some View {
        let on = theme.on(.recover)
        if let v = story.value {
            let how = Standing.charge(Double(v), early: app.readings.early)
            HStack(alignment: .lastTextBaseline, spacing: 14) {
                Text("\(v)").studio(112, 300, tracking: -5)
                HStack(spacing: 8) {
                    if let how { Circle().fill(how.level.color).frame(width: 9, height: 9).dotRing(theme.ringed) }
                    Text(how?.word ?? "Learning your normal").studio(15, 500)
                }
            }
            .foregroundStyle(on.ink)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
            .accessibilityLabel(voice("Charge \(v) out of 100", how?.word ?? "Learning your normal"))
        } else {
            Text("No Charge\nyet").studio(42, 300, tracking: -1.9).foregroundStyle(on.ink)
                .accessibilityLabel("No Charge yet").accessibilityAddTraits(.isHeader)
        }
    }

    /// What took from it and what put some back, the numbers strong; then the same as one bar.
    @ViewBuilder private func sentence(_ story: ChargeStory, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 38) {
            words(story, theme).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(story.sentence)
            if story.value == nil {
                PillButton(title: "Check in", theme: theme) { app.sheet = .checkin(editNight: false) }
            } else if !story.pieces.isEmpty {
                ChargeSplit(story: story, theme: theme)
            }
        }
    }
    private func words(_ story: ChargeStory, _ theme: Theme) -> Text {
        var out = Text("")
        for r in story.runs {
            let t = Text(r.text).font(Inter.font(29, r.bold ? 500 : 400)).tracking(-0.5)
            out = out + t.foregroundColor(r.bold ? theme.ink : theme.ink.opacity(0.84))
        }
        return out
    }

    // MARK: the rows

    private func rows(_ s: RecoverScreen, _ w: ChargeWhy, _ story: ChargeStory, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1)
            if story.value != nil {
                if let h = s.help {
                    OpenRow(theme: theme, row: PageRow(key: "help", title: "What would help", line: "", value: h.title), open: $row) {
                        HelpWords(help: h, theme: theme) { app.follow($0) }
                    }
                }
                OpenRow(theme: theme, row: PageRow(key: "tomorrow", title: "Tomorrow", line: "", value: s.tomorrowValue), open: $row) { tomorrow(s, theme) }
            }
            OpenRow(theme: theme, row: PageRow(key: "how", title: "How Charge works", line: "", value: ""), open: $row) { how(w, theme) }
        }
    }

    /// Tomorrow's Charge: what it stands on.
    private func tomorrow(_ s: RecoverScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(s.opened("tomorrow").lines.enumerated()), id: \.offset) { _, t in
                Text(t).studio(15, 500).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(theme.ink)
    }

    /// What Charge is, then all of today's: the day as one bar from 0 to 100 and as rows, what pushed the
    /// morning up and what pulled it down.
    private func how(_ w: ChargeWhy, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(RecoverScreen.howChargeWorks).studio(15, 500).fixedSize(horizontal: false, vertical: true)
            if let b = w.bar {
                WhyBar(theme: theme, bar: b).padding(.top, 24)
                VStack(spacing: 0) { ForEach(Array(w.rows.enumerated()), id: \.offset) { _, r in part(r, theme) } }.padding(.top, 12)
            }
            if w.hasWhy {
                HStack(alignment: .top, spacing: 22) {
                    column("Pushing it up", w.up, theme)
                    column("Pulling it down", w.down, theme)
                }
                .padding(.top, 18)
                if let t = w.tagNote { Text(t).studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
            }
        }
        .foregroundStyle(theme.ink)
    }
    private func part(_ r: ChargeWhy.Row, _ theme: Theme) -> some View {
        HStack(spacing: 0) {
            // The row's own part of the bar, in the same shade; "Woke with" is the bar's mark.
            WhySwatch(theme: theme, shade: r.shade, gain: r.value.hasPrefix("+")).frame(width: 14, alignment: .leading)
            Text(r.label).studio(13, 500).padding(.leading, 6)
            Spacer(minLength: 8)
            Text(r.value).studio(13, 500)
        }
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }

    private func column(_ title: String, _ ds: [ChargeWhy.Driver], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).kicker().foregroundStyle(theme.ink).lineBox(18)
            if ds.isEmpty {
                Text("Nothing much").studio(13, 500).foregroundStyle(theme.ink).padding(.top, 5)
            } else {
                ForEach(ds, id: \.k) { d in
                    VStack(spacing: 0) {
                        Rule(theme: theme)
                        HStack(alignment: .top) {
                            Text(d.label).studio(13, 500).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Text(ChargeWhy.points(d.pts)).studio(13, 500)
                        }
                        .foregroundStyle(theme.ink).padding(.vertical, 6)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How strong a part of the See why bar is drawn: each drain a step lighter, a nap in between.
func whyShade(_ i: Int, gain: Bool) -> Double { gain ? 0.62 : [0.42, 0.3, 0.2, 0.13][max(0, i) % 4] }

/// See why as one bar (ChargeWhy.Bar), 0 to 100: what is left solid, a nap's points, then each
/// thing that took some, a step lighter each, up to the mark at what you woke with.
struct WhyBar: View {
    let theme: Theme
    let bar: ChargeWhy.Bar
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                Text("Woke with \(JS.str(bar.woke))").studio(12, 500).foregroundStyle(theme.ink).fixedSize()
                    .frame(width: 140, alignment: bar.woke > 60 ? .trailing : .leading)
                    .offset(x: bar.woke > 60 ? geo.size.width * CGFloat(bar.woke / 100) - 140 : geo.size.width * CGFloat(bar.woke / 100))
            }
            .frame(height: 15)
            GeometryReader { geo in parts(geo.size.width) }.frame(height: 42)
            Text("Now \(JS.str(bar.now))").studio(12, 500).foregroundStyle(theme.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bar.spoken)
    }

    private func parts(_ w: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().strokeBorder(theme.ink.opacity(0.3), lineWidth: 1).frame(width: w, height: 34).offset(y: 4)
            ForEach(Array(bar.segs.enumerated()), id: \.offset) { _, g in
                // A hair of paper between the parts.
                Rectangle().fill(theme.bar(.recover)).opacity(g.kind == .left ? 1 : whyShade(g.shade, gain: g.kind == .gain))
                    .frame(width: max(0, w * CGFloat((g.to - g.from) / 100) - (g.kind == .left ? 0 : 1)), height: 34)
                    .offset(x: w * CGFloat(g.from / 100) + (g.kind == .left ? 0 : 1), y: 4)
            }
            Rectangle().fill(theme.ink).frame(width: 2, height: 42).offset(x: min(w - 2, max(0, w * CGFloat(bar.woke / 100) - 1)))
        }
        .frame(width: w, height: 42, alignment: .topLeading)
    }
}

/// The square beside a See why row, in its part's shade; the mark for "Woke with".
struct WhySwatch: View {
    let theme: Theme
    let shade: Int?
    let gain: Bool
    var body: some View {
        if let i = shade {
            Rectangle().fill(theme.bar(.recover)).opacity(whyShade(i, gain: gain)).frame(width: 10, height: 10)
        } else {
            Rectangle().fill(theme.ink).frame(width: 2, height: 14).padding(.leading, 4)
        }
    }
}

// MARK: This morning

/// The morning check-in: the night (when it is not in), alcohol, illness, the tags and Done; with
/// the charge and last night at the top once the night is in, and the check-in streak.
struct CheckInView: View {
    @Environment(AppModel.self) private var app
    let editNight: Bool
    /// Another morning than today's: a night tapped in Sleep's week.
    var date: String? = nil
    private var on: String { date ?? app.day.today }
    private var past: Bool { on != app.day.today }
    @State private var manual = false
    /// Minutes past midnight; `moved` once one of them was changed.
    @State private var bed: Int? = nil
    @State private var wake: Int? = nil
    @State private var moved = false
    @State private var rhr = ""
    @State private var rhrTyped = false
    @State private var tapped: [String: String] = [:]
    @State private var nightChanged = false
    /// One question first: anything off? Yes opens alcohol, illness and the rest.
    @State private var off = false
    /// Done counts today first: the day count rolls up and pops, the row swells, then it saves.
    @State private var counted: Int? = nil
    @State private var pulse = 0
    @State private var busy = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let theme = app.theme
        let m = app.model("checkin:\(editNight):\(date ?? "")") { [editNight, date] inp in MorningCheckIn(day: inp.day, records: inp.records, content: inp.content, editNight: editNight, date: date) }
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Spacer(); CloseButton(theme: theme.on(.recover)) { close() } }
                            .padding(.top, 14)
                        Text(editNight ? MorningCheckIn.nightTitle(on, today: app.day.today) : "This morning").studio(30, 300, tracking: -1.5).foregroundStyle(theme.on(.recover).ink).padding(.top, 1)
                    }
                    .bandTop(theme.band(.recover), paper: theme.paper, inset: geo.safeAreaInsets.top, bleed: 22)
                    .padding(.bottom, 20)
                    if let s = m.summary {
                        summary(s, theme).padding(.top, 25)
                            .task {
                                // CELEBRATE: a green Charge (Good or Strong) rains, once a day.
                                if let b = s.band, b.k == "good" || b.k == "strong" { app.celebrateOnce(Celebration.chargeKey(day: app.day.today)) }
                            }
                    }
                    Rule(theme: theme).padding(.top, m.summary != nil ? 20 : 16)
                    // A streak from two days: one day is not one yet.
                    if !past, (counted ?? m.streak) >= 2 {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        Text("\(counted ?? m.streak)").studio(30, 400).foregroundStyle(theme.ink)
                            .keyframeAnimator(initialValue: 1.0, trigger: pulse) { c, k in c.scaleEffect(streakPop(k)) } keyframes: { _ in
                                KeyframeTrack { MoveKeyframe(1.0); LinearKeyframe(1.0, duration: Motion.streakNumber.delay); MoveKeyframe(0.0); LinearKeyframe(1.0, duration: Motion.streakNumber.seconds) }
                            }
                        Text("DAY STREAK").studio(10.5, 500, tracking: 1.2).foregroundStyle(theme.dim)
                    }
                    .keyframeAnimator(initialValue: 0.0, trigger: pulse) { c, k in c.scaleEffect(1 + 0.03 * (k <= 0.4 ? k / 0.4 : (1 - k) / 0.6), anchor: .leading) } keyframes: { _ in
                        KeyframeTrack { MoveKeyframe(0.0); LinearKeyframe(1.0, duration: Motion.streakCard.seconds) }
                    }
                    .padding(.top, 10)
                    }
                    if m.askNight { night(m, theme) }
                    // One question. No is a whole check-in; Yes opens the three behind it.
                    let asked = off || editNight || past || m.picked("alcohol") != "0" || m.picked("unwell") != "0" || MorningCheckIn.tags.contains { m.tagOn($0.0) }
                    if !asked {
                        Text("Anything off this morning?").studio(26, 300, tracking: -0.5).foregroundStyle(theme.ink).padding(.top, 26)
                        Text("A drink last night, feeling ill, stress, travel.").studio(13.5, 500).foregroundStyle(theme.dim).padding(.top, 8)
                        Button { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { off = true } } label: {
                            Text("YES").studio(11.5, 500, tracking: 2.3).foregroundStyle(theme.ink)
                                .frame(maxWidth: .infinity).frame(height: 54).overlay(Capsule().strokeBorder(theme.ink.opacity(0.45), lineWidth: 1)).contentShape(Capsule())
                        }
                        .buttonStyle(.studio).padding(.top, 22).accessibilityLabel("Yes, something is off")
                    } else {
                        q(past ? "Alcohol that night" : "Alcohol last night", theme).padding(.top, 18)
                        dots("alcohol", MorningCheckIn.alcohol, m, theme).padding(.top, 5)
                        q("Illness", theme).padding(.top, 18)
                        dots("unwell", MorningCheckIn.unwell, m, theme).padding(.top, 5)
                        q("Anything else?", theme).padding(.top, 18)
                        HStack(spacing: 8) {
                            ForEach(MorningCheckIn.tags, id: \.0) { f, t in
                                let on = m.tagOn(f)
                                Button {
                                    app.write([MorningCheckIn.set([(f, on ? nil : "1")], records: app.records, today: self.on)]); nightChanged = true
                                } label: { pill(t, on: on, theme).padding(.vertical, 6).contentShape(Rectangle()).padding(.vertical, -6) }
                                .buttonStyle(.studio)
                                .accessibilityAddTraits(on ? [.isSelected] : [])
                            }
                        }
                        .padding(.top, 5)
                    }
                    Button { done(m) } label: {
                        Text(asked ? "DONE" : "NO, ALL NORMAL").studio(11.5, 500, tracking: 2.3).foregroundStyle(theme.paper)
                            .frame(maxWidth: .infinity).frame(height: 54).background(Capsule().fill(theme.ink))
                    }
                    .buttonStyle(.studio).accessibilityLabel(asked ? "Done" : "No, all normal").padding(.top, asked ? 22 : 10)
                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 22)
                .padding(.top, geo.safeAreaInsets.top)
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
        }
        .background(theme.paper.ignoresSafeArea())
    }

    private func summary(_ s: MorningCheckIn.Summary, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.charge != nil ? "CHARGE" : "LAST NIGHT").studio(11, 500, tracking: 1.65).foregroundStyle(theme.ink)
            if let c = s.charge {
                // No Low / Good pill here, as on Recover's front: the line under it says it.
                Text(JS.str(c)).studio(76, 400, tracking: -1).foregroundStyle(theme.ink).frame(height: 70)
                .padding(.top, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Charge, \(JS.str(c))" + (s.band.map { ", " + $0.label } ?? ""))
                if let say = s.say { Text(say).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 12) }
            }
            HStack(alignment: .top, spacing: 24) {
                cell(s.sleep, nil, s.sleepLabel, theme)
                if let r = s.rhr { cell(JS.str(r), "bpm", "Resting HR", theme) }
            }
            .padding(.top, 22)
        }
    }
    private func cell(_ v: String, _ unit: String?, _ label: String, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 5) {
                Text(v).studio(24, 500)
                if let unit { Text(unit).studio(12, 500) }
            }
            Text(label.uppercased()).studio(10, 500, tracking: 1.5)
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice(label, [v, unit].compactMap { $0 }.joined(separator: " ")))
    }
    private func q(_ t: String, _ theme: Theme) -> some View {
        Text(t.uppercased()).studio(10.5, 500, tracking: 1.4).foregroundStyle(theme.ink)
            .accessibilityLabel(t).accessibilityAddTraits(.isHeader)
    }
    private func pill(_ t: String, on: Bool, _ theme: Theme) -> some View {
        ChipLabel(label: t, on: on, theme: theme)
    }
    private func dots(_ f: String, _ opts: [(String, String)], _ m: MorningCheckIn, _ theme: Theme) -> some View {
        let cur = tapped[f] ?? m.picked(f)
        return HStack(spacing: 8) {
            ForEach(opts, id: \.0) { v, t in
                Button {
                    tapped[f] = v
                    app.write([MorningCheckIn.set([(f, v)], records: app.records, today: on)])
                    if f == "unwell" { nightChanged = true }
                } label: { pill(t, on: cur == v, theme).padding(.vertical, 5).contentShape(Rectangle()).padding(.vertical, -5) }
                .buttonStyle(.studio)
                .accessibilityAddTraits(cur == v ? [.isSelected] : [])
            }
        }
    }

    /// Last night, when it is not in: Apple Health first, typing folded away behind a button.
    @ViewBuilder private func night(_ m: MorningCheckIn, _ theme: Theme) -> some View {
        let health = HealthReader.shared
        VStack(alignment: .leading, spacing: 0) {
            if !editNight { q("Last night", theme).padding(.top, 18) }
            if !editNight {
                Text(health.connected
                     ? "Last night isn\u{2019}t in Apple Health yet. Your watch or ring app puts it there when it syncs: open that app, then come back and this fills itself in."
                     : "Let Apple Health fill this in: your sleep, wake time and resting heart rate from your watch or ring.")
                    .studio(13, 400).foregroundStyle(theme.dim).padding(.top, 8)
                if !health.connected {
                    PillButton(title: "Connect Apple Health", theme: theme, size: .compact) {
                        Task { await health.connectAndRead(app) }
                    }
                    .padding(.top, 10)
                }
            }
            if !(manual || editNight || !health.connected) {
                Button { manual = true } label: {
                    Text("Put it in yourself").studio(13, 500).foregroundStyle(theme.ink)
                        .padding(.horizontal, 14).frame(height: 34).overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
                        .padding(.vertical, 5).contentShape(Rectangle()).padding(.vertical, -5)
                }
                .buttonStyle(.studio).padding(.top, 10)
            } else {
                let t = m.times, b = bed ?? t.bed, w = wake ?? t.wake
                VStack(spacing: 0) {
                    timeRow("Asleep", b, theme) { bed = $0; moved = true }
                    Rectangle().fill(theme.line).frame(height: 1)
                    timeRow("Woke", w, theme) { wake = $0; moved = true }
                    Rectangle().fill(theme.line).frame(height: 1)
                    HStack {
                        Text("Resting heart rate").studio(15, 500).foregroundStyle(theme.ink)
                        Spacer(minLength: 8)
                        TextField("", text: $rhr, prompt: Text(m.entry?.number("restingHR").map(JS.str) ?? "Optional").foregroundColor(theme.ink.opacity(0.45)))
                            .font(Inter.font(16, 500)).foregroundStyle(theme.ink).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90)
                            .onChange(of: rhr) { rhrTyped = !rhr.isEmpty }
                            .accessibilityLabel("Resting heart rate, beats a minute")
                    }
                    .frame(minHeight: 50)
                }
                .padding(.top, 8)
                Group {
                    // Left alone, an edited night keeps the hours it has (Health takes off the time awake).
                    if editNight, !moved, let h = m.entry?.number("durationHrs") { Text(MorningCheckIn.hm(h) + " asleep") }
                    else if let h = MorningCheckIn.hours(bed: b, wake: w) { Text(MorningCheckIn.hm(h) + (moved ? "" : ", your usual night")) }
                    else { Text("That is under 1 hour or over 16. Check the two times.").foregroundStyle(theme.bad) }
                }
                .font(Inter.font(13, 500)).foregroundStyle(theme.ink).padding(.top, 6)
                if editNight, m.entry?.number("durationHrs") != nil {
                    Button { removeNight() } label: { LinkLabel("Remove this night").foregroundStyle(theme.ink) }.buttonStyle(.studio).padding(.top, 14)
                }
            }
        }
    }
    private func timeRow(_ t: String, _ m: Int, _ theme: Theme, _ set: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(t).studio(15, 500).foregroundStyle(theme.ink).accessibilityHidden(true)
            Spacer(minLength: 8)
            DatePicker(t, selection: Binding(get: { Self.time(m) }, set: { d in
                let c = Self.utc.dateComponents([.hour, .minute], from: d); set((c.hour ?? 0) * 60 + (c.minute ?? 0))
            }), displayedComponents: .hourAndMinute)
            .labelsHidden().tint(theme.ink).environment(\.timeZone, Self.utc.timeZone).environment(\.calendar, Self.utc)
        }
        .frame(minHeight: 50)
    }
    /// A clock time with no day and no zone.
    private static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private static func time(_ m: Int) -> Date { Date(timeIntervalSince1970: Double(m) * 60) }

    private func removeNight() {
        let key = "entry:\(on)", old = app.records[key]
        app.write([MorningCheckIn.set(MorningCheckIn.noNight, records: app.records, today: on)])
        app.sheet = nil
        app.showToast("Night removed.", undo: { [app] in app.write([(key: key, value: old)]) })
    }
    /// The day count's pop: .7, then 1.06 at 55 % (the Studio clamp of 1.25), then rest.
    private func streakPop(_ k: Double) -> Double {
        let p = Motion.streakNumber.curve(k)
        return p <= 0.55 ? 0.7 + (1.06 - 0.7) * (p / 0.55) : 1.06 + (1 - 1.06) * ((p - 0.55) / 0.45)
    }
    private func done(_ m: MorningCheckIn) {
        if busy { return }
        // The count rolls first (web: the number swaps half way through 500 ms, the check-in saves
        // 950 ms after the tap); with Reduce Motion, or today already in, it saves at once.
        if !past && !m.todayDone && !reduce && !MotionShots.still {
            busy = true; pulse += 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(Int(Motion.streakSwapMs)))
                counted = m.streak + 1
                try? await Task.sleep(for: .milliseconds(Int(Motion.streakSaveMs - Motion.streakSwapMs)))
                save(m)
            }
            return
        }
        save(m)
    }
    private func nightShown(_ m: MorningCheckIn) -> Bool { m.askNight && (manual || editNight || !HealthReader.shared.connected) }
    private func save(_ m: MorningCheckIn) {
        var fields: [(String, String?)] = []
        if nightShown(m) {
            let t = m.times
            fields = m.night(bed: bed ?? t.bed, wake: wake ?? t.wake, changed: moved, rhr: rhrTyped ? rhr : nil, editing: editNight)
        }
        for f in ["alcohol", "unwell"] { fields.append((f, tapped[f] ?? m.picked(f))) }
        if past {
            app.write([MorningCheckIn.set(fields, records: app.records, today: on)]); app.sheet = nil
            return
        }
        app.write([MorningCheckIn.set(fields, records: app.records, today: app.day.today),
                   MorningCheckIn.asked(today: app.day.today, nowMs: Date().timeIntervalSince1970 * 1000)])
        app.sheet = nil
        // CELEBRATE: a check-in that takes the streak to a milestone, a moment after it saves.
        Task { @MainActor [app] in
            try? await Task.sleep(for: .milliseconds(1500))
            let after = MorningCheckIn(day: app.day, records: app.records, content: app.content)
            if after.todayDone, Celebration.streakMilestones.contains(after.streak) {
                app.celebrateOnce(Celebration.streakKey(after.streak), say: "\(after.streak) days of check-ins")
            }
        }
    }
    /// × keeps what you put in: only what you left alone is dropped.
    private func close() {
        let m = MorningCheckIn(day: app.day, records: app.records, content: app.content, editNight: editNight, date: date)
        if nightShown(m), moved || rhrTyped {
            let t = m.times
            // editing: nothing untouched is written, so no guess is saved by closing.
            let f = m.night(bed: bed ?? t.bed, wake: wake ?? t.wake, changed: moved, rhr: rhrTyped ? rhr : nil, editing: true)
            if !f.isEmpty { app.write([MorningCheckIn.set(f, records: app.records, today: on)]) }
        }
        if !past { app.write([MorningCheckIn.asked(today: app.day.today, nowMs: Date().timeIntervalSince1970 * 1000)]) }
        app.sheet = nil
    }
}
