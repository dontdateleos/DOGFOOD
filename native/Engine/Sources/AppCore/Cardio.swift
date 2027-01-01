import Foundation
import Engine
import StoreCore

/* CARDIO BESIDE RUNNING. A run stays a run (type "run": its plan, pace, load and records). Every
   other machine is a session of type "cardio" with its `machine`: minutes (warm-up, main,
   cool-down), level, effort, distance where the machine shows one, and calories (the machine's, or
   worked out from your weight). It never stands in for a planned session: a day with only a bike
   ride on it still has its lift to do. */

public struct CardioKind: Equatable, Sendable {
    public let key: String, label: String
    /// METs at an easy, a steady and a hard effort (2024 Adult Compendium where it lists the
    /// machine at that effort, else between its entries).
    let met: [Double]
    /// What the level box is called; nil: the machine has none.
    public let level: String?
    public let hasDistance: Bool
    /// The kind of workout Apple Health calls it.
    let health: String

    public static let all: [CardioKind] = [
        CardioKind(key: "stairs", label: "Stair climber", met: [7, 9.3, 11], level: "Level", hasDistance: false, health: "stairs"),
        CardioKind(key: "bike", label: "Bike", met: [4, 6.8, 9], level: "Level", hasDistance: true, health: "cycle"),
        CardioKind(key: "rower", label: "Rower", met: [5, 7.3, 11], level: "Level", hasDistance: true, health: "row"),
        CardioKind(key: "elliptical", label: "Elliptical", met: [5, 7, 9], level: "Level", hasDistance: true, health: "elliptical"),
        CardioKind(key: "incline", label: "Incline walk", met: [4.3, 5.3, 8], level: "Incline %", hasDistance: true, health: "walk"),
        CardioKind(key: "swim", label: "Swim", met: [5.8, 8, 9.8], level: nil, hasDistance: true, health: "swim"),
        CardioKind(key: "other", label: "Other", met: [4, 6, 8], level: "Level", hasDistance: false, health: "other"),
    ]
    public static func of(_ key: String?) -> CardioKind { all.first { $0.key == key } ?? all[all.count - 1] }
    public static let efforts: [(key: String, label: String)] = [("easy", "Easy"), ("steady", "Steady"), ("hard", "Hard")]
    func met(_ effort: String) -> Double { met[Self.efforts.firstIndex { $0.key == effort } ?? 1] }

    /// The active calories (above resting) of a session: the warm-up and cool-down at the easy effort.
    public func kcal(main: Double, easy: Double, effort: String, kg: Double) -> Double {
        JS.round(((met(effort) - 1) * main + (met[0] - 1) * easy) / 60 * kg)
    }
}

/// A session that is cardio other than a run.
public func isCardio(_ s: JSONObject) -> Bool { s.string("type") == "cardio" }

public enum Cardio {
    /// What was logged on the day, newest last.
    public static func logged(_ records: RecordBag, on date: String) -> [(key: String, sn: JSONObject)] {
        records.keys(prefix: "training:\(date):").compactMap { k in records.object(k).map { (k, $0) } }
            .filter { isCardio($0.1) }.sorted { ($0.1.number("timestamp") ?? 0) < ($1.1.number("timestamp") ?? 0) }
    }
    /// Every cardio session up to a day, oldest first.
    public static func all(_ records: RecordBag, upTo t: String) -> [JSONObject] {
        records.keys(prefix: "training:").compactMap { records.object($0) }.filter { isCardio($0) && ($0.string("date") ?? "~") <= t }
            .sorted { ($0.string("date") ?? "", $0.number("timestamp") ?? 0) < ($1.string("date") ?? "", $1.number("timestamp") ?? 0) }
    }
    /// What the Cardio pill opens: the run, unless there is no run on today and another machine is logged.
    public static func pillType(_ records: RecordBag, today: String) -> String {
        let run = ["am", "pm"].contains { records.object("weekplan:\(today):\($0)")?.string("type") == "run" }
            || Today.findLoggedSession(records, date: today, slot: nil, type: "run") != nil
        return !run && !logged(records, on: today).isEmpty ? "cardio" : "run"
    }

