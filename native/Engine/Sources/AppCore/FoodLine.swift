import Foundation
import Engine

/* A MEAL IN A LINE: "2 eggs, toast, 250 g chicken" read into calories, protein, carbs and fat.
   No model and no network: words are matched to the foods below (average values per 100 g, rounded,
   cooked unless it says dry) and to meals you have logged before, which come first.
   - What it can't read it says so, and leaves out; it never makes a number up.
   - "chicken curry" is not chicken: a word it doesn't know makes the item unknown. */
public struct FoodLine: Equatable {
    public struct Item: Equatable {
        /// What was typed.
        public var typed: String
        /// "Chicken breast 250 g"; nil when it could not be read.
        public var name: String?
        public var cal = 0.0, p = 0.0, c = 0.0, f = 0.0
        /// "413 cal · 78 g protein", or what to do about it.
        public var sub: String {
            guard name != nil else { return "Not known. Add it below." }
            return groupedNumber(JS.round(cal)) + " cal" + (JS.round(p) > 0 ? " \u{00B7} \(JS.str(JS.round(p))) g protein" : "")
        }
    }
    public var items: [Item]
    public var known: [Item] { items.filter { $0.name != nil } }
    /// "Add 640 cal", or "Add 2 of 3 · 640 cal" with one left out.
    public var button: String {
        let k = known, cal = groupedNumber(JS.round(k.reduce(0) { $0 + $1.cal })) + " cal"
        return k.count == items.count ? "Add " + cal : "Add \(k.count) of \(items.count) \u{00B7} " + cal
    }
    /// One meal of what was read; nil with nothing read.
    public var meal: MealSheet.Meal? {
        let k = known
        guard !k.isEmpty else { return nil }
        func sum(_ g: (Item) -> Double) -> Double { JS.round(k.reduce(0) { $0 + g($1) }) }
        let cal = sum(\.cal)
        guard cal >= 1, cal <= 5000 else { return nil }
        return .init(n: k.compactMap(\.name).joined(separator: ", "), cal: cal, p: sum(\.p), c: sum(\.c), f: sum(\.f))
    }

    // MARK: more or less of one line

    /// The amounts plus and minus step through: half, then by halves up to five.
    public static func step(_ now: Double, up: Bool) -> Double { min(5, max(0.5, now + (up ? 0.5 : -0.5))) }
    /// Where a food taken from the suggestions keeps its amount: by its place, apart from anything typed.
    public static func takenKey(_ i: Int) -> String { "\u{0}\(i)" }
    /// The amounts after the taken food at `i` goes: the ones after it move up a place, the rest stay.
    public static func removing(_ i: Int, of count: Int, from amounts: [String: Double]) -> [String: Double] {
        var out = amounts
        for j in i..<max(i, count) { out[takenKey(j)] = amounts[takenKey(j + 1)] }
        return out
    }
    /// "\u{00D7}1.5", or nothing at one.
    public static func times(_ x: Double) -> String { x == 1 ? "" : "\u{00D7}" + JS.str(x) }
    /// The line with some of its foods at another amount, by what was typed: "Toast \u{00D7}2".
    public func scaled(_ by: [String: Double]) -> FoodLine {
        var out = self
        out.items = items.map { it in
            guard let n = it.name, let x = by[it.typed], x != 1 else { return it }
            var i = it
            i.name = n + " " + Self.times(x); i.cal *= x; i.p *= x; i.c *= x; i.f *= x
            return i
        }
        return out
    }
    /// A food picked from the list at another amount.
    public static func scaled(_ m: MealSheet.Meal, _ x: Double) -> MealSheet.Meal {
        guard x != 1 else { return m }
        return .init(n: m.n + " " + times(x), cal: JS.round(m.cal * x), p: m.p.map { JS.round($0 * x * 10) / 10 }, c: m.c.map { JS.round($0 * x * 10) / 10 },
                     f: m.f.map { JS.round($0 * x * 10) / 10 }, t: m.t)
    }

    // MARK: a food it does not know

