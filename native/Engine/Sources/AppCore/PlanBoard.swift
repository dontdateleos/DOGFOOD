import Foundation
import Engine
import StoreCore

/* Plan (the tab once called Build): your program, the block you are in, your goals and how close
   you are. Each goal gets a figure from what you logged (a lift's estimated max, a race time
   from your runs, the longest run, the week's sets per muscle) against its target, and a date
   only when the recent trend is rising and there is enough of it; otherwise it says why not.
   Then the block's weeks, the skills and the tests. */
public struct PlanBoard {
    public struct Goal: Equatable {
        /// "Main", "Also", "Keeping".
        public var role: String
        /// "Back Squat 120 kg", "10 km in 60:00", "Muscle".
        public var title: String
        /// The figure now ("112.5"), its unit ("kg"), and what it is ("Est. max · goal 120 kg").
        public var figure: String?
        public var unit: String?
        public var what: String
        /// How far along, 0 to 1 (nil when the goal has no number to reach).
        public var fill: Double?
        /// Where it is heading, or why there is no date.
        public var line: String
        /// The figure over time (oldest first) for the hero's bars, and the target line.
        public var history: [Double]
        public var target: Double?
        public var reached: Bool
        /// The main goal reached: what to say, the next targets on offer and the celebration.
        public var finish: Finish? = nil
        /// How it is going, from the same projection as the line; nil with too little to say.
        public var standing: Standing? = nil
    }
    /// A next target on offer once a goal is reached: "127.5 kg" (+5 kg), "58:48" (−2 %).
    public struct Next: Equatable {
        public var label: String
        public var sub: String
        /// The new target, in the goal's own field (`field`: targetWeight, targetTime or targetDistance).
        public var value: Double
        public var field: String
    }
    /// The finish line: "120 kg on 14 Dec, 9 weeks after setting it.", two next targets, and when
    /// the bigger one is likely at the current pace (only when the trend gives a date).
    public struct Finish: Equatable {
        public var title: String
        public var line: String
        public var reachedOn: String
        public var chips: [Next]
        public var forecast: String?
        /// celebrated:<key> remembers the rain; `alsoKey` is the same lift goal as Progress
        /// celebrates it, so the two never both rain.
        public var key: String
        public var alsoKey: String?
        /// Reached in the last two weeks: worth the confetti (an old one is only shown).
        public var celebrate: Bool
    }
    public struct Block: Equatable {
        public var title: String
        public var weeks: [BlockPage.Week]
        public var note: String
        /// "2 of 4 sessions done this week", when the week has a plan.
        public var thisWeek: String?
    }
    public struct Test: Equatable { public var key: String, title: String, value: String, sub: String }
    /// A ladder you are working on: its level, the next rung, and when you might reach the top.
    public struct Skill: Equatable {
        public var key: String, category: String, label: String
        /// "L3/5" or "Not started".
        public var level: String
        public var fill: Double
        /// "Next: Full pistol · 3 × 5", "Ready for Full pistol", or "Top rung reached".
        public var next: String
        /// "Muscle-up in about 12 weeks" (strength ladders with enough practice).
        public var forecast: String?
    }
    /// A category with room for another ladder: "Add a strength skill".
    public struct SkillSlot: Equatable { public var category: String, title: String, sub: String }

    public let goals: [Goal]
    public let block: Block?
    public let tests: [Test]
    public let skills: [Skill]
    public let slots: [SkillSlot]

