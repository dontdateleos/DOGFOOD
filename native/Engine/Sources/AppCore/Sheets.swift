import Foundation
import Engine
import StoreCore

/* What the big buttons on Fuel and Recover open, as the old app has them: Add water (waterSheet),
   Log a meal (mealSheet), See why (the charge sheet: the ring, what you woke with and each drain,
   then the inputs pushing the number up and pulling it down, paintScoreRing and paintScoreWhy),
   and the morning check-in (maybeAskMorning with its Studio summary and streak). Each works out
   what the sheet shows and the records a tap writes; the views only draw and call back. */

/// A record write: the key and its new value (nil deletes).
public typealias RecordWrite = (key: String, value: JSONValue?)

// MARK: Add water

public enum WaterSheet {
    /// "0.25 L today".
    public static func say(_ ml: Double) -> String { toFixed(ml / 1000, 2) + " L today" }
    /// The sheet's first line for today: with water in Apple Health, that too.
    public static func today(_ P: Pillars) -> String {
        let own = P.fuel(P.day.today)?.number("water") ?? 0, all = P.eaten(P.day.today).water
        return say(max(own, all)) + (all > own ? " \u{00B7} with Apple Health" : "")
    }
    public static let picks: [Double] = [-250, 250, 500, 750]

    /// The day's water after a tap (never under 0), and the fuel record with it, from what is stored.
    public static func add(_ delta: Double, records: RecordBag, today: String) -> (water: Double, write: RecordWrite) {
        var r = records.object("fuel:\(today)") ?? JSONObject([("meals", .array([])), ("water", .number(0))])
        if r["meals"]?.array == nil { r["meals"] = .array([]) }
        let w = max(0, (r.number("water") ?? 0) + delta)
        r["water"] = .number(w)
        return (w, ("fuel:\(today)", .object(r)))
    }
}

/* UNDO ON A DAY'S FOOD: only what that tap added or changed goes back. Whatever has come in since (another meal,
   a glass, Apple Health, your other phone) stays. */
public enum FuelUndo {
    public static func write(_ key: String, was: JSONValue?, wrote: JSONValue?, now: JSONValue?) -> RecordWrite {
        guard let w = wrote?.object, var r = now?.object else { return (key, was) }
        if now == wrote { return (key, was) }
        let old = was?.object
        func list(_ o: JSONObject?) -> [JSONValue] { o?["meals"]?.array ?? [] }
        func less(_ a: [JSONValue], _ b: [JSONValue]) -> [JSONValue] {
            var left = a
            for x in b { if let i = left.firstIndex(of: x) { left.remove(at: i) } }
            return left
        }
        let added = less(list(w), list(old)), gone = less(list(old), list(w))
        var ms = list(r)
        for (n, x) in added.enumerated() {
            guard let i = ms.firstIndex(of: x) else { continue }
            if gone.indices.contains(n) { ms[i] = gone[n] } else { ms.remove(at: i) }
        }
        r["meals"] = .array(ms)
        let water = (w.number("water") ?? 0) - (old?.number("water") ?? 0)
        if water != 0 { r["water"] = .number(max(0, (r.number("water") ?? 0) - water)) }
        return (key, .object(r))
    }
}

// MARK: Log a meal

public struct MealSheet {
    public struct Meal: Equatable {
        public var n: String, cal: Double, p: Double?, c: Double?, f: Double?, t: Double?
        public init(n: String, cal: Double, p: Double? = nil, c: Double? = nil, f: Double? = nil, t: Double? = nil) {
            self.n = n; self.cal = cal; self.p = p; self.c = c; self.f = f; self.t = t
        }
        init(_ o: JSONObject) {
            n = o.string("n") ?? o.string("name") ?? "Meal"
            cal = o.number("cal") ?? 0
            func opt(_ k: String) -> Double? { guard let v = o[k], v != .null, v.lenientString != "" else { return nil }; return v.lenientNumber }
            p = opt("p"); c = opt("c"); f = opt("f"); t = o.number("t")
        }
        var json: JSONValue {
            func n(_ v: Double?) -> JSONValue { v.map { .number($0) } ?? .null }
            var o = JSONObject([("n", .string(self.n)), ("cal", .number(cal)), ("p", n(p)), ("c", n(c)), ("f", n(f))])
            if let t { o["t"] = .number(t) }
            return .object(o)
        }
        public var favKey: String { "\(n)|\(JS.str(cal))" }
        /// "420 cal · 18 g": a chip's second line.
        public var chip: String { groupedNumber(cal) + " cal" + (p.map { " \u{00B7} \(JS.str($0)) g" } ?? "") }
        /// "250 cal · 18 g protein · 60 g carbs": a logged meal's line.
        public var macros: String {
            groupedNumber(cal) + " cal" + (p.map { " \u{00B7} \(JS.str($0)) g protein" } ?? "")
                + (c.map { " \u{00B7} \(JS.str($0)) g carbs" } ?? "") + (f.map { " \u{00B7} \(JS.str($0)) g fat" } ?? "")
        }
    }
    /// FOODS: the common foods, shown only while there is nothing saved or recent.
    public static let foods: [(name: String, cal: Double, p: Double)] = [
        ("Chicken 150 g", 250, 46), ("Whey shake", 130, 25), ("Eggs \u{00D7}3", 210, 18),
        ("Greek yoghurt", 150, 15), ("Tuna tin", 120, 26), ("Rice cup", 200, 4)]
    /// What is wrong with the calories typed (nil: 1 to 5000, fine).
    public static func caloriesProblem(_ typed: String) -> String? {
        guard let v = Int(typed.trimmingCharacters(in: .whitespaces)) else { return "Add the calories." }
        if v < 1 { return "Calories need to be 1 or more." }
        if v > 5000 { return "Calories need to be 5,000 or less." }
        return nil
    }
    /// A food's name at a portion: Chicken 150 g at x1.5 is Chicken 225 g.
    public static func foodName(_ n: String, _ m: Double) -> String {
        if m == 1 { return n }
        if let r = n.range(of: #"(\d+)\s*g$"#, options: .regularExpression), let g = Double(n[r].filter(\.isNumber)) {
            return String(n[..<r.lowerBound]) + JS.str(JS.round(g * m)) + " g"
        }
        if let r = n.range(of: #"×(\d+(?:\.\d+)?)$"#, options: .regularExpression), let x = Double(n[r].dropFirst()) {
            return String(n[..<r.lowerBound]) + "\u{00D7}" + JS.str(JS.round(x * m * 10) / 10)
        }
        return n + " \u{00D7}" + JS.str(m)
    }

