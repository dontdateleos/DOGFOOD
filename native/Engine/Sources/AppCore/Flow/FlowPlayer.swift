import Foundation
import Engine
import StoreCore

/* The flow player's own facts: where a session stands at a moment, which session a morning or a
   night gets, and the record a finished one leaves. The screens are App/FlowPlayerView.swift. */

/// A session on the clock. Each step is its get-ready seconds, then its own.
public struct FlowClock: Equatable, Sendable {
    public let session: FlowSession
    /// When each step's get-ready begins, in seconds from the start.
    public let starts: [Double]
    public let total: Double

    public init(_ s: FlowSession) {
        session = s
        var t = 0.0, at: [Double] = []
        for x in s.steps { at.append(t); t += Double(x.ready + x.secs) }
        starts = at; total = t
    }

    public struct Moment: Equatable, Sendable {
        /// The step on screen (the last one once finished).
        public let index: Int
        /// Still getting into it: the count has not begun.
        public let ready: Bool
        /// Whole seconds left of this part (get-ready or the move), counted up so 0.2 s shows 1.
        public let left: Int
        /// Reps left, for a move counted in reps.
        public let repsLeft: Int?
        /// 0...1 through the whole session.
        public let progress: Double
        public let finished: Bool
    }

    public func moment(at t: Double) -> Moment {
        let steps = session.steps
        guard !steps.isEmpty else { return Moment(index: 0, ready: false, left: 0, repsLeft: nil, progress: 1, finished: true) }
        if t >= total { return Moment(index: steps.count - 1, ready: false, left: 0, repsLeft: steps.last?.reps.map { _ in 0 }, progress: 1, finished: true) }
        let now = max(0, t)
        var i = 0
        while i + 1 < steps.count, starts[i + 1] <= now { i += 1 }
        let s = steps[i], into = now - starts[i]
        if into < Double(s.ready) {
            return Moment(index: i, ready: true, left: Int((Double(s.ready) - into).rounded(.up)), repsLeft: s.reps, progress: now / total, finished: false)
        }
        let left = Double(s.secs) - (into - Double(s.ready))
        var reps: Int? = nil
        if let n = s.reps, n > 0 { reps = min(n, max(1, Int((left / (Double(s.secs) / Double(n))).rounded(.up)))) }
        return Moment(index: i, ready: false, left: max(1, Int(left.rounded(.up))), repsLeft: reps, progress: now / total, finished: false)
    }

    /// Steps wholly done by this moment.
    public func done(at t: Double) -> Int {
        if t >= total { return session.steps.count }
        var n = 0
        for (i, s) in session.steps.enumerated() where starts[i] + Double(s.ready + s.secs) <= t { n = i + 1 }
        return n
    }
}

public enum FlowDay {
    public enum Part: String, Sendable { case morning, night }

    /// Morning until three in the afternoon, night from then (and in the small hours).
    public static func part(hour: Int) -> Part { hour >= 15 || hour < 3 ? .night : .morning }

    /// What a session is for. Full body is the everyday one; the others lean the same morning or night
    /// session toward one part of the body.
    public enum Focus: String, CaseIterable, Sendable {
        case full, upperBack, upper, lower
        public var title: String { ["full": "Full body", "upperBack": "Upper back", "upper": "Upper body", "lower": "Hips and legs"][rawValue]! }
        /// As it reads inside the line: "for your upper back".
        var words: String { ["full": "", "upperBack": "your upper back", "upper": "your upper body", "lower": "your hips and legs"][rawValue]! }
        /// Upper back is its own mix: the mid-back and shoulder blades first, then the chest, shoulders and neck around them.
        static let upperBackAreas: [(String, Double)] = [("spine", 1), ("scap", 1), ("chest", 0.6), ("shoulders", 0.5), ("neck", 0.4)]
    }
    /// The focus last chosen, or full body.
    public static func focus(_ records: RecordBag) -> Focus {
        records.object(settingsKey)?.string("focus").flatMap(Focus.init(rawValue:)) ?? .full
    }
    public static func keep(_ f: Focus, _ records: RecordBag) -> RecordWrite {
        var o = records.object(settingsKey) ?? JSONObject()
        o["focus"] = .string(f.rawValue)
        return (settingsKey, .object(o))
    }