    public init(day: AppDay, records: RecordBag, content: EngineContent, muscles: MusclesScreen? = nil) {
        let t = day.today
        let m = muscles ?? MusclesScreen(day: day, records: records, content: content)
        let sessions = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") != "" && ($0.string("date") ?? "") <= t }

        // Goals, main first.
        let board = Goals.board(day: day, records: records)
        let hasSaved = records.keys(prefix: "goals:").contains { String($0.dropFirst(6)) <= t }
        let u = Units(records)
        goals = hasSaved ? board.map { g in
            Self.inUnits(Self.raceNote(Self.goal(g, today: t, sessions: sessions, muscles: m, setOn: g.role == "main" ? Self.setOn(g, records: records, today: t) : nil),
                                       g, today: t, sessions: sessions, records: records), u)
        } : []

        // The block.
        let p = PlanBridge.planner(records, content: content, today: t)
        let pos = p.position(t)
        if pos.weekInBlock > 0 {
            let bp = BlockPage(day: day, records: records, content: content)
            let info = BuildScreen.blockInfo(p, records: records, date: t)
            let now = pos.weekInBlock, len = pos.length
            var note: String
            if let e = bp.weeks.firstIndex(where: { $0.easy }) {
                let d = e + 1 - now
                note = d == 0 ? "Easy week now, lighter on purpose." : d > 0 ? "Easy week in \(d) week\(d == 1 ? "" : "s"), then a new block." : "A new block next week."
            } else {
                let left = len - now
                note = left <= 0 ? "Last week of the block." : "\(left) more week\(left == 1 ? "" : "s"), then a new block."
            }
            let ws = Day.weekStart(t)
            let week = Set((0..<7).map { Day.shift(ws, $0) })
            let planned = records.keys(prefix: "weekplan:").filter { k in
                let parts = k.split(separator: ":"); return parts.count >= 2 && week.contains(String(parts[1])) && records.object(k) != nil }.count
            let done = sessions.filter { week.contains($0.string("date") ?? "") }.count
            block = Block(title: info?.title ?? "Week \(now) of \(len)", weeks: bp.weeks, note: note,
                          thisWeek: planned > 0 ? "\(min(done, planned)) of \(planned) session\(planned == 1 ? "" : "s") done this week" : nil)
        } else { block = nil }

        // Skills: the ladders you are working on, strength first, and room for more.
        var sk: [Skill] = [], sl: [SkillSlot] = []
        for cat in ["exercise", "mobility"] {
            let sb = SkillBoard(category: cat, day: day, records: records, content: content)
            let active = sb.lanes.filter(\.active)
            for l in active {
                guard let sh = sb.sheet(l.key) else { continue }
                let pr = sh.progress
                var next: String
                if let a = pr?.advance { next = "Ready for \(a)" }
                else if let r = sh.rungs.first(where: { !$0.gate && !$0.done }) { next = "Next: \(r.text)" + (r.target.map { " \u{00B7} \($0)" } ?? "") }
                else { next = "Top rung reached" }
                sk.append(Skill(key: l.key, category: cat, label: l.label, level: l.done > 0 ? "L\(l.done)/\(l.rungs)" : "Not started",
                                fill: l.rungs > 0 ? Double(l.done) / Double(l.rungs) : 0, next: next, forecast: pr?.forecast?.lead))
            }
            if active.count < SkillBoard.activeCap {
                let word = cat == "exercise" ? "strength" : "mobility"
                sl.append(SkillSlot(category: cat, title: active.isEmpty ? "Pick a \(word) skill" : "Add a \(word) skill",
                                    sub: cat == "exercise" ? "Pull-up, pistol, handstand and more" : "Splits, bridge, deep squat and more"))
            }
        }
        skills = sk; slots = sl
        let ma = MobilityAssessment(day: day, records: records, content: content)
        tests = [Test(key: "assessment", title: "Mobility test", value: ma.label, sub: ma.summary)]
    }

    // MARK: goals

