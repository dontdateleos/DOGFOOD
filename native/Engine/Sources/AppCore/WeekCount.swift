import Foundation
import Engine
import StoreCore

/* A week's planned sessions matched to the logged ones: the one count behind Train's week, Plan's
   tile, the block's ring, Week in review and the "every planned session done" celebration.
   One session answers one planned block:
   1. of its own kind on its day (its own slot first),
   2. a machine for a run planned that day,
   3. a missed one of its kind earlier in the same week (done a day or more late).
   A planned match or class is answered by the watch's own record of a sport that day. A session
   that answers nothing (an extra, a bike beside a lift) still counts as done work. */
public struct WeekCount {
    public struct Planned {
        public let date: String, slot: String, kind: String
        public let block: JSONObject
        /// The training record that answers it; nil: none yet, or the watch's.
        public fileprivate(set) var by: String? = nil
        public fileprivate(set) var watch = false
        public var answered: Bool { by != nil || watch }
    }
    public private(set) var planned: [Planned] = []
    /// Every logged session of the week, by day then time.
    public let logged: [(key: String, sn: JSONObject)]
    /// Other exercise the watch has on days with no cardio or match logged here.
    public private(set) var outside = 0
    let today: String

    static let kinds: Set<String> = ["strength", "run", "cardio", "mobility"]
    static func kind(_ s: JSONObject) -> String {
        let k = s.string("type") ?? "strength"
        return kinds.contains(k) ? k : "strength"
    }

    /// `dates`: the week, Monday first.
    public init(_ dates: [String], today: String, records: RecordBag) {
        self.today = today
        let inWeek = Set(dates)
        var lg: [(key: String, sn: JSONObject)] = []
        for d in dates {
            let day = records.keys(prefix: "training:\(d)").compactMap { k in records.object(k).map { (key: k, sn: $0) } }
                .filter { $0.sn.string("date") == nil || inWeek.contains($0.sn.string("date") ?? "") }
            lg += day.enumerated().sorted { a, b in
                let ta = a.element.sn.number("timestamp") ?? 0, tb = b.element.sn.number("timestamp") ?? 0
                return ta != tb ? ta < tb : a.offset < b.offset
            }.map(\.element)
        }
        logged = lg
        for d in dates {
            for s in ["am", "pm"] {
                guard let b = records.object("weekplan:\(d):\(s)"), b.string("type") != "rest" else { continue }
                planned.append(Planned(date: d, slot: s, kind: SessionPlan.kind(b), block: b))
            }
        }
        var used = Set<String>()
        func take(_ i: Int, _ k: String) { planned[i].by = k; used.insert(k) }
        func day(_ x: (key: String, sn: JSONObject)) -> String { Self.date(x) }
        // Its day and its slot, then its day.
        for exact in [true, false] {
            for x in lg where !used.contains(x.key) {
                let k = Self.kind(x.sn)
                if let i = planned.firstIndex(where: { !$0.answered && $0.date == day(x) && $0.kind == k && (!exact || $0.slot == x.sn.string("slot")) }) { take(i, x.key) }
            }
        }
        for x in lg where !used.contains(x.key) && isCardio(x.sn) {
            if let i = planned.firstIndex(where: { !$0.answered && $0.date == day(x) && $0.kind == "run" }) { take(i, x.key) }
        }
        // Late: the earliest one of its kind still missed.
        for x in lg where !used.contains(x.key) {
            let k = Self.kind(x.sn)
            if let i = planned.firstIndex(where: { !$0.answered && $0.date < day(x) && $0.kind == k && $0.block.object("details")?.string("sport") == nil }) { take(i, x.key) }
        }
        // The watch.
        for d in dates where d <= today {
            var ws = (records.object("entry:\(d)")?.objects("appleWorkouts") ?? []).filter { ($0.number("durationMin") ?? 0) >= 10 }
            if let i = planned.firstIndex(where: { !$0.answered && $0.date == d && $0.block.object("details")?.string("sport") != nil }),
               let w = ws.firstIndex(where: { $0.string("kind") == "sport" }) {
                planned[i].watch = true
                ws.remove(at: w)
            }
            if !lg.contains(where: { day($0) == d && isCardio($0.sn) }) {
                outside += ws.filter { ["cycle", "swim", "cardio", "conditioning", "sport"].contains($0.string("kind") ?? "") }.count
            }
        }
    }

    static func date(_ x: (key: String, sn: JSONObject)) -> String {
        if let d = x.sn.string("date"), !d.isEmpty { return d }
        let p = x.key.split(separator: ":")
        return p.count > 1 ? String(p[1]) : ""
    }
    /// A day's sessions; one kept without a date goes by its key's.
    public func logged(on d: String) -> [JSONObject] {
        logged.filter { Self.date($0) == d }.map { x in var s = x.sn; if s.string("date") == nil { s["date"] = .string(d) }; return s }
    }
    public func left(on d: String) -> [Planned] { planned.filter { $0.date == d && !$0.answered } }
    public func watched(on d: String) -> [Planned] { planned.filter { $0.date == d && $0.watch } }

    /// Planned blocks answered, gone by unanswered, and still ahead (today's too).
    public var done: Int { planned.filter(\.answered).count }
    public var missed: Int { planned.filter { !$0.answered && $0.date < today }.count }
    public var toCome: Int { planned.filter { !$0.answered && $0.date >= today }.count }
    /// Everything done: logged sessions, and matches the watch has.
    public var sessions: Int { logged.count + planned.filter(\.watch).count }
    /// Logged sessions that answer no planned block.
    public var extra: Int { logged.count - planned.filter { $0.by != nil }.count }
    /// All the week holds: what is done and what the plan still asks for.
    public var total: Int { sessions + missed + toCome }
    public var allDone: Bool { !planned.isEmpty && planned.allSatisfy(\.answered) }
    /// The last day a planned session was answered on.
    var lastAnswered: String? {
        let days = planned.compactMap { p -> String? in
            if let k = p.by, let x = logged.first(where: { $0.key == k }) { return Self.date(x) }
            return p.watch ? p.date : nil
        }
        return days.max()
    }
}