    public static func lengths(_ p: Part) -> [Int] { p == .morning ? [8, 10, 12] : [10, 15, 20] }
    static let settingsKey = "settings:flow"

    /// The length last chosen for this part of the day, or the shortest.
    public static func minutes(_ p: Part, _ records: RecordBag) -> Int {
        let all = lengths(p)
        if let n = records.object(settingsKey)?.number(p.rawValue).map({ Int($0) }), all.contains(n) { return n }
        return all[0]
    }
    /// One step shorter or longer, nil at the end of the list.
    public static func step(_ p: Part, from m: Int, longer: Bool) -> Int? {
        let all = lengths(p)
        guard let i = all.firstIndex(of: m) else { return all[0] }
        let j = i + (longer ? 1 : -1)
        return all.indices.contains(j) ? all[j] : nil
    }
    public static func keep(_ p: Part, minutes: Int, _ records: RecordBag) -> RecordWrite {
        var o = records.object(settingsKey) ?? JSONObject()
        o[p.rawValue] = .number(Double(minutes))
        return (settingsKey, .object(o))
    }

    /// Flow sessions already done, newest first, as the composer reads them.
    public static func history(_ records: RecordBag) -> [FlowPast] {
        var out: [(Double, FlowPast)] = []
        for k in records.keys(prefix: "training:") {
            guard let r = records.object(k), r.string("type") == "mobility", let f = r["flow"]?.object,
                  let date = r.string("date"), let shape = f.string("shape"), let focus = f.string("focus"),
                  let style = f.string("style"), let arc = f.string("arc") else { continue }
            let moves = (f["moves"]?.array ?? []).compactMap(\.string)
            out.append((r.number("timestamp") ?? 0, FlowPast(date: date, shape: shape, focus: focus, style: style, arc: arc, moves: moves)))
        }
        return out.sorted { $0.0 > $1.0 }.prefix(12).map(\.1)
    }

    public static func input(_ p: Part, focus: Focus = .full, date: String, minutes: Int, records: RecordBag) -> FlowInput {
        var o = FlowInput(date: date, minutes: minutes, shape: p == .morning ? "wake" : "wind", focus: focus == .upper ? "upper" : focus == .lower ? "lower" : "full")
        if focus == .upperBack {
            o.focus = nil
            o.areas = Dictionary(uniqueKeysWithValues: Focus.upperBackAreas)
            o.areaOrder = Focus.upperBackAreas.map(\.0)
        }
        o.slot = p == .morning ? "am" : "pm"
        o.gear = ["wall"]
        o.history = history(records)
        return o
    }

    /// The session for this part of the day. If the length asked cannot be built, the shortest one.
    public static func session(_ p: Part, focus: Focus = .full, date: String, minutes: Int, records: RecordBag, library: FlowLibrary) -> FlowSession? {
        if let s = Flow.compose(input(p, focus: focus, date: date, minutes: minutes, records: records), library) { return s }
        let short = lengths(p)[0]
        return short == minutes ? nil : Flow.compose(input(p, focus: focus, date: date, minutes: short, records: records), library)
    }

