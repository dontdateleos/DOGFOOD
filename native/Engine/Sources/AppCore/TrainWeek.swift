import Foundation
import Engine
import StoreCore

/* Train › Week (the old app's Studio Week view): this calendar week's sets against the same days
   last week (stTrainHero), sets a day for 14 days, the seven-day strip from the week board, one
   line of totals (s2-wkstats), the training streak (moved here from Recover) and the Weekly focus row. A day is done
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
            byDay[d, default: 0] += Whole.int(s)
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
        var out: [Day] = []
        let inp = readings?.inputs ?? Readings.inputs(day: day, records: records, content: content)
        let perf = Performance.forDates(dates, inp, plan: Readings.planLookup(records))
        for (i, d) in dates.enumerated() {
            let b = blocks[i]
            let score = perf[d]?.last?.score
            let isDone = score != nil
            let none = b.isEmpty && !isDone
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
        days = out
        cards = Session.list(dates, day: day, records: records, content: content)
        streak = RecoverScreen.trainStreakLine(records, day)

        var n = 0, mins = 0.0, ss = 0.0
        for sn in all where dates.contains(sn.string("date") ?? "") {
            n += 1; mins += TrackHistory.minutes(sn, content).m
            ss += (sn.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
        }
        workouts = n + cards.filter { $0.state == .done && $0.timestamp == nil }.count; minutes = Whole.int(mins.rounded()); weekSets = Whole.int(ss)

        let p = PlanBridge.planner(records, content: content, today: t)
        if let bi = BuildScreen.blockInfo(p, records: records, date: t) { focusTitle = bi.title }
        else {
            let pos = p.position(t)
            focusTitle = pos.weekInBlock > 0 ? "Week \(pos.weekInBlock) of \(pos.length)" : "This week"
        }
    }

    /// CELEBRATE: every planned session of this week is done (WeekCount), said the day it happens
    /// (or the day after). The Monday names the week (celebrated:week:<monday>).
    public static func weekDone(day: AppDay, records: RecordBag) -> String? {
        let t = day.today, ws = Engine.Day.weekStart(t)
        let w = WeekCount((0..<7).map { Engine.Day.shift(ws, $0) }, today: t, records: records)
        guard w.allDone, let last = w.lastAnswered, last >= Engine.Day.shift(t, -1) else { return nil }
        return ws
    }

    /// trainIns.
    public var insight: String {
        if sets == 0 && lastWeek == 0 { return "No sessions yet. Log one and this week adds up." }
        let planned = sessionsPlanned, of = planned > workouts
        let ns = "\(workouts)" + (of ? " of \(planned)" : "") + " session\((of ? planned : workouts) == 1 ? "" : "s") this week."
        if sets == lastWeek { return "Same as last week so far. " + ns }
        return (sets > lastWeek ? "Up " : "Down ") + "\(abs(sets - lastWeek)) sets on last week so far. " + ns
    }

    /// Session done's line for the week: "2 of 4 sessions done this week."
    public var doneLine: String {
        let planned = sessionsPlanned, of = planned > workouts
        return "\(workouts)" + (of ? " of \(planned)" : "") + " session\((of ? planned : workouts) == 1 ? "" : "s") done this week."
    }

    /// Train's line for the week: "1 of 4 done this week", and what was missed. Empty with nothing planned or done.
    public var weekLine: String {
        guard sessionsPlanned > 0 else { return "" }
        let missed = cards.filter { $0.state == .missed }.count
        return "\(workouts) of \(sessionsPlanned) done" + (missed > 0 ? " \u{00B7} \(missed) missed" : " this week")
    }

    /// What comes after the session Train leads with: the rest of today's (by their place in the day), then the days ahead.
    public func upNext(today: String, lead: Int?, limit: Int = 2) -> [Session] {
        let mine = sessions(on: today).enumerated().filter { $0.offset != lead && $0.element.state == .now }.map(\.element)
        return Array((mine + cards.filter { $0.state == .ahead && $0.date > today }).prefix(limit))
    }

    /// The totals line: "1 of 3 sessions · 52 min · 7 sets".
    public var statsLine: String {
        let planned = sessionsPlanned, of = planned > workouts
        return "\(workouts)" + (of ? " of \(planned)" : "") + " session\((of ? planned : workouts) == 1 ? "" : "s")"
            + (minutes > 0 ? " \u{00B7} \(minutes) min" : "") + (weekSets > 0 ? " \u{00B7} \(weekSets) sets" : "")
    }
}
