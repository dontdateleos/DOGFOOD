import Foundation

/* Train › Today's cards: one each for Strength, Cardio and Mobility. What is planned of the kind
   today (its name, the lifts, about how long), or that nothing is, and what a tap does. */
public struct TodayCard: Equatable {
    public struct Line: Equatable { public var name: String, dose: String }
    /// "strength", "run" (all cardio) or "mobility".
    public let kind: String
    public let word: String, title: String, status: String, action: String
    public let lines: [Line]
    /// "49 min", in the card's corner (the status when there is none), and "4 lifts", spoken.
    public let left: String, right: String
    /// A lift under way: "4 of 13 sets done."
    public let progress: String?

    public static let kinds = ["strength", "run", "mobility"]
    public static func kind(_ sessionType: String) -> String { sessionType == "cardio" ? "run" : sessionType }
    /// The most lifts named on a card; the rest are a count.
    static let most = 5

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
        let shown = rows.count > Self.most ? Array(rows.prefix(Self.most - 1)) : rows
        lines = shown.map { Line(name: $0.name, dose: $0.dose) }
            + (rows.count > shown.count ? [Line(name: "\(rows.count - shown.count) more", dose: "")] : [])
        left = s.state == .done || s.state == .empty ? "" : s.minutes.map { $0 + " min" } ?? ""
        if s.state == .inProgress, kind == "strength" {
            let l = LogSheet(t)
            progress = l.totalSets > 0 ? "\(l.doneSets) of \(l.totalSets) sets done." : nil
        } else { progress = nil }
        right = rows.isEmpty ? "" : "\(rows.count) lift\(rows.count == 1 ? "" : "s")"
    }

    /// The three cards, the kind planned first in front.
    public static func all(_ days: [Today], first: String) -> [TodayCard] {
        let f = kind(first)
        let cards = days.map { TodayCard($0) }
        return cards.filter { $0.kind == f } + cards.filter { $0.kind != f }
    }
}
