import Foundation
import Engine
import StoreCore

/* The moment screens: one big number over a cut-out picture, full screen, one tap to close.
     - best: after saving a session with a new best, before the Session done page;
     - fuel: the first time the app opens after 8 pm on a day with food logged (here or in Health);
     - sleep: the first time it opens in the morning with last night's sleep in.
   Fuel and sleep once a day each, and off with Settings › Appearance (settings:moments = "off"). */
public struct Moment: Equatable, Sendable {
    public enum Kind: String, Sendable { case best, fuel, sleep }
    public let kind: Kind
    /// Small capitals over the figure.
    public let label: String
    public let figure: String
    public let lines: [String]
    public let button: String

    public static let settingKey = "settings:moments"
    /// {"fuel": day last shown, "sleep": day last shown}.
    public static let seenKey = "settings:momentsSeen"
    static let fuelFrom = 20.0, sleepFrom = 4.0, sleepTo = 12.0

    public static func isOn(_ records: RecordBag) -> Bool { records.string(settingKey) != "off" }

    /// What may show now: a cheap look at the hour and the day's records, before any score.
    public static func due(day: AppDay, records: RecordBag) -> Kind? {
        guard isOn(records), !SampleData.isOn(records) else { return nil }
        let h = day.hour
        let kind: Kind
        let food = records.object("fuel:\(day.today)")
        if Sections.fuelOn(records), h >= fuelFrom, !(food?.objects("meals") ?? []).isEmpty || (food?.object("health")?.number("cal") ?? 0) > 0 { kind = .fuel }
        else if Sections.recoverOn(records), h >= sleepFrom, h < sleepTo, let e = records.object("entry:\(day.today)"),
                (e.number("durationHrs") ?? 0) > 0, e.bool("sleepEst") != true { kind = .sleep }
        else { return nil }
        return records.object(seenKey)?.string(kind.rawValue) == day.today ? nil : kind
    }
    public static func seen(_ kind: Kind, day: AppDay, records: RecordBag) -> (key: String, value: JSONValue?) {
        var o = records.object(seenKey) ?? JSONObject()
        o[kind.rawValue] = .string(day.today)
        return (seenKey, .object(o))
    }

    // MARK: Fuel

    public init?(fuel f: FuelScreen) {
        let cal = f.caloriesEaten, target = f.targets.cal
        guard cal > 0, target > 0 else { return nil }
        kind = .fuel; label = "Today \u{00B7} Fuel"; figure = groupedNumber(cal); button = "Good night"
        let off = JS.round(target) - JS.round(cal), n = groupedNumber(abs(off))
        var first: String
        if off == 0 { first = "Right on your target." }
        else if abs(off) <= target * 0.05 { first = "\(n) off your target." }
        else if off > 0 { first = "\(n) left, if you\u{2019}re still eating." }
        else { first = "\(n) over today. One day changes little." }
        var second: [String] = []
        if f.eff.hasProtein {
            if f.proteinGrams >= f.targets.protein * 0.95 { second.append("Protein done.") }
            else { second.append("\(JS.str(f.proteinGrams)) of \(groupedNumber(f.targets.protein)) g protein.") }
        }
        if f.eff.water > 0 { second.append("\(f.waterDrunk) of water.") }
        lines = [first, second.joined(separator: " ")].filter { !$0.isEmpty }
    }

    // MARK: Sleep

    public init?(sleep r: RecoverScreen) {
        guard r.last > 0, let score = r.pillars.sleep else { return nil }
        kind = .sleep; label = "Last night \u{00B7} Sleep score"; figure = JS.str(score); button = "Start the day"
        let say = score >= 95 ? "A full night." : score >= 80 ? "Nearly a full night." : score >= 70 ? "A little under a full night."
            : score >= 50 ? "One short night costs little." : "Keep today easy if it feels heavy."
        var out = ["\(r.hm(r.last)). \(say)"]
        // Only when Charge says so too, and it knows your normal.
        if score >= 70, !r.readings.early, !r.readings.sessionDone, let c = r.charge {
            if c >= 56, !r.readings.shortOnSleep { out.append("A good day to train hard.") } else if c < 31 { out.append("Go easy today all the same.") }
        }
        lines = out
    }

