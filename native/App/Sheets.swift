import SwiftUI
import AppCore
import Engine
import StoreCore

/* The sheets behind the big buttons, in the old app's Studio look: the short sheet from the bottom
   (Add water, Log a meal: paper, round top corners, a small title in capitals and a round close
   button), and the taller ones in Recover's colour (See why: the charge sheet; This morning: the
   check-in). What they show and write comes from AppCore (WaterSheet, MealSheet, ChargeWhy,
   MorningCheckIn). */
enum AppSheet: Equatable { case meal, water, why, checkin(editNight: Bool), mind, howTo(String) }

struct SheetHost: View {
    @Environment(AppModel.self) private var app
    let sheet: AppSheet
    @State private var toast: String? = nil

    var body: some View {
        let theme = app.theme
        ZStack(alignment: .bottom) {
            // The scrim is RootView's (SheetScrim), so it fades while the panel springs.
            Color.clear
            switch sheet {
            case .water: BottomSheet(title: "Add water", theme: theme) { WaterSheetView(toast: $toast) }
            case .meal: BottomSheet(title: "Log a meal", theme: theme, tall: true) { MealSheetView(toast: $toast) }
            case .why: ChargeWhyView()
            case .checkin(let edit): CheckInView(editNight: edit)
            case .mind: BottomSheet(title: "Meditate", theme: theme, bottom: 22) { MindTimerView() }
            case .howTo(let name): HowToSheet(name: name) { app.sheet = nil }
            }
        }
        // Paper under the panel, so the spring's overshoot never lifts it clear of the bottom edge.
        .background(alignment: .bottom) { theme.paper.frame(height: 64).offset(y: 64).ignoresSafeArea() }
        .overlay(alignment: .bottom) { if let t = toast { Toast(text: t, theme: theme) } }
    }
}

/// Paper from the bottom, round top corners, the title in capitals and a round close button.
struct BottomSheet<Content: View>: View {
    @Environment(AppModel.self) private var app
    let title: String
    let theme: Theme
    var tall = false
    /// Space under the content (the web's Meditate sheet sits 22 pt off the bottom edge).
    var bottom: CGFloat = 37
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).sheetTitleRise()
                Spacer()
                CloseButton(theme: theme, size: 40) { app.sheet = nil }
            }
            .padding(.top, 16).padding(.horizontal, 18)
            if tall {
                ScrollView { content().padding(.horizontal, 18).padding(.bottom, 40) }.scrollIndicators(.hidden)
            } else {
                content().padding(.horizontal, 18).padding(.bottom, bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: tall ? 704.5 : nil, alignment: .top)
        .background(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30).fill(theme.paper).ignoresSafeArea(edges: .bottom))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30).stroke(theme.ink.opacity(0.12), lineWidth: 1).ignoresSafeArea(edges: .bottom))
    }
}

struct CloseButton: View {
    let theme: Theme
    var size: CGFloat = 40
    var bold = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Circle().strokeBorder(theme.ink.opacity(0.45), lineWidth: 1).frame(width: size, height: size)
                .overlay(CrossMark().stroke(theme.ink, style: StrokeStyle(lineWidth: bold ? 2.6 : 2, lineCap: .round)).frame(width: bold ? 11 : 14, height: bold ? 11 : 14))
                .contentShape(Circle())
        }
        .buttonStyle(.studio)
    }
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
    @Binding var toast: String?
    var body: some View {
        let theme = app.theme
        let water = app.records.object("fuel:\(app.day.today)")?.number("water") ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(WaterSheet.say(water)).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 11)
            HStack(spacing: 8) {
                ForEach(WaterSheet.picks, id: \.self) { a in
                    Button {
                        let r = WaterSheet.add(a, records: app.records, today: app.day.today)
                        app.write([r.write])
                    } label: {
                        VStack(spacing: 2) {
                            Text((a < 0 ? "\u{2212}" : "+") + JS.str(abs(a))).studio(16, 500)
                            Text("ml").studio(11, 500)
                        }
                        .foregroundStyle(theme.ink).frame(maxWidth: .infinity).frame(height: 55)
                        .overlay(Rectangle().strokeBorder(theme.line, lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                }
            }
            .padding(.top, 12)
        }
    }
}

