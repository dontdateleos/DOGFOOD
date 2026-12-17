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
}