    /// How big was it? A food the line could not read still counts, at one of three sizes.
    public static let howBig: [(label: String, cal: Double)] = [("Light", 400), ("Normal", 650), ("Big", 950)]
    public var unknown: [Item] { items.filter { $0.name == nil } }
    /// What was typed as a meal's name: its first letter a capital.
    public static func title(_ typed: String) -> String {
        let t = typed.trimmingCharacters(in: .whitespaces)
        return t.prefix(1).uppercased() + t.dropFirst()
    }
    /// What the line logs with `parts` (foods picked from the list) added: one meal of everything read,
    /// then each food it did not know as a meal of its own at the size picked (Normal until one is),
    /// so its name is known the next time it is typed.
    public func meals(parts: [MealSheet.Meal] = [], sized: [String: Double] = [:]) -> [MealSheet.Meal] {
        var out: [MealSheet.Meal] = []
        if let all = FoodList.total(parts + (meal.map { [$0] } ?? [])) { out.append(all) }
        for u in unknown { out.append(.init(n: Self.title(u.typed), cal: sized[u.typed] ?? Self.howBig[1].cal)) }
        return out
    }

    // MARK: the foods

    struct Food { let name: String, words: [String], kcal: Double, p: Double, c: Double, f: Double, one: Double, cup: Double, drink: Bool }
    /// name | also called | kcal, protein, carbs, fat per 100 g | grams in one (a piece, a slice, a serve) | grams in a cup (0: not by the cup)
    static let table = """
    Egg|boiled egg,poached egg,scrambled egg,whole egg|147,12.6,0.8,10|50|0
    Fried egg||196,13.6,0.8,15|46|0
    Egg white||52,11,0.7,0.2|33|243
    Toast|bread,slice of toast,slice of bread,white bread,white toast|265,9,49,3.2|38|0
    Wholemeal bread|wholemeal toast,brown bread,brown toast,wholegrain bread,wholegrain toast,multigrain toast,multigrain bread|247,12,41,3.5|40|0
    Sourdough|sourdough toast,sourdough bread,rye bread,rye toast|260,9,50,2|50|0
    Bagel||257,10,50,1.6|95|0
    English muffin||227,9,44,1.7|60|0
    Croissant||406,8,46,21|60|0
    Wrap|tortilla,flour tortilla|310,8,52,8|60|0
    Pita|pita bread,naan|275,9,55,2|65|0
    Bread roll|roll,burger bun,bun|270,9,49,4|65|0
    Butter||717,0.9,0.1,81|7|227
    Peanut butter||590,24,20,50|16|258
    Almond butter||614,21,19,56|16|250
    Jam||250,0.4,65,0|20|320
    Honey||304,0.3,82,0|21|340
    Vegemite|marmite|180,25,20,1|5|0
    Avocado|avo|160,2,9,15|100|150
    Hummus||240,8,14,17|30|246
    Oats|porridge oats,rolled oats,dry oats,oatmeal,porridge|380,13,60,7|50|90
    Muesli|granola|400,10,64,11|50|110
    Cereal|cornflakes,weetbix,weet bix|365,8,78,2|40|40
    Milk|whole milk,full cream milk|64,3.3,4.8,3.6|250|250|d
    Skim milk|skimmed milk,light milk,low fat milk,semi skimmed milk|42,3.4,5,0.8|250|250|d
    Oat milk||47,1,6.6,1.5|250|250|d
    Almond milk||17,0.5,0.6,1.2|250|250|d
    Soy milk||43,3.3,3,2|250|250|d
    Flat white|latte,cappuccino|50,2.7,4,2.6|240|240|d
    Coffee|black coffee,long black,americano,espresso|2,0.2,0,0|240|240|d
    Tea|green tea,black tea|1,0,0.2,0|240|240|d
    Hot chocolate||77,3.5,11,2.3|250|250|d
    Greek yoghurt|greek yogurt,yoghurt,yogurt,natural yoghurt,plain yoghurt|97,9,4,5|170|245
    Low-fat Greek yoghurt|skyr,fat free greek yoghurt,low fat greek yoghurt,low fat yoghurt,high protein yoghurt|60,10,4,0.4|170|245
    Cottage cheese||98,11,3.4,4.3|110|220
    Cheese|cheddar,cheddar cheese,slice of cheese,tasty cheese|402,25,1.3,33|21|113
    Mozzarella||280,22,2.2,21|30|113
    Feta||264,14,4,21|30|150
    Parmesan||431,38,4,29|10|100
    Halloumi||320,22,2,25|50|0
    Whey shake|protein shake,whey,scoop of whey,protein powder,scoop of protein,protein scoop|400,80,8,6|32|0
    Protein bar||360,33,35,11|60|0
    Chicken breast|chicken,grilled chicken breast,chicken fillet|165,31,0,3.6|150|140
    Chicken thigh||209,26,0,11|110|140
    Turkey|turkey breast|147,30,0,2|120|140
    Ham|sliced ham|115,18,1.5,4|30|0
    Bacon|bacon rasher,rasher of bacon|350,27,1,27|20|0
    Sausage|snag|290,14,6,23|75|0
    Steak|beef,beef steak,sirloin,rump steak,rump|210,29,0,10|200|0
    Beef mince|mince,ground beef,lean mince,lean beef mince|215,26,0,12|125|0
    Pork|pork chop,pork loin|200,27,0,10|150|0
    Lamb|lamb chop|250,25,0,17|120|0
    Salmon|salmon fillet|208,22,0,13|150|0
    Tuna|tuna tin,tin of tuna,can of tuna,tinned tuna|116,26,0,1|95|150
    White fish|fish,cod,barramundi,snapper|105,23,0,1|150|0
    Prawns|prawn,shrimp|99,24,0.2,0.3|12|0
    Tofu||130,14,3,8|125|0
    Tempeh||192,20,8,11|100|0
    Falafel||333,13,32,18|20|0
    Rice|white rice,cooked rice,jasmine rice,basmati rice,basmati|130,2.7,28,0.3|180|160
    Brown rice||123,2.7,26,1|180|195
    Dry rice|uncooked rice,raw rice|360,7,79,0.7|75|185
    Pasta|cooked pasta,spaghetti,penne,noodles|157,6,31,0.9|200|140
    Dry pasta|uncooked pasta,raw pasta,dry spaghetti|360,13,73,1.5|90|100
    Quinoa||120,4.4,21,1.9|185|185
    Couscous||112,3.8,23,0.2|160|157
    Potato|boiled potato,baked potato,mashed potato,mash|87,2,20,0.1|170|156
    Sweet potato|kumara|90,2,21,0.1|150|200
    Chips|fries,hot chips|300,3.5,40,14|120|0
    Lentils||116,9,20,0.4|150|198
    Chickpeas||139,7,22,2.6|120|164
    Black beans|beans,kidney beans|130,8.5,23,0.5|130|172
    Baked beans||94,5,15,0.4|200|254
    Edamame||121,12,9,5|80|155
    Peas||81,5,14,0.4|80|145
    Sweetcorn|corn|96,3.4,21,1.5|80|145
    Broccoli||35,2.4,7,0.4|90|91
    Spinach||23,2.9,3.6,0.4|30|30
    Carrot||41,0.9,10,0.2|60|128
    Tomato||18,0.9,3.9,0.2|120|180
    Cucumber||15,0.7,3.6,0.1|100|104
    Capsicum|bell pepper|28,1,6,0.3|120|150
    Mushrooms|mushroom|22,3,3.3,0.3|18|70
    Onion||40,1.1,9,0.1|110|160
    Salad|green salad,side salad,lettuce|18,1.3,3.3,0.2|80|50
    Banana||89,1.1,23,0.3|118|150
    Apple||52,0.3,14,0.2|180|125
    Orange||47,0.9,12,0.1|140|180
    Pear||57,0.4,15,0.1|175|140
    Mango||60,0.8,15,0.4|200|165
    Kiwi|kiwi fruit,kiwifruit|61,1.1,15,0.5|75|180
    Peach|nectarine|42,0.9,10,0.3|150|154
    Pineapple||50,0.5,13,0.1|85|165
    Watermelon||30,0.6,8,0.2|280|152
    Grapes||69,0.7,18,0.2|80|151
    Strawberries|strawberry|32,0.7,7.7,0.3|12|152
    Blueberries|berries,mixed berries,raspberries|55,0.8,13,0.4|75|148
    Dates|date,medjool date|280,1.8,75,0.2|24|0
    Raisins|sultanas|300,3,79,0.5|30|165
    Almonds|nuts,mixed nuts|600,20,20,52|28|143
    Walnuts||654,15,14,65|28|117
    Cashews||570,18,30,45|28|137
    Peanuts||570,26,16,49|28|146
    Chia seeds|chia|486,17,42,31|12|0
    Trail mix||462,14,45,29|40|140
    Olive oil|oil|884,0,0,100|14|216
    Mayonnaise|mayo|680,1,1,75|15|220
    Tomato sauce|ketchup|110,1,26,0.1|17|240
    Pesto||450,5,6,45|20|230
    Dark chocolate||590,8,46,42|20|0
    Chocolate|milk chocolate|535,7.7,59,30|25|0
    Biscuit|cookie|480,6,66,21|15|0
    Muffin|blueberry muffin|380,5,53,16|110|0
    Rice cakes|rice cake|387,8,81,2.8|9|0
    Crackers|cracker|420,10,72,10|7|0
    Crisps|potato chips|536,7,53,34|30|0
    Popcorn||390,12,78,4.5|25|8
    Ice cream||207,3.5,24,11|70|132
    Pizza|slice of pizza,pizza slice|266,11,33,10|107|0
    Burger|cheeseburger,hamburger|255,13,24,12|220|0
    Sushi roll|sushi|150,5,28,2|110|0
    Orange juice|juice,apple juice|45,0.6,10.5,0.1|250|250|d
    Coke|cola,soft drink,lemonade|42,0,10.6,0|375|250|d
    Diet coke|coke zero,diet soft drink|0,0,0,0|375|250|d
    Sports drink|gatorade,powerade|25,0,6,0|600|250|d
    Energy gel|gel|270,0,67,0|35|0
    Beer||43,0.5,3.6,0|375|250|d
    Wine|red wine,white wine|84,0.1,2.6,0|150|240|d
    Water|tap water,sparkling water,soda water,mineral water|0,0,0,0|250|250|d
    Sugar|white sugar,brown sugar|400,0,100,0|4|200
    Salt|pepper|0,0,0,0|1|0
    Soy sauce||53,8,5,0.6|15|255
    Barbecue sauce|bbq sauce|172,0.8,41,0.6|20|280
    """
    /// Grams in a single one of the small foods, for "20 almonds": the table's one is a serve.
    static let single: [String: Double] = ["Almonds": 1.2, "Walnuts": 4, "Cashews": 1.6, "Peanuts": 0.8, "Grapes": 5, "Blueberries": 1.5, "Raisins": 0.5, "Chips": 6, "Crisps": 2]
    static let foods: [Food] = table.split(separator: "\n").map { l in
        let a = l.trimmingCharacters(in: .whitespaces).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let n = a[2].split(separator: ",").map { Double($0)! }
        return Food(name: a[0], words: ([a[0]] + a[1].split(separator: ",").map(String.init)).map(norm), kcal: n[0], p: n[1], c: n[2], f: n[3],
                    one: Double(a[3])!, cup: Double(a[4])!, drink: a.count > 5)
    }
    static let byName: [String: Food] = {
        var o: [String: Food] = [:]
        for f in foods { for w in f.words where o[w] == nil { o[w] = f } }
        return o
    }()

