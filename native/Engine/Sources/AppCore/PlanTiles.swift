import Foundation
import Engine
import StoreCore

/* Plan in three tabs (the owner picked it, 2026-12-20): Overview, Skills, Body. Overview is four
   tiles (Goal, This week, Block, Weight), each one big number with a short line under it that opens
   the page behind it, the goal tile the dark one, and a Next up line (a test that is due, the first
   skill). Skills is PlanBoard's ladders and tests; Body the open injuries (as Recover lists them),
   the weight's recent weigh-ins, the body guide and measurements. Muscles and recent bests are on
   Progress, so Plan does not repeat them. `tiles` keeps all six for anything that wants them. */
public struct PlanTiles {
    public enum Key: String, CaseIterable { case goal, week, block, skills, body, weight }
    public struct Tile: Equatable {
        public var key: Key
        public var label: String
        public var value: String
        public var sub: String
        /// The goal tile: ink on paper reversed.
        public var dark: Bool
        /// What VoiceOver reads.
        public var spoken: String { "\(label), \(value), \(sub)" }
    }

    public let tiles: [Tile]
    /// Overview's four: Goal, This week, Block, Weight.
    public var overview: [Tile] { tiles.filter { [.goal, .week, .block, .weight].contains($0.key) } }
    /// "Mobility test due · Pull-up L2/6": what to look at on Skills, or nil.
    public let nextUp: String?
    /// Next up as a tile: the first skill's level, or what to pick.
    public let nextTile: Tile
    /// The open injuries, worst first, as Recover's Body lists them (title, how bad now, a line).
    public let injuries: [RecoverScreen.BodyRow]
    /// Weigh-ins of the last 60 days, oldest first (the Body tab's line).
    public let weights: [Double]

    public init(screen s: BuildScreen, records: RecordBag) {
        let b = s.board
        let t = s.day.today
        var out: [Tile] = []

        // Goal: how far along the main goal is.
        if let g = b.goals.first {
            let value: String
            if g.reached || g.finish != nil { value = "Done" }
            else if let f = g.fill { value = "\(Int((max(0, min(1, f)) * 100).rounded()))%" }
            else { value = g.figure ?? "\u{2014}" }
            var sub = g.title
            if let fig = g.figure, !(g.reached || g.finish != nil), g.fill != nil { sub += " \u{00B7} " + fig + (g.unit.map { " " + $0 } ?? "") + " now" }
            out.append(Tile(key: .goal, label: "Goal", value: value, sub: sub, dark: true))
        } else {
            out.append(Tile(key: .goal, label: "Goal", value: "Set", sub: "No goal yet", dark: true))
        }

        // This week: sessions done against the ones planned, Monday to Sunday.
        let w = Self.week(records: records, today: t)
        out.append(Tile(key: .week, label: "This week",
                        value: w.planned > 0 ? "\(w.done)/\(w.planned)" : "\(w.done)",
                        sub: w.planned > 0 ? "Sessions done" : (w.done == 1 ? "Session done" : "Sessions done"), dark: false))

        // Block: the week you are in.
        if let bl = s.block {
            out.append(Tile(key: .block, label: "Block", value: "W\(bl.week)",
                            sub: (bl.name.isEmpty ? "" : bl.name + " \u{00B7} ") + "of \(bl.length)", dark: false))
        } else {
            out.append(Tile(key: .block, label: "Block", value: "\u{2014}", sub: "Not started", dark: false))
        }

        // Skills: the ladders you are on, the first named; the mobility test when it is due.
        let names = b.skills.prefix(2).map(\.label).joined(separator: " \u{00B7} ")
        let retest = b.tests.first { $0.value.lowercased() == "retest" || $0.value.lowercased() == "due" }
        let skillSub = retest.map { "\($0.title) due" } ?? (names.isEmpty ? "Pick one" : names)
        out.append(Tile(key: .skills, label: "Skills", value: "\(b.skills.count)", sub: skillSub, dark: false))

        // Body: open injuries, else the top skill level.
        let inj = records.keys(prefix: "injury:").compactMap { records.object($0) }.filter { $0.bool("resolved") != true }.count
        let lvl = b.skills.first.map { "\($0.label) \($0.level)" }
        out.append(Tile(key: .body, label: "Body", value: inj == 0 ? "OK" : "\(inj)",
                        sub: inj == 0 ? (lvl ?? "No injuries") : (inj == 1 ? "Injury" : "Injuries"), dark: false))

        // Weight: the trend weight and its change over 30 days.
        let line = Pillars.weighIns(records)
        let u = Units(records)
        if let now0 = line.on(t) {
            let now = u.shownWeight(now0)
            var sub = u.w
            let ago = Day.shift(t, -30)
            if line.points.contains(where: { $0.date <= ago }), let then = line.on(ago).map(u.shownWeight) {
                let d = (now - then) * 10
                let r = d.rounded() / 10
                sub += r == 0 ? " \u{00B7} steady" : " \u{00B7} " + (r > 0 ? "+" : "\u{2212}") + TrackScreen.oneText(abs(r)) + " in 30 days"
            }
            out.append(Tile(key: .weight, label: "Weight", value: TrackScreen.oneText(now), sub: sub, dark: false))
        } else {
            out.append(Tile(key: .weight, label: "Weight", value: "\u{2014}", sub: "Log a weigh-in", dark: false))
        }
        tiles = out

        let due = retest.map { "\($0.title) due" }
        let first = b.skills.first.map { "\($0.label) \($0.level)" }
        let next = [due, first].compactMap { $0 }
        if let k = b.skills.first {
            nextTile = Tile(key: .skills, label: "Next up", value: k.level, sub: k.label + (retest != nil ? " \u{00B7} test due" : ""), dark: false)
        } else {
            nextTile = Tile(key: .skills, label: "Next up", value: retest != nil ? "Test" : "Pick", sub: retest.map { "\($0.title) due" } ?? "A skill to work on", dark: false)
        }
        nextUp = next.isEmpty ? nil : next.joined(separator: " \u{00B7} ")
        injuries = RecoverScreen.body(records: records, day: s.day, muscleFatigue: false).filter { $0.key.hasPrefix("injury:") }
        let from = Day.shift(t, -60)
        weights = line.points.filter { $0.date >= from && $0.date <= t }.map { u.shownWeight($0.weight) }
    }

    /// Sessions logged this week (Monday on) and the sessions planned in it (not rest).
    static func week(records: RecordBag, today: String) -> (done: Int, planned: Int) {
        let ws = Day.weekStart(today)
        var done = 0, planned = 0
        for i in 0..<7 {
            let d = Day.shift(ws, i)
            if d <= today { done += records.keys(prefix: "training:\(d):").filter { records.object($0).map { !isCardio($0) } ?? false }.count }
            for sl in ["am", "pm"] {
                if let p = records.object("weekplan:\(d):\(sl)"), let ty = p.string("type"), ty != "rest" { planned += 1 }
            }
        }
        return (done, planned)
    }
}