    public let today: String
    /// The name a meal gets when none is typed: Breakfast before 11, Lunch before 15, Dinner before 21.
    public let defaultName: String
    public let saved: [Meal]
    public let recent: [Meal]
    public let yesterday: [Meal]
    let favs: [Meal]
    let records: RecordBag
    let day: AppDay

    public init(day: AppDay, records: RecordBag) {
        self.records = records; self.day = day
        today = day.today
        let hr = day.hour
        defaultName = hr < 11 ? "Breakfast" : hr < 15 ? "Lunch" : hr < 21 ? "Dinner" : "Snack"
        favs = (records["settings:fuelFavs"]?.array ?? []).compactMap { $0.object.map(Meal.init) }
        saved = Array(favs.prefix(8))
        var seen: [String: Int] = [:], out: [(m: Meal, n: Int)] = [], y: [Meal] = []
        for k in 1...14 {
            guard let meals = records.object("fuel:\(Day.shift(day.today, -k))")?.objects("meals") else { continue }
            let ms = meals.map(Meal.init)
            if k == 1 { y = ms }
            for m in ms where m.cal > 0 {
                if let i = seen[m.favKey] { out[i].n += 1 } else { seen[m.favKey] = out.count; out.append((m, 1)) }
            }
        }
        let favKeys = Set(favs.map(\.favKey))
        let byCount = Array(out.enumerated().sorted { $0.element.n != $1.element.n ? $0.element.n > $1.element.n : $0.offset < $1.offset }
            .map(\.element.m).filter { !favKeys.contains($0.favKey) }.prefix(4))
        yesterday = y
        // USUAL NOW: what you most often log around this time of day (within 2.5 h of the hour,
        // the last 28 days, twice at least), for one tap on Fuel itself.
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let nowH = day.hour
        var near: [String: (m: Meal, n: Int, last: Double)] = [:]
        for k in 1...28 {
            for m in (records.object("fuel:\(Day.shift(day.today, -k))")?.objects("meals") ?? []).map(Meal.init) where m.cal > 0 {
                guard let t = m.t else { continue }
                let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: t / 1000))
                let h = Double(c.hour!) + Double(c.minute!) / 60
                guard abs(h - nowH) <= 2.5 else { continue }
                let e = near[m.favKey]
                near[m.favKey] = (m, (e?.n ?? 0) + 1, max(e?.last ?? 0, t))
            }
        }
        let loggedToday = Set((records.object("fuel:\(day.today)")?.objects("meals") ?? []).map { Meal($0).favKey })
        usualNow = Array(near.values.filter { $0.n >= 2 && !loggedToday.contains($0.m.favKey) }
            .sorted { $0.n != $1.n ? $0.n > $1.n : $0.last > $1.last }.map(\.m).prefix(2))
        // Log meal's Recent leads with what you usually have about now.
        let lead = usualNow.filter { !favKeys.contains($0.favKey) }
        recent = Array((lead + byCount.filter { r in !lead.contains { $0.favKey == r.favKey } }).prefix(4))
    }
    /// Saved meals, then what the last four weeks had, most often first: for What fits and a typed line.
    public var usual: [Meal] {
        var seen: [String: (m: Meal, n: Int, at: Int)] = [:], names: Set<String> = [], out: [Meal] = []
        for k in 1...28 { for m in meals(Day.shift(today, -k)) where m.cal > 0 { seen[m.favKey] = (seen[m.favKey]?.m ?? m, (seen[m.favKey]?.n ?? 0) + 1, seen[m.favKey]?.at ?? k) } }
        for m in favs + seen.values.sorted(by: { $0.n != $1.n ? $0.n > $1.n : $0.at != $1.at ? $0.at < $1.at : $0.m.favKey < $1.m.favKey }).map(\.m) where names.insert(m.n.lowercased()).inserted { out.append(m) }
        return Array(out.prefix(24))
    }
    /// Every meal logged in the last six months and today, newest first, after the saved ones: what a typed line knows by name.
    public var known: [Meal] {
        var names: Set<String> = [], out: [Meal] = []
        for m in favs + (0...180).flatMap({ meals(Day.shift(today, -$0)) }) where m.cal > 0 && names.insert(m.n.lowercased()).inserted { out.append(m) }
        return out
    }
    /// Up to two meals you usually have around now (not already logged today).
    public var usualNow: [Meal] = []

    public var showFoods: Bool { saved.isEmpty && recent.isEmpty && yesterday.isEmpty }
    /// "2 meals · 1,030 cal" under Same as yesterday.
    public var yesterdayLine: String {
        "\(yesterday.count) meal\(yesterday.count > 1 ? "s" : "") \u{00B7} " + groupedNumber(yesterday.reduce(0) { $0 + $1.cal }) + " cal"
    }
    func rec(_ d: String) -> JSONObject {
        var r = records.object("fuel:\(d)") ?? JSONObject([("meals", .array([])), ("water", .number(0))])
        if r["meals"]?.array == nil { r["meals"] = .array([]) }
        return r
    }
    public func meals(_ d: String) -> [Meal] { (rec(d).objects("meals") ?? []).map(Meal.init) }
    public func isFav(_ m: Meal) -> Bool { favs.contains { $0.favKey == m.favKey } }
    /// "Apple Health: 1,890 cal, 112 g protein. The larger counts." when Health has the day's food.
    public func healthLine(_ d: String) -> String? {
        guard let h = rec(d).object("health"), let cal = h.number("cal"), cal > 0 else { return nil }
        let rule = (h["times"]?.array?.isEmpty ?? true) ? " The larger counts."
            : " Meals logged here add to that, unless Health has food within 90 min of one."
        return "Apple Health: \(groupedNumber(cal)) cal" + ((h.number("p") ?? 0) > 0 ? ", \(JS.str(JS.round(h.number("p")!))) g protein" : "") + "." + rule
    }
    /// "Today", "Yesterday" or "Monday 15 Jun".
    public static func dayTitle(_ d: String, today: String) -> String {
        if d == today { return "Today" }
        if d == Day.shift(today, -1) { return "Yesterday" }
        let p = d.split(separator: "-").compactMap { Int($0) }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return p.count == 3 ? "\(RecoverScreen.weekdayName(d)) \(p[2]) \(months[p[1] - 1])" : d
    }
    /// The seven days a meal can go on: Today, Yesterday, then "Monday 15 Jun".
    public func dayOptions() -> [(date: String, label: String)] {
        (0..<7).map { k in
            let d = Day.shift(today, -k)
            return (d, Self.dayTitle(d, today: today))
        }
    }

    private func with(_ d: String, _ edit: (inout [JSONValue]) -> Void) -> RecordWrite {
        var r = rec(d)
        var ms = r["meals"]?.array ?? []
        edit(&ms)
        r["meals"] = .array(ms)
        return ("fuel:\(d)", .object(r))
    }
    /// Save meal: a new one, or the one at `index` changed (it keeps when it was logged).
    public func save(_ m: Meal, on d: String, replacing index: Int? = nil, nowMs: Double) -> RecordWrite {
        with(d) { ms in
            var m = m
            if let i = index, ms.indices.contains(i) { m.t = ms[i].object?.number("t") ?? nowMs; ms[i] = m.json }
            else { m.t = d == today ? nowMs : usualTime(m, on: d); ms.append(m.json) }
        }
    }
    /// When a meal put on another day was most likely eaten: its own time of day, else what its name
    /// says. (Stamped with now, as before, it taught "usual now" the wrong hour and stopped counting
    /// on a day Health had food.)
    func usualTime(_ m: Meal, on d: String) -> Double {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let usual: [String: Double] = ["Breakfast": 8, "Lunch": 12.5, "Dinner": 19, "Snack": 16]
        var h: Double = usual[m.n] ?? 12.5
        if let t = m.t {
            let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: t / 1000))
            h = Double(c.hour!) + Double(c.minute!) / 60
        }
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let at = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: Whole.int((h * 60).rounded()) / 60, minute: Whole.int((h * 60).rounded()) % 60)) else { return m.t ?? 0 }
        return at.timeIntervalSince1970 * 1000
    }
    /// One tap on a saved or recent chip.
    public func quick(_ add: [Meal], on d: String, nowMs: Double) -> RecordWrite {
        with(d) { ms in for var m in add { m.t = d == today ? nowMs : usualTime(m, on: d); ms.append(m.json) } }
    }
    /// Same as yesterday: each meal at its own time of day.
    public func again(on d: String) -> RecordWrite {
        with(d) { ms in for var m in yesterday { m.t = usualTime(m, on: d); ms.append(m.json) } }
    }
    public func remove(at i: Int, on d: String) -> RecordWrite { with(d) { ms in if ms.indices.contains(i) { ms.remove(at: i) } } }
    /// Undo for a removal: the meal back where it was.
    public func restore(_ m: JSONValue, at i: Int, on d: String) -> RecordWrite { with(d) { ms in ms.insert(m, at: min(i, ms.count)) } }
    public func stored(at i: Int, on d: String) -> JSONValue? { let a = rec(d)["meals"]?.array ?? []; return a.indices.contains(i) ? a[i] : nil }
    /// The star: saved meals first, at most 12.
    public func toggleFav(_ m: Meal) -> RecordWrite {
        var f = favs
        if isFav(m) { f.removeAll { $0.favKey == m.favKey } }
        else { var s = m; s.t = nil; f.insert(s, at: 0); f = Array(f.prefix(12)) }
        return ("settings:fuelFavs", .array(f.map(\.json)))
    }
}

