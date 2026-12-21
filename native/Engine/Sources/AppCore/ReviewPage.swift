import Foundation
import Engine

/* Week in review (#s2review): one page for the week. What you did against the plan, your bests,
   and what next week is for. The week is this one on Sunday, otherwise the one before. Planned
   sessions are matched to logged ones by day and type, so a run logged on a run day covers it and
   a lift you added is an extra. Opened from dogfood://review (the Sunday reminder). */
public struct ReviewPage: Equatable {
    public struct Best: Equatable { public var name: String, weight: String, kind: String }
    public struct Next: Equatable { public var label: String, title: String, sub: String, planned: Int }

    public static let types = ["strength", "run", "mobility"]
    static let rank = ["weight": 3, "reps": 2, "e1rm": 1]
    static let kindWord = ["weight": "heaviest", "reps": "most reps", "e1rm": "best est. max"]
    static let head = ["all": ("All done", "Every planned session. Brilliant."), "most": ("Most of it done", "A fresh week is ahead."),
                       "some": ("Some of it done", "A fresh week is ahead."), "free": ("Your own way", "No plan, still moving."),
                       "quiet": ("A quiet week", "Rest counts too.")]

    public var start: String, end: String
    public var planned = 0, done = 0, missed = 0, sessions = 0
    public var km = 0.0, tonnes = 0.0
    /// kg or lb, km or miles (settings:units).
    public var units: Units = .metric
    public var bests: [Best] = []
    public var bestCount = 0
    public var first = false
    public var allDone = false
    /// all, most, some, free or quiet.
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
        let wk = all.filter { inWeek.contains($0.string("date")!) && (Self.types.contains($0.string("type") ?? "") || isCardio($0)) }
        var left: [String: Int] = [:]
        for x in wk { left["\(x.string("date")!):\(x.string("type")!)", default: 0] += 1 }
        for d in dates {
            for sl in ["am", "pm"] {
                guard let b = records.object("weekplan:\(d):\(sl)"), let t = b.string("type"), Self.types.contains(t) else { continue }
                planned += 1
                let k = "\(d):\(t)"
                if (left[k] ?? 0) > 0 { left[k]! -= 1; done += 1 } else { missed += 1 }
            }
        }
        var kmSum = 0.0, kg = 0.0
        for x in wk {
            if x.string("type") == "run" { kmSum += x["distanceKm"]?.lenientNumber ?? 0 }
            if x.string("type") == "strength" { kg += x["totalVolume"]?.lenientNumber ?? 0 }
        }
        sessions = wk.count
        km = JS.round(kmSum * 10) / 10
        tonnes = JS.round(kg / 100) / 10
        var best: [String: TrackHistory.PR] = [:], order: [String] = []
        for p in TrackHistory.prEvents(all) where inWeek.contains(p.date) {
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
        bests = prs.prefix(3).map { Best(name: $0.name, weight: units.text("\(JS.str(JS.round($0.w * 10) / 10)) kg") + " \u{00D7} \(JS.str($0.n))", kind: Self.kindWord[$0.kind] ?? "") }
        first = !all.contains { $0.string("date")! < dates[0] }
        allDone = planned > 0 && done >= planned
        band = allDone ? "all" : (planned == 0 && sessions == 0) ? "quiet" : planned == 0 ? "free" : (Double(done) / Double(planned) >= 0.6 ? "most" : "some")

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
                if let b = records.object("weekplan:\(Day.shift(nm, i)):\(sl)"), Self.types.contains(b.string("type") ?? "") { n.planned += 1 }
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
    public var headline: String { (Self.head[band] ?? Self.head["some"]!).0 }
    public var line: String {
        if first && sessions > 0 { return "Your first week. A good start." }
        let l = (Self.head[band] ?? Self.head["some"]!).1
        return band == "most" || band == "some" ? "\(missed) missed. \(l)" : l
    }
    /// The figures: (number, unit, label).
    public var tiles: [(big: String, unit: String, label: String)] {
        func s(_ n: Int) -> String { n == 1 ? "" : "s" }
        var t: [(String, String, String)] = [(planned > 0 ? "\(done) of \(planned)" : "\(sessions)", "", planned > 0 ? "Sessions" : "Session\(s(sessions))")]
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
        a.start == b.start && a.planned == b.planned && a.done == b.done && a.sessions == b.sessions && a.km == b.km
            && a.tonnes == b.tonnes && a.bests == b.bests && a.band == b.band && a.next == b.next
    }
}
