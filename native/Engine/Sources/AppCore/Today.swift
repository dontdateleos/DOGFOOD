import Foundation
import Engine
import StoreCore

/* Today, as the Train screen and the log sheet read it from the records: which session is
   planned, whether it is under way or saved, the active injuries, and what the Engine says to
   lift. The readers follow the old app's (getTodaysBlockAndSlotForType, loggingStartedAt,
   suggestProgression with applyInjuryLighter). */
public struct Today {
    public let day: AppDay
    public let records: RecordBag
    public let content: EngineContent

    /// todaySessionType: the kind of today's first planned block (am, then pm); strength when none.
    public let sessionType: String
    /// The planned block of that kind and its slot.
    public let block: JSONObject?
    public let slot: String
    /// A session of that kind already saved today.
    public let loggedKey: String?
    /// logging:<today>.at — when today's session was started, if it is under way.
    public let startedAtMs: Double?
    public let activeInjuries: [(injury: InjuryRecord, currentSeverity: Double)]
    public let liftSessions: [Warmup.LiftSession]
    /// Today's Charge, when the score has one: it sets the warm-up and cool-down ground work's band
    /// (groundChargeBand). nil reads as the middle band.
    public var charge: Double? = nil
    /// This morning's readiness (the score's result), for the readiness cards. nil: none yet.
    public var readiness: Readiness.Result? = nil
    /// What the score has learned (chargeCalib), for the weights Charge moves.
    public var learned: Readiness.Learned? = nil

    public init(day: AppDay, records: RecordBag, content: EngineContent, sessionType: String? = nil) {
        self.day = day; self.records = records; self.content = content
        let t = day.today
        let blocks = ["am", "pm"].compactMap { s in records.object("weekplan:\(t):\(s)").map { (s, $0) } }
        let type = sessionType ?? blocks.first?.1.string("type") ?? "strength"
        self.sessionType = type
        let hit = blocks.first { $0.1.string("type") == type }
        block = hit?.1
        // None of that kind planned: the first free slot, as the card's Start opens one (the evening
        // when both are taken).
        slot = hit?.0 ?? (blocks.contains { $0.0 == "am" } ? "pm" : "am")
        loggedKey = records.keys(prefix: "training:\(t):").first { records.object($0)?.string("type") == type }
        startedAtMs = records.object("logging:\(t)")?.number("at")
        let injuries = records.keys(prefix: "injury:").compactMap { records.decode($0, as: InjuryRecord.self) }
        activeInjuries = InjuryRecord.active(injuries, today: t, nowMs: day.nowMs, timeZone: day.timeZone)
        liftSessions = records.keys(prefix: "training:").compactMap { records.decode($0, as: Warmup.LiftSession.self) }
    }

    public var details: JSONObject { block?.object("details") ?? JSONObject() }
    public var plannedExercises: [JSONObject] { details.objects("exercises") ?? [] }
    public var injuryFlags: [(movement: String, flag: Warmup.InjuryFlag)] { Warmup.injuryMovementFlags(activeInjuries) }

    /// sessionTitle: what the day is called ("Full body", "Tempo run", "Mobility").
    public var title: String {
        guard let b = block else { return ["strength": "Strength", "run": "Running", "mobility": "Mobility"][sessionType] ?? "Workout" }
        let d = details
        switch b.string("type") {
        case "strength":
            return ["full_body": "Full body", "upper": "Upper body", "lower": "Lower body", "push": "Push", "pull": "Pull",
                    "legs": "Legs", "metcon": "Metcon"][d.string("workoutTag") ?? ""] ?? "Strength"
        case "run":
            if d.bool("walkRun") == true { return "Walk-run" }
            return ["easy": "Easy run", "tempo": "Tempo run", "long": "Long run", "interval": "Intervals", "sprint": "Sprints",
                    "race": "Race", "fartlek": "Fartlek", "hills": "Hills"][d.string("runType") ?? ""] ?? "Run"
        case "mobility": return "Mobility"
        default: return "Today\u{2019}s plan"
        }
    }

    // MARK: what to lift

    /// The block position (getBlockPosition) from settings:blockConfig, or the Monday of the
    /// first session when there is none.
    func blockPosition() -> (weekInBlock: Int, blocksCompleted: Int) {
        var inp = SignalInputs(today: day.today, library: content.library)
        let cfg = records.object("settings:blockConfig")
        if let c = cfg {
            inp.blockAuto = c.bool("auto") ?? true
            if let l = c.int("length") { inp.blockLength = l }
            inp.blockLengths = (c.numbers("lengths") ?? []).map { Int($0) }
            if let e = c.object("early") { for m in e { if let n = m.value.lenientNumber { inp.blockEarly[m.key] = Int(n) } } }
        }
        let first = liftSessions.map(\.date).filter { !$0.isEmpty }.min() ?? day.today
        let anchor = cfg?.string("anchor") ?? Day.weekStart(first)
        return Signal.blockPosition(day.today, anchor: anchor, inp)
    }

    public func context() -> Progression.Context {
        var ctx = Progression.Context(today: day.today)
        let pos = blockPosition()
        ctx.weekInBlock = pos.weekInBlock; ctx.blocksCompleted = pos.blocksCompleted
        ctx.isDeloadWeek = records.object("weekmeta:\(Day.weekStart(day.today))")?.bool("deload") ?? false
        if let rr = records.object("settings:returnReason"), let r = rr.string("reason"), let s = rr.string("since") { ctx.returnReason = (r, s) }
        let g = content.guess
        ctx.guessId = { g($0)?.exerciseId }
        return ctx
    }