    public static func headline(_ p: Part) -> String { p == .morning ? "Morning flow" : "Night flow" }
    static let numbers = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve",
                          "Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen", "Twenty"]
    /// The one line under the headline.
    public static func line(_ p: Part, focus: Focus = .full, minutes: Int) -> String {
        let n = numbers.indices.contains(minutes) ? numbers[minutes] : "\(minutes)"
        if focus != .full {
            return p == .morning ? "\(n) minutes for \(focus.words), from the floor up to standing." : "\(n) minutes of slow holds for \(focus.words). It ends lying down."
        }
        return p == .morning ? "\(n) minutes, from the floor up to standing." : "\(n) minutes of slow holds. It ends lying down."
    }
    /// "17 moves · no equipment" (a wall is said when a move needs one).
    public static func meta(_ s: FlowSession, library: FlowLibrary) -> String {
        var names: [String] = []
        for x in s.steps where !names.contains(x.name) { names.append(x.name) }
        let wall = s.steps.contains { library.move($0.id)?.needs == "wall" }
        return "\(names.count) moves \u{00B7} no equipment" + (wall ? " \u{00B7} a wall" : "")
    }
    /// Five moves spread through the session, for the strip of small figures.
    public static func strip(_ s: FlowSession, count: Int = 5) -> [String] {
        var names: [String] = []
        for x in s.steps where !names.contains(x.name) { names.append(x.name) }
        guard names.count > count, count > 1 else { return names }
        let step = Double(names.count - 1) / Double(count - 1)
        return (0..<count).map { names[Int((Double($0) * step).rounded())] }
    }

    public static func title(_ s: FlowStep) -> String { s.name + (s.side == "L" ? " \u{00B7} left" : s.side == "R" ? " \u{00B7} right" : "") }
    public static func dose(_ s: FlowStep) -> String { s.reps.map { "\($0) reps" } ?? "\(s.secs) s" }
    /// The cue as a sentence.
    public static func cue(_ s: FlowStep) -> String {
        guard let f = s.cue.first else { return "" }
        let t = String(f).uppercased() + s.cue.dropFirst()
        return t.hasSuffix(".") ? t : t + "."
    }

    /// The flow's area names as the app's stretch rows have them.
    static let areaNames = ["hams": "hamstrings", "adds": "adductors", "spine": "thoracic", "scap": "shoulders", "knees": "quads_knees", "wrists": "forearms"]
    static func area(_ id: String, _ library: FlowLibrary) -> String {
        guard let a = library.move(id)?.areas, let top = a.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }).first?.key else { return "" }
        return areaNames[top] ?? top
    }

    /// The session's record: a mobility session of the first `done` steps less those skipped (nothing when none was finished),
    /// with what the composer needs next time under "flow".
    public static func record(_ s: FlowSession, part p: Part, done: Int, skipped: Set<Int> = [], date: String, nowMs: Double, startedMs: Double?, library: FlowLibrary) -> [RecordWrite] {
        let steps = s.steps.prefix(max(0, done)).enumerated().filter { !skipped.contains($0.offset) }.map(\.element)
        guard !steps.isEmpty else { return [] }
        var order: [String] = [], by: [String: [FlowStep]] = [:]
        for x in steps { if by[x.id] == nil { order.append(x.id) }; by[x.id, default: []].append(x) }
        var rows: [JSONValue] = [], hold = 0.0
        for id in order {
            let all = by[id]!, first = all[0], sided = first.side != nil
            let sets = sided ? max(1, all.filter { $0.side == first.side }.count) : all.count
            if first.reps == nil { hold += Double(all.reduce(0) { $0 + $1.secs }) }
            rows.append(.object(JSONObject([("name", .string(first.name)), ("sets", .number(Double(sets))),
                                            ("holdSeconds", first.reps == nil ? .number(Double(first.secs)) : .null),
                                            ("area", .string(area(id, library))), ("isReadinessTest", .bool(false)),
                                            ("reps", first.reps.map { .number(Double($0)) } ?? .null), ("perSide", .bool(sided))])))
        }
        let moved = steps.reduce(0.0) { $0 + Double($1.ready + $1.secs) }
        var kept: [String] = []
        for id in s.moves where by[id] != nil { kept.append(id) }
        var r = JSONObject([("date", .string(date)), ("slot", .string(p == .morning ? "am" : "pm")), ("type", .string("mobility")),
                            ("timestamp", .number(nowMs)), ("notes", .string("")), ("stretches", .array(rows)), ("totalHoldSeconds", .number(hold)),
                            ("durationMin", .number(max(1, JS.round(moved / 60))))])
        if let startedMs { r["startedAt"] = .number(startedMs) }
        r["flow"] = .object(JSONObject([("part", .string(p.rawValue)), ("shape", .string(s.shape)), ("focus", .string(s.focus)), ("style", .string(s.style)),
                                        ("arc", .string(s.arc)), ("minutes", .number(Double(s.minutes))), ("moves", .array(kept.map { .string($0) }))]))
        return [("training:\(date):\(JS.str(nowMs))", .object(r)), ("sessionSummary:\(date)", .object(r))]
    }
}
