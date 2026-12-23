import Foundation
import Engine
import StoreCore

/* A replan, seen before it is taken. Wherever the days ahead are planned again (Generate on a full
   week, a goal or starting point that changes the plan's shape), the planner's writes are held and
   this says what they would do: a row for each day from today, what it was and what it will be,
   the days after this week that change, and what stays because it is locked, yours or a coach's
   (PlanKeep). Nothing here writes; "Use this week" writes the same writes, "Keep what I have"
   drops them. */
public struct ReplanPreview: Equatable {
    public struct Row: Equatable {
        public var date: String
        /// "THU", or "THU 2 JUL" after this week.
        public var name: String
        public var was: String, willBe: String
        public var changed: Bool
        public var spoken: String { changed ? "\(name): was \(was), will be \(willBe)" : "\(name): \(was), no change" }
    }
    /// This week from today on, every day, changed or not.
    public var rows: [Row]
    /// The days after this week that change.
    public var later: [Row]
    public var changed: Int
    /// What stays, a sentence each: "Your Wednesday session stays where you put it."
    public var kept: [String]

    /// "3 days change. Nothing is saved yet."
    public var headline: String {
        changed == 0 ? "No day changes. Nothing is saved yet." : "\(changed) day\(changed == 1 ? " changes" : "s change"). Nothing is saved yet."
    }

    public init(day: AppDay, records: RecordBag, writes: [RecordWrite]) {
        var after = records
        for w in writes { after.set(w.key, w.value) }
        let today = day.today, monday = Day.weekStart(today)
        var touched = Set<String>()
        for w in writes where w.key.hasPrefix("weekplan:") {
            let p = w.key.split(separator: ":")
            if p.count >= 2 { touched.insert(String(p[1])) }
        }
        func row(_ d: String, long: Bool) -> Row {
            let a = Self.read(d, records), b = Self.read(d, after)
            let ch = a.sig != b.sig
            var will = b.words
            // The same kind of session with other work in it.
            if ch && a.words == b.words { will += !b.lifts ? ", changed" : a.names != b.names ? ", other lifts" : ", other sets" }
            let wd = ProgramSetup.weekdays[Day.weekdayMon0(d)].uppercased()
            let parts = d.split(separator: "-").compactMap { Int($0) }
            let month = parts.count == 3 ? ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"][max(0, min(11, parts[1] - 1))] : ""
            return Row(date: d, name: long && parts.count == 3 ? "\(wd) \(parts[2]) \(month)" : wd, was: a.words, willBe: will, changed: ch)
        }
        rows = (0..<7).map { Day.shift(monday, $0) }.filter { $0 >= today }.map { row($0, long: false) }
        let end = Day.shift(monday, 7)
        later = touched.filter { $0 >= end }.sorted().map { row($0, long: true) }.filter(\.changed)
        changed = rows.filter(\.changed).count + later.count
        kept = Self.keptLines(day: day, records: records, until: (touched.max() ?? today))
    }

    /// A day's sessions in words, and what tells two days apart.
    static func read(_ d: String, _ r: RecordBag) -> (words: String, sig: String, names: String, lifts: Bool) {
        let blocks = ["am", "pm"].compactMap { r.object("weekplan:\(d):\($0)") }
        if blocks.isEmpty { return (r["dayoff:\(d)"] != nil ? "Day off" : "Rest", "", "", false) }
        let words = blocks.map { PlannedWeek.titleFar($0) }.joined(separator: " \u{00B7} ")
        var sig: [String] = [], names: [String] = []
        for b in blocks {
            let x = b.object("details") ?? JSONObject()
            let work = (x.objects("exercises") ?? []) + (x.objects("stretches") ?? [])
            names += work.map { $0.string("name") ?? "" }
            // The work itself: each lift's sets and reps, a run's repeats. Notes do not count.
            let dose = work.map { e in ([e.string("name") ?? ""] + ["sets", "repLow", "repHigh", "holdSec"].map { e.number($0).map { JS.str($0) } ?? "" }).joined(separator: "/") }
            sig.append(([PlannedWeek.titleFar(b), x.object("reps")?.number("n").map { JS.str($0) } ?? ""] + dose).joined(separator: "|"))
        }
        return (words, sig.joined(separator: "||"), names.joined(separator: "|"), blocks.contains { $0.string("type") == "strength" })
    }

