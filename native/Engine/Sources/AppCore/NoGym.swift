import Foundation
import Engine
import StoreCore

/* NO GYM FOR A FEW DAYS. The lift days up to the one you pick are made again from what you have: the same
   days, the same muscles in the same order, other lifts. Runs, mobility and matches stay. What each day held
   is kept (settings:nogym), so "Back at the gym" puts the rest of it back early; the days after were never
   touched, so it ends by itself. Days planned while it lasts are planned without a gym too (the planner's
   equipmentPrefs reads the same record). */
public enum NoGym {
    public enum Kit: String, CaseIterable {
        case nothing, bands, dumbbells
        public var label: String {
            switch self {
            case .nothing: return "Nothing"
            case .bands: return "Bands"
            case .dumbbells: return "Dumbbells"
            }
        }
        /// "Bodyweight sessions": over the note on Train.
        public var sessions: String { words.prefix(1).uppercased() + words.dropFirst() + (self == .nothing ? " sessions" : "") }
        /// "become bodyweight", "become band and bodyweight".
        var words: String {
            switch self {
            case .nothing: return "bodyweight"
            case .bands: return "bands and bodyweight"
            case .dumbbells: return "dumbbells and bodyweight"
            }
        }
    }
    public static let key = Plan.noGymKey
    /// On a session made without a gym.
    public static let mark = "noGym"

    /// Where a day is trained: `home` with no gym (the setup, a day at home, or a few days without one), and
    /// whether there is a pull-up bar there.
    public static func at(_ date: String, records: RecordBag) -> (home: Bool, bar: Bool) {
        let setup = records.object("settings:trainingSetup")
        if let o = records.object(key), (o.string("from") ?? "~") <= date, date < (o.string("back") ?? "") { return (true, o.bool("bar") == true) }
        let home = setup?.bool("bodyweightAll") == true
            || (Day.number(date) != nil && (setup?.strings("homeDays") ?? []).contains(ProgramSetup.weekdays[Day.weekdayMon0(date)]))
        return (home, setup?.bool("pullupBar") == true)
    }
    /// The record: `bar` is written only when there is one.
    static func record(_ kit: Kit, bar: Bool, from: String, back: String) -> JSONObject {
        var o = JSONObject([("kit", .string(kit.rawValue)), ("from", .string(from)), ("back", .string(back))])
        if bar { o.setBool("bar", true) }
        return o
    }

    // MARK: starting

    /// The last day without a gym to offer, soonest first (then a day of your own).
    public static func ends(today t: String) -> [(date: String, label: String)] {
        let d = Day.weekdayMon0(t)
        var out: [(String, String)] = []
        if d < 4 { out.append((Day.shift(t, 4 - d), "Friday")) }
        if d < 6 { out.append((Day.shift(t, 6 - d), "Sunday")) }
        if out.count < 2 { out.append((Day.shift(t, 13 - d), "Next Sunday")) }
        if out.count < 2 { out.insert((Day.shift(t, 11 - d), "Friday"), at: 0) }
        return out
    }
    /// The furthest day that can be picked.
    public static let most = 28

    public struct Offer {
        public var lines: [String]
        /// The days changed.
        public var days: [String]
        public var outcome: ProgramMore.Outcome
    }

