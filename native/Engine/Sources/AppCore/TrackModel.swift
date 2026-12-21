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
    }

    /// Each measure's readings, oldest first (weight in your unit, kg or lb).
    public let series: [Metric: [Double]]
    /// kg or lb, km or miles (settings:units).
    public let units: Units
    public let performance: [Row]
    public let goals: [(label: String, line: String)]
    /// The sleep need as the sleep debt line says it (Pillars.sleepNeedWords).
    public let sleepNeedWords: (hours: String, learning: String)

    /// `readings`: the same day's readings of the same records, when already worked out.
    public init(day: AppDay, records: RecordBag, content: EngineContent, readings: Readings? = nil) {
        sleepNeedWords = Pillars.sleepNeedWords(records)
        let u = Units(records)
        units = u
        var s: [Metric: [Double]] = [:]
        let entries = records.keys(prefix: "entry:").compactMap { k -> (String, JSONObject)? in
            records.object(k).map { (String(k.dropFirst(6)), $0) } }.sorted { $0.0 < $1.0 }
        s[.restingHR] = entries.compactMap { $0.1["restingHR"].flatMap { $0.isNull ? nil : $0.lenientNumber } }
        let dn = entries.filter { $0.1["durationHrs"].map { !$0.isNull } ?? false }
        s[.sleepHrs] = dn.compactMap { $0.1.number("durationHrs") }
        var debt: [Double] = []
        // Each night's day number read once (Day.between on every pair made this quadratic in parses).
        let dnDay = dn.map { Day.lenientNumber($0.1.string("date") ?? $0.0) ?? Day.lenientNumber($0.0) ?? 0 }
        // Owed against the learned need, as Charge's own debt term (Signal.sleepDebt) and the
        // caption under this line say.
        let need = Pillars.sleepNeed(records)
        for (ix, _) in dn.enumerated() {
            var owed = 0.0
            for (fx, f) in dn[0...ix].enumerated() {
                if dnDay[ix] - dnDay[fx] > 13 { continue }
                let sh = need - (f.1.number("durationHrs") ?? 0)
                owed += sh > 0 ? sh : sh * 0.5
            }
            debt.append(JS.round(max(0, owed) * 10) / 10)
        }
        s[.sleepDebt] = debt
        var w: [Double] = [], bf: [Double] = []
        for k in records.keys(prefix: "bodymetrics:") {
            guard let b = records.object(k) else { continue }
            if let x = b.number("weight"), !(b["weight"]?.isNull ?? true) { w.append(x) }
            if let x = b.number("bodyFat"), !(b["bodyFat"]?.isNull ?? true) { bf.append(x) }
        }
        s[.weight] = w.map(u.shownWeight); s[.bodyFat] = bf
        let r = readings ?? Readings(day: day, records: records, content: content)
        var ser = r.sr.available ? r.sr.shownSeries : [:]
        if r.sr.available, r.sr.shown.isFinite { ser[day.today] = r.sr.shown }
        s[.charge] = ser.keys.sorted().map { JS.round(ser[$0]!) }
        series = s
        performance = Self.performance(day: day, records: records, content: content)
        goals = Self.goalLines(day: day, records: records).map { ($0.0, u.text($0.1)) }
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

    /// wkDelta: the mean of the last seven readings against the seven before.
    public static func weekDelta(_ v: [Double]) -> Double? {
        guard v.count >= 4 else { return nil }
        let a = Array(v.suffix(7)), b = Array(v.dropLast(7).suffix(7))
        guard !b.isEmpty else { return nil }
        return a.reduce(0, +) / Double(a.count) - b.reduce(0, +) / Double(b.count)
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
        let vals = Array(raw.suffix(30))
        let last = raw.last
        let noun: [Metric: String] = [.sleepHrs: "nights", .sleepDebt: "nights", .charge: "days", .restingHR: "days", .weight: "weigh-ins", .bodyFat: "readings"]
        // Today's figures live on Recover: Charge, resting HR and sleep lead with their 28-day average.
        let avg = Self.averaged.contains(k)
        let kicker = m.name + " \u{00B7} " + (avg ? "28-day average" : "latest")
        var n = noun[k] ?? "days"
        if vals.count == 1, n.hasSuffix("s") { n.removeLast() }
        let label = "\(m.name) \u{00B7} last \(vals.count) \(n)"
        var lead = ""
        if let dl = Self.weekDelta(raw) {
            let ad = k == .charge ? JS.round(abs(dl)) : JS.round(abs(dl) * 10) / 10
            lead = ad < 0.1 ? "\(m.name) is steady on last week." : "\(m.name) is \(dl > 0 ? "up" : "down") \(JS.str(ad))\(k == .charge ? "" : " " + m.unit) on last week."
        }
        if avg, let a = Self.mean(raw.suffix(28)) {
            let b = raw.count >= 35 ? Self.mean(raw.dropLast(28).suffix(28)) : nil
            if let b {
                let d = a - b, ad = k == .charge ? JS.round(abs(d)) : JS.round(abs(d) * 10) / 10
                lead = ad < 0.1 ? "Level with the 28 days before." : "\(d > 0 ? "Up" : "Down") \(JS.str(ad))\(k == .charge ? "" : " " + m.unit) on the 28 days before."
            } else {
                lead = "Your average over the last \(min(28, raw.count)) day\(raw.count == 1 ? "" : "s")."
            }
        }
        if k == .sleepDebt { lead = "Hours of sleep owed against \(sleepNeedWords.hours) h a night over the last 14 days. A long night pays back half.\(sleepNeedWords.learning)" }
        let shownValue = avg ? Self.mean(raw.suffix(28)).map { k == .charge ? JS.round($0) : $0 } : last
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
            if let dd = Self.weekDelta(v) {
                if abs(dd) >= 0.05 {
                    let a = abs(dd)
                    delta = Delta(text: (dd > 0 ? "\u{2191} " : "\u{2193} ") + (a >= 10 ? JS.str(JS.round(a)) : Self.one(a)),
                                  good: m.good != 0 && ((dd > 0) == (m.good > 0)))
                } else { delta = Delta(text: "\u{2013}", good: false) }
            }
            return Row(key: k.rawValue, icon: Self.icons[k]!, title: m.name + (k == .sleepDebt ? " \u{00B7} 14 days" : ""),
                       value: v.last.map(Self.one) ?? "\u{2013}", unit: v.last == nil ? nil : m.unit, spark: Array(v.suffix(30)), delta: delta)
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
                    let ws = (ex.numbers("weightPerSet") ?? []).isEmpty ? [ex.number("weight") ?? 0] : ex.numbers("weightPerSet")!
                    let rs = (ex.numbers("repsPerSet") ?? []).isEmpty ? [ex.number("reps") ?? 0] : ex.numbers("repsPerSet")!
                    for (i, r) in rs.enumerated() {
                        let w = i < ws.count ? ws[i] : ws[0]
                        guard w > 0, r >= 1, r <= 10 else { continue }
                        let e = r <= 1 ? w : w * (1 + r / 30)
                        if e > (best[lift.key] ?? 0) { best[lift.key] = e }
                    }
                }
            }
            return best
        }
        func score(_ best: [String: Double], _ date: String) -> Double? {
            guard let bw = line.on(date), bw > 0 else { return nil }
            let parts = standards.compactMap { L in best[L.key].map { min(1.3, $0 / bw / L.std) } }
            guard !parts.isEmpty else { return nil }
            return JS.round(100 * parts.reduce(0, +) / Double(parts.count))
        }
        if let s = score(bestIn(Day.shift(t, -56), t), t) {
            let then = score(bestIn(Day.shift(t, -112), Day.shift(t, -56)), Day.shift(t, -56))
            out.append(Row(key: "strength", icon: "dumb", title: "Strength score", value: JS.str(s), unit: nil, spark: [], delta: chip(then.map { s - $0 })))
        }
        if let smp = records.object("health:vo2")?.objects("samples"), let last = smp.last, let v = last.number("value") {
            let old = smp.last { ($0.string("date") ?? "") <= Day.shift(t, -90) }?.number("value")
            out.append(Row(key: "vo2", icon: "vo2", title: "VO2 max", value: one(v), unit: nil, spark: [],
                           delta: chip(old.map { JS.round((v - $0) * 10) / 10 })))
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
            out.append(Row(key: "run", icon: "run", title: "Running", value: one(r[11]), unit: "\(u.d) \u{00B7} 7 days", spark: [], delta: chip(r[11] - r[10])))
        }
        // Every kind of cardio toward the healthy week; its page has each machine's progress.
        let wks = Cardio.weeks(records, today: t, n: 12)
        if wks.contains(where: { $0 > 0 }) {
            out.append(Row(key: "cardio", icon: "heart", title: "Cardio", value: JS.str(wks[11]), unit: "of 150 min \u{00B7} 7 days", spark: [], delta: chip(wks[11] - wks[10])))
        }
        let p = PlanBridge.planner(records, content: content, today: t)
        for sg in (p.goalsRecord(t)?["skillGoals"].arr ?? []).filter({ !$0["autoGenerated"].truthy }).prefix(2) {
            let cat = sg["category"] == "exercise" ? "exercise" : "mobility"
            let tree = content.planLibraries["PROGRESSION_TREES"][cat][sg["skill"].text]
            guard tree.truthy else { continue }
            let now = Int(sg["levelIndex"].n0) + 1
            // The level in the first goals record that has this skill (or the one standing eight weeks ago).
            let d56 = Day.shift(t, -56)
            let has = records.keys(prefix: "goals:").compactMap { k -> (String, Int)? in
                let d = String(k.dropFirst(6)); guard d <= t else { return nil }
                let x = records.object(k)?.objects("skillGoals")?.first { $0.string("skill") == sg["skill"].text && $0.string("category") == sg["category"].text }
                return x.map { (d, ($0.int("levelIndex") ?? 0) + 1) } }
            let back = has.last { $0.0 <= d56 } ?? has.first
            out.append(Row(key: "skill", icon: "skill", title: tree["label"].text, value: "L\(now) / \(tree["levels"].count)", unit: nil, spark: [],
                           delta: chip(back.map { Double(now - $0.1) })))
        }
        // The mobility test has one home: Plan › Skills & tests.
        return out
    }

    /// The goals card: a line per goal with a lift target ("Squat 120", "Reached" or what is left).
    static func goalLines(day: AppDay, records: RecordBag) -> [(String, String)] {
        goalStates(day: day, records: records).map { ($0.label, $0.line) }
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

    static func goalStates(day: AppDay, records: RecordBag) -> [(label: String, line: String, target: Double, done: Bool)] {
        let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= day.today }.sorted()
        let list = dates.last.flatMap { records.object("goals:\($0)")?.objects("list") } ?? []
        var out: [(label: String, line: String, target: Double, done: Bool)] = []
        for g in list.prefix(3) {
            guard let ex = g.string("targetExercise"), !ex.isEmpty, let target = g.number("targetWeight"), target > 0 else { continue }
            let key = ex.lowercased()
            var pts: [(String, Double)] = []
            for k in records.keys(prefix: "training:") {
                guard let sn = records.object(k), sn.string("type") == "strength", let d = sn.string("date"), d <= day.today else { continue }
                for e in sn.objects("exercises") ?? [] where (e.string("name") ?? "").lowercased().trimmingCharacters(in: .whitespaces) == key {
                    let ws = (e.numbers("weightPerSet") ?? []).isEmpty ? [e.number("weight") ?? 0] : e.numbers("weightPerSet")!
                    let rs = (e.numbers("repsPerSet") ?? []).isEmpty ? [e.number("reps") ?? 0] : e.numbers("repsPerSet")!
                    var best = 0.0
                    for (i, r) in rs.enumerated() { let w = i < ws.count ? ws[i] : ws[0]; if w > 0, r >= 1, r <= 10 { best = max(best, r <= 1 ? w : w * (1 + r / 30)) } }
                    if best > 0 { pts.append((d, best)) }
                }
            }
            pts.sort { $0.0 < $1.0 }
            guard !pts.isEmpty else { continue }
            let now = pts.suffix(3).map(\.1).max()!
            let label = goalLabel(exercise: ex, target: target)
            let toGo = target - now
            out.append((label, toGo <= 0 ? "Reached" : "Now \(one(now)) kg \u{00B7} \(one(toGo)) kg to go", target, toGo <= 0))
        }
        return out
    }
}