// MARK: Your targets

/// Lose, hold or gain, and any number you would rather set yourself (the old app's body goal and
/// Your targets sheets, one sheet here). An empty box is worked out for you.
public struct TargetsSheet {
    public static let goals: [(key: String, label: String)] = [("lose", "Lose"), ("maintain", "Hold"), ("gain", "Gain")]
    public let targets: Pillars.Targets
    public let units: Units
    /// The boxes as they stand: your own numbers, empty where automatic.
    public let cal: String, protein: String, water: String
    let own: JSONObject

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        targets = Pillars(day: day, records: records, content: content).targets()
        units = Units(records)
        let mine = records.object("settings:fuelTarget") ?? JSONObject()
        own = mine
        func box(_ k: String) -> String { mine.number(k).flatMap { $0 > 0 ? JS.str($0) : nil } ?? "" }
        cal = box("cal"); protein = box("protein"); water = box("waterL")
    }
    public var goal: String { targets.goal }
    /// "About 0.4 kg a week. 400 cal under what you use."
    public var goalLine: String {
        if targets.calOwn { return "Your own calories are set below, so this only sets protein." }
        let step = targets.cal - targets.maint - targets.eased
        if targets.goal == "maintain" || step == 0 { return "Eat what you use: \(groupedNumber(targets.maint)) cal today." }
        let kg = toFixed(abs(step) * 7 / Pillars.kcalPerKgBody, 1)
        let pace = "About " + units.text(kg + " kg") + " a week. "
        let gap = groupedNumber(abs(step)) + (step < 0 ? " cal under what you use." : " cal over what you use.")
        let moved = targets.eased > 0 ? " Big day: \(groupedNumber(targets.eased)) of it back today, taken from your rest days."
            : targets.eased < 0 ? " Rest day: \(groupedNumber(-targets.eased)) lower today, to feed this week\u{2019}s big day." : ""
        return pace + gap + moved + (targets.goal == "lose" && targets.atFloor ? " Held at the safe floor today." : "")
    }
    /// What the scale and the meals have said so far.
    public var learnedLine: String {
        if targets.calOwn { return "Your own calories stay as you set them." }
        guard targets.weight != nil else { return "Add your weight in Plan \u{203A} Weight for a target that is yours. This one is for an average person." }
        guard let l = targets.learned else { return "Corrects itself after about two weeks of meals and weigh-ins." }
        let from = "From \(l.days) days of meals and \(l.weighIns) weigh-ins, "
        if targets.adj == 0 { return from + "the formula fits you." }
        return from + "you use about \(groupedNumber(abs(targets.adj))) cal \(targets.adj > 0 ? "more" : "less") a day than the formula says. Counted in."
    }
    public static func setGoal(_ dir: String, today: String) -> RecordWrite {
        ("settings:bodyGoal", .object(JSONObject([("dir", .string(dir)), ("d", .string(today))])))
    }
    /// What is wrong with a number typed; nil when fine or empty.
    public static func problem(cal: String, protein: String, water: String) -> String? {
        func bad(_ s: String, _ lo: Double, _ hi: Double) -> Bool { let t = s.trimmingCharacters(in: .whitespaces); return !t.isEmpty && !(number(t).map { $0 >= lo && $0 <= hi } ?? false) }
        if bad(cal, 800, 8000) { return "Calories: 800 to 8,000." }
        if bad(protein, 20, 400) { return "Protein: 20 to 400 g." }
        if bad(water, 1, 8) { return "Water: 1 to 8 L." }
        return nil
    }
    static func number(_ s: String) -> Double? { Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    /// Save: an empty box goes back to automatic; carbs, fat and anything else kept there stay.
    public func save(cal: String, protein: String, water: String) -> RecordWrite {
        var o = own
        for (k, v) in [("cal", cal), ("protein", protein), ("waterL", water)] { o[k] = Self.number(v).map { .number($0) } }
        return ("settings:fuelTarget", .object(o))
    }
}