    /// exHistKey: the name as history and nextkg: keys use it.
    static func histKey(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }

    /// suggestProgression(ex, focus), then applyInjuryLighter with today's flags.
    public func suggestion(_ ex: JSONObject, focusKey: String?) -> (pg: Progression.Suggestion, injuryLighter: Bool, history: [Progression.Logged]) {
        let pe = PlannedExercise(exerciseId: ex.string("exerciseId"), name: ex.string("name"), area: ex.string("area"),
                                 repLow: ex.number("repLow"), repHigh: ex.number("repHigh"))
        let hist = Warmup.loggedHistory(exerciseId: pe.exerciseId, name: pe.name, sessions: liftSessions, limit: 12)
        var ctx = context()
        if let n = pe.name, let nk = records.object("nextkg:\(Self.histKey(n))"), let kg = nk.number("kg"), let d = nk.string("date") { ctx.nextKg = (kg, d) }
        var pg = Progression.suggest(pe, focusKey: focusKey, history: hist, context: ctx, library: content.library)
        var wx = Warmup.Exercise(exerciseId: pe.exerciseId, name: pe.name, area: pe.area, secondaryArea: ex.string("secondaryArea"), movement: ex.string("movement"))
        wx.repLow = pe.repLow; wx.repHigh = pe.repHigh
        guard Warmup.injuryLighterFor(wx, injuryFlags, library: content.library, guess: content.guess) != nil else { return (pg, false, hist) }
        if let base = pg.fromWeight ?? pg.weight {
            pg.action = "injury_lighter"; pg.weight = Warmup.injuryLighterKg(base); pg.fromWeight = base
        } else { pg.action = "hold" }
        return (pg, true, hist)
    }

    // MARK: the warm-up

    public func warmupDay() -> Warmup.Day {
        let t = day.today
        let planned = records.object("planned_session:\(t)")?["exercises"].flatMap { RecordBag.decode($0, as: [Warmup.Exercise].self) } ?? []
        let blocks: [Warmup.DayBlock] = ["am", "pm"].compactMap { records.decode("weekplan:\(t):\($0)") }
        let setup = records.object("settings:trainingSetup")
        let len = setup?["sessionLength"].flatMap { $0.lenientString ?? $0.lenientNumber.map(JS.str) }
        let sessions = Warmup.LoggedSession.chronological(records.keys(prefix: "training:").compactMap { records.decode($0) })
        var d = Warmup.Day(today: t, timeZone: day.timeZone, sessionType: sessionType, plannedExercises: planned, blocks: blocks,
                           sessionLength: len, sessions: sessions)
        if let C = charge { d.chargeBand = C >= 70 ? "high" : C >= 40 ? "mid" : C >= 20 ? "low" : "vlow" }
        d.pins = records.object("mobilityPin:\(t)")?.strings("areas") ?? []
        if let k = records.keys(prefix: "goals:").filter({ String($0.dropFirst(6)) <= t }).last,
           let sg = records.object(k)?.objects("skillGoals") {
            d.mobilityGoalSkills = sg.filter { $0.string("category") == "mobility" && $0.bool("isMaintenance") != true }.compactMap { $0.string("skill") }
        }
        if let a = records.object("settings:mobilityAssessment"), a.number("scaleVersion") == Warmup.mobilityScaleVersion,
           let s = a.object("scores") {
            var sc: [String: Double] = [:]; for m in s { if let n = m.value.lenientNumber { sc[m.key] = n } }
            d.mobilityScores = sc
        }
        d.injuries = activeInjuries.map { Warmup.Injury(part: $0.injury.part, currentSeverity: $0.currentSeverity) }
        // The week's stretch ledger: logged sessions, then the warm-up logs, then the cool-down logs.
        var logs: [Warmup.AreaLog] = []
        for pfx in ["warmupLog:", "postMobilityLog:"] {
            for k in records.keys(prefix: pfx) {
                let o = records.object(k)?.object("secondsByArea") ?? JSONObject()
                logs.append(.init(date: String(k.dropFirst(pfx.count)), secondsByArea: o.keys.sorted().map { ($0, o[$0]?.lenientNumber ?? 0) }))
            }
        }
        let week = (0..<7).map { Day.shift(Day.weekStart(t), $0) }
        d.weekStretchLedger = Warmup.weekStretchLedger(dates: week, sessions: d.sessions, logs: logs, library: content.library,
                                                       longLengthBias: content.longLengthBias, guess: content.guess)
        if let op = d.plannedExercises.first {
            var ctx = context()
            if let n = op.name, let nk = records.object("nextkg:\(Self.histKey(n))"), let kg = nk.number("kg"), let dd = nk.string("date") { ctx.nextKg = (kg, dd) }
            d.openerWorkingKg = Warmup.openerWorkingKg(op, sessions: liftSessions, context: ctx, flags: injuryFlags,
                                                       library: content.library, guess: content.guess)
        }
        if records.string("df_plates") == "home" { d.plateJump = 5 }
        return d
    }
}
