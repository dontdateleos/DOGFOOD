import Foundation
import Engine

/* FOOD SEARCH for Log a meal (the owner's ask, 2026-12-23): type a food, tap it, pick an amount, and
   the calories, protein, carbs and fat fill themselves in. The list is the app's own file
   (native/App/Resources/foods.json): everyday foods under our names with our serves, the numbers per
   100 g from USDA FoodData Central, which is public domain (tools/food-seed.mjs builds it; nothing is
   asked of the network when you search). Typing your own numbers stays as it was. */
public struct Food: Decodable, Equatable, Sendable {
    public struct Serve: Decodable, Equatable, Sendable {
        public var name: String
        /// Grams (ml for drinks count as grams, as the source weighs them).
        public var g: Double
        public init(name: String, g: Double) { self.name = name; self.g = g }
    }
    public var id: Int
    public var name: String
    /// Per 100 g.
    public var kcal: Double, p: Double
    public var c: Double?, f: Double?
    public var serves: [Serve]

    public init(id: Int, name: String, kcal: Double, p: Double, c: Double? = nil, f: Double? = nil, serves: [Serve] = []) {
        self.id = id; self.name = name; self.kcal = kcal; self.p = p; self.c = c; self.f = f; self.serves = serves
    }

    /// The amounts to offer: the food's own serves, then 100 g.
    public var options: [Serve] { serves + [Serve(name: "100 g", g: 100)] }

    /// What an amount of it comes to, in whole calories and grams.
    public func amount(grams: Double) -> MealSheet.Meal {
        let k = grams / 100
        return MealSheet.Meal(n: name, cal: JS.round(kcal * k), p: JS.round(p * k), c: c.map { JS.round($0 * k) }, f: f.map { JS.round($0 * k) })
    }

    /// A result row's second line: "per ½ cup · 152 cal · 5 g protein" (the first serve, or 100 g).
    public var line: String {
        let s = options[0], a = amount(grams: s.g)
        return "per \(s.name) \u{00B7} \(groupedNumber(a.cal)) cal \u{00B7} \(JS.str(a.p ?? 0)) g protein"
    }

    /// The meal's name for a serve taken a number of times: "Oats, rolled, 1 cup", "Egg, whole, 3 × 1 large".
    public func label(serve: Serve, count: Double) -> String {
        name + ", " + (count == 1 ? serve.name : JS.str(count) + " \u{00D7} " + serve.name)
    }
}

public struct FoodList: Sendable {
    public var foods: [Food]
    public init(foods: [Food] = []) { self.foods = foods }

    private struct File: Decodable { var foods: [Food] }
    /// From the app's foods.json; an unreadable file is an empty list (search then shows nothing).
    public init(json: Data) { foods = (try? JSONDecoder().decode(File.self, from: json).foods) ?? [] }

    static func words(_ s: String) -> [String] {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
    }

    /// The foods matching what has been typed (two letters or more), best first: every typed word
    /// must start a word of the name; a name that starts with what was typed leads; shorter names
    /// before longer; then the list's own order.
    public func search(_ typed: String, limit: Int = 5) -> [Food] {
        let q = Self.words(typed)
        guard typed.trimmingCharacters(in: .whitespaces).count >= 2, !q.isEmpty else { return [] }
        var hits: [(rank: Int, len: Int, at: Int, food: Food)] = []
        for (i, food) in foods.enumerated() {
            let w = Self.words(food.name)
            guard q.allSatisfy({ t in w.contains { $0.hasPrefix(t) } }) else { continue }
            let leads = w.first.map { $0.hasPrefix(q[0]) } ?? false
            hits.append((leads ? 0 : 1, food.name.count, i, food))
        }
        hits.sort { a, b in a.rank != b.rank ? a.rank < b.rank : a.len != b.len ? a.len < b.len : a.at < b.at }
        return hits.prefix(limit).map(\.food)
    }

    /// Several foods as one meal: the numbers added, a missing carbs or fat counted as none only when
    /// another part has it; the name is the parts' names, the first two and how many more.
    public static func total(_ parts: [MealSheet.Meal]) -> MealSheet.Meal? {
        guard let first = parts.first else { return nil }
        if parts.count == 1 { return first }
        func sum(_ k: (MealSheet.Meal) -> Double?) -> Double? {
            let v = parts.compactMap(k)
            return v.isEmpty ? nil : v.reduce(0, +)
        }
        let names = parts.map { $0.n.split(separator: ",").first.map(String.init) ?? $0.n }
        let name = names.prefix(2).joined(separator: ", ") + (names.count > 2 ? " + \(names.count - 2) more" : "")
        return MealSheet.Meal(n: name, cal: parts.reduce(0) { $0 + $1.cal }, p: sum { $0.p }, c: sum { $0.c }, f: sum { $0.f })
    }
}
