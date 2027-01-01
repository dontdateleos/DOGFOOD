import Foundation
import Engine
import StoreCore

/* A planned run as Apple's Workout app takes it: a warm-up, the run itself (or its repeats) at its pace,
   and a cooldown. The app hands these to WorkoutKit (App/WatchRuns.swift); nothing here needs a watch. */
public struct WatchRun: Equatable {
    public enum Goal: Equatable { case km(Double), seconds(Double), open }
    public struct Step: Equatable {
        public var goal: Goal
        /// Minutes a kilometre; nil: any pace.
        public var pace: Double?
        /// A jog or a walk between repeats.
        public var easy: Bool
    }
    public var date: String, slot: String, title: String
    public var warmup: Goal?, cooldown: Goal?
    public var steps: [Step], times: Int

    /// The planned runs still to do, today and the six days after.
    public static func ahead(day: AppDay, records: RecordBag) -> [WatchRun] {
        (0..<7).map { Day.shift(day.today, $0) }.flatMap { d -> [WatchRun] in
            // A run answers a run, and a lift or a stretch only its own half of the day.
            let done = records.keys(prefix: "training:\(d):").compactMap { records.object($0) }.filter { !isCardio($0) }
            let plan = ["am", "pm"].compactMap { s in records.object("weekplan:\(d):\(s)").flatMap { make($0, date: d, slot: s) } }
            if done.filter({ $0.string("type") == "run" }).count >= plan.count { return [] }
            return plan.filter { r in
                LogSheet.startedAt(records, date: d, slot: r.slot) == nil && !done.contains { x in
                    let s = x.string("slot") ?? "", type = x.string("type")
                    return s == r.slot ? type != "mobility" : s.isEmpty && type != "mobility"
                }
            }
        }
    }

    static func make(_ b: JSONObject, date: String, slot: String) -> WatchRun? {
        guard b.string("type") == "run", let d = b.object("details") else { return nil }
        var r = WatchRun(date: date, slot: slot, title: SessionPlan.title(b), warmup: nil, cooldown: nil, steps: [], times: 1)
        func some(_ v: Double?) -> Double? { v.flatMap { $0 > 0 ? $0 : nil } }
        let pace = some(d.number("targetPace")), km = some(d.number("distanceKm"))
        if d.bool("walkRun") == true {
            // Five minutes' walk either side, as its notes say.
            let run = some(d.number("runIntervalSec")), walk = some(d.number("walkIntervalSec")), n = some(d.number("intervalReps"))
            if let run, let walk, let n {
                r.warmup = .seconds(300); r.cooldown = .seconds(300); r.times = Int(n)
                r.steps = [Step(goal: .seconds(run), pace: nil, easy: false), Step(goal: .seconds(walk), pace: nil, easy: true)]
            } else if let m = some(d.number("durationMin")) { r.steps = [Step(goal: .seconds(m * 60), pace: nil, easy: false)] }
            else { r.steps = [Step(goal: .open, pace: nil, easy: false)] }
            return r
        }
        if let p = d.object("reps"), let n = some(p.number("n")), let on = some(p.number("onSec")) {
            r.warmup = some(p.number("warmKm")).map { .km($0) }; r.cooldown = some(p.number("coolKm")).map { .km($0) }; r.times = Int(n)
            r.steps = [Step(goal: .seconds(on), pace: some(p.number("onPace")), easy: false)]
            if let off = some(p.number("offSec")) { r.steps.append(Step(goal: .seconds(off), pace: nil, easy: true)) }
            return r
        }
        guard let km else { r.steps = [Step(goal: .open, pace: pace, easy: false)]; return r }
        // Long enough to ease in and out of; a race is run as it comes.
        if km >= 4, d.string("runType") != "race" {
            r.warmup = .km(1); r.cooldown = .km(1)
            r.steps = [Step(goal: .km(JS.round((km - 2) * 100) / 100), pace: pace, easy: false)]
        } else { r.steps = [Step(goal: .km(km), pace: pace, easy: false)] }
        return r
    }

    /// The row's words: "Ready for Friday".
    public static func ready(_ date: String, today: String) -> String { "Ready for " + EaseOff.name(date, today: today) }
}
