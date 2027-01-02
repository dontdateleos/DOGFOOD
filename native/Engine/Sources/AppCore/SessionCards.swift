import Foundation
import Engine
import StoreCore

/* The week as sessions (Train › Week) and the block's sessions in order (Plan's tiles, Plan › Block):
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
        /// What is in it, for the card's list: the lifts, the run's figures or the moves.
        public var lines: [TodayCard.Line] = []
        /// The coach's words for the session.
        public var note = ""
        /// Mobility the planner placed, which starts as a guided flow. A match, a sport's training day and a
        /// session the coach wrote are stored as mobility too: they keep their own moves.
        public var flows = false
        /// Its little picture.
        public var stamp: Stamp? = nil

        /// One figure for a row: how far a run is, else how long it takes.
        public var brief: String { kind == "run" && !right.isEmpty ? right : left.isEmpty ? right : left }

        static func flows(_ b: JSONObject) -> Bool {
            guard SessionPlan.kind(b) == "mobility" else { return false }
            let d = b.object("details") ?? JSONObject()
            return ["sport", "planSessionId", "title"].allSatisfy { (d.string($0) ?? "").isEmpty }
        }

        /// A planned block's lines.
        static func lines(planned b: JSONObject, _ u: Units) -> [TodayCard.Line] {
            let x = b.object("details") ?? JSONObject()
            let rows: [TrainScreen.Row]
            switch SessionPlan.kind(b) {
            case "strength": rows = (x.objects("exercises") ?? []).map { .init(name: $0.string("name") ?? "", dose: TrainScreen.liftDose($0), sub: nil) }
            case "mobility": rows = TrainScreen.stretchRows(x)
            default: rows = TrainScreen.runRows(x, u)
            }
            return rows.filter { !$0.name.isEmpty }.map { .init(name: $0.name, dose: $0.dose) }
        }
        /// A logged session's lines: what was done.
        /// `all`: every session logged, for each lift against its last time.
        static func lines(logged sn: JSONObject, minutes: Double, _ u: Units, all: [JSONObject], content: EngineContent) -> [TodayCard.Line] {
            if let ex = sn.objects("exercises"), !ex.isEmpty {
                return WorkoutPage.lifts(sn, all, u, content).filter { !$0.name.isEmpty }.map { r in
                    var l = TodayCard.Line(name: r.name, dose: r.detail)
                    l.vs = r.vs.map { $0 == "same as last time" ? "Same" : $0 == "first time" ? "First time" : $0 }
                    return l
                }
            }
            if sn.string("type") == "mobility" { return TrainScreen.stretchRows(sn).map { .init(name: $0.name, dose: $0.dose) } }
            var out: [TodayCard.Line] = []
            if let km = sn.number("distanceKm"), km > 0 { out.append(.init(name: "Distance", dose: u.text("\(JS.str(km)) km"))) }
            if minutes > 0 { out.append(.init(name: "Time", dose: "\(JS.str(JS.round(minutes))) min")) }
            if sn.string("type") == "run", let p = u.pace(km: sn.number("distanceKm"), minutes: minutes) { out.append(.init(name: "Pace", dose: p)) }
            if sn.string("type") == "cardio" {
                if let word = CardioKind.of(sn.string("machine")).level, let lv = sn.number("level"), lv > 0 { out.append(.init(name: word, dose: JS.str(lv))) }
                if let k = sn.number("kcal"), k > 0 { out.append(.init(name: "Calories", dose: "\(JS.str(JS.round(k))) kcal")) }
            }
            return out
        }

        static func list(_ dates: [String], day: AppDay, records: RecordBag, content: EngineContent) -> [Session] {
            let u = Units(records), t = day.today
            let week = WeekCount(dates, today: t, records: records)
            var out: [Session] = []
            let all = TrackSessions.all(records).map(\.sn)
            for (i, d) in dates.enumerated() {
                let name = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"][i % 7]
                for sn in week.logged(on: d) {
                    let w = TrackHistory.row(sn), m = TrackHistory.minutes(sn, content).m
                    let n = (sn.objects("exercises") ?? []).count
                    var right = ""
                    if let km = sn.number("distanceKm"), km > 0 { right = u.text("\(JS.str(km)) km") }
                    else if n > 0 { right = "\(n) lift\(n == 1 ? "" : "s")" }
                    out.append(Session(date: d, day: name, kind: w.type, title: w.name, left: m > 0 ? "\(JS.str(JS.round(m))) min" : "", right: right,
                                       state: .done, timestamp: w.timestamp, slot: nil, lines: lines(logged: sn, minutes: m, u, all: all, content: content), stamp: Stamp.of(sn, kind: w.type, title: w.name)))
                }
                for p in week.watched(on: d) {
                    out.append(Session(date: d, day: name, kind: p.kind, title: SessionPlan.title(p.block), left: "", right: "", state: .done, timestamp: nil, slot: p.slot, lines: lines(planned: p.block, u), stamp: Stamp.of(p.block, kind: p.kind, title: SessionPlan.title(p.block))))
                }
                for p in week.left(on: d) {
                    let b = p.block, slot = p.slot, kind = p.kind
                    let x = b.object("details") ?? JSONObject()
                    var left = "", right = ""
                    if let blk = RecordBag.decode(.object(b), as: Block.self),
                       let m = TimeEstimate.estimate(blk, sessionLength: DayLength.minutes(on: d, records: records), library: content.library), m > 0 { left = "\(JS.str(JS.round(m))) min" }
                    let lifts = (x.objects("exercises") ?? []).count, moves = (x.objects("stretches") ?? []).count
                    if let km = x.number("distanceKm"), km > 0 { right = u.text("\(JS.str(km)) km") }
                    else if lifts > 0 { right = "\(lifts) lift\(lifts == 1 ? "" : "s")" }
                    else if moves > 0 { right = "\(moves) move\(moves == 1 ? "" : "s")" }
                    out.append(Session(date: d, day: name, kind: kind, title: SessionPlan.title(b), left: left, right: right,
                                       state: d < t ? .missed : d == t ? .now : .ahead, timestamp: nil, slot: slot, lines: lines(planned: b, u), note: PersonalSync.note(b), flows: flows(b), stamp: Stamp.of(b, kind: kind, title: SessionPlan.title(b))))
                }
            }
            return out
        }
    }
    /// The card the week opens on: today's, else the next one, else the last.
    public var openCard: Int {
        cards.firstIndex { $0.state == .now } ?? cards.firstIndex { $0.state == .ahead } ?? max(0, cards.count - 1)
    }
    /// How many sessions the week holds, done and still planned: a day can have two.
    public var sessionsPlanned: Int { max(cards.count, workouts) }
}

/// A planned block's kind and name.
enum SessionPlan {
    static func kind(_ b: JSONObject) -> String {
        let k = b.string("type") ?? "strength"
        return ["run", "cardio", "mobility"].contains(k) ? k : "strength"
    }
    static func title(_ b: JSONObject) -> String {
        if let t = b.object("details")?.string("title"), !t.isEmpty { return t }
        return PlannedWeek.title(b)
    }
}

/// The block's sessions in order: logged, missed, planned, and for weeks not planned yet as many
/// as this week has.
public struct BlockRing: Equatable {
    public enum Mark: String { case done, missed, next, ahead, open }
    public struct Next: Equatable { public var number: Int, title: String, day: String }
    public var marks: [Mark] = []
    /// The same marks, a list for each week of the block.
    public var weeks: [[Mark]] = []
    public var next: Next?
    public var done: Int { marks.filter { $0 == .done }.count }
    public init() {}

    public init(starts: [String], day: AppDay, records: RecordBag) {
        let t = day.today, thisWeek = Day.weekStart(t)
        func week(_ s: String) -> [(mark: Mark, title: String, date: String)] {
            let dates = (0..<7).map { Day.shift(s, $0) }
            let w = WeekCount(dates, today: t, records: records)
            return dates.flatMap { d -> [(mark: Mark, title: String, date: String)] in
                w.logged(on: d).map { (Mark.done, TrackHistory.row($0).name, d) }
                    + w.watched(on: d).map { (Mark.done, SessionPlan.title($0.block), d) }
                    + w.left(on: d).map { (d < t ? Mark.missed : Mark.ahead, SessionPlan.title($0.block), d) }
            }
        }
        let usual = max(week(thisWeek).count, records.object("settings:trainingSetup")?.strings("availableDays")?.count ?? 0)
        for s in starts {
            let w = week(s)
            let from = marks.count
            defer { weeks.append(Array(marks[from...])) }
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
