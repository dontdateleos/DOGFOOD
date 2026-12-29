import Foundation
import Engine
import StoreCore

/* Progress › This week, said once: "3 of 4 sessions", the minutes and sets with what is left, the minutes a
   day, and last week in one line. */
public struct WeekFacts: Equatable {
    public struct Bar: Equatable { public var letter: String, name: String, done: Double, planned: Double, today: Bool }
    public var done: Int, of: Int
    /// "160 min · 48 sets. One run left."
    public var line: String
    public var bars: [Bar]
    /// "4 of 4 · 172 min"; nil: nothing was planned or done.
    public var last: String?

    public init(_ w: TrainWeek, day: AppDay, records: RecordBag, content: EngineContent) {
        done = w.workouts; of = max(w.sessionsPlanned, w.workouts)
        let dates = w.days.map(\.date)
        var mins: [String: Double] = [:]
        for k in records.keys(prefix: "training:") {
            guard let s = records.object(k), let d = s.string("date"), dates.contains(d) else { continue }
            mins[d, default: 0] += TrackHistory.minutes(s, content).m
        }
        bars = w.days.map { d in
            let left = w.sessions(on: d.date).filter { $0.state == .now || $0.state == .ahead }.reduce(0.0) { $0 + (Double($1.left.split(separator: " ").first ?? "") ?? 0) }
            return Bar(letter: String(d.name.prefix(1)), name: TrainMore.dayFull[Day.weekdayMon0(d.date)], done: (mins[d.date] ?? 0).rounded(), planned: left, today: d.today)
        }
        var parts: [String] = []
        if w.minutes > 0 { parts.append("\(w.minutes) min") }
        if w.weekSets > 0 { parts.append("\(w.weekSets) sets") }
        let did = parts.isEmpty ? "" : parts.joined(separator: " \u{00B7} ") + "."
        line = [did, Self.left(w)].filter { !$0.isEmpty }.joined(separator: " ")
        // The week before, by the same count.
        let was = w.days.map { Day.shift($0.date, -7) }, c = WeekCount(was, today: day.today, records: records)
        var m = 0.0
        for k in records.keys(prefix: "training:") { if let s = records.object(k), let d = s.string("date"), was.contains(d) { m += TrackHistory.minutes(s, content).m } }
        let n = c.sessions, all = max(c.total, n)
        last = all == 0 ? nil : "\(n)" + (all > n ? " of \(all)" : all == 1 ? " session" : " of \(all)") + (m > 0 ? " \u{00B7} \(Whole.int(m.rounded())) min" : "")
    }

    /// "One run left.", "2 lifts and a match left.", "All done."
    static func left(_ w: TrainWeek) -> String {
        let l = w.cards.filter { $0.state == .now || $0.state == .ahead }
        guard !l.isEmpty else { return w.workouts == 0 ? "Nothing planned." : w.cards.contains { $0.state == .missed } ? "Nothing left this week." : "All done." }
        var by: [(String, Int)] = []
        for c in l {
            let k = c.kind == "strength" ? "lift" : c.kind == "run" ? "run" : c.kind == "cardio" ? "cardio" : c.flows ? "mobility" : "other"
            if let i = by.firstIndex(where: { $0.0 == k }) { by[i].1 += 1 } else { by.append((k, 1)) }
        }
        if by.count > 2 || by.contains(where: { $0.0 == "other" }) { return "\(l.count == 1 ? "One" : "\(l.count)") session\(l.count == 1 ? "" : "s") left." }
        func say(_ x: (String, Int), first: Bool) -> String {
            let long = ["lift": "lift day", "run": "run", "cardio": "cardio session", "mobility": "mobility session"][x.0]!
            return x.1 == 1 ? (first ? "One " : "one ") + long : "\(x.1) \(long)s"
        }
        return by.enumerated().map { say($0.element, first: $0.offset == 0) }.joined(separator: " and ") + " left."
    }
}