// MARK: See why

public struct ChargeWhy {
    public struct Row: Equatable { public var icon: String, label: String, value: String
        /// Which part of the bar this row is (its shade there); nil for "Woke with".
        public var shade: Int? = nil }
    public struct Driver: Equatable { public var k: String, label: String, pts: Double; public var days = 0 }
    /// Today as one bar from 0 to 100: what is left in ink, what a nap gave back, then each thing
    /// that took some, up to what you woke with. The parts are the rows' own numbers, so they add
    /// up as the rows do.
    public struct Bar: Equatable {
        public enum Kind: String { case left, gain, drain }
        public struct Seg: Equatable { public var label: String, kind: Kind; public var from: Double, to: Double; public var shade: Int }
        public var now: Double, woke: Double
        public var segs: [Seg]
        public var spoken: String
    }
    public let bar: Bar?
    /// The number in the ring (what is left), its band, and the ring's share.
    public let value: Double?
    public let band: Band.Mark?
    /// "Woke with" and each drain, with when.
    public let rows: [Row]
    public let up: [Driver]
    public let down: [Driver]
    /// What the day has done since you woke: under nothing what it spent, over it what a nap gave back.
    public let today: [Driver]
    public let tagNote: String?

    static let labelUp = ["form": "Training going well", "hrvTrend": "HRV above normal", "rhrTrend": "Resting HR low", "rhrAcute": "Low resting HR last night",
        "sleep": "Good sleep", "hrvAcute": "Good HRV last night", "sleepDebt": "No sleep debt", "regularity": "Steady wake time", "illnessCh": "Breathing and temperature normal",
        "fitFatigue": "Training load balanced", "activity": "Normal day on your feet", "circadian": "Good time to train", "localFatigue": "Muscles fresh",
        "nadir": "Heart rate settled early", "bedtime": "Usual bedtime", "jetLag": "No jet lag", "hydration": "Well hydrated"]
    static let labelDown = ["form": "Sessions below your trend", "hrvTrend": "HRV below normal", "rhrTrend": "Resting HR up", "rhrAcute": "High resting HR last night",
        "sleep": "Short sleep", "hrvAcute": "Low HRV last night", "sleepDebt": "Sleep debt", "regularity": "Wake time all over", "illnessCh": "Body under strain",
        "fitFatigue": "Training load high", "activity": "Busy day on your feet", "circadian": "Soon after waking", "localFatigue": "Muscles still recovering",
        "nadir": "Heart rate settled late", "bedtime": "Late bedtime", "jetLag": "Jet lag", "hydration": "Low morning weight"]
    static let partName = ["lift": "Lift", "run": "Run", "cardio": "Cardio", "day": "Busy day", "long day": "Long day", "low fuel": "Low fuel", "low water": "Low water",
                           "underfuelled": "Underfuelled", "conditioning": "Conditioning", "nap": "Nap"]
    static let partIcon = ["lift": "strength", "run": "run", "cardio": "run", "day": "steps", "long day": "longday"]

