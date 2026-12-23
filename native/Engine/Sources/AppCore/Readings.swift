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
    /// The night that value was worked out from, kept beside it: a corrected night works it out again.
    public let nightNow: String
    /// The most today's naps can give back (Naps.room): how far this morning sat under the one a
    /// full night would have given. Zero with no nap today.
    public let napRoom: Double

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
            // Recover switched off: no score, as for someone with no nights yet (Sections).
            sr = Sections.recoverOn(records) ? Readiness.compute(asOf: day.today, inp) : Sections.noReadiness(day: day, content: content)
        }
        inputs = inp
        self.sr = sr
        reusedWindow = reused
        nightNow = Self.night(records, day.today)
        guard sr.available else { charge = nil; chargeWokeWrite = nil; allSessions = nil; napRoom = 0; return }
        let t = day.today
        let sessions = (reused ? prev?.allSessions : nil) ?? Readings.sessions(records)
        allSessions = sessions
        // What you woke with stays what you woke with: kept from before the day's first session.
        var start = sr.shown
        var wokeWrite: Double? = nil
        let kept = records.object("chargeWoke:\(t)")?.number("v"), keptNight = records.object("chargeWoke:\(t)")?.string("night")
        if sessions.contains(where: { $0.date == t && ($0.type == "strength" || $0.type == "run" || $0.type == "cardio") }) {
            if let k = kept, k.isFinite {
                start = k
                if let was = keptNight, was != nightNow {
                    // Last night was put right after training: the morning again, without today's sessions.
                    var m = inp
                    m.sessions = m.sessions.filter { $0.date != t }
                    m.entries[t]?.appleRuns = nil; m.entries[t]?.appleWorkouts = nil
                    let again = Readiness.compute(asOf: t, m)
                    if again.available { start = again.shown; wokeWrite = again.shown }
                }
            }
        } else if kept != sr.shown || keptNight != nightNow { wokeWrite = sr.shown }
        chargeWokeWrite = wokeWrite
        let e = inp.entries[t]
        let entry = e.map { Self.chargeEntry($0, t, inp.sessions) }
        let usual = (1...14).compactMap { inp.entries[Day.shift(t, -$0)]?.steps }.filter { $0 > 0 }
        let conds = records.keys(prefix: "condresult:").compactMap { records.decode($0, as: Charge.CondResult.self) }
        let pillars = Pillars(day: day, records: records, content: content)
        let g = content.guess
        // Naps (the app's own rule): a little back the same day, never past a full night's morning.
        let naps = inp.ownRules ? Naps.on(t, records: records, timeZone: day.timeZone).filter(Charge.isNap) : []
        let room = naps.isEmpty ? 0 : reused ? (prev?.napRoom ?? 0) : Naps.room(inp, today: t, shown: sr.shown)
        napRoom = room
        // The web app also scaled every session's cost by how days with two sessions went. On simulated
        // people whose sessions cost half or twice the usual it gave the same answer, so the cost is not scaled.
        charge = Charge.compute(day: t, start: start, drainFactor: 1,
                                sessions: sessions, bodyweight: inp.bodyweight, entry: entry, usualSteps: usual,
                                nowMs: day.nowMs, nowHour: day.hour, extraParts: pillars.drains() + Charge.napParts(naps, room: room),
                                condResults: conds, condItems: content.condItems, hrRefs: sr.win.hrRefs,
                                library: content.library, guessId: { g($0)?.exerciseId })
    }

    /// A day's entry as Charge reads it, with what a watch recorded that is not logged here.
    static func chargeEntry(_ e: SignalEntry, _ d: String, _ sessions: [TrainingRecord]) -> Charge.Entry {
        var out = Charge.Entry(wakeClock: e.wakeClock, steps: e.steps, appleRuns: e.appleRuns?.map {
            Charge.HealthRun(durationMin: $0.durationMin, distanceKm: $0.distanceKm, runType: nil, avgHR: $0.avgHR, startMs: $0.startMs) })
        var dated = e; dated.date = d
        out.others = Signal.outsideWorkouts([dated], sessions).map(\.workout)
        return out
    }
    /// What the night and the morning's answers were, as one line.
    static func night(_ records: RecordBag, _ d: String) -> String {
        let e = records.object("entry:\(d)")
        return ["durationHrs", "restingHR", "unwell", "wakeClock"].map { k in e?[k].flatMap { $0 == .null ? nil : $0.lenientString } ?? "" }.joined(separator: "|")
    }

    /// Everything the readiness window reads, from the records.
    public static func inputs(day: AppDay, records: RecordBag, content: EngineContent) -> SignalInputs {
        var inp = SignalInputs(today: day.today, library: content.library)
        inp.timeZone = day.timeZone
        inp.ownRules = true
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
            inp.blockLengths = (c.numbers("lengths") ?? []).map { Whole.int($0) }
            if let e = c.object("early") { for m in e { if let n = m.value.lenientNumber { inp.blockEarly[m.key] = Whole.int(n) } } }
        }
        // Only when the person turned it on (Settings › Devices & recovery › Your normal).
        inp.cycleStarts = CycleNormal.starts(records)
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
        // What that morning said, when it was kept and its night has not changed since: training
        // later that day, or today's plan, would otherwise move it.
        if let w = records.object("chargeWoke:\(d)"), let v = w.number("v"), v.isFinite, w.string("night") == Self.night(records, d) { return JS.round(v) }
        return sr.shownSeries[d].map(JS.round)
    }
    /// Nights well under your need for a fortnight: a normal score here is normal for you, not rested.
    public var shortOnSleep: Bool { sr.available && (Readiness.sleepDebtNow(sr.win) ?? 0) <= -1.5 }

    /// chargeNormal: the median of the last 28 mornings before today, with seven or more.
    public var normal: Double? {
        let from = Day.shift(day.today, -28)
        let v = sr.shownSeries.filter { $0.key >= from && $0.key < day.today && $0.value.isFinite }.map(\.value).sorted()
        guard v.count >= 7 else { return nil }
        let m = v.count >> 1
        return JS.round(v.count % 2 == 1 ? v[m] : (v[m - 1] + v[m]) / 2)
    }

    /// Your normal range: the middle half of the same mornings (the 25th to the 75th percentile).
    public var normalRange: (lo: Double, hi: Double)? {
        let from = Day.shift(day.today, -28)
        let v = sr.shownSeries.filter { $0.key >= from && $0.key < day.today && $0.value.isFinite }.map(\.value).sorted()
        guard v.count >= 7 else { return nil }
        func at(_ q: Double) -> Double {
            let x = q * Double(v.count - 1), i = Int(x.rounded(.down)), f = x - Double(i)
            return i + 1 < v.count ? v[i] + (v[i + 1] - v[i]) * f : v[i]
        }
        return (JS.round(at(0.25)), JS.round(at(0.75)))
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
