import Foundation

/* Charge (computeCharge): the morning's readiness, then what the day has spent of it. Each lift
   or run costs points sized against your typical session of that kind over the last 60 days,
   easing to 60% over eight hours; a long day and steps well past your usual cost a little more.
   The fuel and water drains (pillarDrains) and logged conditioning are handed in as extra parts
   until they are ported. */
public enum Charge {
    public static let sessionTypical = 13.0, sessionMin = 4.0, sessionMax = 30.0
    public static let stepsPerPoint = 2000.0, activityMax = 8.0
    public static let longDayH = 12.0, longDayMax = 6.0
    public static let sessionKeep = 0.6, sessionEaseH = 8.0
    public static let runPaceFallbackMinPerKm = 6.0

    public struct Part: Equatable {
        public var label: String
        public var pts: Double
        public var at: Double? = nil
        public var size: Double? = nil
        public var full: Double? = nil
        public var health = false
        public init(label: String, pts: Double, at: Double? = nil, size: Double? = nil) { self.label = label; self.pts = pts; self.at = at; self.size = size }
    }
    public struct Result: Equatable { public var charge: Double; public var start: Double; public var spent: Double; public var parts: [Part]; public var drainFactor: Double }

    /// A run seen by Apple Health, as stored on the morning entry (appleRuns).
    public struct HealthRun: Decodable { public var durationMin: Double?; public var distanceKm: Double?; public var runType: String?; public var avgHR: Double?; public var startMs: Double? }
    /// The morning entry fields Charge reads.
    public struct Entry { public var wakeClock: String?; public var steps: Double?; public var appleRuns: [HealthRun]?
        public init(wakeClock: String? = nil, steps: Double? = nil, appleRuns: [HealthRun]? = nil) { self.wakeClock = wakeClock; self.steps = steps; self.appleRuns = appleRuns } }

    /// hrEffort: effort from average heart rate, against resting and maximum.
    public static func hrEffort(_ avgHR: Double?, rest: Double?, max mx: Double?) -> Double? {
        guard let hr = avgHR, let r = rest, let m = mx, hr > r else { return nil }
        let x = min(1, (hr - r) / (m - r)); let f: (Double) -> Double = { $0 * 0.64 * exp(1.92 * $0) }
        return max(0.3, min(2.5, f(x) / f(0.6)))
    }
    /// runRawLoad: minutes x effort.
    public static func runLoad(durationMin: Double?, distanceKm: Double?, runType: String?, avgHR: Double?, hrRefs: (rest: Double, max: Double)?) -> Double {
        let mins = (durationMin ?? 0) > 0 ? durationMin! : (distanceKm ?? 0) * runPaceFallbackMinPerKm
        let hr = hrEffort(avgHR, rest: hrRefs?.rest, max: hrRefs?.max)
        return mins * (hr ?? Load.runIntensity[runType ?? ""] ?? 1)
    }

    /// - start: what you woke with (the readiness score shown, or the kept chargeWoke value).
    /// - nowMs / nowHour: the moment it is read (epoch ms, and local hours as a fraction).
    /// - usualSteps: steps on the 14 days before, where there were any.
    public static func compute(day: String, start: Double, drainFactor k: Double, sessions: [Session],
                               bodyweight: (String) -> Double?, entry: Entry?, usualSteps: [Double],
                               nowMs: Double, nowHour: Double, before: Double? = nil,
                               extraParts: [Part] = [], hrRefs: (rest: Double, max: Double)? = nil, library L: ExerciseLibrary) -> Result {
        func loadOf(_ s: Session) -> Double {
            s.type == "strength" ? Load.sessionLoad(s, bodyweight: bodyweight(s.date), L)
                : s.type == "run" ? runLoad(durationMin: s.durationMin, distanceKm: s.distanceKm, runType: s.runType, avgHR: s.avgHR, hrRefs: hrRefs) : 0
        }
        var typical: [String: Double] = [:]
        let from = Day.shift(day, -60)
        for t in ["strength", "run"] {
            let past = sessions.filter { $0.type == t && $0.date < day && $0.date >= from }.map(loadOf).filter { $0 > 0 }
            if past.count >= 3 { typical[t] = JS.median(past) }
        }
        func drain(_ type: String, _ load: Double) -> Double {
            let raw = typical[type].map { sessionTypical * load / $0 } ?? sessionTypical
            return JS.round(max(sessionMin, min(sessionMax, raw * k)))
        }
        var parts: [Part] = []
        let today = sessions.filter { $0.date == day && ($0.type == "strength" || $0.type == "run") && (before == nil || ($0.timestamp ?? 0) < before!) }
            .enumerated().sorted { ($0.element.timestamp ?? 0, $0.offset) < ($1.element.timestamp ?? 0, $1.offset) }.map(\.element)
        for s in today {
            let load = loadOf(s)
            if load > 0 { parts.append(Part(label: s.type == "run" ? "run" : "lift", pts: drain(s.type, load), at: s.timestamp, size: typical[s.type].map { load / $0 })) }
        }
        if before == nil, let e = entry, let runs = e.appleRuns, !today.contains(where: { $0.type == "run" }) {
            for r in runs {
                let load = runLoad(durationMin: r.durationMin, distanceKm: r.distanceKm, runType: r.runType, avgHR: r.avgHR, hrRefs: hrRefs)
                if load > 0 { var p = Part(label: "run", pts: drain("run", load), at: r.startMs, size: typical["run"].map { load / $0 }); p.health = true; parts.append(p) }
            }
        }
        if before == nil, let e = entry {
            let wake = e.wakeClock?.split(separator: ":").map { Double($0) ?? .nan }
            let wakeH = (wake != nil && !wake![0].isNaN) ? wake![0] + (wake!.count > 1 && !wake![1].isNaN ? wake![1] : 0) / 60 : 7
            let awakeH = max(0, nowHour - wakeH)
            if let steps = e.steps, usualSteps.count >= 5 {
                let runMin = today.filter { $0.type == "run" }.reduce(0) { $0 + ($1.durationMin ?? 0) } + (e.appleRuns ?? []).reduce(0) { $0 + ($1.durationMin ?? 0) }
                let soFar = max(0, steps - 160 * runMin)
                let expected = JS.median(usualSteps)! * min(1, awakeH / 16)
                let pts = JS.round(min(activityMax, max(0, (soFar - expected) / stepsPerPoint)))
                if pts > 0 { parts.append(Part(label: "day", pts: pts)) }
            }
            let longPts = JS.round(min(longDayMax, max(0, awakeH - longDayH)))
            if longPts > 0 { parts.append(Part(label: "long day", pts: longPts)) }
        }
        if before == nil { parts += extraParts }
        let ref = before ?? nowMs
        for i in parts.indices {
            guard let at = parts[i].at, at != 0, ["lift", "run", "conditioning"].contains(parts[i].label) else { continue }
            let h = max(0, (ref - at) / 3_600_000)
            let keep = 1 - (1 - sessionKeep) * min(1, h / sessionEaseH)
            parts[i].full = parts[i].pts
            parts[i].pts = JS.round(parts[i].pts * keep)
        }
        let spent = parts.reduce(0) { $0 + $1.pts }
        return Result(charge: max(0, min(100, start - spent)), start: start, spent: spent, parts: parts, drainFactor: k)
    }
}