    /// A goal worked out in kg and km, as it reads in your units: the words, the figure and its
    /// unit, the bars and the goal line; a next lift target on a weight the plates make in lb.
    static func inUnits(_ g: Goal, _ u: Units) -> Goal {
        guard !u.isMetric else { return g }
        var o = g
        o.title = u.text(g.title); o.what = u.text(g.what); o.line = u.text(g.line)
        let isW = g.unit == "kg" && u.lb, isD = g.unit == "km" && u.mi
        if isW || isD {
            let shown = { (v: Double) -> Double in isW ? u.shownWeight(v) : u.shownDistance(v) }
            o.unit = isW ? u.w : u.d
            if let f = g.figure, let v = Double(f.replacingOccurrences(of: ",", with: "")) { o.figure = Units.round1(shown(v)) }
            o.history = g.history.map(shown)
            o.target = g.target.map(shown)
        }
        if var f = g.finish {
            f.title = u.text(f.title); f.line = u.text(f.line); f.forecast = f.forecast.map(u.text)
            f.chips = f.chips.map { c in
                var c = c
                if c.field == "targetWeight" && u.lb {
                    c.value = u.liftKg(c.value)
                    c.label = u.weight(c.value)
                    if let t = g.target { c.sub = "+" + Units.round1(u.shownWeight(c.value) - u.shownWeight(t)) + " lb" }
                } else { c.label = u.text(c.label); c.sub = u.text(c.sub) }
                return c
            }
            o.finish = f
        }
        return o
    }

    /// A race day that has gone by asks for the next one; one inside eight weeks whose longest run
    /// (done or planned) is under half the distance says so while there is time to change it.
    static func raceNote(_ x: Goal, _ g: Goals.Goal, today: String, sessions: [JSONObject], records: RecordBag) -> Goal {
        guard let d = g.targetDate, !d.isEmpty, x.finish == nil else { return x }
        var o = x
        if d < today, g.type == "running", let res = g.rest["raceResult"]?.object, res.string("date") == d, res.bool("skipped") != true {
            let t = res.number("minutes").map { " in \(Goals.timeText($0))" } ?? ""
            o.line = "Run\(t) on \(dateText(d)). Set the next one in Edit goals."
            return o
        }
        if d < today {
            o.line = g.type == "running" ? "Race day was \(dateText(d)). Set the next one in Edit goals." : "Its date, \(dateText(d)), has gone. Set the next one in Edit goals."
            return o
        }
        guard g.type == "running", let D = g.targetDistance, D >= 10, Day.between(today, d) <= 56 else { return o }
        let done = runList(sessions).filter { Day.between($0.date, today) < 28 }.map(\.km).max() ?? 0
        let ahead = records.keys(prefix: "weekplan:").compactMap { k -> Double? in
            let p = k.split(separator: ":")
            guard p.count >= 2, String(p[1]) >= today, String(p[1]) < d, let b = records.object(k), b.string("type") == "run" else { return nil }
            return b.object("details")?.number("distanceKm")
        }
        guard !ahead.isEmpty else { return o }
        let top = max(done, ahead.max() ?? 0)
        if top < D / 2 { o.line = "The longest run before race day is \(TrackScreen.one(top)) km, under half the race. A later date or a shorter race is safer." }
        return o
    }

    /// The figure now: the best of the last four weeks, or of the last three sessions when those
    /// are older. A light week after a strong one is not lost strength.
    static func nowBest(_ pts: [(date: String, v: Double)], today: String, rising: Bool = true) -> Double? {
        let near = pts.filter { Day.between($0.date, today) < 28 }.map(\.v)
        let use = near.count >= 1 ? near + pts.suffix(3).map(\.v) : pts.suffix(3).map(\.v)
        return rising ? use.max() : use.min()
    }