    public init(_ r: Readings) {
        let ch = r.charge
        value = ch.map { JS.round($0.charge) }
        today = (ch?.parts ?? []).map { Driver(k: $0.label, label: Self.partName[$0.label] ?? $0.label, pts: -$0.pts) }
        band = Band.of(value, early: r.early, target: false)
        if let ch {
            var cal = Calendar(identifier: .gregorian); cal.timeZone = r.day.timeZone
            func clock(_ ms: Double) -> String {
                let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
                return String(format: "%02d:%02d", c.hour!, c.minute!)
            }
            rows = [Row(icon: "sleep", label: "Woke with", value: JS.str(JS.round(ch.start)))]
                + ch.parts.enumerated().map { i, p in Row(icon: Self.partIcon[p.label] ?? "drain", label: (Self.partName[p.label] ?? p.label) + (p.at.map { " \u{00B7} " + clock($0) } ?? ""),
                                          value: p.pts < 0 ? "+" + JS.str(-p.pts) : "\u{2212}" + JS.str(p.pts), shade: i) }
            bar = Self.bar(ch, labels: rows.dropFirst().map(\.label))
        } else { rows = []; bar = nil }
        // A gate (unwell, strain, an injury) first: it is usually most of it.
        let sr = Self.morning(r)
        let all = Self.driversNow(sr), gate = Self.gate(sr)
        let d = all.filter { JS.round($0.pts) != 0 && $0.k != gate?.k }
        var dn = (gate.map { [$0] } ?? []) + d.filter { $0.pts < 0 }.prefix(gate == nil ? 3 : 2)
        var u = Array(d.filter { $0.pts > 0 }.reversed().prefix(3))
        // What is not listed, so the columns add up to how far you woke from 50.
        if sr.available {
            let rest = JS.round(JS.round(ch?.start ?? sr.shown) - 50 - (dn + u).reduce(0) { $0 + JS.round($1.pts) })
            if rest <= -1 { dn.append(Driver(k: "rest", label: "Everything else", pts: rest)) } else if rest >= 1 { u.append(Driver(k: "rest", label: "Everything else", pts: rest)) }
        }
        down = dn; up = u
        let names = [("tagStress", "stress"), ("tagTravel", "travel"), ("tagCaffeine", "late caffeine")]
        var tags: [String] = []
        if r.sr.available, let i = r.sr.win.dates.lastIndex(of: r.day.today), let e = r.sr.win.entries[i] {
            let v = ["tagStress": e.tagStress, "tagTravel": e.tagTravel, "tagCaffeine": e.tagCaffeine]
            tags = names.filter { (v[$0.0] ?? nil).map { $0 > 0 } ?? false }.map(\.1)
        }
        let napped = ch?.parts.contains { $0.label == "nap" } ?? false
        let notes = [napped ? "A nap gives back a few points, never a whole night." : nil, r.shortOnSleep ? "You have slept well under your need for a while. Charge compares you with yourself, so a normal score here is not a rested one." : nil,
                     tags.isEmpty ? nil : "Tagged \(tags.joined(separator: ", ")). A day like this does not set your normal."]
        tagNote = notes.contains { $0 != nil } ? notes.compactMap { $0 }.joined(separator: " ") : nil
    }

