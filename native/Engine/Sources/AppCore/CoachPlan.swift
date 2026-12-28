import Foundation
import Engine
import StoreCore

/* A COACH'S PLAN ON THE CALENDAR (2026-12-26): what Accept writes, what is said before it, one
   session changed on its own, and what the app shows of it afterwards.

   - A plan is its weeks: from today to its last Sunday the app's own sessions make way for it.
     Matches and days you locked stay. (Before, only the days the plan named were cleared, so the
     app's other sessions stayed among the coach's.)
   - A revision of the plan you are on touches only the sessions it changes. One you moved stays
     where you put it; one already done is not set again.
   - Every session carries the plan's name, first Monday and length, so Plan shows that block. */
extension PersonalSync {
    // MARK: what a planned session says

    /// The coach's name for a planned session ("Lower A"), nil for the app's own.
    static func name(_ d: JSONObject) -> String? {
        guard d.string("planSessionId") != nil, let n = d.string("planName")?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty else { return nil }
        return String(n.prefix(60))
    }

    /// What the coach asked for beside sets, reps and weight: "RPE 8, rest 2 min, tempo 3010. Elbows in."
    public static func says(_ e: JSONObject) -> String? {
        guard e.string("planExerciseId") != nil else { return nil }
        var out: [String] = []
        if let x = e.number("coachRpe"), x > 0 { out.append("RPE \(JS.str(x))") }
        else if let x = e.number("coachRir") { out.append("\(JS.str(x)) rep\(x == 1 ? "" : "s") in reserve") }
        if let x = e.number("restSec"), x > 0 {
            out.append("rest " + (x >= 60 && x.truncatingRemainder(dividingBy: 30) == 0 ? "\(JS.str(x / 60)) min" : "\(JS.str(x)) s"))
        }
        if let x = e.string("tempo"), !x.isEmpty { out.append("tempo \(x)") }
        var s = out.joined(separator: ", ")
        if let n = e.string("coachNote")?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { s += (s.isEmpty ? "" : ". ") + n }
        return s.isEmpty ? nil : s
    }

    /// Where the weight came from, then what the coach asked for: a row's line on Train.
    static func why(_ line: String?, _ e: JSONObject) -> String? {
        let c = says(e).map { (line?.hasPrefix("Your coach") == true ? "" : "Your coach: ") + $0 + ($0.last.map { ".!?".contains($0) } == true ? "" : ".") }
        let all = [line, c].compactMap { $0 }
        return all.isEmpty ? nil : all.joined(separator: " ")
    }

