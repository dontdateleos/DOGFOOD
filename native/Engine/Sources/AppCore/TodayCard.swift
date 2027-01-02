import Foundation
import Engine
import StoreCore

/* Train › Today's plans: one each for Strength, Cardio and Mobility. What is planned of the kind
   today (its name, the lifts, about how long), or that nothing is, and what a tap does. */
public struct TodayCard: Equatable {
    public struct Line: Equatable {
        public var name: String, dose: String
        /// A planned lift's weight today ("85 kg") and the line that says where it came from.
        public var weight: String? = nil, why: String? = nil
        /// Its sets already logged.
        public var done = 0
        /// How many there are (0: the plan does not say).
        public var sets = 0
        /// A logged lift against the last time: "+2.5 kg", "First time", "Same".
        public var vs: String? = nil
        public init(name: String, dose: String, weight: String? = nil, why: String? = nil, done: Int = 0, sets: Int = 0) { self.name = name; self.dose = dose; self.weight = weight; self.why = why; self.done = done; self.sets = sets }
    }
    /// "strength", "run" (all cardio) or "mobility".
    public let kind: String
    public let word: String, title: String, status: String
    public let lines: [Line]
    /// "49 min", at the right of the words (the status when there is none).
    public let left: String
    /// A lift under way: "4 of 13 sets done.", and the two numbers (0 of 0 otherwise).
    public let progress: String?
    public let setsDone: Int, setsTotal: Int
    /// What a tap on the card does ("Resume"), and what sits across from it ("4 of 13 sets", "4 lifts").
    public let action: String, foot: String
    /// Its lifts can be changed on the card (CardEdit).
    public let edits: Bool
    /// Its little picture.
    public let stamp: Stamp?

    public static let kinds = ["strength", "run", "mobility"]
    public static func kind(_ sessionType: String) -> String { sessionType == "cardio" ? "run" : sessionType }
    public init(_ t: Today) {
        let s = TrainScreen(t)
        kind = Self.kind(t.sessionType)
        word = ["strength": "Strength", "run": "Cardio", "mobility": "Mobility"][kind] ?? "Session"
        switch s.state {
        case .planned: status = "Today"
        case .inProgress: status = "In progress"
        case .done: status = "Done"
        case .empty: status = "Not planned"
        }
        // A kind with nothing planned names what a tap opens.
        title = s.state == .empty ? (["strength": "Lift", "run": "Run", "mobility": "Stretch"][kind] ?? s.title) : s.title
        let rows = s.rows
        edits = CardEdit.open(t)
        stamp = Stamp.of(t.details, kind: t.sessionType, title: s.title)
        // With a draft, the lifts as the log sheet has them: one swapped or added there shows here.
        let planned = edits ? t.plannedExercises.map { Whole.int($0.number("sets") ?? 0, 0...LogSheet.mostSets) } : []
        lines = edits && CardEdit.drafted(t) ? CardEdit.lines(t, rows) : rows.enumerated().map { i, r in
            Line(name: r.name, dose: r.dose, weight: r.weight, why: r.why, sets: planned.indices.contains(i) ? planned[i] : 0)
        }
        left = s.state == .done || s.state == .empty ? "" : s.minutes.map { $0 + " min" } ?? ""
        if s.state == .inProgress, kind == "strength" {
            let l = LogSheet(t)
            progress = l.totalSets > 0 ? "\(l.doneSets) of \(l.totalSets) sets done." : nil
            setsDone = l.doneSets; setsTotal = l.totalSets
        } else { progress = nil; setsDone = 0; setsTotal = 0 }
        action = s.button
        if setsTotal > 0 { foot = "\(setsDone) of \(setsTotal) sets" }
        else if s.state == .done || s.state == .empty { foot = "" }
        else {
            let lifts = kind == "strength" ? lines.count : 0, moves = TrainScreen.stretchRows(t.details).count
            foot = kind == "strength" && lifts > 0 ? "\(lifts) lift\(lifts == 1 ? "" : "s")" : kind == "mobility" && moves > 0 ? "\(moves) move\(moves == 1 ? "" : "s")" : ""
        }
    }

    /// The three, always in the same order: the page opens on the kind planned.
    public static func all(_ days: [Today]) -> [TodayCard] {
        let made = days.map { TodayCard($0) }
        return kinds.compactMap { k in made.first { $0.kind == k } }
    }
}