    /* THE WEEK'S MINUTES, against the health guideline (WHO 2020: 150 to 300 minutes of moderate
       activity a week, or half that of vigorous): a vigorous minute counts double. Vigorous is 6 METs
       or more for a session logged here, and by heart rate for one only a watch saw: 60% of the way
       from resting to maximum, or 77% of maximum with no resting rate (ACSM); with no heart rate it
       counts once. Runs count double unless they were mostly walking. */
    public static let weekAim = 150.0, weekTop = 300.0
    static let watchKinds: Set<String> = ["cycle", "swim", "cardio", "conditioning", "walk"]
    /// Slower than this is a walk with some jogging in it (6.4 km/h is where jogging reaches 6 METs).
    static let walkingPace = 9.4
    static let vigorousReserve = 0.6, vigorousOfMax = 0.77

    static func runMinutes(_ minutes: Double?, _ km: Double?) -> Double {
        let m = max(0, minutes ?? 0), d = max(0, km ?? 0)
        if m > 0, d > 0, m / d > walkingPace { return m }
        return 2 * (m > 0 ? m : d * 6)
    }
    /// One session's minutes toward the guideline.
    static func counted(_ s: JSONObject) -> Double {
        let m = max(0, s.number("durationMin") ?? 0)
        if s.string("type") == "run" {
            if s.bool("walkRun") == true, s.number("distanceKm") ?? 0 <= 0 { return m }
            return runMinutes(s.number("durationMin"), s.number("distanceKm"))
        }
        guard isCardio(s) else { return 0 }
        let k = CardioKind.of(s.string("machine")), easy = min(m, (s.number("warmMin") ?? 0) + (s.number("coolMin") ?? 0))
        return (m - easy) * (k.met(s.string("effort") ?? "steady") >= 6 ? 2 : 1) + easy * (k.met[0] >= 6 ? 2 : 1)
    }
    /// The seven days ending on each of the last `n` weeks' ends (the last ends today).
    public static func weeks(_ records: RecordBag, today t: String, n: Int) -> [Double] {
        var out = Array(repeating: 0.0, count: n)
        func add(_ d: String, _ m: Double) { let ago = Day.between(d, t); if ago >= 0, ago < 7 * n { out[n - 1 - ago / 7] += m } }
        var hand: [String: [Session]] = [:], ran = Set<String>()
        for k in records.keys(prefix: "training:") {
            guard let s = records.object(k), let d = s.string("date"), !d.isEmpty else { continue }
            if isCardio(s), let x = records.decode(k, as: Session.self) { hand[d, default: []].append(x) }
            if s.string("type") == "run" { ran.insert(d) }
            add(d, counted(s))
        }
        let days = (0..<(7 * n)).map { Day.shift(t, -$0) }
        let entries = days.map { d -> SignalEntry? in records.decode("entry:\(d)") }
        let maxHR: Double = {
            guard let y = records.string("settings:birthYear").flatMap({ Double($0.trimmingCharacters(in: .whitespaces)) }), let now = Double(t.prefix(4)), now - y > 10, now - y < 100 else { return 190 }
            return 208 - 0.7 * (now - y)
        }()
        let rest = JS.median(entries.prefix(30).compactMap { $0?.restingHR }.filter { $0 > 30 })
        func hard(_ hr: Double?) -> Bool {
            guard let hr, hr > 0 else { return false }
            return hr >= (rest.map { $0 + vigorousReserve * (maxHR - $0) } ?? vigorousOfMax * maxHR)
        }
        for (d, e) in zip(days, entries) {
            guard let e else { continue }
            // Only the watch's own copy of a session logged here is left out, not the day's others.
            let all = e.appleWorkouts ?? [], copies = Signal.cardioCopies(all, of: hand[d] ?? [])
            for (k, w) in all.enumerated() where !copies.contains(k) && watchKinds.contains(w.kind ?? "") {
                add(d, max(0, w.durationMin ?? 0) * (hard(w.avgHR) ? 2 : 1))
            }
            if !ran.contains(d) { for r in e.appleRuns ?? [] { add(d, runMinutes(r.durationMin, r.distanceKm)) } }
        }
        return out.map { JS.round($0) }
    }
}

// MARK: the log form

