import Foundation
import Engine
import StoreCore

/* The week as cards (Train › Week) and the block as a ring of numbered sessions (Plan › Block):
   one entry a session, logged ones first on their day, then what the plan still holds. */
extension TrainWeek {
    public struct Session: Equatable {
        public enum State: String { case done, now, ahead, missed }
        public var date: String
        /// "MON".
        public var day: String
        /// strength, run, cardio or mobility.
        public var kind: String
        public var title: String
        /// "60 min" and "4 lifts", either may be "".
        public var left: String, right: String
        public var state: State
        /// The logged session's timestamp, to open its page; the plan's slot otherwise.
        public var timestamp: String?
        public var slot: String?

        static func list(_ dates: [String], day: AppDay, records: RecordBag, content: EngineContent) -> [Session] {
            let u = Units(records), t = day.today
            let len = records.object("settings:trainingSetup")?.number("sessionLength")
            let logged = Dictionary(grouping: TrackSessions.all(records).map(\.sn)) { $0.string("date") ?? "" }
            var out: [Session] = []
            for (i, d) in dates.enumerated() {
                let name = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"][i % 7]
                let done = logged[d] ?? []
                for sn in done {
                    let w = TrackHistory.row(sn), m = TrackHistory.minutes(sn, content).m
                    let n = (sn.objects("exercises") ?? []).count
                    var right = ""
                    if let km = sn.number("distanceKm"), km > 0 { right = u.text("\(JS.str(km)) km") }
                    else if n > 0 { right = "\(n) lift\(n == 1 ? "" : "s")" }
                    out.append(Session(date: d, day: name, kind: w.type, title: w.name, left: m > 0 ? "\(JS.str(JS.round(m))) min" : "", right: right,
                                       state: .done, timestamp: w.timestamp, slot: nil))
                }
                for (slot, b) in SessionPlan.left(d, logged: done, records: records) {
                    let x = b.object("details") ?? JSONObject()
                    let kind = SessionPlan.kind(b)
                    var left = "", right = ""
                    if let blk = RecordBag.decode(.object(b), as: Block.self),
                       let m = TimeEstimate.estimate(blk, sessionLength: len, library: content.library), m > 0 { left = "\(JS.str(JS.round(m))) min" }
                    let lifts = (x.objects("exercises") ?? []).count, moves = (x.objects("stretches") ?? []).count
                    if let km = x.number("distanceKm"), km > 0 { right = u.text("\(JS.str(km)) km") }
                    else if lifts > 0 { right = "\(lifts) lift\(lifts == 1 ? "" : "s")" }
                    else if moves > 0 { right = "\(moves) move\(moves == 1 ? "" : "s")" }
                    out.append(Session(date: d, day: name, kind: kind, title: SessionPlan.title(b), left: left, right: right,
                                       state: d < t ? .missed : d == t ? .now : .ahead, timestamp: nil, slot: slot))
                }
            }
            return out
        }
    }
    /// The card the week opens on: today's, else the next one, else the last.
    public var openCard: Int {
        cards.firstIndex { $0.state == .now } ?? cards.firstIndex { $0.state == .ahead } ?? max(0, cards.count - 1)
    }
}

/// What a day's plan still holds.
enum SessionPlan {
    static func kind(_ b: JSONObject) -> String {
        let k = b.string("type") ?? "strength"
        return ["run", "cardio", "mobility"].contains(k) ? k : "strength"
    }
    static func title(_ b: JSONObject) -> String {
        if let t = b.object("details")?.string("title"), !t.isEmpty { return t }
        return PlannedWeek.title(b)
    }
    /// The day's planned blocks less the ones a logged session answers: one of the same kind
    /// first; a run may be answered on a machine.
    static func left(_ d: String, logged: [JSONObject], records: RecordBag) -> [(slot: String, block: JSONObject)] {
        var plan = ["am", "pm"].compactMap { s in records.object("weekplan:\(d):\(s)").map { (slot: s, block: $0) } }
            .filter { $0.block.string("type") != "rest" }
        for sn in logged {
            let k = sn.string("type") ?? "strength"
            let at = plan.firstIndex { kind($0.block) == k } ?? (k == "cardio" ? plan.firstIndex { kind($0.block) == "run" } : nil)
            if let at { plan.remove(at: at) }
        }
        return plan
    }
}

/// The block's sessions in order: logged, missed, planned, and for weeks not planned yet as many
/// as this week has.
public struct BlockRing: Equatable {
    public enum Mark: String { case done, missed, next, ahead, open }
    public struct Next: Equatable { public var number: Int, title: String, day: String }
    public var marks: [Mark] = []
    public var next: Next?
    public var done: Int { marks.filter { $0 == .done }.count }
    public init() {}

    public init(starts: [String], day: AppDay, records: RecordBag) {
        let t = day.today, thisWeek = Day.weekStart(t)
        let logged = Dictionary(grouping: TrackSessions.all(records).map(\.sn)) { $0.string("date") ?? "" }
        func week(_ s: String) -> [(mark: Mark, title: String, date: String)] {
            (0..<7).flatMap { i -> [(mark: Mark, title: String, date: String)] in
                let d = Day.shift(s, i), done = logged[d] ?? []
                return done.map { (Mark.done, TrackHistory.row($0).name, d) }
                    + SessionPlan.left(d, logged: done, records: records).map { (d < t ? Mark.missed : Mark.ahead, SessionPlan.title($0.block), d) }
            }
        }
        let usual = max(week(thisWeek).count, records.object("settings:trainingSetup")?.strings("availableDays")?.count ?? 0)
        for s in starts {
            let w = week(s)
            if w.isEmpty && s > thisWeek { marks += Array(repeating: .open, count: usual); continue }
            for x in w {
                var m = x.mark
                if m == .ahead && next == nil {
                    m = .next
                    let name = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][Day.weekdayMon0(x.date)]
                    next = Next(number: marks.count + 1, title: x.title, day: x.date == t ? "Today" : x.date == Day.shift(t, 1) ? "Tomorrow" : name)
                }
                marks.append(m)
            }
        }
    }
}

extension ShareCard {
    /// The day it is about, its kind (for the colours) and how many sessions have been logged.
    public func stamped(day: AppDay, records: RecordBag) -> ShareCard {
        var c = self
        let all = TrackSessions.all(records)
        c.number = all.count
        c.date = Self.longDay(day.today)
        c.kind = label == "New best" || seed == 3 ? "best" : all.last { $0.sn.string("date") == day.today }?.sn.string("type") ?? "strength"
        return c
    }
}