    /// `last`: the last day without a gym. `bar`: there is a pull-up bar.
    public static func plan(_ kit: Kit, bar: Bool = false, last: String, day: AppDay, records: RecordBag, content: EngineContent) -> Offer {
        // Changing one with days off laid over it: they come off first and go back on after.
        if spell(day: day, records: records) != nil {
            var o: Offer? = nil
            if let r = Layers.under(key, over: EaseOff.key, day: day, records: records, content: content, { bare in
                o = plan(kit, bar: bar, last: last, day: day, records: bare, content: content); return o?.outcome
            }), var out = o { out.outcome = r; return out }
        }
        let t = day.today, end = min(max(last, t), Day.shift(t, most)), back = Day.shift(end, 1)
        var m = EaseOff.Maker(records: records, day: day, content: content)
        // Changing one that is running starts again from the gym sessions.
        if let o = records.object(key) { _ = m.restore(o, from: t); m.forget() }
        let changed = fit(&m, kit, bar: bar, from: t, to: back)
        let names = "Your gym sessions are back on \(EaseOff.name(back, today: t))."
        let n = changed.count
        // One already begun is left alone.
        let begun = !m.open(from: t, to: Day.shift(t, 1)).contains(t) && WeekCount([t], today: t, records: records).left(on: t).contains { $0.kind == "strength" }
        let first = n == 0 ? begun ? "Today\u{2019}s session is under way, so it stays. New ones are planned without a gym." : "No lift days are planned until then. New ones are planned without a gym."
            : "\(n) lift day\(n == 1 ? "" : "s") \(n == 1 ? "becomes" : "become") \(kit.words)\(bar ? ", with your bar" : "")."
        let w = EaseOff.last(m.kept(key, record(kit, bar: bar, from: t, back: back)))
        return Offer(lines: [first, names.replacingOccurrences(of: "on tomorrow", with: "tomorrow")], days: changed,
                     outcome: .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: "No gym until \(EaseOff.name(back, today: t))", isError: false))
    }

    // MARK: while it lasts

    public struct Spell: Equatable {
        public var kit: Kit, bar: Bool, from: String, back: String
        public var headline: String
    }
    public static func spell(day: AppDay, records: RecordBag) -> Spell? {
        let t = day.today
        guard let o = records.object(key), let kit = Kit(rawValue: o.string("kit") ?? ""), let from = o.string("from"), let back = o.string("back"),
              from <= t, t < back else { return nil }
        return Spell(kit: kit, bar: o.bool("bar") == true, from: from, back: back, headline: "No gym until \(EaseOff.name(back, today: t))")
    }

    /// Whether Train asks: not while it lasts, nor when every week is planned without a gym already.
    public static func offered(day: AppDay, records: RecordBag) -> Bool {
        spell(day: day, records: records) == nil && records.object("settings:trainingSetup")?.bool("bodyweightAll") != true
            && !records.keys(prefix: "weekplan:").filter { k in k.split(separator: ":").dropFirst().first.map { String($0) >= day.today } ?? false }
                .allSatisfy { records.object($0)?.string("type") != "strength" }
    }

    /// Back early: what is left goes back as it was planned.
    public static func over(day: AppDay, records: RecordBag, content: EngineContent) -> ProgramMore.Outcome? {
        guard spell(day: day, records: records) != nil, let o = records.object(key) else { return nil }
        if let r = Layers.under(key, over: EaseOff.key, day: day, records: records, content: content, { over(day: day, records: $0, content: content) }) { return r }
        var m = EaseOff.Maker(records: records, day: day, content: content)
        let changed = m.restore(o, from: day.today)
        let w = LogSheet.withMirrors(m.writes, records: records) + [(key: key, value: nil)]
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) },
                     message: changed ? "Back to the gym plan. Sessions you changed stay as they are" : "Back to the gym plan", isError: false)
    }

    /// The same spell laid again over the days as they are now in `records`.
    static func again(_ o: JSONObject, day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        guard let kit = Kit(rawValue: o.string("kit") ?? ""), let from = o.string("from"), let back = o.string("back") else { return [] }
        var m = EaseOff.Maker(records: records, day: day, content: content)
        let bar = o.bool("bar") == true
        _ = fit(&m, kit, bar: bar, from: day.today, to: back)
        return EaseOff.last(m.kept(key, record(kit, bar: bar, from: from, back: back)))
    }

    /* A SESSION THAT LANDS ON ONE OF ITS DAYS, or leaves one: planned again, moved, swapped, or a missed one given a
       new day. One that comes in is made from what you have, and its gym session kept; one that goes past the last day
       is its gym session again. Every write to the plan while it lasts comes through here. */
    public static func settled(_ writes: [RecordWrite], day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        guard let s = spell(day: day, records: records), let o = records.object(key),
              // A spell beginning or ending has done this itself, and a coach's plan stays as sent.
              !writes.contains(where: { [key, EaseOff.key, PersonalSync.acceptedKey].contains($0.key) }) else { return writes }
        let t = day.today, keys = Set(writes.map(\.key).filter { $0.hasPrefix("weekplan:") })
        var bag = records
        for w in writes { bag.set(w.key, w.value) }
        let kept = o.objects("before") ?? []
        func names(_ b: JSONObject?) -> Set<String> { Set((b?.object("details")?.objects("exercises") ?? []).compactMap { $0.string("name") }) }
        var out: [RecordWrite] = [], more: [JSONObject] = [], arrived: Set<String> = []
        for k in keys.sorted() {
            let p = k.split(separator: ":").map(String.init)
            guard p.count == 3, p[1] >= t, let b = bag.object(k), b.string("type") == "strength" else { continue }
            let inside = p[1] < s.back
            if b.object("details")?.bool(mark) == true {
                guard let e = kept.first(where: { AutoAdjust.same($0["now"], .object(b)) }), let was = e["was"], was != .null else { continue }
                if inside { if e.string("key") != k { more.append(JSONObject([("key", .string(k)), ("was", was), ("now", .object(b))])) } }
                else { bag.set(k, was); out += PlanKeep.marking([(key: k, value: was)]) }
            } else if inside {
                // A lift you changed in the session that was there is your own doing.
                let had = names(records.object(k)), has = names(b)
                if !had.isEmpty, had.intersection(has).count * 2 >= has.count { continue }
                arrived.insert(k)
            }
        }
        var m = EaseOff.Maker(records: bag, day: day, content: content)
        if !arrived.isEmpty { _ = fit(&m, s.kit, bar: s.bar, from: t, to: s.back, only: arrived) }
        out += m.writes
        guard !out.isEmpty || !more.isEmpty else { return writes }
        more += m.before.map { b in JSONObject([("key", .string(b.key)), ("was", b.was ?? .null), ("now", m.bag[b.key] ?? .null)]) }
        var r = o
        r["before"] = .array((kept + more).suffix(120).map { .object($0) })
        return EaseOff.last(LogSheet.withMirrors(writes.filter { !$0.key.hasPrefix("planned_session:") } + out, records: records) + (more.isEmpty ? [] : [(key: key, value: .object(r))]))
    }

    // MARK: the sessions

    /// Lifts for each part of the body, best first. Only what the kit can do: no bar, bench or machine.
    /// A step or a chair is all any of them asks for.
    static let floor: [String: [String]] = [
        "quads_knees": ["Bulgarian Split Squat", "Walking Lunge", "Cossack Squat", "Split squat"],
        "hamstrings": ["Sliding Leg Curl", "Single-Leg Glute Bridge", "Glute Bridge"],
        "glutes": ["Single-Leg Glute Bridge", "Step-Up", "Glute Bridge"],
        "hips": ["Step-Up", "Glute Bridge", "Side-lying clamshell"],
        "lower_back": ["Superman", "Bird Dog"],
        "chest": ["Push-up", "Diamond Push-up", "Elevated push-up"],
        "shoulders": ["Pike Push-up", "Push-up Plus", "Wall slide"],
        "triceps": ["Diamond Push-up", "Bodyweight Skullcrusher"],
        "biceps": ["Isometric Towel Curl", "Self-resisted curl"],
        "thoracic": ["Prone Y-T-W Raise", "Superman", "Wall slide with reach"],
        "rear_delts": ["Prone Y-T-W Raise", "Wall slide with reach"],
        "calves": ["Single-Leg Calf Raise", "Bent-knee calf raise", "Bodyweight calf raise"],
        "ankles": ["Heel walk", "Single-leg multidirectional reach"],
        "adductors": ["Cossack Squat", "Side-lying adduction"],
        "core": ["Dead bug", "Side Plank", "Hollow Body Rock", "Reverse crunch", "Plank"],
        "neck": ["Chin tuck", "Gentle neck isometric"],
        "forearms": ["Isometric Towel Curl"],
    ]
    static let extra: [Kit: [String: [String]]] = [
        .nothing: [:],
        .bands: [
            "hips": ["Lateral band walk", "Clamshell"], "shoulders": ["Pike Push-up", "Band External Rotation"],
            "triceps": ["Diamond Push-up", "Band pushdown"], "biceps": ["Band curl"], "thoracic": ["Face Pull", "Band pull-apart"],
            "rear_delts": ["Band pull-apart", "Face Pull"], "adductors": ["Standing Band Adduction"], "core": ["Pallof Press"],
        ],
        .dumbbells: [
            "quads_knees": ["Goblet Squat", "Bulgarian Split Squat", "Walking Lunge"], "hamstrings": ["Romanian Deadlift", "Single-Leg RDL"],
            "glutes": ["Split squat (dumbbell)", "Single-Leg RDL"], "hips": ["Step-Up", "Single-Leg RDL"], "lower_back": ["Romanian Deadlift"],
            "chest": ["Floor Press", "Push-up"], "shoulders": ["Dumbbell Shoulder Press", "Lateral Raise"], "side_delts": ["Lateral Raise"],
            "triceps": ["Overhead Dumbbell Extension", "Tricep Kickback"], "biceps": ["Bicep Curl", "Hammer Curl"],
            "thoracic": ["Dumbbell Row", "Reverse Fly"], "rear_delts": ["Reverse Fly", "Rear-delt row"], "forearms": ["Reverse Wrist Curl", "Wrist Curl"],
            "adductors": ["Sumo Goblet Squat"], "core": ["Dumbbell side bend"],
        ],
    ]
    /// What a pull-up bar adds.
    static let hanging: [String: [String]] = ["thoracic": ["Pull-up", "Chin-Up"], "biceps": ["Chin-Up"], "core": ["Hanging Leg Raise"], "forearms": ["Dead Hang"]]
    static let hangs = Set(hanging.values.flatMap { $0 })
    /// Marked bodyweight in the library, yet done on dip bars, or a bar low enough to row from.
    static let needsGym: Set<String> = ["Dip", "Inverted Row", "Explosive Inverted Row"]
    static func pool(_ area: String, _ kit: Kit, bar: Bool = false) -> [String] {
        let same = ["front_delts": "shoulders", "side_delts": "shoulders", "upper_back": "thoracic", "lats": "thoracic"]
        let own = extra[kit]?[area] ?? []
        let a = floor[area] == nil ? same[area] ?? area : area
        var out: [String] = bar ? hanging[area] ?? hanging[a] ?? [] : []
        out += own
        if own.isEmpty || a != area { out += extra[kit]?[a] ?? [] }
        out += floor[a] ?? floor["core"]!
        var seen = Set<String>()
        out = out.filter { seen.insert($0).inserted }
        return out
    }
    /// Whether a lift can be done with the kit as it is written.
    static func works(_ name: String, _ kit: Kit, bar: Bool = false, _ content: EngineContent) -> Bool {
        if needsGym.contains(name) { return false }
        if Plan.needsBar.contains(name) { return bar && hangs.contains(name) }
        if floor.values.contains(where: { $0.contains(name) }) || (extra[kit] ?? [:]).values.contains(where: { $0.contains(name) }) { return true }
        let id = content.guess(name)?.exerciseId, e = id.map { content.planLibraries["EXERCISE_LIBRARY"][$0] }
        // The nearest library lift only speaks for one of the same name.
        guard let e, Today.histKey(e["name"].text) == Today.histKey(name), !needsGym.contains(e["name"].text), !Plan.needsBar.contains(e["name"].text) else { return false }
        var has: Set<String> = ["bodyweight"]
        if kit == .bands { has.insert("band") }
        if kit == .dumbbells { has.insert("dumbbell") }
        let q = e["equipment"].strs
        return !q.isEmpty && q.allSatisfy { has.contains($0) }
    }

    /// Makes each open lift day in [from, to) again. Returns the days changed.
    static func fit(_ m: inout EaseOff.Maker, _ kit: Kit, bar: Bool = false, from: String, to: String, only: Set<String>? = nil) -> [String] {
        let C = m.content
        let p = PlanBridge.planner(m.bag, content: C, today: m.day.today)
        var used: [String: Int] = [:], days: [String] = []
        for d in m.open(from: from, to: to) {
            for s in ["am", "pm"] {
                let k = "weekplan:\(d):\(s)"
                guard only?.contains(k) != false, var b = m.bag.object(k), b.string("type") == "strength", var x = b.object("details"), let was = x.objects("exercises"), !was.isEmpty else { continue }
                var here = Set(was.compactMap { $0.string("name") }.filter { works($0, kit, bar: bar, C) }.map(Today.histKey))
                var out: [JSONObject] = [], swapped = false
                for e in was {
                    let name = e.string("name") ?? ""
                    if works(name, kit, bar: bar, C) { out.append(e); continue }
                    swapped = true
                    let area = e.string("area").flatMap { $0.isEmpty ? nil : $0 } ?? C.guess(name)?.primary ?? "core"
                    // Not twice in a session; the one done least these days; nothing an injury rules out.
                    let choices = pool(area, kit, bar: bar).enumerated().filter { !here.contains(Today.histKey($0.element)) }
                        .sorted { let a = used[$0.element] ?? 0, z = used[$1.element] ?? 0; return a != z ? a < z : $0.offset < $1.offset }.map(\.element)
                    guard let to = choices.first(where: { n in
                        guard let id = C.guess(n)?.exerciseId else { return true }
                        return !p.injuryRulesOut(id)
                    }) else { continue }
                    here.insert(Today.histKey(to)); used[to, default: 0] += 1
                    out.append(lift(to, instead: e, kit, C))
                }
                guard swapped, !out.isEmpty else { continue }
                x["exercises"] = .array(out.map { .object($0) })
                x.setBool(mark, true)
                // One the plan has just made is still the plan's: a replan may change it.
                if only == nil { x.setBool(PlanKeep.mark, true) }
                b["details"] = .object(x)
                m.put(k, .object(b))
                if !days.contains(d) { days.append(d) }
            }
        }
        return days
    }

    /// The lift in another's place: its sets, and the reps that make it work without the load.
    static func lift(_ name: String, instead e: JSONObject, _ kit: Kit, _ C: EngineContent) -> JSONObject {
        let own = C.catalog[name], g = C.guess(name)
        var o = JSONObject([("name", .string(name)), ("area", .string(own?.area ?? g?.primary ?? e.string("area") ?? "")),
                            ("secondaryArea", .string(own?.secondaryArea ?? g?.secondary ?? "")), ("movement", .string(own?.movement ?? g?.movement ?? ""))])
        if let id = g?.exerciseId, Today.histKey(C.library[id]?.name ?? "") == Today.histKey(name) { o["exerciseId"] = .string(id) }
        // Heavy work comes back as sets of more reps: four are enough.
        o["sets"] = .number(JSONNumber(min(4, max(2, e.number("sets") ?? 3))))
        let hold = o.string("exerciseId").map { C.planConstants["TIMED_HOLD_SECONDS"][$0] }
        if let h = hold, h.count == 2 {
            o["repLow"] = .number(JSONNumber(h[0].number)); o["repHigh"] = .number(JSONNumber(h[1].number)); o.setBool("timedHold", true)
        } else {
            let light = ["calves", "core"].contains(o.string("area") ?? "")
            let r: (Double, Double) = kit == .dumbbells && (extra[.dumbbells] ?? [:]).values.contains { $0.contains(name) } ? (8, 12) : ["Pull-up", "Chin-Up"].contains(name) ? (4, 10) : light ? (12, 20) : (8, 15)
            o["repLow"] = .number(JSONNumber(r.0)); o["repHigh"] = .number(JSONNumber(r.1))
        }
        return o
    }
}