public struct CardioLog: Equatable {
    public let date: String, slot: String
    public private(set) var machine: String
    public var warm: String, main: String, cool: String
    public var level: String, effort: String, distance: String
    /// Typed from the machine's screen; empty: worked out.
    public var kcalText: String
    public var notes: String
    public let units: Units
    let kg: Double
    /// The saved session this writes back to, and what it held.
    public private(set) var editKey: String?
    /// Opened from Progress to correct that one session: another machine corrects it. From Train,
    /// another machine is another session.
    let correcting: Bool
    /// The warm-up, main and cool-down as filled in, to tell what was typed since.
    var filled: [String] = []
    let draftKey: String
    /// Everything filled in, to tell a change that is worth keeping.
    public var typed: [String] { [machine, warm, main, cool, level, effort, distance, kcalText, notes] }
    public private(set) var last: JSONObject?
    let past: [JSONObject]
    let records: RecordBag
    var kmWas: Double?

    public var kind: CardioKind { .of(machine) }

    /// `machine` nil: the session being edited, the one left half filled in, the day's last one
    /// logged, else the machine used last.
    public init(_ t: Today, machine: String? = nil) {
        date = t.day.today; slot = t.slot; records = t.records
        units = Units(t.records); kg = HealthWorkout.weight(t.records, today: t.day.today)
        past = Cardio.all(t.records, upTo: t.day.today)
        warm = ""; main = ""; cool = ""; level = ""; effort = "steady"; distance = ""; kcalText = ""; notes = ""
        self.machine = "stairs"; editKey = nil
        correcting = t.editKey != nil; draftKey = t.draftKey
        if !correcting, let f = t.records.object(t.draftKey)?.object("form"), f.string("kind") == "cardio",
           let m = f.string("machine"), machine == nil || machine == m {
            start(m)
            editKey = f.string("editKey").flatMap { t.records.object($0) != nil ? $0 : nil }
            last = lastOne(m)
            func box(_ k: String) -> String { f.string(k) ?? "" }
            warm = box("warm"); main = box("main"); cool = box("cool"); level = box("level"); effort = f.string("effort") ?? "steady"
            distance = box("distance"); kcalText = box("kcal"); notes = box("notes")
            filled = f.strings("filled") ?? filled
            return
        }
        let today = Cardio.logged(t.records, on: t.day.today)
        let again = machine.map { m in today.last { CardioKind.of($0.sn.string("machine")).key == m } } ?? today.last
        if let k = t.editKey ?? again?.key, let s = t.records.object(k), isCardio(s) {
            self.machine = CardioKind.of(s.string("machine")).key
            editKey = k; last = nil
            fill(s, whole: true)
            filled = [warm, main, cool]
        } else { start(machine ?? past.last.map { CardioKind.of($0.string("machine")).key } ?? "stairs") }
    }

    /// Another machine: the session already saved today on it, else a new one, its boxes as you last
    /// did it (minutes already typed stay). The session that was open is left as it was saved.
    public mutating func pick(_ m: String) {
        guard m != machine else { return }
        if correcting { machine = m; last = lastOne(m); return }   // a correction keeps its numbers
        let typed = [warm, main, cool], old = filled
        editKey = nil
        if let k = Cardio.logged(records, on: date).last(where: { CardioKind.of($0.sn.string("machine")).key == m })?.key, let s = records.object(k) {
            machine = m; editKey = k; last = nil
            fill(s, whole: true); filled = [warm, main, cool]
            return
        }
        start(m)
        if old.count == 3 {
            if typed[0] != old[0] { warm = typed[0] }
            if typed[1] != old[1] { main = typed[1] }
            if typed[2] != old[2] { cool = typed[2] }
        }
    }
    /// The same machine a second time today: a new session beside the saved one.
    public var canStartAnother: Bool { editKey != nil && !correcting }
    public mutating func another() {
        guard canStartAnother else { return }
        editKey = nil; notes = ""
        start(machine)
    }
    mutating func start(_ m: String) {
        machine = CardioKind.of(m).key
        last = lastOne(machine)
        if let l = last { fill(l, whole: false) } else { warm = "5"; main = "20"; cool = "5"; level = ""; effort = "steady"; distance = ""; kcalText = "" }
        filled = [warm, main, cool]
    }

