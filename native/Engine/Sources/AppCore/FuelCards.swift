import Foundation
import Engine
import StoreCore

/* Fuel as one page: Protein, Carbs and Water as three cards that fill; what a card says opened
   (what is left, and what would cover it); the tips for before and after today's session; and the
   week said in one sentence, with the measure that sentence is about. */
extension FuelScreen {
    /// One of the three cards: its figure, what it is out of, how full it is.
    public struct Card: Equatable {
        public var key: String, label: String, figure: String, of: String
        public var fraction: Double
        public var spoken: String { "\(label), \(figure) \(of)" }
    }
    public var cards: [Card] {
        [Card(key: "protein", label: "Protein", figure: protein, of: "of \(groupedNumber(targets.protein)) g", fraction: proteinFraction),
         Card(key: "carbs", label: "Carbs", figure: carbs, of: "of \(groupedNumber(targets.carbs)) g", fraction: carbsFraction),
         Card(key: "water", label: "Water", figure: toFixed(eff.water / 1000, 1), of: "of " + toFixed(targets.water / 1000, 1) + " L", fraction: waterFraction)]
    }

    /// A card opened: what is left, and one line under it.
    public struct Open: Equatable { public var label: String, headline: String, line: String }
    public func open(_ key: String) -> Open {
        switch key {
        case "water":
            let left = targets.water - eff.water
            return Open(label: "Water", headline: left > 0 ? toFixed(left / 1000, 1) + " L to go" : "Target met", line: "Tap a glass, 250 ml")
        case "carbs":
            let left = targets.carbs - carbsGrams
            return Open(label: "Carbs", headline: left > 0 ? "\(groupedNumber(left)) g to go" : "Target met",
                        line: eff.hasCarbs ? "You\u{2019}ve had \(JS.str(carbsGrams)) g so far." : "No carbs logged yet.")
        default:
            let left = targets.protein - proteinGrams
            return Open(label: "Protein", headline: left > 0 ? "\(groupedNumber(left)) g to go" : "Target met",
                        line: eff.hasProtein ? "You\u{2019}ve had \(JS.str(proteinGrams)) g so far." : "No protein logged yet.")
        }
    }

    /// Two meals that would cover most of what is left, from what you usually eat; for protein, two
    /// everyday foods until there is anything usual.
    public static func picks(_ key: String, usual: [MealSheet.Meal]) -> [(meal: MealSheet.Meal, grams: String)] {
        func g(_ m: MealSheet.Meal) -> Double { (key == "carbs" ? m.c : m.p) ?? 0 }
        var from = usual.filter { g($0) > 0 }
        if from.isEmpty && key == "protein" { from = MealSheet.foods.map { MealSheet.Meal(n: $0.name, cal: $0.cal, p: $0.p) } }
        return from.enumerated().sorted { g($0.element) != g($1.element) ? g($0.element) > g($1.element) : $0.offset < $1.offset }
            .prefix(2).map { ($0.element, JS.str(JS.round(g($0.element))) + " g") }
    }

    /// Water as glasses of 250 ml: how many the target is (in fives, 15 at most), how many are drunk,
    /// and how full the next one is.
    public var glasses: (count: Int, full: Int, part: Double) {
        let need = Whole.int((targets.water / 250).rounded(.up))
        let count = min(15, max(5, (need + 4) / 5 * 5))
        let full = min(count, Whole.int((eff.water / 250).rounded(.down)))
        let part = full < count ? (eff.water - Double(full) * 250) / 250 : 0
        return (count, full, max(0, min(1, part)))
    }

    /// Before and after today's session, as one or two small cards.
    public var tips: [(label: String, text: String)] {
        guard let n = nudge else { return [] }
        if let cut = n.p.range(of: " before, ") {
            let after = String(n.p[cut.upperBound...])
            return [(n.t, String(n.p[..<cut.lowerBound]) + " before."), ("After", after.prefix(1).uppercased() + after.dropFirst())]
        }
        return [(n.t, n.p)]
    }

    /// "About 1,850 a day. Close to target on 5 of the last 6 days."; nil with nothing logged.
    public var weekAverage: String? {
        let h = weekHero(hydration: false)
        return week.contains { $0.cal > 0 } ? "About \(h.figure) a day. \(h.line)" : nil
    }
    /// The week in one sentence, and the measure it is about ("protein" or "calories").
    public struct WeekSay: Equatable { public var title: String, line: String, measure: String }
    public var weekSay: WeekSay {
        // Days gone by with meals logged; today is still filling, so it is left out.
        let at = days.indices.filter { days[$0] != days.last && week[$0].cal > 0 }
        guard !at.isEmpty else { return WeekSay(title: "Nothing logged yet", line: "Log a few days of meals and this fills in.", measure: "calories") }
        guard at.count >= 3 else { return WeekSay(title: "A few more days", line: "Three days of meals and this says more.", measure: "calories") }
        func named(_ ix: [Int]) -> String {
            ix.count <= 2 ? "on " + ix.map { RecoverScreen.weekdayName(days[$0]) }.joined(separator: " and ")
                : "on \(ix.count) of the last \(at.count) days logged"
        }
        func mean(_ a: [Double]) -> Double { a.reduce(0, +) / Double(max(1, a.count)) }
        let withP = at.filter { week[$0].hasProtein }
        let shortP = withP.filter { week[$0].protein < 0.85 * weekTargets[$0].protein }
        if !shortP.isEmpty, shortP.count * 2 >= withP.count || shortP.allSatisfy({ Day.weekdayMon0(days[$0]) >= 5 }) {
            let gap = JS.round(mean(shortP.map { weekTargets[$0].protein - week[$0].protein }) / 5) * 5
            let weekend = shortP.count == 2 && shortP.allSatisfy { Day.weekdayMon0(days[$0]) >= 5 }
            return WeekSay(title: weekend ? "Protein slips at the weekend" : "Protein is running short",
                           line: "About \(JS.str(max(5, gap))) g short \(named(shortP)).", measure: "protein")
        }
        let over = at.filter { week[$0].cal > 1.15 * weekTargets[$0].cal }
        if over.count * 2 >= at.count {
            let gap = JS.round(mean(over.map { week[$0].cal - weekTargets[$0].cal }) / 50) * 50
            return WeekSay(title: "Eating over target", line: "About \(groupedNumber(gap)) cal over \(named(over)).", measure: "calories")
        }
        let under = at.filter { week[$0].cal < 0.85 * weekTargets[$0].cal }
        if under.count * 2 >= at.count {
            let gap = JS.round(mean(under.map { weekTargets[$0].cal - week[$0].cal }) / 50) * 50
            return WeekSay(title: "Eating under target", line: "About \(groupedNumber(gap)) cal under \(named(under)).", measure: "calories")
        }
        return WeekSay(title: "On target", line: "Close to your calories on \(at.count - over.count - under.count) of the last \(at.count) days logged.", measure: "calories")
    }
    /// A day's bar in Week reached its own target (within 15% under).
    public func weekHit(_ b: Bars, _ i: Int) -> Bool {
        b.values.indices.contains(i) && b.dayTargets.indices.contains(i) && b.values[i] > 0 && b.values[i] >= 0.85 * b.dayTargets[i]
    }
}
