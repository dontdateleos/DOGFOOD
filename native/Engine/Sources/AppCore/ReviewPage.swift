import Foundation
import Engine

/* Week in review (#s2review): one page for the week. What you did against the plan, your bests,
   and what next week is for. The week is this one on Sunday, otherwise the one before. Planned
   sessions are matched to logged ones by WeekCount, as Train and Plan count them. Opened from dogfood://review (the Sunday reminder). */
public struct ReviewPage: Equatable {
    public struct Best: Equatable { public var name: String, weight: String, kind: String }
    public struct Next: Equatable { public var label: String, title: String, sub: String, planned: Int }

    static let rank = ["weight": 3, "reps": 2, "e1rm": 1]
    static let kindWord = ["weight": "heaviest", "reps": "most reps", "e1rm": "best est. max"]
    static let head = ["all": ("All done", "Every planned session. Brilliant."), "most": ("Most of it done", "A fresh week is ahead."),
                       "some": ("Some of it done", "A fresh week is ahead."), "none": ("A week off", "A fresh week is ahead."),
                       "nearly": ("Nearly there", ""), "ahead": ("Still to come", ""), "free": ("Your own way", "No plan, still moving."),
                       "quiet": ("A quiet week", "Rest counts too.")]

    public var start: String, end: String
    public var planned = 0, done = 0, missed = 0, sessions = 0
    /// Today's sessions not done yet (Sunday's own review), done ones off the plan, and what only the watch has.
    public var toCome = 0, extra = 0, outside = 0
    public var km = 0.0, tonnes = 0.0
    /// kg or lb, km or miles (settings:units).
    public var units: Units = .metric
    public var bests: [Best] = []
    public var bestCount = 0
    public var first = false
    public var allDone = false
    /// all, most, some, none, nearly, ahead, free or quiet.
    public var band = "quiet"
    public var next: Next?

    /// reviewWeek: this week on Sunday, otherwise the one before.
    public static func dates(today: String) -> [String] {
        let ws = Day.weekStart(today)
        let cw = (0..<7).map { Day.shift(ws, $0) }
        return cw[6] == today ? cw : cw.map { Day.shift($0, -7) }
    }