    /// The coach's words for the whole session.
    static func note(_ b: JSONObject) -> String {
        guard let d = b.object("details"), d.string("planSessionId") != nil else { return "" }
        return String((d.string("notes") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
    }

    /// A session's kind of day, which the app counts by: the coach's tag, else read from its name.
    static func tag(_ s: JSONObject) -> String {
        let known = ["full_body", "upper", "lower", "push", "pull", "legs", "metcon"]
        let own = (s.string("tag") ?? "").lowercased().trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "[ -]", with: "_", options: .regularExpression)
        if known.contains(own) { return own }
        for t in [own, (s.string("name") ?? "").lowercased()] {
            if t.contains("full") { return "full_body" }
            for k in ["upper", "lower", "push", "pull", "leg"] where t.contains(k) { return k == "leg" ? "legs" : k }
        }
        return ""
    }

    // MARK: the plan's block

    public struct Block: Equatable {
        public var title: String, start: String, weeks: Int
        /// The weeks the coach made easy, from 1.
        public var easy: Set<Int>
        /// This week's theme, or the plan's goal.
        public var focus: String
        public func week(_ date: String) -> Int { Day.between(start, Day.weekStart(date)) / 7 + 1 }
    }

    /// The coach's block a day is in, read from the sessions on the calendar (nil: the app's own block).
    /// `after`: the first one to start after that week.
    static func block(_ records: RecordBag, on date: String, after: Bool = false) -> Block? {
        let ws = Day.weekStart(date)
        var best: Block? = nil, themes: [Int: String] = [:], goal = ""
        for k in records.keys(prefix: "weekplan:") {
            guard let d = records.object(k)?.object("details"), let start = d.string("planStart"), Day.isValid(start), let n = d.number("planWeeks") else { continue }
            let weeks = Whole.int(n, 1...maxWeeks), end = Day.shift(start, weeks * 7)
            guard after ? start > ws : (start <= ws && ws < end) else { continue }
            if let b = best, after ? start > b.start : start < b.start { continue }
            if best?.start != start { best = Block(title: d.string("planTitle") ?? "", start: start, weeks: weeks, easy: [], focus: ""); themes = [:] }
            goal = d.string("planGoal") ?? ""
            if let w = d.number("planWeek"), let t = d.string("planTheme"), !t.isEmpty { themes[Whole.int(w, 1...maxWeeks)] = t }
        }
        guard var b = best else { return nil }
        if b.title.isEmpty { b.title = "Your coach\u{2019}s plan" }
        b.easy = Set(themes.filter { t in ["deload", "easy", "recovery week", "taper"].contains { t.value.lowercased().contains($0) } }.keys)
        let theme = themes[after ? 1 : b.week(date)] ?? ""
        b.focus = [theme, goal].first { !$0.isEmpty } ?? ""
        return b
    }

    // MARK: Accept

    public struct Accepted {
        public var writes: [(key: String, value: JSONValue?)]
        public var applied: Int, skipped: Int
        /// Sessions left where they were, and the app's own that made way.
        public var kept = 0, replaced = 0
    }

    /// The plan's facts its sessions carry.
    static func stamp(_ b: JSONValue, plan: JSONObject, week: Int) -> JSONValue {
        guard var o = b.object, var d = o.object("details") else { return b }
        let block = plan.object("block")
        let ws = block?.objects("weeks") ?? []
        let last = max(ws.compactMap { $0.number("week_number") }.max() ?? 1, block?.number("length_weeks") ?? 1)
        func short(_ s: String?) -> String { String((s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)) }
        d["planStart"] = .string(first(plan) ?? "")
        d["planWeeks"] = .number(Double(Whole.int(last, 1...maxWeeks)))
        d["planWeek"] = .number(Double(week))
        d["planTitle"] = .string(String(short(plan.string("title") ?? block?.string("name")).prefix(60)))
        for (k, v) in [("planGoal", short(plan.string("goal"))), ("planTheme", short(ws.first { Whole.int($0.number("week_number") ?? 1, 1...maxWeeks) == week }?.string("theme")))] where !v.isEmpty { d[k] = .string(v) }
        o["details"] = .object(d)
        return .object(o)
    }

    /// The Monday of the plan's first week: its start_date's, else the earliest dated session's.
    static func first(_ plan: JSONObject) -> String? {
        if let s = plan.string("start_date"), Day.isValid(s) { return Day.weekStart(s) }
        return flatten(plan, today: "2000-01-03").compactMap { r in r.session.string("scheduled_date").map { Day.shift(Day.weekStart($0), -(r.week - 1) * 7) } }.min()
    }

    /// A session as the coach wrote it, by its id, for telling a changed one from the same.
    private static func texts(_ rows: [Placed]) -> [String: String] {
        Dictionary(rows.map { ($0.session.string("id") ?? "", $0.date + sorted(.object($0.session))) }, uniquingKeysWith: { a, _ in a })
    }

    static func stays(_ b: JSONObject) -> Bool { b.string("type") == "sport" || PlanKeep.locked(b) }

    /// accept(plan): the plan's weeks from today on become the plan's (see the top of the file).
    public static func accept(_ sent: JSONObject, previous: JSONObject?, day: AppDay, records: RecordBag, content: EngineContent) -> Accepted {
        let t = day.today
        var plan = sent
        if first(plan) == nil { plan["start_date"] = .string(Day.weekStart(t)) }
        let rows = flatten(plan, today: t).enumerated().sorted { $0.element.date != $1.element.date ? $0.element.date < $1.element.date : $0.offset < $1.offset }.map(\.element)
        let same = previous?.string("id") != nil && previous?.string("id") == plan.string("id")
        let was = same ? texts(flatten(previous!, today: t)) : [:]
        // Where each of the coach's sessions is now.
        var at: [String: String] = [:]
        for k in records.keys(prefix: "weekplan:") { if let id = records.object(k)?.object("details")?.string("planSessionId") { at[id] = k } }
        func date(_ key: String) -> String { String(key.split(separator: ":")[1]) }
        let trained = records.keys(prefix: "training:\(t)").contains { records.object($0).map { !isCardio($0) } ?? true }
        let from = first(plan)!
        let weeks = max(rows.map(\.week).max() ?? 1, Whole.int(plan.object("block")?.number("length_weeks") ?? 1, 1...maxWeeks))
        let until = max(Day.shift(from, weeks * 7 - 1), rows.map(\.date).max() ?? from)

        var out = Accepted(writes: [], applied: 0, skipped: 0)
        var gone: [String] = [], held = Set<String>(), done = Set<String>()
        let ids = Set(rows.compactMap { $0.session.string("id") })
        let now = texts(rows)
        for k in records.keys(prefix: "weekplan:") {
            guard let b = records.object(k), k.split(separator: ":").count == 3 else { continue }
            let d = date(k), id = b.object("details")?.string("planSessionId")
            if d < t || (d == t && trained) { if let id { done.insert(id) }; continue }
            if let id, ids.contains(id), was[id] != nil, was[id] == now[id], at[id] == k { held.insert(id); out.kept += 1; continue }
            if id == nil {
                guard d >= from, d <= until, !stays(b) else { continue }
                out.replaced += 1
            }
            gone.append(k)
        }
        // The slots still taken: what stayed.
        let left = Set(gone)
        var seat = Set(records.keys(prefix: "weekplan:").filter { !left.contains($0) && records[$0] != nil })
        var set: [(String, JSONValue)] = [], busy = Set<String>()
        for r in rows {
            let id = r.session.string("id") ?? ""
            if held.contains(id) { continue }
            if r.date < t || (r.date == t && trained) || done.contains(id) { out.skipped += 1; continue }
            guard let b = toBlock(r.session, content: content) else { out.skipped += 1; continue }
            let want = r.session.string("slot") == "pm" ? ["pm", "am"] : ["am", "pm"]
            guard let slot = want.first(where: { !seat.contains("weekplan:\(r.date):\($0)") }) else { out.skipped += 1; continue }
            let key = "weekplan:\(r.date):\(slot)"
            seat.insert(key); busy.insert(r.date); out.applied += 1
            set.append((key, stamp(b, plan: plan, week: r.week)))
        }
        let filled = Set(set.map(\.0))
        var writes: [RecordWrite] = gone.filter { !filled.contains($0) }.sorted().map { ($0, nil) } + set.map { ($0.0, $0.1) }
        // A day marked not training that the coach now trains is a training day.
        for d in busy.sorted() where records["dayoff:\(d)"] != nil { writes.append(("dayoff:\(d)", nil)) }
        out.writes = mirrored(writes, records)
        if !out.writes.isEmpty, let e = EaseOff.replanned(records) { out.writes.append((key: e.key, value: e.value)) }
        return out
    }

    /// The writes, and the planned_session mirror of every day they touch.
    static func mirrored(_ w: [RecordWrite], _ records: RecordBag) -> [(key: String, value: JSONValue?)] {
        var out: [(key: String, value: JSONValue?)] = w.map { ($0.key, $0.value) }
        for d in Set(w.filter { $0.key.hasPrefix("weekplan:") }.map { String($0.key.split(separator: ":")[1]) }).sorted() {
            let m = LogSheet.mirror(d, records: records, after: w)
            if m.value != nil || records[m.key] != nil { out.append((m.key, m.value)) }
        }
        return out
    }

    // MARK: what is said before Accept

    static func shortDay(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        return "\(ProgramSetup.weekdays[Day.weekdayMon0(d)]) \(p.last ?? 0)"
    }
    static func label(_ s: JSONObject) -> String {
        let n = (s.string("name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "Session" : String(n.prefix(60))
    }

    /// What Accept would do, the main thing first: the sessions a revision changes, or a new plan's
    /// length and its next week, and how many of the app's own make way.
    public static func preview(_ plan: JSONObject, previous: JSONObject?, day: AppDay, records: RecordBag, content: EngineContent) -> [String] {
        let t = day.today, a = accept(plan, previous: previous, day: day, records: records, content: content)
        let rows = flatten(plan, today: t)
        var out: [String] = []
        if let prev = previous, prev.string("id") == plan.string("id") {
            let old = flatten(prev, today: t), was = texts(old), now = texts(rows)
            for r in rows where r.date >= t {
                let id = r.session.string("id") ?? ""
                if was[id] == nil { out.append("New: \(label(r.session)), \(shortDay(r.date))") }
                else if was[id] != now[id] {
                    let from = old.first { $0.session.string("id") == id }?.date
                    out.append(from != nil && from != r.date ? "Moved: \(label(r.session)), \(shortDay(from!)) to \(shortDay(r.date))" : "Changed: \(label(r.session)), \(shortDay(r.date))")
                }
            }
            for r in old where r.date >= t && now[r.session.string("id") ?? ""] == nil { out.append("Taken out: \(label(r.session)), \(shortDay(r.date))") }
            if out.isEmpty { out.append("Nothing ahead changes.") }
            else if a.kept > 0 { out.append("The other \(a.kept) stay\(a.kept == 1 ? "s" : "") as \(a.kept == 1 ? "it is" : "they are").") }
        } else {
            let n = Set(rows.map(\.week)).count
            out.append("\(n) week\(n == 1 ? "" : "s"), \(a.applied) session\(a.applied == 1 ? "" : "s") from \(rows.map(\.date).filter { $0 >= t }.min().map(shortDay) ?? "today")")
            let ahead = rows.filter { $0.date >= t }
            if let w = ahead.map(\.week).min() {
                for r in ahead where r.week == w { out.append("\(shortDay(r.date)): \(label(r.session))") }
            }
        }
        if a.replaced > 0 { out.append("In place of \(a.replaced) session\(a.replaced == 1 ? "" : "s") the app planned.") }
        return out
    }

    // MARK: one session

    /// The session a change is about, checked as a plan's sessions are: nil when it can be used.
    static func sessionFault(_ s: JSONObject?, date: String) -> String? {
        guard var s else { return "Needs a session" }
        s["scheduled_date"] = .string(date)
        let p = JSONObject([("schema_version", .number(1)), ("id", .string("00000000-0000-4000-8000-000000000000")), ("updated_at", .string("2026-01-01")),
                            ("block", .object(JSONObject([("weeks", .array([.object(JSONObject([("sessions", .array([.object(s)]))]))]))])))])
        if let bad = validate(.object(p)) { return bad }
        return ["training", "mobility", "run"].contains(s.string("kind") ?? "") ? nil : "A session is training, mobility or run"
    }

    /// A workout change: one session set, changed or taken out, and nothing else touched. It goes over the
    /// coach's session with its id, else the one of its kind that day, else a free place that day.
    static func change(_ pl: JSONObject, day today: String, records: RecordBag, content: EngineContent) -> (lines: [String], writes: [RecordWrite], bad: String?) {
        guard let date = pl.string("date"), Day.isValid(date) else { return ([], [], "Needs a date") }
        if date < today { return ([], [], "That day has gone") }
        let keys = records.keys(prefix: "weekplan:").filter { ($0.split(separator: ":").dropFirst().first.map(String.init) ?? "") >= today }
        func find(_ id: String?) -> String? { id.flatMap { id in keys.first { records.object($0)?.object("details")?.string("planSessionId") == id } } }
        let here = ["am", "pm"].map { "weekplan:\(date):\($0)" }.filter { records[$0] != nil }
        func answered(_ k: String) -> Bool {
            let p = k.split(separator: ":").map(String.init)
            return WeekCount([p[1]], today: today, records: records).planned.first { $0.slot == p[2] }?.answered == true
        }
        func title(_ k: String) -> String { records.object(k).map(SessionPlan.title) ?? "Session" }
        if pl.bool("remove") == true {
            let byId = find(pl.string("session_id"))
            guard let k = byId ?? (pl.string("session_id") == nil && here.count == 1 ? here[0] : nil) else { return ([], [], here.count > 1 ? "Two sessions that day: it needs the session\u{2019}s id" : "Nothing planned to take out") }
            if answered(k) { return ([], [], "That session is already done") }
            return (["\u{2212} \(title(k)), \(shortDay(String(k.split(separator: ":")[1])))"], mirrored([(k, nil)], records).map { ($0.key, $0.value) }, nil)
        }
        let s = pl.object("session")
        if let bad = sessionFault(s, date: date) { return ([], [], bad) }
        guard let s, let b0 = toBlock(s, content: content), var b = b0.object else { return ([], [], "Needs a session") }
        let kind = SessionPlan.kind(b)
        let own = find(s.string("id"))
        let old = own ?? here.first { k in records.object(k).map { SessionPlan.kind($0) == kind && !stays($0) } ?? false }
        if let old, answered(old) { return ([], [], "That session is already done") }
        let want = s.string("slot") == "pm" ? ["pm", "am"] : ["am", "pm"]
        let to: String
        if let old, old.hasPrefix("weekplan:\(date):") { to = old }
        else if let free = want.first(where: { records["weekplan:\(date):\($0)"] == nil }) { to = "weekplan:\(date):\(free)" }
        else { return ([], [], "That day already has two sessions") }
        // It stays part of the plan it is in.
        if let was = old.flatMap({ records.object($0)?.object("details") }), var d = b.object("details") {
            for k in ["planStart", "planWeeks", "planWeek", "planTitle", "planGoal", "planTheme"] { if let v = was[k] { d[k] = v } }
            b["details"] = .object(d)
        }
        var w: [RecordWrite] = [(to, .object(b))]
        if let old, old != to { w.append((old, nil)) }
        if records["dayoff:\(date)"] != nil { w.append(("dayoff:\(date)", nil)) }
        var lines = [old == nil ? "+ \(label(s)), \(shortDay(date))" : "\(title(old!)) \u{2192} \(label(s)), \(shortDay(date))"]
        lines += TrainWeek.Session.lines(planned: b, Units(records)).map { $0.dose.isEmpty ? $0.name : "\($0.name) \u{00B7} \($0.dose)" }
        return (lines, mirrored(w, records).map { ($0.key, $0.value) }, nil)
    }

    /// The accepted plan with one session changed, so the coach's next whole plan is compared with
    /// what you are really on.
    public static func patched(_ plan: JSONObject?, with pl: JSONObject) -> JSONObject? {
        guard var p = plan, var block = p.object("block"), let weeks = block.objects("weeks") else { return plan }
        var s = pl.object("session")
        if let d = pl.string("date") { s?["scheduled_date"] = .string(d) }
        guard let id = s?.string("id") ?? pl.string("session_id") else { return plan }
        block["weeks"] = .array(weeks.map { w in
            var w = w
            w["sessions"] = .array((w.objects("sessions") ?? []).compactMap { x in x.string("id") != id ? .object(x) : s.map { .object($0) } })
            return .object(w)
        })
        p["block"] = .object(block)
        return p
    }
}
