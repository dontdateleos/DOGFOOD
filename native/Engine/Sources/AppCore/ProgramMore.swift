import Foundation
import Engine
import StoreCore

/* Build › Program › More: Rebalance week and Top up arms & shoulders (or "priority muscles" once
   some are picked), through the Engine's planner. Each gives the records to write, the records
   as they were (for Undo) and what the toast says, in the old app's words. */
public enum ProgramMore {
    public struct Outcome {
        public var writes: [(key: String, value: JSONValue?)]
        /// What puts it back: each changed key's value before (nil: it was not there).
        public var undo: [(key: String, value: JSONValue?)]
        public var message: String
        public var isError: Bool
    }

    /// The Top up button's words.
    public static func topUpLabel(_ records: RecordBag) -> String {
        let chosen = records["settings:priorityMuscles"]?.array ?? []
        return chosen.isEmpty ? "Top up arms & shoulders" : "Top up priority muscles"
    }

    // MARK: Unavailable dates (dayoff:<date>): the planner leaves those days empty.

    /// This week's days marked unavailable (renderUnavailableDates), Monday first.
    public static func unavailable(day: AppDay, records: RecordBag) -> [String] {
        let mon = Day.weekStart(day.today)
        return (0..<7).map { Day.shift(mon, $0) }.filter { records["dayoff:\($0)"] != nil }
    }

    /// What marking a day unavailable writes.
    public static func dayOff(_ date: String, nowMs: Double) -> (key: String, value: JSONValue?) {
        ("dayoff:\(date)", .object(JSONObject([("date", .string(date)), ("at", .number(JSONNumber(nowMs.rounded())))])))
    }

    /// logDateWords: Today, Yesterday, else "Wed 24 Jun".
    public static func dateWords(_ ds: String, today: String) -> String {
        if ds == today { return "Today" }
        if ds == Day.shift(today, -1) { return "Yesterday" }
        let parts = ds.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return ds }
        let wd = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][Day.weekdayMon0(ds)]
        let mo = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][parts[1] - 1]
        return "\(wd) \(parts[2]) \(mo)"
    }

    /// The Weeks select's choices.
    public static let weekChoices: [(value: Int, label: String)] = [(1, "1 week"), (4, "4 weeks"), (8, "8 weeks")]

    static func outcome(_ records: RecordBag, _ p: Plan.Planner, _ message: String, error: Bool = false) -> Outcome {
        let w = PlanBridge.changes(from: records, p)
        return Outcome(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: message, isError: error)
    }

    public static func topUp(day: AppDay, records: RecordBag, content: EngineContent) -> Outcome {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let r = p.topUpSmallMuscleWork()
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        if !r.added.isEmpty {
            return outcome(records, p, "Added " + r.added.map { "\($0.name) (\(names[Day.weekdayMon0($0.date)]))" }.joined(separator: ", "))
        }
        if !r.missed.isEmpty {
            return outcome(records, p, "No room left this week for \(r.missed.joined(separator: ", ").lowercased()) \u{2014} a longer session or another day would fit it", error: true)
        }
        return outcome(records, p, "Nothing to add \u{2014} your planned weeks already have that work")
    }

    public static func rebalance(day: AppDay, records: RecordBag, content: EngineContent) -> Outcome {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let r = p.rebalanceWeek()
        return outcome(records, p, r.message, error: !r.ok)
    }

    /// purgeStalePlans, a few seconds after the app opens: stale lifts out of the planned days
    /// after today, and those days' mirrors. Nothing to write when nothing is stale.
    public static func purgeStale(day: AppDay, records: RecordBag, content: EngineContent) -> [(key: String, value: JSONValue?)] {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        guard p.purgeStalePlans() > 0 else { return [] }
        return PlanBridge.changes(from: records, p)
    }

    /// Whether anything is planned from today on (Clear plan shows only then).
    public static func hasPlan(day: AppDay, records: RecordBag) -> Bool {
        records.keys(prefix: "weekplan:").contains { $0.split(separator: ":").dropFirst().first.map(String.init) ?? "" >= day.today }
    }

    /// Clear everything: every week Generate could have reached (PROGRAM_WEEKS_MAX from this
    /// Monday), from today on; the days gone by and a coach's sessions stay, its mirrors, and the plan summaries.
    public static func clearAll(day: AppDay, records: RecordBag, content: EngineContent) -> Outcome {
        let weeks = Int(content.planConstants["PROGRAM_WEEKS_MAX"].n0)
        let start = Day.weekStart(day.today)
        var writes: [(key: String, value: JSONValue?)] = []
        var cleared = 0, coach = 0, locked = 0
        for i in 0..<(max(1, weeks) * 7) {
            let d = Day.shift(start, i)
            if d < day.today { continue }
            var kept = false
            for s in ["am", "pm"] {
                guard let b = records["weekplan:\(d):\(s)"] else { continue }
                if b.object?.object("details")?.string("planSessionId") != nil { kept = true; coach += 1; continue }
                if PlanKeep.locked(b.object) { kept = true; locked += 1; continue }
                writes.append(("weekplan:\(d):\(s)", nil)); cleared += 1
            }
            if !kept, records["planned_session:\(d)"] != nil { writes.append(("planned_session:\(d)", nil)) }
        }
        for k in records.keys(prefix: "planSummary:") { writes.append((k, nil)) }
        if cleared > 0, let e = EaseOff.replanned(records) { writes.append((e.key, e.value)) }
        return Outcome(writes: writes, undo: writes.map { ($0.key, records[$0.key]) },
                       message: cleared > 0 ? "Cleared \(cleared) session\(cleared == 1 ? "" : "s")" + (coach > 0 ? ". The coach\u{2019}s stay" : "") + (locked > 0 ? ". Locked days stay" : "")
                        : coach > 0 ? "Only the coach\u{2019}s sessions are left" : locked > 0 ? "Only locked days are left" : "Nothing to clear", isError: false)
    }
}
