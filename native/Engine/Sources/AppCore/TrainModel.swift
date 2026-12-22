import Foundation
import Engine
import StoreCore

/* The Train screen (the old app's Workouts tab, Today view): the session card and the planned
   lifts under it. Copy and states as the old app's Studio card (stSessHero) and its workout
   preview (previewWorkout). */
public struct TrainScreen: Equatable {
    public enum State: String, Equatable { case planned, inProgress, done, empty }
    public struct Row: Equatable {
        public var name: String, dose: String, sub: String?
    }
    public struct Line: Equatable {
        /// One tick per set; `tall` starts each exercise.
        public var tall: [Bool]
        public var left: String, right: String
    }

    public var dateLine: String
    public var state: State
    public var label: String
    public var title: String
    /// A planned session's minutes, shown big ("45"), with its line of ticks.
    public var bigMinutes: String?
    /// About how long the planned session takes, whatever its state.
    public var minutes: String?
    public var line: Line?
    public var caption: String?
    public var button: String
    public var sessionType: String
    public var heading: String?
    public var rows: [Row]

    public init(_ t: Today) {
        dateLine = t.day.dateLine
        sessionType = t.sessionType
        title = t.title
        let empty = t.block == nil
        let done = t.anyLoggedKey != nil
        let resume = !done && !empty ? t.startedAtMs.map { t.day.clock($0) } : nil
        state = done ? .done : resume != nil ? .inProgress : empty ? .empty : .planned
        label = done ? "Today \u{00B7} done" : resume != nil ? "Today \u{00B7} in progress"
            : empty ? "Today \u{00B7} nothing planned" : "Today\u{2019}s session"
        // The minutes: the session estimate, as Today's head-est.
        var mins: String? = nil
        if let b = t.block, let blk = RecordBag.decode(.object(b), as: Block.self) {
            let len = t.records.object("settings:trainingSetup")?.number("sessionLength")
            if let m = TimeEstimate.estimate(blk, sessionLength: len, library: t.content.library) { mins = JS.str(JS.round(m)) }
        }
        minutes = mins
        if state == .planned, let m = mins {
            bigMinutes = m
            let ex = t.plannedExercises
            var tall: [Bool] = []
            for e in ex { let k = max(1, min(10, Int(e.number("sets") ?? 1))); for q in 0..<k where tall.count < 80 { tall.append(q == 0) } }
            line = ex.isEmpty ? nil : Line(tall: tall, left: "\(ex.count) exercise\(ex.count == 1 ? "" : "s")", right: "\(tall.count) set\(tall.count == 1 ? "" : "s")")
        }
        switch state {
        case .done: caption = "Saved. Nice work."; button = "Edit"
        case .inProgress: caption = "Started at \(resume!). Pick up where you left off."; button = "Resume"
        case .empty: caption = "Nothing planned for today. Log what you do and it counts."
            button = ["strength": "Log lift", "run": "Log run", "cardio": "Log cardio", "mobility": "Log it"][t.sessionType] ?? "Log it"
        case .planned: caption = nil; button = "Start"
        }
        // The planned lifts, with the weight the progression aims for.
        rows = []
        heading = nil
        if t.block?.string("type") == "strength", !t.plannedExercises.isEmpty, state != .done {
            heading = "The session"
            let focus = t.details.string("plannedFocus")
            let u = Units(t.records)
            for e in t.plannedExercises {
                let sets = e.number("sets").map(JS.str) ?? ""
                let rl = e.number("repLow"), rh = e.number("repHigh")
                let reps = rl.map { l in rh.map { $0 != l ? "\(JS.str(l))\u{2013}\(JS.str($0))" : JS.str(l) } ?? JS.str(l) } ?? ""
                let dose = !sets.isEmpty && !reps.isEmpty ? "\(sets) \u{00D7} \(reps)" : (e.string("prescription") ?? "")
                let s = t.suggestion(e, focusKey: focus)
                let lastW = s.history.first?.weight.flatMap { $0 > 0 ? $0 : nil }
                var sub: String? = nil
                if let tw0 = s.pg.weight ?? e.number("coachKg") {
                    // In lb, on a weight the plates make (as the log sheet fills it).
                    let tw = u.liftKg(tw0)
                    let arr = s.pg.action == "add_weight" ? " \u{2191}" : s.pg.action == "reset" ? " \u{2193}" : ""
                    let dl = lastW.map { u.lb ? JS.round((u.shownWeight(tw) - u.shownWeight($0)) * 10) / 10 : JS.round((tw - $0) * 100) / 100 }
                    let tail = s.injuryLighter ? " \u{00B7} lighter for injury"
                        : dl == nil ? "" : dl == 0 ? " \u{00B7} same as last" : " \u{00B7} \(dl! > 0 ? "+" : "\u{2212}")\(JS.str(abs(dl!))) vs last"
                    sub = "\(u.lb ? u.weight(tw) : JS.str(tw) + " kg")\(arr)\(tail)"
                } else if s.pg.bodyweight { sub = "Bodyweight" }
                else if let l = lastW { sub = u.text("last \(JS.str(l)) kg") }
                rows.append(Row(name: e.string("name") ?? "", dose: dose, sub: sub))
            }
        }
    }
}
