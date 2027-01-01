import Foundation
import Engine
import StoreCore

/* Track › History and Track › Muscles, as the old app's Studio look draws them.
   History (s2-hist): sessions a week for the last 12 weeks as bars, the workouts, their time and the
   PRs set in those weeks, the three latest workouts, then Lifts and Blocks.
   Muscles (__s3muscles listView): each muscle trained or stretched, its sets in the last 7 days
   against its productive range (VOLUME_LANDMARKS) and the minutes stretched; the rest fold under
   Not trained. */
public struct TrackHistory {
    public struct Bar: Equatable { public var height: Double; public var empty: Bool; public var current: Bool }
    public struct Workout: Equatable { public var type: String, name: String, sub: String, date: String, timestamp: String }
    public struct PR: Equatable { public var name: String, w: Double, n: Double, e: Double, kind: String, date: String
        /// Its session's (two in a day are two).
        public var timestamp = "" }

    public let bars: [Bar]
    /// Sessions in each of the twelve weeks, oldest first (what the bars show).
    public let counts: [Int]
    public let workouts: Int
    /// "~14 h", "45 min".
    public let totalTime: String
    public let prs: [PR]
    public let recent: [Workout]
    public let all: [Workout]
    public let hasAny: Bool
    /// kg or lb, km or miles (settings:units).
    public let units: Units

