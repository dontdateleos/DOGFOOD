import Foundation
import Engine
import StoreCore

/* THE PILLARS, as the old app scores them (pillarScoresFor and its helpers): sleep, fuel and
   water as scores of their own, the day's fuel targets (pillarFuelTargets), energy
   availability over the week, the body trend, training against sleep, and the small drains
   they put on Charge (pillarDrains). Read by Fuel, Recover and Charge. */
public struct Pillars {
    public let day: AppDay
    public let records: RecordBag
    public let content: EngineContent

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        self.day = day; self.records = records; self.content = content
    }

    // Constants, as the app names them.
    public static let fuelMax = 5.0, waterMax = 3.0, eaMax = 4.0, waterClose = 85.0   // PILLAR_*
    static let pal = 1.4, kcalPerKg = 31.0, sessionCap = 2500.0, defaultKg = 75.0
    static let proteinPerKg: [String: Double] = ["lose": 2.0, "maintain": 1.6, "gain": 1.6]
    static let waterMlKg = 30.0, waterMin = 1800.0, waterMax3 = 3000.0, waterRunMlH = 600.0, waterLiftMlH = 350.0
    public static let dayLabels = ["long": "long run day", "quality": "hard run day", "heavy": "heavy lift day", "moderate": "training day", "rest": "rest day"]
    static let qualityRuns: Set<String> = ["tempo", "interval", "sprint", "race", "hills", "fartlek"]
    static let goalPct: [String: (pct: Double, min: Double, max: Double)] = ["lose": (-0.20, 300, 750), "gain": (0.10, 150, 400)]
    static let deficitMax = 0.25
    static let floorBySex: [String: Double] = ["female": 1200, "male": 1500]
    /// THE FLOOR: what must be left for the body after training, per kg of lean mass, by sex: the line
    /// under which energy availability is low (eaLow, the same line the week's readout uses). The old
    /// app used 30 for everyone, 24 a kg of bodyweight without a body fat, and left training out:
    /// too high for most men to lose at all on a rest day, too low on a long run day.
    static let floorKgKcal: [String: Double] = ["female": 22, "male": 20]
    static let mealCurve: [(Double, Double)] = [(7, 0), (9, 0.15), (12, 0.25), (14, 0.50), (18, 0.60), (21, 1.0)]
    static let drainFromHour = 14.0
    static let proteinShare = 0.5
    static let overFrom: [String: Double] = ["lose": 1.05, "maintain": 1.15, "gain": 1.25]
    static let underFrom: [String: Double] = ["lose": 0.9, "maintain": 0.9, "gain": 0.95]
    static let eaLow: [String: Double] = ["female": 30, "male": 25]
    static let eaWindow = 7, eaMinDays = 4
    static let goalBands: [String: (Double, Double)] = ["lose": (-1.0, -0.4), "maintain": (-0.25, 0.25), "gain": (0.1, 0.5)]
    static let fatShare = 0.25

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { max(lo, min(hi, v)) }

    // MARK: what was eaten and drunk

    /* WHAT COUNTS, Apple Health and meals logged here together, never one meal twice.
       Apple Health's food (what a food app wrote, fuel:<day>.health) is the base. A meal logged
       here is added on top only when it was logged on that day and Health has no food within 90
       minutes of it (Health's food times are kept in health.times); a meal near a Health entry
       is taken to be that entry. Without Health's times (older records, the web app's), or when
       the meals logged here come to more, the larger of the two counts, as the old app's
       fuelEffective. Water adds up: this app never writes water to Health, so a glass added here
       is not in Health's litres (the old app took the larger, and a tap could change nothing). */
    public static let sameMealMs = 90.0 * 60_000
    public struct Effective: Equatable {
        public var mealCount = 0, cal = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0, water = 0.0
        public var hasProtein = false, hasCarbs = false, hasFat = false
        public var fromHealth = false
        /// Health's own food for the day, and the meals logged here counted on top of it.
        public var healthCal = 0.0, healthProtein = 0.0, addedCal = 0.0, addedCount = 0
        public var logged: Bool { cal > 0 || water > 0 }
    }
    public static func effective(_ rec: JSONObject?, date: String? = nil, timeZone: TimeZone = .current) -> Effective {
        var e = Effective()
        let meals = rec?.objects("meals") ?? []
        let h = rec?.object("health")
        func has(_ k: String) -> Bool { meals.contains { m in m[k].map { $0 != .null && $0.lenientString != "" } ?? false } }
        func sum(_ ms: [JSONObject], _ k: String) -> Double { ms.reduce(0) { $0 + ($1.number(k) ?? 0) } }
        let hv = { (k: String) -> Double in let v = h?.number(k) ?? 0; return v > 0 ? v : 0 }
        let mCal = sum(meals, "cal"), hCal = hv("cal")
        e.mealCount = meals.count
        e.healthCal = hCal; e.healthProtein = hv("p")
        e.hasProtein = has("p") || hv("p") > 0; e.hasCarbs = has("c") || hv("c") > 0; e.hasFat = has("f") || hv("f") > 0
        e.water = max(0, rec?.number("water") ?? 0) + hv("waterMl")
        let times = (h?["times"]?.array ?? []).compactMap(\.lenientNumber)
        if hCal > 0, !times.isEmpty, let date {
            let extra = meals.filter { m in
                guard let t = m.number("t"), AppDay.dayString(Date(timeIntervalSince1970: t / 1000), timeZone) == date else { return false }
                return !times.contains { abs($0 - t) <= sameMealMs }
            }
            let top = hCal + sum(extra, "cal")
            if top >= mCal {
                e.cal = top
                e.protein = hv("p") + sum(extra, "p"); e.carbs = hv("c") + sum(extra, "c"); e.fat = hv("f") + sum(extra, "f")
                e.addedCal = sum(extra, "cal"); e.addedCount = extra.count
                e.fromHealth = true
                return e
            }
        }
        e.cal = max(mCal, hCal)
        e.protein = max(sum(meals, "p"), hv("p")); e.carbs = max(sum(meals, "c"), hv("c")); e.fat = max(sum(meals, "f"), hv("f"))
        e.fromHealth = hCal > mCal
        return e
    }
    /// What counts on a day (effective, in the phone's zone).
    public func eaten(_ d: String) -> Effective { Self.effective(fuel(d), date: d, timeZone: day.timeZone) }
    public func fuel(_ d: String) -> JSONObject? { records.object("fuel:\(d)") }

    // MARK: sessions, the body, the targets

    /// A session as the fuel targets read it: logged, or planned from the week's plan.
    struct FuelSession { var type: String; var distanceKm: Double?; var durationMin: Double?; var runType: String?; var focus: String?; var date: String; var timestamp: Double?; var slot: String? = nil; var kcal: Double? = nil; var startedAt: Double? = nil }
    /// Every logged session, in the app's order.
    /// Every logged session as fuel reads it. Worked out once per Pillars (the day's targets, types
    /// and drains read it for every day of a week).
    var logged: [FuelSession] { loggedMemo.get { Self.loggedSessions(records) } }
    private let loggedMemo = Memo<[FuelSession]>()
    let learnMemo = KeyMemo<Learned?>()
    private let easeMemo = KeyMemo<[String: Double]>()
    static func loggedSessions(_ records: RecordBag) -> [FuelSession] {
        let pairs = records.keys(prefix: "training:").compactMap { k -> (Session, JSONObject)? in
            guard let o = records.object(k), let s = records.decode(k, as: Session.self) else { return nil }
            return (s, o)
        }
        // Session.chronological's order, on the indices (two sessions alike in date, slot, time
        // and kind stay two: looking each one up again found the first for both).
        let order = pairs.indices.sorted { i, j in
            let a = pairs[i].0, b = pairs[j].0
            if a.date != b.date { return a.date < b.date }
            if (a.slot ?? "") != (b.slot ?? "") { return (a.slot ?? "") < (b.slot ?? "") }
            if (a.timestamp ?? 0) != (b.timestamp ?? 0) { return (a.timestamp ?? 0) < (b.timestamp ?? 0) }
            return i < j
        }
        return order.map { i in let (s, o) = pairs[i]
            return FuelSession(type: s.type, distanceKm: s.distanceKm, durationMin: s.durationMin, runType: s.runType, focus: o.string("focus"), date: s.date, timestamp: s.timestamp, slot: s.slot, kcal: isCardio(o) ? o.number("kcal") : nil, startedAt: o.number("startedAt")) }
    }
    /// fuelDaySessions: the day's logged sessions, and, from today on, what is planned for the
    /// slots not logged yet (a morning lift logged keeps the evening run's fuel and sweat in the
    /// target). A logged session with no slot stands for the whole day, as before.
    func daySessions(_ d: String) -> [FuelSession] {
        let ss = logged.filter { $0.date == d }
        // A day gone by is what was done: a session missed asks for no food.
        if d < day.today || ss.contains(where: { ($0.slot ?? "").isEmpty }) { return ss }
        var len = 50.0
        if let l = DayLength.minutes(on: d, records: records), l > 0 { len = l }
        var out: [FuelSession] = ss
        for sl in waiting(d) {
            guard let b = records.object("weekplan:\(d):\(sl)"), let type = b.string("type"), type != "rest" else { continue }
            let dt = b.object("details") ?? JSONObject()
            let dist = dt.number("distanceKm").flatMap { $0 != 0 ? $0 : nil }
            let dur = dt.number("durationMin").flatMap { $0 != 0 ? $0 : nil } ?? (type == "strength" ? len : nil)
            out.append(FuelSession(type: type, distanceKm: dist, durationMin: dur, runType: dt.string("runType"), focus: nil, date: d, timestamp: nil))
        }
        return out
    }
    /// The halves of a day, from today on, whose planned session is still to do.
    func waiting(_ d: String) -> [String] {
        let ss = logged.filter { $0.date == d }
        if d < day.today || ss.contains(where: { ($0.slot ?? "").isEmpty }) { return [] }
        return ["am", "pm"].filter { sl in
            let type = records.object("weekplan:\(d):\(sl)")?.string("type")
            // A stretch or a few minutes of cardio in the morning is not that morning's long run.
            return !ss.contains { $0.slot == sl && ($0.type == type || ($0.type != "mobility" && $0.type != "cardio") || ($0.type == "cardio" && ($0.durationMin ?? 30) >= 25)) }
        }
    }
    static func sessionHours(_ s: FuelSession) -> Double {
        if s.type == "run" { return ((s.durationMin ?? 0) > 0 ? s.durationMin! : ((s.distanceKm ?? 0) > 0 ? s.distanceKm! * 6 : 40)) / 60 }
        if s.type == "strength" { return ((s.durationMin ?? 0) > 0 ? s.durationMin! : 50) / 60 }
        return ((s.durationMin ?? 0) > 0 ? s.durationMin! : 20) / 60
    }
    /// pillarSessionKcal: what a session burns above resting.
    static func sessionKcal(_ s: FuelSession, _ kg: Double) -> Double {
        guard kg > 0 else { return 0 }
        let dur = s.durationMin.flatMap { $0 != 0 ? $0 : nil }
        if s.type == "run" { return (s.distanceKm ?? 0) > 0 ? s.distanceKm! * kg : ((dur ?? 40) / 60) * 8.8 * kg }
        if s.type == "strength" { return ((dur ?? 50) / 60) * 4 * kg }
        if s.type == "cardio" { return s.kcal ?? ((dur ?? 20) / 60) * 5 * kg }
        return ((dur ?? 20) / 60) * 1.5 * kg
    }
    /* WORKOUTS OUTSIDE THE APP a watch recorded (a ride, a game, a class, a swim), less any that is a
       session logged here: one that overlaps it, or, for cardio typed in later, one about as long. */
    struct Outside { var kind: String; var minutes: Double; var kcal: Double?; var tempC: Double? }
    /// Watches read exercise calories high more often than low; four fifths of theirs count.
    static let watchShare = 0.8, outsideMet = 5.0
    func outside(_ d: String) -> [Outside] {
        let ws = (records.object("entry:\(d)")?.objects("appleWorkouts") ?? []).filter { Self.sweatyKinds.contains($0.string("kind") ?? "") }
        guard !ws.isEmpty else { return [] }
        let done = logged.filter { $0.date == d }
        var typed = done.filter { $0.type == "cardio" }.map { $0.durationMin ?? 0 }
        return ws.compactMap { w in
            let mins = max(0, w.number("durationMin") ?? 0)
            if let a = Engine.HealthWorkout.parseMs(w.string("start")) {
                let b = a + mins * 60_000
                if let hit = done.first(where: { x in
                    guard let end = x.timestamp, end > 0 else { return false }
                    let start = x.startedAt.flatMap { $0 > 0 ? $0 : nil } ?? end - Self.sessionHours(x) * 3_600_000
                    return min(b, end) - max(a, start) > min(b - a, end - start) / 2
                }) {
                    if hit.type == "cardio", let i = typed.firstIndex(of: hit.durationMin ?? 0) { typed.remove(at: i) }
                    return nil
                }
            }
            if let i = typed.firstIndex(where: { abs($0 - mins) <= max(5, mins * 0.2) }) { typed.remove(at: i); return nil }
            return Outside(kind: w.string("kind") ?? "", minutes: mins, kcal: w.number("kcal").flatMap { $0 > 0 ? $0 : nil }, tempC: w.number("tempC"))
        }
    }
    /// A day's training in calories above resting: what was logged (today also what is planned) and
    /// what a watch recorded outside the app.
    func sessionKcal(_ d: String, _ kg: Double) -> Double {
        let here = daySessions(d).reduce(0) { $0 + Self.sessionKcal($1, kg) }
        let out = outside(d).reduce(0) { $0 + ($1.kcal.map { $0 * Self.watchShare } ?? $1.minutes / 60 * Self.outsideMet * kg) }
        return JS.round(min(Self.sessionCap, here + out))
    }
    /// Body fat as height, weight, age and sex usually have it (Deurenberg 1991), where none is known.
    static func usualFat(_ w: Double, _ f: (sex: String, heightCm: Double?, age: Double?)) -> Double? {
        guard let h = f.heightCm, let a = f.age else { return nil }
        let bmi = w / (h / 100 * h / 100)
        return clamp(1.2 * bmi + 0.23 * a - (f.sex == "female" ? 0 : 10.8) - 5.4, 8, 50)
    }
    /// A day without training: resting burn and ordinary moving about.
    func resting(_ w: Double, _ facts: (sex: String, heightCm: Double?, age: Double?)) -> (cal: Double, rmr: Double?) {
        guard let h = facts.heightCm, let a = facts.age else { return (w * Self.kcalPerKg, nil) }
        let rmr = JS.round(10 * w + 6.25 * h - 5 * a + (facts.sex == "female" ? -161 : 5))
        return (rmr * Self.pal, rmr)
    }

    /* A BIG DAY IS NOT THE DAY TO GO SHORT. Losing weight: a long run, or 900 calories of training, gets
       half of its deficit back, and the same week's days without training share it, at most 150 each, so
       the week comes to the same. With no such day the deficit stays where it was. */
    static let bigDayKcal = 900.0, easeShare = 0.5, easeRestMax = 150.0
    func eased(_ d: String) -> Double {
        let monday = Day.weekStart(d)
        return easeMemo.get(monday) {
            guard let gp = Self.goalPct["lose"] else { return [:] }
            let line = Self.weighIns(records), ds = (0..<7).map { Day.shift(monday, $0) }
            guard let w = line.on(d), w > 0 else { return [:] }
            let kc = ds.map { sessionKcal($0, w) }
            let big = ds.indices.filter { kc[$0] >= Self.bigDayKcal || (kc[$0] > 0 && dayType(ds[$0]) == "long") }, rest = ds.indices.filter { kc[$0] == 0 }
            guard !big.isEmpty, !rest.isEmpty else { return [:] }
            let deficit = Self.clamp(resting(w, bodyFacts(d)).cal * abs(gp.pct), gp.min, gp.max)
            let total = min(deficit * Self.easeShare * Double(big.count), Self.easeRestMax * Double(rest.count))
            var o: [String: Double] = [:]
            for i in big { o[ds[i]] = JS.round(total / Double(big.count) / 50) * 50 }
            for i in rest { o[ds[i]] = -JS.round(total / Double(rest.count) / 50) * 50 }
            return o
        }[d] ?? 0
    }

    /// fuelDayType: long, quality, heavy, moderate, rest, or nil.
    public func dayType(_ d: String) -> String? {
        let tiers = ["long": 4, "quality": 3, "heavy": 2, "moderate": 1]
        var best: String? = nil
        func consider(_ type: String?, _ runType: String?, _ focus: String?) {
            var k = "moderate"
            if type == "run" { k = runType == "long" ? "long" : (runType.map { Self.qualityRuns.contains($0) } ?? false ? "quality" : "moderate") }
            else if type == "strength" { k = (focus == "strength" || focus == "power") ? "heavy" : "moderate" }
            if best == nil || tiers[k]! > tiers[best!]! { best = k }
        }
        let all = logged
        for x in all where x.date == d { consider(x.type, x.runType, x.focus) }
        if best != nil {
            // From today on, tonight's long run still counts after a morning stretch or lift.
            for sl in waiting(d) {
                guard let b = records.object("weekplan:\(d):\(sl)"), (b.string("type") ?? "rest") != "rest" else { continue }
                consider(b.string("type"), b.object("details")?.string("runType"), b.object("details")?.string("plannedFocus"))
            }
        } else {
            for sl in ["am", "pm"] {
                // A planned rest is not training.
                guard let b = records.object("weekplan:\(d):\(sl)"), (b.string("type") ?? "rest") != "rest" else { continue }
                consider(b.string("type"), b.object("details")?.string("runType"), b.object("details")?.string("plannedFocus"))
            }
        }
        if let b = best { return b }
        guard let n = Day.number(d) else { return nil }
        return all.contains { Day.number($0.date).map { abs($0 - n) <= 7 } ?? false } ? "rest" : nil
    }

    /// bodyweightTimeline: weigh-ins with a weight.
    public static func weighIns(_ records: RecordBag) -> BodyweightLine {
        BodyweightLine(records.keys(prefix: "bodymetrics:").compactMap { k in
            let w = records.object(k)?.number("weight") ?? 0
            return w > 0 ? (String(k.dropFirst(12)), w) : nil
        })
    }
    /// bodyweightOn with only the weigh-ins up to that day (nil before the first).
    func weightUpTo(_ d: String) -> Double? {
        let line = Self.weighIns(records)
        guard line.points.contains(where: { $0.date <= d }) else { return nil }
        return line.on(d)
    }
    /// bodyFatNow: the median of the last fortnight's readings with three or more, else the latest record's.
    public func bodyFat(_ d: String) -> Double? {
        let from = Day.shift(d, -14)
        var vals: [Double] = []
        for k in records.keys(prefix: "bodymetrics:") {
            let dd = String(k.dropFirst(12))
            if dd > d || dd < from { continue }
            if let b = records.object(k)?.number("bodyFat"), b > 0 { vals.append(b) }
        }
        if vals.count >= 3 { return JS.round(JS.median(vals)! * 10) / 10 }
        // The latest reading there is: a day with only a weigh-in has none.
        for k in records.keys(prefix: "bodymetrics:").reversed() where String(k.dropFirst(12)) <= d {
            if let b = records.object(k)?.number("bodyFat"), b > 0 { return b }
        }
        return nil
    }
    /// Hours of sleep owed on each night with hours, as Charge counts them (Signal.sleepDebt): two
    /// weeks, the recent nights more, half paid back by a long one, a night not recorded taken as
    /// your usual.
    static func sleepDebts(_ nights: [String: Double], need: Double) -> [(date: String, hours: Double)] {
        let dates = nights.keys.sorted()
        guard let first = dates.first, let last = dates.last else { return [] }
        let usual = JS.median(dates.filter { $0 > Day.shift(last, -60) }.compactMap { nights[$0] }) ?? need
        return dates.map { d in
            let hrs: [Double?] = (0..<Signal.debtDays).map { i in
                let at = Day.shift(d, -i)
                return nights[at] ?? (at > first ? usual : nil)
            }
            let owed = Signal.sleepDebt(hrs, need)?.debt ?? 0
            return (d, JS.round(max(0, owed) * 10) / 10)
        }
    }
    public var sex: String { records.string("settings:strengthStandardSex") == "female" ? "female" : "male" }
    /// fuelBodyFacts: sex, the latest height, and age from the birth year.
    func bodyFacts(_ d: String) -> (sex: String, heightCm: Double?, age: Double?) {
        var age: Double? = nil
        if let ys = records.string("settings:birthYear"), let y = Double(String(ys.prefix { $0.isNumber })) {
            let a = (Double(d.prefix(4)) ?? y) - y
            if y > 1900 && a >= 14 && a <= 100 { age = a }
        }
        var height: Double? = nil
        for k in records.keys(prefix: "bodymetrics:").reversed() {
            if let h = records.object(k)?.number("height"), h >= 100, h <= 230 { height = h; break }
        }
        return (sex, height, age)
    }

    public struct Targets: Equatable {
        public var cal = 2450.0, water = 2500.0, protein = 130.0, carbs = 0.0, fat = 0.0
        public var weight: Double? = nil
        /// What your own scale and meals moved the target by (Learned), once there is enough to go on.
        public var learned: Learned? = nil
        /// Losing: what the week's big days get back (over 0) and its rest days give (under 0).
        public var eased = 0.0
        public var goal = "maintain", goalAdj = 0.0, adj = 0.0, maint = 0.0, floor = 0.0
        public var sessionKcal = 0.0, rmr: Double? = nil, basis = "default"
        public var dayType: String? = nil, dayLabel = ""
        public var calOwn = false, atFloor = false
        /// Water: the body's share, what today's training adds, and why in a few words
        /// ("95 min run at 24°"); empty when training adds nothing.
        public var waterBase = 2500.0, waterExtra = 0.0, waterWhy = ""
        /// Your own calorie target (Settings) is below the floor the app would never go under
        /// for your body: the screens can warn (the target itself is kept as you set it).
        public var ownBelowFloor: Bool { calOwn && floor > 0 && cal < floor }
        /// The warning's words, when there is one.
        public var floorWarning: String? {
            ownBelowFloor ? "Below your safe floor of \(groupedNumber(floor)) cal. Eating this little for long can stall recovery." : nil
        }
    }
    /* SWEAT. Water for training on top of the body's 30 ml/kg: 600 ml an hour of running (the
       old app's figure), more in the heat (a watch writes the weather with an outdoor workout:
       x1.15 from 20°, x1.35 from 24°, x1.6 from 28°), 350 ml an hour of lifting, and 500 ml an
       hour of the sweaty workouts a watch recorded outside the app (rides, sport, classes, swims;
       not walks, stretching or lifting, which the app may hold already). */
    static let waterOtherMlH = 500.0
    static let sweatyKinds: Set<String> = ["cycle", "conditioning", "sport", "swim", "cardio", "other"]
    public static func heatFactor(_ c: Double?) -> Double {
        guard let c else { return 1 }
        return c >= 28 ? 1.6 : c >= 24 ? 1.35 : c >= 20 ? 1.15 : 1
    }
    /// Fat's share of the day's calories by the day's training: less on long and hard run days so
    /// carbs (what is left once protein and fat are in) go up; more on rest days.
    static let fatShareByDay: [String: Double] = ["long": 0.20, "quality": 0.22, "heavy": 0.25, "moderate": 0.25, "rest": 0.30]
    /// pillarFuelTargets: resting burn plus today's training, the body goal, your own targets.
    public func targets(_ d: String? = nil) -> Targets {
        let d = d ?? day.today
        var t = Targets()
        if let g = records.object("settings:bodyGoal")?.string("dir"), ["lose", "maintain", "gain"].contains(g) { t.goal = g }
        let sessions = daySessions(d), outside = self.outside(d)
        let runH = sessions.filter { $0.type == "run" }.reduce(0) { $0 + Self.sessionHours($1) }
        let cardioH = sessions.filter { $0.type == "cardio" }.reduce(0) { $0 + Self.sessionHours($1) }
        let liftH = sessions.filter { $0.type == "strength" }.reduce(0) { $0 + Self.sessionHours($1) }
        let facts = bodyFacts(d)
        var floor = Self.floorBySex[facts.sex]!
        t.sessionKcal = sessionKcal(d, Self.defaultKg)
        let line = Self.weighIns(records)
        if !line.points.isEmpty, let w = line.on(d), w > 0 {
            t.weight = w
            let rest = resting(w, facts)
            t.cal = rest.cal; t.rmr = rest.rmr; t.basis = rest.rmr != nil ? "rmr" : "kg"
            t.sessionKcal = sessionKcal(d, w)
            t.water = Self.clamp(w * Self.waterMlKg, Self.waterMin, Self.waterMax3)
            t.protein = JS.round(w * Self.proteinPerKg[t.goal]!)
            let bf = bodyFat(d)
            let fat = (bf ?? 0) > 0 ? bf : Self.usualFat(w, facts)
            floor = max(floor, fat.map { w * (1 - $0 / 100) * Self.eaLow[facts.sex]! } ?? w * Self.floorKgKcal[facts.sex]!)
        }
        // The floor is what is left for the body after training, so training goes on top of it.
        floor += t.sessionKcal
        t.cal += t.sessionKcal
        // Sweat (see SWEAT): today's runs in the day's warmest weather, lifting, and workouts outside the app.
        let warm = ((records.object("entry:\(d)")?.objects("appleRuns") ?? []).compactMap { $0.number("tempC") } + outside.compactMap(\.tempC)).max()
        let otherH = cardioH + outside.reduce(0) { $0 + $1.minutes } / 60
        let runMl = runH * Self.waterRunMlH * Self.heatFactor(runH > 0 ? warm : nil)
        let extra = runMl + liftH * Self.waterLiftMlH + otherH * Self.waterOtherMlH * Self.heatFactor(warm)
        t.waterBase = t.water
        t.water = JS.round((t.water + extra) / 100) * 100
        t.waterExtra = max(0, t.water - JS.round(t.waterBase / 100) * 100)
        if t.waterExtra > 0 {
            let done = !logged.filter { $0.date == d }.isEmpty || (otherH > 0 && runH + liftH == 0)
            func mins(_ h: Double) -> String { "\(JS.str(JS.round(h * 60))) min" }
            var parts: [String] = []
            if runH > 0 { parts.append(mins(runH) + " run" + (warm.map { Self.heatFactor($0) > 1 ? " at \(JS.str(JS.round($0)))\u{00B0}" : "" } ?? "")) }
            if liftH > 0 { parts.append(mins(liftH) + " lift") }
            if otherH > 0 { parts.append(mins(otherH) + " " + (outside.isEmpty ? "cardio" : cardioH == 0 && outside.count == 1 ? Self.kindWord(outside[0].kind) : "workouts")) }
            t.waterWhy = (done ? "" : "planned ") + parts.joined(separator: ", ")
        }
        if let dt = dayType(d) { t.dayType = dt; t.dayLabel = Self.dayLabels[dt]! }
        t.maint = JS.round(t.cal / 50) * 50
        let own = records.object("settings:fuelTarget")
        // What your body says, once it does; until then the step you took by hand in the old app.
        t.learned = t.weight != nil ? learned(d) : nil
        if let l = t.learned { t.adj = JS.round(l.adj / 50) * 50 }
        else if let a = own?.number("adj"), a.isFinite { t.adj = max(-600, min(600, a)) }
        // The learned step is what maintenance really is, so the goal's share is taken after it.
        if t.learned != nil { t.maint = max(0, t.maint + t.adj) }
        if let gp = Self.goalPct[t.goal] {
            t.goalAdj = JS.round((gp.pct > 0 ? 1 : -1) * Self.clamp(abs(t.maint * gp.pct), gp.min, gp.max) / 50) * 50
        }
        if t.goal == "lose", t.weight != nil, !((own?.number("cal") ?? 0) > 0) { t.eased = eased(d) }
        let byHand = t.learned == nil ? t.adj : 0
        let move = max(-t.maint * Self.deficitMax, t.goalAdj + byHand + t.eased)
        t.floor = JS.round(floor / 50) * 50
        t.cal = max(t.floor, JS.round((t.maint + move) / 50) * 50)
        t.atFloor = t.cal <= t.floor || (t.goalAdj + byHand + t.eased) <= -t.maint * Self.deficitMax
        if let s = own {
            if let c = s.number("cal"), c > 0 { t.cal = c; t.calOwn = true }
            if let p = s.number("protein"), p > 0 { t.protein = p }
            if let w = s.number("waterL"), w > 0 { t.water = JS.round(w * 1000); t.waterExtra = 0; t.waterWhy = "" }
            if (s.number("cal") ?? 0) > 0 && (s.number("waterL") ?? 0) > 0 { t.dayLabel = "" }
        }
        let uFat = max(0, own?.number("fat") ?? 0), uCarb = max(0, own?.number("carbs") ?? 0)
        let share = t.dayType.flatMap { Self.fatShareByDay[$0] } ?? Self.fatShare
        t.fat = uFat > 0 ? uFat : (uCarb > 0 ? max(0, JS.round((t.cal - t.protein * 4 - uCarb * 4) / 9)) : JS.round(t.cal * share / 9))
        t.carbs = uCarb > 0 ? uCarb : max(0, JS.round((t.cal - t.protein * 4 - t.fat * 9) / 4))
        return t
    }

    static func kindWord(_ k: String?) -> String {
        ["cycle": "ride", "sport": "game", "swim": "swim", "conditioning": "class"][k ?? ""] ?? "workout"
    }

    /// fuelMealFrac: the share of the day's food expected by this hour.
    static func mealFrac(_ h: Double) -> Double {
        let c = mealCurve
        if h <= c[0].0 { return 0 }
        for i in 1..<c.count where h <= c[i].0 {
            let (h0, f0) = c[i - 1], (h1, f1) = c[i]
            return f0 + (f1 - f0) * (h - h0) / (h1 - h0)
        }
        return 1
    }

    public struct Scores: Equatable {
        public var t = Targets()
        public var frac = 1.0, waterFrac = 1.0, hour = 24.0, early = false
        public var eff = Effective()
        public var calR = 0.0, proteinR = 0.0, waterR = 0.0, calDay = 0.0
        public var ahead = false, over = false
        public var energy: Double? = nil, protScore: Double? = nil, fuel: Double? = nil, hydration: Double? = nil
        public var sleep: Double? = nil, sleepHrs: Double? = nil
    }
    /// pillarScoresFor: the day's scores, against the pace by this hour (today) or the whole day.
    public func scores(_ d: String? = nil) -> Scores {
        let d = d ?? day.today
        var o = Scores()
        o.t = targets(d)
        o.eff = eaten(d)
        if d == day.today {
            let h = day.hour
            o.hour = h; o.waterFrac = Self.clamp((h - 7) / 14, 0, 1); o.frac = Self.mealFrac(h); o.early = o.waterFrac < 0.25
        }
        let f = max(o.frac, 0.05), fw = max(o.waterFrac, 0.05)
        let overAt = Self.overFrom[o.t.goal] ?? 1.15, underAt = Self.underFrom[o.t.goal] ?? 0.9
        o.calR = o.eff.cal / (o.t.cal * f); o.proteinR = o.eff.protein / (o.t.protein * f); o.waterR = o.eff.water / (o.t.water * fw)
        o.calDay = o.eff.cal / o.t.cal
        o.ahead = o.eff.cal > 0 && o.frac < 0.95 && o.calR > overAt && o.calDay <= overAt
        o.over = o.calDay > overAt
        if !o.early {
            if o.eff.cal > 0 {
                let e = o.calR
                let en = JS.round(Self.clamp(e < underAt ? 100 - (underAt - e) * 200 : (o.calDay > overAt ? 100 - (o.calDay - overAt) * 100 : 100), 0, 100))
                o.energy = en
                if o.eff.hasProtein { o.protScore = JS.round(Self.clamp(100 * o.proteinR / 0.95, 0, 100)) }
                o.fuel = o.eff.hasProtein ? JS.round(en * (1 - Self.proteinShare) + o.protScore! * Self.proteinShare) : en
            }
            if o.eff.water > 0 { o.hydration = JS.round(Self.clamp(100 * o.waterR / 0.9, 0, 100)) }
        }
        if let hrs = records.object("entry:\(d)")?.number("durationHrs"), hrs.isFinite, hrs > 0 {
            o.sleepHrs = hrs
            o.sleep = JS.round(Self.clamp(100 * (hrs - 4) / (sleepNeed - 4), 0, 100))
        }
        return o
    }
    /// sleepNeed: the learned need (Signal.sleepNeed's range); 8 h until there is one.
    public var sleepNeed: Double { Self.sleepNeed(records) }
    public static func sleepNeed(_ records: RecordBag) -> Double { Signal.sleepNeed(records.object("settings:sleepNeed")?.number("h")) }
    /// The need as the sleep debt lines say it ("7.75 h a night"), and what follows while SleepNeed
    /// has not settled on it.
    public static func sleepNeedWords(_ records: RecordBag) -> (hours: String, learning: String) {
        let o = records.object("settings:sleepNeed")
        let need = Signal.sleepNeed(o?.number("h"))
        let settled = o?.number("v") == 2 && o?.string("state") == "settled"
        return (JS.str(JS.round(need * 4) / 4), settled ? "" : " Still learning your need.")
    }

    // MARK: the week's readouts

    public struct EnergyAvail: Equatable { public var ea: Double? = nil; public var days = 0; public var low = 25.0; public var reason: String? = nil }
    /// pillarEnergyAvail7: the mean of the last seven days' energy availability, with four or more.
    public func energyAvail7(_ d: String? = nil) -> EnergyAvail {
        let d = d ?? day.today
        var o = EnergyAvail()
        if sex == "female" { o.low = Self.eaLow["female"]! }
        let y = Day.shift(d, -1)
        guard let w = weightUpTo(y), w > 0 else { o.reason = "weight"; return o }
        guard let bf = bodyFat(y), bf > 0 else { o.reason = "bodyfat"; return o }
        var eas: [Double] = []
        let base = resting(w, bodyFacts(y)).cal
        for i in 1...Self.eaWindow {
            let dd = Day.shift(d, -i)
            guard let fe = fullDay(dd) else { continue }
            let eee = sessionKcal(dd, w)
            // Under half of the day's need reads as a day half logged, not a day half eaten.
            if fe.cal < (base + eee) * Self.partDay { continue }
            eas.append(JS.round((fe.cal - eee) / (w * (1 - bf / 100))))
        }
        o.days = eas.count
        if eas.count >= Self.eaMinDays { o.ea = JS.round(eas.reduce(0, +) / Double(eas.count)) } else { o.reason = "days" }
        return o
    }

    public struct BodyTrend: Equatable { public var goal = "maintain"; public var pct: Double? = nil; public var score: Double? = nil }
    /// pillarBodyTrend: the weight slope over four weeks against the goal's band.
    public func bodyTrend() -> BodyTrend {
        var o = BodyTrend()
        if let g = records.object("settings:bodyGoal")?.string("dir"), ["lose", "maintain", "gain"].contains(g) { o.goal = g }
        let pts = Self.weighIns(records).points.filter { $0.date >= Day.shift(day.today, -28) && $0.date <= day.today }
        guard pts.count >= 4, let x0 = Day.number(pts[0].date) else { return o }
        let xs = pts.map { Double((Day.lenientNumber($0.date) ?? x0) - x0) }, ys = pts.map(\.weight), n = Double(xs.count)
        guard JS.round(xs.last!) >= 10 else { return o }
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return o }
        var sxy = 0.0; for (i, x) in xs.enumerated() { sxy += (x - mx) * (ys[i] - my) }
        let pct = sxy / sxx * 7 / my * 100
        o.pct = pct
        let band = Self.goalBands[o.goal] ?? Self.goalBands["maintain"]!
        let dist = pct < band.0 ? band.0 - pct : (pct > band.1 ? pct - band.1 : 0)
        o.score = JS.round(Self.clamp(100 - 100 * dist / 0.75, 0, 100))
        return o
    }

    public struct Balance: Equatable { public var acwr: Double? = nil; public var sleepAvg: Double? = nil; public var score: Double? = nil; public var nights = 0 }
    /// pillarBalance: this week's training against your usual week, and the week's sleep.
    /// `load`: each day's training in units of your typical session (SignalWindow.loadByDate), so a run
    /// and a lift weigh the same; the usual week is over the weeks you have been training, up to four.
    public func balance(load: [String: Double]? = nil) -> Balance {
        var o = Balance()
        let sessions = Readings.sessions(records)
        let line = Self.weighIns(records)
        let g = content.guess
        func loadOf(_ s: Session) -> Double {
            s.type == "strength" ? Load.sessionLoad(s, bodyweight: line.points.isEmpty ? nil : line.on(s.date), content.library, guessId: { g($0)?.exerciseId })
                : s.type == "run" ? ((s.distanceKm ?? 0) != 0 ? s.distanceKm! * 90 : (s.durationMin ?? 0) * 15) : s.type == "cardio" ? (s.durationMin ?? 0) * 15 : 0
        }
        func within(_ from: String, _ to: String) -> [Double] {
            sessions.filter { ($0.type == "strength" || $0.type == "run" || $0.type == "cardio") && $0.date >= from && $0.date <= to }.map(loadOf).filter { $0 > 0 }
        }
        let t = day.today
        let acute = within(Day.shift(t, -6), t), chronic = within(Day.shift(t, -27), t)
        let a = acute.reduce(0, +), c = chronic.reduce(0, +) / 4
        if chronic.count >= 3 && c > 0 { o.acwr = a / c }
        if let load {
            o.acwr = nil
            let days = load.filter { $0.key >= Day.shift(t, -27) && $0.key <= t && $0.value > 0 }
            if let first = load.filter({ $0.value > 0 }).keys.min(), days.count >= 3 {
                let weeks = min(4, Double(Day.between(first, t) + 1) / 7)
                let usual = days.values.reduce(0, +) / max(1, weeks)
                if weeks >= 2, usual > 0 { o.acwr = days.filter { $0.key >= Day.shift(t, -6) }.values.reduce(0, +) / usual }
            }
        }
        let hrs = (0..<7).compactMap { records.object("entry:\(Day.shift(t, -$0))")?.number("durationHrs") }.filter { $0.isFinite && $0 > 0 }
        o.nights = hrs.count
        if hrs.count >= 3 {
            let avg = hrs.reduce(0, +) / Double(hrs.count)
            o.sleepAvg = avg
            let need = sleepNeed
            let sf = Self.clamp((avg - (need - 2)) / 2, 0, 1), lf = o.acwr.map { Self.clamp(1 - ($0 - 1) / 0.5, 0, 1) } ?? 1
            o.score = JS.round(100 * (1 - (1 - sf) * (0.4 + 0.6 * (1 - lf))))
        }
        return o
    }

    // MARK: Charge

    /// pillarDrains: low fuel and low water today, and under-fuelling over the week, once food
    /// has been logged in the last fortnight.
    public func drains(_ on: String? = nil) -> [Charge.Part] {
        let d = on ?? day.today, from = Day.shift(d, -14)
        let used = records.keys(prefix: "fuel:").contains { let dd = String($0.dropFirst(5)); return dd >= from && dd <= d }
        guard used, Sections.fuelOn(records) else { return [] }   // Fuel switched off: Charge reads no food or water
        var parts: [Charge.Part] = []
        let p = scores(d)
        if !p.early && p.eff.logged {
            let fs = max(0, 1 - p.calR)
            if p.eff.cal > 0 && fs > 0.1 && p.hour >= Self.drainFromHour { // Little logged by now is more often not written down than not eaten, so it counts in
                // full only from most of what the day should hold: a first snack costs nothing.
                parts.append(.init(label: "low fuel", pts: JS.round(min(Self.fuelMax, (fs - 0.1) * 10) * Self.clamp((p.calR - 0.4) / 0.2, 0, 1)))) }
            let okR = Self.waterClose / 100 * 0.9, ws = max(0, okR - p.waterR)
            if p.eff.water > 0, let h = p.hydration, h < Self.waterClose { parts.append(.init(label: "low water", pts: JS.round(min(Self.waterMax, ws * 6) * Self.clamp((p.waterR - 0.3) / 0.2, 0, 1)))) }
        }
        let ea = energyAvail7(d)
        if let e = ea.ea, e < ea.low { parts.append(.init(label: "underfuelled", pts: JS.round(min(Self.eaMax, (ea.low - e) / 6)))) }
        return parts.filter { $0.pts > 0 }
    }
}

