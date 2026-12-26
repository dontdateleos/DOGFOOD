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
        /// Today's weight as it reads ("85 kg"), and where it came from (WhyLine), for a planned lift.
        public var weight: String? = nil, why: String? = nil
    }
    public struct Line: Equatable {
        /// One tick per set.
        public var ticks: Int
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
    /// Back after three weeks or more with a lift planned: Train's top says so (WelcomeBack).
    public var welcome: WelcomeBack? = nil

    public init(_ t: Today) {
        dateLine = t.day.dateLine
        sessionType = t.sessionType
        title = t.title
        let empty = t.block == nil
        let done = t.anyLoggedKey != nil
        let resume = !done && !empty ? t.underWayAtMs.map { t.day.clock($0) } : nil
        state = done ? .done : resume != nil ? .inProgress : empty ? .empty : .planned
        label = done ? "Today \u{00B7} done" : resume != nil ? "Today \u{00B7} in progress"
            : empty ? "Today \u{00B7} nothing planned" : "Today\u{2019}s session"
        // The minutes: the session estimate, as Today's head-est.
        var mins: String? = nil
        if let b = t.block, let blk = RecordBag.decode(.object(b), as: Block.self) {
            let len = DayLength.minutes(on: t.day.today, records: t.records)
            if let m = TimeEstimate.estimate(blk, sessionLength: len, library: t.content.library) { mins = JS.str(JS.round(m)) }
        }
        minutes = mins
        if state == .planned, let m = mins {
            bigMinutes = m
            let ex = t.plannedExercises
            let n = min(80, ex.reduce(0) { $0 + Whole.int($1.number("sets") ?? 1, 1...10) })
            line = ex.isEmpty ? nil : Line(ticks: n, left: "\(ex.count) exercise\(ex.count == 1 ? "" : "s")", right: "\(n) set\(n == 1 ? "" : "s")")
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
                let dose = Self.liftDose(e)
                let s = t.suggestion(e, focusKey: focus)
                let lastW = s.history.first?.weight.flatMap { $0 > 0 ? $0 : nil }
                var sub: String? = nil, weight: String? = nil
                if let tw0 = s.pg.weight ?? e.number("coachKg") {
                    // In lb, on a weight the plates make (as the log sheet fills it).
                    let tw = u.liftKg(tw0)
                    let arr = s.pg.action == "add_weight" ? " \u{2191}" : s.pg.action == "reset" ? " \u{2193}" : ""
                    let dl = lastW.map { u.lb ? JS.round((u.shownWeight(tw) - u.shownWeight($0)) * 10) / 10 : JS.round((tw - $0) * 100) / 100 }
                    let tail = e.number("todayKg") != nil ? " \u{00B7} today only" : s.injuryLighter ? " \u{00B7} lighter for injury"
                        : dl == nil ? "" : dl == 0 ? " \u{00B7} same as last" : " \u{00B7} \(dl! > 0 ? "+" : "\u{2212}")\(JS.str(abs(dl!))) vs last"
                    weight = u.lb ? u.weight(tw) : JS.str(tw) + " kg"
                    sub = "\(weight!)\(arr)\(tail)"
                } else if s.pg.bodyweight { sub = "Bodyweight" }
                else if let l = lastW { sub = u.text("last \(JS.str(l)) kg") }
                // A skill row has no weight to explain.
                let why = PersonalSync.why(e.bool("isSkillWork") == true ? nil : s.pg.why?.line(u), e)
                rows.append(Row(name: e.string("name") ?? "", dose: dose, sub: sub, weight: weight, why: why))
            }
            welcome = WelcomeBack(t)
        } else if let b = t.block, state != .done, b.string("type") == "run" {
            rows = Self.runRows(t.details, Units(t.records))
        } else if let b = t.block, state != .done, b.string("type") == "mobility" {
            let all = Self.stretchRows(t.details)
            // A match brings its whole warm-up and wind-down: the first few, and how many more.
            let shown = all.count > 8 ? 7 : all.count
            rows = Array(all.prefix(shown))
            if all.count > shown { rows.append(Row(name: "\(all.count - shown) more", dose: "", sub: nil)) }
        }
    }

    /// A planned lift's sets and reps: "5 \u{00D7} 3\u{2013}6".
    static func liftDose(_ e: JSONObject) -> String {
        let sets = e.number("sets").map(JS.str) ?? ""
        let rl = e.number("repLow"), rh = e.number("repHigh")
        let reps = rl.map { l in rh.map { $0 != l ? "\(JS.str(l))\u{2013}\(JS.str($0))" : JS.str(l) } ?? JS.str(l) } ?? ""
        return !sets.isEmpty && !reps.isEmpty ? "\(sets) \u{00D7} \(reps)" : (e.string("prescription") ?? "")
    }
    static func stretchRows(_ d: JSONObject) -> [Row] {
        (d.objects("stretches") ?? []).filter { !($0.string("name") ?? "").isEmpty }
            .map { Row(name: $0.string("name") ?? "", dose: stretchDose($0), sub: nil) }
    }
    /// A planned run: how far, how fast, and its efforts or strides.
    static func runRows(_ d: JSONObject, _ u: Units) -> [Row] {
        var out: [Row] = []
        if let km = d.number("distanceKm"), km > 0 { out.append(Row(name: "Distance", dose: u.text("\(JS.str(km)) km"), sub: nil)) }
        // A coach's run may come with a time (the planner's own never does).
        if let m = d.number("durationMin"), m > 0 { out.append(Row(name: "Time", dose: "\(JS.str(m)) min", sub: nil)) }
        if let r = d.object("reps"), let n = r.number("n"), n > 0 {
            let on = r.number("onSec") ?? 0
            let each = on > 0 ? " \u{00D7} " + (on.truncatingRemainder(dividingBy: 60) == 0 ? "\(JS.str(on / 60)) min" : "\(JS.str(on)) s") : ""
            out.append(Row(name: r.string("kind") == "hills" ? "Hills" : "Efforts", dose: JS.str(n) + each, sub: nil))
            if let p = r.number("onPace"), p > 0 { out.append(Row(name: "Effort pace", dose: u.text(HealthMerge.pace(1, p)), sub: nil)) }
        } else if let p = d.number("targetPace"), p > 0 { out.append(Row(name: "Pace", dose: u.text(HealthMerge.pace(1, p)), sub: nil)) }
        if let s = d.object("strides"), let n = s.number("n"), n > 0 { out.append(Row(name: "Strides", dose: "\(JS.str(n)) \u{00D7} \(JS.str(s.number("sec") ?? 20)) s", sub: nil)) }
        return out
    }
    static func stretchDose(_ x: JSONObject) -> String {
        let n = JS.str(max(1, x.number("sets") ?? 1)), side = x.bool("perSide") == true ? "/side" : ""
        if let r = x.number("reps"), r > 0 { return "\(n) \u{00D7} \(JS.str(r))" + side }
        if let h = x.number("holdSeconds"), h > 0 { return "\(n) \u{00D7} \(JS.str(h)) s" + side }
        return ""
    }
}