    static let runLabels = ["easy": "Easy run", "tempo": "Tempo run", "long": "Long run", "interval": "Intervals",
                            "sprint": "Sprints", "race": "Race", "fartlek": "Fartlek", "hills": "Hills"]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let sessions = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") != "" }
        let u = Units(records)
        units = u
        let thisWk = Day.weekStart(day.today)
        let keys = (0..<12).reversed().map { Day.shift(thisWk, -7 * $0) }
        var cnt: [String: Int] = [:]
        var mins = 0.0, n = 0, est = false
        for sn in sessions {
            let q = Day.weekStart(sn.string("date") ?? "")
            guard keys.contains(q) else { continue }
            cnt[q, default: 0] += 1; n += 1
            let m = Self.minutes(sn, content); mins += m.m; if m.est { est = true }
        }
        let mx = max(1, keys.map { cnt[$0] ?? 0 }.max() ?? 1)
        bars = keys.map { q in let c = cnt[q] ?? 0; return Bar(height: max(5, JS.round(Double(c) / Double(mx) * 100)), empty: c == 0, current: q == thisWk) }
        counts = keys.map { cnt[$0] ?? 0 }
        workouts = n
        let tm = JS.round(mins)
        totalTime = (est ? "~" : "") + (tm >= 600 ? "\(JS.str(JS.round(tm / 60))) h" : tm >= 60 ? "\(JS.str(JS.round(tm / 6) / 10)) h" : "\(JS.str(tm)) min")
        prs = Self.prEvents(sessions.filter { $0.string("date") ?? "" <= day.today }, records: records, content: content).reversed().filter { $0.date >= keys[0] }
        let sorted = sessions.enumerated().sorted { a, b in
            let da = a.element.string("date") ?? "", db = b.element.string("date") ?? ""
            if da != db { return da > db }
            let ta = a.element.number("timestamp") ?? 0, tb = b.element.number("timestamp") ?? 0
            return ta != tb ? ta > tb : a.offset < b.offset
        }.map(\.element)
        all = sorted.map { var w = Self.row($0); w.sub = u.text(w.sub); return w }
        recent = Array(all.prefix(3))
        hasAny = !sessions.isEmpty
    }

    /// minsOf: what was logged, or the engine's estimate for a lift session with no clock.
    static func minutes(_ sn: JSONObject, _ content: EngineContent) -> (m: Double, est: Bool) {
        if let d = sn.number("durationMin"), d > 0 { return (d, false) }
        // Stretching with no clock: the seconds held.
        if sn.string("type") == "mobility", let s = sn.number("totalHoldSeconds"), s > 0 { return (s / 60, false) }
        if sn.string("type") ?? "strength" == "strength", let ex = sn["exercises"]?.array, !ex.isEmpty {
            let b = JSONValue.object(JSONObject([("type", .string("strength")), ("details", .object(JSONObject([("exercises", .array(ex)),
                ("plannedFocus", .string(sn.string("focus") ?? "general"))])))]))
            if let blk = RecordBag.decode(b, as: Block.self), let m = TimeEstimate.estimate(blk, sessionLength: nil, library: content.library), m > 0 { return (m, true) }
        }
        return (0, false)
    }

    /// "Upper body": the session's tag, or what kind it is when it has none (or an empty one).
    static func tagName(_ sn: JSONObject, _ ty: String) -> String {
        let t = (sn.string("workoutTag") ?? "").replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        let nm = t.isEmpty ? (ty == "mobility" ? "Mobility" : "Session") : t
        return nm.prefix(1).uppercased() + nm.dropFirst()
    }

    static func row(_ sn: JSONObject) -> Workout {
        let ty = sn.string("type") ?? "strength"
        let date = sn.string("date") ?? ""
        let name: String = {
            if ty == "run" { return runLabels[sn.string("runType") ?? ""] ?? "Run" }
            if ty == "cardio" { return CardioKind.of(sn.string("machine")).label }
            if ty == "strength", let n = PersonalSync.name(sn) { return n }
            return tagName(sn, ty)
        }()
        let p = date.split(separator: "-").compactMap { Int($0) }
        let wd = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][Day.weekdayMon0(date)]
        let sets = (sn.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
        var sub = "\(wd) \(p[2]) \(months[p[1] - 1])"
        if let d = sn.number("durationMin"), d > 0 { sub += " \u{00B7} \(JS.str(JS.round(d))) min" }
        if sets > 0 { sub += " \u{00B7} \(JS.str(sets)) sets" } else if let km = sn.number("distanceKm"), km != 0 { sub += " \u{00B7} \(JS.str(JS.round(km * 100) / 100)) km" }
        return Workout(type: ty, name: name, sub: sub, date: date, timestamp: sn.string("timestamp") ?? "")
    }

    /// Every new best, oldest first, by Session done's rule (SessionDone.bestLift): heavier than
    /// ever, an estimated max over 1 % up, or more bodyweight reps, against all that came before
    /// that session. A lift's first time never counts, nor do sets saved as planned.
    public static func prEvents(_ sessions: [JSONObject], records: RecordBag? = nil, content: EngineContent? = nil) -> [PR] {
        struct S { var top = 0.0, e = 0.0, reps = 0.0 }
        let rank = ["weight": 3, "reps": 2, "e1rm": 1]
        let line = records.map { Pillars.weighIns($0) }
        let load = records.flatMap { r in content.map { SessionDone.BodyLoad(r, $0) } }
        var factors: [String: Double] = [:]
        var st: [String: S] = [:], out: [PR] = []
        let list = sessions.enumerated().filter { $0.element.string("type") == "strength" }.sorted { a, b in
            let da = a.element.string("date") ?? "", db = b.element.string("date") ?? ""
            if da != db { return da < db }
            let ta = a.element.number("timestamp") ?? 0, tb = b.element.number("timestamp") ?? 0
            return ta != tb ? ta < tb : a.offset < b.offset
        }.map(\.element)
        for sn in list {
            let date = sn.string("date") ?? ""
            var next = st, best: [String: PR] = [:], order: [String] = []
            for ex in sn.objects("exercises") ?? [] {
                let unit = ex.string("resultUnit") ?? "", name = (ex.string("name") ?? "").trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, unit.isEmpty || unit == "kg" else { continue }
                let k = name.lowercased(), fk = k + "|" + (ex.string("exerciseId") ?? "")
                let f = factors[fk] ?? load?.factor(ex) ?? 0
                factors[fk] = f
                // Kilos of you in each rep; nil when there are some and no weigh-in to say.
                let you: Double? = f == 0 ? 0 : line?.on(date).map { $0 * f }
                func est(_ w: Double, _ n: Double) -> Double { you.flatMap { SessionDone.e1(w + $0, n) } ?? 0 }
                let ss = SessionDone.sets(ex)
                let reps = TrackSessions.reps(ex).filter { $0 > 0 }
                guard let most = reps.max() else { continue }
                var s = next[k] ?? S()
                if let p = st[k], !SessionDone.untouched(ex) {
                    var got: PR? = nil
                    if ss.isEmpty {
                        if p.reps > 0, most > p.reps { got = PR(name: name, w: 0, n: most, e: est(0, most), kind: "reps", date: date) }
                    } else {
                        let heavy = ss.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }!
                        let top = ss.max { est($0.weight, $0.reps) < est($1.weight, $1.reps) }!
                        let e = est(top.weight, top.reps)
                        if p.top > 0, heavy.weight > p.top { got = PR(name: name, w: heavy.weight, n: heavy.reps, e: est(heavy.weight, heavy.reps), kind: "weight", date: date) }
                        else if p.e > 0, e > p.e * 1.01 { got = PR(name: name, w: top.weight, n: top.reps, e: e, kind: "e1rm", date: date) }
                    }
                    if var g = got {
                        g.timestamp = sn.string("timestamp") ?? ""
                        if best[k] == nil { order.append(k) }
                        if let b = best[k], (rank[b.kind]!, b.e) >= (rank[g.kind]!, g.e) {} else { best[k] = g }
                    }
                }
                for x in ss { s.top = max(s.top, x.weight); s.e = max(s.e, est(x.weight, x.reps)) }
                if ss.isEmpty { s.reps = max(s.reps, most); for n in reps { s.e = max(s.e, est(0, n)) } }
                next[k] = s
            }
            st = next
            out += order.compactMap { best[$0] }
        }
        return out
    }
}

