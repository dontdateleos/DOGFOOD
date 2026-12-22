import Foundation

/* Charge (computeCharge): the morning's readiness, then what the day has spent of it. Each lift
   or run costs points sized against your typical session of that kind over the last 60 days,
   easing to 60% over eight hours; a long day and steps well past your usual cost a little more.
   A logged finisher or metcon costs by how hard it is on recovery. The fuel and water drains
   (pillarDrains) are handed in as extra parts until they are ported. */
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
    public struct Result: Equatable { public var charge: Double; public var start: Double; public var spent: Double; public var parts: [Part]; public var drainFactor: Double
        public init(charge: Double, start: Double, spent: Double, parts: [Part], drainFactor: Double) {
            self.charge = charge; self.start = start; self.spent = spent; self.parts = parts; self.drainFactor = drainFactor
        }
    }

    /// A run seen by Apple Health, as stored on the morning entry (appleRuns).
    public struct HealthRun: Decodable { public var durationMin: Double?; public var distanceKm: Double?; public var runType: String?; public var avgHR: Double?; public var startMs: Double?
        public init(durationMin: Double?, distanceKm: Double?, runType: String?, avgHR: Double?, startMs: Double?) { self.durationMin = durationMin; self.distanceKm = distanceKm; self.runType = runType; self.avgHR = avgHR; self.startMs = startMs } }
    /// The morning entry fields Charge reads.
    public struct Entry { public var wakeClock: String?; public var steps: Double?; public var appleRuns: [HealthRun]?
        /// Rides, classes and other training a watch recorded that was not logged here.
        public var others: [HealthWorkout] = []
        public init(wakeClock: String? = nil, steps: Double? = nil, appleRuns: [HealthRun]? = nil) { self.wakeClock = wakeClock; self.steps = steps; self.appleRuns = appleRuns } }

    public static let condChargeCostTable: [String: Double] = ["l": 2, "m": 4, "h": 6]   // COND_CHARGE_COST
    /// A logged finisher or metcon result (condresult:<date>:<key>).
    public struct CondResult: Decodable { public var date: String; public var key: String; public var rpe: Double?; public var at: Double?
        public init(date: String, key: String, rpe: Double?, at: Double?) { self.date = date; self.key = key; self.rpe = rpe; self.at = at }
        enum K: String, CodingKey { case date, key, rpe, at }
        public init(from d: Decoder) throws { let c = try d.container(keyedBy: K.self); date = c.str(.date) ?? ""; key = c.str(.key) ?? ""; rpe = c.num(.rpe); at = c.num(.at) }
        /// listCondResults: those with a key and a date, by date then time logged.
        public static func ordered(_ list: [CondResult]) -> [CondResult] {
            list.filter { !$0.key.isEmpty && !$0.date.isEmpty }.enumerated()
                .sorted { ($0.element.date, $0.element.at ?? 0, $0.offset) < ($1.element.date, $1.element.at ?? 0, $1.offset) }.map(\.element)
        }
    }
    /// The catalogue entry a result points at (COND_BY_KEY): the effort it is written for (r) and its recovery cost (c).
    public struct CondItem: Decodable { public var r: Double?; public var c: String?
        public init(r: Double?, c: String?) { self.r = r; self.c = c } }
    /// condChargeCost: the item's recovery cost, scaled by your RPE against the one it is written for (0.6-1.4).
    public static func condChargeCost(_ rec: CondResult, _ items: [String: CondItem]) -> Double {
        guard let it = items[rec.key] else { return 0 }
        let base = condChargeCostTable[it.c ?? ""] ?? 4
        let k: Double = ((rec.rpe ?? 0) > 0 && (it.r ?? 0) > 0) ? max(0.6, min(1.4, rec.rpe! / it.r!)) : 1
        return JS.round(base * k)
    }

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

    /// Cardio logged here: minutes x effort as a run is measured, a hard one as a tempo.
    static func cardioLoad(_ s: Session, hrRefs: (rest: Double, max: Double)?) -> Double {
        runLoad(durationMin: s.durationMin, distanceKm: nil, runType: s.cardioEffort == "hard" ? "tempo" : nil, avgHR: s.avgHR, hrRefs: hrRefs)
    }

    // MARK: naps

    /// Daytime sleep of 20 to 90 minutes that ended before 6 pm gives a little back the same day.
    public static let napMinMin = 20.0, napMaxMin = 90.0, napMinPerPoint = 6.0, napMaxPts = 8.0, napLatestHour = 18.0
    /// A nap: when it ended (epoch ms, and the local hour as a fraction) and the minutes asleep.
    public struct Nap: Equatable { public var endMs: Double; public var endHour: Double; public var minutes: Double
        public init(endMs: Double, endHour: Double, minutes: Double) { self.endMs = endMs; self.endHour = endHour; self.minutes = minutes } }
    /// Whether a daytime sleep counts as a nap at all.
    public static func isNap(_ n: Nap) -> Bool { n.minutes >= napMinMin && n.minutes <= napMaxMin && n.endHour < napLatestHour }
    /// What each nap gives back, in the order they ended: a point per six minutes, eight for the
    /// day at most, and never more than `room`: how far this morning sat under the morning a
    /// full night would have given (so a nap pays back a short night, never more than the night).
    public static func napPoints(_ naps: [Nap], room: Double) -> [(nap: Nap, pts: Double)] {
        var left = max(0, min(napMaxPts, JS.round(room)))
        return naps.filter(isNap).sorted { $0.endMs < $1.endMs }.map { n in
            let p = min(left, JS.round(n.minutes / napMinPerPoint))
            left -= p
            return (n, p)
        }
    }
    /// The naps as parts of the day: points given back are negative spending.
    public static func napParts(_ naps: [Nap], room: Double) -> [Part] {
        napPoints(naps, room: room).filter { $0.pts > 0 }.map { Part(label: "nap", pts: -$0.pts, at: $0.nap.endMs, size: $0.nap.minutes) }
    }

    /// - start: what you woke with (the readiness score shown, or the kept chargeWoke value).
    /// - nowMs / nowHour: the moment it is read (epoch ms, and local hours as a fraction).
    /// - usualSteps: steps on the 14 days before, where there were any.
    public static func compute(day: String, start: Double, drainFactor k: Double, sessions: [Session],
                               bodyweight: (String) -> Double?, entry: Entry?, usualSteps: [Double],
                               nowMs: Double, nowHour: Double, before: Double? = nil,
                               extraParts: [Part] = [], condResults: [CondResult] = [], condItems: [String: CondItem] = [:],
                               hrRefs: (rest: Double, max: Double)? = nil, library L: ExerciseLibrary, guessId: ((String) -> String?)? = nil) -> Result {
        func loadOf(_ s: Session) -> Double {
            s.type == "strength" ? Load.sessionLoad(s, bodyweight: bodyweight(s.date), L, guessId: guessId)
                : s.type == "run" ? runLoad(durationMin: s.durationMin, distanceKm: s.distanceKm, runType: s.runType, avgHR: s.avgHR, hrRefs: hrRefs)
                : s.type == "cardio" ? cardioLoad(s, hrRefs: hrRefs) : 0
        }
        var typical: [String: Double] = [:]
        let from = Day.shift(day, -60)
        for t in ["strength", "run"] {
            let past = sessions.filter { $0.type == t && $0.date < day && $0.date >= from }.map(loadOf).filter { $0 > 0 }
            if past.count >= 3 { typical[t] = JS.median(past) }
        }
        func drain(_ type: String, _ load: Double) -> Double {
            // Cardio is measured as a run is; with no runs of your own to go by, against half an hour.
            if type == "cardio" { return JS.round(max(sessionMin, min(sessionMax, sessionTypical * load / (typical["run"] ?? 30) * k))) }
            let raw = typical[type].map { sessionTypical * load / $0 } ?? sessionTypical
            return JS.round(max(sessionMin, min(sessionMax, raw * k)))
        }
        var parts: [Part] = []
        let today = sessions.filter { $0.date == day && ($0.type == "strength" || $0.type == "run" || $0.type == "cardio") && (before == nil || ($0.timestamp ?? 0) < before!) }
            .enumerated().sorted { ($0.element.timestamp ?? 0, $0.offset) < ($1.element.timestamp ?? 0, $1.offset) }.map(\.element)
        for s in today {
            let load = loadOf(s)
            if load > 0 { parts.append(Part(label: s.type == "strength" ? "lift" : s.type, pts: drain(s.type, load), at: s.timestamp, size: typical[s.type].map { load / $0 })) }
        }
        if before == nil, let e = entry, let runs = e.appleRuns, !today.contains(where: { $0.type == "run" }) {
            for r in runs {
                let load = runLoad(durationMin: r.durationMin, distanceKm: r.distanceKm, runType: r.runType, avgHR: r.avgHR, hrRefs: hrRefs)
                if load > 0 { var p = Part(label: "run", pts: drain("run", load), at: r.startMs, size: typical["run"].map { load / $0 }); p.health = true; parts.append(p) }
            }
        }
        for w in before == nil ? entry?.others ?? [] : [] where w.kind != "walk" && w.kind != "mobility" {   // walks are in the steps
            let load = Signal.extRawLoad(w, hrRefs)
            if load > 0 { var p = Part(label: w.kind == "strength" ? "lift" : "cardio", pts: drain("cardio", load), at: w.startMs); p.health = true; parts.append(p) }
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
        if before == nil {
            parts += extraParts
            for x in CondResult.ordered(condResults) where x.date == day && condItems[x.key] != nil {
                parts.append(Part(label: "conditioning", pts: condChargeCost(x, condItems), at: (x.at ?? 0) != 0 ? x.at : nil))
            }
        }
        let ref = before ?? nowMs
        for i in parts.indices {
            guard let at = parts[i].at, at != 0, ["lift", "run", "cardio", "conditioning"].contains(parts[i].label) else { continue }
            let h = max(0, (ref - at) / 3_600_000)
            let keep = 1 - (1 - sessionKeep) * min(1, h / sessionEaseH)
            parts[i].full = parts[i].pts
            parts[i].pts = JS.round(parts[i].pts * keep)
        }
        let spent = parts.reduce(0) { $0 + $1.pts }
        return Result(charge: max(0, min(100, start - spent)), start: start, spent: spent, parts: parts, drainFactor: k)
    }
}
