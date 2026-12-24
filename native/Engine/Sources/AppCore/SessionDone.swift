import Foundation
import Engine
import StoreCore

/* SESSION DONE (#s2done.dn2): the page right after a session is saved. The headline is the
   moment (a new best leads with that, else Session done), the session in big thin figures, then
   hairline rows (another session today, the new best with its PR tag, the score and its band, a
   note), what today moved (each lift's estimated max against its best of the last eight weeks, a
   run's pace against your usual), and this week as seven dots. The facts and the words are
   renderSessionComplete's (host.__done) and doneBody's. */
public struct SessionDone: Equatable {
    public struct Fig: Equatable { public var value: String; public var label: String; public var counts: Bool }
    public struct Row: Equatable {
        public enum Kind: Equatable { case also, best, score, note }
        public var kind: Kind
        public var small: String
        public var text: String
        /// The black PR tag (a new best).
        public var tag: String?
        /// The score's band pill.
        public var band: String?
    }
    /// One row of what today moved: the bar is `base` of its width in the faint ink, then `ext`
    /// more in full ink (the part past the old best).
    public struct Moved: Equatable {
        public var name: String, sub: String
        public var base: Double, ext: Double
        public var delta: String?, up: Bool
        public var hasBar: Bool
    }
    public struct Dot: Equatable { public var letter: String; public var done: Bool; public var today: Bool }

    /// The rows and what today moved as the page shows them. The headline says "New best" once, so
    /// its row names the lift, with the estimated max and the gain its own line below would repeat.
    public var shown: (rows: [Row], moved: [Moved]) {
        // The score has its own place on Progress: the page keeps to what was done and any new best.
        var r = rows.filter { $0.kind != .score }, m = moved
        guard isBest else { return (r, m) }
        for i in r.indices where r[i].kind == .best {
            let parts = r[i].text.components(separatedBy: " \u{00B7} ")
            guard parts.count > 1 else { continue }
            r[i].small = parts.dropLast().joined(separator: " \u{00B7} "); r[i].text = parts.last!; r[i].tag = nil
            if let k = m.firstIndex(where: { $0.name == r[i].small && $0.up }) {
                r[i].text += " \u{00B7} " + m[k].sub; r[i].tag = m[k].delta
                m.remove(at: k)
            }
        }
        return (r, m)
    }

    /// "Session\ndone" or "New\nbest".
    public let headline: String
    public let isBest: Bool
    public let figs: [Fig]
    /// 0 the full 72 pt figures, 1 medium (56), 2 small (44): by how many characters they hold.
    public let figSize: Int
    /// The main session's line, when it has no figures.
    public let line: String?
    public let rows: [Row]
    public let moved: [Moved]
    public let week: [Dot]

