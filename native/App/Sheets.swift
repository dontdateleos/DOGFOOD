import SwiftUI
import AppCore
import Engine
import StoreCore

/* The sheets behind the big buttons, in the old app's Studio look: the short sheet from the bottom
   (Add water, Log a meal: paper, round top corners, a small title in capitals and a round close
   button), and the taller ones in Recover's colour (See why: the charge sheet; This morning: the
   check-in). What they show and write comes from AppCore (WaterSheet, MealSheet, ChargeWhy,
   MorningCheckIn). */
enum AppSheet: Equatable { case meal, water, targets, mealOn(String), waterOn(String), why, checkin(editNight: Bool), night(String), howTo(String), flight }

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
            Text(day == app.day.today ? WaterSheet.say(water) : toFixed(water / 1000, 2) + " L added here").studio(15, 500).foregroundStyle(theme.ink).padding(.top, 11)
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
    @State private var typed = MotionShots.screen == "mealtype" ? "2 eggs, toast, 250 g chicken, dragon stew" : ""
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
    @State private var food: Int? = nil
    @State private var mult = 1.0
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
        VStack(alignment: .leading, spacing: 0) {
            if opened != nil { loggedList(m, day, ms, theme) }
            if scan {
                BarcodeScan(theme: theme, add: { quick(m, [$0], "Meal added.") }, byHand: { name = $0; scan = false; scrollTo("mealForm") }, close: { scan = false })
            } else {
                typeLine(m, theme)
            }
            if day == app.day.today {
                let fits = WhatFits(day: app.day, records: app.records, content: app.content).picks
                if !fits.isEmpty {
                    label("Fits what\u{2019}s left", theme).padding(.top, 21)
                    ChipFlow(spacing: 8) {
                        ForEach(fits, id: \.name) { p in chip(p.name, p.sub, filled: false, theme) { quick(m, p.meals, p.meals.count > 1 ? "Meals added." : "Meal added.") } }
                    }
                    .padding(.top, 9)
                }
            }
            if !m.saved.isEmpty {
                label("Saved", theme).padding(.top, 21)
                ChipFlow(spacing: 8) {
                    ForEach(Array(m.saved.enumerated()), id: \.offset) { _, f in
                        chip(f.n, f.chip, filled: false, theme) { quick(m, [f], "Meal added.") }
                    }
                }
                .padding(.top, 9)
            }
            if !m.recent.isEmpty || !m.yesterday.isEmpty {
                label("Recent", theme).padding(.top, 19)
                ChipFlow(spacing: 8) {
                    ForEach(Array(m.recent.enumerated()), id: \.offset) { _, f in
                        chip(f.n, f.chip, filled: false, theme) { quick(m, [f], "Meal added.") }
                    }
                    if !m.yesterday.isEmpty {
                        chip("Same as yesterday", m.yesterdayLine, filled: false, theme) {
                            put(m.again(on: day), m.yesterday.count > 1 ? "Yesterday\u{2019}s meals added." : "Meal added.")
                        }
                    }
                }
                .padding(.top, 9)
            }
            if m.showFoods {
                ChipFlow(spacing: 8) {
                    ForEach(Array(MealSheet.foods.enumerated()), id: \.offset) { i, f in
                        chip(f.name, "\(JS.str(f.cal)) cal \u{00B7} \(JS.str(f.p)) g", filled: food == i, theme) { food = i; mult = 1; applyFood() }
                    }
                }
                .padding(.top, 21)
                if food != nil {
                    HStack(spacing: 16) {
                        stepButton("\u{2212}", theme) { mult = max(0.5, ((mult - 0.5) * 10).rounded() / 10); applyFood() }
                        Text("\u{00D7}" + JS.str(mult)).studio(15, 500).foregroundStyle(theme.ink)
                        stepButton("+", theme) { mult = ((mult + 0.5) * 10).rounded() / 10; applyFood() }
                    }
                    .padding(.top, 12)
                }
            }
            if let h = m.healthLine(day) { Text(h).studio(13, 400).foregroundStyle(theme.dim).padding(.top, 14) }
            field("What was it?", m.defaultName, $name, .default, theme).id("mealForm").padding(.top, m.saved.isEmpty && m.recent.isEmpty && m.yesterday.isEmpty && !m.showFoods ? 21 : 17)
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
            if editIdx != nil {
                Button { stopEditing() } label: { LinkLabel("Cancel").foregroundStyle(theme.ink) }.buttonStyle(.studio).padding(.top, 13)
            }
            if opened == nil { loggedList(m, day, ms, theme) }
        }
        .onAppear {
            // For the screenshots: something typed, or a food picked.
            if FoodStore.shot == "mealfood" { name = "chicken" }
            if FoodStore.shot == "mealpick", let f = FoodStore.list.search("flat white").first { pick(f) }
        }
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

    /// Type a meal in a line: what each part was read as, then one button for all of it (FoodLine).
    @ViewBuilder private func typeLine(_ m: MealSheet, _ theme: Theme) -> some View {
        let read = FoodLine(typed, own: m.usual)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                label("Type it", theme)
                Spacer()
                Button { scan = true } label: { LinkLabel("Scan a barcode").foregroundStyle(theme.ink) }.buttonStyle(.studio)
            }
            TextField("", text: $typed, prompt: Text("2 eggs, toast, 250 g chicken").foregroundColor(theme.ink.opacity(0.45)), axis: .vertical)
                .font(Inter.font(17, 400)).foregroundStyle(theme.ink).lineLimit(1...4)
                .padding(.vertical, 12).accessibilityLabel("Type a meal")
            Rectangle().fill(theme.line).frame(height: 1)
            if !read.items.isEmpty {
                ForEach(Array(read.items.enumerated()), id: \.offset) { _, x in
                    HStack(alignment: .firstTextBaseline) {
                        Text(x.name ?? x.typed).studio(15, 500).foregroundStyle(x.name == nil ? theme.dim : theme.ink)
                        Spacer(minLength: 12)
                        Text(x.sub).studio(13, 400).foregroundStyle(theme.dim).multilineTextAlignment(.trailing)
                    }
                    .padding(.top, 12)
                    .accessibilityElement(children: .combine)
                }
                if let meal = read.meal {
                    PillButton(title: read.button, theme: theme, size: .wide) { quick(m, [meal], "Meal added.") }.padding(.top, 16)
                }
                Text("Average values for each food.").studio(12, 400).foregroundStyle(theme.dim).padding(.top, 10)
            }
        }
        .padding(.top, 21)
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
    private func chip(_ t: String, _ sub: String, filled: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t).studio(15, 500)
                Text(sub).studio(11.5, 400).opacity(filled ? 0.7 : 0.75)
            }
            .foregroundStyle(filled ? theme.paper : theme.ink)
            .padding(.horizontal, 18).frame(height: 50, alignment: .leading)
            .background(Capsule().fill(filled ? theme.ink : .clear))
            .overlay(Capsule().strokeBorder(filled ? theme.ink : theme.line, lineWidth: 1)).contentShape(Capsule())
        }
        .buttonStyle(.studio)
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
        picked = f; serve = 0; count = 1; food = nil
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
    private func applyFood() {
        guard let i = food else { return }
        let f = MealSheet.foods[i]
        name = MealSheet.foodName(f.name, mult); cal = JS.str(JS.round(f.cal * mult)); pro = JS.str(JS.round(f.p * mult)); msg = nil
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
    private func quick(_ m: MealSheet, _ add: [MealSheet.Meal], _ say: String) {
        put(m.quick(add, on: dayPick ?? opened ?? app.day.today, nowMs: Date().timeIntervalSince1970 * 1000), say)
    }
    private func put(_ w: RecordWrite, _ say: String) {
        // Undo puts the day's meals back as they were.
        let old: JSONValue? = app.records[w.key]
        app.write([w])
        app.sheet = nil
        app.showToast(say, undo: { [app] in app.write([(key: w.key, value: old)]) })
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
        func opt(_ s: String) -> Double? { Int(s.trimmingCharacters(in: .whitespaces)).flatMap { $0 >= 0 ? Double($0) : nil } }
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
        app.showToast(wasEdit ? "Meal updated." : day == app.day.today ? "Meal saved." : "Meal saved to " + (day == Day.shift(app.day.today, -1) ? "yesterday" : label) + ".")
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

    var body: some View {
        let theme = app.theme
        let s = TargetsSheet(day: app.day, records: app.records, content: app.content)
        VStack(alignment: .leading, spacing: 0) {
            Text("BODY WEIGHT").kicker().foregroundStyle(theme.dim).padding(.top, 21)
            HStack(spacing: 8) {
                ForEach(TargetsSheet.goals, id: \.key) { g in goalPill(g.key, g.label, on: g.key == s.goal, theme) }
            }
            .padding(.top, 9)
            Text(s.goalLine).studio(15, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            Text(s.learnedLine).studio(13, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            Text("YOUR OWN NUMBERS").kicker().foregroundStyle(theme.dim).padding(.top, 30)
            Text("Leave a box empty and it is worked out for you.").studio(13, 400).foregroundStyle(theme.dim).padding(.top, 6)
            field("Calories a day", "Automatic, " + groupedNumber(s.targets.cal), box($cal, s.cal), .numberPad, theme).padding(.top, 17)
            field("Protein, g", "Automatic, " + JS.str(s.targets.protein), box($pro, s.protein), .numberPad, theme).padding(.top, 17)
            field("Water, L", "Automatic, " + toFixed(s.targets.water / 1000, 1), box($wat, s.water), .decimalPad, theme).padding(.top, 17)
            if let msg { Text(msg).studio(13, 500).foregroundStyle(theme.bad).padding(.top, 8) }
            PillButton(title: "Save", theme: theme, size: .wide) { save(s) }.padding(.top, 22)
        }
    }

    private func box(_ v: Binding<String?>, _ kept: String) -> Binding<String> {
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

/// The charge sheet: Recover's band with the title, what is left with its band, the day as one
/// bar (what is left, each thing that took some, the mark where you woke), the same as rows, then
/// what pushed the morning's number up and pulled it down.
struct ChargeWhyView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let theme = app.theme
        let w = ChargeWhy(app.readings)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Today\u{2019}s Charge").studio(30, 300, tracking: -1.5).foregroundStyle(theme.on(.recover).ink)
                Spacer()
                CloseButton(theme: theme.on(.recover)) { app.sheet = nil }
            }
            .padding(.horizontal, gutter).frame(height: 80)
            .background(theme.band(.recover))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    figure(w, theme).padding(.horizontal, gutter).padding(.top, 30)
                    if let b = w.bar { WhyBar(theme: theme, bar: b).padding(.horizontal, gutter).padding(.top, 10) }
                    VStack(spacing: 0) {
                        ForEach(Array(w.rows.enumerated()), id: \.offset) { _, r in
                            HStack(spacing: 0) {
                                // The row's own part of the bar, in the same shade; "Woke with" is the bar's mark.
                                WhySwatch(theme: theme, shade: r.shade, gain: r.value.hasPrefix("+")).frame(width: 14, alignment: .leading)
                                Text(r.label).studio(13, 500).padding(.leading, 6)
                                Spacer()
                                Text(r.value).studio(13, 500)
                            }
                            .foregroundStyle(theme.ink).frame(height: 30)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, gutter).padding(.top, 12)
                    if w.hasWhy {
                        HStack(alignment: .top, spacing: 22) {
                            column("Pushing it up", w.up, theme)
                            column("Pulling it down", w.down, theme)
                        }
                        .padding(.horizontal, 22).padding(.top, 6)
                        if let t = w.tagNote { Text(t).studio(13, 400).foregroundStyle(theme.dim).padding(.horizontal, 22).padding(.top, 12) }
                    }
                    Spacer(minLength: 60)
                }
                .background(alignment: .top) {
                    LinearGradient(colors: [theme.band(.recover), theme.paper], startPoint: .top, endPoint: .bottom).frame(height: 60)
                }
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity).frame(height: 522.5, alignment: .top)
        .background(theme.paper.ignoresSafeArea(edges: .bottom))
    }

    /// What is left, large, with its band beside it.
    private func figure(_ w: ChargeWhy, _ theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(w.value.map(JS.str) ?? "\u{2013}").studio(72, 300, tracking: -3).foregroundStyle(theme.ink)
            if let b = w.band { BandPill(mark: b, theme: theme, dot: true) }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice("Charge", w.value.map(JS.str) ?? "not yet", w.band?.label))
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
                    Button { done(m) } label: {
                        Text("DONE").studio(11.5, 500, tracking: 2.3).foregroundStyle(theme.paper)
                            .frame(maxWidth: .infinity).frame(height: 54).background(Capsule().fill(theme.ink))
                    }
                    .buttonStyle(.studio).accessibilityLabel("Done").padding(.top, 22)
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
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    Text(JS.str(c)).studio(76, 400, tracking: -1).foregroundStyle(theme.ink).frame(height: 70)
                    if let b = s.band { BandPill(mark: b, theme: theme, outline: true) }
                }
                .padding(.top, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Charge, \(JS.str(c))" + (s.band.map { ", " + $0.label } ?? ""))
                if let say = s.say { Text(say).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 12) }
            }
            HStack(alignment: .top, spacing: 0) {
                cell(s.sleep, nil, s.sleepLabel, theme).frame(width: 120, alignment: .leading)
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
