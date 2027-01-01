import Foundation
import Engine
import StoreCore

/* THE ROWS UNDER THE FIRST SCREEN of Recover and Fuel: a name, one quiet line and a value, each opening in place
   to all there is (or going straight to the one thing it does). Only rows with something to say or do are here,
   what matters today first. The words; the drawing is the app's OpenRow. */
public struct PageRow: Equatable {
    public var key: String, title: String, line: String, value: String
    /// It goes to its page or sheet; nothing opens under it.
    public var goes: Bool

    public init(key: String, title: String, line: String, value: String, goes: Bool = false) {
        self.key = key; self.title = title; self.line = line; self.value = value; self.goes = goes
    }

    /// "4 out of 10", from "4/10".
    static func outOf(_ v: String) -> String { v.replacingOccurrences(of: "/", with: " out of ") }

    /// Screenshots of someone new (-PMScreen newrecoverrows, newfuelrows, whynew): every day of the made-up sample away.
    public static func emptied(_ r: RecordBag) -> [RecordWrite] {
        ["entry:", "fuel:", "training:", "weekplan:", "weekmeta:", "injury:", "bodymetrics:", "chargeWoke:", "autoAdjust:", "condresult:", "settings:sleepNeed", "settings:fuelFavs", "settings:fuelTarget", FlightPlan.key]
            .flatMap { p in r.keys(prefix: p).map { (key: $0, value: nil) } }
    }
}

// MARK: Recover

extension RecoverScreen {
    public func pageRows(story: ChargeStory, health: Bool) -> [PageRow] {
        // Not logged: the first screen's own button says so and asks for it.
        var out = last > 0 || noNight(health: health) != "Not logged" ? [nightRow(health: health)] : []
        if let f = flight {
            out.append(PageRow(key: "flight", title: "Flight plan", line: "\(f.to) \u{00B7} leaving \(FlightPlan.dayName(f.stored.depart))", value: f.tonightBed.map { "Bed by \($0)" } ?? ""))
        }
        if charge != nil, let t = story.top {
            out.append(PageRow(key: "took", title: "What took most", line: t.phrase.prefix(1).uppercased() + t.phrase.dropFirst(), value: "Took \(t.pts)"))
        }
        if let h = help { out.append(PageRow(key: "help", title: "What would help", line: h.short, value: h.title)) }
        for b in injuries {
            out.append(PageRow(key: b.key, title: b.title, line: b.sub.replacingOccurrences(of: " \u{00B7} tap to check", with: ""), value: PageRow.outOf(b.value), goes: true))
        }
        if let w = weekRow { out.append(w) }
        out.append(PageRow(key: "more", title: "More", line: moreLine, value: ""))
        return out
    }

    /// The injuries on record, worst first; then what else there is to do for the body.
    public var injuries: [BodyRow] { body.filter { $0.key.hasPrefix("injury:") } }
    public var bodyMore: [BodyRow] { body.filter { !$0.key.hasPrefix("injury:") } }

    /// Last night: how long, and how short. Not in yet: the way to put it in.
    func nightRow(health: Bool) -> PageRow {
        guard last > 0 else {
            let none = noNight(health: health)
            return PageRow(key: "night", title: "Last night", line: none + ". Check in to add it.", value: "", goes: true)
        }
        let short = JS.round((plan.need - last) * 60 / 5) * 5
        let line = short >= 15 ? (short >= 60 ? hm(short / 60) : "\(JS.str(short)) min") + " short" : "As long as you need"
        return PageRow(key: "night", title: "Last night", line: line + (estimated ? " \u{00B7} estimated" : ""), value: hm(last))
    }

    /// The week, once there is a day of it to show.
    var weekRow: PageRow? {
        let c = weekHero(.charge).figure, s = weekHero(.sleep).figure, none = "\u{2013}"
        guard c != none || s != none else { return nil }
        return PageRow(key: "week", title: "This week", line: c == none ? "Charge fills in each morning" : weekSay.title, value: c == none ? "\(s) a night" : "Average \(c)")
    }