    /// The bar's parts: ink to what is left less the nap's points, the nap, then each drain in turn.
    /// When the day spent more than there was (Charge stops at 0), the drains share what there was.
    static func bar(_ ch: Charge.Result, labels: [String]) -> Bar {
        let now = max(0, min(100, JS.round(ch.charge))), woke = max(0, min(100, JS.round(ch.start)))
        let gain = ch.parts.filter { $0.pts < 0 }.reduce(0) { $0 - $1.pts }, spent = ch.parts.filter { $0.pts > 0 }.reduce(0) { $0 + $1.pts }
        let g = min(now, gain), room = min(100 - now, spent)
        var segs = [Bar.Seg(label: "Left", kind: .left, from: 0, to: now - g, shade: -1)]
        var x = now - g
        for (i, p) in ch.parts.enumerated() where p.pts < 0 && gain > 0 {
            let w = -p.pts / gain * g
            segs.append(Bar.Seg(label: i < labels.count ? labels[i] : p.label, kind: .gain, from: x, to: x + w, shade: i)); x += w
        }
        x = now
        for (i, p) in ch.parts.enumerated() where p.pts > 0 && spent > 0 {
            let w = p.pts / spent * room
            segs.append(Bar.Seg(label: i < labels.count ? labels[i] : p.label, kind: .drain, from: x, to: x + w, shade: i)); x += w
        }
        let took = ch.parts.enumerated().filter { $0.element.pts != 0 }.map { i, p in
            (i < labels.count ? labels[i] : p.label) + (p.pts < 0 ? " gave \(JS.str(-p.pts))" : " took \(JS.str(p.pts))") }
        let spoken = "Charge \(JS.str(now)) of 100. Woke with \(JS.str(woke))." + (took.isEmpty ? "" : " " + took.joined(separator: ", ") + ".")
        return Bar(now: now, woke: woke, segs: segs.filter { $0.to > $0.from || $0.kind == .left }, spoken: spoken)
    }

    /// Nothing to say: the web hides the block.
    public var hasWhy: Bool { !up.isEmpty || !down.isEmpty || tagNote != nil }

    /// The morning as you woke to it. A session logged today moves the score's own inputs (sorer muscles, a heavier
    /// week) and is already counted as one of today's parts, so once there is one the morning is worked out without it.
    static func morning(_ r: Readings) -> Readiness.Result {
        guard r.sr.available, let start = r.charge?.start, JS.round(start) != JS.round(r.sr.shown) else { return r.sr }
        var m = r.inputs
        let t = r.day.today
        m.sessions = m.sessions.filter { $0.date != t }
        m.entries[t]?.appleRuns = nil; m.entries[t]?.appleWorkouts = nil
        let again = Readiness.compute(asOf: t, m)
        return again.available ? again : r.sr
    }
    /// What holds the whole score back this morning, and by how much.
    static func gate(_ sr: Readiness.Result) -> Driver? {
        guard sr.available, sr.gate < 1, sr.gate > 0 else { return nil }
        let e = sr.win.entries.last ?? nil
        let k = (e?.unwell ?? 0) > 0 ? "unwell" : sr.illness.firing ? "strain" : "injury"
        let words = ["unwell": "You said unwell", "strain": "Body under strain", "injury": "Injury"]
        return Driver(k: k, label: words[k]!, pts: sr.shown - min(100, sr.shown / sr.gate))
    }
    /// What holds the score back, then today's inputs, lowest first.
    public static func driversNow(_ r: Readings) -> [Driver] { driversNow(r.sr) }
    static func driversNow(_ sr: Readiness.Result) -> [Driver] {
        // The score is how far today sits from your own middle, so the parts are stretched to that
        // distance: what is listed then adds up to the number shown.
        var d = drivers(sr)
        let g = gate(sr), sum = d.reduce(0) { $0 + $1.pts }, far = sr.shown - (g?.pts ?? 0) - 50
        if abs(sum) >= 3, sum * far > 0 {
            let f = max(0.5, min(2.5, far / sum))
            for i in d.indices { d[i].pts *= f }
        }
        return (g.map { [$0] } ?? []) + d
    }

    /// srDriversToday: each input's share of today's number, in points, lowest first.
    public static func drivers(_ sr: Readiness.Result) -> [Driver] {
        guard sr.available else { return [] }
        return pointsFor(sr, sr.parts).enumerated().sorted { $0.element.1 != $1.element.1 ? $0.element.1 < $1.element.1 : $0.offset < $1.offset }.map { e in
            let (k, p) = e.element
            return Driver(k: k, label: (p < 0 ? labelDown[k] : labelUp[k]) ?? k, pts: p)
        }
    }

    /// srDriversWeek: each input's points averaged over the last `days` mornings logged, lowest first.
    public static func driversWeek(_ sr: Readiness.Result, days: Int = 7) -> [Driver] {
        guard sr.available else { return [] }
        let win = sr.win, n = win.dates.count
        var sum: [String: Double] = [:], cnt: [String: Int] = [:], order: [String] = []
        for i in max(0, n - days)..<n where win.entries[i] != nil {
            for (k, p) in pointsFor(sr, Readiness.componentsOn(win, i)) {
                if sum[k] == nil { order.append(k) }
                sum[k, default: 0] += p; cnt[k, default: 0] += 1
            }
        }
        var avg: [(i: Int, k: String, p: Double)] = []
        for (i, k) in order.enumerated() { avg.append((i, k, sum[k]! / Double(cnt[k]!))) }
        avg.sort { a, b in a.p != b.p ? a.p < b.p : a.i < b.i }
        return avg.map { a in
            let label: String = (a.p < 0 ? labelDown[a.k] : labelUp[a.k]) ?? a.k
            return Driver(k: a.k, label: label, pts: a.p, days: cnt[a.k]!)
        }
    }