// MARK: Meditate

/// mindTimerSheet: How long?, then the clock and a bar, Stop; a minute or more is logged.
/// The run is kept (pm.mindRun) so a timer that ends while the app is away is logged on return.
struct MindTimerView: View {
    @Environment(AppModel.self) private var app
    @State private var dur = 10
    @State private var endAt: Double? = nil
    @State private var started = 0.0
    @State private var ended: (title: String, line: String)? = nil
    private var nowMs: Double { Date().timeIntervalSince1970 * 1000 }

    var body: some View {
        let theme = app.theme
        VStack(alignment: .leading, spacing: 0) {
            if let e = ended {
                Text(e.title).studio(56, 200, tracking: -2.2).padding(.top, 18)
                Text(e.line).studio(15, 500).padding(.top, 8)
                PillButton(title: "Close", theme: theme, height: 54, padding: 0, size: 13, tracking: 1.56, fullWidth: true) { app.sheet = nil }
                    .padding(.top, 22)
            } else if let end = endAt {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let left = end - nowMs
                    VStack(alignment: .leading, spacing: 0) {
                        Text(MindTimer.clock(left)).studio(56, 200, tracking: -2.2).monospacedDigit()
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(theme.line)
                                Rectangle().fill(theme.ink).frame(width: g.size.width * max(0, min(1, 1 - left / Double(dur * 60000))))
                            }
                        }
                        .frame(height: 3).padding(.top, 10)
                    }
                    .onChange(of: left <= 0) { _, done in if done { finish(Double(dur), auto: true) } }
                }
                .padding(.top, 18)
                Text("Follow your breath.").studio(15, 500).padding(.top, 14)
                pick("Stop", on: false) { finish(((nowMs - started) / 60000).rounded(.down), auto: false) }.padding(.top, 14)
            } else {
                Text("How long?").studio(15, 500).padding(.top, 11)
                HStack(spacing: 8) {
                    ForEach(MindTimer.picks, id: \.self) { v in pick("\(v) min", on: v == dur) { dur = v } }
                }
                .padding(.top, 12)
                PillButton(title: "Start", theme: theme, height: 54, padding: 0, size: 13, tracking: 1.56, fullWidth: true) {
                    started = nowMs; endAt = started + Double(dur) * 60000
                    UserDefaults.standard.set(["endAt": endAt!, "dur": dur], forKey: "pm.mindRun")
                    Reminders.shared.mindBell(atMs: endAt!, minutes: dur)
                    UIApplication.shared.isIdleTimerDisabled = true
                }
                .padding(.top, 14)
            }
        }
        .foregroundStyle(theme.ink)
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func pick(_ t: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        let theme = app.theme
        return Button(action: act) {
            Text(t).studio(16, 500).foregroundStyle(on ? theme.paper : theme.ink)
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(RoundedRectangle(cornerRadius: on ? 12 : 0).fill(on ? theme.ink : Color.clear))
                .overlay(Rectangle().strokeBorder(on ? Color.clear : theme.line, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
    }

    private func finish(_ min: Double, auto: Bool) {
        guard ended == nil else { return }
        UserDefaults.standard.removeObject(forKey: "pm.mindRun")
        // Stopped early the bell is not wanted; ended on its own it has rung or is about to.
        if !auto { Reminders.shared.mindUnbell() }
        UIApplication.shared.isIdleTimerDisabled = false
        if min >= 1, let w = MindTimer.log(min, src: "timer", records: app.records, today: app.day.today, nowMs: nowMs) { app.write([w]); if auto { Haptics.play(.thud) } }
        ended = MindTimer.ended(min)
        endAt = nil
    }

    /// mindResume: a run that ended while the app was away is logged in full.
    @MainActor static func resume(_ app: AppModel) {
        guard let run = UserDefaults.standard.dictionary(forKey: "pm.mindRun"), let end = run["endAt"] as? Double, let dur = run["dur"] as? Int else { return }
        guard Date().timeIntervalSince1970 * 1000 >= end else { return }
        UserDefaults.standard.removeObject(forKey: "pm.mindRun")
        if let w = MindTimer.log(Double(dur), src: "timer", records: app.records, today: app.day.today, nowMs: end) { app.write([w]) }
    }
}

// MARK: Log a meal

struct MealSheetView: View {
    @Environment(AppModel.self) private var app
    @Binding var toast: String?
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

    var body: some View {
        let theme = app.theme
        let m = MealSheet(day: app.day, records: app.records)
        let day = dayPick ?? app.day.today
        let ms = m.meals(day)
        VStack(alignment: .leading, spacing: 0) {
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
                        chip("Same as yesterday", m.yesterdayLine, filled: true, theme) {
                            quick(m, m.yesterday, m.yesterday.count > 1 ? "Yesterday\u{2019}s meals added." : "Meal added.")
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
            field("What was it?", m.defaultName, $name, .default, theme).padding(.top, m.saved.isEmpty && m.recent.isEmpty && m.yesterday.isEmpty && !m.showFoods ? 21 : 17)
            field("Calories", "e.g. 600", $cal, .numberPad, theme).padding(.top, 17)
            if let msg { Text(msg).studio(13, 500).foregroundStyle(Color(hex: 0xC43D3D)).padding(.top, 6) }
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
                    Text("More: carbs, fat, day").studio(13, 500).underline().foregroundStyle(theme.ink.opacity(0.75))
                }
                .buttonStyle(.studio).padding(.top, 13)
            }
            Button { save(m, day) } label: {
                Text((editIdx != nil ? "Save changes" : "Save meal").uppercased()).studio(12, 500, tracking: 1.8)
                    .foregroundStyle(theme.paper).frame(maxWidth: .infinity).frame(height: 54)
                    .background(Capsule().fill(theme.ink))
            }
            .buttonStyle(.studio).padding(.top, 15)
            if !ms.isEmpty {
                label(day == app.day.today ? "Logged today" : "Logged that day", theme).padding(.top, 25)
                VStack(spacing: 8) {
                    ForEach(Array(ms.enumerated()), id: \.offset) { i, x in logged(m, day, i, x, theme) }
                }
                .padding(.top, 9)
            }
        }
    }

    private func label(_ t: String, _ theme: Theme) -> some View {
        Text(t.uppercased()).studio(11, 500, tracking: 0.4).foregroundStyle(theme.ink.opacity(0.62))
    }
    private func chip(_ t: String, _ sub: String, filled: Bool, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t).studio(15, 500)
                Text(sub).studio(11.5, 400).opacity(filled ? 0.7 : 0.75)
            }
            .foregroundStyle(filled ? theme.paper : theme.ink)
            .padding(.horizontal, 13).frame(height: 50, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(filled ? theme.ink : .clear))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.ink, lineWidth: 1))
        }
        .buttonStyle(.studio)
    }
    private func stepButton(_ t: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).studio(18, 500).foregroundStyle(theme.ink).frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(theme.line, lineWidth: 1))
        }
        .buttonStyle(.studio)
    }
    private func field(_ title: String, _ placeholder: String, _ text: Binding<String>, _ kb: UIKeyboardType, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).studio(13, 500).foregroundStyle(theme.ink)
            TextField("", text: text, prompt: Text(placeholder).foregroundColor(theme.ink.opacity(0.32)))
                .font(Inter.font(17, 400)).foregroundStyle(theme.ink).keyboardType(kb)
                .padding(.horizontal, 14).frame(height: 45)
            Rectangle().fill(theme.line).frame(height: 1)
        }
    }
    private func logged(_ m: MealSheet, _ day: String, _ i: Int, _ x: MealSheet.Meal, _ theme: Theme) -> some View {
        HStack(spacing: 0) {
            Button { edit(i, x) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(x.n).studio(15, 500)
                    Text(x.macros).studio(12.5, 500)
                }
                .foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            Button { app.write([m.toggleFav(x)]) } label: {
                StarShape().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                    .background(StarShape().fill(m.isFav(x) ? theme.ink : .clear)).frame(width: 18, height: 18).frame(width: 46, height: 46)
            }
            .buttonStyle(.studio)
            Button { remove(m, day, i) } label: {
                CrossMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round)).frame(width: 11, height: 11).frame(width: 46, height: 46)
            }
            .buttonStyle(.studio)
        }
        .padding(.leading, 13).padding(.trailing, 2).frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 14).fill(theme.mode == .white ? Color.white : theme.ink.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(theme.ink.opacity(0.08), lineWidth: 1))
        .background(editIdx == i ? RoundedRectangle(cornerRadius: 14).stroke(theme.ink, lineWidth: 2) : nil)
    }

    private func applyFood() {
        guard let i = food else { return }
        let f = MealSheet.foods[i]
        name = MealSheet.foodName(f.name, mult); cal = JS.str(JS.round(f.cal * mult)); pro = JS.str(JS.round(f.p * mult)); msg = nil
    }
    private func edit(_ i: Int, _ x: MealSheet.Meal) {
        editIdx = i; name = x.n; cal = JS.str(x.cal); pro = x.p.map(JS.str) ?? ""; carb = x.c.map(JS.str) ?? ""; fat = x.f.map(JS.str) ?? ""
        if x.c != nil || x.f != nil { more = true }
        msg = nil
    }
    private func show(_ t: String) {
        toast = t
        Task { try? await Task.sleep(nanoseconds: 2_400_000_000); if toast == t { toast = nil } }
    }
    private func quick(_ m: MealSheet, _ add: [MealSheet.Meal], _ say: String) {
        app.write([m.quick(add, on: dayPick ?? app.day.today, nowMs: Date().timeIntervalSince1970 * 1000)])
        app.sheet = nil; app.showToast(say)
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
            msg = Int(cal.trimmingCharacters(in: .whitespaces)) == nil ? "Add the calories." : "Calories need to be 1 or more."; return
        }
        func opt(_ s: String) -> Double? { Int(s.trimmingCharacters(in: .whitespaces)).flatMap { $0 >= 0 ? Double($0) : nil } }
        let n = name.trimmingCharacters(in: .whitespaces)
        let meal = MealSheet.Meal(n: n.isEmpty ? m.defaultName : n, cal: Double(v), p: opt(pro), c: opt(carb), f: opt(fat))
        let wasEdit = editIdx != nil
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