    static func goal(_ g: Goals.Goal, today: String, sessions: [JSONObject], muscles: MusclesScreen, setOn: String? = nil) -> Goal {
        let role = g.roleLabel
        switch g.type {
        case "strength":
            var out = strength(g, role: role, today: today, sessions: sessions)
            if g.role == "main", out.reached, let target = out.target {
                let ex = g.targetExercise.trimmingCharacters(in: .whitespaces)
                let pts = liftSeries(ex, sessions: sessions)
                out.finish = finish(.lift, pts: pts, now: nowBest(pts, today: today) ?? target, target: target, setOn: setOn, today: today,
                                    key: "goal-reached:strength:\(ex.lowercased()):\(JS.str(target))",
                                    alsoKey: TrackScreen.goalCheckId(label: TrackScreen.goalLabel(exercise: ex, target: target), target: target))
            }
            return out
        case "running":
            var out = running(g, role: role, today: today, sessions: sessions)
            if g.role == "main", out.reached, let D = g.targetDistance, D > 0 {
                let runs = runList(sessions).filter { Day.between($0.date, today) < 56 }
                if let T = g.targetTime, T > 0 {
                    let pts = racePoints(runs, D: D)
                    out.finish = finish(.time(D), pts: pts, now: pts.map(\.v).min() ?? T, target: T, setOn: setOn, today: today,
                                        key: "goal-reached:running:\(JS.str(D)):\(JS.str(T))", alsoKey: nil)
                } else {
                    let pts = weekLongest(runs, today: today)
                    let now = runs.filter { Day.between($0.date, today) < 28 }.map(\.km).max() ?? D
                    out.finish = finish(.distance, pts: pts, now: now, target: D, setOn: setOn, today: today,
                                        key: "goal-reached:running:\(JS.str(D))", alsoKey: nil)
                }
            }
            return out
        case "hypertrophy":
            let aimed = muscles.rows.filter { $0.aim != nil && $0.lifted }
            let n = aimed.filter { $0.aim!.contains($0.setsValue) || $0.setsValue > $0.aim!.upperBound }.count
            guard !aimed.isEmpty else {
                return Goal(role: role, title: "Muscle", figure: nil, unit: nil, what: "Sets per muscle", fill: nil,
                            line: "Fills in as you log lifts.", history: [], target: nil, reached: false)
            }
            return Goal(role: role, title: "Muscle", figure: "\(n)", unit: "of \(aimed.count)", what: "Muscles at their weekly aim",
                        fill: Double(n) / Double(aimed.count),
                        line: n == aimed.count ? "Every muscle you train is at its aim this week." : "Growth comes from enough sets each week, held for months.",
                        history: [], target: nil, reached: false)
        default:
            let n = sessions.filter { Day.between($0.string("date") ?? today, today) < 28 }.count
            return Goal(role: role, title: Goals.short(g.type), figure: "\(n)", unit: "sessions", what: "Last 4 weeks", fill: nil,
                        line: n == 0 ? "Fills in as you log sessions." : "Keep the sessions coming.", history: [], target: nil, reached: false)
        }
    }

    /// A set's estimated max, as Track's goals read it (reps 1 to 10).
    static func e1RM(_ w: Double, _ r: Double) -> Double? { w > 0 && r >= 1 && r <= 10 ? (r <= 1 ? w : w * (1 + r / 30)) : nil }

    /// Each session's best estimated max for the lift, oldest first.
    static func liftSeries(_ name: String, sessions: [JSONObject]) -> [(date: String, v: Double)] {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        var pts: [(String, Double)] = []
        for sn in sessions where sn.string("type") == "strength" {
            guard let d = sn.string("date") else { continue }
            var best = 0.0
            for e in sn.objects("exercises") ?? [] where (e.string("name") ?? "").lowercased().trimmingCharacters(in: .whitespaces) == key {
                guard e.bool("repsPrefilled") != true else { continue }
                let ws = (e.numbers("weightPerSet") ?? []).isEmpty ? [e.number("weight") ?? 0] : e.numbers("weightPerSet")!
                let rs = (e.numbers("repsPerSet") ?? []).isEmpty ? [e.number("reps") ?? 0] : e.numbers("repsPerSet")!
                for (i, r) in rs.enumerated() { if let x = e1RM(i < ws.count ? ws[i] : ws[0], r) { best = max(best, x) } }
            }
            if best > 0 { pts.append((d, best)) }
        }
        return pts.sorted { $0.0 < $1.0 }
    }