public struct MusclesScreen {
    public struct Row: Equatable {
        public var area: String, name: String
        public var stretched: String?
        public var sets: String
        /// "sets · low", or "sets" when on target.
        public var word: String
        /// The productive range and the mark, as fractions of the scale (nil: no range for it).
        public var band: ClosedRange<Double>?
        public var mark: Double
        /// The week's sets and the productive range in sets (what Plan reads for the weekly aim).
        public var setsValue: Double = 0
        public var aim: ClosedRange<Double>? = nil
        /// On target, or how far under: the dot by its sets. Nil where there is no range, or in an easy week.
        public var standing: Standing? {
            guard let low = aim?.lowerBound, lifted else { return nil }
            // An easy week is under its range on purpose: nothing to judge.
            if word == "sets", setsValue < low { return nil }
            return word == "sets" ? Standing(.good, "On target") : word.hasSuffix("low") ? Standing(setsValue * 2 < low ? .poor : .fair, "Low") : Standing(.fair, word)
        }
        /// Lifted at all (not only stretched).
        public var lifted = false
        /// The lifts that counted toward the week's sets, most sets first: the same credit the
        /// total is made of (all of a set for the main muscle, half for the second), so they add up to it.
        public var lifts: [Lift] = []
        /// At no sets this week: why, in a sentence or two.
        public var why: String? = nil
        /// The day a lift last counted here, and the minutes stretched this week.
        public var lastLifted: String? = nil
        public var stretchedMin: Double = 0
    }
    /// One lift's share of a muscle's week.
    public struct Lift: Equatable {
        /// The lift's page key (TrackSessions.liftKey) and its name as logged.
        public var key: String, name: String
        public var setsValue: Double
        /// "6 sets", "1 set", "1.5 sets".
        public var sets: String
    }
    public let rows: [Row]
    public let idle: [String]
    /// Their areas, in the same order.
    public private(set) var idleAreas: [String] = []
    public let easyWeek: Bool
    /// Why each muscle under Not trained has nothing, by its name.
    public private(set) var idleWhy: [String: String] = [:]
    /// Lifts logged this week that count toward no muscle: the app could not place their names.
    public private(set) var uncounted: [String] = []
    /// What the sets are: said once, for the page and for a coach reading the summary.
    public static let rule = "Sets are counted over the last 7 days. A lift gives a full set to each muscle it is for, half a set to a strong helper and a quarter to a small one."

