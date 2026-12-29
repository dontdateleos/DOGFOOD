import Foundation
import Engine
import StoreCore

/* PLAN'S FRONT: one page in place of Overview, Skills and Body. The block on the band (the week
   you are in and what is next), every session of the block as a tile under it, and Goal, Skill
   and Weight as small cards that open in place. The words here, the drawing in BuildView. */
extension BlockPage {
    public struct WeekTiles: Equatable {
        public var marks: [BlockRing.Mark]
        /// "5 of 6", "6 ahead".
        public var top: String
        /// "Week 2", "Now", "Easy".
        public var foot: String
        public var now: Bool
        public var spoken: String
    }

    /// The block week by week: a tile a session, and two short lines under each week.
    public var tiles: [WeekTiles] {
        zip(weeks.indices, ring.weeks).map { i, m in
            let w = weeks[i]
            let done = m.filter { $0 == .done }.count
            let ahead = !w.done && !w.now
            let top = m.isEmpty ? "\u{2013}" : ahead ? "\(m.count) ahead" : "\(done) of \(m.count)"
            let foot = w.now ? "Now" : w.easy ? "Easy" : "Week \(i + 1)"
            return WeekTiles(marks: m, top: top, foot: foot, now: w.now,
                             spoken: "Week \(i + 1)" + (w.now ? ", this week" : "") + (w.easy ? ", easy" : "") + ", " + (ahead ? "\(m.count) sessions ahead" : m.isEmpty ? "nothing planned" : "\(done) of \(m.count) sessions done"))
        }
    }

    /// How many tiles sit side by side in a week: two up to six sessions, three beyond.
    public static func across(_ most: Int) -> Int { most > 6 ? 3 : 2 }

    /// "Your block · 13 of 28 sessions".
    public var tilesNote: String { ring.marks.isEmpty ? "" : "\(ring.done) of \(ring.marks.count) sessions" }
}

extension PlanTiles {
    public struct Small: Equatable { public var key: String, label: String, figure: String, of: String, spoken: String }
    public struct Opened: Equatable {
        public var label: String, headline: String
        public var lines: [String]
        public var button: String
        /// The underlined second way out ("All skills", "Measurements").
        public var link: String?
    }

    /// "L3/5" as "3 / 5" or "3 of 5"; "Not started" as it is.
    static func level(_ l: String, _ sep: String) -> String {
        l.contains("/") ? (l.hasPrefix("L") ? String(l.dropFirst()) : l).replacingOccurrences(of: "/", with: sep) : l
    }

    /// A goal's title as a figure and what it is of: "Back Squat 120 kg" is "120 kg" of "Back Squat".
    static func goalParts(_ title: String) -> (figure: String, of: String?) {
        guard let i = title.firstIndex(where: \.isNumber), i > title.startIndex else { return (title, nil) }
        let lead = title[..<i].trimmingCharacters(in: .whitespaces)
        return lead.isEmpty ? (title, nil) : (String(title[i...]), lead)
    }

    /// Goal, Skill and Weight: one figure each.
    public static func smalls(board b: PlanBoard, tiles t: PlanTiles) -> [Small] {
        let g = b.goals.first
        let goalOf: String = g.map { x in
            if x.reached || x.finish != nil { return "Reached" }
            if let f = x.figure { return [f, x.unit].compactMap { $0 }.joined(separator: " ") }
            return x.line
        } ?? "Set one"
        let k = b.skills.first
        let w = t.tiles.first { $0.key == .weight }
        let ws = (w?.sub ?? "").components(separatedBy: " \u{00B7} ")
        return [
            // "Back Squat 120 kg": the target is the figure, the lift the line under it.
            Small(key: "goal", label: "Goal", figure: g.map { goalParts($0.title).figure } ?? "None",
                  of: g.flatMap { x in goalParts(x.title).of.map { x.reached || x.finish != nil ? "Reached" : $0 } } ?? goalOf,
                  spoken: "Goal, " + (g.map { "\($0.title), \(goalOf)" } ?? "none yet")),
            Small(key: "skill", label: "Skill", figure: k.map { level($0.level, " / ") } ?? "Pick", of: k?.label ?? "A skill to work on",
                  spoken: "Skill, " + (k.map { "\($0.label), level \(level($0.level, " of "))" } ?? "none yet")),
            Small(key: "weight", label: "Weight", figure: w?.value ?? "\u{2014}", of: ws.count > 1 ? "\(ws[0]), \(ws[1].replacingOccurrences(of: " in 30 days", with: ""))" : (w?.sub ?? ""),
                  spoken: w?.spoken ?? "Weight")]
    }

    /// One of them opened in place.
    public static func opened(_ key: String, board b: PlanBoard, tiles t: PlanTiles) -> Opened {
        switch key {
        case "skill":
            guard let k = b.skills.first else {
                return Opened(label: "Skill", headline: "None yet", lines: ["Pick one and it joins your sessions."], button: "Add a skill", link: nil)
            }
            return Opened(label: k.label, headline: k.level.contains("/") ? "Level " + level(k.level, " of ") : k.level,
                          lines: [k.next + (k.next.hasSuffix(".") ? "" : "."), k.forecast.map { $0 + "." } ?? ""].filter { $0.count > 1 }, button: "Practise", link: "All skills")
        case "weight":
            let w = t.tiles.first { $0.key == .weight }
            let ws = (w?.sub ?? "").components(separatedBy: " \u{00B7} ")
            let has = t.weights.count > 0 || ws.count > 1
            return Opened(label: "Weight trend", headline: has ? "\(w?.value ?? "") \(ws.first ?? "")" : "Not logged",
                          lines: [ws.count > 1 ? (ws[1].prefix(1).uppercased() + ws[1].dropFirst()) + "." : has ? "Weigh in most days and the trend shows." : "Log a weigh-in and the trend shows."],
                          button: "Weigh in", link: "Measurements")
        default:
            guard let g = b.goals.first else {
                return Opened(label: "Goal", headline: "No goal yet", lines: ["Set one and Plan builds the weeks."], button: "Set a goal", link: nil)
            }
            let fig = g.figure.map { [$0, g.unit].compactMap { $0 }.joined(separator: " ") }
            return Opened(label: g.role.isEmpty ? "Goal" : "Goal \u{00B7} " + g.role, headline: g.title, lines: [fig.map { "\($0). \(g.what)." } ?? "", g.line].filter { $0.count > 1 },
                          button: "Change goal", link: "See it")
        }
    }
}