    /// The form as it stands, kept until it is saved. A correction keeps no draft.
    public func draftRecords(nowMs: Double, records: RecordBag) -> [RecordWrite] {
        guard !correcting else { return [] }
        var f = JSONObject([("kind", .string("cardio")), ("machine", .string(machine)), ("warm", .string(warm)), ("main", .string(main)), ("cool", .string(cool)),
                            ("level", .string(level)), ("effort", .string(effort)), ("distance", .string(distance)), ("kcal", .string(kcalText)), ("notes", .string(notes)),
                            ("filled", .array(filled.map { .string($0) }))])
        if let k = editKey { f["editKey"] = .string(k) }
        return [(draftKey, .object(JSONObject([("rows", .array([])), ("runMin", .string("")),
                                               ("form", .object(FormDraft.start(f, key: draftKey, records: records, begun: true, nowMs: nowMs)))])))]
    }
    func lastOne(_ m: String) -> JSONObject? {
        past.last { CardioKind.of($0.string("machine")).key == m && $0.number("timestamp") != editKey.flatMap { records.object($0)?.number("timestamp") } }
    }
    /// `whole`: a session as saved. Otherwise what you set beforehand; the distance and the
    /// machine's calories are this session's own to read off.
    private mutating func fill(_ s: JSONObject, whole: Bool) {
        let w = s.number("warmMin") ?? 0, c = s.number("coolMin") ?? 0
        func box(_ v: Double) -> String { v > 0 ? JS.str(JS.round(v)) : "" }
        warm = box(w); cool = box(c); main = box(max(0, (s.number("durationMin") ?? 0) - w - c))
        level = s.number("level").map { JS.str($0) } ?? ""
        effort = s.string("effort") ?? "steady"
        distance = ""; kcalText = ""; kmWas = nil
        guard whole else { return }
        if let km = s.number("distanceKm"), km > 0 { distance = units.mi ? units.distanceNumber(km) : JS.str(km); kmWas = km }
        if s.bool("kcalOwn") == true { kcalText = s.number("kcal").map { JS.str($0) } ?? "" }
        notes = s.string("notes") ?? ""
    }

    static func num(_ s: String) -> Double { max(0, plainDecimal(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) ?? 0) }
    public var minutes: Double { Self.num(warm) + Self.num(main) + Self.num(cool) }
    public var kcalGuess: Double { kind.kcal(main: Self.num(main), easy: Self.num(warm) + Self.num(cool), effort: effort, kg: kg) }
    public var kcal: Double { let k = Self.num(kcalText); return k > 0 ? k : kcalGuess }

    /// "Last time: 30 min · level 8 · 260 kcal"
    public var lastLine: String? { last.map { "Last time: " + units.text(CardioLog.line($0)) } }
    /// A saved session in one line.
    public static func line(_ s: JSONObject) -> String {
        let k = CardioKind.of(s.string("machine"))
        var parts = ["\(JS.str(JS.round(s.number("durationMin") ?? 0))) min"]
        if let l = s.number("level"), l > 0, k.level != nil { parts.append(k.key == "incline" ? "\(JS.str(l))% incline" : "level \(JS.str(l))") }
        if let km = s.number("distanceKm"), km > 0 { parts.append("\(JS.str(km)) km") }
        if let c = s.number("kcal"), c > 0 { parts.append("\(JS.str(JS.round(c))) kcal") }
        return parts.joined(separator: " \u{00B7} ")
    }
    public func barLine() -> String { "\(JS.str(JS.round(minutes))) min \u{00B7} \(JS.str(JS.round(kcal))) kcal" }

    public static let minutesWheel = Wheel(title: "Minutes", min: 0, max: 180, step: 1, unit: "min")
    public static let kcalWheel = Wheel(title: "Calories", min: 0, max: 1500, step: 5, unit: "kcal")
    public var levelWheel: Wheel {
        machine == "incline" ? Wheel(title: "Incline", min: 0, max: 15, step: 0.5, decimals: 1, unit: "%") : Wheel(title: "Level", min: 0, max: 25, step: 1, unit: "level")
    }