    /// srDriverPoints: each input's share of the number, in points, for these readings.
    static func pointsFor(_ sr: Readiness.Result, _ parts: Readiness.Parts) -> [(String, Double)] {
        let W = sr.weightsUsed ?? Readiness.prior
        let B = sr.weightBudget > 0 ? sr.weightBudget : 1
        let M = sr.maturity
        var terms: [(String, Double)] = []
        for (k, w0) in Readiness.weights where !k.hasPrefix("hrv") {
            guard let v = parts[k], !v.isNaN else { continue }
            terms.append((k, (W[k] ?? w0) * v / B * M))
        }
        var out: [(String, Double)] = []
        if let std = sr.std {
            var zr = 0.0
            var dev: [(String, Double)] = []
            for (k, _) in terms {
                let w = (W[k] ?? Readiness.prior[k]!) / B
                zr += w * parts[k]!
                dev.append((k, w * (parts[k]! - (sr.termMed[k] ?? 0))))
            }
            let zc = max(-4, min(4, (zr - std.med) / std.sig))
            let th = tanh(Readiness.stdK * zc)
            let slope = 50 * Readiness.stdK * (1 - th * th) / std.sig * sr.adaptS * sr.gate
            out = dev.map { ($0.0, $0.1 * slope) }
        } else {
            let z = terms.reduce(0) { $0 + $1.1 }
            let th = tanh(Readiness.tanhK * z)
            let slope = 50 * Readiness.tanhK * (1 - th * th) * sr.gate
            out = terms.map { ($0.0, $0.1 * slope) }
        }
        return out
    }
    /// fmtPts: "+3", "−10", "0".
    public static func points(_ p: Double) -> String { let r = Whole.int(JS.round(p)); return r > 0 ? "+\(r)" : r < 0 ? "\u{2212}\(-r)" : "0" }
}

// MARK: The morning check-in

public struct MorningCheckIn {
    public struct Summary: Equatable {
        public var charge: Double?
        public var band: Band.Mark?
        public var say: String?
        /// "7 h" or "7 h 15", and its label ("Sleep · 80").
        public var sleep: String, sleepLabel: String
        public var rhr: Double?
    }
    public let today: String
    public let entry: JSONObject?
    /// Last night is not in yet (or the sheet was opened to change it): the night is asked.
    public let askNight: Bool
    /// The Studio summary at the top, once last night is in (not a guess).
    public let summary: Summary?
    /// The check-in streak, as the card counts it.
    public let streak: Int
    /// Today's check-in is already in (Done then does not count up).
    public let todayDone: Bool
    /// Your usual night, the median of the last fourteen: hours (to the quarter) and wake time.
    public let usualHours: Double?
    public let usualWake: String?