/// Chips that wrap onto the next line.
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

/// The charge sheet: Recover's band with the title, the ring with what is left and its band,
/// what you woke with and each drain, then what pushes the number up and pulls it down.
struct ChargeWhyView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let theme = app.theme
        let w = ChargeWhy(app.readings)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Today's charge").studio(30, 300, tracking: -1.2).foregroundStyle(theme.ink)
                Spacer()
                CloseButton(theme: theme, size: 42, bold: true) { app.sheet = nil }
            }
            .padding(.leading, 23).padding(.trailing, 22).frame(height: 80)
            .background(theme.band(.recover))
            Rule(theme: theme)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ring(w, theme).frame(width: 192, height: 192).padding(.leading, 73).padding(.top, 36)
                    VStack(spacing: 0) {
                        ForEach(w.rows, id: \.label) { r in
                            HStack(spacing: 0) {
                                DrainIcon(kind: r.icon).stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round)).frame(width: 15, height: 15).frame(width: 26)
                                Text(r.label).studio(13, 500).padding(.leading, 6)
                                Spacer()
                                Text(r.value).studio(13, 500)
                            }
                            .foregroundStyle(theme.ink).frame(height: 30)
                        }
                    }
                    .padding(.leading, 31).padding(.trailing, 35).padding(.top, 8)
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
                    LinearGradient(colors: [theme.band(.recover), theme.paper], startPoint: .top, endPoint: .bottom).frame(height: 44)
                }
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity).frame(height: 522.5, alignment: .top)
        .background(theme.paper.ignoresSafeArea(edges: .bottom))
    }

    private func ring(_ w: ChargeWhy, _ theme: Theme) -> some View {
        ZStack {
            Circle().stroke(theme.ink.opacity(0.2), lineWidth: 9)
            Circle().trim(from: 0, to: (w.value ?? 0) / 100).stroke(theme.ink, style: StrokeStyle(lineWidth: 9))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 4) {
                Text(w.value.map(JS.str) ?? "\u{2013}").studio(56, 500, tracking: -1).foregroundStyle(theme.ink)
                if let b = w.band { SheetBandPill(mark: b, filled: true) }
            }
            .offset(y: 8)
        }
        .padding(4.5)
    }

    private func column(_ title: String, _ ds: [ChargeWhy.Driver], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).studio(10, 500, tracking: 0.3).foregroundStyle(theme.ink).frame(height: 18)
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
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The band's pill: a dot and the word, white on the band's colour (or outlined in its colour).
struct SheetBandPill: View {
    let mark: Band.Mark
    var filled = true
    static func color(_ k: String) -> Color {
        switch k {
        case "strong": return Color(hex: 0x0F8F68)
        case "good": return Color(hex: 0x2F9A62)
        case "below": return Color(hex: 0xC2780E)
        case "low": return Color(hex: 0xE5342A)
        default: return Color(hex: 0x6B6B6B)
        }
    }
    var body: some View {
        let c = Self.color(mark.k)
        HStack(spacing: 6) {
            if filled { Circle().fill(Color.white).frame(width: 6, height: 6) }
            Text(filled ? mark.label : mark.label.uppercased()).studio(filled ? 11 : 12, 500, tracking: filled ? 0 : 1.2)
        }
        .foregroundStyle(filled ? Color.white : (mark.k == "low" ? Color(hex: 0xC43D3D) : c))
        .padding(.horizontal, filled ? 10 : 11).frame(height: filled ? 19 : 25)
        .background(Capsule().fill(filled ? c : .clear))
        .overlay(filled ? nil : Capsule().strokeBorder(Color.primary.opacity(0.9), lineWidth: 1))
    }
}