    public func save(nowMs: Double) -> FormSave {
        guard minutes > 0 else { return FormSave(writes: [], toast: "Add the minutes first", isError: true, logged: false) }
        let old = editKey.flatMap { records.object($0) }
        let ts = old?.number("timestamp") ?? nowMs
        var s = JSONObject([("date", .string(date)), ("slot", .string(old?.string("slot") ?? slot)), ("type", .string("cardio")), ("timestamp", .number(ts)),
                            ("machine", .string(machine)), ("durationMin", .number(minutes)), ("warmMin", .number(Self.num(warm))), ("coolMin", .number(Self.num(cool))),
                            ("effort", .string(effort)), ("kcal", .number(kcal)), ("kcalOwn", .bool(Self.num(kcalText) > 0))])
        s["level"] = kind.level != nil && Self.num(level) > 0 ? .number(Self.num(level)) : .null
        let km = kind.hasDistance ? (units.mi ? units.km(fromInput: distance, was: kmWas) : Self.num(distance)) ?? 0 : 0
        s["distanceKm"] = km > 0 ? .number(km) : .null
        s["notes"] = .string(notes)
        if let old { s = LogSheet.overSaved(s, old) }
        let key = editKey ?? "training:\(date):\(JS.str(ts))"
        var out: [RecordWrite] = [(key, .object(s))]
        if old == nil || records.object("sessionSummary:\(date)")?.number("timestamp") == ts { out.append(("sessionSummary:\(date)", .object(s))) }
        if !correcting, records[draftKey] != nil { out.append((draftKey, nil)) }
        return FormSave(writes: out, toast: old != nil ? "\(kind.label) updated" : "Saved & logged", isError: false, logged: true)
    }
    public static func == (a: CardioLog, b: CardioLog) -> Bool {
        a.machine == b.machine && a.warm == b.warm && a.main == b.main && a.cool == b.cool && a.level == b.level && a.effort == b.effort
            && a.distance == b.distance && a.kcalText == b.kcalText && a.notes == b.notes && a.editKey == b.editKey
    }
}

// MARK: Progress › Cardio

public struct CardioPage: Equatable {
    public struct Row: Equatable {
        public var key: String, name: String, sub: String
        /// How the level (or the minutes) moved over the last eight weeks: "+2 level"; nil with one session.
        public var change: String?, up: Bool
        public var spark: [Double]
    }
    /// The last seven days' minutes toward the guideline, and the last eight weeks'.
    public let minutes: Double
    public let weeks: [Double]
    public let caption: String
    public let rows: [Row]
    /// The eight weeks' minutes by the day each week ends, for the page's line.
    public let points: [MetricDetail.Point]
    /// This week against the last, as the pill says it: "+20 min".
    public let change: TrackScreen.Delta?
    public static let explain = "The line is your minutes each week; the band is the 150 to 300 that health guidelines ask for. Hard minutes and runs count double."
    public func trend(width: Double, timeZone: TimeZone) -> TrendChart? {
        TrendChart(points: points, width: width, zone: ChartBand(lo: Cardio.weekAim, hi: Cardio.weekTop, label: "Healthy, 150 to 300"), roomAtStart: true, timeZone: timeZone)
    }

