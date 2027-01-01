import Foundation
import Engine
import StoreCore

/* An easy week chosen by hand (Program's Deload box, or Train's "Consider a deload week"): the
   sessions still open this week lose half their sets, as a week the planner built easy does, and
   get them back when it is unticked. Each block keeps its full sets under "fullSets". Coach
   sessions, logged days and one under way are left alone; so are the runs, which the planner
   sets by the week's distance. */
public enum EasyWeek {
    public static func writes(on: Bool, day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        let monday = Day.weekStart(day.today)
        let cut = content.planConstants["DELOAD_CUT"].number
        var out: [RecordWrite] = []
        for date in PlanKeep.openDates((0..<7).map { Day.shift(monday, $0) }, today: day.today, records: records) {
            for slot in ["am", "pm"] {
                let key = "weekplan:\(date):\(slot)"
                guard var b = records.object(key), b.string("type") == "strength", var d = b.object("details"),
                      d.string("planSessionId") == nil, d.bool("metcon") != true, var exs = d.objects("exercises"), !exs.isEmpty else { continue }
                if on {
                    guard d.bool("deloadApplied") != true else { continue }
                    d["fullSets"] = .array(exs.map { $0["sets"] ?? .null })
                    d["fullNames"] = .array(exs.map { .string($0.string("name") ?? "") })
                    let sets = lighter(exs.map { $0.number("sets") }, cut: cut)
                    for i in exs.indices { if let s = sets[i] { exs[i]["sets"] = .number(s) } }
                    d.setBool("deloadApplied", true)
                } else {
                    guard let full = d["fullSets"]?.array else { continue }
                    if let names = d["fullNames"]?.array, names.count == full.count {
                        // By name: a lift may have been added or taken off since.
                        for i in exs.indices {
                            guard let n = exs[i].string("name"), let j = names.firstIndex(of: .string(n)), full[j] != .null else { continue }
                            exs[i]["sets"] = full[j]
                        }
                    } else {
                        guard full.count == exs.count else { continue }
                        for i in exs.indices where full[i] != .null { exs[i]["sets"] = full[i] }
                    }
                    d["fullSets"] = nil; d["fullNames"] = nil; d.setBool("deloadApplied", false)
                }
                d["exercises"] = .array(exs.map { .object($0) })
                b["details"] = .object(d)
                out.append((key, .object(b)))
            }
        }
        return LogSheet.withMirrors(out, records: records)
    }

    /// The planner's own deload cut (PlanStrength): the day's sets come down by `cut`, no lift that
    /// had two or more goes under two, and what rounding took too much of goes back from the top.
    static func lighter(_ sets: [Double?], cut: Double) -> [Double?] {
        let idx = sets.indices.filter { sets[$0] != nil }
        guard !idx.isEmpty else { return sets }
        var now = sets
        let want = max(1, JS.round(idx.reduce(0.0) { $0 + sets[$1]! } * (1 - cut)))
        for i in idx { now[i] = max(min(sets[i]!, 2), (sets[i]! * (1 - cut)).rounded(.down)) }
        var total = idx.reduce(0.0) { $0 + now[$1]! }, g = 0
        while total < want && g < 50 {
            let i = idx[g % idx.count]
            if now[i]! < sets[i]! { now[i]! += 1; total += 1 }
            g += 1
        }
        return now
    }
}

/// What a replan leaves alone: a coach's session, and one you moved, swapped or changed yourself.
public enum PlanKeep {
    public static let mark = "yours"
    /// A day you locked (Program's This week, held): kept by a replan, Rebalance and Clear.
    public static let lock = "locked"
    public static func kept(_ b: JSONObject?) -> Bool {
        guard let d = b?.object("details") else { return false }
        return d.string("planSessionId") != nil || d.bool(mark) == true || d.bool(lock) == true
    }
    public static func locked(_ b: JSONObject?) -> Bool { b?.object("details")?.bool(lock) == true }
    /// A block carrying the mark (nil stays nil: a cleared day).
    public static func marked(_ v: JSONValue?) -> JSONValue? {
        guard var b = v?.object, var d = b.object("details") else { return v }
        d.setBool(mark, true); b["details"] = .object(d)
        return .object(b)
    }
    /// The plan blocks among `writes`, marked as yours.
    public static func marking(_ writes: [RecordWrite]) -> [RecordWrite] {
        writes.map { $0.key.hasPrefix("weekplan:") ? ($0.key, marked($0.value)) : $0 }
    }
    /// A stretch that was not the one planned: what is planned that day is still to do.
    private static func stretch(_ s: JSONObject, _ records: RecordBag) -> Bool {
        guard s.string("type") == "mobility", let d = s.string("date") else { return false }
        return !["am", "pm"].contains { records.object("weekplan:\(d):\($0)")?.string("type") == "mobility" }
    }
    /// Those of `dates` from today on with nothing logged and nothing under way.
    static func openDates(_ dates: [String], today: String, records: RecordBag) -> [String] {
        let logged = Set(records.keys(prefix: "training:").compactMap { records.object($0) }.filter { !isCardio($0) && !stretch($0, records) }.compactMap { $0.string("date") })
        return dates.filter { d in
            guard d >= today, !logged.contains(d) else { return false }
            if let at = records.object("logging:\(d)")?["at"], PlanBridge.value(at).truthy { return false }
            return true
        }
    }
}
