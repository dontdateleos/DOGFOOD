import Foundation
import Engine
import StoreCore

/* Track › Trends (the old app's Data tab in its Studio look): one big figure for the measure you
   pick, with a line on how it moved against last week, dots for the measures you can swipe to,
   and its days as bars (stTrack); then the rows, grouped Recovery, Body and Performance, each
   with its latest value, a sparkline and this week against last week (paintRows, wkDelta). */
public struct TrackScreen {
    public enum Metric: String, CaseIterable { case charge, restingHR, sleepHrs, sleepDebt, weight, bodyFat }
    /// MET: name, unit, good direction (1 up, -1 down, 0 none).
    public static func meta(_ m: Metric, units: Units = .metric) -> (name: String, unit: String, good: Int) {
        switch m {
        case .charge: return ("Charge", "/ 100", 1)
        case .restingHR: return ("Resting HR", "bpm", -1)
        case .sleepHrs: return ("Sleep", "h", 1)
        case .sleepDebt: return ("Sleep debt", "h", -1)
        case .weight: return ("Weight", units.w, 0)
        case .bodyFat: return ("Body fat", "%", 0)
        }
    }
    public struct Hero: Equatable {
        public var kicker: String, figure: String, unit: String?, caption: String, label: String
        public var bars: [Double]
        public var dots: Int, dot: Int
        public var large: Bool
    }
    public struct Delta: Equatable { public var text: String; public var good: Bool }
    public struct Row: Equatable {
        public var key: String, icon: String, title: String, value: String, unit: String?
        public var spark: [Double]
        public var delta: Delta?
        /// What the change is against, under its pill ("8 weeks").
        public var over: String? = nil
    }
    public typealias Reading = (date: String, v: Double)

    /// Each measure's readings, oldest first (weight in your unit, kg or lb).
    public let series: [Metric: [Double]]
    /// kg or lb, km or miles (settings:units).
    public let units: Units
    public let performance: [Row]
    /// The same readings with their days (a change is worked out by the calendar, not by count).
    let dated: [Metric: [Reading]]
    let today: String
    /// The sleep need as the sleep debt line says it (Pillars.sleepNeedWords).
    public let sleepNeedWords: (hours: String, learning: String)

    /// `readings`: the same day's readings of the same records, when already worked out.
    public init(day: AppDay, records: RecordBag, content: EngineContent, readings: Readings? = nil) {
        sleepNeedWords = Pillars.sleepNeedWords(records)
        let u = Units(records)
        units = u
        var s: [Metric: [Reading]] = [:]
        today = day.today
        let entries = records.keys(prefix: "entry:").compactMap { k -> (String, JSONObject)? in
            records.object(k).map { (String(k.dropFirst(6)), $0) } }.sorted { $0.0 < $1.0 }
        s[.restingHR] = entries.compactMap { e in e.1["restingHR"].flatMap { $0.isNull ? nil : $0.lenientNumber }.map { (e.0, $0) } }
        let nights: [Reading] = entries.compactMap { e in e.1.number("durationHrs").map { (e.0, $0) } }
        s[.sleepHrs] = nights
        // Owed against the learned need, as Charge counts it (Signal.sleepDebt).
        s[.sleepDebt] = Pillars.sleepDebts(Dictionary(nights.map { ($0.date, $0.v) }, uniquingKeysWith: { _, l in l }), need: Pillars.sleepNeed(records)).map { ($0.date, $0.hours) }
        var w: [Reading] = [], bf: [Reading] = []
        for k in records.keys(prefix: "bodymetrics:") {
            guard let b = records.object(k) else { continue }
            let d = String(k.dropFirst(12))
            if let x = b.number("weight"), !(b["weight"]?.isNull ?? true) { w.append((d, u.shownWeight(x))) }
            if let x = b.number("bodyFat"), !(b["bodyFat"]?.isNull ?? true) { bf.append((d, x)) }
        }
        s[.weight] = w; s[.bodyFat] = bf
        let r = readings ?? Readings(day: day, records: records, content: content)
        var ser = r.sr.available ? r.sr.shownSeries : [:]
        if r.sr.available, r.sr.shown.isFinite { ser[day.today] = r.sr.shown }
        s[.charge] = ser.keys.sorted().map { ($0, JS.round(ser[$0]!)) }
        if !Sections.recoverOn(records) { for k in Sections.recoverMetrics { s[k] = [] } }
        dated = s
        series = s.mapValues { $0.map(\.v) }
        performance = Self.performance(day: day, records: records, content: content)
    }

