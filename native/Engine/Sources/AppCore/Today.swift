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

    /// The kind of today's first planned block still to do (am, then pm; all done: the first);
    /// strength when nothing is planned.
    /// With a slot given, the kind of the block in that slot.
    public let sessionType: String
    /// The planned block of that kind and its slot.
    public let block: JSONObject?
    public let slot: String
    /// True when the slot was asked for (openBlockEditor(date, slot, block)) rather than found.
    public let slotGiven: Bool
    /// The session the log sheet edits: findLoggedSession(date, slot, type). Save writes back to it.
    public let loggedKey: String?
    /// A saved session corrected in place (Progress' Edit): the sheet opens on that record, of its
    /// kind and in its slot, whatever the slot's plan now holds, and Save writes back to that key.
    public let editKey: String?
    /// A session of that kind saved on the day in either slot (findLoggedSession(date, null, type)):
    /// what Train's card, the floating button and the warm-up rows read.
    public let anyLoggedKey: String?
    /// logging:<today>.at — when today's session was started, if it is under way.
    public let startedAtMs: Double?
    /// Where this session's draft is kept: its slot's, or its own when it has none (a machine, or a
    /// run or stretch on a day whose slot holds another kind), so it never writes over another's.
    public var draftKey: String {
        let its = "logdraft:\(day.today):\(slot)"
        if sessionType == "cardio" { return "logdraft:\(day.today):cardio" }
        return leavesPlan && sessionType != "strength" ? "logdraft:\(day.today):\(sessionType)" : its
    }
    /// Its slot is planned with another kind: saving leaves that plan alone.
    public var leavesPlan: Bool { block == nil && records["weekplan:\(day.today):\(slot)"] != nil }
    /// When this session was started, if it is under way: a form's own start, else the day's clock
    /// with a draft in this slot (a lift begun in the morning does not start the evening's run).
    public var underWayAtMs: Double? {
        guard let d = records.object(draftKey) else { return nil }
        if let f = d.object("form") { return f.number("at") }
        return startedAtMs
    }
    public var underWay: Bool { underWayAtMs != nil }
    public let activeInjuries: [(injury: InjuryRecord, currentSeverity: Double)]
    public let liftSessions: [Warmup.LiftSession]
    /// Today's Charge, when the score has one: it sets the warm-up and cool-down ground work's band
    /// (groundChargeBand). nil reads as the middle band.
    public var charge: Double? = nil
    /// This morning's readiness (the score's result), for the readiness cards. nil: none yet.
    public var readiness: Readiness.Result? = nil
    /// What the score has learned (chargeCalib), for the weights Charge moves.
    public var learned: Readiness.Learned? = nil

    /// `slot`: the session in that slot (the day options' Edit, Add a second session, the floating
    /// button's todaysBlockAnySlot). nil: the first block of the kind, else a free slot (the card's Start).
    /// `editing`: a saved training record to correct (its date must be the day's).
    public init(day: AppDay, records: RecordBag, content: EngineContent, sessionType: String? = nil, slot: String? = nil, editing: String? = nil) {
        self.day = day; self.records = records; self.content = content
        let t = day.today
        let blocks = ["am", "pm"].compactMap { s in records.object("weekplan:\(t):\(s)").map { (s, $0) } }
        var edited: (key: String, sn: JSONObject)? = nil
        if let k = editing, k.hasPrefix("training:"), let o = records.object(k), o.string("date") == t { edited = (k, o) }
        if let sn = edited?.sn {
            // The record's own kind and slot; the slot's plan only when it is of that kind.
            let type = sn.string("type") ?? "strength"
            let given = sn.string("slot") ?? ""
            self.sessionType = type
            self.slot = given.isEmpty ? "am" : given
            let b = records.object("weekplan:\(t):\(self.slot)")
            block = b?.string("type") == type ? b : nil
            slotGiven = true
        } else if let given = slot {
            let b = records.object("weekplan:\(t):\(given)")
            self.sessionType = b?.string("type") ?? sessionType ?? blocks.first?.1.string("type") ?? "strength"
            block = b
            self.slot = given
            slotGiven = true
        } else {
            let toDo = blocks.first { b in Self.findLoggedSession(records, date: t, slot: nil, type: b.1.string("type") ?? "") == nil }
            let type = sessionType ?? (toDo ?? blocks.first)?.1.string("type") ?? "strength"
            self.sessionType = type
            let hit = blocks.first { $0.1.string("type") == type }
            block = hit?.1
            // None of that kind planned: the slot of the one already logged (a run the watch had), else
            // the first free slot, as the card's Start opens one (the evening when both are taken).
            let logged = hit == nil && type != "cardio" ? Self.findLoggedSession(records, date: t, slot: nil, type: type).flatMap { records.object($0) } : nil
            let its = logged?.string("slot").flatMap { $0.isEmpty ? nil : $0 }
            self.slot = hit?.0 ?? its ?? (blocks.contains { $0.0 == "am" } ? "pm" : "am")
            slotGiven = false
        }
        editKey = edited?.key
        loggedKey = edited?.key ?? Self.findLoggedSession(records, date: t, slot: self.slot, type: self.sessionType)
        anyLoggedKey = Self.findLoggedSession(records, date: t, slot: nil, type: self.sessionType)
        startedAtMs = records.object("logging:\(t)")?.number("at")
        let injuries = records.keys(prefix: "injury:").compactMap { records.decode($0, as: InjuryRecord.self) }
        activeInjuries = InjuryRecord.active(injuries, today: t, nowMs: day.nowMs, timeZone: day.timeZone)
        liftSessions = records.keys(prefix: "training:").compactMap { records.decode($0, as: Warmup.LiftSession.self) }
    }

    /// findLoggedSession: the session saved for this day, slot and kind. No slot: any of the kind.
    /// A record with no slot (saved before sessions carried one) stands in for the slot asked for,
    /// unless that is the evening and the morning holds a block of the same kind: then it is the
    /// morning's.
    public static func findLoggedSession(_ records: RecordBag, date: String, slot: String?, type: String) -> String? {
        var fallback: String? = nil
        for k in records.keys(prefix: "training:\(date)") {
            guard let sn = records.object(k), sn.string("type") == type, sn.string("date") == date else { continue }
            let s = sn.string("slot")
            if slot == nil || s == slot { return k }
            if (s == nil || s == "") && fallback == nil { fallback = k }
        }
        if fallback != nil, let slot, slot != "am", records.object("weekplan:\(date):am")?.string("type") == type { return nil }
        return fallback
    }

    /// todaysBlockAnySlot: today's block of the kind, else the first block of any kind, with its slot.
    public static func anySlot(_ records: RecordBag, today: String, type: String) -> (slot: String, block: JSONObject)? {
        let blocks = ["am", "pm"].compactMap { s in records.object("weekplan:\(today):\(s)").map { (slot: s, block: $0) } }
        return blocks.first { $0.block.string("type") == type } ?? blocks.first
    }
    /// freeSlotOn: the first slot with nothing planned, else the morning.
    public static func freeSlot(_ records: RecordBag, date: String) -> String {
        ["am", "pm"].first { records["weekplan:\(date):\($0)"] == nil } ?? "am"
    }
    /// The two sessions on the day, for the log sheet's AM and PM (renderLogSlotNames): each slot's
    /// session name, or its letters when empty.
    public static func slotNames(_ records: RecordBag, date: String) -> [(slot: String, label: String, empty: Bool)] {
        ["am", "pm"].map { s in
            guard let b = records.object("weekplan:\(date):\(s)") else { return (s, s.uppercased(), true) }
            return (s, title(b, sessionType: b.string("type") ?? "strength"), false)
        }
    }

    public var details: JSONObject { block?.object("details") ?? JSONObject() }
    public var plannedExercises: [JSONObject] { details.objects("exercises") ?? [] }
    public var injuryFlags: [(movement: String, flag: Warmup.InjuryFlag)] { Warmup.injuryMovementFlags(activeInjuries) }

    /// sessionTitle: what the day is called ("Full body", "Tempo run", "Mobility").
    /// A saved session being corrected with no plan kept for it reads as History names it ("Lower"),
    /// not the bare kind ("Strength").
    public var title: String {
        if block == nil, let k = editKey, let sn = records.object(k) { return WorkoutPage.title(sn) }
        if sessionType == "cardio", let s = Cardio.logged(records, on: day.today).last?.sn { return CardioKind.of(s.string("machine")).label }
        return Self.title(block, sessionType: sessionType)
    }
    public static func title(_ block: JSONObject?, sessionType: String) -> String {
        guard let b = block else { return ["strength": "Strength", "run": "Running", "cardio": "Cardio", "mobility": "Mobility"][sessionType] ?? "Session" }
        let d = b.object("details") ?? JSONObject()
        if let n = PersonalSync.name(d) { return n }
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
            inp.blockLengths = (c.numbers("lengths") ?? []).map { Whole.int($0) }
            if let e = c.object("early") { for m in e { if let n = m.value.lenientNumber { inp.blockEarly[m.key] = Whole.int(n) } } }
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
        ctx.liftDates = liftSessions.filter { $0.type == "strength" }.map(\.date)
        ctx.barStep = records.string("df_plates") == "home" ? 5 : 2.5
        ctx.lb = Units(records).lb
        // Welcome back, "As planned": today's lifts at the weights from before the break.
        ctx.asBeforeBreak = records.object(WelcomeBack.key)?.string("date") == day.today
        let g = content.guess
        ctx.guessId = { g($0)?.exerciseId }
        return ctx
    }

    /// exHistKey: the name as history and nextkg: keys use it.
    public static func histKey(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }

    /// suggestProgression(ex, focus), then applyInjuryLighter with today's flags. `injuryLighter`: the
    /// sets start at `pg.weight` rather than last time's. `pg.why` is where the weight came from.
    /// `asBeforeBreak`: with or without the break's cut, whatever was chosen for today (Welcome back).
    public func suggestion(_ ex: JSONObject, focusKey: String?, asBeforeBreak: Bool? = nil) -> (pg: Progression.Suggestion, injuryLighter: Bool, history: [Progression.Logged]) {
        let pe = PlannedExercise(exerciseId: ex.string("exerciseId"), name: ex.string("name"), area: ex.string("area"),
                                 repLow: ex.number("repLow"), repHigh: ex.number("repHigh"))
        let hist = Warmup.loggedHistory(exerciseId: pe.exerciseId, name: pe.name, sessions: liftSessions, limit: 12)
        var ctx = context()
        if let a = asBeforeBreak { ctx.asBeforeBreak = a }
        if let n = pe.name, let nk = records.object("nextkg:\(Self.histKey(n))"), let kg = nk.number("kg"), let d = nk.string("date") { ctx.nextKg = (kg, d) }
        var pg = Progression.suggest(pe, focusKey: focusKey, history: hist, context: ctx, library: content.library)
        // Logged before exercises had ids: the rule finds nothing, but it is not a first time.
        if pg.why == .first, let n = pe.name, LogSheet.history(n, self) != nil { pg.why = nil }
        // The plan's own weight where the rule has none (the coach's, or a test's).
        if let c = ex.number("coachKg"), c > 0 {
            if ex.bool("isTest") == true { pg.why = .test } else if pg.weight == nil && !pg.bodyweight { pg.why = .coach }
        }
        // In the coach's own session the coach's weight leads: the rule only ever had it for a lift with
        // no history, so a load the coach changed never showed (2026-12-26).
        if let c = ex.number("coachKg"), c > 0, ex.string("planExerciseId") != nil, ex.bool("isTest") != true {
            pg.fromWeight = nil; pg.weight = c; pg.action = "hold"; pg.why = .coach
        }
        var wx = Warmup.Exercise(exerciseId: pe.exerciseId, name: pe.name, area: pe.area, secondaryArea: ex.string("secondaryArea"), movement: ex.string("movement"))
        wx.repLow = pe.repLow; wx.repHigh = pe.repHigh
        // A weight changed for today only (a card accepted on Train): both Train and the log sheet start there.
        if let kg = ex.number("todayKg"), kg > 0 {
            let was = pg.fromWeight ?? pg.weight ?? hist.first?.weight
            pg.fromWeight = pg.fromWeight ?? pg.weight; pg.weight = kg; pg.action = "hold"
            pg.why = .today(lower: was.map { kg < $0 } ?? true)
            return (pg, true, hist)
        }
        guard Warmup.injuryLighterFor(wx, injuryFlags, library: content.library, guess: content.guess) != nil else { return (pg, false, hist) }
        if let base = pg.fromWeight ?? pg.weight {
            pg.action = "injury_lighter"; pg.weight = Warmup.injuryLighterKg(base); pg.fromWeight = base
            pg.why = .injury
        } else { pg.action = "hold" }
        return (pg, true, hist)
    }

    // MARK: the warm-up

    public func warmupDay() -> Warmup.Day {
        let t = day.today
        // A run's list is about the run, whatever lift the day also holds.
        let planned = sessionType == "run" ? [] : records.object("planned_session:\(t)")?["exercises"].flatMap { RecordBag.decode($0, as: [Warmup.Exercise].self) } ?? []
        let blocks: [Warmup.DayBlock] = ["am", "pm"].compactMap { records.decode("weekplan:\(t):\($0)") }
        let setup = records.object("settings:trainingSetup")
        let own = DayLength.own(on: t, records: records)
        let len = own.map(JS.str) ?? setup?["sessionLength"].flatMap { $0.lenientString ?? $0.lenientNumber.map(JS.str) }
        let sessions = Warmup.LoggedSession.chronological(records.keys(prefix: "training:").compactMap { records.decode($0) })
        var d = Warmup.Day(today: t, timeZone: day.timeZone, sessionType: sessionType, plannedExercises: planned, blocks: blocks,
                           sessionLength: len, sessions: sessions)
        if let C = charge { d.chargeBand = C >= 70 ? "high" : C >= 40 ? "mid" : C >= 20 ? "low" : "vlow" }
        d.runsOnFeet = true
        let place = NoGym.at(t, records: records)
        d.noBar = place.home && !place.bar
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
        d.lb = Units(records).lb
        return d
    }
}
