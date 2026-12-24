import Foundation
import Engine
import StoreCore

/* Fuel (the old app's Fuel tab, fuelPaint): Nutrition and Hydration, Today and Week. Today on
   Nutrition is one line of insight, Log meal, calories eaten against the day's target, protein,
   today's nudge (fuelNudge) and More details; Hydration is the litres against the target, the
   Hydration score and the water target. Week is a bar a day for the last seven days. */
public struct FuelScreen {
    public struct Row: Equatable {
        public var key: String, title: String, sub: String, value: String?
    }
    public struct Bars: Equatable {
        public var title: String, note: String
        public var values: [Double], labels: [String], target: Double, text: [String]
        /// Each day's own target (that day's training and heat), oldest first. `target`, the one
        /// line drawn, is their average, so no day is measured against today's training.
        public var dayTargets: [Double] = []
    }

    public let scores: Pillars.Scores
    public let targets: Pillars.Targets
    /// The first day anything was logged started mid-day: no verdict on it.
    public let firstDay: Bool
    public let nudge: (t: String, p: String)?
    public let ea: Pillars.EnergyAvail
    /// kg or lb (the per-kg targets read per lb).
    public let units: Units
    let days: [String]
    let week: [Pillars.Effective]
    /// What finishes the day, from mid-afternoon (WhatFits).
    public let fits: [WhatFits.Pick]
    let weekTargets: [Pillars.Targets]

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        units = Units(records)
        let p = Pillars(day: day, records: records, content: content)
        scores = p.scores()
        targets = scores.t
        firstDay = !records.keys(prefix: "fuel:").contains { k in
            let d = String(k.dropFirst(5)); return d.count == 10 && d < day.today }
        ea = p.energyAvail7()
        fits = WhatFits(day: day, records: records, content: content).picks
        days = day.lastSevenDays
        week = days.map { p.eaten($0) }
        let todayT = scores.t
        weekTargets = days.map { $0 == day.today ? todayT : p.targets($0) }
        // BEFORE AND AFTER A BIG SESSION (the old app's fuelNudge, tied to when the session is):
        // a morning session gets a snack before rather than a meal 2 to 3 h ahead; after it,
        // protein and carbs within 2 h; later, tomorrow's long or hard run asks for carbs at dinner;
        // a rest day spreads protein out.
        let t = targets
        let dt = p.dayType(day.today)
        let done = p.logged.filter { $0.date == day.today && $0.type != "mobility" }
        let last = done.reduce(0.0) { max($0, $1.timestamp ?? 0) }
        let pg = (t.weight ?? 0) > 0 ? max(20, JS.round(0.4 * t.weight! / 5) * 5) : 25
        let hour = day.hour
        let tomorrow = p.dayType(Day.shift(day.today, 1))
        let dinner: (String, String)? = hour >= 14 && (tomorrow == "long" || tomorrow == "quality")
            ? (tomorrow == "long" ? "Long run tomorrow" : "Hard run tomorrow", "Carbs with dinner tonight, a light breakfast before.") : nil
        var n: (String, String)? = nil
        if !done.isEmpty {
            n = (last != 0 && day.nowMs - last < 3 * 3_600_000) ? ("Session done", "\(JS.str(pg)) g protein and some carbs in the next 2 h.") : dinner
        } else {
            let slots = ["am", "pm"].filter { sl in records.object("weekplan:\(day.today):\(sl)").map { ($0.string("type") ?? "rest") != "rest" } ?? false }
            let soon = slots.first == "am" && hour < 11
            let before = soon ? "A carb snack 30 to 60 min before" : "Carbs 2 to 3 h before"
            let runMin = p.daySessions(day.today).filter { $0.type == "run" }.map { Pillars.sessionHours($0) * 60 }.max() ?? 0
            if runMin >= 75 { n = ("Long run today", soon ? "A carb snack before, then 30 to 60 g carbs an hour." : "Take 30 to 60 g carbs an hour, and drink to thirst.") }
            else if dt == "long" { n = ("Long run today", before + ", protein after.") }
            else if dt == "quality" { n = ("Hard run today", before + ", protein after.") }
            else if dt == "heavy" { n = ("Heavy lift today", (soon ? before : "A carb meal 2 to 3 h before") + ", \(JS.str(pg)) g protein after.") }
            else if let d = dinner { n = d }
            else if dt == "rest" { n = ("Rest day", "Protein over 3 to 4 meals, about \(JS.str(pg)) g each.") }
        }
        nudge = n.map { (t: $0.0, p: $0.1) }
    }

    var eff: Pillars.Effective { scores.eff }
    var calm: Bool { scores.early || firstDay }

    // MARK: Nutrition, today

    /// The line under the tab: the status's two halves as one ("Good start. Your scores …").
    public func insight(hydration: Bool) -> (text: String, band: Band.Mark?) {
        let s = status(hydration: hydration)
        let text = [s.t, s.p].filter { !$0.isEmpty }.joined(separator: ". ").replacingOccurrences(of: "..", with: ".")
        return (text, heroBand(hydration: hydration))
    }
    public func status(hydration hydra: Bool) -> (t: String, p: String) {
        let P = scores, cal = eff.cal, water = eff.water
        if cal == 0 && water == 0 { return ("Nothing logged yet", "Log a meal or some water.") }
        if P.early || (firstDay && (hydra ? water : cal) > 0) { return ("Good start", "Your score shows after a few days.") }
        if hydra {
            if water > 0, let b = Band.say("hydration", P.hydration) { return (b.t, b.p) }
            return ("No water logged yet", "Add a glass and this fills in.")
        }
        if cal == 0 { return ("No meals logged yet", "Log a meal and this fills in.") }
        if P.over { return ("Over target", "You are past today\u{2019}s calories.") }
        if P.ahead { return ("Ahead of pace", "Eating early is fine. Go lighter later.") }
        if let b = Band.say("fuel", P.fuel) { return (b.t, b.p) }
        return ("Logged", "Fills in as you log.")
    }
    func heroBand(hydration: Bool) -> Band.Mark? {
        if hydration { return Band.of(scores.hydration, early: calm, target: true) }
        if scores.over && scores.fuel != nil { return Band.Mark(k: "normal", label: "Over") }
        return Band.of(scores.fuel, early: calm, target: true)
    }

    /// The big figure: calories eaten, the day's target, what is left.
    public var calories: String { groupedNumber(eff.cal) }
    /// The day's Fuel target hit (CELEBRATE's fuelTargetHit), and the calories it counts.
    public var targetHit: Bool {
        Celebration.fuelTargetHit(cal: eff.cal, protein: eff.protein, hasProtein: eff.hasProtein, targetCal: targets.cal, targetProtein: targets.protein)
    }
    public var caloriesEaten: Double { eff.cal }
    public var calorieTarget: String { "/ " + groupedNumber(targets.cal) }
    /// Under the calorie target, when your own target is under the safe floor (Targets.floorWarning).
    public var floorNote: String? { targets.floorWarning }
    public var calorieFraction: Double { min(1, eff.cal / max(1, targets.cal)) }
    public var calorieSub: String { eff.cal > targets.cal ? "\(groupedNumber(eff.cal - targets.cal)) over" : "\(groupedNumber(max(0, targets.cal - eff.cal))) left" }
    public var proteinGrams: Double { eff.hasProtein ? JS.round(eff.protein) : 0 }
    /// "–" until a meal says its protein, as carbs: not tracked is not zero.
    public var protein: String { eff.hasProtein ? JS.str(proteinGrams) : "\u{2013}" }
    public var proteinTarget: String { " / \(groupedNumber(targets.protein)) g" }
    public var proteinFraction: Double { min(1, proteinGrams / max(1, targets.protein)) }

    /// The rows under the figure; `more` opens More details.
    /// `health`: nil where Apple Health is not offered; else whether it is connected.
    public func rows(hydration: Bool, more: Bool = false, health: Bool? = nil) -> [Row] {
        let P = scores
        if hydration {
            let hy = P.hydration
            return [Row(key: "hscore", title: "Hydration score", sub: hy != nil ? "Against your pace so far" : (P.early ? "Shows after a few days" : "Add water to see it"),
                        value: hy.map(JS.str) ?? ""),
                    Row(key: "targets", title: "Water target", sub: waterSub, value: nil)]
        }
        var out: [Row] = []
        // No weight yet: the target is an average person's, so say so before anything else.
        if targets.weight == nil && !targets.calOwn {
            out.append(Row(key: "weight", title: "Add your weight", sub: "Until then the target is for an average person", value: nil))
        }
        if let n = nudge { out.append(Row(key: "meal", title: n.t, sub: n.p, value: nil)) }
        if let f = fits.first { out.append(Row(key: "fits", title: "What fits", sub: f.name + " \u{00B7} " + f.sub, value: nil)) }
        if let pl = planRow { out.append(pl) }
        if eff.healthCal > 0 {
            out.append(Row(key: "fromhealth", title: "From Apple Health",
                           sub: "\(groupedNumber(eff.healthCal)) cal" + (eff.healthProtein > 0 ? " \u{00B7} \(JS.str(JS.round(eff.healthProtein))) g protein" : "")
                               + (eff.addedCal > 0 ? " \u{00B7} +\(groupedNumber(eff.addedCal)) cal logged here" : ""), value: nil))
        }
        let meals = eff.mealCount
        out.append(Row(key: "more", title: more ? "Fewer details" : "More details",
                       sub: meals > 0 ? "\(meals) meal\(meals > 1 ? "s" : ""), \(groupedNumber(eff.cal)) cal\(eff.fromHealth ? " with Health" : "")" : "Score, targets, macros", value: nil))
        if more {
            let sc = P.fuel
            out.append(Row(key: "score", title: "Fuel score", sub: sc != nil ? "Against your pace so far" : (P.early ? "Shows after a few days" : "Log a meal to see it"), value: sc.map(JS.str) ?? ""))
            // Energy availability only once it has a value (it feeds Charge either way); the body
            // trend lives under the weight chart on Progress.
            if let v = ea.ea { out.append(Row(key: "ea", title: "Energy availability", sub: "Last 7 days. 45 or more is ideal", value: JS.str(v))) }
            if let on = health {
                out.append(Row(key: "health", title: "Apple Health", sub: on ? "Food, water and weight" : "Bring in food, water and weight", value: on ? "On" : "Connect"))
            }
            out.append(Row(key: "targets", title: "Your targets", sub: targetsSub(hydration: false) + learnedSub, value: nil))
        }
        return out
    }
    /// macroCard: protein, carbs and fat as shares of their calories, today's if carbs or fat are
    /// logged, else the targets' split.
    public struct Macros: Equatable {
        public struct Part: Equatable { public var key: String, name: String, share: Double, pct: Int, grams: String }
        public var note: String
        public var parts: [Part]
    }
    public var macros: Macros {
        let tg = ["p": targets.protein, "c": targets.carbs, "f": targets.fat]
        let got = ["p": eff.protein, "c": eff.carbs, "f": eff.fat]
        let any = eff.hasCarbs || eff.hasFat
        let src = any ? got : tg
        let kc = ["p": src["p"]! * 4, "c": src["c"]! * 4, "f": src["f"]! * 9]
        var tot = kc["p"]! + kc["c"]! + kc["f"]!
        if tot == 0 { tot = 1 }
        let names = ["p": "Protein", "c": "Carbs", "f": "Fat"]
        return Macros(note: any ? "Logged today" : "Target split", parts: ["p", "c", "f"].map { k in
            let shown = any || (k == "p" && eff.hasProtein)
            return .init(key: k, name: names[k]!, share: kc[k]! / tot, pct: Whole.int(JS.round(100 * kc[k]! / tot)),
                         grams: (shown ? "\(JS.str(JS.round(got[k]!))) of " : "") + "\(JS.str(JS.round(tg[k]!))) g")
        })
    }

    public func targetsSub(hydration: Bool) -> String {
        hydration ? toFixed(targets.water / 1000, 1) + " L a day" : "\(groupedNumber(targets.cal)) cal \u{00B7} \(JS.str(targets.protein)) g protein"
    }
    /// " · +150 from your weigh-ins", once the target has corrected itself.
    var learnedSub: String {
        guard targets.learned != nil, !targets.calOwn, targets.adj != 0 else { return "" }
        return " \u{00B7} \(targets.adj > 0 ? "+" : "\u{2212}")\(groupedNumber(abs(targets.adj))) from your weigh-ins"
    }
    /// Water target's line: what training adds and why ("2.3 L + 0.9 L for your 95 min run at 24 °C").
    public var waterSub: String {
        guard targets.waterExtra > 0, !targets.waterWhy.isEmpty else { return targetsSub(hydration: true) }
        let base = targets.water - targets.waterExtra
        let why: String = (targets.waterWhy.hasPrefix("planned") ? "today\u{2019}s " + targets.waterWhy.dropFirst(8) : "your " + targets.waterWhy)
        // "at 24°" says its unit: "at 24 °C".
        return toFixed(base / 1000, 1) + " L + " + toFixed(targets.waterExtra / 1000, 1) + " L for " + why.replacingOccurrences(of: "\u{00B0}", with: " \u{00B0}C")
    }
    /// The day's training and what it asks for: "Long run day", carbs (and per kg) and protein per kg.
    public var planRow: Row? {
        guard !targets.dayLabel.isEmpty, targets.carbs > 0 else { return nil }
        // "Targets · heavy lift day": not a second "Heavy lift …" title under the meal tip.
        let title = "Targets \u{00B7} " + targets.dayLabel.lowercased()
        var sub = "\(groupedNumber(targets.carbs)) g carbs"
        if let w = targets.weight, w > 0 {
            sub = units.text("Carbs \(groupedNumber(targets.carbs)) g (\(toFixed(targets.carbs / w, 1)) g/kg) \u{00B7} protein \(toFixed(targets.protein / w, 1)) g/kg")
        } else { sub += " \u{00B7} \(JS.str(targets.protein)) g protein" }
        return Row(key: "plan", title: title, sub: sub, value: nil)
    }
    /// The carbs bar: grams eaten against the day's carbs.
    public var carbsGrams: Double { eff.hasCarbs ? JS.round(eff.carbs) : 0 }
    public var carbs: String { eff.hasCarbs ? JS.str(carbsGrams) : "\u{2013}" }
    public var carbsTarget: String { " / \(groupedNumber(targets.carbs)) g" }
    public var carbsFraction: Double { min(1, carbsGrams / max(1, targets.carbs)) }

    // MARK: Hydration, today

    /// The figure on the band: today's, or the week's average.
    public struct Hero: Equatable { public var label: String, figure: String, beside: String?, line: String, band: Band.Mark? }
    /// Today: calories (or litres) over the target, what is left, then what the score says.
    public func dayHero(hydration: Bool) -> Hero {
        let say = status(hydration: hydration).p, mark = heroBand(hydration: hydration)
        if hydration {
            let left = targets.water - eff.water
            let lead = left > 0 ? toFixed(left / 1000, 1) + " L left." : "Target met."
            return Hero(label: "Water", figure: toFixed(eff.water / 1000, 1), beside: "/ " + toFixed(targets.water / 1000, 1) + " L", line: say.isEmpty ? lead : lead + " " + say, band: mark)
        }
        return Hero(label: "Calories", figure: calories, beside: calorieTarget, line: say.isEmpty ? calorieSub + "." : calorieSub + ". " + say, band: mark)
    }
    /// The last seven days: the average of the days logged over the average target.
    public func weekHero(hydration: Bool) -> Hero {
        // Days gone by that were logged, each against its own target; today only when it is all there is.
        let at = days.indices.filter { (hydration ? week[$0].water : week[$0].cal) > 0 }
        let past = at.filter { days[$0] != days.last }, use = past.isEmpty ? at : past
        let vals = use.map { hydration ? week[$0].water / 1000 : week[$0].cal }
        let goal = (use.isEmpty ? Array(days.indices) : use).map { hydration ? weekTargets[$0].water / 1000 : weekTargets[$0].cal }
        let aim = goal.isEmpty ? (hydration ? targets.water / 1000 : targets.cal) : goal.reduce(0, +) / Double(goal.count)
        let avg = vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
        func text(_ v: Double) -> String { hydration ? toFixed(v, 1) : groupedNumber(JS.round(v)) }
        return Hero(label: (hydration ? "Water" : "Calories") + " \u{00B7} daily average", figure: avg.map(text) ?? "0", beside: "/ " + text(aim) + (hydration ? " L" : ""),
                    line: vals.isEmpty ? "Fills in as you log." : close(use, hydration), band: nil)
    }
    /// "Close to target on 5 of the last 6 days.": each day against its own target, within 15%.
    private func close(_ use: [Int], _ hydration: Bool) -> String {
        let near = use.filter { i in
            let v = hydration ? week[i].water : week[i].cal, t = hydration ? weekTargets[i].water : weekTargets[i].cal
            return hydration ? v >= 0.85 * t : abs(v - t) <= 0.15 * t
        }
        if use.count == 1 { return near.isEmpty ? "One day logged so far." : "One day logged, close to target." }
        return "Close to target on \(near.count) of the last \(use.count) days."
    }
    public var waterTitle: String { "Water \u{00B7} target " + toFixed(targets.water / 1000, 1) + " L" }
    public var waterFraction: Double { min(1, eff.water / max(1, targets.water)) }
    public var waterDrunk: String { toFixed(eff.water / 1000, 1) + " L" }

    // MARK: Week

    static func dayLetter(_ d: String) -> String {
        guard let n = Day.number(d) else { return "" }
        return ["Th", "Fr", "Sa", "Su", "Mo", "Tu", "We"][((n % 7) + 7) % 7]
    }
    /// The date of a bar in Week.
    public func weekDate(_ i: Int) -> String? { days.indices.contains(i) ? days[i] : nil }
    public var weekLabels: [String] { days.map(Self.dayLetter) }
    public var weekBars: [Bars] {
        let cals = week.map(\.cal), ps = week.map { $0.hasProtein ? JS.round($0.protein) : 0 }, ws = week.map { $0.water / 1000 }
        let tc = weekTargets.map(\.cal), tp = weekTargets.map(\.protein), tw = weekTargets.map { $0.water / 1000 }
        func mean(_ a: [Double], _ fallback: Double) -> Double { a.isEmpty ? fallback : JS.round(a.reduce(0, +) / Double(a.count) * 10) / 10 }
        var out = [Bars(title: "Calories", note: cals.contains { $0 > 0 } ? "" : "Fills in as you log meals", values: cals, labels: weekLabels,
                        target: JS.round(mean(tc, targets.cal)), text: cals.map { $0 > 0 ? groupedNumber($0) : "" }, dayTargets: tc)]
        if ps.contains(where: { $0 > 0 }) {
            out.append(Bars(title: "Protein", note: "", values: ps, labels: weekLabels, target: JS.round(mean(tp, targets.protein)),
                            text: ps.map { $0 > 0 ? "\(JS.str($0)) g" : "" }, dayTargets: tp))
        }
        let wl = ws.filter { $0 > 0 }
        out.append(Bars(title: "Water", note: wl.isEmpty ? "" : toFixed(wl.reduce(0, +) / Double(wl.count), 1) + " L avg", values: ws, labels: weekLabels,
                        target: mean(tw, targets.water / 1000), text: ws.map { $0 > 0 ? toFixed($0, 1) + " L" : "" }, dayTargets: tw))
        return out
    }
}