/// The small symbols beside the charge rows: sleep (z), a lift, a run, steps, a drain.
struct DrainIcon: Shape {
    let kind: String
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        var p = Path()
        switch kind {
        case "sleep":
            p.move(to: pt(2, 20)); p.addLine(to: pt(7, 20)); p.move(to: pt(12, 20)); p.addLine(to: pt(20, 20))
            p.move(to: pt(12, 14)); p.addLine(to: pt(20, 14)); p.move(to: pt(14, 3)); p.addLine(to: pt(19, 3)); p.addLine(to: pt(14, 9)); p.addLine(to: pt(19, 9))
        case "strength":
            p.move(to: pt(3, 12)); p.addLine(to: pt(21, 12)); p.move(to: pt(6, 8)); p.addLine(to: pt(6, 16)); p.move(to: pt(18, 8)); p.addLine(to: pt(18, 16))
        case "run":
            p.addEllipse(in: CGRect(origin: pt(13, 2), size: CGSize(width: 4 * s, height: 4 * s)))
            p.move(to: pt(6, 21)); p.addLine(to: pt(10, 14)); p.addLine(to: pt(14, 16)); p.addLine(to: pt(16, 21)); p.move(to: pt(10, 14)); p.addLine(to: pt(12, 8)); p.addLine(to: pt(17, 11))
        default:
            p.move(to: pt(12, 3)); p.addLine(to: pt(12, 17)); p.move(to: pt(6, 12)); p.addLine(to: pt(12, 18)); p.addLine(to: pt(18, 12))
        }
        return p
    }
}

