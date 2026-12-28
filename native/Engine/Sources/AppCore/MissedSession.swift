import Foundation
import Engine
import StoreCore

/* A session missed this week, and the free day it still fits on: said on Train under today's card, moved
   with one tap. Never a match or a race (they have their own day), and never next to a day that trains the
   same muscles, or the day before a match for heavy legs, or before a race for any hard session. With no such day nothing is offered. */
public struct MissedSession: Equatable {
    public var date: String, slot: String, title: String
    /// The day it fits on.
    public var to: String
    public var kicker: String
    public var headline: String

    /// Kept on the block once you said Let it go.
    static let letGo = "letGo"

    /// The latest one missed that fits somewhere.
    public static func find(day: AppDay, records: RecordBag) -> MissedSession? {
        let t = day.today, dates = (0..<7).map { Day.shift(Day.weekStart(t), $0) }
        let week = WeekCount(dates, today: t, records: records)
        let missed = dates.filter { $0 < t }.flatMap { d in week.left(on: d).map { (date: d, slot: $0.slot, block: $0.block) } }
        let gone = Set(missed.map { "\($0.date):\($0.slot)" })
        func near(_ d: String) -> [JSONObject] {
            ["am", "pm"].filter { !gone.contains("\(d):\($0)") }.compactMap { records.object("weekplan:\(d):\($0)") }
        }
        let free = PlanKeep.openDates(dates, today: t, records: records).filter { d in
            records["dayoff:\(d)"] == nil && ["am", "pm"].allSatisfy { records["weekplan:\(d):\($0)"] == nil }
        }
        for m in missed.reversed() {
            let x = m.block.object("details") ?? JSONObject()
            guard x.bool(letGo) != true, (x.string("sport") ?? "").isEmpty, x.string("runType") != "race" else { continue }
            guard let to = free.first(where: { d in
                !near(Day.shift(d, -1)).contains { clash(m.block, $0) } && !near(Day.shift(d, 1)).contains { clash(m.block, $0) || (heavyLegs(m.block) && isMatch($0)) || (load(m.block) != nil && isRace($0)) }
            }) else { continue }
            let title = SessionPlan.title(m.block)
            let when = to == t ? "today" : "on " + TrainMore.dayFull[Day.weekdayMon0(to)]
            return .init(date: m.date, slot: m.slot, title: title, to: to,
                         kicker: "Missed on " + TrainMore.dayFull[Day.weekdayMon0(m.date)], headline: "\(title) fits \(when)")
        }
        return nil
    }

    public func move(records: RecordBag) -> ProgramMore.Outcome {
        let key = "weekplan:\(date):\(slot)"
        guard let b = records[key] else { return .init(writes: [], undo: [], message: "", isError: true) }
        let w = LogSheet.withMirrors(PlanKeep.marking([(key: key, value: nil), (key: "weekplan:\(to):am", value: b)]), records: records)
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: "\(title) moved to \(TrainMore.dayFull[Day.weekdayMon0(to)])", isError: false)
    }

    /// It stays on its day as missed, and is not asked about again.
    public func leave(records: RecordBag) -> ProgramMore.Outcome {
        let key = "weekplan:\(date):\(slot)"
        guard var b = records.object(key) else { return .init(writes: [], undo: [], message: "", isError: true) }
        var x = b.object("details") ?? JSONObject()
        x.setBool(Self.letGo, true)
        b["details"] = .object(x)
        return .init(writes: [(key: key, value: .object(b))], undo: [(key: key, value: records[key])], message: "\(title) let go", isError: false)
    }

    // MARK: what sits badly side by side

    /// upper, lower, full, or hard for a long or fast run.
    static func load(_ b: JSONObject) -> String? {
        let x = b.object("details") ?? JSONObject()
        if b.string("type") == "run" { return (AutoAdjust.hardRunTypes + ["long"]).contains(x.string("runType") ?? "") ? "hard" : nil }
        guard b.string("type") == "strength" else { return nil }
        switch x.string("workoutTag") ?? "" {
        case "lower", "legs": return "lower"
        case "upper", "push", "pull": return "upper"
        case "full_body": return "full"
        default: return nil
        }
    }
    static func heavyLegs(_ b: JSONObject) -> Bool { ["lower", "full", "hard"].contains(load(b) ?? "") }
    static func isMatch(_ b: JSONObject) -> Bool { !(b.object("details")?.string("sport") ?? "").isEmpty }
    static func isRace(_ b: JSONObject) -> Bool { b.object("details")?.string("runType") == "race" }
    static func clash(_ a: JSONObject, _ b: JSONObject) -> Bool {
        guard let x = load(a), let y = load(b) else { return false }
        // Full body is every muscle: it clashes with any of them.
        return x == y || x == "full" || y == "full" || Set([x, y]) == ["lower", "hard"]
    }
}
