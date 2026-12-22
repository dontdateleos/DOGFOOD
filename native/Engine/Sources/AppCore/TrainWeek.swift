import Foundation
import Engine
import StoreCore

/* Train › Week (the old app's Studio Week view): this calendar week's sets against the same days
   last week (stTrainHero), sets a day for 14 days, the seven-day strip from the week board, one
   line of totals (s2-wkstats), the training streak (moved here from Recover) and the Weekly focus row with done out of planned. A day is done
   when a session on it has a Performance score (performanceForDates), as the old app's week board
   marks it; a session that could not be scored leaves the day as planned or rest. */
public struct TrainWeek: Equatable {
    public enum State: String, Equatable { case done, now, plan, rest }
    public struct Day: Equatable {
        public var date: String, name: String, state: State, kinds: [String], today: Bool
        /// The day's Performance score (the later session's, with two), when it was scored.
        public var score: Int? = nil
    }
    public var sets: Int
    public var lastWeek: Int
    public var sessions: Int
    public var bars: [Int]
    public var days: [Day]
    /// A card a session (SessionCards.swift).
    public var cards: [Session]
    public var workouts: Int
    public var planned: Int
    public var done: Int
    public var minutes: Int
    public var weekSets: Int
    public var focusTitle: String
    /// "3-week streak · 1 of 2 sessions this week" (RecoverScreen.trainStreak, paused weeks too).
    public var streak: String
    public var isEmpty: Bool { sets == 0 && lastWeek == 0 }

    /// `readings`: this morning's readings of the same records, when already worked out (their inputs are read).
    public init(day: AppDay, records: RecordBag, content: EngineContent, readings: Readings? = nil) {
        let t = day.today
        var byDay: [String: Int] = [:], sess: [String: Int] = [:]
        var all: [JSONObject] = []
        for k in records.keys(prefix: "training:") {
            let parts = k.split(separator: ":")
            guard parts.count >= 2, let rec = records.object(k) else { continue }
            let d = String(parts[1])
            let s = (rec.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
            byDay[d, default: 0] += Int(s)
            sess[d, default: 0] += 1
            all.append(rec)
        }
        bars = (0..<14).reversed().map { byDay[Engine.Day.shift(t, -$0)] ?? 0 }
        let ws = Engine.Day.weekStart(t)
        let dates = (0..<7).map { Engine.Day.shift(ws, $0) }
        var wk = 0, pw = 0, ns = 0
        for d in dates where d <= t { wk += byDay[d] ?? 0; ns += sess[d] ?? 0; pw += byDay[Engine.Day.shift(d, -7)] ?? 0 }
        sets = wk; lastWeek = pw; sessions = ns

        // The week board: a mark a planned session, rest where the plan left a gap.
        let blocks = dates.map { d in ["am", "pm"].compactMap { records.object("weekplan:\(d):\($0)") } }
        let programmed = blocks.contains { !$0.isEmpty }
        let names = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
        var pl = 0, dn = 0
        var out: [Day] = []
        let inp = readings?.inputs ?? Readings.inputs(day: day, records: records, content: content)
        let perf = Performance.forDates(dates, inp, plan: Readings.planLookup(records))
        for (i, d) in dates.enumerated() {
            let b = blocks[i]
            let score = perf[d]?.last?.score
            let isDone = score != nil
            let none = b.isEmpty && !isDone
            if !none || isDone { pl += 1 }
            if isDone { dn += 1 }
            let kinds = b.map { blk -> String in
                switch blk.string("type") {
                case "run": return "run"
                case "mobility": return blk.object("details")?.string("sport") != nil ? "strength" : "mobility"
                default: return "strength"
                }
            }
            let state: State = isDone ? .done : (d == t ? .now : (none ? .rest : .plan))
            out.append(Day(date: d, name: names[i], state: state, kinds: programmed || !b.isEmpty ? kinds : [], today: d == t, score: score))
        }
        days = out; planned = pl; done = dn
        cards = Session.list(dates, day: day, records: records, content: content)
        streak = RecoverScreen.trainStreakLine(records, day)

        var n = 0, mins = 0.0, ss = 0.0
        for sn in all where dates.contains(sn.string("date") ?? "") {
            n += 1; mins += sn.number("durationMin") ?? 0
            ss += (sn.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
        }
        workouts = n; minutes = Int(mins.rounded()); weekSets = Int(ss)

        let p = PlanBridge.planner(records, content: content, today: t)
        if let bi = BuildScreen.blockInfo(p, records: records, date: t) { focusTitle = bi.title }
        else {
            let pos = p.position(t)
            focusTitle = pos.weekInBlock > 0 ? "Week \(pos.weekInBlock) of \(pos.length)" : "This week"
        }
    }

    /// CELEBRATE: every planned day of this week has a session, said the day it happens (or the
    /// day after). The Monday names the week (celebrated:week:<monday>).
    public static func weekDone(day: AppDay, records: RecordBag) -> String? {
        let t = day.today, ws = Engine.Day.weekStart(t)
        let dates = (0..<7).map { Engine.Day.shift(ws, $0) }
        let planned = Set(dates.filter { d in ["am", "pm"].contains { records["weekplan:\(d):\($0)"] != nil } })
        var done = Set<String>()
        for k in records.keys(prefix: "training:") {
            let parts = k.split(separator: ":")
            if parts.count >= 2, dates.contains(String(parts[1])), !(records.object(k).map(isCardio) ?? false) { done.insert(String(parts[1])) }
        }
        return Celebration.weekAllPlannedDone(planned: planned, done: done, today: t, yesterday: Engine.Day.shift(t, -1)) ? ws : nil
    }

    /// trainIns.
    public var insight: String {
        if sets == 0 && lastWeek == 0 { return "No sessions yet. Log one and this week adds up." }
        let planned = sessionsPlanned, of = planned > sessions
        let ns = "\(sessions)" + (of ? " of \(planned)" : "") + " session\((of ? planned : sessions) == 1 ? "" : "s") this week."
        if sets == lastWeek { return "Same as last week so far. " + ns }
        return (sets > lastWeek ? "Up " : "Down ") + "\(abs(sets - lastWeek)) sets on last week so far. " + ns
    }

    /// The totals line: "1 of 3 sessions · 52 min · 7 sets".
    public var statsLine: String {
        let planned = sessionsPlanned, of = planned > workouts
        return "\(workouts)" + (of ? " of \(planned)" : "") + " session\((of ? planned : workouts) == 1 ? "" : "s") \u{00B7} \(minutes) min \u{00B7} \(weekSets) sets"
    }
}
