import Foundation
import Engine
import StoreCore

/* Train's one page: the week as seven days across the top, the picked day's sessions under it. What
   each day is called there, the line over them, the days one can trade with, and taking a session out. */
extension TrainWeek.Session {
    /// Its name in the space under a day: "Full", "Run", "Mobility", "Tennis".
    public var short: String {
        if kind == "run" { return "Run" }
        let t = title.lowercased()
        if kind == "mobility", t.contains("mobility") || t.contains("stretch") { return "Mobility" }
        // A coach's name may start with anything ("Day 1: Lower"): the word that says what it is.
        for (k, v) in [("full", "Full"), ("upper", "Upper"), ("lower", "Lower"), ("push", "Push"), ("pull", "Pull"), ("leg", "Legs")] where t.contains(k) { return v }
        return title.split(separator: " ").first.map(String.init) ?? title
    }
}

extension TrainWeek {
    public func sessions(on date: String) -> [Session] { cards.filter { $0.date == date } }

    /// "1 of 5 done this week. Full body today."
    public func say(today: String, off: Bool) -> String {
        guard !cards.isEmpty else { return "Nothing planned this week." }
        let on = sessions(on: today), left = on.filter { $0.state == .now }
        let now: String
        if !left.isEmpty { now = left.map(\.title).joined(separator: " and ") + " today." }
        else if !on.isEmpty { now = "Done for today." }
        else { now = off ? "Day off today." : "Rest today." }
        return "\(workouts) of \(sessionsPlanned) done this week. " + now
    }
}

extension TrainMore {
    /// The days of its week a day can trade with: today and those ahead with nothing logged, and,
    /// for a day with nothing on it, only those with something to give.
    public static func swapDays(_ date: String, day: AppDay, records: RecordBag, content: EngineContent) -> [String] {
        let o = dayOptions(date, day: day, records: records, content: content, charge: nil)
        let last = Day.shift(Day.weekStart(date), 6)
        let empty = o.strip.first { $0.isSelf }?.marks.isEmpty ?? true
        return o.strip.filter { !$0.disabled && $0.date <= last && !(empty && $0.marks.isEmpty) }.map(\.date)
    }

    /// One planned session taken out of its day; another on the same day stays.
    public static func removeSession(_ date: String, slot: String, day: AppDay, records: RecordBag) -> ProgramMore.Outcome? {
        guard date >= day.today, let b = records.object("weekplan:\(date):\(slot)") else { return nil }
        let w = LogSheet.withMirrors([(key: "weekplan:\(date):\(slot)", value: nil)], records: records)
        let when = date == day.today ? "today" : dayFull[Day.weekdayMon0(date)]
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: "\(SessionPlan.title(b)) removed from \(when)", isError: false)
    }
}