    // MARK: New best

    /// The session just saved, when it holds a new best (SessionDone.bestLift).
    public init?(bestIn records: RecordBag, content: EngineContent, day: AppDay, saved: String? = nil) {
        let all = records.keys(prefix: "training:").compactMap { records.object($0) }
        let mine = saved.flatMap { records.object($0) }.flatMap { $0.string("date") == day.today ? $0 : nil }
        guard let x = mine ?? all.filter({ $0.string("date") == day.today }).max(by: { ($0.number("timestamp") ?? 0) < ($1.number("timestamp") ?? 0) }),
              let b = SessionDone.bestLift(x, all: all, body: .init(records, content)) else { return nil }
        let u = Units(records)
        kind = .best; label = "New best \u{00B7} \(b.name)"; figure = b.weight > 0 ? u.weight(b.weight) : "\(JS.str(b.reps)) reps"; button = "Done"
        // Against the heaviest set the last time this lift was done.
        let key = b.name.lowercased(), at = x.number("timestamp") ?? 0
        let last = all.filter { ($0.number("timestamp") ?? 0) < at && $0.string("type") == "strength" }
            .sorted { ($0.number("timestamp") ?? 0) > ($1.number("timestamp") ?? 0) }.lazy
            .compactMap { s -> (reps: Double, weight: Double)? in
                (s.objects("exercises") ?? []).filter { ($0.string("name") ?? "").trimmingCharacters(in: .whitespaces).lowercased() == key }
                    .flatMap(SessionDone.sets).max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
            }.first
        var more = b.kind.words + "."
        if let l = last, b.weight > 0 {
            if b.weight > l.weight { more = "\(Units.round1(u.shownWeight(b.weight) - u.shownWeight(l.weight))) \(u.w) more than last time." }
            else if b.weight == l.weight, b.reps > l.reps { more = "\(JS.str(b.reps - l.reps)) more \(b.reps - l.reps == 1 ? "rep" : "reps") than last time." }
        }
        let sets = (x.objects("exercises") ?? []).reduce(0.0) { $0 + ($1.number("sets") ?? 0) }, min = x.number("durationMin") ?? 0
        let session = sets <= 0 ? "" : "\(JS.str(sets)) \(sets == 1 ? "set" : "sets")" + (min > 0 ? " in \(JS.str(min)) minutes." : ".")
        lines = [(b.weight > 0 ? "For \(JS.str(b.reps)) \(b.reps == 1 ? "rep" : "reps"). " : "") + more, session].filter { !$0.isEmpty }
    }
}

/// For the screenshots: made-up records that bring each moment up.
public enum MomentDemo {
    /// A heavier squat than the last one on record, saved now.
    public static func best(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let ex = JSONObject([("name", .string("Back Squat")), ("sets", .number(5)), ("reps", .number(5)), ("weight", .number(107.5)),
                             ("repsPerSet", .array(Array(repeating: .number(5), count: 5))), ("weightPerSet", .array(Array(repeating: .number(107.5), count: 5)))])
        return [("training:\(day.today):\(JS.str(day.nowMs))", .object(JSONObject([
            ("date", .string(day.today)), ("slot", .string("am")), ("type", .string("strength")), ("timestamp", .number(day.nowMs)),
            ("exercises", .array([.object(ex)])), ("totalVolume", .number(2687.5)), ("durationMin", .number(52))])))]
    }
    /// A day's food and water, close to its target by `evening`.
    public static func evening(_ day: AppDay) -> AppDay { AppDay(today: day.today, nowMs: day.nowMs + 13.5 * 3_600_000, timeZone: day.timeZone) }
    public static func fuel(day: AppDay, target: Pillars.Targets) -> [RecordWrite] {
        let meal: (String, Double) -> JSONValue = { n, part in
            .object(JSONObject([("n", .string(n)), ("cal", .number(JS.round((target.cal - 60) * part))), ("p", .number(JS.round(target.protein * part) + 1)), ("t", .number(day.nowMs))]))
        }
        return [("fuel:\(day.today)", .object(JSONObject([("meals", .array([meal("Breakfast", 0.25), meal("Lunch", 0.35), meal("Dinner", 0.4)])), ("water", .number(2800))])))]
    }
}