    static func strength(_ g: Goals.Goal, role: String, today: String, sessions: [JSONObject]) -> Goal {
        let ex = g.targetExercise.trimmingCharacters(in: .whitespaces)
        if !ex.isEmpty, let target = g.targetWeight, target > 0 {
            let title = "\(ex) \(JS.str(target)) kg"
            let pts = liftSeries(ex, sessions: sessions)
            guard !pts.isEmpty else {
                return Goal(role: role, title: title, figure: nil, unit: nil, what: "Est. max \u{00B7} goal \(JS.str(target)) kg", fill: nil,
                            line: "Log \(ex) to see how close you are.", history: [], target: target, reached: false)
            }
            let now = nowBest(pts, today: today)!
            let p = project(pts, now: now, target: target, rising: true, today: today)
            let toGo = target - now
            let line = p == .reached ? "Reached. Time to set the next target." : "\(TrackScreen.one(toGo)) kg to go. " + p.words(deadline: g.targetDate)
            return Goal(role: role, title: title, figure: TrackScreen.one(now), unit: "kg", what: "Est. max \u{00B7} goal \(JS.str(target)) kg",
                        fill: min(1, now / target), line: line, history: pts.suffix(12).map(\.v), target: target, reached: p == .reached, standing: p.standing(deadline: g.targetDate))
        }
        // No lift named: the main lift you do most, and how it moved over eight weeks.
        let recent = sessions.filter { Day.between($0.string("date") ?? today, today) < 56 }
        var count: [String: (name: String, n: Int)] = [:]
        for sn in recent where sn.string("type") == "strength" {
            for e in sn.objects("exercises") ?? [] {
                let nm = (e.string("name") ?? "").trimmingCharacters(in: .whitespaces)
                guard TrackScreen.standards.contains(where: { $0.test(nm.lowercased()) }) else { continue }
                count[nm.lowercased(), default: (nm, 0)].n += 1
            }
        }
        guard let top = count.values.max(by: { $0.n != $1.n ? $0.n < $1.n : $0.name > $1.name }) else {
            return Goal(role: role, title: "Strength", figure: nil, unit: nil, what: "Est. max", fill: nil,
                        line: "Log a squat, bench, deadlift or press to follow it here.", history: [], target: nil, reached: false)
        }
        let pts = liftSeries(top.name, sessions: sessions)
        let now = nowBest(pts, today: today) ?? 0
        let then = pts.last { Day.between($0.date, today) >= 56 }?.v ?? pts.first?.v
        var line = "Logged \(top.n) time\(top.n == 1 ? "" : "s") in eight weeks."
        if let th = then, pts.count >= 2 {
            let d = now - th
            line = abs(d) < 0.05 ? "Level with eight weeks ago." : "\(d > 0 ? "Up" : "Down") \(TrackScreen.one(abs(d))) kg on eight weeks ago."
        }
        return Goal(role: role, title: "Strength", figure: TrackScreen.one(now), unit: "kg", what: "\(top.name) est. max", fill: nil,
                    line: line, history: pts.suffix(12).map(\.v), target: nil, reached: false)
    }

    /// Riegel's estimate of a time at another distance (exponent 1.06).
    public static func riegel(minutes t: Double, km d: Double, to D: Double) -> Double { t * pow(D / d, 1.06) }

