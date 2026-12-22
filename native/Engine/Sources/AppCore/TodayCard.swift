import Foundation

/* Train › Today's plans: one each for Strength, Cardio and Mobility. What is planned of the kind
   today (its name, the lifts, about how long), or that nothing is, and what a tap does. */
public struct TodayCard: Equatable {
    public struct Line: Equatable { public var name: String, dose: String }
    /// "strength", "run" (all cardio) or "mobility".
    public let kind: String
    public let word: String, title: String, status: String, action: String
    public let lines: [Line]
    /// "49 min", at the right of the words (the status when there is none), and "4 lifts", spoken.
    public let left: String, right: String
    /// A lift under way: "4 of 13 sets done."
    public let progress: String?

    public static let kinds = ["strength", "run", "mobility"]
    public static func kind(_ sessionType: String) -> String { sessionType == "cardio" ? "run" : sessionType }
    public init(_ t: Today) {
        let s = TrainScreen(t)
        kind = Self.kind(t.sessionType)
        word = ["strength": "Strength", "run": "Cardio", "mobility": "Mobility"][kind] ?? "Session"
        switch s.state {
        case .planned: status = "Today"; action = "Start"
        case .inProgress: status = "In progress"; action = "Resume"
        case .done: status = "Done"; action = "Edit"
        case .empty: status = "Not planned"; action = "Start"
        }
        // A kind with nothing planned names what a tap opens.
        title = s.state == .empty ? (["strength": "Lift", "run": "Run", "mobility": "Stretch"][kind] ?? s.title) : s.title
        let rows = s.rows
        lines = rows.map { Line(name: $0.name, dose: $0.dose) }
        left = s.state == .done || s.state == .empty ? "" : s.minutes.map { $0 + " min" } ?? ""
        if s.state == .inProgress, kind == "strength" {
            let l = LogSheet(t)
            progress = l.totalSets > 0 ? "\(l.doneSets) of \(l.totalSets) sets done." : nil
        } else { progress = nil }
        right = rows.isEmpty ? "" : "\(rows.count) lift\(rows.count == 1 ? "" : "s")"
    }

    /// The three, always in the same order: the page opens on the kind planned.
    public static func all(_ days: [Today]) -> [TodayCard] {
        let made = days.map { TodayCard($0) }
        return kinds.compactMap { k in made.first { $0.kind == k } }
    }
}
