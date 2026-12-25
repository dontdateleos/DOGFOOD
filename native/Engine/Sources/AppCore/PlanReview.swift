import Foundation
import Engine
import StoreCore

/* WHAT THE WEEK HELD AGAINST WHAT WAS PLANNED, for the coach's summary: the last four weeks, each
   planned session as done, late, missed, today or ahead (WeekCount pairs them, as Train does), and
   lift by lift what was asked and what was logged. The planned side is the calendar as it stands,
   with any change made in the app. */
public enum PlanReview {
    static let weeks = 4
    static let note = "The last \(weeks) weeks, newest first, week by week (Monday to Sunday). status: done, late (done on a later day of the same week, see done_on), missed, today (planned, not logged yet), ahead. asked is the calendar as it stands, with changes made in the app; coach_plan is true when the session came from your plan. A lift with no did was not logged; added lifts were logged and not planned; extra_sessions answered nothing planned. A null in reps is a set logged without a number, and kg is the heaviest load."

    public static func export(day: AppDay, records: RecordBag, content: EngineContent) -> JSONValue {
        let t = day.today, this = Day.weekStart(t)
        var out: [JSONValue] = []
        for i in 0..<weeks {
            let start = Day.shift(this, -7 * i)
            let w = WeekCount((0..<7).map { Day.shift(start, $0) }, today: t, records: records)
            guard !w.planned.isEmpty || !w.logged.isEmpty else { continue }
            let logged = Dictionary(w.logged.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
            let rows: [JSONValue] = w.planned.map { p in
                let by = p.by.flatMap { logged[$0] }
                let on = by.map { WeekCount.date($0) }
                let status = p.answered ? ((on ?? p.date) > p.date ? "late" : "done") : p.date < t ? "missed" : p.date == t ? "today" : "ahead"
                let d = p.block.object("details")
                var o = JSONObject([("date", .string(p.date)), ("name", .string(SessionPlan.title(p.block))), ("kind", .string(p.kind)), ("status", .string(status)),
                                    ("coach_plan", .bool(d?.string("planSessionId") != nil))])
                if let on, on != p.date { o["done_on"] = .string(on) }
                if p.kind == "strength" {
                    let l = lifts(d?.objects("exercises") ?? [], by.map { $0.sn.objects("exercises") ?? [] }, content)
                    if !l.planned.isEmpty { o["lifts"] = .array(l.planned) }
                    if !l.added.isEmpty { o["added"] = .array(l.added) }
                } else if let d {
                    let asked = amount(d), did = by.map { amount($0.sn) }
                    if let asked { o["asked"] = asked }
                    if let did, let did { o["did"] = did }
                }
                return .object(o)
            }
            let used = Set(w.planned.compactMap(\.by))
            let extra: [JSONValue] = w.logged.filter { !used.contains($0.key) }.map {
                .object(JSONObject([("date", .string(WeekCount.date($0))), ("name", .string(TrackHistory.row($0.sn).name)), ("kind", .string(WeekCount.kind($0.sn)))]))
            }
            out.append(.object(JSONObject([("week_start", .string(start)), ("planned", .number(w.planned.count)), ("done", .number(w.done)), ("missed", .number(w.missed)),
                                           ("sessions", .array(rows)), ("extra_sessions", .array(extra))])))
        }
        return .object(JSONObject([("note", .string(note)), ("weeks", .array(out))]))
    }

    /// Each planned lift with what was logged for it, and the logged lifts nobody planned.
    /// `log` nil: nothing was logged for the session, so only what was asked.
    static func lifts(_ plan: [JSONObject], _ log: [JSONObject]?, _ content: EngineContent) -> (planned: [JSONValue], added: [JSONValue]) {
        func id(_ x: JSONObject) -> String {
            let n = x.string("name") ?? ""
            return x.string("exerciseId") ?? content.guess(n)?.exerciseId ?? n.lowercased()
        }
        var left = log ?? []
        let planned: [JSONValue] = plan.map { x in
            var asked = JSONObject([("sets", .number(x.number("sets") ?? 0))])
            if let r = x.number("repLow") { asked["rep_low"] = .number(r) }
            if let r = x.number("repHigh") { asked["rep_high"] = .number(r) }
            if let k = x.number("coachKg") { asked["kg"] = .number(k) }
            var o = JSONObject([("name", .string(x.string("name") ?? "")), ("asked", .object(asked))])
            if let i = left.firstIndex(where: { id($0) == id(x) }) { o["did"] = did(left.remove(at: i)) }
            return .object(o)
        }
        return (planned, left.map { .object(JSONObject([("name", .string($0.string("name") ?? "")), ("did", did($0))])) })
    }

    static func did(_ x: JSONObject) -> JSONValue {
        let reps = x.numbers("repsPerSet") ?? []
        var o = JSONObject([("sets", .number(reps.isEmpty ? x.number("sets") ?? 0 : Double(reps.count)))])
        if !reps.isEmpty { o["reps"] = .array(reps.map { $0 == 0 ? .null : .number($0) }) }
        if let k = ((x.numbers("weightPerSet") ?? []) + [x.number("weight") ?? 0]).max(), k > 0 { o["kg"] = .number(k) }
        return .object(o)
    }

    /// A run's, a machine's or a mobility session's distance and time; nil when neither is known.
    static func amount(_ x: JSONObject) -> JSONValue? {
        var o = JSONObject()
        if let k = x.number("distanceKm"), k > 0 { o["distance_km"] = .number(k) }
        if let m = x.number("durationMin"), m > 0 { o["duration_min"] = .number(m) }
        return o.isEmpty ? nil : .object(o)
    }
}