/* THE BANDS (scoreBand, bandSay): the same five words for every score, read against your own
   days (Charge) or against a target (sleep, fuel, water). */
public enum Band {
    public struct Mark: Equatable { public var k: String; public var label: String }
    public static func of(_ v: Double?, early: Bool, target: Bool) -> Mark? {
        guard let v, !v.isNaN else { return nil }
        if early { return Mark(k: "early", label: "Settling in") }
        if target {
            return v >= 95 ? Mark(k: "strong", label: "On target") : v >= 85 ? Mark(k: "good", label: "Close")
                : v >= 70 ? Mark(k: "normal", label: "A bit short") : v >= 50 ? Mark(k: "below", label: "Short") : Mark(k: "low", label: "Well short")
        }
        return v >= 70 ? Mark(k: "strong", label: "Strong") : v >= 56 ? Mark(k: "good", label: "Good")
            : v >= 45 ? Mark(k: "normal", label: "Normal") : v >= 31 ? Mark(k: "below", label: "Below normal") : Mark(k: "low", label: "Low")
    }
    static let say: [String: [String: (String, String, String)]] = [
        "charge": ["strong": ("Ready to push", "You are well recovered.", "good"), "good": ("Good to go", "A bit above your normal.", "good"),
                   "normal": ("On track", "A normal day for you.", ""), "below": ("Ease into it", "Keep it controlled.", "warn"),
                   "low": ("Back off today", "An easy session or rest.", "low")],
        "sleep": ["strong": ("Well rested", "A full night.", "good"), "good": ("Rested", "A decent night.", "good"),
                  "normal": ("A bit short", "A little under a full night.", ""), "below": ("Short night", "One short night costs little.", "warn"),
                  "low": ("Very short night", "Keep today easy if it feels heavy.", "low")],
        "fuel": ["strong": ("Fuelled well", "On your target.", "good"), "good": ("Fuelled", "Close to your target.", "good"),
                 "normal": ("A bit behind", "A meal catches you up.", ""), "below": ("Behind", "Have a meal to catch up.", "warn"),
                 "low": ("Well under today", "A proper meal will help.", "low")],
        "hydration": ["strong": ("Well hydrated", "On your target.", "good"), "good": ("Hydrated", "Close to your target.", "good"),
                      "normal": ("A bit behind", "A glass or two catches up.", ""), "below": ("Behind", "Have some water.", "warn"),
                      "low": ("Well short", "Drink some water.", "low")],
    ]
    public struct Say: Equatable { public var t: String; public var p: String; public var k: String; public var key: String }
    public static func say(_ kind: String, _ v: Double?, early: Bool = false) -> Say? {
        guard let b = of(v, early: early, target: kind != "charge"), b.k != "early", let s = say[kind]?[b.k] else { return nil }
        return Say(t: s.0, p: s.1, k: s.2, key: b.k)
    }
}