    public init(day: AppDay, records: RecordBag) {
        let t = day.today, u = Units(records)
        weeks = Cardio.weeks(records, today: t, n: 8)
        minutes = weeks[7]
        let wk = weeks
        points = wk.indices.map { i in MetricDetail.Point(x: Day.shift(t, -7 * (7 - i)), y: wk[i]) }
        let d = wk[7] - wk[6]
        change = abs(d) < 1 ? nil : TrackScreen.Delta(text: (d > 0 ? "+" : "\u{2212}") + JS.str(JS.round(abs(d))) + " min", good: d > 0)
        let left = Cardio.weekAim - minutes
        caption = left > 0 ? "\(JS.str(left)) min to the healthy minimum of 150 a week"
            : minutes <= Cardio.weekTop ? "In the healthy range, 150 to 300 a week" : "Past 300 a week: plenty. Keep your legs for the lifts"
        let from = Day.shift(t, -55)
        var out: [Row] = []
        // Running first: it is the main one.
        let runs = records.keys(prefix: "training:").compactMap { records.object($0) }
            .filter { $0.string("type") == "run" && ($0.string("date") ?? "") >= from && ($0.string("date") ?? "~") <= t && ($0.number("distanceKm") ?? 0) > 0 }
            .sorted { ($0.string("date") ?? "", $0.number("timestamp") ?? 0) < ($1.string("date") ?? "", $1.number("timestamp") ?? 0) }
        if !runs.isEmpty {
            let km = runs.map { u.shownDistance($0.number("distanceKm")!) }
            // The change, as the machines' pills: these four weeks against the four before.
            let mid = Day.shift(t, -28)
            func total(_ on: (String) -> Bool) -> Double { JS.round(runs.filter { on($0.string("date") ?? "") }.reduce(0) { $0 + u.shownDistance($1.number("distanceKm")!) } * 10) / 10 }
            let now = total { $0 > mid }, was = total { $0 <= mid }, d = JS.round((now - was) * 10) / 10
            out.append(Row(key: "run", name: "Running", sub: "\(JS.str(now)) \(u.d) in 4 weeks",
                           change: was == 0 ? nil : d == 0 ? "Same" : (d > 0 ? "+" : "\u{2212}") + "\(JS.str(abs(d))) \(u.d)", up: d > 0, spark: km.count > 1 ? km : []))
        }
        let all = Cardio.all(records, upTo: t).filter { ($0.string("date") ?? "") >= from }
        for k in CardioKind.all {
            let mine = all.filter { CardioKind.of($0.string("machine")).key == k.key }
            guard let l = mine.last else { continue }
            let levels = mine.compactMap { $0.number("level") }.filter { $0 > 0 }
            let mins = mine.map { $0.number("durationMin") ?? 0 }
            let byLevel = k.level != nil && levels.count > 1 && levels.count == mine.count && levels.first != levels.last
            let v = byLevel ? levels : mins
            let d = v.count > 1 ? v[v.count - 1] - v[0] : 0
            let word = byLevel ? (k.key == "incline" ? "%" : " level\(abs(d) == 1 ? "" : "s")") : " min"
            // "Level 9, 30 min".
            let minutes = "\(JS.str(JS.round(l.number("durationMin") ?? 0))) min", lv = k.level == nil ? 0 : l.number("level") ?? 0
            let sub = lv > 0 ? (k.key == "incline" ? "Incline \(JS.str(lv))%, " : "Level \(JS.str(lv)), ") + minutes : minutes
            out.append(Row(key: k.key, name: k.label, sub: sub,
                           change: mine.count < 2 ? nil : d == 0 ? "Same" : (d > 0 ? "+" : "\u{2212}") + JS.str(JS.round(abs(d) * 10) / 10) + word, up: d > 0, spark: v.count > 1 ? v : []))
        }
        rows = out
    }
}

/// Made-up cardio for the screenshots.
public enum CardioDemo {
    public static func writes(day: AppDay) -> [RecordWrite] {
        func s(_ ago: Int, _ m: String, _ min: Double, _ level: Double?, _ effort: String, _ kcal: Double, _ km: Double? = nil) -> RecordWrite {
            let d = Day.shift(day.today, -ago), ts = day.nowMs - Double(ago) * 864e5
            return ("training:\(d):\(JS.str(ts))", .object(JSONObject([("date", .string(d)), ("slot", .string("pm")), ("type", .string("cardio")), ("timestamp", .number(ts)),
                ("machine", .string(m)), ("durationMin", .number(min)), ("warmMin", .number(5)), ("coolMin", .number(5)), ("effort", .string(effort)),
                ("level", level.map { .number($0) } ?? .null), ("distanceKm", km.map { .number($0) } ?? .null), ("kcal", .number(kcal)), ("notes", .string(""))])))
        }
        return [s(24, "stairs", 20, 6, "steady", 160), s(17, "stairs", 25, 7, "steady", 205), s(10, "stairs", 25, 8, "steady", 210), s(3, "stairs", 30, 9, "steady", 265),
                s(12, "bike", 30, 8, "easy", 150, 11), s(5, "bike", 40, 8, "easy", 200, 15)]
    }
}
