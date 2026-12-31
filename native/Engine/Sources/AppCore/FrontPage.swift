import Foundation
import Engine
import StoreCore

/* TRAIN'S FIRST SCREEN: a headline, a figure with the few numbers that matter beside the part of the body
   each belongs to, today's session and the week. The words here, the drawing in TrainFront. A number that is not known is left out, never shown as a dash. */
public struct FrontPage: Equatable, Sendable {
    public enum Part: String, Sendable { case charge, sleep, heart, sessions, fuel }
    public struct Number: Equatable, Sendable {
        public var part: Part, figure: String, label: String, spoken: String
        /// How it is going; nil while there is nothing to judge it by.
        public var standing: Standing? = nil
    }
    /// One line, in up to two rows.
    public var title: String
    public var numbers: [Number]
    public func number(_ p: Part) -> Number? { numbers.first { $0.part == p } }

    // MARK: whose body

    /// "male" or "female" from Settings; nil until it has been answered.
    public static let bodyKey = "settings:strengthStandardSex"
    public static func body(_ r: RecordBag) -> String? { r.string(bodyKey).flatMap { ["male", "female"].contains($0) ? $0 : nil } }

    // MARK: what it says

    /// `fuel` nil: the section is off. `begun`: today's session as the log has it, when one is under way.
    public init(day: AppDay, records: RecordBag, recover r: RecoverScreen, fuel: FuelScreen?, week w: TrainWeek, begun: TodayCard? = nil) {
        let t = day.today, today = w.sessions(on: t), left = today.filter { $0.state == .now }
        let hasRecover = Sections.recoverOn(records), charge = hasRecover ? r.charge : nil
        let trained = r.readings.sessionDone || (!today.isEmpty && left.isEmpty)

        var n: [Number] = []
        if let c = charge { n.append(Number(part: .charge, figure: JS.str(c), label: "Charge", spoken: "Charge \(JS.str(c)) out of 100", standing: .charge(c, early: r.readings.early))) }
        if hasRecover, r.last > 0 {
            n.append(Number(part: .sleep, figure: r.hm(r.last), label: "sleep", spoken: "\(r.hm(r.last)) of sleep",
                            standing: .sleep(score: r.pillars.sleep, hours: r.last, need: r.plan.need)))
        }
        if hasRecover, let h = r.rhr { n.append(Number(part: .heart, figure: JS.str(h), label: "resting", spoken: "Resting heart rate \(JS.str(h))",
                                                               standing: .heart(records: records, today: t, now: h))) }
        let of = w.sessionsPlanned
        if of > 0 {
            n.append(Number(part: .sessions, figure: "\(w.workouts) of \(of)", label: of == 1 ? "session" : "sessions",
                            spoken: "\(w.workouts) of \(of) \(of == 1 ? "session" : "sessions") this week", standing: .sessions(w)))
        }
        if let f = fuel, f.targets.cal > 0 {
            let more = JS.round(f.targets.cal) - JS.round(f.caloriesEaten), word = more < 0 ? "calories over" : "calories left"
            n.append(Number(part: .fuel, figure: groupedNumber(abs(more)), label: word, spoken: "\(groupedNumber(abs(more))) \(word)",
                            standing: f.caloriesEaten > 0 ? .food(f.scores.fuel, over: f.scores.over) : nil))
        }
        numbers = n

        let off = records["dayoff:\(t)"] != nil
        if begun != nil { title = "Under\nway" }
        else if left.isEmpty, trained { title = "Done for\ntoday" }
        else if today.isEmpty, off || !w.cards.isEmpty { title = off ? "Day off" : "Rest day" }
        else if !left.isEmpty, !r.readings.early, let c = charge, let s = Band.say("charge", c) {
            title = ["strong", "good"].contains(s.key) ? "Ready\nto train" : Self.rows(s.t)
        } else { title = day.hour < 12 ? "Good\nmorning" : day.hour < 17 ? "Good\nafternoon" : "Good\nevening" }
    }

    /// Two short rows rather than one long one.
    static func rows(_ s: String) -> String {
        let words = s.split(separator: " ").map(String.init)
        guard words.count > 1 else { return s }
        let half = (1..<words.count).min { a, b in
            func widest(_ i: Int) -> Int { max(words[..<i].joined(separator: " ").count, words[i...].joined(separator: " ").count) }
            return widest(a) < widest(b)
        }!
        return words[..<half].joined(separator: " ") + "\n" + words[half...].joined(separator: " ")
    }
}
