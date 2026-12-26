import Foundation
import Engine
import StoreCore

/* Plan › Block, week by week: a card a week with its sessions as tiles, and a week opened to what each
   session is, with its score once done. The words here, the drawing in BlockPageView. */
extension BlockPage {
    /// "Week 3 of 5. Main lifts heavy at 3–6 reps."
    public var line: String {
        let lead = weeks.firstIndex(where: \.now).map { "Week \($0 + 1) of \(weeks.count)." }
        let end = focus.isEmpty || focus.hasSuffix(".") || focus.hasSuffix("!") || focus.hasSuffix("?") ? focus : focus + "."
        return [lead, end.isEmpty ? nil : end].compactMap { $0 }.joined(separator: " ")
    }

    /// A week's closed card.
    public struct WeekCard: Equatable {
        /// "Week 3", "Week 5, easy".
        public var title: String
        /// "All 4 done", "3 of 4 done", "4 sessions", "About 4 sessions" (not planned yet).
        public var sub: String
        /// "1 of 4".
        public var count: String
        public var marks: [BlockRing.Mark]
        public var now: Bool
        public var spoken: String
    }
    public var cards: [WeekCard] {
        zip(weeks.indices, ring.weeks).map { i, m in
            let w = weeks[i], n = m.count, done = m.filter { $0 == .done }.count
            let some = "\(n) session\(n == 1 ? "" : "s")"
            let sub: String = n == 0 ? (w.done ? "Nothing logged" : "Nothing planned")
                : m.contains(.open) ? "About " + some
                : !w.done && !w.now ? some
                : done == n ? (n == 1 ? "1 session done" : "All \(n) done") : "\(done) of \(n) done"
            let title = "Week \(i + 1)" + (w.easy ? ", easy" : "")
            return WeekCard(title: title, sub: sub, count: n == 0 ? "" : w.done || w.now ? "\(done) of \(n)" : some, marks: m, now: w.now,
                            spoken: title + (w.now ? ", this week" : "") + ". " + sub)
        }
    }

    /// A week opened: a row a session, then how it went.
    public struct WeekOpen: Equatable {
        public enum End: String { case done, missed, next, ahead }
        public struct Row: Equatable {
            /// "Mon"; empty for a day's second session.
            public var day: String
            /// "Full body", "Full body, today".
            public var name: String
            public var end: End
            /// "Score 41", "Missed", "Next", "47 min", "6 km"; may be empty.
            public var right: String
            /// The logged session, to open its page.
            public var date: String
            public var timestamp: String?
            public var spoken: String
        }
        public var rows: [Row]
        /// "Average score 41 from 1 session. 2 of 3 planned done."; what to expect of a week with no rows.
        public var foot: String

        public init(day: AppDay, records: RecordBag, content: EngineContent, start: String, week w: Int, easy: Bool, next: Bool) {
            let dates = (0..<7).map { Day.shift(start, $0) }, t = day.today
            let list = TrainWeek.Session.list(dates, day: day, records: records, content: content)
            let more = BlockWeek(day: day, records: records, content: content, start: start, week: w, deload: easy)
            var scores: [String: Int] = [:]
            for (d, r) in zip(dates, more.rows) { for b in r.bits { if let s = b.score, let ts = b.timestamp { scores[d + ts] = s } } }
            var waiting = next, last = ""
            rows = list.map { s in
                let end: End
                switch s.state {
                case .done: end = .done
                case .missed: end = .missed
                case .now, .ahead: end = waiting ? .next : .ahead; waiting = false
                }
                let size = s.kind == "run" && !s.right.isEmpty ? s.right : s.left.isEmpty ? s.right : s.left
                let score = s.timestamp.flatMap { scores[s.date + $0] }
                let right: String = end == .done ? (score.map { "Score \($0)" } ?? "") : end == .missed ? "Missed" : end == .next ? "Next" : size
                let name = s.title + (s.date == t && end != .done ? ", today" : "")
                let short = String(s.day.prefix(1)) + s.day.dropFirst().lowercased()
                defer { last = s.date }
                return Row(day: s.date == last ? "" : short, name: name, end: end, right: right, date: s.date, timestamp: s.timestamp,
                           spoken: [short, name, end == .done ? "done" : "", right].filter { !$0.isEmpty }.joined(separator: ", "))
            }
            var said: [String] = []
            if let a = more.average {
                let n = scores.count
                said.append(n > 0 ? "Average score \(a) from \(n) session\(n == 1 ? "" : "s")." : "Average score \(a).")
            }
            if let k = more.kept { said.append(k + ".") }
            if list.isEmpty { said.append(start > t ? "Not planned yet. The sessions show once the week is planned." : "Nothing was logged this week.") }
            foot = said.joined(separator: " ")
        }
    }
}
