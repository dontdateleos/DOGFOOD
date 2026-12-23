import Foundation
import Engine
import StoreCore

/* WHY THIS WEIGHT: one short line under a planned lift, on Train and in the log sheet. The reason
   is the one the rule gave when it chose the weight (Progression.Suggestion.why, then
   Today.suggestion's own for today-only changes, injuries and the coach); this file only words it,
   in kg or lb. Each line stays under about 45 characters. */
extension Progression.Why {
    public func line(_ u: Units) -> String {
        func n(_ v: Double) -> String { JS.str(JS.round(v * 100) / 100) }
        /// A change in weight: "2.5 kg", "5 lb".
        func by(_ kg: Double) -> String { u.lb ? Units.round1(u.shownWeight(abs(kg))) + " lb" : n(abs(kg)) + " kg" }
        switch self {
        case .first: return "First time. Start light and find it."
        case .top(let reps, let d): return "All sets at \(n(reps)) last time. Up \(by(d))."
        case .spare(let d): return "Reps left over last time. Up \(by(d))."
        case .over(let reps, let to): return "\(n(reps)) reps a set last time. Up to \(u.weight(to))."
        case .under(let reps, let d): return "\(n(reps)) reps was under the range. Down \(by(d))."
        case .repsFirst(let need): return "Next jump is big. Get \(n(need)) reps a set first."
        case .addReps(let top): return "Same as last time. Add reps toward \(n(top))."
        case .pushReps: return "Same as last time. You had reps left."
        case .nearFailure: return "Same as last time. It was close to failure."
        case .asked(let kg): return "You asked for \(u.weight(kg)) last time."
        case .afterBreak(let was, let reps):
            return "You did \(u.weightNumber(was))\(reps.map { " \u{00D7} " + n($0) } ?? " \(u.w)"). Down for the break."
        case .asBefore: return "Your weight from before the break."
        case .unseen(let weeks): return "Not done for \(n(weeks)) weeks. A little lighter."
        case .newBlock: return "New block. Your working weight to start."
        case .wayBack(let old, let d):
            return "On the way back to \(u.weight(old)). " + (d.map { "Up \(by($0))." } ?? "Log your reps.")
        case .backAt(let old): return "Back to your \(u.weight(old)) from before the break."
        case .easyWeek: return "Easy week. Same weight, fewer sets."
        case .stuck(let sessions, let reset):
            return "Stuck for \(n(sessions)) sessions. " + (reset ? "Down to build back." : "Try another version.")
        case .fast(let d): return "Every rep stayed fast. Up \(by(d))."
        case .slow(let d): return "Reps slowed last time. Down \(by(d))."
        case .speedHeld: return "Same as last time. Speed only just held."
        case .cleanReps(let need): return "Same as last time. Get \(n(need)) clean reps a set."
        case .logReps: return "Same as last time. Log your reps to move up."
        case .beat(let best, let unit): return "Beat \(n(best)) \(unit), your best so far."
        case .best(let last, let best, let unit): return "\(n(last)) \(unit) last time. Your best is \(n(best)) \(unit)."
        case .record: return "Record your best to start tracking it."
        case .bodyReps(let top): return "Bodyweight. Add reps toward \(n(top))."
        case .bodyTop(let reps): return "All sets at \(n(reps)). Add load or make it harder."
        case .today(let lower): return lower ? "Down for today\u{2019}s Charge." : "Up for today\u{2019}s Charge."
        case .injury: return "Lighter while the injury settles."
        case .coach: return "Your coach set this weight."
        case .test: return "Test day. This is the weight to try."
        }
    }
    /// The line for a weight changed by hand on the log sheet.
    public static let ownEdit = "Your own weight today."
}

/* WELCOME BACK: Train's top when the last lifting session was three weeks or more ago (the break
   rule's own line, Progression.reintroBreakDays) and a lift is planned today. It says how long it
   has been, how much lighter the rule starts today's lifts and about how long the quick way back
   takes, and offers the weights from before the break for this one session instead. Gone once
   today's lift is saved. */
public struct WelcomeBack: Equatable {
    public static let key = "settings:breakOverride"
    /// Days since the last lifting session, and its date.
    public var days: Int
    public var since: String
    /// Today's weights as a share of the ones before the break, to the nearest 5 (nil: none of
    /// today's lifts has a weight from before).
    public var percent: Int?
    /// About how long the quick way back takes, in days.
    public var backDays: Int?
    /// "As planned" was chosen for today: the weights from before the break.
    public var asBefore: Bool
    /// The session is under way: one button, Resume.
    public var started: Bool
    var today: String

