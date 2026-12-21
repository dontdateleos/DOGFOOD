import Foundation
import Engine
import StoreCore

/* The morning's numbers as the old app works them out from storage: Systemic Readiness
   (computeSystemicReadiness, the score Charge starts from) and Charge (computeCharge), read
   from the records. Recover shows them; Fuel and the rest timer read the pillars beside them. */
public struct Readings {
    public let day: AppDay
    public let records: RecordBag
    public let content: EngineContent
    public let inputs: SignalInputs
    public let sr: Readiness.Result
    /// Today's Charge (nil while the score is not available).
    public let charge: Charge.Result?
    /// What chargeWoke:<today> should hold after this read (the app keeps it while nothing is
    /// logged today), when that differs from what is stored.
    public let chargeWokeWrite: Double?
    /// learnedDrainFactor: how much a session really takes out of you (1 until learned).
    public private(set) var drainFactor: Double = 1

    /// Every logged session (Readings.sessions), kept for a clock tick to reuse.
    private let allSessions: [Session]?
    /// True when the readiness window was taken from `reusing` (the inputs are the same as its).
    public let reusedWindow: Bool

    /// `reusing`: the readings of the same records (the same version) a minute or more ago. The
    /// readiness window does not move with the clock, only with the day and the injuries' decay, so
    /// when those are the same it is taken as it is and only Charge is worked out again (a clock
    /// tick then costs milliseconds, not the whole history). The answer is the same either way.
    public init(day: AppDay, records: RecordBag, content: EngineContent, reusing prev: Readings? = nil) {
        self.day = day; self.records = records; self.content = content
        let inp: SignalInputs, sr: Readiness.Result
        var reused = false
        if let prev, prev.day.today == day.today, prev.day.timeZone == day.timeZone,
           Readings.injurySeverities(day: day, records: records) == prev.inputs.injurySeverities {
            inp = prev.inputs; sr = prev.sr; reused = true
        } else {
            inp = Readings.inputs(day: day, records: records, content: content)
            sr = Readiness.compute(asOf: day.today, inp)
        }
        inputs = inp
        self.sr = sr
        reusedWindow = reused
        guard sr.available else { charge = nil; chargeWokeWrite = nil; allSessions = nil; return }
        let t = day.today
        let sessions = (reused ? prev?.allSessions : nil) ?? Readings.sessions(records)
        allSessions = sessions
        // What you woke with stays what you woke with: kept from before the day's first session.
        var start = sr.shown
        var wokeWrite: Double? = nil
        let kept = records.object("chargeWoke:\(t)")?.number("v")
        if sessions.contains(where: { $0.date == t && ($0.type == "strength" || $0.type == "run" || $0.type == "cardio") }) {
            if let k = kept, k.isFinite { start = k }
        } else if kept != sr.shown { wokeWrite = sr.shown }
        chargeWokeWrite = wokeWrite
        let e = inp.entries[t]
        let entry = e.map { e in Charge.Entry(wakeClock: e.wakeClock, steps: e.steps, appleRuns: e.appleRuns?.map {
            Charge.HealthRun(durationMin: $0.durationMin, distanceKm: $0.distanceKm, runType: nil, avgHR: $0.avgHR, startMs: $0.startMs) }) }
        let usual = (1...14).compactMap { inp.entries[Day.shift(t, -$0)]?.steps }.filter { $0 > 0 }
        let conds = records.keys(prefix: "condresult:").compactMap { records.decode($0, as: Charge.CondResult.self) }
        let pillars = Pillars(day: day, records: records, content: content)
        let g = content.guess
        let k = reused && prev?.charge != nil ? prev!.drainFactor
            : Readings.drainFactor(sr, inputs: inp, sessions: sessions, records: records, content: content)
        drainFactor = k
        charge = Charge.compute(day: t, start: start, drainFactor: k,
                                sessions: sessions, bodyweight: inp.bodyweight, entry: entry, usualSteps: usual,
                                nowMs: day.nowMs, nowHour: day.hour, extraParts: pillars.drains(),
                                condResults: conds, condItems: content.condItems, hrRefs: sr.win.hrRefs,
                                library: content.library, guessId: { g($0)?.exerciseId })
    }

