import Foundation
import Engine
import StoreCore

/* THE FRONT PAGE: the first thing the app shows each day. A figure, the few numbers that matter beside
   the part of the body each belongs to, and one card with today's session and the week. The words here,
   the drawing in FrontPageView. A number that is not known is left out, never shown as a dash. */
public struct FrontPage: Equatable, Sendable {
    public enum Part: String, Sendable { case charge, sleep, heart, sessions, fuel }
    public struct Number: Equatable, Sendable {
        public var part: Part, figure: String, label: String, spoken: String
        /// How it is going; nil while there is nothing to judge it by.
        public var standing: Standing? = nil
    }
    public enum Do: String, Sendable { case start, plan }
    public struct Card: Equatable, Sendable {
        public var label: String, right: String, title: String, line: String
        /// The button's word, and what it does; nil on a day with nothing left to do.
        public var button: String?
        public var act: Do?
        /// The session it starts: its kind, its place in the plan, and whether it plays as a guided flow.
        public var kind = "", slot: String? = nil, flows = false
    }
    public enum Mark: String, Sendable { case done, today, ahead, none }
    public struct Dot: Equatable, Sendable { public var name: String, mark: Mark, today: Bool }

    /// One line, in up to two rows.
    public var title: String
    public var numbers: [Number]
    public var card: Card
    public var week: [Dot]
    public func number(_ p: Part) -> Number? { numbers.first { $0.part == p } }

    // MARK: whose body

    /// "male" or "female" from Settings; nil until it has been answered.
    public static let bodyKey = "settings:strengthStandardSex"
    public static func body(_ r: RecordBag) -> String? { r.string(bodyKey).flatMap { ["male", "female"].contains($0) ? $0 : nil } }

    // MARK: when

    /// Kept on this phone, not in the records: the day it last showed, and its switch in Appearance.
    public static let seenKey = "frontPageDay", onKey = "frontPage"
    public static func due(today: String, seen: String?, on: Bool, setUp: Bool) -> Bool { on && setUp && seen != today }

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
        if hasRecover, let h = r.rhr { n.append(Number(part: .heart, figure: JS.str(h), label: "resting\nheart rate", spoken: "Resting heart rate \(JS.str(h))",
                                                               standing: .heart(records: records, today: t, now: h))) }
        let of = w.sessionsPlanned
        if of > 0 {
            n.append(Number(part: .sessions, figure: "\(w.workouts) of \(of)", label: (of == 1 ? "session" : "sessions") + "\nthis week",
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

        let next = w.cards.first { $0.state == .ahead }
        let ahead = next.map { "Next: \($0.title), \(Self.dayName($0.day))" } ?? ""
        if let s = left.first(where: { begun != nil && TodayCard.kind($0.kind) == begun?.kind }) ?? left.first {
            let after = left.first { $0 != s }
            let on = begun.flatMap { $0.kind == TodayCard.kind(s.kind) ? $0 : nil }
            card = Card(label: "Today", right: s.left, title: s.title,
                        line: on.map { $0.foot } ?? after.map { "Then \($0.title)" } ?? s.right,
                        button: on?.action ?? "Start", act: .start, kind: s.kind, slot: s.slot, flows: s.flows && on == nil)
        } else if let b = begun {
            card = Card(label: "Today", right: b.left, title: b.title, line: b.foot, button: b.action, act: .start, kind: b.kind)
        } else if let d = today.last(where: { $0.state == .done }) {
            card = Card(label: "Today \u{00B7} Done", right: d.left, title: d.title, line: ahead)
        } else if w.cards.isEmpty {
            card = Card(label: "Today", right: "", title: "Nothing planned", line: "", button: "Plan", act: .plan)
        } else {
            card = Card(label: "Today", right: "", title: off ? "Day off" : "Rest day", line: ahead)
        }
        week = w.days.map { d in
            let list = w.sessions(on: d.date)
            let m: Mark = !list.isEmpty && list.allSatisfy({ $0.state == .done }) || (list.isEmpty && d.state == .done) ? .done
                : d.today ? .today : list.contains { $0.state == .ahead } ? .ahead : .none
            return Dot(name: d.name.capitalized, mark: m, today: d.today)
        }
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
    static func dayName(_ s: String) -> String {
        ["MON": "Monday", "TUE": "Tuesday", "WED": "Wednesday", "THU": "Thursday", "FRI": "Friday", "SAT": "Saturday", "SUN": "Sunday"][s] ?? s.capitalized
    }
}