    /// Nil when nothing was saved today.
    /// `charge`: the Charge going in, for a run with no score yet ("Charge going in 12. …").
    /// `saved`: the key of the session just saved, which the page is about; nil: the last one.
    public init?(day: AppDay, records: RecordBag, content: EngineContent, charge: Double? = nil, saved: String? = nil) {
        let t = day.today
        let all = records.keys(prefix: "training:").compactMap { records.object($0) }
        var today = all.filter { $0.string("date") == t }
        guard !today.isEmpty else { return nil }
        today.sort { a, b in
            let pa = a.string("slot") == "pm" ? 1 : 0, pb = b.string("slot") == "pm" ? 1 : 0
            if pa != pb { return pa < pb }
            return (a.number("timestamp") ?? 0) < (b.number("timestamp") ?? 0)
        }
        let latestTs = today.map { $0.number("timestamp") ?? 0 }.max() ?? 0
        let mine = saved.flatMap { records.object($0) }.flatMap { $0.string("date") == t ? $0 : nil }
        let main = mine ?? today.last { ($0.number("timestamp") ?? 0) == latestTs } ?? today[today.count - 1]
        let many = today.count > 1
        let u = Units(records)

        // The scores: each session's own (sessionPerformance), in the card's order per kind.
        let inp = Readings.inputs(day: day, records: records, content: content)
        let perf = Performance.session(t, inp, plan: Readings.planLookup(records))
        let firstLift = !all.contains { $0.string("type") == "strength" && ($0.string("date") ?? "") < t }
        var used = ["lift": 0, "run": 0]

        let mainFigs = Self.figs(main, units: u)
        figs = mainFigs
        let chars = mainFigs.reduce(0) { $0 + $1.value.count }
        figSize = chars > 10 ? 2 : chars > 7 ? 1 : 0
        line = mainFigs.isEmpty ? u.text(Self.line(main)) : nil

        var rows: [Row] = []
        var best = false
        for x in today {
            let type = x.string("type") ?? "strength"
            let kindWord = type == "strength" ? "Lift" : type == "run" ? "Run" : type == "cardio" ? CardioKind.of(x.string("machine")).label : "Mobility"
            if (x.number("timestamp") ?? -1) != (main.number("timestamp") ?? -2) {
                rows.append(Row(kind: .also, small: "Also today \u{00B7} \(kindWord)", text: u.text(Self.line(x))))
            }
            if let pr = Self.bestLift(x, all: all, body: BodyLoad(records, content)) {
                // The headline is this session's own best, not the morning's.
                if (x.number("timestamp") ?? -1) == (main.number("timestamp") ?? -2) { best = true }
                rows.append(Row(kind: .best, small: "New best", text: "\(pr.name) \u{00B7} " + (pr.weight > 0 ? "\(u.weight(pr.weight)) \u{00D7} \(JS.str(pr.reps))" : "\(JS.str(pr.reps)) reps"), tag: "PR"))
            }
            let label = "Score" + (many ? " \u{00B7} \(kindWord)" : "")
            guard type == "strength" || type == "run" else { continue }
            let k = type == "run" ? "run" : "lift"
            let mine = perf.filter { $0.kind == k }
            let i = used[k]!
            used[k] = i + 1
            if i < mine.count {
                let p = mine[i]
                let vs = (p.pct >= 0 ? "+" : "\u{2212}") + toFixed(abs(p.pct * 100), 1) + "% on " + (p.vsPlan ? "the plan" : "your trend")
                let tail = p.vsPlan ? "against the plan for now" : p.early ? "early: few sessions to compare" : ""
                let b = Band.of(Double(p.score), early: p.early || p.vsPlan, target: false)
                // The band pill ("Settling in") already says it is early: no second note in brackets.
                let note = tail.isEmpty || b != nil ? "" : " (\(tail))"
                rows.append(Row(kind: .score, small: label, text: "\(p.score) \u{00B7} \(vs)" + note, band: b?.label))
            } else {
                let note = type == "strength" ? (firstLift ? "" : "No score: log reps and weight on a planned lift.")
                    : charge.map { "Charge going in \(JS.str($0)). Runs get a score after a few more." } ?? ""
                if !note.isEmpty { rows.append(Row(kind: .note, small: label, text: note)) }
            }
        }
        self.rows = rows
        isBest = best
        headline = best ? "New\nbest" : "Session\ndone"
        moved = Self.moved(today: today, all: all, day: day, records: records, units: u, body: BodyLoad(records, content))

        let on = Set(all.compactMap { $0.string("date") }).union([t])
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        week = day.weekDates.enumerated().map { i, d in Dot(letter: letters[i], done: on.contains(d), today: d == t) }
    }