    /// Lifts in the app's list that give this muscle a full set, the big ones first.
    public static func counting(_ area: String, content: EngineContent) -> [String] {
        let rank = ["main_strength": 0, "secondary_strength": 1, "isolation": 2, "calisthenics": 3]
        return content.library.byId.values.filter { e in
            rank[e.category ?? ""] != nil && MuscleCredit.shares(name: e.name, area: e.area ?? "", second: e.secondaryArea ?? "").contains { $0.area == area && $0.part == 1 }
        }
        .sorted { (rank[$0.category ?? ""] ?? 9, $0.name.count, $0.name) < (rank[$1.category ?? ""] ?? 9, $1.name.count, $1.name) }
        .prefix(4).map(\.name)
    }
    /// Why a muscle has no sets this week.
    static func why(_ area: String, last: (date: String, name: String)?, today: String, content: EngineContent) -> String {
        let can = counting(area, content: content)
        let these = can.isEmpty ? "No lift in the app\u{2019}s list gives this a full set." : "A full set from: " + can.joined(separator: ", ") + "."
        if let last {
            let n = Day.between(last.date, today)
            return "Last lifted \(n) days ago (\(last.name)). Only the last 7 days count. " + these
        }
        return "Nothing you have logged counts here. " + these
    }

    public static let order = ["chest", "thoracic", "shoulders", "side_delts", "rear_delts", "biceps", "triceps", "forearms", "core", "lower_back",
                               "neck", "quads_knees", "hamstrings", "glutes", "hips", "adductors", "calves", "ankles"]

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let C = content.planConstants
        func name(_ a: String) -> String { C["BODY_AREAS"][a].str ?? a }
        func week(_ d: String) -> Bool { guard let a = Day.number(day.today), let b = Day.number(d) else { return false }; let n = a - b; return n >= 0 && n < 7 }
        let from = Day.shift(day.today, -56)
        func recent(_ d: String) -> Bool { d > from && d <= day.today }
        var sets: [String: Double] = [:], exCount: [String: Set<String>] = [:], secs: [String: Double] = [:], hasM = Set<String>()
        // Each muscle's week by lift, in the order first met.
        var byLift: [String: [(key: String, name: String, sets: Double)]] = [:]
        var last: [String: (date: String, name: String)] = [:], lost: [String] = []
        let planner = PlanBridge.planner(records, content: content, today: day.today)
        // Most of the last seven days in an easy week: fewer sets were the plan, not a shortfall.
        let easy = records.object("weekmeta:" + Day.weekStart(Day.shift(day.today, -3)))?.bool("deload") == true
        for k in records.keys(prefix: "training:") {
            guard let sn = records.object(k), let date = sn.string("date"), !date.isEmpty else { continue }
            if sn.string("type") == "strength" {
                for ex in sn.objects("exercises") ?? [] {
                    guard let nm = ex.string("name"), !nm.isEmpty, ex.bool("skippedForInjury") != true, let s = ex.number("sets"), s > 0 else { continue }
                    var pa = ex.string("area") ?? "", sa = ex.string("secondaryArea") ?? ""
                    if pa.isEmpty, let g = content.guess(nm) { pa = g.primary ?? ""; if sa.isEmpty { sa = g.secondary ?? "" } }
                    if pa.isEmpty, MuscleCredit.shares(name: nm, area: "", second: "").isEmpty, week(date) { let n = nm.trimmingCharacters(in: .whitespaces); if !lost.contains(n) { lost.append(n) } }
                    let shares = MuscleCredit.shares(name: nm, area: pa, second: sa)
                    for (a, _) in shares where date <= day.today && date > (last[a]?.date ?? "") { last[a] = (date, nm.trimmingCharacters(in: .whitespaces)) }
                    for (a, f) in shares {
                        if week(date) {
                            sets[a, default: 0] += s * f
                            let lk = TrackSessions.liftKey(nm)
                            if let i = byLift[a]?.firstIndex(where: { $0.key == lk }) { byLift[a]![i].sets += s * f }
                            else { byLift[a, default: []].append((lk, nm.trimmingCharacters(in: .whitespaces), s * f)) }
                        }
                        // Counted as trained only while you still do it: once in the last eight weeks.
                        if recent(date) { exCount[a, default: []].insert(nm.trimmingCharacters(in: .whitespaces).lowercased()) }
                    }
                }
            } else if sn.string("type") == "mobility", let sts = sn["stretches"]?.array {
                for sx in sts {
                    let secsOne = planner.romSeconds(PlanBridge.value(sx))
                    guard secsOne > 0, let o = sx.object else { continue }
                    var areas: [String] = []
                    if let a = o.string("area"), !a.isEmpty { areas.append(a) }
                    areas += Warmup.mobilitySkillTargetAreas[o.string("skill") ?? ""] ?? []
                    for a in areas { if recent(date) { hasM.insert(a) }; if week(date) { secs[a, default: 0] += secsOne } }
                }
            }
        }
        for k in records.keys(prefix: "postMobilityLog:") {
            let d = String(k.dropFirst(16))
            for m in records.object(k)?.object("secondsByArea") ?? JSONObject() {
                guard let s = m.value.lenientNumber, s > 0 else { continue }
                if recent(d) { hasM.insert(m.key) }; if week(d) { secs[m.key, default: 0] += s }
            }
        }
        var rows: [Row] = [], idle: [String] = [], never: [String] = [], notes: [String: String] = [:]
        for a in Self.order {
            let n = exCount[a]?.count ?? 0
            if n == 0 && !hasM.contains(a) { idle.append(name(a)); never.append(a); notes[name(a)] = Self.why(a, last: last[a], today: day.today, content: content); continue }
            let s1 = JS.round((sets[a] ?? 0) * 100) / 100
            let sc = secs[a] ?? 0
            // Hips, ankles and neck are worked directly or not at all: sets shown, no range to be low against.
            let lm = ["hips", "ankles", "neck"].contains(a) ? C["VOLUME_LANDMARKS"]["none"] : C["VOLUME_LANDMARKS"][a]
            let stretched = sc > 0 ? Self.mins(sc) + " stretched" : nil
            let lifts = (byLift[a] ?? []).map { l -> Lift in
                let v = JS.round(l.sets * 100) / 100
                return Lift(key: l.key, name: l.name, setsValue: v, sets: JS.str(v) + (v == 1 ? " set" : " sets"))
            }.sorted { ($1.setsValue, $0.name) < ($0.setsValue, $1.name) }
            if let lo = lm["mavLow"].num, let hi = lm["mavHigh"].num, hi > 0 {
                let band = s1 < lo ? (easy ? "good" : "low") : s1 > hi ? "high" : "good"
                let mx = max(lm["mrv"].num ?? hi * 1.25, s1) * 1.08
                func pc(_ v: Double) -> Double { max(0, min(1, v / mx)) }
                rows.append(Row(area: a, name: name(a), stretched: stretched, sets: JS.str(s1), word: band == "good" ? "sets" : "sets \u{00B7} \(band)",
                                band: pc(lo)...pc(hi), mark: pc(s1), setsValue: s1, aim: lo <= hi ? lo...hi : nil, lifted: n > 0, lifts: lifts))
            } else {
                rows.append(Row(area: a, name: name(a), stretched: stretched, sets: JS.str(s1), word: "sets", band: nil, mark: 0, setsValue: s1, lifted: n > 0, lifts: lifts))
            }
        }
        for i in rows.indices {
            let a = rows[i].area
            rows[i].lastLifted = last[a]?.date; rows[i].stretchedMin = JS.round((secs[a] ?? 0) / 6) / 10
            if rows[i].setsValue == 0 { rows[i].why = Self.why(a, last: last[a], today: day.today, content: content) }
        }
        easyWeek = easy
        self.rows = rows; self.idle = idle; idleAreas = never; idleWhy = notes; uncounted = lost
    }
    /// The week by muscle for a coach's summary: each muscle's sets, its range, the lifts that
    /// counted, and for one at nothing, why. Then the lifts that counted nowhere.
    public var export: JSONValue {
        let areas: [JSONValue] = rows.map { r in
            var o = JSONObject([("area", .string(r.area)), ("name", .string(r.name)), ("sets_7d", .number(r.setsValue))])
            if let a = r.aim { o["range_low"] = .number(a.lowerBound); o["range_high"] = .number(a.upperBound) }
            if r.stretchedMin > 0 { o["stretched_min_7d"] = .number(r.stretchedMin) }
            if let d = r.lastLifted { o["last_lifted"] = .string(d) }
            if !r.lifts.isEmpty { o["lifts"] = .array(r.lifts.map { .object(JSONObject([("name", .string($0.name)), ("sets", .number($0.setsValue))])) }) }
            if let w = r.why { o["why_zero"] = .string(w) }
            return .object(o)
        }
        let never: [JSONValue] = idle.map { .object(JSONObject([("name", .string($0)), ("sets_7d", .number(0)), ("why_zero", .string(idleWhy[$0] ?? ""))])) }
        return .object(JSONObject([("rule", .string(Self.rule)), ("areas", .array(areas)), ("not_trained", .array(never)),
                                   ("uncounted_lifts", .array(uncounted.map { .string($0) }))]))
    }
    static func mins(_ s: Double) -> String { let m = s / 60; return JS.str(m >= 10 ? JS.round(m) : JS.round(m * 10) / 10) + " min" }
}