// MARK: This morning

/// The morning check-in: the night (when it is not in), alcohol, illness, the tags and Done; with
/// the charge and last night at the top once the night is in, and the check-in streak.
struct CheckInView: View {
    @Environment(AppModel.self) private var app
    let editNight: Bool
    @State private var manual = false
    @State private var hours = ""
    @State private var wake = ""
    @State private var rhr = ""
    @State private var touched: Set<String> = []
    @State private var tapped: [String: String] = [:]
    @State private var nightChanged = false
    /// Done counts today first: the day count rolls up and pops, the row swells, then it saves.
    @State private var counted: Int? = nil
    @State private var pulse = 0
    @State private var busy = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let theme = app.theme
        let m = app.model("checkin:\(editNight)") { [editNight] inp in MorningCheckIn(day: inp.day, records: inp.records, content: inp.content, editNight: editNight) }
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Spacer(); CloseButton(theme: theme, size: 42, bold: true) { close() } }
                        .padding(.top, 14)
                    Text("This morning").studio(34, 300, tracking: -1.36).foregroundStyle(theme.ink).padding(.top, 1)
                    Rule(theme: theme).padding(.top, 9)
                    if let s = m.summary {
                        summary(s, theme).padding(.top, 25)
                            .task {
                                // CELEBRATE: a green Charge (Good or Strong) rains, once a day.
                                if let b = s.band, b.k == "good" || b.k == "strong" { app.celebrateOnce(Celebration.chargeKey(day: app.day.today)) }
                            }
                    }
                    Rule(theme: theme).padding(.top, m.summary != nil ? 20 : 16)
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
                    if m.askNight { night(m, theme) }
                    q("Alcohol last night", theme).padding(.top, 18)
                    dots("alcohol", MorningCheckIn.alcohol, m, theme).padding(.top, 5)
                    q("Illness", theme).padding(.top, 18)
                    dots("unwell", MorningCheckIn.unwell, m, theme).padding(.top, 5)
                    q("Anything else?", theme).padding(.top, 18)
                    HStack(spacing: 8) {
                        ForEach(MorningCheckIn.tags, id: \.0) { f, t in
                            let on = m.tagOn(f)
                            Button {
                                app.write([MorningCheckIn.set([(f, on ? nil : "1")], records: app.records, today: app.day.today)]); nightChanged = true
                            } label: { pill(t, on: on, height: 33, size: 13, theme) }
                            .buttonStyle(.studio)
                        }
                    }
                    .padding(.top, 5)
                    Button { done(m) } label: {
                        Text("DONE").studio(11.5, 500, tracking: 2.3).foregroundStyle(theme.paper)
                            .frame(maxWidth: .infinity).frame(height: 40).background(Capsule().fill(theme.ink))
                    }
                    .buttonStyle(.studio).padding(.top, 22)
                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 22)
                .padding(.top, geo.safeAreaInsets.top)
                .background(alignment: .top) {
                    BandBackground(color: theme.band(.recover), paper: theme.paper, solidEnd: geo.safeAreaInsets.top + 100, fadeEnd: geo.safeAreaInsets.top + 125)
                }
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
                    if let b = s.band { SheetBandPill(mark: b, filled: false).foregroundStyle(theme.ink) }
                }
                .padding(.top, 8)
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
    }
    private func q(_ t: String, _ theme: Theme) -> some View {
        Text(t.uppercased()).studio(10.5, 500, tracking: 1.4).foregroundStyle(theme.ink)
    }
    private func pill(_ t: String, on: Bool, height: CGFloat, size: CGFloat, _ theme: Theme) -> some View {
        Text(t).studio(size, 500).foregroundStyle(on ? theme.paper : theme.ink)
            .padding(.horizontal, 15).frame(height: height)
            .background(Capsule().fill(on ? theme.ink : .clear))
            .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1))
    }
    private func dots(_ f: String, _ opts: [(String, String)], _ m: MorningCheckIn, _ theme: Theme) -> some View {
        let cur = tapped[f] ?? m.picked(f)
        return HStack(spacing: 8) {
            ForEach(opts, id: \.0) { v, t in
                Button {
                    tapped[f] = v
                    app.write([MorningCheckIn.set([(f, v)], records: app.records, today: app.day.today)])
                    if f == "unwell" { nightChanged = true }
                } label: { pill(t, on: cur == v, height: 35, size: 14, theme) }
                .buttonStyle(.studio)
            }
        }
    }

    /// Last night, when it is not in: Apple Health first, typing folded away behind a button.
    @ViewBuilder private func night(_ m: MorningCheckIn, _ theme: Theme) -> some View {
        let health = HealthReader.shared
        VStack(alignment: .leading, spacing: 0) {
            q("Last night", theme).padding(.top, 18)
            if !editNight {
                Text(health.connected
                     ? "Last night isn\u{2019}t in Apple Health yet. The Oura app puts it there when it syncs: open Oura, then come back and this fills itself in."
                     : "Let Apple Health fill this in: your sleep, wake time and resting heart rate from your Oura and Garmin.")
                    .studio(13, 400).foregroundStyle(theme.dim).padding(.top, 8)
                if !health.connected {
                    PillButton(title: "Connect Apple Health", theme: theme, height: 36, padding: 16) {
                        Task { await health.connect(); await health.sync(app) }
                    }
                    .padding(.top, 10)
                }
            }
            if !(manual || editNight) {
                Button { manual = true; prefill(m) } label: {
                    Text("Type it in instead").studio(13, 500).foregroundStyle(theme.ink)
                        .padding(.horizontal, 14).frame(height: 34).overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
                }
                .buttonStyle(.studio).padding(.top, 10)
            } else {
                HStack(spacing: 10) {
                    nightField($hours, "7 h 30", "hours", "durationHrs", .decimalPad, theme)
                    nightField($wake, "06:45", "woke", "wakeClock", .numbersAndPunctuation, theme)
                    nightField($rhr, "52", "rhr", "restingHR", .numberPad, theme)
                }
                .padding(.top, 10)
                .onAppear { if hours.isEmpty && wake.isEmpty && rhr.isEmpty { prefill(m) } }
                if m.usualWake == nil && !editNight {
                    Text("Your wake time sets your sleep rhythm.").studio(12, 400).foregroundStyle(theme.dim).padding(.top, 6)
                }
            }
        }
    }
    private func nightField(_ t: Binding<String>, _ ph: String, _ unit: String, _ f: String, _ kb: UIKeyboardType, _ theme: Theme) -> some View {
        HStack(spacing: 4) {
            TextField("", text: t, prompt: Text(ph).foregroundColor(theme.ink.opacity(0.32)))
                .font(Inter.font(16, 500)).foregroundStyle(theme.ink).keyboardType(kb)
                .onChange(of: t.wrappedValue) { touched.insert(f) }
            Text(unit).studio(11, 500).foregroundStyle(theme.dim)
        }
        .padding(.horizontal, 10).frame(height: 40)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(theme.line, lineWidth: 1))
    }
    private func prefill(_ m: MorningCheckIn) {
        let e = m.entry
        if editNight, let h = e?.number("durationHrs") { hours = MorningCheckIn.hm(h) } else if let h = m.usualHours { hours = MorningCheckIn.hm(h) }
        if editNight, let w = e?.string("wakeClock") { wake = w } else if let w = m.usualWake { wake = w }
        if editNight, let r = e?.number("restingHR") { rhr = JS.str(r) }
        touched = []
    }
    /// "7 h 30" or "7.5" as hours.
    private func hoursValue(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let r = t.range(of: #"^(\d+)\s*h\s*(\d+)?"#, options: .regularExpression) {
            let parts = t[r].split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
            return JS.str((parts.first ?? 0) + (parts.count > 1 ? parts[1] / 60 : 0))
        }
        return Double(t).map(JS.str)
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
        if !m.todayDone && !reduce && !MotionShots.still {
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
    private func save(_ m: MorningCheckIn) {
        var fields: [(String, String?)] = []
        if m.askNight && (manual || editNight) {
            let guessed = !touched.contains("durationHrs") && !editNight
            if let h = hoursValue(hours) { fields.append(("durationHrs", h)); fields.append(("sleepEst", guessed ? "1" : nil)) }
            if !wake.isEmpty { fields.append(("wakeClock", wake)) }
            if let r = Double(rhr) { fields.append(("restingHR", JS.str(r))) }
        }
        for f in ["alcohol", "unwell"] { fields.append((f, tapped[f] ?? m.picked(f))) }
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
    private func close() {
        app.write([MorningCheckIn.asked(today: app.day.today, nowMs: Date().timeIntervalSince1970 * 1000)])
        app.sheet = nil
    }
}