/// num(): a whole number with thousands commas, as en-GB writes it.
public func groupedNumber(_ v: Double) -> String {
    let n = Whole.int(JS.round(v)), s = String(abs(n))
    var out = ""
    for (i, c) in s.reversed().enumerated() { if i > 0 && i % 3 == 0 { out.append(",") }; out.append(c) }
    return (n < 0 ? "-" : "") + String(out.reversed())
}

/// Number.prototype.toFixed to the letter: rounds the double's exact binary value, and a true
/// half goes up in size. 65.55 is 65.549999… so it is "65.5"; 2.25 is exact, so "2.3". (Rounding
/// v × 10ⁿ first, as this did before, said "65.6", "1.5" for 1.45 and "1.01" for 1.005.)
public func toFixed(_ v: Double, _ digits: Int) -> String {
    let full = String(format: "%.60f", abs(v))
    guard let dot = full.firstIndex(of: ".") else { return full }
    var ip = Array(full[..<dot]), fp = Array(full[full.index(after: dot)...])
    let up = fp.count > digits && fp[digits] >= "5"
    var keep = Array(fp.prefix(digits))
    if up {
        var i = keep.count - 1, carry = true
        while carry && i >= 0 { if keep[i] == "9" { keep[i] = "0"; i -= 1 } else { keep[i] = Character(String(keep[i].wholeNumberValue! + 1)); carry = false } }
        if carry {
            var j = ip.count - 1
            while carry && j >= 0 { if ip[j] == "9" { ip[j] = "0"; j -= 1 } else { ip[j] = Character(String(ip[j].wholeNumberValue! + 1)); carry = false } }
            if carry { ip.insert("1", at: 0) }
        }
    }
    let body = String(ip) + (digits > 0 ? "." + String(keep) : "")
    return (v < 0 ? "-" : "") + body
}

/// A value worked out the first time it is read (a struct's own lazy part; thread-safe).
final class Memo<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var v: T?
    func get(_ make: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        if let v { return v }
        let n = make(); v = n; return n
    }
}