    /// Everything the readiness window reads, from the records.
    public static func inputs(day: AppDay, records: RecordBag, content: EngineContent) -> SignalInputs {
        var inp = SignalInputs(today: day.today, library: content.library)
        inp.timeZone = day.timeZone
        for k in records.keys(prefix: "entry:") {
            if let e: SignalEntry = records.decode(k) { inp.entries[String(k.dropFirst(6))] = e }
        }
        for k in records.keys(prefix: "weekplan:") {
            if let b: Block = records.decode(k) { inp.weekplan[String(k.dropFirst(9))] = b }
        }
        inp.sleepNeedLearned = records.object("settings:sleepNeed")?.number("h").flatMap { $0 > 0 ? $0 : nil }
        inp.birthYear = records.string("settings:birthYear").flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if let tz = records.object("settings:tzByDate") { for m in tz { if let n = m.value.lenientNumber { inp.tzLog[m.key] = n } } }
        for k in records.keys(prefix: "weekmeta:") where records.object(k)?.bool("deload") == true { inp.deloadWeeks.insert(String(k.dropFirst(9))) }
        if let c = records.object("settings:blockConfig") {
            inp.blockAnchor = c.string("anchor")
            inp.blockAuto = c.bool("auto") ?? true
            if let l = c.int("length") { inp.blockLength = l }
            inp.blockLengths = (c.numbers("lengths") ?? []).map { Int($0) }
            if let e = c.object("early") { for m in e { if let n = m.value.lenientNumber { inp.blockEarly[m.key] = Int(n) } } }
        }
        inp.injurySeverities = injurySeverities(day: day, records: records)
        inp.weighIns = Pillars.weighIns(records)
        let conds = records.keys(prefix: "condresult:").compactMap { records.decode($0, as: Charge.CondResult.self) }
        inp.condCosts = Charge.CondResult.ordered(conds).map { ($0.date, Charge.condChargeCost($0, content.condItems)) }
        inp.useGuess(content.guess)
        inp.sessions = TrainingRecord.chronological(records.keys(prefix: "training:").compactMap { records.decode($0) })
        return inp
    }

    /// The active injuries' severities now (the one part of the inputs that moves with the clock).
    static func injurySeverities(day: AppDay, records: RecordBag) -> [Double] {
        let injuries = records.keys(prefix: "injury:").compactMap { records.decode($0, as: InjuryRecord.self) }
        return InjuryRecord.active(injuries, today: day.today, nowMs: day.nowMs, timeZone: day.timeZone).map(\.currentSeverity)
    }

    /// Every logged session, in the app's order (trainingSortedRaw).
    public static func sessions(_ records: RecordBag) -> [Session] {
        Session.chronological(records.keys(prefix: "training:").compactMap { records.decode($0, as: Session.self) })
    }

    /// learnedDrainFactor: the second session of a day measures the first one's cost. The morning
    /// said X, the first session drained D, and the second came out at r against your trend; with
    /// the score's calibration (r per ten points), the charge it must have been on is
    /// 50 + 10 r / per10, so the first cost (X - that) / D times the starting figure. Averaged over
    /// four or more such days, shrunk toward 1 by four days' worth of prior, held to 0.4-2.
    static func drainFactor(_ sr: Readiness.Result, inputs inp: SignalInputs, sessions all: [Session], records: RecordBag, content: EngineContent) -> Double {
        guard let L = sr.learned, sr.available else { return 1 }
        let series = sr.shownSeries
        let sessions = all.filter { $0.type == "strength" || $0.type == "run" }
        var byDate: [String: [Session]] = [:]
        for s in sessions { byDate[s.date, default: []].append(s) }
        let plan = Readings.planLookup(records)
        let g = content.guess
        var ratios: [Double] = []
        for date in byDate.keys.sorted() {
            guard date < inp.today, let list = byDate[date], list.count >= 2, let x = series[date] else { continue }
            let day = list.enumerated().sorted { ($0.element.timestamp ?? 0, $0.offset) < ($1.element.timestamp ?? 0, $1.offset) }.map(\.element)
            let second = day[1]
            let kind = second.type == "run" ? "run" : "lift"
            guard let c = L.calib[kind], c.per10 > 0, c.r > 0.15,
                  let p = Performance.session(date, inp, plan: plan).filter({ $0.kind == kind }).last else { continue }
            let before = Charge.compute(day: date, start: x, drainFactor: 1, sessions: all, bodyweight: inp.bodyweight, entry: nil, usualSteps: [],
                                        nowMs: 0, nowHour: 0, before: second.timestamp ?? 0, hrRefs: sr.win.hrRefs,
                                        library: content.library, guessId: { g($0)?.exerciseId })
            guard before.spent > 0 else { continue }
            let implied = max(0, min(100, 50 + 10 * p.pct / c.per10))
            ratios.append(max(0, min(3, (x - implied) / before.spent)))
        }
        guard ratios.count >= 4 else { return 1 }
        let mean = ratios.reduce(0, +) / Double(ratios.count)
        return max(0.4, min(2, (Double(ratios.count) * mean + 4) / Double(ratios.count + 4)))
    }