    static func running(_ g: Goals.Goal, role: String, today: String, sessions: [JSONObject]) -> Goal {
        let runs = runList(sessions)
        let recent = runs.filter { Day.between($0.date, today) < 56 }
        if let D = g.targetDistance, D > 0, let T = g.targetTime, T > 0 {
            let title = "\(JS.str(D)) km in \(Goals.timeText(T))"
            let what = "Est. \(JS.str(D)) km \u{00B7} goal \(Goals.timeText(T))"
            guard let est = raceNow(sessions, today: today, km: D) else {
                return Goal(role: role, title: title, figure: nil, unit: nil, what: what, fill: nil,
                            line: "Log a timed run of \(JS.str(raceLeast(D))) km or more for an estimate.", history: [], target: T, reached: false)
            }
            let pts = est.pts, now = est.now, easy = est.easy
            let p = project(pts, now: now, target: T, rising: false, today: today)
            let line = p == .reached ? "On pace for it now." : "\(Goals.timeText(now - T)) to find. " + p.words(deadline: g.targetDate) + (easy ? " Judged from easy runs, so race day should be faster." : "")
            return Goal(role: role, title: title, figure: Goals.timeText(now), unit: nil, what: what, fill: min(1, T / now), line: line,
                        history: [], target: nil, reached: p == .reached, standing: p.standing(deadline: g.targetDate))
        }
        if let D = g.targetDistance, D > 0 {
            let title = "Run \(JS.str(D)) km"
            let pts = weekLongest(recent, today: today)
            guard !pts.isEmpty else {
                return Goal(role: role, title: title, figure: nil, unit: nil, what: "Longest run \u{00B7} goal \(JS.str(D)) km", fill: nil,
                            line: "Log a run to see how close you are.", history: [], target: D, reached: false)
            }
            let now = recent.filter { Day.between($0.date, today) < 28 }.map(\.km).max() ?? pts.last!.v
            let p = project(pts, now: now, target: D, rising: true, today: today)
            let line = p == .reached ? "Done in the last four weeks." : "\(TrackScreen.one(D - now)) km to go. " + p.words(deadline: g.targetDate)
            return Goal(role: role, title: title, figure: TrackScreen.one(now), unit: "km", what: "Longest run, 4 weeks \u{00B7} goal \(JS.str(D)) km",
                        fill: min(1, now / D), line: line, history: pts.map(\.v), target: D, reached: p == .reached, standing: p.standing(deadline: g.targetDate))
        }
        let four = runs.filter { Day.between($0.date, today) < 28 }
        let km = four.reduce(0) { $0 + $1.km }
        var weeks: [Double] = Array(repeating: 0, count: 8)
        for r in recent { weeks[7 - Day.between(r.date, today) / 7] += r.km }
        return Goal(role: role, title: "Running", figure: TrackScreen.one(km), unit: "km", what: "Last 4 weeks", fill: nil,
                    line: four.isEmpty ? "Fills in as you log runs." : "About \(TrackScreen.one(km / 4)) km a week, \(four.count) run\(four.count == 1 ? "" : "s").",
                    history: recent.isEmpty ? [] : weeks.map { JS.round($0 * 10) / 10 }, target: nil, reached: false)
    }

    /// The shortest run that says something about `D` km.
    static func raceLeast(_ D: Double) -> Double { max(3, (D * 0.4).rounded()) }
    /// What you could run `D` km in now, as the goals and Progress's Running page both say it:
    /// the best Riegel estimate from the timed runs of the last eight weeks (easy runs after a
    /// hard one do not make you slower). `easy`: none of them was a tempo, a race or intervals.
    static func raceNow(_ sessions: [JSONObject], today: String, km D: Double) -> (now: Double, easy: Bool, pts: [(date: String, v: Double)])? {
        let recent = runList(sessions).filter { Day.between($0.date, today) < 56 }
        let pts = racePoints(recent, D: D)
        guard let now = pts.map(\.v).min() else { return nil }
        let easy = !sessions.contains { s in
            s.string("type") == "run" && Day.between(s.string("date") ?? "2000-01-01", today) < 56 && ["tempo", "race", "interval", "fartlek"].contains(s.string("runType") ?? "")
        }
        return (now, easy, pts)
    }

    typealias Run = (date: String, km: Double, min: Double)
    /// Every run with a distance, oldest first.
    static func runList(_ sessions: [JSONObject]) -> [Run] {
        sessions.filter { $0.string("type") == "run" && ($0.number("distanceKm") ?? 0) > 0 }
            .map { (date: $0.string("date")!, km: $0.number("distanceKm")!, min: $0.number("durationMin") ?? 0) }
            .sorted { $0.date < $1.date }
    }
    /// Each timed run long enough to say something, as an estimate at `D` km.
    static func racePoints(_ runs: [Run], D: Double) -> [(date: String, v: Double)] {
        runs.filter { $0.min > 0 && $0.km >= max(3, D * 0.4) }.map { (date: $0.date, v: riegel(minutes: $0.min, km: $0.km, to: D)) }
    }
    /// The longest run of each week, oldest first.
    static func weekLongest(_ runs: [Run], today: String) -> [(date: String, v: Double)] {
        var wk: [Int: (String, Double)] = [:]
        for r in runs { let w = Day.between(r.date, today) / 7; if r.km > (wk[w]?.1 ?? 0) { wk[w] = (r.date, r.km) } }
        return wk.keys.sorted(by: >).map { (date: wk[$0]!.0, v: wk[$0]!.1) }
    }

