import Foundation
import Engine
import StoreCore

/* A BARCODE, LOOKED UP. The number on the packet is asked of Open Food Facts (a free, open food
   database kept by volunteers); nothing else is sent. What comes back is kept simple: a name, and
   the calories and protein in the amount you had. Carbs and fat are saved quietly for the ring. */
public enum FoodCode {
    /// The number as the database keeps it, or nil when it is no product code (its last digit checks
    /// the rest). `short`: a UPC-E, the small American code, written out in full.
    public static func clean(_ raw: String, short: Bool = false) -> String? {
        var d = raw.compactMap(\.wholeNumberValue)
        guard raw.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        if short, d.count == 8 {
            let a = Array(d[1...6]), tail: [Int]
            switch a[5] {
            case 0, 1, 2: tail = [a[0], a[1], a[5], 0, 0, 0, 0, a[2], a[3], a[4]]
            case 3: tail = [a[0], a[1], a[2], 0, 0, 0, 0, 0, a[3], a[4]]
            case 4: tail = [a[0], a[1], a[2], a[3], 0, 0, 0, 0, 0, a[4]]
            default: tail = [a[0], a[1], a[2], a[3], a[4], 0, 0, 0, 0, a[5]]
            }
            d = [d[0]] + tail + [d[7]]
        }
        guard [8, 12, 13, 14].contains(d.count), d.contains(where: { $0 != 0 }) else { return nil }
        let sum = d.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        guard (10 - sum % 10) % 10 == d.last! else { return nil }
        return d.map(String.init).joined()
    }

    public static func url(_ code: String) -> URL? {
        guard clean(code) != nil else { return nil }
        return URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,brands,nutriments,serving_quantity,serving_size,product_quantity,product_quantity_unit")
    }

    public struct Product: Equatable {
        public var name: String
        /// Per 100 g (or ml); nil calories when the database has none.
        public var cal: Double?, p: Double?, c: Double?, f: Double?
        /// "g" or "ml".
        public var unit: String
        public var serving: Double?, pack: Double?
        public init(name: String, cal: Double?, p: Double?, c: Double?, f: Double?, unit: String, serving: Double?, pack: Double?) {
            self.name = name; self.cal = cal; self.p = p; self.c = c; self.f = f; self.unit = unit; self.serving = serving; self.pack = pack
        }

        /// The amounts offered, the likeliest first: a serving, two, 100 g, the whole pack.
        public var amounts: [(label: String, grams: Double)] {
            var out: [(label: String, grams: Double)] = []
            func add(_ l: String, _ g: Double) { if !out.contains(where: { abs($0.grams - g) < 1 }) { out.append((l, g)) } }
            let say: (Double) -> String = { JS.str(JS.round($0)) + " " + unit }
            if let s = serving { add("1 serving \u{00B7} " + say(s), s); add("2 servings \u{00B7} " + say(2 * s), 2 * s) }
            add("100 " + unit, 100)
            if let k = pack, k <= 1500 { add("Whole pack \u{00B7} " + say(k), k) }
            return out
        }
        /// "210 cal · 12 g protein" in this amount.
        public func say(_ grams: Double) -> String {
            guard let cal else { return "No calories listed. Add them below." }
            let pr = p.map { JS.round($0 * grams / 100) } ?? 0
            return groupedNumber(JS.round(cal * grams / 100)) + " cal" + (pr > 0 ? " \u{00B7} \(JS.str(pr)) g protein" : "")
        }
        public func meal(_ grams: Double) -> MealSheet.Meal? {
            guard let cal, grams > 0, grams <= 5000, JS.round(cal * grams / 100) > 0 else { return nil }
            func g(_ v: Double?) -> Double? { v.map { JS.round($0 * grams / 100) } }
            return .init(n: "\(name) \(JS.str(JS.round(grams))) \(unit)", cal: JS.round(cal * grams / 100), p: g(p), c: g(c), f: g(f))
        }
    }

    public enum Answer: Equatable { case found(Product), unknown, unreadable }

    /// Anyone can edit the database, so numbers that cannot be true are left out, never shown.
    public static func read(_ data: Data) -> Answer {
        guard data.count < 2_000_000, let o = (try? JSONParser.parse(bytes: Array(data)))?.object else { return .unreadable }
        guard let x = o.object("product") else { return o.number("status") == 0 ? .unknown : .unreadable }
        let clean = (x.string("product_name") ?? "").components(separatedBy: .controlCharacters).joined(separator: " ")
        let brand = (x.string("brands") ?? "").split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        var name = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = brand }
        guard !name.isEmpty else { return .unknown }
        if name.count > 60 { name = String(name.prefix(59)).trimmingCharacters(in: .whitespaces) + "\u{2026}" }
        let nut = x.object("nutriments") ?? JSONObject([])
        // Numbers come as numbers or as text.
        func num(_ o: JSONObject, _ k: String, _ range: ClosedRange<Double>) -> Double? {
            guard let v = o[k], v != .null, v.lenientString != "", let n = v.lenientNumber, n.isFinite, range.contains(n) else { return nil }
            return n
        }
        // Pure fat is 900 a 100 g: nothing holds more. Kilojoules only where calories are missing.
        let cal = num(nut, "energy-kcal_100g", 0...902) ?? num(nut, "energy-kj_100g", 0...3780).map { $0 / 4.184 } ?? num(nut, "energy_100g", 0...3780).map { $0 / 4.184 }
        var p = num(nut, "proteins_100g", 0...100), c = num(nut, "carbohydrates_100g", 0...100), f = num(nut, "fat_100g", 0...100)
        if (p ?? 0) + (c ?? 0) + (f ?? 0) > 105 { p = nil; c = nil; f = nil }
        if let q = p, let k = cal, q * 4 > k * 1.25 + 8 { p = nil }
        let size = (x.string("serving_size") ?? "").lowercased()
        let ml = x.string("product_quantity_unit")?.lowercased() == "ml" || size.contains("ml")
        return .found(Product(name: name, cal: cal, p: p, c: c, f: f, unit: ml ? "ml" : "g",
                              serving: num(x, "serving_quantity", 1...1500), pack: num(x, "product_quantity", 1...20000)))
    }
}