    /// The plan for a day and slot as planPerformance reads it (weekplan:<date>:<slot>): each
    /// lift's first planned weight and reps.
    public static func planLookup(_ records: RecordBag) -> Performance.PlanLookup {
        { date, slot in
            guard let b = records.object("weekplan:\(date):\(slot)") else { return nil }
            func first(_ v: JSONValue?) -> Double {
                guard let v else { return .nan }
                if let a = v.array { return a.first.map { $0.lenientNumber ?? .nan } ?? .nan }
                if let s = v.string {
                    let t = (s.split(separator: ",", omittingEmptySubsequences: false).first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
                    return t.isEmpty ? 0 : plainDecimal(t) ?? .nan
                }
                return v.lenientNumber ?? .nan
            }
            let lifts = (b.object("details")?.objects("exercises") ?? []).map { e -> Performance.PlannedLift in
                let wps = e["weightPerSet"]?.array, rps = e["repsPerSet"]?.array
                return Performance.PlannedLift(name: e.string("name") ?? "",
                                               weight: first((wps?.isEmpty == false) ? e["weightPerSet"] : e["weight"]),
                                               reps: first((rps?.isEmpty == false) ? e["repsPerSet"] : e["reps"]))
            }
            return (b.string("type") ?? "", lifts)
        }
    }
    /// Past days with two lifts or runs and a morning score: the days learnedDrainFactor learns from.
    public static func drainDays(_ sr: Readiness.Result, sessions: [Session], today: String) -> Int {
        var byDate: [String: Int] = [:]
        for s in sessions where s.type == "strength" || s.type == "run" { byDate[s.date, default: 0] += 1 }
        return byDate.filter { $0.key < today && $0.value >= 2 && sr.shownSeries[$0.key] != nil }.count
    }

    /// The score's morning value on a day (chargeOn): today's is what you woke with.
    public func chargeOn(_ d: String) -> Double? {
        guard sr.available else { return nil }
        if d == day.today { return charge?.start ?? sr.shown }
        return sr.shownSeries[d].map(JS.round)
    }

    /// chargeNormal: the median of the last 28 mornings before today, with seven or more.
    public var normal: Double? {
        let from = Day.shift(day.today, -28)
        let v = sr.shownSeries.filter { $0.key >= from && $0.key < day.today && $0.value.isFinite }.map(\.value).sorted()
        guard v.count >= 7 else { return nil }
        let m = v.count >> 1
        return JS.round(v.count % 2 == 1 ? v[m] : (v[m - 1] + v[m]) / 2)
    }

    /// No score yet, or one still learning you (maturity under a half).
    public var early: Bool { !sr.available || sr.maturity < 0.5 }
    /// chargeSessionDone: a lift or run has already spent some of today's Charge.
    public var sessionDone: Bool { charge?.parts.contains { $0.label == "lift" || $0.label == "run" || $0.label == "cardio" } ?? false }
}

extension AppDay {
    /// The local hour as a fraction (7:30 is 7.5).
    public var hour: Double {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: nowMs / 1000))
        return Double(c.hour!) + Double(c.minute!) / 60
    }
    /// getWeekDates: Monday to Sunday of this week.
    public var weekDates: [String] { (0..<7).map { Day.shift(Day.weekStart(today), $0) } }
    /// weekDays: the seven days to today.
    public var lastSevenDays: [String] { (0..<7).map { Day.shift(today, $0 - 6) } }
}