    public init(day: AppDay, records: RecordBag, content: EngineContent, dates: [String]? = nil) {
        let dates = dates ?? Self.dates(today: day.today)
        start = dates[0]; end = dates[6]
        units = Units(records)
        let inWeek = Set(dates)
        let all = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") != "" }
        let wk = all.filter { inWeek.contains($0.string("date")!) }
        let count = WeekCount(dates, today: day.today, records: records)
        planned = count.planned.count; done = count.done; missed = count.missed; toCome = count.toCome
        extra = count.extra; outside = count.outside
        var kmSum = 0.0, kg = 0.0
        for x in wk {
            if x.string("type") == "run" { kmSum += x["distanceKm"]?.lenientNumber ?? 0 }
            if x.string("type") == "strength" { kg += x["totalVolume"]?.lenientNumber ?? 0 }
        }
        sessions = count.sessions
        km = JS.round(kmSum * 10) / 10
        tonnes = JS.round(kg / 100) / 10
        var best: [String: TrackHistory.PR] = [:], order: [String] = []
        for p in TrackHistory.prEvents(all, records: records, content: content) where inWeek.contains(p.date) {
            let k = p.name.trimmingCharacters(in: .whitespaces).lowercased()
            if let b = best[k] {
                if Self.rank[p.kind]! > Self.rank[b.kind]! || (Self.rank[p.kind] == Self.rank[b.kind] && p.e > b.e) { best[k] = p }
            } else { best[k] = p; order.append(k) }
        }
        let prs = order.map { best[$0]! }.enumerated().sorted { a, b in
            let ra = Self.rank[a.element.kind]!, rb = Self.rank[b.element.kind]!
            if ra != rb { return ra > rb }
            if a.element.w != b.element.w { return a.element.w > b.element.w }
            return a.offset < b.offset
        }.map(\.element)
        bestCount = prs.count
        bests = prs.prefix(3).map { Best(name: $0.name, weight: $0.w > 0 ? units.text("\(JS.str(JS.round($0.w * 10) / 10)) kg") + " \u{00D7} \(JS.str($0.n))" : "\(JS.str($0.n)) reps", kind: Self.kindWord[$0.kind] ?? "") }
        first = !all.contains { $0.string("date")! < dates[0] }
        allDone = planned > 0 && done >= planned
        if allDone { band = "all" }
        else if planned == 0 { band = sessions + outside == 0 ? "quiet" : "free" }
        else if missed == 0 { band = done > 0 ? "nearly" : "ahead" }
        else if done == 0 { band = "none" }
        else { band = Double(done) / Double(planned) >= 0.6 ? "most" : "some" }

        let nm = Day.shift(dates[0], 7)
        var n = Next(label: nm <= day.today ? "Up next" : "Next week", title: "", sub: "", planned: 0)
        let p = PlanBridge.planner(records, content: content, today: day.today)
        var deload = false, focus = ""
        if let bi = BuildScreen.blockInfo(p, records: records, date: nm) {
            n.title = bi.title; focus = bi.focus
            deload = p.position(nm).isDeload
        }
        if records.object("weekmeta:\(Day.weekStart(nm))")?.bool("deload") == true { deload = true }
        n.sub = deload ? "Easy week. Lighter, so you come back stronger." : focus
        for i in 0..<7 {
            for sl in ["am", "pm"] {
                if let b = records.object("weekplan:\(Day.shift(nm, i)):\(sl)"), b.string("type") != "rest" { n.planned += 1 }
            }
        }
        next = n
    }

    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static func dm(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[2]) \(months[p[1] - 1])" : d
    }

    /// "8–14 Jun", or "29 Jun – 5 Jul" across a month.
    public var range: String {
        let a = start.split(separator: "-"), b = end.split(separator: "-")
        if a.count == 3, b.count == 3, a[1] == b[1], let d = Int(a[2]) { return "\(d)\u{2013}" + Self.dm(end) }
        return Self.dm(start) + " \u{2013} " + Self.dm(end)
    }
    /// The week's first day: "8 Jun".
    public var startLabel: String { Self.dm(start) }
    public var headline: String { band == "none" ? (sessions > 0 ? "Your own way" : "A week off") : (Self.head[band] ?? Self.head["some"]!).0 }
    public var line: String {
        if first && sessions > 0 { return "Your first week. A good start." }
        let l = (Self.head[band] ?? Self.head["some"]!).1
        func more(_ n: Int) -> String { "\(n) more off the plan." }
        switch band {
        case "all": return extra > 0 ? "Every planned session, and \(extra) more. Brilliant." : l
        case "nearly", "ahead": return "\(toCome) still to come today." + (extra > 0 ? " " + more(extra) : "")
        case "free": return sessions == 0 ? "\(outside) workout\(outside == 1 ? "" : "s") on your watch." : l
        case "none", "most", "some":
            var out = ["\(missed) missed."]
            if toCome > 0 { out.append("\(toCome) still to come today.") }
            if extra > 0 { out.append(more(extra)) }
            return out.count > 2 ? out.joined(separator: " ") : (out + (toCome > 0 ? [] : [l])).joined(separator: " ")
        default: return l
        }
    }
    /// The figures: (number, unit, label).
    public var tiles: [(big: String, unit: String, label: String)] {
        func s(_ n: Int) -> String { n == 1 ? "" : "s" }
        var t: [(String, String, String)] = [(planned > 0 ? "\(done) of \(planned)" : "\(sessions)", "", planned > 0 ? "Sessions" : "Session\(s(sessions))")]
        if outside > 0 { t.append(("\(outside)", "", "On your watch")) }
        // No "0 bests" tile: the Bests section below already says none.
        if bestCount > 0 { t.append(("\(bestCount)", "", "Best\(s(bestCount))")) }
        if km > 0 { t.append((units.mi ? units.distanceNumber(km) : JS.str(km), units.d, "Run")) }
        if tonnes > 0 { t.append(lifted) }
        return t
    }
    /// What the week lifted: tonnes, or in lb thousands of pounds ("12.3", "k lb").
    public var lifted: (big: String, unit: String, label: String) {
        units.lb ? (Units.round1(tonnes * 1000 / Units.kgPerLb / 1000), "k lb", "Lifted") : (JS.str(tonnes), "t", "Lifted")
    }
    public var moreBests: Int { max(0, bestCount - 3) }
    public var noBests: String { first && sessions > 0 ? "This week sets your marks." : sessions > 0 ? "None this week." : EmptyText.review }
    /// "Plan next week" when next week has nothing planned yet, otherwise "Done".
    public var plansNext: Bool { next.map { $0.planned == 0 && $0.label == "Next week" } ?? false }
}

extension ReviewPage {
    public static func == (a: ReviewPage, b: ReviewPage) -> Bool {
        a.start == b.start && a.planned == b.planned && a.done == b.done && a.sessions == b.sessions && a.missed == b.missed && a.toCome == b.toCome && a.extra == b.extra && a.outside == b.outside && a.km == b.km
            && a.tonnes == b.tonnes && a.bests == b.bests && a.band == b.band && a.next == b.next
    }
}