    /// "Injuries, mobility, flying": what is inside More today.
    var moreLine: String {
        var l = ["injury"]
        if body.contains(where: { $0.key == "mobility" }) { l.append("mobility") }
        if flight == nil { l.append("flying") }
        let s = l.joined(separator: ", ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// Tomorrow's Charge in a few words: "About 51", or "Not yet".
    public var tomorrowValue: String { plan.predSure ? plan.pred.map { "About \(JS.str($0))" } ?? "Not yet" : "Not yet" }

    /// What Charge is, under How Charge works.
    public static let howChargeWorks = "A score out of 100, worked out each morning from your sleep, your resting heart rate and your training. It starts at 50, your own middle. What took from it and what put some back add up to today\u{2019}s number."
}

extension RecoverScreen.Help {
    private static let lines: [String: String] = [
        "unwell": "You said you feel unwell", "strain": "Your body is off its normal", "injury": "Work round it today", "sleep": "Last night was short",
        "sleepDebt": "Short nights are adding up", "bedtime": "You went to bed late", "regularity": "Your wake time is moving around", "fitFatigue": "Keep today light",
        "form": "Ease off for a few days", "localFatigue": "Muscles are still recovering", "rhrAcute": "Heart rate was high last night", "rhrTrend": "Heart rate is above your normal",
        "hrvAcute": "HRV was low last night", "hrvTrend": "HRV is under your normal", "nadir": "Your heart rate settled late", "illnessCh": "Your body is off its normal",
        "activity": "Yesterday was busy on your feet", "circadian": "A few hours later helps", "jetLag": "Your body clock is catching up", "hydration": "Water before you train"]
    /// Why, in a few words, under the row's name.
    public var short: String { Self.lines[driver] ?? "From what took most today" }
}

// MARK: Fuel

extension FuelScreen {
    /// `meals`: today's own list; `chips`: what one tap would add.
    public func pageRows(meals: MealSheet, foods: Int) -> [PageRow] {
        let today = meals.meals(meals.today), nothing = today.isEmpty && caloriesEaten == 0
        var out: [PageRow] = []
        // Nothing in and nothing to repeat: Log on the first screen is all there is to say.
        if !nothing || !meals.oneTap.isEmpty {
            out.append(PageRow(key: "today", title: "Today", line: today.isEmpty ? (nothing ? "Nothing logged yet" : "From Apple Health") : Self.things(today.count) + " logged",
                               value: nothing ? "" : calories + " cal"))
        }
        // No weight yet: the target is an average person's, so say so near the top.
        if targets.weight == nil && !targets.calOwn { out.append(PageRow(key: "weight", title: "Add your weight", line: "For a target that is yours", value: "", goes: true)) }
        if let w = weekRow { out.append(w) }
        if let h = helpRow(meals.usual) { out.append(h) }
        let d = targets.dayLabel
        out.append(PageRow(key: "targets", title: "Your targets", line: d.isEmpty ? "\(JS.str(targets.protein)) g protein" : d.prefix(1).uppercased() + d.dropFirst(), value: groupedNumber(targets.cal) + " cal", goes: true))
        if foods > 0 { out.append(PageRow(key: "foods", title: "Food list", line: "\(groupedNumber(Double(foods))) foods", value: "")) }
        return out
    }
    /// "Two things".
    static func things(_ n: Int) -> String {
        let w = ["Nothing", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        return n == 1 ? "One thing" : n < 1 ? "Nothing" : (n < w.count ? w[n] : String(n)) + " things"
    }

    /// The week, once one of its days has something in it.
    var weekRow: PageRow? {
        let food = week.contains { $0.cal > 0 }
        guard food || week.contains(where: { $0.water > 0 }) else { return nil }
        return PageRow(key: "week", title: "This week", line: food ? (Self.fewDays(weekSay.title) ? "Fills in as you log" : weekSay.title) : "Water so far",
                       value: food ? weekHero(hydration: false).figure + " a day" : weekHero(hydration: true).figure + " L a day")
    }
    private static func fewDays(_ t: String) -> Bool { t == "Nothing logged yet" || t == "A few more days" }
    /// The week's measures with something in them, the one its sentence is about first.
    public var weekShown: [Bars] {
        let all = weekBars.filter { $0.values.contains { $0 > 0 } }, m = weekSay.measure
        return all.filter { $0.title.lowercased() == m } + all.filter { $0.title.lowercased() != m }
    }

    /// Protein still to come today, in whole grams; nil once it is near enough.
    public var proteinLeft: Double? {
        let left = JS.round(targets.protein - proteinGrams)
        return left >= 10 ? left : nil
    }
    /// What would help now: the protein still to come and a food that covers it, once something is logged;
    /// before that, what today's session asks for.
    func helpRow(_ usual: [MealSheet.Meal]) -> PageRow? {
        if caloriesEaten > 0, let left = proteinLeft, let p = Self.picks("protein", usual: usual).first {
            let g = p.meal.p ?? 0, name = p.meal.n
            let line = g >= left * 0.9 ? "\(name) covers it" : g >= left * 0.5 ? "\(name) covers most of it" : "\(name) is a start"
            return PageRow(key: "help", title: "What would help", line: line, value: "\(groupedNumber(left)) g protein")
        }
        guard let t = tips.first else { return nil }
        return PageRow(key: "help", title: "What would help", line: t.text, value: t.label)
    }
}

extension MealSheet {
    /// One tap on today: a name for the button, what VoiceOver says, and what it adds.
    public struct Again: Equatable {
        public enum What: Equatable { case yesterday, meal(Meal) }
        public var label: String, spoken: String, what: What
    }
    /// Yesterday again, until any of it is logged today (so nothing goes in twice); and what you usually have about now.
    public var oneTap: [Again] {
        var out: [Again] = []
        let now = Set(meals(today).map(\.favKey))
        if !yesterday.isEmpty, !yesterday.contains(where: { now.contains($0.favKey) }) { out.append(Again(label: "Same as yesterday", spoken: "Log the same as yesterday", what: .yesterday)) }
        if let u = usualNow.first {
            // A long name would run off the button: VoiceOver has all of it.
            let name = u.n.count > 24 ? u.n.prefix(22).trimmingCharacters(in: .whitespaces) + "\u{2026}" : u.n
            out.append(Again(label: "Your usual \u{00B7} \(name)", spoken: "Log your usual, \(u.n)", what: .meal(u)))
        }
        return out
    }
    /// What Apple Health counts today beyond the meals listed here, so the list adds up to the day's figure.
    public func outside(_ total: Double) -> Double { max(0, JS.round(total) - JS.round(meals(today).reduce(0) { $0 + $1.cal })) }
}
