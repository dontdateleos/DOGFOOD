import Foundation
import Engine
import StoreCore

/* The rest between sets (the old app's rest timer and its full-screen countdown, #s2rest).
   Ticking a set starts it: the rest the set calls for (lfRestSeconds) unless a rest of your own
   was picked; the countdown is one big number, fifty ticks in ink for the time still left, the
   next set, +30s and Skip. The clock is wall time (an end moment), so a phone that sleeps comes
   back with the right time left. */
public struct RestTimer: Equatable {
    public static let presets = [60.0, 90, 120, 180]   // REST_PRESETS
    public static let defaultSeconds = 120.0           // REST_DEFAULT
    /// LF_REST: seconds by the kind of set.
    public static let warm = 45.0, off = 90.0, heavyMain = 240.0, heavyCompound = 180.0, compound = 120.0,
                      squatHinge = 150.0, isolation = 75.0, failureExtra = 30.0

    /// When the rest ends (epoch ms), and how long it was set for (ms, +30s grows it too).
    public var endsAtMs: Double
    public var totalMs: Double

    public init(seconds: Double, nowMs: Double) { endsAtMs = nowMs + seconds * 1000; totalMs = max(seconds * 1000, 1000) }

    public func leftMs(_ nowMs: Double) -> Double { endsAtMs - nowMs }
    public func running(_ nowMs: Double) -> Bool { leftMs(nowMs) > 0 }
    /// "1:30": whole seconds left, rounded up.
    public func clock(_ nowMs: Double) -> String { Self.clockText(leftMs(nowMs)) }
    public static func clockText(_ ms: Double) -> String {
        let sec = Int(max(0, (ms / 1000).rounded(.up)))
        return "\(sec / 60):" + String(format: "%02d", sec % 60)
    }
    /// Ticks still in ink, of fifty.
    public func ticksOn(_ nowMs: Double) -> Int {
        let f = max(0, min(1, leftMs(nowMs) / totalMs))
        return Int(JS.round(f * 50))
    }
    /// The line's right end: the whole rest ("1:30").
    public var totalText: String { Self.clockText(totalMs) }
    /// +30s: more rest, and a longer line.
    public mutating func addThirty() { endsAtMs += 30_000; totalMs += 30_000 }

    /// lfRestSeconds: the rest a set calls for. A strength or power day rests a main lift 4 min and
    /// other compounds 3; otherwise compounds 2 min (2.5 for squats and hinges), isolation 75 s; a
    /// set to failure adds 30 s; a warm-up set 45 s. With smart rest off, 90 s.
    public static func seconds(name: String, rir: Int?, warm: Bool = false, focus: String?, main: Bool,
                               smartRest: Bool, content: EngineContent) -> Double {
        if !smartRest { return off }
        if warm { return Self.warm }
        let id: String? = content.guess(name)?.exerciseId
        let e: LibraryExercise? = content.library[id]
        let cat = e?.category ?? ""
        let kinds = ["main_strength", "secondary_strength", "power", "calisthenics"]
        let isCompound = e != nil && e?.movement != "isolation" && e?.movement != "core" && kinds.contains(where: { cat.range(of: $0) != nil })
        let heavy = focus == "strength" || focus == "power"
        let isMain = main || (e?.category == "main_strength" && focus == nil)
        let base: Double = !isCompound ? isolation
            : heavy ? (isMain || e?.category == "main_strength" ? heavyMain : heavyCompound)
            : isMain && focus == nil ? heavyCompound
            : (e?.movement == "squat" || e?.movement == "hinge") ? squatHinge : Self.compound
        return base + (rir == 0 ? failureExtra : 0)
    }

    /// "Set 2 of 3 · 60 kg × 5": a set, as the countdown shows it under Next (__s2next):
    /// weight with its unit × reps, or reps alone for a set with no weight.
    public static func nextLine(set: Int, of: Int, reps: Double?, weight: Double?, units: Units = .metric) -> String {
        let r = reps.map(JS.str) ?? "\u{2013}"
        let detail = weight.map { "\(units.lb ? units.weight($0) : JS.str($0) + " kg") \u{00D7} \(r)" } ?? "\(r) reps"
        return "Set \(set) of \(of) \u{00B7} \(detail)"
    }
}

extension LogSheet {
    /// The rest after ticking a set of lift `lift`: the set's own rest, or the one you picked. A set
    /// marked F was to failure, whatever is answered later.
    public func restSeconds(lift: Int, picked: Double?, warm: Bool = false, set: Int? = nil) -> Double {
        if let p = picked { return p }
        let l = lifts[lift]
        let smart = today.records.string("settings:smartRest") != "off"
        let failed = set.map { l.sets.indices.contains($0) && l.sets[$0].type == "f" } ?? false
        return RestTimer.seconds(name: l.name, rir: failed ? 0 : l.rir, warm: warm, focus: today.details.string("plannedFocus"),
                                 main: l.exercise.bool("isMainLift") ?? false, smartRest: smart, content: today.content)
    }
    /// The countdown's Next: the first set still to do.
    public var restNext: (name: String, line: String)? { restNext(next) }
    /// The countdown's Next for a given set (the card in front, or a superset's other half).
    public func restNext(_ n: (lift: Int, set: Int)?) -> (name: String, line: String)? {
        guard let n, lifts.indices.contains(n.lift), lifts[n.lift].sets.indices.contains(n.set) else { return nil }
        let l = lifts[n.lift], x = l.sets[n.set]
        let parts: [String] = [x.weight.map(l.weightWords), x.reps.map(l.repWords)].compactMap { $0 }
        if l.resultUnit == nil, !l.isHold, !x.warm {
            let same = l.sets.indices.filter { !l.sets[$0].warm }
            return (l.name, RestTimer.nextLine(set: (same.firstIndex(of: n.set) ?? 0) + 1, of: same.count, reps: x.reps, weight: x.weight, units: units))
        }
        return (l.name, ([l.setWords(n.set)] + (parts.isEmpty ? [] : [parts.joined(separator: " \u{00D7} ")])).joined(separator: " \u{00B7} "))
    }
    /// Smart rest's words beside its switch: what the next rest will be.
    public static func smartRestWords(on: Bool, picked: Double?) -> String {
        if let p = picked { return RestTimer.clockText(p * 1000) + " every set, as you picked" }
        return on ? "Set by the lift" : "\(JS.str(RestTimer.off)) s every set"
    }
}
