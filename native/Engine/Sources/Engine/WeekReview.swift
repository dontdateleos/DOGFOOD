import Foundation

/* The week in review (buildWeekReview): planned against done, day by day. The stretch totals,
   skills and deload signal come from parts of the engine not ported yet and are handed in. */
public enum WeekReview {
    public static let types: Set<String> = ["strength", "run", "mobility"]
    public static let stretchTarget = 600.0   // MOBILITY_WEEKLY_TARGET_SECONDS, per area

    public struct Day_: Equatable {
        public var date: String, dow: String
        public var planned: [String], logged: [String]
        public var future: Bool, state: String
    }
    public struct Review {
        public var dates: [String]
        public var days: [Day_]
        public var planned: Int, logged: Int
        public var entries: Int, entryDays: Int
    }

    /// Which week the review shows on `today`: Sunday shows this week, Monday last week, other days none.
    public static func reviewWeek(today: String) -> (dates: [String], label: String)? {
        let dow = Day.weekdayMon0(today)
        let monday = Day.weekStart(today)
        let week = { (start: String) in (0..<7).map { Day.shift(start, $0) } }
        if dow == 6 { return (week(monday), "this week") }
        if dow == 0 { return (week(Day.shift(monday, -7)), "last week") }
        return nil
    }

    /// - plannedTypes: the type of each stored block, per date, am then pm.
    /// - sessions: every logged session as (date, type).
    /// - entryDates: dates with a morning check-in.
    public static func build(dates: [String], today: String, plannedTypes: [String: [String]],
                             sessions: [(date: String, type: String)], entryDates: Set<String>) -> Review {
        var days: [Day_] = []
        var planned = 0, logged = 0
        for date in dates {
            let p = (plannedTypes[date] ?? []).filter { types.contains($0) }
            let l = sessions.filter { $0.date == date && types.contains($0.type) }.map(\.type)
            planned += p.count; logged += l.count
            let covered = p.filter { l.contains($0) }.count
            let future = date > today
            let state = future ? (p.isEmpty ? "rest" : "ahead")
                : p.isEmpty ? (l.isEmpty ? "rest" : "extra")
                : covered >= p.count ? "done" : covered > 0 ? "part" : "missed"
            days.append(Day_(date: date, dow: Day.names[Day.weekdayMon0(date)], planned: p, logged: l, future: future, state: state))
        }
        return Review(dates: dates, days: days, planned: planned, logged: logged,
                      entries: dates.filter { entryDates.contains($0) }.count,
                      entryDays: dates.filter { $0 <= today }.count)
    }
}