    /// The card's line for a session.
    static func line(_ x: JSONObject) -> String {
        switch x.string("type") ?? "strength" {
        case "strength":
            let sets = (x.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
            let d = x.number("durationMin") ?? 0
            return "\(JS.str(sets)) sets \u{00B7} \(groupedNumber(x.number("totalVolume") ?? 0)) kg moved" + (d != 0 ? " \u{00B7} \(JS.str(JS.round(d))) min" : "")
        case "run":
            let km = x.number("distanceKm").flatMap { $0 != 0 ? "\(JS.str(Double(toFixed($0, 2)) ?? $0)) km" : nil }
            let m = x.number("durationMin").flatMap { $0 != 0 ? "\(JS.str(JS.round($0))) min" : nil }
            return [km, m].compactMap { $0 }.joined(separator: " \u{00B7} ")
        case "cardio": return CardioLog.line(x)
        default:
            let n = x["stretches"]?.array?.count ?? 0
            let held = JS.round((x.number("totalHoldSeconds") ?? 0) / 60)
            return "\(n) movement\(n == 1 ? "" : "s")" + (held > 0 ? " \u{00B7} \(JS.str(held)) min held" : "")
        }
    }

    /// dFigs: the session in two or three big numbers.
    static func figs(_ x: JSONObject, units u: Units = .metric) -> [Fig] {
        var f: [Fig] = []
        switch x.string("type") ?? "strength" {
        case "strength":
            let sets = (x.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
            f.append(Fig(value: JS.str(sets), label: "Sets", counts: true))
            f.append(Fig(value: groupedNumber(u.lb ? JS.round(u.shownWeight(x.number("totalVolume") ?? 0)) : x.number("totalVolume") ?? 0), label: u.text("kg moved"), counts: true))
            if let m = x.number("durationMin"), m != 0 { f.append(Fig(value: JS.str(max(1, JS.round(m))), label: "min", counts: true)) }
        case "run":
            let km = x.number("distanceKm"), m = x.number("durationMin")
            if let km { f.append(Fig(value: u.mi ? u.distanceNumber(km) : JS.str(Double(toFixed(km, 2)) ?? km), label: u.d, counts: true)) }
            // Whole minutes as they are, seconds as a clock ("27:30").
            if let m, m != 0 {
                let whole = m == m.rounded()
                f.append(Fig(value: whole ? JS.str(m) : Dose.clock(minutes: m), label: "min", counts: whole))
            }
            if let km, let m, km >= 1, m > 0 {
                let sec = u.paceSeconds(perKm: JS.round(m / km * 60))
                f.append(Fig(value: "\(Whole.int(sec) / 60):" + String(format: "%02d", Whole.int(sec) % 60), label: u.mi ? "a mile" : "a km", counts: false))
            }
        case "cardio":
            f.append(Fig(value: JS.str(JS.round(x.number("durationMin") ?? 0)), label: "min", counts: true))
            if let l = x.number("level"), l > 0, let w = CardioKind.of(x.string("machine")).level { f.append(Fig(value: JS.str(l), label: w, counts: true)) }
            if let k = x.number("kcal"), k > 0 { f.append(Fig(value: JS.str(JS.round(k)), label: "kcal", counts: true)) }
        default:
            f.append(Fig(value: String(x["stretches"]?.array?.count ?? 0), label: "Movements", counts: true))
            let held = JS.round((x.number("totalHoldSeconds") ?? 0) / 60)
            if held > 0 { f.append(Fig(value: JS.str(held), label: "min held", counts: true)) }
        }
        return f
    }

    /// The sets of a lift as (reps, weight), reps over 0 and weight over 0.
    static func sets(_ e: JSONObject) -> [(reps: Double, weight: Double)] {
        let r = (e.numbers("repsPerSet").flatMap { $0.isEmpty ? nil : $0 }) ?? [e.number("reps") ?? 0]
        let w = (e.numbers("weightPerSet").flatMap { $0.isEmpty ? nil : $0 }) ?? [e.number("weight") ?? 0]
        return r.enumerated().map { i, reps in (reps, w[min(i, w.count - 1)]) }.filter { $0.reps > 0 && $0.weight > 0 }
    }
    /// The estimated max of a set without a logged reserve. Past ten reps the estimate is too loose to compare with (Mayhew 2008).
    static func e1(_ w: Double, _ reps: Double) -> Double? {
        guard reps >= 1, reps <= 10, w != 0 else { return nil }
        return reps <= 1 ? w : w * (1 + reps / 30)
    }
    /// Saved as planned with nothing typed: nobody said those reps were done.
    static func untouched(_ e: JSONObject) -> Bool { e.bool("repsPrefilled") == true && e.bool("weightTyped") != true }

    /// The bodyweight a lift moves on top of what you add: all of it on a pull-up, about two thirds on a push-up.
    struct BodyLoad {
        let content: EngineContent, line: BodyweightLine
        init(_ records: RecordBag, _ content: EngineContent) { self.content = content; line = Pillars.weighIns(records) }
        func factor(_ e: JSONObject) -> Double {
            if let f = content.library[e.string("exerciseId")]?.loadFactor, f != 0 { return f }
            return content.guess(e.string("name") ?? "").flatMap { content.library[$0.exerciseId]?.loadFactor } ?? 0
        }
        /// Kilos of you in each rep: 0 for a lift with no bodyweight in it, nil when it has some and there is no weigh-in.
        func kg(_ e: JSONObject, on date: String) -> Double? {
            let f = factor(e)
            return f == 0 ? 0 : line.on(date).map { $0 * f }
        }
    }

    /// What kind of best it is, for words that are true.
    public enum BestKind: Equatable {
        /// More weight than this lift has ever had on it.
        case heaviest
        /// Not the heaviest, but the best estimated one-rep max (ten reps or fewer).
        case estimatedMax
        /// A bodyweight lift: more reps in a set than ever.
        case mostReps
        /// "Heaviest yet", "Best estimated max", "Most reps".
        public var words: String { switch self { case .heaviest: return "Heaviest yet"; case .estimatedMax: return "Best estimated max"; case .mostReps: return "Most reps" } }
    }

    /// sessionBestLift: the lift that beat everything before it by the most, and how: heavier than
    /// ever, an estimated max over 1% up, or more bodyweight reps. A lift's first time never counts,
    /// nor do sets saved as planned; lifts measured in something other than kilograms are left out.
    /// `body` counts your bodyweight on the lifts that move it.
    static func bestLift(_ x: JSONObject, all: [JSONObject], body: BodyLoad? = nil) -> (name: String, weight: Double, reps: Double, kind: BestKind)? {
        guard x.string("type") == "strength", let exs = x.objects("exercises") else { return nil }
        func key(_ e: JSONObject) -> String? {
            let u = e.string("resultUnit") ?? "", n = (e.string("name") ?? "").trimmingCharacters(in: .whitespaces)
            return n.isEmpty || !(u.isEmpty || u == "kg") ? nil : n.lowercased()
        }
        func reps(_ e: JSONObject) -> [Double] { ((e.numbers("repsPerSet").flatMap { $0.isEmpty ? nil : $0 }) ?? [e.number("reps") ?? 0]).filter { $0 > 0 } }
        func est(_ e: JSONObject, _ st: (reps: Double, weight: Double), _ date: String) -> Double? {
            guard let b = body == nil ? 0 : body!.kg(e, on: date) else { return nil }
            return e1(st.weight + b, st.reps)
        }
        struct Prior { var est = 0.0, weight = 0.0, reps = 0.0 }
        var prior: [String: Prior] = [:]
        // What came before: this session's own time, so an older one opened again is judged as it was.
        let ts = x.number("timestamp")
        for s in all where s.string("type") == "strength" && s.number("timestamp") != ts {
            for e in s.objects("exercises") ?? [] {
                guard let k = key(e), !reps(e).isEmpty else { continue }
                var p = prior[k] ?? Prior()
                let ss = sets(e)
                for st in ss { p.weight = max(p.weight, st.weight); p.est = max(p.est, est(e, st, s.string("date") ?? "") ?? 0) }
                if ss.isEmpty {
                    p.reps = max(p.reps, reps(e).max()!)
                    for n in reps(e) { p.est = max(p.est, est(e, (n, 0), s.string("date") ?? "") ?? 0) }
                }
                prior[k] = p
            }
        }
        var top: (name: String, weight: Double, reps: Double, kind: BestKind, gain: Double)? = nil
        func offer(_ e: JSONObject, _ st: (reps: Double, weight: Double), _ kind: BestKind, _ gain: Double) {
            if top == nil || gain > top!.gain { top = (e.string("name")!.trimmingCharacters(in: .whitespaces), st.weight, st.reps, kind, gain) }
        }
        let date = x.string("date") ?? ""
        for e in exs {
            guard let k = key(e), let p = prior[k], !untouched(e) else { continue }
            let ss = sets(e)
            if ss.isEmpty {
                if p.reps > 0, let n = reps(e).max(), n > p.reps { offer(e, (n, 0), .mostReps, (1 + n / 30) / (1 + p.reps / 30)) }
                continue
            }
            let heavy = ss.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }!
            let best = ss.compactMap { st in est(e, st, date).map { (st, $0) } }.max { $0.1 < $1.1 }
            let up = p.est > 0 ? (best?.1 ?? 0) / p.est : 0
            if p.weight > 0, heavy.weight > p.weight { offer(e, heavy, .heaviest, max(up, heavy.weight / p.weight)) }
            else if let b = best, up > 1.01 { offer(e, b.0, .estimatedMax, up) }
        }
        return top.map { ($0.name, $0.weight, $0.reps, $0.kind) }
    }

    /// bestSetE1: the best estimated max of a lift's sets of ten or fewer, on top of `body` kg of you (not prefilled reps).
    static func bestSetE1(_ ex: JSONObject, body: Double = 0) -> Double? {
        if untouched(ex) { return nil }
        if body == 0 { return sets(ex).compactMap { e1($0.weight, $0.reps) }.max() }
        let r = (ex.numbers("repsPerSet").flatMap { $0.isEmpty ? nil : $0 }) ?? [ex.number("reps") ?? 0]
        let w = (ex.numbers("weightPerSet").flatMap { $0.isEmpty ? nil : $0 }) ?? [ex.number("weight") ?? 0]
        return r.enumerated().compactMap { i, n in e1(body + w[min(i, w.count - 1)], n) }.max()
    }

    /// What today moved: up to four lifts (the biggest gain on the old best first), then runs.
    /// A lift with nothing in the last eight weeks to compare is left out, as the page hides it.
    static func moved(today: [JSONObject], all: [JSONObject], day: AppDay, records: RecordBag, units u: Units = .metric, body: BodyLoad? = nil) -> [Moved] {
        let t = day.today, from = Day.shift(t, -56)
        func key(_ n: String) -> String { n.trimmingCharacters(in: .whitespaces).lowercased() }
        // liftSeries over the sessions before today: one point a day, the day's best.
        var before: [String: [(date: String, e: Double)]] = [:]
        for sn in all where sn.string("type") == "strength" && (sn.string("date") ?? "") < t {
            let d = sn.string("date") ?? ""
            for ex in sn.objects("exercises") ?? [] {
                guard let you = body == nil ? 0 : body!.kg(ex, on: d), let b = bestSetE1(ex, body: you) else { continue }
                before[key(ex.string("name") ?? ""), default: []].append((d, b))
            }
        }
        let goals: [(lift: String, label: String, kg: Double)] = {
            let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= t }.sorted()
            let list = dates.last.flatMap { records.object("goals:\($0)")?.objects("list") } ?? []
            return list.compactMap { g in
                guard let ex = g.string("targetExercise"), let kg = g.number("targetWeight"), kg != 0 else { return nil }
                var name = ex
                if let r = name.range(of: "^(barbell|back|dumbbell)\\s+", options: [.regularExpression, .caseInsensitive]) { name.removeSubrange(r) }
                return (ex, name.prefix(1).uppercased() + name.dropFirst() + " " + (u.lb ? u.weightNumber(kg) : JS.str(kg)), kg)
            }
        }()
        struct Item { var key: String; var name: String; var you: Double; var e: Double; var ref: Double?; var goal: (label: String, left: Double)? }
        var items: [Item] = []
        for x in today where x.string("type") == "strength" {
            for ex in x.objects("exercises") ?? [] {
                // A lift that moves your bodyweight needs a weigh-in to say anything.
                guard let you = body == nil ? 0 : body!.kg(ex, on: t), let b = bestSetE1(ex, body: you) else { continue }
                let nm = ex.string("name") ?? "", k = key(nm)
                if items.contains(where: { $0.key == k }) { continue }
                let prev = (before[k] ?? []).filter { $0.date > from }
                let ref = prev.isEmpty ? nil : prev.map(\.e).max()
                // The goal's own lift, by name ("Squat" and "Back Squat" are one; a Goblet Squat is not).
                func plain(_ n: String) -> String { n.replacingOccurrences(of: "^(barbell|back)\\s+", with: "", options: .regularExpression) }
                let g = goals.first { key($0.lift) == k } ?? goals.first { plain(key($0.lift)) == plain(k) }
                items.append(Item(key: k, name: nm, you: you, e: b, ref: ref, goal: g.map { ($0.label, $0.kg + you - max(b, ref ?? 0)) }))
            }
        }
        func r1(_ v: Double) -> Double { JS.round(v * 2) / 2 }
        let sorted = items.enumerated().sorted { a, b in
            let da = a.element.ref.map { a.element.e - $0 } ?? -99, db = b.element.ref.map { b.element.e - $0 } ?? -99
            return da != db ? da > db : a.offset < b.offset
        }.map(\.element).prefix(4)
        var out: [Moved] = []
        for it in sorted where it.ref != nil {
            let ref = it.ref!
            let hi = max(it.e, ref)
            let base = min(it.e, ref) / hi, ext = it.e > ref ? (it.e - ref) / hi : 0
            let delta = it.e > ref ? "+\(JS.str(r1(it.e - ref))) kg" : "held \(JS.str(JS.round(100 * it.e / ref)))%"
            var sub = "\(JS.str(r1(it.e))) kg est. max\(it.you > 0 ? " with you" : "")"
            if let g = it.goal, g.left > 0 { sub += " \u{00B7} \(JS.str(r1(g.left))) kg to \(g.label)" }
            out.append(Moved(name: it.name, sub: u.text(sub), base: base, ext: ext, delta: u.text(delta), up: it.e > ref, hasBar: true))
        }
        // Minutes a km, or a mile.
        let per = u.mi ? Units.kmPerMi : 1, perWord = u.mi ? "a mile" : "a km"
        for x in today where x.string("type") == "run" {
            guard let km = x.number("distanceKm"), let m = x.number("durationMin"), km >= 1, m > 0 else { continue }
            let pace = m / km * per
            let usual = all.filter { sn in
                let d = sn.string("date") ?? ""
                // The same kind of run: a tempo is always faster than your easy runs.
                return sn.string("type") == "run" && sn.string("runType") ?? "" == x.string("runType") ?? "" && d < t && d >= Day.shift(t, -60) && (sn.number("distanceKm") ?? 0) >= 3 && (sn.number("durationMin") ?? 0) > 0
            }.map { $0.number("durationMin")! / $0.number("distanceKm")! * per }.sorted()
            let u: Double? = usual.count >= 3 ? (usual.count % 2 == 1 ? usual[usual.count / 2] : (usual[usual.count / 2 - 1] + usual[usual.count / 2]) / 2) : nil
            func pf(_ v: Double) -> String { let s = Whole.int(JS.round(v * 60)); return "\(s / 60):" + String(format: "%02d", s % 60) }
            let diff = u.map { JS.round(($0 - pace) * 60) }
            let delta: String? = diff.map { $0 >= 3 ? "\(JS.str($0)) s faster" : $0 <= -3 ? "\(JS.str(-$0)) s slower" : "usual" }
            out.append(Moved(name: "Run pace", sub: "\(pf(pace)) \(perWord)" + (u.map { " \u{00B7} usual \(pf($0))" } ?? ""), base: 0, ext: 0,
                             delta: delta, up: (diff ?? 0) >= 3, hasBar: false))
        }
        return out
    }
}
