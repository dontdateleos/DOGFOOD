import Foundation
import Engine
import StoreCore

/* PROGRESS, MUSCLES: the body as the page. How bright each muscle is, the three named beside it, the one most
   behind, and what a muscle says once it is opened. Drawn by the app's MusclesPage.swift over `BodyStand`. */
extension MusclesScreen {
    /// "Quads" for "Quads/Knees", "Forearms" for "Forearms/Grip": what stands on the page.
    public static func plain(_ name: String) -> String { name.split(separator: "/").first.map(String.init) ?? name }

    /// How near each muscle is to its week's sets, 0 to 1: full from the bottom of its range up. Those with no range are left out.
    public var levels: [String: Double] {
        var out: [String: Double] = [:]
        for r in rows { if let a = r.aim, r.setsValue > 0 { out[r.area] = a.lowerBound > 0 ? min(1, r.setsValue / a.lowerBound) : 1 } }
        return out
    }

    /// Whole sets still to go to the bottom of its range.
    static func toGo(_ r: Row) -> Double { max(0, (r.aim?.lowerBound ?? 0) - r.setsValue).rounded(.up) }

    /// The lifted muscle with the most sets to go, and how many. Nil in an easy week, or where none is short.
    public var shortest: (row: Row, sets: Double)? {
        guard !easyWeek else { return nil }
        return rows.filter { $0.aim != nil && $0.lifted && $0.word.hasSuffix("low") && Self.toGo($0) > 0 }
            .max { Self.toGo($0) < Self.toGo($1) }.map { ($0, Self.toGo($0)) }
    }

    /// The three beside the body: the most sets first chosen, then from the head down. Never the one named as short.
    public var beside: [Row] {
        let short = shortest?.row.area
        let all = rows.enumerated().filter { $0.element.aim != nil && $0.element.lifted && $0.element.area != short }
        return all.sorted { ($1.element.setsValue, $0.offset) < ($0.element.setsValue, $1.offset) }.prefix(3).sorted { $0.offset < $1.offset }.map(\.element)
    }

    /// The foot of the picture: what is short this week, and the muscle to open.
    public var foot: (kicker: String, title: String, line: String, area: String?) {
        if levels.isEmpty && !rows.contains(where: { $0.aim != nil && $0.lifted }) { return ("This week", "Nothing yet", "Each muscle lights up as you log its sets.", nil) }
        if let (r, n) = shortest { return ("Short this week", Self.plain(r.name), "\(JS.str(n)) \(n == 1 ? "set" : "sets") to go", r.area) }
        return easyWeek ? ("This week", "Easy week", "Fewer sets on purpose.", nil) : ("Short this week", "None", "Every muscle has its sets.", nil)
    }

    /// Under "All muscles": how many there are, and how many are short.
    public var allLine: String {
        let low = rows.filter { $0.lifted && $0.word.hasSuffix("low") }.count
        if rows.isEmpty { return "Sets and ranges" }
        return low == 0 ? "Sets, ranges and lifts" : "\(low) short this week"
    }

    /// "10 to 16 sets".
    public static func range(_ r: Row) -> String? { r.aim.map { "\(JS.str($0.lowerBound)) to \(JS.str($0.upperBound)) sets" } }

    /// One muscle opened.
    public struct Opened: Equatable {
        public var area: String, title: String
        /// "12 sets this week. On target."
        public var line: String
        /// Its range on the bar and where it is now, as parts of the bar; the two ends in sets.
        public var band: ClosedRange<Double>?, mark: Double, low: String, high: String
        public var lifts: [Lift]
        /// At nothing: why, and what would count.
        public var why: String?
        /// The bar as VoiceOver says it.
        public var spokenBar: String
    }