    /// The measures with data, in the rows' order (what the dots count).
    public var withData: [Metric] { Metric.allCases.filter { !(series[$0] ?? []).isEmpty } }
    public var isEmpty: Bool { withData.isEmpty }

    /// The measure the figure shows: the one picked, else sleep, else the first with data.
    public func shown(_ pick: Metric) -> Metric {
        if !(series[pick] ?? []).isEmpty { return pick }
        if !(series[.sleepHrs] ?? []).isEmpty { return .sleepHrs }
        return withData.first ?? pick
    }

    /// The mean of the last `days` calendar days against the same number before them; nil without
    /// a reading in both, or with too few to say (`least` in all).
    static func change(_ v: [Reading], days: Int, today: String, least: Int = 4) -> Double? {
        let from = Day.shift(today, -days), before = Day.shift(from, -days)
        let a = v.filter { $0.date > from && $0.date <= today }.map(\.v), b = v.filter { $0.date > before && $0.date <= from }.map(\.v)
        guard !b.isEmpty, a.count + b.count >= least, let x = mean(a), let y = mean(b) else { return nil }
        return x - y
    }
    /// This week against last. People weigh in once a week or so: one each side is enough there.
    func weekDelta(_ k: Metric) -> Double? {
        Self.change(dated[k] ?? [], days: 7, today: today, least: k == .weight || k == .bodyFat ? 2 : 4)
    }
    static func one(_ x: Double) -> String { JS.str(JS.round(x * 10) / 10) }
    /// A figure to a tenth, as the rows show it.
    public static func oneText(_ x: Double) -> String { one(x) }
    /// The measures the hero shows as a 28-day average rather than the latest reading.
    static let averaged: Set<Metric> = [.charge, .restingHR, .sleepHrs]
    static func mean<C: Collection>(_ v: C) -> Double? where C.Element == Double { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    public func hero(_ pick: Metric) -> Hero {
        let k = shown(pick), m = Self.meta(k, units: units)
        let raw = series[k] ?? []
        let vals = Array(raw.suffix(28))
        let last = raw.last
        let noun: [Metric: String] = [.sleepHrs: "nights", .sleepDebt: "nights", .charge: "days", .restingHR: "days", .weight: "weigh-ins", .bodyFat: "readings"]
        // Today's figures live on Recover: Charge, resting HR and sleep lead with their 28-day average.
        let month = (dated[k] ?? []).filter { $0.date > Day.shift(today, -28) && $0.date <= today }.map(\.v)
        let avg = Self.averaged.contains(k) && !month.isEmpty
        let kicker = m.name + " \u{00B7} " + (avg ? "28-day average" : "latest")
        var n = noun[k] ?? "days"
        if vals.count == 1, n.hasSuffix("s") { n.removeLast() }
        let label = "\(m.name) \u{00B7} last \(vals.count) \(n)"
        var lead = ""
        if let dl = weekDelta(k) {
            let ad = k == .charge ? JS.round(abs(dl)) : JS.round(abs(dl) * 10) / 10
            lead = ad < 0.1 ? "\(m.name) is steady on last week." : "\(m.name) is \(dl > 0 ? "up" : "down") \(JS.str(ad))\(k == .charge ? "" : " " + m.unit) on last week."
        }
        if avg {
            // The 28 days before need a week of readings to be worth comparing.
            if let d = Self.change(dated[k] ?? [], days: 28, today: today, least: month.count + 7) {
                let ad = k == .charge ? JS.round(abs(d)) : JS.round(abs(d) * 10) / 10
                lead = ad < 0.1 ? "Level with the 28 days before." : "\(d > 0 ? "Up" : "Down") \(JS.str(ad))\(k == .charge ? "" : " " + m.unit) on the 28 days before."
            } else {
                lead = "Your average over the last \(month.count) \(k == .sleepHrs ? "night" : "day")\(month.count == 1 ? "" : "s")."
            }
        }
        if k == .sleepDebt { lead = "Hours of sleep owed against \(sleepNeedWords.hours) h a night over the last 14 days. A long night pays back half.\(sleepNeedWords.learning)" }
        let shownValue = avg ? Self.mean(month).map { k == .charge ? JS.round($0) : $0 } : last
        let fig = shownValue.map(Self.one) ?? "\u{2013}"
        let ix = withData.firstIndex(of: k) ?? -1
        return Hero(kicker: kicker, figure: k == .charge && shownValue != nil ? fig + " " + m.unit : fig,
                    unit: k == .charge || shownValue == nil ? nil : m.unit,
                    caption: lead.isEmpty ? Self.waitLine(k) : lead, label: label, bars: vals,
                    dots: withData.count > 1 && ix >= 0 ? withData.count : 0, dot: ix, large: k == .charge && last != nil)
    }

    public static let icons: [Metric: String] = [.charge: "bolt", .restingHR: "heart", .sleepHrs: "bed", .sleepDebt: "drop", .weight: "scale", .bodyFat: "pct"]

    /// The Recovery and Body rows.
    public var rows: [Row] {
        Metric.allCases.map { k in
            let m = Self.meta(k, units: units), v = series[k] ?? []
            var delta: Delta? = nil
            if let dd = weekDelta(k) {
                if abs(dd) >= 0.05 {
                    let a = abs(dd)
                    delta = Delta(text: (dd > 0 ? "\u{2191} " : "\u{2193} ") + (a >= 10 ? JS.str(JS.round(a)) : Self.one(a)),
                                  good: m.good != 0 && ((dd > 0) == (m.good > 0)))
                } else { delta = Delta(text: "\u{2013}", good: false) }
            }
            return Row(key: k.rawValue, icon: Self.icons[k]!, title: m.name + (k == .sleepDebt ? " \u{00B7} 14 days" : ""),
                       value: v.last.map(Self.one) ?? "\u{2013}", unit: v.last == nil ? nil : m.unit, spark: Array(v.suffix(28)), delta: delta)
        }
    }

    // MARK: performance

    static func chip(_ d: Double?) -> Delta? {
        guard let d, !d.isNaN else { return nil }
        if abs(d) < 0.05 { return Delta(text: "\u{2013}", good: false) }
        return Delta(text: (d > 0 ? "\u{2191} " : "\u{2193} ") + one(abs(d)), good: d > 0)
    }

    /// STRENGTH_STANDARDS: the four lifts the Strength score reads, and their bodyweight ratios.
    static let standards: [(key: String, std: Double, test: (String) -> Bool)] = [
        ("squat", 2.0, { $0.contains("squat") && !["split", "goblet", "bulgarian", "jump", "pistol", "hack", "box"].contains(where: $0.contains) }),
        ("bench", 1.5, { $0.contains("bench") && !["dumbbell", "db", "incline", "decline", "close"].contains(where: $0.contains) }),
        ("dead", 2.5, { $0.contains("deadlift") && !["romanian", "rdl", "stiff", "single", "trap", "sumo"].contains(where: $0.contains) }),
        ("press", 1.0, { ["overhead press", "military press", "ohp", "strict press"].contains(where: $0.contains) }),
    ]

    /// Strength score (fitnessSummary), VO2 max, Running this week, skills you chose.
    static func performance(day: AppDay, records: RecordBag, content: EngineContent) -> [Row] {
        let t = day.today
        var out: [Row] = []
        let sessions = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") <= t }
        let line = Pillars.weighIns(records)
        func bestIn(_ from: String, _ to: String) -> [String: Double] {
            var best: [String: Double] = [:]
            for sn in sessions where sn.string("type") == "strength" {
                let d = sn.string("date") ?? ""
                guard d > from, d <= to else { continue }
                for ex in sn.objects("exercises") ?? [] {
                    let n = (ex.string("name") ?? "").lowercased()
                    guard let lift = standards.first(where: { $0.test(n) }), ex.bool("repsPrefilled") != true else { continue }
                    if let b = TrackSessions.bestSet(ex), b.e > (best[lift.key] ?? 0) { best[lift.key] = b.e }
                }
            }
            return best
        }
        // What 100 stands for on each lift: the "elite" ratio for a man, and for a woman that times the adjustment.
        let female = records.string("settings:strengthStandardSex") == "female"
        func std(_ L: (key: String, std: Double, test: (String) -> Bool)) -> Double {
            let k = L.key == "dead" ? "deadlift" : L.key == "press" ? "ohp" : L.key
            return L.std * (female ? content.planConstants["FEMALE_ADJUSTMENT"][k].num ?? 1 : 1)
        }
        func score(_ best: [String: Double], _ date: String, only: Set<String>? = nil) -> Double? {
            guard let bw = line.on(date), bw > 0 else { return nil }
            let parts = standards.filter { only?.contains($0.key) ?? true }.compactMap { L in best[L.key].map { min(1.3, $0 / bw / std(L)) } }
            guard !parts.isEmpty else { return nil }
            return JS.round(100 * parts.reduce(0, +) / Double(parts.count))
        }
        let nowBests = bestIn(Day.shift(t, -56), t)
        if let s = score(nowBests, t) {
            // The change reads only the lifts done in both: adding the press is not getting weaker.
            let old = bestIn(Day.shift(t, -112), Day.shift(t, -56)), both = Set(nowBests.keys).intersection(old.keys)
            let then = score(old, Day.shift(t, -56), only: both), here = score(nowBests, t, only: both)
            let d: Double? = then.flatMap { x in here.map { $0 - x } }
            out.append(Row(key: "strength", icon: "dumb", title: "Strength score", value: JS.str(s), unit: nil, spark: [], delta: chip(d), over: "8 weeks"))
        }
        if let smp = records.object("health:vo2")?.objects("samples"), let last = smp.last, let v = last.number("value") {
            let old = smp.last { ($0.string("date") ?? "") <= Day.shift(t, -90) }?.number("value")
            out.append(Row(key: "vo2", icon: "vo2", title: "VO2 max", value: one(v), unit: nil, spark: [],
                           delta: chip(old.map { JS.round((v - $0) * 10) / 10 }), over: "90 days"))
        }
        var wk = Array(repeating: 0.0, count: 12), any = false
        for sn in sessions where sn.string("type") == "run" {
            guard let d = sn.string("date") else { continue }
            let dd = Day.between(d, t)
            guard dd >= 0, dd < 84 else { continue }
            wk[11 - dd / 7] += sn.number("distanceKm") ?? 0; any = true
        }
        if any {
            let u = Units(records)
            let r = wk.map { JS.round(u.shownDistance($0) * 10) / 10 }
            out.append(Row(key: "run", icon: "run", title: "Running", value: one(r[11]), unit: "\(u.d) \u{00B7} 7 days", spark: [], delta: chip(r[11] - r[10]), over: "1 week"))
        }
        // Every kind of cardio toward the healthy week; its page has each machine's progress.
        let wks = Cardio.weeks(records, today: t, n: 12)
        if wks.contains(where: { $0 > 0 }) {
            out.append(Row(key: "cardio", icon: "heart", title: "Cardio", value: JS.str(wks[11]), unit: "of 150 min \u{00B7} 7 days", spark: [], delta: chip(wks[11] - wks[10]), over: "1 week"))
        }
        let p = PlanBridge.planner(records, content: content, today: t)
        for sg in (p.goalsRecord(t)?["skillGoals"].arr ?? []).filter({ !$0["autoGenerated"].truthy }).prefix(2) {
            let cat = sg["category"] == "exercise" ? "exercise" : "mobility"
            let tree = content.planLibraries["PROGRESSION_TREES"][cat][sg["skill"].text]
            guard tree.truthy else { continue }
            let now = Whole.int(sg["levelIndex"].n0, 0...1000) + 1
            // The level in the first goals record that has this skill (or the one standing eight weeks ago).
            let d56 = Day.shift(t, -56)
            let has = records.keys(prefix: "goals:").compactMap { k -> (String, Int)? in
                let d = String(k.dropFirst(6)); guard d <= t else { return nil }
                let x = records.object(k)?.objects("skillGoals")?.first { $0.string("skill") == sg["skill"].text && $0.string("category") == sg["category"].text }
                return x.map { (d, ($0.int("levelIndex") ?? 0) + 1) } }
            let back = has.last { $0.0 <= d56 } ?? has.first
            out.append(Row(key: "skill:" + cat, icon: "skill", title: tree["label"].text, value: "L\(now) / \(tree["levels"].count)", unit: nil, spark: [],
                           delta: chip(back.map { Double(now - $0.1) }), over: "8 weeks"))
        }
        // The mobility test has one home: Plan › Skills & tests.
        return out
    }

    /// celebrateGoals: each lift goal's id (goal:<label>:<target>), its label and whether it is
    /// reached. The app keeps celebrate-state:<id> and celebrates a goal going from open to done.
    public static func goalChecks(day: AppDay, records: RecordBag) -> [(id: String, label: String, done: Bool)] {
        goalStates(day: day, records: records).map { (goalCheckId(label: $0.label, target: $0.target), $0.label, $0.done) }
    }
    /// "Squat 120": the lift without "Barbell", "Back" or "Dumbbell", and the target.
    static func goalLabel(exercise ex: String, target: Double) -> String {
        let name = ex.replacingOccurrences(of: "^(barbell|back|dumbbell)\\s+", with: "", options: [.regularExpression, .caseInsensitive])
        return name.prefix(1).uppercased() + name.dropFirst() + " " + JS.str(target)
    }
    /// The celebration id of a lift goal ("goal:squat 120:120").
    static func goalCheckId(label: String, target: Double) -> String {
        "goal:" + label.trimmingCharacters(in: .whitespaces).lowercased() + ":" + JS.str(target)
    }

    static func goalStates(day: AppDay, records: RecordBag) -> [(label: String, target: Double, done: Bool)] {
        let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= day.today }.sorted()
        let list = dates.last.flatMap { records.object("goals:\($0)")?.objects("list") } ?? []
        var out: [(label: String, target: Double, done: Bool)] = []
        for g in list.prefix(3) {
            guard let ex = g.string("targetExercise"), !ex.isEmpty, let target = g.number("targetWeight"), target > 0 else { continue }
            let key = ex.lowercased()
            var pts: [(date: String, v: Double)] = []
            for k in records.keys(prefix: "training:") {
                guard let sn = records.object(k), sn.string("type") == "strength", let d = sn.string("date"), d <= day.today else { continue }
                for e in sn.objects("exercises") ?? [] where (e.string("name") ?? "").lowercased().trimmingCharacters(in: .whitespaces) == key {
                    // Sets saved as planned with nothing typed reach no goal.
                    if let b = TrackSessions.bestSet(e) { pts.append((d, b.e)) }
                }
            }
            pts.sort { $0.0 < $1.0 }
            guard let now = PlanBoard.nowBest(pts, today: day.today) else { continue }
            let label = goalLabel(exercise: ex, target: target)
            out.append((label, target, now >= target))
        }
        return out
    }
}