    // MARK: the finish line

    public enum FinishKind: Equatable {
        /// A lift's estimated max: about 2.5 % and 5 % more, to the nearest 2.5 kg, a plate step at least.
        case lift
        /// A race time at this distance: 2 % and 4 % faster, to the second.
        case time(Double)
        /// The longest run: 10 % and 20 % further.
        case distance
    }

    /// The day the main goal was set: the oldest goals record, in an unbroken run back from the
    /// latest, that already held a goal of this type with this target.
    static func setOn(_ g: Goals.Goal, records: RecordBag, today: String) -> String? {
        let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= today }.sorted(by: >)
        func same(_ o: JSONObject) -> Bool {
            (o.string("type") ?? "strength") == g.type
                && (o.string("targetExercise") ?? "").trimmingCharacters(in: .whitespaces).lowercased() == g.targetExercise.trimmingCharacters(in: .whitespaces).lowercased()
                && o.number("targetWeight") == g.targetWeight && o.number("targetDistance") == g.targetDistance && o.number("targetTime") == g.targetTime
        }
        var found: String? = nil
        for d in dates {
            guard (records.object("goals:\(d)")?.objects("list") ?? []).contains(where: same) else { break }
            found = d
        }
        return found
    }

    /// The next targets on offer after reaching `target` with `now`, from whichever is further on.
    public static func nextTargets(_ kind: FinishKind, now: Double, target: Double) -> [Next] {
        var out: [Next] = []
        func add(_ n: Next) { if !out.contains(where: { $0.value == n.value }) { out.append(n) } }
        switch kind {
        case .lift:
            let base = max(now, target)
            var last = (base / 2.5).rounded(.down) * 2.5
            for pct in [2.5, 5.0] {
                let v = max(last + 2.5, (base * (1 + pct / 100) / 2.5).rounded() * 2.5)
                last = v
                add(Next(label: "\(JS.str(v)) kg", sub: "+\(JS.str(v - target)) kg", value: v, field: "targetWeight"))
            }
        case .time:
            let base = min(now, target)
            for pct in [2.0, 4.0] {
                let v = (base * (1 - pct / 100) * 60).rounded() / 60
                add(Next(label: Goals.timeText(v), sub: "\u{2212}\(JS.str(pct))%", value: JS.round(v * 1000) / 1000, field: "targetTime"))
            }
        case .distance:
            let base = max(now, target)
            for pct in [10.0, 20.0] {
                let raw = base * (1 + pct / 100)
                let v = raw >= 10 ? raw.rounded() : (raw * 2).rounded() / 2
                add(Next(label: "\(JS.str(v)) km", sub: "+\(JS.str(pct))%", value: v, field: "targetDistance"))
            }
        }
        return out
    }

    static func finish(_ kind: FinishKind, pts: [(date: String, v: Double)], now: Double, target: Double, setOn: String?, today: String,
                       key: String, alsoKey: String?) -> Finish {
        let rising: Bool
        if case .time = kind { rising = false } else { rising = true }
        let hit = pts.filter { rising ? $0.v >= target - 1e-9 : $0.v <= target + 1e-9 }
        let reachedOn = (setOn.flatMap { s in hit.first { $0.date >= s } } ?? hit.last)?.date ?? today
        let what: String
        switch kind {
        case .lift: what = "\(JS.str(target)) kg"
        case .time(let D): what = "\(JS.str(D)) km in \(Goals.timeText(target))"
        case .distance: what = "\(JS.str(target)) km"
        }
        var after = ""
        if let s = setOn {
            let d = Day.between(s, reachedOn)
            if d == 0 { after = ", the day you set it" }
            else if d > 0 && d < 14 { after = ", \(d) day\(d == 1 ? "" : "s") after setting it" }
            else if d >= 14 { after = ", \(Whole.int((Double(d) / 7).rounded())) weeks after setting it" }
        }
        let chips = nextTargets(kind, now: now, target: target)
        // At the pace of the last eight weeks: the bigger step first, then the smaller.
        var forecast: String? = nil
        for c in chips.reversed() {
            if case .on(let d) = project(pts, now: now, target: c.value, rising: rising, today: today) {
                let days = Day.between(today, d)
                forecast = "At your pace, \(c.label) is " + (days < 14 ? "under two weeks away." : "about \(Whole.int((Double(days) / 7).rounded())) weeks away.")
                break
            }
        }
        return Finish(title: "\u{1F389} Goal reached", line: "\(what) on \(dateText(reachedOn))\(after).", reachedOn: reachedOn, chips: chips,
                      forecast: forecast, key: key, alsoKey: alsoKey, celebrate: Day.between(reachedOn, today) <= 14)
    }

    // MARK: projection

    public enum Projection: Equatable {
        case reached
        /// Fewer than three points, or under two weeks of them.
        case notEnough
        /// Not moving toward the target.
        case flat
        /// Moving, but more than a year away.
        case far
        case on(String)

        /// The same, as a word and a dot.
        public func standing(deadline: String?) -> Standing? {
            switch self {
            case .reached: return Standing(.good, "Reached")
            case .notEnough: return nil
            case .flat: return Standing(.poor, "Not moving")
            case .far: return Standing(.fair, "Slow")
            case .on(let d):
                guard let dl = deadline, !dl.isEmpty, d > dl else { return Standing(.good, "On track") }
                return Standing(.fair, "A bit behind")
            }
        }

        /// What the goal's line says after "x to go."
        public func words(deadline: String?) -> String {
            switch self {
            case .reached: return "Reached."
            case .notEnough: return "A few more sessions and there\u{2019}s a date."
            case .flat: return "Not moving over the last 8 weeks, so no date yet."
            case .far: return "Moving, but over a year away at this rate."
            case .on(let d):
                guard let dl = deadline, !dl.isEmpty else { return "At this rate, about \(PlanBoard.dateText(d))." }
                return d <= dl ? "On course for \(PlanBoard.dateText(d)), before your \(PlanBoard.dateText(dl)) date."
                    : "At this rate \(PlanBoard.dateText(d)), after your \(PlanBoard.dateText(dl)) date."
            }
        }
    }

    /// Where the trend of the last eight weeks meets the target: a least-squares line through
    /// the points, used only when it is moving the right way and there are at least three points
    /// over two weeks or more. `rising`: higher is better (a time falls).
    public static func project(_ pts: [(date: String, v: Double)], now: Double, target: Double, rising: Bool, today: String) -> Projection {
        if rising ? now >= target : now <= target { return .reached }
        let use = pts.filter { Day.between($0.date, today) < 56 && Day.between($0.date, today) >= 0 }
        guard use.count >= 3, let first = use.first, Day.between(first.date, use.last!.date) >= 14 else { return .notEnough }
        let xs = use.map { Double(Day.between(first.date, $0.date)) }, ys = use.map(\.v)
        let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return .notEnough }
        let slope = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
        // Under 0.1% of the target a week counts as not moving.
        let toward = rising ? slope : -slope
        guard toward * 7 > abs(target) * 0.001 else { return .flat }
        let days = Whole.int((abs(target - now) / toward - 1e-6).rounded(.up))
        guard days <= 365 else { return .far }
        return .on(Day.shift(today, max(1, days)))
    }

    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    /// "12 Aug".
    public static func dateText(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return d }
        return "\(p[2]) \(months[p[1] - 1])"
    }
}