    public let label = "Welcome back"
    public var figure: String { "\(days) day\(days == 1 ? "" : "s") off" }
    public var line: String {
        guard let p = percent, p < 100, let b = backDays else { return "Ease in today. Your weights come back quickly." }
        return "Start at about \(p)% of your old weights. You will be back to them in \(Self.span(b))."
    }
    /// "about a week", "two weeks or so", "about 3 weeks".
    static func span(_ days: Int) -> String {
        let w = Double(days) / 7
        return w < 1.5 ? "about a week" : w < 2.5 ? "two weeks or so" : "about \(Whole.int(w.rounded())) weeks"
    }

    /// How often a lift comes round when nothing says otherwise, and the limits on what its history says.
    static let gapDays = 7.0, gapLimits = (low: 2.0, high: 14.0)

    /// Nil unless today holds a lift not yet saved and the last one was `reintroBreakDays` or more ago.
    public init?(_ t: Today) {
        let day = t.day.today
        guard t.sessionType == "strength", t.block?.string("type") == "strength", t.anyLoggedKey == nil,
              !t.liftSessions.contains(where: { $0.type == "strength" && $0.date == day }),
              let last = t.liftSessions.filter({ $0.type == "strength" && $0.date < day }).map(\.date).max() else { return nil }
        let off = Day.between(last, day)
        guard Double(off) >= Progression.reintroBreakDays else { return nil }
        days = off; since = last; today = day
        asBefore = t.records.object(Self.key)?.string("date") == day
        started = t.underWay
        // What the break rule gives each of today's lifts, against the weight it was on before.
        let focus = t.details.string("plannedFocus")
        var shares: [Double] = [], gaps: [Double] = []
        for e in t.plannedExercises {
            let s = t.suggestion(e, focusKey: focus, asBeforeBreak: false)
            guard case .afterBreak(let was, _)? = s.pg.why, was > 0, let to = s.pg.weight, to > 0 else { continue }
            shares.append(to / was)
            let dates = s.history.prefix(4).compactMap(\.date)
            gaps += zip(dates, dates.dropFirst()).map { Double(Day.between($1, $0)) }.filter { $0 > 0 }
        }
        guard !shares.isEmpty else { percent = nil; backDays = nil; return }
        let share = shares.reduce(0, +) / Double(shares.count)
        percent = Whole.int((share * 20).rounded()) * 5
        // The quick way back (Progression.comebackHalfStep a session, the step one good sign earns),
        // at the pace these lifts came round before the break.
        var steps = 0, at = share
        while at < 0.999 && steps < 12 { at *= 1 + Progression.comebackHalfStep; steps += 1 }
        let sorted = gaps.sorted()
        let gap = sorted.isEmpty ? Self.gapDays : min(Self.gapLimits.high, max(Self.gapLimits.low, sorted[sorted.count / 2]))
        backDays = Whole.int((Double(max(1, steps)) * gap).rounded())
    }

    /// Start lighter (what the rule gives) or As planned (the weights from before, this session only).
    public func choose(asPlanned: Bool, records: RecordBag) -> [RecordWrite] {
        if asPlanned {
            return [(key: Self.key, value: .object(JSONObject([("date", .string(today)), ("since", .string(since)), ("days", .number(Double(days)))])))]
        }
        return records[Self.key] == nil ? [] : [(key: Self.key, value: nil)]
    }

    /// Screenshots (-PMScreen welcomeback), made-up data: the sample as it would be after `days` off
    /// lifting. Its lifting sessions of those days, today's draft and its injuries go, and three
    /// made-up weekly sessions of today's lifts stand before the break.
    public static func demo(_ t: Today, days: Int = 24) -> [RecordWrite] {
        let records = t.records, day = t.day
        let from = Day.shift(day.today, -days)
        var out: [RecordWrite] = records.keys(prefix: "training:").compactMap { k in
            guard let o = records.object(k), o.string("type") == "strength", let d = o.string("date"), d >= from else { return nil }
            return (key: k, value: nil)
        }
        for k in ["logdraft:\(day.today):am", "logdraft:\(day.today):pm", "logging:\(day.today)"] + records.keys(prefix: "injury:") where records[k] != nil {
            out.append((key: k, value: nil))
        }
        let kg: [String: Double] = ["Back Squat": 105, "Bench Press": 77.5, "Barbell Row": 60]
        let lifts: [JSONValue] = t.plannedExercises.compactMap { e in
            guard let name = e.string("name"), let w = kg[name] else { return nil }
            var o = JSONObject([("name", .string(name)), ("sets", .number(3)), ("reps", .number(5)), ("weight", .number(w))])
            if let id = e.string("exerciseId") { o["exerciseId"] = .string(id) }
            return .object(o)
        }
        guard !lifts.isEmpty else { return out }
        for i in 0..<3 {
            let d = Day.shift(from, -7 * i), ts = day.nowMs - Double(days + 7 * i) * 864e5
            out.append((key: "training:\(d):\(JS.str(ts))", value: .object(JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("strength")),
                                                                                       ("timestamp", .number(ts)), ("exercises", .array(lifts))]))))
        }
        return out
    }
}