    // MARK: reading

    /// Words that change nothing worth counting.
    static let filler: Set<String> = ["of", "some", "the", "my", "grilled", "cooked", "plain", "fresh", "roast", "roasted", "baked", "steamed", "toasted", "sliced", "chopped", "organic", "free", "range", "ripe", "medium", "about", "around", "approx"]
    static let sizes: [String: Double] = ["small": 0.75, "large": 1.3, "big": 1.3]
    static let numbers: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "half": 0.5, "couple": 2, "dozen": 12]
    static let grams: [String: Double] = ["g": 1, "gm": 1, "gram": 1, "grams": 1, "gr": 1, "kg": 1000, "ml": 1, "l": 1000, "litre": 1000, "litres": 1000, "oz": 28.35, "ounce": 28.35, "ounces": 28.35, "lb": 453.6, "lbs": 453.6]
    static let spoons: [String: Double] = ["tbsp": 15, "tablespoon": 15, "tablespoons": 15, "tsp": 5, "teaspoon": 5, "teaspoons": 5]
    static let ones: Set<String> = ["slice", "slices", "piece", "pieces", "scoop", "scoops", "serve", "serves", "serving", "servings", "tin", "tins", "can", "cans", "glass", "glasses", "bowl", "bowls", "plate", "handful", "handfuls", "x", "fillet", "fillets", "rasher", "rashers", "bottle", "bottles"]

    static func norm(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil).map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "/" ? String($0) : " " }.joined()
            .split(separator: " ").map { one(String($0)) }.joined(separator: " ")
    }
    /// "eggs" and "egg", "potatoes" and "potato", "berries" and "berry" are the same word.
    static func one(_ w: String) -> String {
        if w.count > 4, w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.count > 4, w.hasSuffix("oes") || w.hasSuffix("ches") || w.hasSuffix("shes") { return String(w.dropLast(2)) }
        if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss"), !w.hasSuffix("us") { return String(w.dropLast()) }
        return w
    }

    /// `own`: meals logged before (and saved ones); a name of theirs wins over the table.
    public init(_ text: String, own: [MealSheet.Meal] = [], list: FoodList = FoodList()) {
        var mine: [String: MealSheet.Meal] = [:]
        for m in own where m.cal > 0 { let k = Self.norm(m.n); if mine[k] == nil { mine[k] = m } }
        let marked = text.replacingOccurrences(of: #"(?<![\d.,])([1-9]\d{0,2}),(\d{3})(?![\d])"#, with: "$1$2", options: .regularExpression)   // "1,000 ml"
            .replacingOccurrences(of: #"(?<=\d),(?=\d)"#, with: ".", options: .regularExpression)
            .replacingOccurrences(of: #"\s(and|with|plus|&)\s"#, with: ",", options: [.regularExpression, .caseInsensitive])
            // A dash of milk in it, not a glass; a bottle of wine, not a glass.
            .replacingOccurrences(of: #"\b(coffee|tea|long black|americano|espresso)\s*,\s*((?:skim|light|oat|almond|soy)\s+)?milk\b"#, with: "$1,30 ml $2milk", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\b(?:(?:a|1|one)\s+)?bottle of ((?:red|white)\s+)?wine\b"#, with: "750 ml $1wine", options: [.regularExpression, .caseInsensitive])
        items = marked.components(separatedBy: CharacterSet(charactersIn: ",;+\n")).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.map { Self.read($0, mine, list) }
    }

    static func read(_ typed: String, _ mine: [String: MealSheet.Meal], _ list: FoodList = FoodList()) -> Item {
        var out = Item(typed: typed)
        var s = typed.lowercased()
        for (k, v) in ["\u{00BD}": ".5", "\u{00BC}": ".25", "\u{00BE}": ".75", "\u{00D7}": " x "] { s = s.replacingOccurrences(of: k, with: v) }
        s = s.replacingOccurrences(of: #"(\d)\s+\.(\d)"#, with: "$1.$2", options: .regularExpression)          // "1 ½"
            .replacingOccurrences(of: #"(\d)([a-z])"#, with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: #"([a-z])(\d)"#, with: "$1 $2", options: .regularExpression)
        let raw = s.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "/" ? String($0) : " " }.joined().split(separator: " ").map(String.init)
        var count: Double? = nil, unit: Double? = nil, cups = false, size = 1.0, words: [String] = []
        // "2 serves of almonds", "a handful": the serve, not that many of them.
        let served = raw.contains { ones.contains($0) && !["x", "piece", "pieces"].contains($0) }
        for w in raw {
            if let n = number(w) {
                // "1 1/2 cups": a half more, not half of it.
                if let c = count, w.contains("/"), c >= 1, c == c.rounded(), n < 1 { count = c + n; continue }
                // "half an avocado", "a 200 g steak": the numbers multiply; two plain numbers do not read.
                if let c = count { if Self.numbers[w] != nil || c == 1 || c == 0.5 { count = c * n } else { return out } } else { count = n }
            } else if let g = grams[w], count != nil, unit == nil { unit = g }
            else if let g = spoons[w], unit == nil { unit = g }
            else if w == "cup" || w == "cups" { cups = true }
            else if ones.contains(w), !(w == "x" && count == nil && words.isEmpty) { continue }
            else if let k = sizes[w] { size = k }
            else if !filler.contains(w) { words.append(one(w)) }
        }
        let key = words.joined(separator: " "), n = count ?? 1
        guard !key.isEmpty, n > 0 else { return out }
        // A meal of your own: that many of it (its weight is not known, so not by grams).
        if unit == nil, !cups, let m = mine[key] ?? mine[norm(typed)] {
            let k = mine[norm(typed)] != nil && mine[key] == nil ? 1 : n
            out.name = MealSheet.foodName(m.n, k); out.cal = m.cal * k; out.p = (m.p ?? 0) * k; out.c = (m.c ?? 0) * k; out.f = (m.f ?? 0) * k
            return out
        }
        guard let f = byName[key] else {
            // The long list, when it is plain which food is meant.
            guard let f = list.sure(words) else { return out }
            let one = f.serves.first?.g ?? 100, g: Double
            if let unit { g = n * unit } else if cups { guard let c = f.serves.first(where: { $0.name == "1 cup" }) else { return out }; g = n * c.g } else { g = n * one * size }
            guard g > 0, g <= 5000 else { return out }
            out.cal = f.kcal * g / 100; out.p = f.p * g / 100; out.c = (f.c ?? 0) * g / 100; out.f = (f.f ?? 0) * g / 100
            let plain = unit == nil && !cups && size == 1 && !f.serves.isEmpty
            out.name = f.name + (plain ? (n == 1 ? "" : " \u{00D7}" + JS.str(JS.round(n * 100) / 100)) : " \(JS.str(JS.round(g))) g")
            return out
        }
        let g: Double
        if let unit { g = n * unit } else if cups { guard f.cup > 0 else { return out }; g = n * f.cup } else { g = n * (n >= 2 && !served ? single[f.name] ?? f.one : f.one) * size }
        guard g > 0, g <= 5000 else { return out }
        out.cal = f.kcal * g / 100; out.p = f.p * g / 100; out.c = f.c * g / 100; out.f = f.f * g / 100
        let byCount = unit == nil && !cups && size == 1
        out.name = f.name + (byCount ? (n == 1 ? "" : " \u{00D7}" + JS.str(JS.round(n * 100) / 100)) : " \(JS.str(JS.round(g))) " + (f.drink ? "ml" : "g"))
        return out
    }
    static func number(_ w: String) -> Double? {
        if let n = numbers[w] { return n }
        let p = w.split(separator: "/", omittingEmptySubsequences: false)
        if p.count == 2, let a = Double(p[0]), let b = Double(p[1]), b > 0 { return a / b }
        return p.count == 1 ? Double(w).flatMap { $0.isFinite ? $0 : nil } : nil
    }
}

/* WHAT FITS: one or two things that finish the day: your usual and saved meals first, a few plain foods
   where those leave protein short. Nothing that goes past the calories left. */
public struct WhatFits: Equatable {
    public struct Pick: Equatable {
        public var meals: [MealSheet.Meal]
        public var cal: Double { meals.reduce(0) { $0 + $1.cal } }
        public var protein: Double { meals.reduce(0) { $0 + ($1.p ?? 0) } }
        public var name: String { meals.map(\.n).joined(separator: " + ") }
        public var sub: String { "\(groupedNumber(cal)) cal \u{00B7} \(JS.str(JS.round(protein))) g protein" }
    }
    public var picks: [Pick] = []
    /// From this hour, with this little left at least.
    static let from = 14.0, least = 150.0, over = 1.05

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        guard day.hour >= Self.from else { self.init(); return }
        let P = Pillars(day: day, records: records, content: content), t = P.targets(), e = P.eaten(day.today)
        let cal = t.cal - e.cal, pro = max(0, t.protein - e.protein)
        guard e.cal > 0, cal >= Self.least else { self.init(); return }
        self.init(cal: cal, protein: pro, target: t.cal, proteinTarget: t.protein, usual: MealSheet(day: day, records: records).usual)
    }
    init() {}
    init(cal: Double, protein pro: Double, target: Double, proteinTarget: Double, usual: [MealSheet.Meal]) {
        let staples = MealSheet.foods.map { MealSheet.Meal(n: $0.name, cal: $0.cal, p: $0.p) }
        let all = usual.map { ($0, 0.0) } + staples.filter { s in !usual.contains { $0.n == s.n } }.map { ($0, 0.06) }
        var best: [(pick: Pick, miss: Double)] = []
        func add(_ ms: [MealSheet.Meal], _ cost: Double) {
            let p = Pick(meals: ms)
            guard p.cal <= cal * Self.over else { return }
            best.append((p, max(0, cal - p.cal) / max(1, target) + 1.5 * max(0, pro - p.protein) / max(1, proteinTarget) + cost + 0.02 * Double(ms.count)))
        }
        for i in all.indices {
            add([all[i].0], all[i].1)
            for j in all.indices where j > i { add([all[i].0, all[j].0], all[i].1 + all[j].1) }
        }
        // Three that differ: no two share a meal unless there is nothing else.
        var used: Set<String> = []
        for b in best.sorted(by: { $0.miss != $1.miss ? $0.miss < $1.miss : $0.pick.name < $1.pick.name }) {
            guard picks.count < 3 else { break }
            let names = Set(b.pick.meals.map(\.n))
            if used.isDisjoint(with: names) { picks.append(b.pick); used.formUnion(names) }
        }
    }
}