/* Track › History's own pages (__s2allWorkouts, __s2prs): every workout by month, newest first,
   and the PRs of the twelve weeks History counts. */
extension TrackHistory {
    public struct MonthGroup: Equatable { public var label: String; public var list: [Workout] }

    /// "Jun", or "Dec 2025" for another year.
    public func months(today: String) -> [MonthGroup] {
        var out: [MonthGroup] = [], cur = ""
        for w in all {
            let m = String(w.date.prefix(7))
            if m != cur {
                cur = m
                let p = m.split(separator: "-").compactMap { Int($0) }
                let y = String(m.prefix(4))
                out.append(MonthGroup(label: Self.months[p[1] - 1] + (y != String(today.prefix(4)) ? " \(y)" : ""), list: []))
            }
            out[out.count - 1].list.append(w)
        }
        return out
    }

    /// "Back Squat 105 × 5" over "4 Jun · heaviest", newest first.
    public var prRows: [(title: String, sub: String)] {
        let word = ["weight": "heaviest", "reps": "most reps", "e1rm": "best est. max"]
        return prs.map { p in
            let d = p.date.split(separator: "-").compactMap { Int($0) }
            return (p.w > 0 ? "\(p.name) \(units.lb ? units.weightNumber(p.w) : JS.str(p.w)) \u{00D7} \(JS.str(p.n))" : "\(p.name) \(JS.str(p.n)) reps", "\(d[2]) \(Self.months[d[1] - 1]) \u{00B7} \(word[p.kind] ?? "new best")")
        }
    }
}
