import Foundation
import Engine

/* FOOD SEARCH for Log a meal (the owner's ask, 2026-12-23): type a food, tap it, pick an amount, and
   the calories, protein, carbs and fat fill themselves in. The list is the app's own file
   (native/App/Resources/foods.json): Australian foods with their figures per 100 g from AUSNUT 2023,
   © Food Standards Australia New Zealand (the credit is `FoodList.credit`, on the About page), our names
   for the common ones, and packaged foods read off the pack (tools/food-build.mjs). Nothing is asked of
   the network when you search. Typing your own numbers stays as it was. */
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
    /// Other words that find it ("coke", a brand), and whether it is one of the foods people log most.
    public var also: String?, top: Bool?

    public init(id: Int, name: String, kcal: Double, p: Double, c: Double? = nil, f: Double? = nil, serves: [Serve] = [], also: String? = nil, top: Bool? = nil) {
        self.id = id; self.name = name; self.kcal = kcal; self.p = p; self.c = c; self.f = f; self.serves = serves; self.also = also; self.top = top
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
    /// What the figures' licence asks for, shown on the About page.
    public static let credit = "Food figures: AUSNUT 2023, \u{00A9} Food Standards Australia New Zealand. Names and serves edited by us."
    /// The licence itself (Creative Commons Attribution 3.0 Australia), opened by tapping the credit.
    public static let licence = "https://creativecommons.org/licenses/by/3.0/au/"
    public let foods: [Food]
    /// Each food's words, worked out once: the name's, then its other words.
    private let words: [(name: [String], also: [String])]
    public init(foods: [Food] = []) {
        self.foods = foods
        words = foods.map { (Self.words($0.name), Self.words($0.also ?? "")) }
    }

    private struct File: Decodable { var foods: [Food] }
    /// From the app's foods.json; an unreadable file is an empty list (search then shows nothing).
    public init(json: Data) { self.init(foods: (try? JSONDecoder().decode(File.self, from: json).foods) ?? []) }

    static func words(_ s: String) -> [String] {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
    }

    /// "almonds" finds almond and "berries" finds berry: a typed plural without its ending.
    static func stem(_ t: String) -> String {
        guard t.count > 3, t.hasSuffix("s"), !t.hasSuffix("ss") else { return t }
        return String(t.dropLast(t.hasSuffix("ies") && t.count > 5 ? 3 : 1))
    }
    private static let small: Set<String> = ["and", "with", "of", "the", "a", "in", "on"]

    /// The foods matching what has been typed (two letters or more), best first: every typed word
    /// must start a word of the name (or of its other words); a name that starts with what was typed
    /// leads, the foods people log most before the rest, a common food whose other words hold it ("gin")
    /// next to those; then the word itself before a longer one, the common foods in our own order, shorter names before longer; then the list's own order.
    public func search(_ typed: String, limit: Int = 6) -> [Food] {
        let all = Self.words(typed), told = all.filter { !Self.small.contains($0) }
        let asked = told.isEmpty ? all : told, q = asked.map(Self.stem)
        // A short plural is that word and no longer one: "peas" is not peach, "ribs" is not Ribena.
        let exact = Set(q.indices.filter { q[$0] != asked[$0] && q[$0].count <= 3 }.map { q[$0] })
        func has(_ words: [String], _ t: String) -> Bool { words.contains { exact.contains(t) ? Self.stem($0) == t : $0.hasPrefix(t) } }
        guard typed.trimmingCharacters(in: .whitespaces).count >= 2, !q.isEmpty else { return [] }
        var hits: [(rank: Int, whole: Int, len: Int, at: Int)] = []
        for (i, food) in foods.enumerated() {
            let w = words[i]
            guard q.allSatisfy({ t in has(w.name, t) || has(w.also, t) }) else { continue }
            let leads = has(Array(w.name.prefix(1)), q[0])
            let top = food.top == true
            let known = top && q.allSatisfy { t in w.also.contains { Self.stem($0) == t } }
            // The word itself before a longer one that only starts the same ("jelly", then jellyfish).
            let whole = q.allSatisfy { t in w.name.contains { Self.stem($0) == t } }
            hits.append((leads ? (top && whole ? 0 : 1) : known ? 1 : top ? 2 : 3, whole ? 0 : 1, top ? 0 : food.name.count, i))
        }
        hits.sort { a, b in a.rank != b.rank ? a.rank < b.rank : a.whole != b.whole ? a.whole < b.whole : a.len != b.len ? a.len < b.len : a.at < b.at }
        return hits.prefix(limit).map { foods[$0.at] }
    }

    /// The one food these words name, or nil when it could be more than one: every word typed is in the food's name
    /// and covers the first part of it ("lasagne", "muesli bar"; not "pie"), and the foods that fit so are alike,
    /// within a third in calories and half in the size of a serve.
    func sure(_ typed: [String]) -> Food? {
        let q = typed.map(FoodLine.one).filter { !Self.small.contains($0) }
        guard !q.isEmpty else { return nil }
        var fit = foods.indices.filter { i in
            let all = Set(words[i].name.map(FoodLine.one))
            guard q.allSatisfy(all.contains) else { return false }
            let first = foods[i].name.split(separator: ",").first.map(String.init) ?? foods[i].name
            let head = Self.words(first.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)).map(FoodLine.one)
            return head.allSatisfy { q.contains($0) || Self.small.contains($0) }
        }
        guard !fit.isEmpty else { return nil }
        // The ones people log most stand for the rest.
        let top = fit.filter { foods[$0].top == true }
        if !top.isEmpty { fit = top }
        func alike(_ v: [Double], _ k: Double) -> Bool { (v.max() ?? 0) <= (v.min() ?? 0) * k }
        guard alike(fit.map { foods[$0].kcal }, 1.35), alike(fit.map { foods[$0].serves.first?.g ?? 100 }, 1.6) else { return nil }
        let best = fit.min { a, b in
            let x = foods[a], y = foods[b]
            return (x.top == true) != (y.top == true) ? x.top == true : x.name.count != y.name.count ? x.name.count < y.name.count : a < b
        }
        return best.map { foods[$0] }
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

/* FOODS THE LIST LACKS (off unless switched on in Settings › Backup & data). When a meal is typed in
   by hand and its name is not in the list, the name alone can be sent so the food can be found,
   checked and added for everyone: no account, no amounts, no day or time go with it. This decides
   whether a typed name is worth sending at all, and tidies it: amounts and numbers come off, and
   anything that reads as a meal or a person's own dish ("lunch", "mum's lasagne", "my usual") is
   never sent. The server keeps a name and how often it was asked for (Sync/supabase-6.sql). */
public enum FoodWanted {
    /// UserDefaults: true when the owner of the phone has switched it on.
    public static let key = "foodNames"
    static let never: Set<String> = ["my", "mum", "mums", "mom", "moms", "dad", "dads", "nan", "nans", "our", "home", "homemade", "leftover",
                                     "leftovers", "same", "usual", "meal", "breakfast", "brekkie", "lunch", "dinner", "tea", "snack", "snacks",
                                     "brunch", "supper", "dessert", "food", "stuff", "something", "other", "misc", "test"]
    static let units: Set<String> = ["g", "kg", "ml", "l", "x", "cal", "cals", "kcal", "kj", "cup", "cups", "tbsp", "tsp", "serve", "serves", "and", "with", "of", "a", "the"]

    /// The name to send for a meal typed by hand, or nil when nothing should be sent.
    public static func name(for typed: String, list: FoodList) -> String? {
        let lower = typed.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        // A possessive is somebody's own dish.
        if lower.contains("'s") || lower.contains("\u{2019}s") { return nil }
        let words = lower.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { !units.contains($0) }
        guard (1...4).contains(words.count), !words.contains(where: never.contains) else { return nil }
        let name = words.joined(separator: " ")
        guard (3...40).contains(name.count) else { return nil }
        // Already in the list: nothing to ask for.
        guard list.search(name, limit: 1).isEmpty else { return nil }
        return name
    }
}