    /// What a replan leaves, from today to the last day it touches.
    static func keptLines(day: AppDay, records: RecordBag, until: String) -> [String] {
        let today = day.today
        var locked: [String] = [], yours: [String] = [], coach: [String] = []
        var d = today, logged = false
        let last = max(until, Day.shift(Day.weekStart(today), 6))
        let open = Set(PlanKeep.openDates((0..<64).map { Day.shift(today, $0) }.filter { $0 <= last }, today: today, records: records))
        while d <= last {
            defer { d = Day.shift(d, 1) }
            let bs = ["am", "pm"].compactMap { records.object("weekplan:\(d):\($0)") }
            if !open.contains(d) { if !bs.isEmpty || d == today { logged = true }; continue }
            let name = d < Day.shift(today, 7) ? TrainMore.dayFull[Day.weekdayMon0(d)] : ProgramMore.dateWords(d, today: today)
            if bs.contains(where: { PlanKeep.locked($0) }) { locked.append(name) }
            else if bs.contains(where: { $0.object("details")?.string("planSessionId") != nil }) { coach.append(name) }
            else if bs.contains(where: { PlanKeep.kept($0) }) { yours.append(name) }
        }
        func list(_ a: [String]) -> String { a.count <= 1 ? (a.first ?? "") : a.dropLast().joined(separator: ", ") + " and " + a.last! }
        var out: [String] = []
        if !locked.isEmpty { out.append("Locked: \(list(locked)) stay\(locked.count == 1 ? "s" : "") as \(locked.count == 1 ? "it is" : "they are").") }
        if !yours.isEmpty { out.append("Your \(list(yours)) session\(yours.count == 1 ? " stays where you put it" : "s stay where you put them").") }
        if !coach.isEmpty { out.append("The coach\u{2019}s \(list(coach)) session\(coach.count == 1 ? " stays" : "s stay").") }
        if logged { out.append("What is logged or under way stays.") }
        return out
    }
}

/* Lock a day (Program's This week, held): the day's planned sessions carry "locked" in their
   details, beside the "yours" mark a moved day carries, and a replan, Rebalance and Clear leave
   them where they are. Holding again unlocks. A done day needs no lock, and a day with nothing
   planned has nothing to hold (a day off is Day options'). */
public enum PlanLock {
    public struct Outcome {
        public var writes: [RecordWrite]
        public var message: String
        public var locked: Bool
        public var refused: Bool
    }
    public static let hint = "Hold a day to lock or unlock it. Locked days stay put when the week is replanned."

    public static func toggle(_ date: String, day: AppDay, records: RecordBag) -> Outcome {
        let name = Day.number(date) != nil ? TrainMore.dayFull[Day.weekdayMon0(date)] : date
        let d = PlannedWeek(day: day, records: records, weekStart: Day.weekStart(date)).days.first { $0.date == date }
        if date < day.today { return Outcome(writes: [], message: "\(name) has gone, so it stays as it is.", locked: false, refused: true) }
        if d?.done == true { return Outcome(writes: [], message: "\(name) is done, so it stays as it is.", locked: false, refused: true) }
        let slots = ["am", "pm"].filter { records.object("weekplan:\(date):\($0)") != nil }
        if slots.isEmpty { return Outcome(writes: [], message: "Nothing is planned on \(name) to lock.", locked: false, refused: true) }
        let on = !slots.contains { PlanKeep.locked(records.object("weekplan:\(date):\($0)")) }
        var w: [RecordWrite] = []
        for s in slots {
            guard var b = records.object("weekplan:\(date):\(s)") else { continue }
            var x = b.object("details") ?? JSONObject()
            x[PlanKeep.lock] = on ? .bool(true) : nil
            b["details"] = .object(x)
            w.append(("weekplan:\(date):\(s)", .object(b)))
        }
        return Outcome(writes: w, message: on ? "\(name) locked. A replan leaves it." : "\(name) unlocked.", locked: on, refused: false)
    }
}