    public init(day: AppDay, records: RecordBag, content: EngineContent, editNight: Bool = false, date: String? = nil) {
        // `date`: another night, from Sleep's week.
        let night = date ?? day.today
        today = night
        let e = records.object("entry:\(night)")
        entry = e
        func blank(_ f: String) -> Bool { guard let v = e?[f], v != .null else { return true }; return v.lenientString == "" }
        askNight = editNight || e == nil || blank("durationHrs")
        let st = RecoverScreen.checkins(records, day)
        streak = st.todayDone ? st.n : max(st.n, 0)
        todayDone = st.todayDone
        // usualNight
        let keys = records.keys(prefix: "entry:").filter { $0 != "entry:\(night)" }.sorted().reversed().prefix(14)
        var hrs: [Double] = [], wake: [Double] = []
        for k in keys {
            guard let o = records.object(k) else { continue }
            if let h = o["durationHrs"]?.lenientString.flatMap(Self.parseFloat) { hrs.append(h) }
            if case .string(let w)? = o["wakeClock"], w.range(of: #"^\d{1,2}:\d{2}"#, options: .regularExpression) != nil {
                let p = w.split(separator: ":").map { Double($0.prefix(2)) ?? 0 }
                wake.append(p[0] * 60 + p[1])
            }
        }
        func med(_ a: [Double]) -> Double? { a.isEmpty ? nil : a.sorted()[(a.count - 1) / 2] }
        usualHours = med(hrs).map { JS.round($0 * 4) / 4 }
        usualWake = med(wake).map { m in let r = Whole.int(JS.round(m / 5) * 5); return String(format: "%02d:%02d", r / 60, r % 60) }
        // The summary: only when last night is in and is not a guess.
        if !editNight, let e, let h = e.number("durationHrs"), !blank("durationHrs"), (e.number("sleepEst") ?? 0) == 0 {
            let r = Readings(day: day, records: records, content: content)
            var charge: Double? = nil, early = true
            if r.sr.available {
                let v = r.charge?.start ?? r.sr.shown
                if v.isFinite { charge = JS.round(v) }
                early = r.sr.maturity < 0.5
            }
            let b = charge.flatMap { Band.of($0, early: early, target: false) }
            let say = b.flatMap { Band.say["charge"]?[$0.k] }.map { "\($0.0). \($0.1)" }
            let ps = Pillars(day: day, records: records, content: content).scores()
            let m = Whole.int(JS.round(h * 60))
            summary = Summary(charge: charge, band: b, say: say, sleep: "\(m / 60) h" + (m % 60 != 0 ? " " + String(format: "%02d", m % 60) : ""),
                              sleepLabel: "Sleep" + (ps.sleep.map { " \u{00B7} score \(JS.str(JS.round($0)))" } ?? ""),
                              rhr: e.number("restingHR").map(JS.round))
        } else { summary = nil }
    }
    static func parseFloat(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let r = t.range(of: #"^[-+]?(\d+\.?\d*|\.\d+)"#, options: .regularExpression) else { return nil }
        return Double(t[r])
    }

    /// The answer picked when the sheet opens: what today holds, else the ordinary one ("0").
    public func picked(_ f: String) -> String {
        guard let v = entry?[f], v != .null, let s = v.lenientString, s != "" else { return "0" }
        return s
    }
    public func answered(_ f: String) -> Bool { guard let v = entry?[f], v != .null else { return false }; return v.lenientString != "" }
    public func tagOn(_ f: String) -> Bool { (entry?.number(f) ?? 0) > 0 }
    public static let alcohol = [("0", "None"), ("1", "A drink or two"), ("2", "More")]
    public static let unwell = [("0", "Fine"), ("1", "Unwell")]
    public static let tags = [("tagStress", "Stress"), ("tagTravel", "Travel"), ("tagCaffeine", "Late caffeine")]
    /// "7 h 30": hours as people say them.
    /// Hours as the check-in's field shows them: "7:30" (a number pad with punctuation can type it).
    public static func hmField(_ h: Double) -> String { let m = Whole.int(JS.round(h * 60)); return "\(m / 60):" + String(format: "%02d", m % 60) }
    /// What was typed in the hours field, as hours: "7:30", "7 h 30", "7h", "7.5" or "7,5". nil: none of those.
    public static func hoursValue(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let r = t.range(of: #"^(\d+)\s*(h|:)\s*(\d+)?"#, options: .regularExpression) {
            let parts = t[r].split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
            return JS.str((parts.first ?? 0) + (parts.count > 1 ? parts[1] / 60 : 0))
        }
        return Double(t.replacingOccurrences(of: ",", with: ".")).map(JS.str)
    }
    /// Minutes past midnight, from "06:45".
    public static func minutes(_ s: String?) -> Int? {
        let p = (s ?? "").split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2, (0..<24).contains(p[0]), (0..<60).contains(p[1]) else { return nil }
        return p[0] * 60 + p[1]
    }
    public static func clock(_ m: Int) -> String { String(format: "%02d:%02d", (m % 1440 + 1440) % 1440 / 60, (m % 60 + 60) % 60) }
    /// Hours between the two times, over midnight or not; nil when no night is that long or short.
    public static func hours(bed: Int, wake: Int) -> Double? {
        let m = ((wake - bed) % 1440 + 1440) % 1440
        return (60...960).contains(m) ? Double(m) / 60 : nil
    }
    /// The times the check-in opens on: what the night holds, else your usual, else 22:30 to 06:30.
    public var times: (bed: Int, wake: Int) {
        let own = askNight && !( entry?["durationHrs"] == nil || entry?["durationHrs"] == .null)
        let wake = (own ? Self.minutes(entry?.string("wakeClock")) : nil) ?? Self.minutes(usualWake) ?? 390
        if own, let b = Self.minutes(entry?.string("bedClock")) { return (b, wake) }
        let h = (own ? entry?.number("durationHrs") : nil) ?? usualHours ?? 8
        return (((wake - Whole.int(JS.round(h * 60))) % 1440 + 1440) % 1440, wake)
    }
    /// What the times and the resting heart rate save. `changed`: a time was moved. Untouched, a new
    /// night is your usual one, marked as a guess; an edited one stays exactly as it was.
    public func night(bed: Int, wake: Int, changed: Bool, rhr: String?, editing: Bool) -> [(String, String?)] {
        var out: [(String, String?)] = []
        if changed, let h = Self.hours(bed: bed, wake: wake) {
            out = [("durationHrs", JS.str(h)), ("sleepEst", nil), ("bedClock", Self.clock(bed)), ("wakeClock", Self.clock(wake))]
        } else if !changed, !editing, let h = Self.hours(bed: bed, wake: wake) {
            out = [("durationHrs", JS.str(h)), ("sleepEst", "1"), ("wakeClock", Self.clock(wake))]
        }
        if let r = rhr.flatMap(Double.init), (25...130).contains(r) { out.append(("restingHR", JS.str(r))) }
        return out
    }
    /// What the sheet is called for that night: the morning it ended on.
    public static func nightTitle(_ date: String, today: String) -> String { date == today ? "Last night" : "Night to \(RecoverScreen.weekdayName(date))" }
    /// Takes a night typed by mistake away.
    public static let noNight: [(String, String?)] = [("durationHrs", nil), ("sleepEst", nil), ("bedClock", nil), ("wakeClock", nil)]
    public static func hm(_ h: Double) -> String { let m = Whole.int(JS.round(h * 60)); return "\(m / 60) h" + (m % 60 != 0 ? " " + String(format: "%02d", m % 60) : "") }

    /// setMorningContext: one field of today's entry (wakeClock as text, the rest as numbers; nil deletes).
    public static func set(_ fields: [(String, String?)], records: RecordBag, today: String) -> RecordWrite {
        var e = records.object("entry:\(today)") ?? JSONObject([("date", .string(today)), ("disagreements", .array([]))])
        for (f, v) in fields {
            if let v, v != "" { e[f] = f == "wakeClock" || f == "bedClock" ? .string(v) : .number(Double(v) ?? .nan) } else { e[f] = nil }
        }
        e["date"] = .string(today)
        return ("entry:\(today)", .object(e))
    }
    /// morningAsked:<today>: the sheet has been seen today.
    public static func asked(today: String, nowMs: Double) -> RecordWrite {
        ("morningAsked:\(today)", .object(JSONObject([("at", .number(nowMs))])))
    }
}