    public func opened(_ area: String) -> Opened? {
        if let r = rows.first(where: { $0.area == area }) {
            let n = r.setsValue, many = n == 0 ? "No sets" : r.sets + (n == 1 ? " set" : " sets"), go = Self.toGo(r)
            var say = many + " this week. "
            if r.aim == nil { say += "No target for this one." }
            else if r.word.hasSuffix("low") { say += "\(JS.str(go)) to go." }
            else if r.word.hasSuffix("high") { say += "Over its range." }
            else if go > 0 { say += "Easy week, fewer on purpose." }
            else { say += "On target." }
            if let s = r.stretched { say += " " + s.prefix(1).uppercased() + s.dropFirst() + "." }
            let lo = r.aim.map { JS.str($0.lowerBound) } ?? "", hi = r.aim.map { JS.str($0.upperBound) } ?? ""
            return Opened(area: area, title: Self.plain(r.name), line: say, band: r.band, mark: r.mark, low: lo, high: hi, lifts: r.lifts, why: r.why,
                          spokenBar: r.aim == nil ? "" : "\(many). Aim for \(lo) to \(hi) a week")
        }
        guard let i = idleAreas.firstIndex(of: area), i < idle.count else { return nil }
        return Opened(area: area, title: Self.plain(idle[i]), line: "No sets this week.", band: nil, mark: 0, low: "", high: "", lifts: [], why: idleWhy[idle[i]], spokenBar: "")
    }

    /// A muscle on the body and what VoiceOver says for it.
    public struct Place: Equatable, Sendable { public var area: String, spoken: String }
    /// Every muscle as VoiceOver finds it on the body, from the head down.
    public var places: [Place] {
        var all: [Place] = []
        for r in rows {
            let sets = r.setsValue == 0 ? "no sets" : r.sets + (r.setsValue == 1 ? " set" : " sets")
            let parts: [String?] = [Self.plain(r.name), sets, r.standing?.word.lowercased(), Self.range(r).map { "range " + $0 }]
            all.append(Place(area: r.area, spoken: parts.compactMap { $0 }.joined(separator: ", ")))
        }
        for (i, a) in idleAreas.enumerated() where i < idle.count { all.append(Place(area: a, spoken: Self.plain(idle[i]) + ", no sets")) }
        func high(_ a: String) -> Double { BodyStand.Frame.up[a] ?? 0 }
        return all.sorted { high($0.area) > high($1.area) }
    }
}

/// A made-up usual week for the screenshots: some muscles at their sets, some on the way, the upper back most behind.
public enum MusclesDemo {
    public static func writes(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let from = Day.shift(day.today, -7)
        var out: [RecordWrite] = records.keys(prefix: "weekmeta:").map { ($0, nil) }
        for k in records.keys(prefix: "training:") where (records.object(k)?.string("date") ?? "") > from { out.append((k, nil)) }
        func session(_ ago: Int, _ lifts: [(String, Double, String)]) {
            let d = Day.shift(day.today, -ago), ts = day.nowMs - Double(ago) * 864e5
            let ex: [JSONValue] = lifts.map { .object(JSONObject([("name", .string($0.0)), ("area", .string($0.2)), ("sets", .number($0.1)), ("reps", .string("8"))])) }
            out.append(("training:\(d):\(JS.str(ts))", .object(JSONObject([("date", .string(d)), ("slot", .string("pm")), ("type", .string("strength")), ("timestamp", .number(ts)),
                ("durationMin", .number(55)), ("exercises", .array(ex))]))))
        }
        session(5, [("Bench Press", 4, "chest"), ("Barbell Row", 4, "thoracic"), ("Back Squat", 4, "quads_knees"), ("Lateral Raise", 3, "side_delts"), ("Calf Raise", 5, "calves")])
        session(3, [("Push-up", 3, "chest"), ("Overhead Press", 4, "shoulders"), ("Split Squat", 6, "quads_knees"), ("Biceps Curl", 6, "biceps"), ("Cable Crunch", 4, "core")])
        session(1, [("Bench Press", 4, "chest"), ("Pull-up", 4, "thoracic"), ("Back Squat", 4, "quads_knees"), ("Leg Curl", 6, "hamstrings"), ("Triceps Pushdown", 2, "triceps")])
        return out
    }
    /// Nobody yet: no lifts and no stretching, ever.
    public static func none(records: RecordBag) -> [RecordWrite] {
        (records.keys(prefix: "training:") + records.keys(prefix: "postMobilityLog:")).map { ($0, nil) }
    }
}
