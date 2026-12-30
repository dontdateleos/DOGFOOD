import Foundation

/* Today's warm-up and cool-down: which body areas get prep (computeWarmupAreas), the drills the
   warm-up lists before a lift or a run (generateWarmup) and the ones the cool-down lists after
   it (generateMobility), each as the row Today shows: a stage, the words and the dose.

   Nothing here is random. The only variety is a rotation by the day of the month, which is
   what `new Date(todayStr).getDate()` gives in the phone's time zone. */
public enum Warmup {
    // MARK: inputs, as the app stores them

    /// A planned exercise from planned_session:<today>, as the warm-up reads it.
    public struct Exercise: Decodable, Equatable {
        public var exerciseId: String?, name: String?, area: String?, secondaryArea: String?, movement: String?
        public var repLow: Double?, repHigh: Double?
        public var isSkillWork = false
        public init(exerciseId: String? = nil, name: String? = nil, area: String? = nil, secondaryArea: String? = nil, movement: String? = nil) {
            self.exerciseId = exerciseId; self.name = name; self.area = area; self.secondaryArea = secondaryArea; self.movement = movement
        }
        enum K: String, CodingKey { case exerciseId, name, area, secondaryArea, movement, repLow, repHigh, isSkillWork }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            exerciseId = c.str(.exerciseId); name = c.str(.name); area = c.str(.area); secondaryArea = c.str(.secondaryArea)
            movement = c.str(.movement); repLow = c.num(.repLow); repHigh = c.num(.repHigh); isSkillWork = c.truthy(.isSkillWork)
        }
        var asPlanned: PlannedExercise { PlannedExercise(exerciseId: exerciseId, name: name, area: area) }
    }

    /// A planned stretch on today's strength block (details.cooldown).
    public struct PlannedStretch: Decodable {
        public var stretch: Stretch
        public var area: String?, skill: String?, modality: String?, category: String?, rangeNote: String?
        public var cycles: Double?
        enum K: String, CodingKey { case area, skill, modality, category, rangeNote, cycles }
        public init(from d: Decoder) throws {
            stretch = try Stretch(from: d)
            let c = try d.container(keyedBy: K.self)
            area = c.str(.area); skill = c.str(.skill); modality = c.str(.modality); category = c.str(.category)
            rangeNote = c.str(.rangeNote); cycles = c.num(.cycles)
        }
    }

    struct PlannedStretchItem: Decodable { var p: PlannedStretch?; init(from d: Decoder) { p = try? PlannedStretch(from: d) } }

    /// A weekplan:<today>:<slot> block, the parts read here.
    public struct DayBlock: Decodable {
        public var type: String?, runType: String?, distanceKm: Double?
        public var cooldown: [PlannedStretch]?
        enum K: String, CodingKey { case type, details }
        enum D: String, CodingKey { case runType, distanceKm, cooldown }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            type = c.str(.type)
            if let dt = try? c.nestedContainer(keyedBy: D.self, forKey: .details) {
                runType = dt.str(.runType); distanceKm = dt.num(.distanceKm)
                cooldown = try? dt.decodeIfPresent([PlannedStretch].self, forKey: .cooldown)
            }
        }
    }

    /// A logged session (training:<date>:<id>), the parts read here.
    public struct LoggedSession: Decodable {
        public var date: String, type: String, slot: String?, timestamp: Double?
        public var distanceKm: Double?
        public var exercises: [Ex]?
        public var stretchAreas: [String?]?
        /// The logged stretches of a mobility session (for the week's stretch ledger).
        public var stretches: [PlannedStretch]?
        public struct Ex: Decodable {
            public var exerciseId: String?, name: String?, area: String?, secondaryArea: String?
            public var volume: Double?, primaryVolume: Double?, secondaryVolume: Double?
            public var repsPerSet: [Double]?, sets: String?
            enum K: String, CodingKey { case exerciseId, name, area, secondaryArea, volume, primaryVolume, secondaryVolume, repsPerSet, sets }
            public init(from d: Decoder) throws {
                let c = try d.container(keyedBy: K.self)
                exerciseId = c.str(.exerciseId); name = c.str(.name); area = c.str(.area); secondaryArea = c.str(.secondaryArea)
                volume = c.num(.volume); primaryVolume = c.num(.primaryVolume); secondaryVolume = c.num(.secondaryVolume)
                repsPerSet = c.numList(.repsPerSet); sets = c.str(.sets)
            }
        }
        struct St: Decodable { var area: String?
            init(from d: Decoder) throws { area = (try? d.container(keyedBy: AnyKey.self))?.str(AnyKey("area")) } }
        enum K: String, CodingKey { case date, type, slot, timestamp, distanceKm, exercises, stretches }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            date = c.str(.date) ?? ""; type = c.str(.type) ?? ""; slot = c.str(.slot); timestamp = c.num(.timestamp)
            distanceKm = c.num(.distanceKm)
            exercises = try? c.decodeIfPresent([Ex].self, forKey: .exercises)
            stretchAreas = (try? c.decodeIfPresent([St].self, forKey: .stretches))?.map(\.area)
            stretches = (try? c.decodeIfPresent([PlannedStretchItem].self, forKey: .stretches))?.compactMap(\.p)
        }
        /// trainingSortedRaw: by date, then slot, then time logged; ties keep their order.
        public static func chronological(_ list: [LoggedSession]) -> [LoggedSession] {
            list.enumerated().sorted { x, y in
                let a = x.element, b = y.element
                if a.date != b.date { return a.date < b.date }
                if (a.slot ?? "") != (b.slot ?? "") { return (a.slot ?? "") < (b.slot ?? "") }
                if (a.timestamp ?? 0) != (b.timestamp ?? 0) { return (a.timestamp ?? 0) < (b.timestamp ?? 0) }
                return x.offset < y.offset
            }.map(\.element)
        }
    }

    /// An active injury as getActiveInjuries returns it (severity already decayed to today).
    public struct Injury: Equatable {
        public var part: String, currentSeverity: Double
        public init(part: String, currentSeverity: Double) { self.part = part; self.currentSeverity = currentSeverity }
    }

    /// One mobility library entry (MOBILITY_LIBRARY[area]).
    public struct MobilityEntry: Decodable, Equatable {
        public var foamRoll: String?, `static`: String?, dynamic: String?, pnf: String?, eccentric: String?
    }
    /// A library exercise marked warmupSuitable, in library order.
    public struct LibraryDrill: Equatable {
        public var name: String, area: String?, secondaryArea: String?
        public init(name: String, area: String?, secondaryArea: String?) { self.name = name; self.area = area; self.secondaryArea = secondaryArea }
    }

    /// The content the drills are drawn from: spec/libraries.json, bundled, never typed.
    public struct Content {
        public var warmupLibrary: [String: [String]]
        public var mobilityLibrary: [String: MobilityEntry]
        /// EXERCISE_LIBRARY entries with warmupSuitable, in the library's own order (the order is
        /// what the daily rotation steps through).
        public var libraryDrills: [LibraryDrill]
        /// Ids of library exercises with stretchingSuitable === false.
        public var stretchingUnsuitable: Set<String>
        public var library: ExerciseLibrary
        /// guessTagsFromLibrary, for a lift typed in by name with no id.
        public var guess: LibraryGuess?
        public init(warmupLibrary: [String: [String]], mobilityLibrary: [String: MobilityEntry], libraryDrills: [LibraryDrill],
                    stretchingUnsuitable: Set<String>, library: ExerciseLibrary, guess: LibraryGuess? = nil) {
            self.warmupLibrary = warmupLibrary; self.mobilityLibrary = mobilityLibrary; self.libraryDrills = libraryDrills
            self.stretchingUnsuitable = stretchingUnsuitable; self.library = library; self.guess = guess
        }
    }

    /// Everything the warm-up and cool-down read about today.
    public struct Day {
        public var today: String
        /// The phone's zone: the rotation is `new Date(today).getDate()`, UTC midnight read locally.
        public var timeZone: TimeZone
        /// todaySessionType: strength, run or mobility.
        public var sessionType: String
        /// planned_session:<today>.exercises.
        public var plannedExercises: [Exercise]
        /// weekplan:<today>:am then :pm, the ones that exist.
        public var blocks: [DayBlock]
        /// settings:trainingSetup.sessionLength as stored (nil when there is no setup record).
        public var sessionLength: String?
        /// Every logged session, in trainingSortedRaw order.
        public var sessions: [LoggedSession]
        /// getActiveInjuries(), already filtered and sorted (InjuryRecord.active).
        public var injuries: [Injury] = []
        /// mobilityPin:<today>.areas.
        public var pins: [String] = []
        /// selectedPlanTypes, in insertion order.
        public var selectedPlanTypes: [String] = []
        /// loadWeekStretchLedger() for this week (Warmup.weekStretchLedger).
        public var weekStretchLedger: [String: Double] = [:]
        /// Mobility assessment scores on the current scale (empty when none or an older scale).
        public var mobilityScores: [String: Double] = [:]
        /// Skills of today's mobility skill goals that are not maintenance (getCurrentGoals).
        public var mobilityGoalSkills: [String] = []
        /// groundChargeBand(): high, mid, low or vlow. "mid" when Charge is not available.
        public var chargeBand = "mid"
        /// Nothing on the hands before a run: no crawls, and no wrist work to get ready for them (the old app had both).
        public var runsOnFeet = false
        /// No gym today and no bar: nothing that hangs, before or after.
        public var noBar = false
        /// Daily practices switched off ("squat", "hang").
        public var practiceOff: Set<String> = []
        /// The opener's suggested working weight (suggestProgression, then applyInjuryLighter),
        /// for the ramp-up row (Warmup.openerWorkingKg).
        public var openerWorkingKg: Double? = nil
        /// Twice the smallest plate (lfPlateJump): 2.5 in a gym, 5 at home.
        public var plateJump = 2.5
        /// Weights in lb: the ramp goes on plates that make lb.
        public var lb = false

        public init(today: String, timeZone: TimeZone, sessionType: String, plannedExercises: [Exercise], blocks: [DayBlock],
                    sessionLength: String?, sessions: [LoggedSession]) {
            self.today = today; self.timeZone = timeZone; self.sessionType = sessionType; self.plannedExercises = plannedExercises
            self.blocks = blocks; self.sessionLength = sessionLength; self.sessions = sessions
        }
    }

    /// One row of a drill list.
    public struct Drill: Equatable, CustomStringConvertible {
        public var stage: String, text: String, dose: String?
        public init(stage: String, text: String, dose: String?) { self.stage = stage; self.text = text; self.dose = dose }
        public var description: String { "\(stage) | \(text) | \(dose ?? "-")" }
    }

    public enum MustKeep: Equatable { case injury(Injury), pinned, auto, opener(name: String?, power: Bool) }

    public struct Areas {
        public var ordered: [String] = []
        public var priority: [String: Double] = [:]
        public var areaFirstAt: [String: Int] = [:]
        public var injuryByArea: [String: Injury] = [:]
        public var loadFlagged: [String: Double] = [:]
        public var runFlagged: [String: Double] = [:]
        /// Object.values(exercisesByArea).flat(), in key order (nil where an exercise had no name).
        public var exerciseNamesByArea: [String?] = []
        public var doneToday: Set<String> = [], doneTrailing7: Set<String> = []
        public var squatAnkleFlag = false
        public var pinnedAreas: [String] = []
        public var autoAreas: Set<String> = []
        public var mustKeep: [String: MustKeep] = [:]
        public var opener: Exercise?
        public var openerIsPower = false
        public var openerAreas: [String] = []
        public var openerGroundAreas: [String] = []
    }

    // MARK: small JavaScript shapes

    /// A Set that remembers insertion order, as JavaScript's does.
    struct OrderedSet {
        private(set) var items: [String] = []
        private var seen: Set<String> = []
        mutating func add(_ s: String) { if seen.insert(s).inserted { items.append(s) } }
        func has(_ s: String) -> Bool { seen.contains(s) }
    }
    /// Array.prototype.sort is stable; Swift's sort is not promised to be.
    static func stableSort<T>(_ a: [T], by less: (T, T) -> Bool) -> [T] {
        a.enumerated().sorted { less($0.element, $1.element) || (!less($1.element, $0.element) && $0.offset < $1.offset) }.map(\.element)
    }
    /// parseInt(x, 10).
    static func parseInt(_ s: String?) -> Int? {
        guard var t = s?.drop(while: { $0.isWhitespace }) else { return nil }
        var sign = 1
        if t.first == "-" || t.first == "+" { if t.first == "-" { sign = -1 }; t = t.dropFirst() }
        let digits = t.prefix(while: { $0.isASCII && $0.isNumber })
        guard !digits.isEmpty, let n = Int(digits) else { return nil }
        return sign * n
    }
    /// new Date(todayStr).getDate() in the phone's zone.
    static func dayOfMonth(_ day: Day) -> Int {
        guard let n = Engine.Day.number(day.today) else { return 1 }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        return cal.component(.day, from: Date(timeIntervalSince1970: Double(n) * 86400))
    }
    static func daysAgo(_ date: String, _ today: String) -> Double {
        guard let a = Engine.Day.number(date), let b = Engine.Day.number(today) else { return .nan }
        return Double(b - a)
    }

    // MARK: readers

    static func plannedRunType(_ d: Day) -> String {
        for b in d.blocks where b.type == "run" { return (b.runType?.isEmpty == false) ? b.runType! : "easy" }
        return "easy"
    }
    static func plannedRunKm(_ d: Day) -> Double? {
        for b in d.blocks where b.type == "run" { return (b.distanceKm ?? 0) != 0 && !(b.distanceKm!.isNaN) ? b.distanceKm : nil }
        return nil
    }
    /// plannedCooldownStretches: the cool-down the planner attached to today's strength block.
    public static func plannedCooldownStretches(_ d: Day) -> [PlannedStretch] {
        for b in d.blocks where b.type == "strength" { if let c = b.cooldown { return c } }
        return []
    }
    /// runProtocolKey: a half or full marathon reads the run tables under its own key.
    public static func runProtocolKey(_ runType: String, _ km: Double?) -> String {
        if runType == "race", let km, km.isFinite, km >= raceLongMinKm { return "race_long" }
        return runType
    }
    static func matchInjuryToArea(_ injuries: [Injury]) -> (byArea: [String: Injury], order: [String]) {
        var hit: [String: Injury] = [:], order: [String] = []
        let rules = injuryPartArea.map { (Rx($0.pattern), $0.area) }
        for inj in injuries {
            let p = inj.part.lowercased()
            guard let area = rules.first(where: { $0.0.test(p) })?.1 else { continue }
            if hit[area] == nil { order.append(area); hit[area] = inj }
            else if inj.currentSeverity > hit[area]!.currentSeverity { hit[area] = inj }
        }
        return (hit, order)
    }
    static func areaLoadRatio(_ area: String, _ d: Day) -> Double? {
        var recent = 0.0, prior = 0.0
        for s in d.sessions where s.type == "strength" {
            guard let exs = s.exercises else { continue }
            let ago = daysAgo(s.date, d.today)
            let vol = exs.reduce(0.0) { v, e in
                var x = 0.0
                if e.area == area { x += e.primaryVolume ?? e.volume ?? .nan }
                if e.secondaryArea == area { x += (e.secondaryVolume ?? 0).isNaN ? 0 : (e.secondaryVolume ?? 0) }
                return v + x
            }
            if ago >= 0 && ago < 7 { recent += vol } else if ago >= 7 && ago < 14 { prior += vol }
        }
        if prior == 0 { return nil }
        return recent / prior
    }
    static func runLoadRatio(_ d: Day) -> Double? {
        var thisWeek = 0.0, lastWeek = 0.0
        for s in d.sessions where s.type == "run" {
            guard let km = s.distanceKm, km != 0, !km.isNaN else { continue }
            let ago = daysAgo(s.date, d.today)
            if ago >= 0 && ago < 7 { thisWeek += km } else if ago >= 7 && ago < 14 { lastWeek += km }
        }
        if lastWeek == 0 { return nil }
        return thisWeek / lastWeek
    }
    /// mobilityTargetSeconds: the weekly target scales with how restricted the area is.
    static func mobilityTargetSeconds(_ area: String, _ d: Day) -> Double {
        let dom = mobilityDomains.first { mobilityDomainToArea[$0] == area } ?? area
        guard let sc = d.mobilityScores[dom] else { return mobilityWeeklyTargetSeconds }
        let ladderTop = mobilityLevelToCategory.keys.compactMap { Double($0) }.max()!
        if sc > ladderTop { return mobilityTargetByLevel["maintenance"]! }
        return mobilityTargetByLevel[JS.str(Swift.max(1, JS.round(sc)))] ?? mobilityWeeklyTargetSeconds
    }
    static func goalAreas(_ d: Day) -> Set<String> { Set(d.mobilityGoalSkills.flatMap { mobilitySkillTargetAreas[$0] ?? [] }) }

    // MARK: computeWarmupAreas

    public static func areas(_ d: Day, library L: ExerciseLibrary) -> Areas {
        var out = Areas()
        let (injuryByArea, injuryOrder) = matchInjuryToArea(d.injuries)
        out.injuryByArea = injuryByArea
        var byAreaOrder: [String] = [], byArea: [String: [String?]] = [:]
        func addName(_ a: String, _ n: String?) { if byArea[a] == nil { byAreaOrder.append(a); byArea[a] = [] }; byArea[a]!.append(n) }
        for (i, ex) in d.plannedExercises.enumerated() {
            if let a = ex.area, !a.isEmpty { addName(a, ex.name) }
            if let a = ex.secondaryArea, !a.isEmpty { addName(a, (ex.name ?? "undefined") + " (secondary)") }
            for a in [ex.area, ex.secondaryArea].compactMap({ $0 }).filter({ !$0.isEmpty }) where out.areaFirstAt[a] == nil { out.areaFirstAt[a] = i }
        }
        out.exerciseNamesByArea = byAreaOrder.flatMap { byArea[$0]! }
        var planned = OrderedSet()
        byAreaOrder.forEach { planned.add($0) }
        for key in d.selectedPlanTypes { (planTypeAreas[key] ?? []).forEach { planned.add($0) } }
        out.squatAnkleFlag = d.plannedExercises.contains { $0.movement == "squat" || $0.movement == "lunge" }
        if out.squatAnkleFlag { planned.add("ankles") }
        let opener = d.plannedExercises.first
        out.opener = opener
        out.openerIsPower = opener.map { Progression.isPowerExercise($0.asPlanned, L) } ?? false
        var openerAreas = OrderedSet()
        [opener?.area, opener?.secondaryArea].compactMap { $0 }.filter { !$0.isEmpty }.forEach { openerAreas.add($0) }
        openerAreas.items.forEach { planned.add($0) }
        var ground = OrderedSet()
        if out.openerIsPower { ["ankles", "calves"].forEach { ground.add($0); planned.add($0) } }
        if d.sessionType == "run" { runWarmupAreas.forEach { planned.add($0) } }

        var all = OrderedSet()
        injuryOrder.forEach { all.add($0) }
        planned.items.forEach { all.add($0) }
        for a in all.items { if let r = areaLoadRatio(a, d), r > loadRatioThreshArea { out.loadFlagged[a] = r } }
        if let rr = runLoadRatio(d), rr > loadRatioThreshRun { for a in ["ankles", "calves", "hips"] { out.runFlagged[a] = rr; all.add(a) } }
        for s in d.sessions where s.type == "mobility" {
            guard let st = s.stretchAreas else { continue }
            let ago = daysAgo(s.date, d.today)
            for a in st.compactMap({ $0 }) where !a.isEmpty {
                if ago == 0 { out.doneToday.insert(a) }
                if ago >= 0 && ago < 7 { out.doneTrailing7.insert(a) }
            }
        }
        var pins = OrderedSet(); d.pins.forEach { pins.add($0) }
        out.pinnedAreas = pins.items
        pins.items.forEach { all.add($0) }
        out.autoAreas = Set(all.items.filter { !pins.has($0) && !out.doneTrailing7.contains($0) && (injuryByArea[$0] != nil || out.loadFlagged[$0] != nil || out.runFlagged[$0] != nil) })
        func prio(_ a: String) -> Double {
            if pins.has(a) { return 5 }
            if injuryByArea[a] != nil { return 4 }
            if out.autoAreas.contains(a) { return 3.5 }
            if openerAreas.has(a) || ground.has(a) { return 3 }
            if out.loadFlagged[a] != nil { return 2 }
            return out.runFlagged[a] != nil ? 1 : 0
        }
        all.items.forEach { out.priority[$0] = prio($0) }
        out.ordered = stableSort(all.items) { out.priority[$0]! > out.priority[$1]! }
        for (a, inj) in injuryByArea { out.mustKeep[a] = .injury(inj) }
        for a in pins.items where out.mustKeep[a] == nil { out.mustKeep[a] = .pinned }
        for a in all.items where out.autoAreas.contains(a) && out.mustKeep[a] == nil { out.mustKeep[a] = .auto }
        for a in openerAreas.items where out.mustKeep[a] == nil { out.mustKeep[a] = .opener(name: opener?.name, power: out.openerIsPower) }
        out.openerAreas = openerAreas.items
        out.openerGroundAreas = ground.items
        return out
    }

    /// computePostExerciseAreas: the warm-up's areas plus what was actually done today.
    static func postExerciseAreas(_ d: Day, library L: ExerciseLibrary) -> (base: Areas, ordered: [String], alreadyStretched: Set<String>) {
        let base = areas(d, library: L)
        let todays = d.sessions.filter { $0.date == d.today }
        var worked = OrderedSet(); base.ordered.forEach { worked.add($0) }
        if todays.contains(where: { $0.type == "run" && ($0.distanceKm ?? 0) != 0 && !($0.distanceKm!.isNaN) }) {
            ["ankles", "calves", "hips", "hamstrings"].forEach { worked.add($0) }
        }
        for s in todays where s.type == "strength" {
            for e in s.exercises ?? [] {
                if let a = e.area, !a.isEmpty { worked.add(a) }
                if let a = e.secondaryArea, !a.isEmpty { worked.add(a) }
            }
        }
        var already = Set<String>()
        for s in todays where s.type == "mobility" { for a in (s.stretchAreas ?? []).compactMap({ $0 }) where !a.isEmpty { already.insert(a) } }
        let pins = Set(base.pinnedAreas)
        func score(_ x: String) -> Double {
            pins.contains(x) ? 3 : base.injuryByArea[x] != nil ? 2 : base.autoAreas.contains(x) ? 1.5 : base.loadFlagged[x] != nil ? 1 : 0
        }
        return (base, stableSort(worked.items) { score($0) > score($1) }, already)
    }

    // MARK: shared pieces

    /// areaReason's class: why an area is on the list (the reason line itself is UI).
    static func reasonClass(_ a: String, _ A: Areas) -> String {
        if A.pinnedAreas.contains(a) && A.injuryByArea[a] == nil { return "planned" }
        if A.injuryByArea[a] != nil { return "injury" }
        if A.loadFlagged[a] != nil || A.runFlagged[a] != nil { return "load" }
        return "planned"
    }
    static func flag(_ text: String, _ cls: String) -> String { cls == "planned" ? text : "<span class=\"flow-flag \(cls)\">\(text)</span>" }

    /// selectWithinBudget: must-keep areas get first claim, then the rest from the top down.
    static func selectWithinBudget(_ ordered: [String], _ mustKeep: Set<String>, _ cap: Double, _ cost: Double) -> (selected: [String], deferred: [String]) {
        var keep = Set<String>(), running = 0.0
        for mustPass in [true, false] {
            for a in ordered where !keep.contains(a) && mustKeep.contains(a) == mustPass {
                if running + cost <= cap || (mustPass && keep.isEmpty) { keep.insert(a); running += cost }
            }
        }
        return (ordered.filter { keep.contains($0) }, ordered.filter { !keep.contains($0) && mustKeep.contains($0) })
    }

    static let excludeRx = Rx(warmupInjuryExcludeRE, true), gentleRx = Rx(warmupInjuryGentleRE, true)
    /// warmupDrillsForInjury: no jumps for an injured area, only range and holds when it is bad.
    static func drillsForInjury(_ pool: [String], _ inj: Injury?) -> [String] {
        guard let inj else { return pool }
        let safe = pool.filter { !excludeRx.test($0) }
        if inj.currentSeverity < warmupInjuryGentleFrom { return safe }
        let gentle = safe.filter { gentleRx.test($0) }
        return gentle.isEmpty ? safe : gentle
    }

    // MARK: ground work

    struct Ground { var key: String, name: String, dose: String, area: String? }
    static let gHinge = Rx("deadlift|rdl|romanian|good morning|hip thrust|swing|hinge"), gSquat = Rx("squat|lunge|leg press|split|step-up|pistol")
    static let gPull = Rx("pull-up|pullup|chin|row|pulldown|lat "), gPress = Rx("bench|press|push-up|pushup|dip|handstand")
    static func groundDayType(_ names: [String], _ runKey: String?, _ areas: [String]) -> String? {
        if let runKey { return qualityRuns.contains(runKey) ? "runQuality" : "runEasy" }
        let keys = ["squat", "hinge", "press", "pull"]
        var t: [String: Int] = ["squat": 0, "hinge": 0, "press": 0, "pull": 0]
        for (i, n) in names.enumerated() {
            let s = n.lowercased(), w = i == 0 ? 3 : 1
            if gHinge.test(s) { t["hinge"]! += w } else if gSquat.test(s) { t["squat"]! += w }
            else if gPull.test(s) { t["pull"]! += w } else if gPress.test(s) { t["press"]! += w }
        }
        if !t.values.contains(where: { $0 > 0 }) {
            for (i, a) in areas.enumerated() {
                let w = i == 0 ? 2 : 1
                if a == "hinge" || a == "hamstrings" { t["hinge"]! += w }
                else if ["squat_legs", "quads_knees", "ankles", "calves", "adductors"].contains(a) { t["squat"]! += w }
                else if a == "upper_pull" || a == "biceps" { t["pull"]! += w }
                else if ["upper_push", "chest", "triceps", "shoulders"].contains(a) { t["press"]! += w }
            }
        }
        let best = stableSort(keys) { t[$0]! > t[$1]! }[0]
        return t[best]! > 0 ? best : nil
    }
    static func groundAdapt(_ key: String, _ injured: Set<String>) -> Ground? {
        guard let m = groundMoves[key] else { return nil }
        let has = { (t: String) in m.tags.contains(t) }
        let wrist = injured.contains("forearms") || injured.contains("wrists"), shoulder = injured.contains("shoulders")
        let knee = injured.contains("quads_knees") || injured.contains("knees"), back = injured.contains("lower_back")
        if wrist && key == "hover" { return Ground(key: key, name: "Forearm hover, knees an inch up", dose: m.dose, area: m.area) }
        if wrist && has("hand") { return nil }
        if shoulder && (has("hang") || has("shoulderEnd")) { return nil }
        if knee && has("jump") { return nil }
        if knee && has("deepKnee") { return m.kneeAlt.map { Ground(key: key, name: $0, dose: m.dose, area: m.area) } }
        if back && has("crawl") { return groundAdapt("birdDog", injured) }
        return Ground(key: key, name: m.name, dose: m.dose, area: m.area)
    }
    static let splitRx = Rx("[ ,]")
    static func groundWarmupFor(_ names: [String], _ runKey: String?, _ injuredAreas: [String], _ dayIndex: Int, _ already: [String], _ areas: [String], band: String, runsOnFeet: Bool = false, noBar: Bool = false) -> (move: [Ground], prime: [Ground]) {
        guard let type = groundDayType(names, runKey, areas), var menu = groundMenus[type] else { return ([], []) }
        if runsOnFeet, runKey != nil {
            func standing(_ l: [String]) -> [String] { l.filter { !(groundMoves[$0]?.tags.contains("hand") ?? false) } }
            menu = (standing(menu.move), standing(menu.prime))
        }
        if noBar {
            func off(_ l: [String], _ or: String) -> [String] { let k = l.filter { !(groundMoves[$0]?.tags.contains("hang") ?? false) }; return k.isEmpty ? [or] : k }
            menu = (off(menu.move, "crabReach"), off(menu.prime, "hollow"))
        }
        let injured = Set(injuredAreas)
        let seen = already.map { $0.lowercased() }
        func pick(_ list: [String], _ offset: Int) -> Ground? {
            for i in 0..<list.count {
                var key: String? = list[(dayIndex + offset + i) % list.count]
                if let m = groundMoves[key!], m.highOnly && band != "high" { key = m.positional }
                if let k = key, band == "low" || band == "vlow", let p = groundMoves[k]?.positional { key = p }
                guard let k = key, let a = groundAdapt(k, injured) ?? groundMoves[k]?.positional.flatMap({ groundAdapt($0, injured) }) else { continue }
                let first = (splitRx.re.firstMatch(in: a.name, range: NSRange(location: 0, length: (a.name as NSString).length))
                    .map { (a.name as NSString).substring(to: $0.range.location) } ?? a.name).lowercased()
                if seen.contains(where: { $0.contains(a.name.lowercased()) || (first.count > 5 && $0.contains(first)) }) { continue }
                return a
            }
            return nil
        }
        let move = band == "vlow" ? (groundAdapt("rockBack", injured) ?? groundAdapt("hip9090", injured)) : pick(menu.move, 0)
        let prime = band == "vlow" ? nil : pick(menu.prime, 1)
        var out: (move: [Ground], prime: [Ground]) = ([], [])
        if [move, prime].contains(where: { $0.flatMap { groundMoves[$0.key] }?.tags.contains("hand") ?? false }) {
            out.move.append(Ground(key: "wristPrep", name: groundMoves["wristPrep"]!.name, dose: groundMoves["wristPrep"]!.dose, area: "forearms"))
        }
        if let move { out.move.append(move) }
        if let prime { out.prime.append(prime) }
        return out
    }
    static func groundCooldownFor(_ type: String, _ injuredAreas: [String], band: String, practiceOff: Set<String>) -> (move: [Ground], hold: [Ground]) {
        let injured = Set(injuredAreas)
        let upper = type == "press" || type == "pull"
        let move = groundAdapt(upper ? "crabReach" : "rockBack", injured) ?? groundAdapt("rolls", injured)
        var hold: Ground? = nil
        if band != "vlow" {
            if type == "pull" { hold = practiceOff.contains("hang") ? nil : groundAdapt("passiveHang", injured) }
            else if ["squat", "hinge", "runEasy"].contains(type) { hold = practiceOff.contains("squat") ? nil : groundAdapt("squatRest", injured) }
        }
        return (move.map { [$0] } ?? [], hold.map { [$0] } ?? [])
    }
    static func groundLine(_ g: Ground) -> String { "\(g.name) \(g.dose)" }

    // MARK: rendering a list

    struct Item { var group: String, html: String, area: String? = nil, prose = false }

    /// capDrillList: five at most, spread across the list so the first and the last stay.
    static func capDrillList(_ items: [Item]) -> [Item] {
        if items.count <= drillListMax { return items }
        let n = Double(items.count - 1)
        let keep = Set((0..<drillListMax).map { JS.int(JS.round(Double($0) * n / Double(drillListMax - 1))) })
        return items.enumerated().filter { keep.contains($0.offset) }.map(\.element)
    }
    static let lowerFirst = Rx("^[a-z]")
    /// What a row shows: its stage, its words and its dose, the way renderDrillList draws it and
    /// the Studio panel capitalises it.
    static func render(_ it: Item) -> Drill {
        let stage = it.group.uppercased()
        var before: String, dose: String? = nil, after = ""
        if it.prose { before = it.html }
        else {
            let h = tighten(dropStageWord(it.html, it.group))
            let ns = h as NSString
            if let m = doseTailRx.re.firstMatch(in: h, range: NSRange(location: 0, length: ns.length)) {
                before = ns.substring(to: m.range.location)
                dose = ns.substring(with: m.range(at: 1))
                after = m.range(at: 2).location == NSNotFound ? "" : ns.substring(with: m.range(at: 2))
            } else { before = h }
        }
        // The panel capitalises the first text node of the row when it starts lower case.
        if !before.isEmpty, !before.hasPrefix("<"), lowerFirst.test(before) { before = before.prefix(1).uppercased() + before.dropFirst() }
        var text = stripTags(before + (dose ?? "") + after).trimmingCharacters(in: .whitespacesAndNewlines)
        let d = dose.map { stripTags($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        if let d, !d.isEmpty, text.hasSuffix(d) { text = String(text.dropLast(d.count)).trimmingCharacters(in: .whitespacesAndNewlines) }
        return Drill(stage: stage, text: text, dose: d)
    }

    // MARK: generateWarmup

    public static func warmup(_ d: Day, content C: Content) -> [Drill] {
        capDrillList(warmupItems(d, content: C)).map(render)
    }

    /// The warm-up as the log sheet lists it: each drill with the key its tick is stored under
    /// (drillKey of the drill's text, as drills:warmup holds them), and whether it is flagged
    /// (an injury or a limiting area: the row's words and dose run together, as one span).
    public static func warmupKeyed(_ d: Day, content C: Content) -> [(drill: Drill, key: String, flagged: Bool, area: String?)] {
        capDrillList(warmupItems(d, content: C)).map { (render($0), drillKey($0.html), $0.html.contains("flow-flag"), $0.area) }
    }

    /// The warm-up's "~N min": the printed doses, without the ramp (it is inside the session's
    /// own number) or a run's jog. When the list is cut to five rows it is counted again on the
    /// rows kept (capDrillList's recount). 0 when empty.
    public static func warmupMinutes(_ d: Day, content C: Content) -> Double {
        let all = warmupItems(d, content: C)
        let counted = { (items: [Item]) in items.filter { !$0.prose && $0.group != "RAISE" } }
        if counted(all).isEmpty { return 0 }
        return drillMinutes(counted(all.count > drillListMax ? capDrillList(all) : all).map(\.html))
    }

    /// drillKey: a tick's id, from the drill's text without tags, lower case.
    public static func drillKey(_ text: String) -> String {
        let t = text.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var h: Int32 = 0
        for u in t.utf16 { h = h &* 31 &+ Int32(truncatingIfNeeded: Int(u)) }
        return "d" + String(UInt32(bitPattern: h), radix: 36)
    }

    static func warmupItems(_ d: Day, content C: Content) -> [Item] {
        if d.sessionType == "mobility" { return [] }
        let A = areas(d, library: C.library)
        if A.ordered.isEmpty { return [] }
        var cap = warmupTimeCap
        let len = parseInt(d.sessionLength)
        let warmLen = (len ?? 0) != 0 ? len : nil
        if let l = len, l != 0, l <= 30 { cap = JS.round(warmupTimeCap * 0.45) }
        else if let l = len, l != 0, l <= 45 { cap = JS.round(warmupTimeCap * 0.7) }
        let runType = d.sessionType == "run" ? plannedRunType(d) : nil
        let runKey = runType.map { runProtocolKey($0, plannedRunKm(d)) }
        if let runKey { cap = runWarmupBudget[runKey] ?? runWarmupBudget["long"]! }
        let rotDay = dayOfMonth(d)

        var libAreas = Set<String>()
        for x in C.libraryDrills { if let a = x.area, !a.isEmpty { libAreas.insert(a) }; if let a = x.secondaryArea, !a.isEmpty { libAreas.insert(a) } }
        let drillable = A.ordered.filter { !(C.warmupLibrary[$0] ?? []).isEmpty || libAreas.contains($0) }
        let r = drillable.isEmpty ? 0 : rotDay % drillable.count
        let rotatedBase = Array(drillable[r...] + drillable[..<r])
        let ledger = d.weekStretchLedger
        let goal = goalAreas(d)
        let need = rotatedBase.filter { A.mustKeep[$0] != nil || goal.contains($0) || (ledger[$0] ?? 0) < mobilityTargetSeconds($0, d) }
        let slots = Swift.max(1, (cap / warmupTimePerArea).rounded(.down))
        let groundAllow = Swift.max(0, slots - Double(A.mustKeep.count) - 1)
        var prio = A.priority
        var taken = 0.0
        for a in A.openerGroundAreas where A.mustKeep[a] == nil {
            if taken < groundAllow { taken += 1; continue }
            prio[a] = 0
        }
        let at = { (a: String) in A.areaFirstAt[a] ?? 99 }
        let rotated = stableSort(need.isEmpty ? rotatedBase : need) { a, b in
            let pa = prio[a] ?? 0, pb = prio[b] ?? 0
            if pa != pb { return pb - pa < 0 }
            if at(a) != at(b) { return at(a) < at(b) }
            return (ledger[a] ?? 0) < (ledger[b] ?? 0)
        }
        let (selected, _) = selectWithinBudget(rotated, Set(A.mustKeep.keys), cap, warmupTimePerArea)
        // The "Also flagged" note under the list is prose, not a drill, so it is not built here.

        let dayIndex = rotDay
        func drillsFor(_ area: String) -> [String] {
            let st = (C.warmupLibrary[area] ?? []).map(withDefaultDose)
            let lib = C.libraryDrills.filter { $0.area == area || $0.secondaryArea == area }.map { withDefaultDose($0.name) }
            let pool = drillsForInjury(st + lib, A.injuryByArea[area])
            if pool.count <= 2 { return pool }
            let s = dayIndex % pool.count
            return [pool[s], pool[(s + 1) % pool.count]]
        }

        // One static hold first, where range is what stands in the way.
        var staticPrep: (area: String, text: String, cls: String)? = nil
        if runType == nil && !A.openerIsPower && cap >= warmupTimeCap {
            func areaScore(_ area: String) -> Double? {
                mobilityDomains.filter { mobilityDomainToArea[$0] == area }.compactMap { d.mobilityScores[$0] }.min()
            }
            for area in selected {
                guard let st = C.mobilityLibrary[area]?.static, !st.isEmpty else { continue }
                let cls = reasonClass(area, A)
                let limiting = cls != "planned" || (area == "ankles" && A.squatAnkleFlag)
                guard limiting, let sc = areaScore(area), sc <= staticPrepMaxScore else { continue }
                let found = Rx("(\\d+)\\s*s").matchAll(st)
                let secs = (found.isEmpty ? ["0s"] : found).map { Double(parseInt($0) ?? 0) }.max()!
                if secs > staticPrepCapSeconds { continue }
                staticPrep = (area, st, cls)
                break
            }
        }

        var parts: [String] = [], partAreas: [String?] = []
        var seen = Set<String>()
        if let sp = staticPrep {
            let t = shortDose(sp.text)
            parts.append(flag(t, sp.cls)); partAreas.append(sp.area); seen.insert(t.lowercased())
        }
        for area in selected {
            let cls = reasonClass(area, A)
            for dr in drillsFor(area).map(shortDose) {
                let k = dr.lowercased()
                if seen.contains(k) { continue }
                seen.insert(k)
                parts.append(flag(dr, cls)); partAreas.append(area)
            }
        }
        let names = (A.opener.map { [$0.name ?? ""] } ?? []) + A.exerciseNamesByArea.compactMap { $0 }.filter { !$0.isEmpty }
        let g = groundWarmupFor(names, runKey, Array(A.injuryByArea.keys), dayIndex, parts, selected, band: d.chargeBand, runsOnFeet: d.runsOnFeet, noBar: d.noBar)
        for m in g.move { parts.append(groundLine(m)); partAreas.append(m.area) }

        // The 220-second ceiling, on a run only. The first drill always stays.
        if runType != nil {
            var spent = 0.0, keep = 0
            for p in parts {
                let cost = drillDoseSeconds(p).1
                if keep > 0 && spent + cost > runDynamicCapS { break }
                keep += 1; spent += cost
            }
            parts = Array(parts.prefix(keep)); partAreas = Array(partAreas.prefix(keep))
        }

        var prime: String? = nil
        if let runKey, qualityRuns.contains(runKey) { prime = stridesPrime }
        else if runType == nil {
            var ramp: String? = nil
            if let op = A.opener, !A.openerIsPower, !op.isSkillWork, let w = d.openerWorkingKg, w > 20 {
                let id = (op.exerciseId?.isEmpty == false ? op.exerciseId : nil) ?? C.guess?(op.name ?? "")?.exerciseId
                let eq = C.library[id]?.equipment ?? []
                ramp = rampUpSets(w, op.repLow, plateJump: d.plateJump, bar: eq.isEmpty || eq.contains("barbell"), lb: d.lb)
                    .filter { $0.kg < w }.map { "\(JS.str(JS.round($0.kg * 100) / 100))kg×\(JS.str($0.reps))" }.joined(separator: ", ")
            }
            prime = primeForOpener(A.opener, A.openerIsPower, ramp, C.library, guess: C.guess)
        }
        let raise = runKey.map { runRaiseByType[$0] ?? runRaiseByType["easy"]! }

        var items: [Item] = []
        if let raise { items.append(Item(group: "RAISE", html: raise)) }
        for (i, p) in parts.enumerated() { items.append(Item(group: "MOVE", html: p, area: partAreas[i])) }
        for p in g.prime { items.append(Item(group: "PRIME", html: groundLine(p), area: p.area)) }
        if let prime { items.append(Item(group: "PRIME", html: prime, prose: true)) }

        // The warm-up fits the time the plan gave it: Move drills come off the end.
        if runKey == nil, let wl = warmLen {
            let allow = TimeEstimate.warmupAllowanceMin(Double(wl))
            func mins() -> Double { let c = items.filter { !$0.prose }; return c.isEmpty ? 0 : drillMinutes(c.map(\.html)) }
            while mins() > allow {
                guard let k = items.lastIndex(where: { $0.group == "MOVE" }), items.filter({ $0.group == "MOVE" }).count > 1 else { break }
                items.remove(at: k)
            }
        }
        return items
    }

    /// rampUpSets: the ramp by the work it leads into, lightest first. Never under the bar for a
    /// barbell lift; in lb on 5 lb steps (45 lb bar); a weight once, at its first and highest reps.
    static func rampUpSets(_ workKg: Double, _ workReps: Double?, plateJump: Double, bar: Bool = true, lb: Bool = false) -> [(kg: Double, reps: Double)] {
        let r = (workReps ?? 0) != 0 && !(workReps!.isNaN) ? workReps! : 8
        let plan = r >= 8 ? rampUpSets["light"]! : r <= 5 ? rampUpSets["heavy"]! : rampUpSets["middle"]!
        let step = lb ? 5 * 0.45359237 : plateJump, floor = bar ? (lb ? 45 * 0.45359237 : 20) : step
        var out: [(kg: Double, reps: Double)] = []
        for p in plan {
            let kg = Swift.max(floor, JS.round(workKg * p[0] / step) * step)
            if out.last.map({ abs($0.kg - kg) < 0.001 }) != true { out.append((kg, p[1])) }
        }
        return out
    }
    /// primeForOpener: the ramp names the lift, and knows whether it has a weight.
    static func primeForOpener(_ opener: Exercise?, _ isPower: Bool, _ ramp: String?, _ L: ExerciseLibrary, guess: LibraryGuess? = nil) -> String {
        guard let op = opener, let name = op.name, !name.isEmpty else { return "Ramp up on the first lift, to your working weight — 3 min" }
        if !isPower {
            if let ramp, !ramp.isEmpty { return "Ramp up on \(name): \(ramp) — 3 min" }
            return "Ramp up on \(name), to your working weight — 3 min"
        }
        // A typed-in lift carries a name and no id: the library guess by name stands in.
        let id = (op.exerciseId?.isEmpty == false ? op.exerciseId : nil) ?? guess?(name)?.exerciseId
        let lib = L[id]
        let loaded = lib?.equipment.contains { loadedPowerImplements.contains($0) } ?? false
        return loaded
            ? "Ramp up on \(name) — singles and doubles to your opening weight, full intent on every rep. Stop the ramp when the speed drops — 4 min"
            : "Build into \(name) — submaximal efforts first, then one at full intent, with full recovery between — 3 min"
    }

    // MARK: generateMobility

    static let rollNameRx = Rx("foam roll|roller|lacrosse|smash|soft tissue release", true)
    /// romSecondsFor: the seconds of range work in one planned stretch.
    static func romSeconds(_ p: PlannedStretch) -> Double {
        let cat = (p.modality ?? p.category ?? "").lowercased()
        if p.skill == nil || p.skill!.isEmpty {
            if staticExcludedModalities.contains(cat) { return 0 }
            if rollNameRx.test(p.stretch.name ?? "") { return 0 }
        }
        let st = p.stretch
        let sets = st.sets ?? 2
        let sides = TimeEstimate.stretchSides(st)
        if cat == "pnf" {
            let cycles = [p.cycles, st.reps].compactMap { $0 }.first { $0 != 0 && !$0.isNaN } ?? 3
            return cycles * pnfCycleSeconds * sides
        }
        if let h = st.holdSeconds, h > 0 { return sets * h * sides }
        if let r = st.reps, r != 0, !r.isNaN, (p.skill?.isEmpty == false) || romLoadedCategories.contains(cat) { return sets * r * mobilitySecondsPerRep * sides }
        return 0
    }
    /// mobilityDoseLabel.
    static func doseLabel(_ st: Stretch) -> String {
        if let t = st.doseText, !t.isEmpty { return t }
        let sets = JS.str(st.sets ?? 2), side = st.perSide ? "/side" : ""
        if let r = st.reps { return "\(sets)×\(JS.str(r))\(side)" }
        return "\(sets)×\(JS.str(st.holdSeconds ?? 30))s\(side)"
    }
    /// cooldownAreaOrder: areas already started this week and still under the floor go first.
    static func cooldownAreaOrder(_ areas: [String], _ ledger: [String: Double]) -> [String] {
        let l = { (a: String) in ledger[a] ?? 0 }
        let started = Array(stableSort(areas.filter { l($0) > 0 && l($0) < mobilityWeeklyFloorSeconds }) { l($0) > l($1) }.prefix(cooldownFocusAreas))
        return started + stableSort(areas.filter { !started.contains($0) }) { l($0) < l($1) }
    }

    public static func cooldown(_ d: Day, content C: Content) -> [Drill] { cooldownItems(d, content: C).map(render) }
    /// The cool-down's "~N min" (#cooldownEstimate): drillMinutes over its rows, the note left out. 0 when empty.
    public static func cooldownMinutes(_ d: Day, content C: Content) -> Double {
        let items = cooldownItems(d, content: C).filter { !$0.prose }
        return items.isEmpty ? 0 : drillMinutes(items.map(\.html))
    }
    /// The cool-down's rows with what a tick credits: the key it is ticked by, its area and the
    /// seconds under stretch its dose prints (drillStaticSeconds).
    public static func cooldownKeyed(_ d: Day, content C: Content) -> [(drill: Drill, key: String, area: String?, seconds: Double)] {
        cooldownItems(d, content: C).map { (render($0), drillKey($0.html), $0.area, drillStaticSeconds($0.html, $0.group)) }
    }
    static func cooldownItems(_ d: Day, content C: Content) -> [Item] {
        if d.sessionType == "mobility" { return [] }
        let (A, ordered, already) = postExerciseAreas(d, library: C.library)
        var remaining = ordered.filter { !already.contains($0) }
        let plannedCool = plannedCooldownStretches(d)
        let ledger = d.weekStretchLedger
        if !remaining.isEmpty && d.blocks.isEmpty {   // a rest day: only what is still short of the week's target
            remaining = remaining.filter { A.pinnedAreas.contains($0) || A.autoAreas.contains($0) || A.injuryByArea[$0] != nil || (ledger[$0] ?? 0) < mobilityTargetSeconds($0, d) }
        }
        if remaining.isEmpty && plannedCool.isEmpty { return [] }
        var cap = TimeEstimate.cooldownBudgetMin(parseInt(d.sessionLength).map(Double.init))
        let runType = d.sessionType == "run" ? plannedRunType(d) : nil
        let runKey = runType.map { runProtocolKey($0, plannedRunKm(d)) }
        if let runKey { cap = runCooldownBudget[runKey] ?? runCooldownBudget["long"]! }
        let rot = dayOfMonth(d)
        let lib = remaining.filter { C.mobilityLibrary[$0] != nil }
        let r = lib.isEmpty ? 0 : rot % lib.count
        let base = Array(lib[r...] + lib[..<r])
        let goal = goalAreas(d)
        let need = base.filter { A.mustKeep[$0] != nil || goal.contains($0) || (ledger[$0] ?? 0) < mobilityTargetSeconds($0, d) }
        let rotOrder = cooldownAreaOrder(need.isEmpty ? base : need, ledger)
        let plannedMin = plannedCool.isEmpty ? 0 : Swift.max(1, JS.round(plannedCool.reduce(0.0) { $0 + romSeconds($1) } / 60))
        // A short lifting day (45 min and under): the cool-down's few minutes still pick an area
        // when nothing is planned, and its rows are cut to fit below (the Swift app's own rule,
        // the owner's request 2026-12-20).
        let shortLift = runKey == nil && TimeEstimate.isShort(parseInt(d.sessionLength).map(Double.init))
        let selectCap = shortLift && plannedCool.isEmpty ? Swift.max(cap, mobilityTimePerArea) : Swift.max(0, cap - plannedMin)
        let (selected, _) = selectWithinBudget(rotOrder, Set(A.mustKeep.keys), selectCap, mobilityTimePerArea)

        // An area whose static work a lift done today already covers drops its hold.
        var holdCovered = Set<String>()
        for s in d.sessions where s.date == d.today && s.type == "strength" {
            for e in s.exercises ?? [] {
                guard let id = e.exerciseId, C.library[id] != nil, C.stretchingUnsuitable.contains(id) else { continue }
                if let a = e.area, !a.isEmpty { holdCovered.insert(a) }
                if let a = e.secondaryArea, !a.isEmpty { holdCovered.insert(a) }
            }
        }
        func trim(_ label: String, _ text: String) -> String {
            let a = Rx("^" + label + "[:,]?\\s*", true).replace(text, "", all: false)
            return Rx("^the\\s+", true).replace(Rx("^roll\\s+", true).replace(a, "", all: false), "", all: false)
        }
        let order = ["Roll", "Move", "Hold", "PNF"]
        var buckets: [String: [Item]] = [:], seen: [String: Set<String>] = [:]
        func push(_ b: String, _ text: String, _ cls: String, _ area: String?) {
            let k = text.lowercased()
            if text.isEmpty || seen[b, default: []].contains(k) { return }
            seen[b, default: []].insert(k)
            buckets[b, default: []].append(Item(group: b, html: flag(text, cls), area: area))
        }
        for area in selected {
            guard let p = C.mobilityLibrary[area] else { continue }
            let cls = reasonClass(area, A)
            if let fr = p.foamRoll, !fr.isEmpty { push("Roll", tighten(trim("foam roll", fr)), cls, area) }
            push("Move", tighten(trim("dynamic", p.dynamic ?? "")), cls, area)
            if !holdCovered.contains(area) { push("Hold", tighten(trim("static", p.static ?? "")), cls, area) }
        }
        let names = d.plannedExercises.compactMap(\.name).filter { !$0.isEmpty }
        if let gType = groundDayType(names, runKey, selected) {
            let g = groundCooldownFor(gType, Array(A.injuryByArea.keys), band: d.chargeBand, practiceOff: d.noBar ? d.practiceOff.union(["hang"]) : d.practiceOff)
            g.move.forEach { push("Move", groundLine($0), "planned", $0.area) }
            g.hold.forEach { push("Hold", groundLine($0), "planned", $0.area) }
        }
        let pnfAble = selected.filter { (C.mobilityLibrary[$0]?.pnf ?? "").isEmpty == false }
        if let pa = pnfAble.first(where: { goal.contains($0) }) ?? stableSort(pnfAble, by: { (ledger[$0] ?? 0) < (ledger[$1] ?? 0) }).first,
           let pnf = C.mobilityLibrary[pa]?.pnf {
            push("PNF", tighten(trim("pnf", pnf)), reasonClass(pa, A), pa)
        }
        var items = order.flatMap { buckets[$0] ?? [] }
        // After a run the jog-down note goes first; it is prose, not a drill.
        for st in plannedCool.reversed() {
            let range = (st.rangeNote?.isEmpty == false) ? " · \(st.rangeNote!)" : ""
            let area = (st.area?.isEmpty == false ? st.area : nil) ?? mobilitySkillTargetAreas[st.skill ?? ""]?.first ?? ""
            items.insert(Item(group: "Mobility", html: "\(st.stretch.name ?? "undefined") \(doseLabel(st.stretch))\(range)", area: area), at: 0)
        }
        let listed = capDrillList(items)
        guard shortLift else { return listed }
        // Fit the short cool-down: planned stretches, holds, moves and PNF before rolling (a roll
        // credits no range), each row in if it still fits, then back in the list's order.
        let rank = ["Mobility": 0, "Hold": 1, "Move": 2, "PNF": 3, "Roll": 4]
        var keep = Set<Int>()
        for i in listed.indices.sorted(by: { (rank[listed[$0].group] ?? 5, $0) < (rank[listed[$1].group] ?? 5, $1) }) {
            if listed[i].prose { keep.insert(i); continue }
            let rows = (keep.union([i])).sorted().filter { !listed[$0].prose }.map { listed[$0].html }
            if keep.allSatisfy({ listed[$0].prose }) || drillMinutes(rows) <= cap { keep.insert(i) }
        }
        return listed.indices.filter { keep.contains($0) }.map { listed[$0] }
    }

    static let stretchSidesRx = Rx(#"\/side|each side|per side|each leg|each arm|both sides|a side\b"#, true)
    /// drillStaticSeconds: the time under stretch a ticked row credits. Rolling and release work
    /// credit nothing; PNF its cycles; loaded or eccentric reps their reps; a hold its seconds.
    static func drillStaticSeconds(_ html: String, _ group: String?) -> Double {
        if (group ?? "").lowercased() == "roll" { return 0 }
        let t = Rx("<[^>]*>").replace(html, "", all: true).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.isEmpty { return 0 }
        let sides: Double = stretchSidesRx.test(t) ? 2 : 1
        func first(_ pattern: String) -> Double? { Rx(pattern).match(t).flatMap { $0.count > 1 ? Double($0[1] ?? "") : nil } }
        if (group ?? "").uppercased() == "PNF" || Rx(#"^pnf\b"#).test(t) {
            let m = first(#"(\d+)\s*(?:[-–]\s*\d+\s*)?(?:cycles?|rounds?)"#) ?? first(#"[\u00d7x]\s*(\d+)"#)
            return (m ?? 3) * pnfCycleSeconds * sides
        }
        if Rx("foam roll|roller|lacrosse|smash|release|traction").test(t) { return 0 }
        let sets = first(#"(\d+)\s*[\u00d7x]\s*\d+"#) ?? 1
        let timed = Rx(#"\d+\s*(?:[-–]\s*\d+\s*)?s\b"#).test(t)
        if Rx("eccentric|heel drop|nordic|loaded|weighted|jefferson|elephant walk").test(t) && !timed {
            return first(#"[\u00d7x]\s*(\d+)"#).map { sets * $0 * TimeEstimate.mobilitySecondsPerRep * sides } ?? 0
        }
        if !timed { return 0 }
        return sets * drillDoseSeconds(html).0
    }
}

// MARK: - the week's stretch ledger, and the opener's working weight

extension Warmup {
    public static let liftRomSecondsPerSet: [String: Double] = ["lengthened": 40, "lengthenedSecondary": 20, "fullRange": 15]
    public static let mobilitySessionCapSeconds = 240.0

    /// A warmupLog:<date> or postMobilityLog:<date> record: seconds of range work by area.
    public struct AreaLog { public var date: String; public var secondsByArea: [(area: String, seconds: Double)]
        public init(date: String, secondsByArea: [(area: String, seconds: Double)]) { self.date = date; self.secondsByArea = secondsByArea } }

    /// liftRomCredit: a logged set of lifting that trains range earns time toward the weekly
    /// target (40 s a set lengthened, 20 s to its secondary area, 15 s full range), capped per area.
    /// - longLengthBias: ids of library exercises marked longLengthBias.
    static func liftRomCredit(_ s: LoggedSession, library L: ExerciseLibrary, longLengthBias: Set<String>, guess: LibraryGuess?) -> [(String, Double)] {
        var out: [(String, Double)] = []
        guard s.type == "strength", let exs = s.exercises else { return out }
        func add(_ area: String?, _ secs: Double) {
            guard let area, !area.isEmpty else { return }
            if let k = out.firstIndex(where: { $0.0 == area }) { out[k].1 = min(mobilitySessionCapSeconds, out[k].1 + secs) }
            else { out.append((area, min(mobilitySessionCapSeconds, secs))) }
        }
        for e in exs {
            let id = (e.exerciseId.flatMap { L[$0] } != nil) ? e.exerciseId : guess?(e.name ?? "")?.exerciseId
            guard let id, let lib = L[id] else { continue }
            let sets = (e.repsPerSet?.isEmpty == false) ? Double(e.repsPerSet!.count) : Double(parseInt(e.sets).flatMap { $0 != 0 ? $0 : nil } ?? 3)
            let bodyweightOnly = lib.equipment.allSatisfy { ["bodyweight", "partner", "bench", "box"].contains($0) }
            func pick(_ a: String?, _ b: String?) -> String? { (a?.isEmpty == false) ? a : b }
            if longLengthBias.contains(id) {
                add(pick(e.area, lib.area), sets * liftRomSecondsPerSet["lengthened"]!)
                add(pick(e.secondaryArea, lib.secondaryArea), sets * liftRomSecondsPerSet["lengthenedSecondary"]!)
            } else if !bodyweightOnly && (lib.category == "main_strength" || lib.category == "secondary_strength")
                        && ["squat", "lunge", "hinge", "push", "pull"].contains(lib.movement ?? "") {
                add(pick(e.area, lib.area), sets * liftRomSecondsPerSet["fullRange"]!)
            }
        }
        return out
    }

    /// loadWeekStretchLedger(dates): what was done this week, per area: logged lifting (liftRomCredit),
    /// logged mobility sessions and the warm-up and cool-down logs.
    /// - sessions: every logged session, in the app's order.
    /// - logs: warmupLog records then postMobilityLog records, each in key order.
    public static func weekStretchLedger(dates: [String], sessions: [LoggedSession], logs: [AreaLog], library L: ExerciseLibrary,
                                         longLengthBias: Set<String>, guess: LibraryGuess?) -> [String: Double] {
        var ledger: [String: Double] = [:]
        func add(_ a: String?, _ secs: Double) { guard let a, !a.isEmpty, secs > 0 else { return }; ledger[a] = (ledger[a] ?? 0) + secs }
        let week = Set(dates)
        for sn in sessions where week.contains(sn.date) {
            if sn.type == "strength" {
                for (a, secs) in liftRomCredit(sn, library: L, longLengthBias: longLengthBias, guess: guess) { add(a, secs) }
            } else if sn.type == "mobility", let sts = sn.stretches {
                for st in sts {
                    let secs = romSeconds(st)
                    if secs == 0 || secs.isNaN { continue }
                    add(st.area, secs)
                    for a in mobilitySkillTargetAreas[st.skill ?? ""] ?? [] { add(a, secs) }
                }
            }
        }
        for l in logs where week.contains(l.date) { for (a, secs) in l.secondsByArea { add(a, secs) } }
        return ledger
    }

    // MARK: injury flags (getInjuryMovementFlags) and the lighter band

    public static let injuryPainBands = (lighterFrom: 3.0, swapFrom: 6.0)
    public static let injuryIrritabilityShift: [String: Double] = ["low": -1, "moderate": 0, "high": 1]
    public static let injuryLighterLoad = 0.8
    static let injuryPartMovement: [(Rx, String)] = [(Rx("knee|patell|quad", true), "squat"), (Rx("shoulder|rotator|delt|pec", true), "push"),
                                                       (Rx("back|spine|lumbar|sacro|hamstring", true), "hinge"), (Rx("hip|groin|adductor|glute", true), "squat"),
                                                       (Rx("elbow|bicep", true), "pull")]
    static let injuryPartIsoAreas: [(Rx, [String])] = [
        (Rx("shoulder|rotator|delt"), ["shoulders", "side_delts", "rear_delts", "chest", "triceps"]),
        (Rx("elbow|bicep|tricep|forearm|wrist"), ["biceps", "triceps", "forearms"]), (Rx("knee|patell|quad"), ["quads_knees"]),
        (Rx("hamstring"), ["hamstrings"]), (Rx("calf|achilles|ankle"), ["calves", "ankles"]),
        (Rx("hip|groin|adductor|glute"), ["hips", "glutes", "adductors"]), (Rx("back|spine|lumbar"), ["lower_back"]), (Rx("neck"), ["neck"])]

    /// One movement's flag: the worst active injury that loads it.
    public struct InjuryFlag: Equatable { public var irritability: String; public var part: String; public var currentSeverity: Double; public var score: Double
        public var band: String { score >= injuryPainBands.swapFrom ? "swap" : score >= injuryPainBands.lighterFrom ? "lighter" : "planned" }
        var strength: Double { Double(["planned": 0, "lighter": 1, "swap": 2][band]!) * 100 + score }
    }
    /// getInjuryMovementFlags: by movement, in first-seen order.
    public static func injuryMovementFlags(_ active: [(injury: InjuryRecord, currentSeverity: Double)]) -> [(movement: String, flag: InjuryFlag)] {
        var flags: [(String, InjuryFlag)] = []
        for (inj, sev) in active {
            // A calf, an ankle or a neck loads no big movement: kept by its part, for the small lifts matched by muscle.
            let movement = (inj.movement?.isEmpty == false) ? inj.movement! : (injuryPartMovement.first { $0.0.test(inj.part) }?.1 ?? (inj.part.isEmpty ? "" : "part:" + inj.part.lowercased()))
            if movement.isEmpty { continue }
            let irr = (inj.irritability?.isEmpty == false) ? inj.irritability! : "low"
            let score = JS.round(sev) + (injuryIrritabilityShift[irr] ?? 0)
            let f = InjuryFlag(irritability: irr, part: inj.part, currentSeverity: sev, score: score)
            if let k = flags.firstIndex(where: { $0.0 == movement }) { if score > flags[k].1.score { flags[k].1 = f } }
            else { flags.append((movement, f)) }
        }
        return flags
    }
    /// injuryLighterFor: the part whose flag puts this lift in the lighter band, if any.
    public static func injuryLighterFor(_ ex: Exercise, _ flags: [(movement: String, flag: InjuryFlag)], library L: ExerciseLibrary, guess: LibraryGuess?) -> String? {
        if ex.isSkillWork || flags.isEmpty { return nil }
        let lib = L[ex.exerciseId]
        var movement = (ex.movement?.isEmpty == false) ? ex.movement! : (lib?.movement ?? "")
        if movement.isEmpty { movement = movementOfName(ex.name ?? "", guess) }
        let area = (ex.area?.isEmpty == false) ? ex.area : lib?.area
        if movement.isEmpty { return nil }
        func strongest(_ fs: [InjuryFlag]) -> InjuryFlag? { stableSort(fs) { $0.strength > $1.strength }.first }
        let family = ["squat": ["squat", "lunge"], "lunge": ["lunge", "squat"]][movement] ?? [movement]
        var flag = strongest(family.compactMap { m in flags.first { $0.movement == m }?.flag })
        if flag == nil && movement == "isolation" {
            flag = strongest(flags.map(\.flag).filter { f in injuryPartIsoAreas.contains { $0.0.test(f.part.lowercased()) && $0.1.contains(area ?? "") } })
        }
        guard let f = flag, f.band == "lighter" else { return nil }
        return f.part
    }
    static func movementOfName(_ name: String, _ guess: LibraryGuess?) -> String {
        if let m = guess?(name)?.movement, !m.isEmpty { return m }
        let n = name.lowercased()
        if Rx("lunge|split squat|step-up|step up").test(n) { return "lunge" }
        if Rx("squat|wall sit|pistol").test(n) { return "squat" }
        if Rx("swing|deadlift|rdl|hinge|good morning|hip thrust").test(n) { return "hinge" }
        if Rx("push-up|push up|press|dip").test(n) { return "push" }
        if Rx("pull-up|pull up|row\\b|chin-up").test(n) { return "pull" }
        return ""
    }
    /// injuryLighterKg: 20% off, to the plate.
    public static func injuryLighterKg(_ kg: Double) -> Double {
        let w = kg * injuryLighterLoad
        return w >= 20 ? JS.round(w / 2.5) * 2.5 : JS.round(w * 2) / 2
    }

    /// A lift as logged in a session, for its history (getLoggedHistoryForExercise).
    public struct LoggedLift: Decodable {
        public var exerciseId: String?, name: String?
        public var logged: Progression.Logged
        enum K: String, CodingKey { case exerciseId, name }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            exerciseId = c.str(.exerciseId); name = c.str(.name); logged = try Progression.Logged(from: d)
        }
    }
    /// A strength session's lifts, with what the history reads from the session itself.
    public struct LiftSession: Decodable {
        public var date: String, type: String, slot: String?, timestamp: Double?, morningScore: Double?
        public var lifts: [LoggedLift]
        enum K: String, CodingKey { case date, type, slot, timestamp, morningScore, exercises }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            date = c.str(.date) ?? ""; type = c.str(.type) ?? ""; slot = c.str(.slot); timestamp = c.num(.timestamp); morningScore = c.num(.morningScore)
            lifts = (try? c.decodeIfPresent([LoggedLift].self, forKey: .exercises)) ?? []
        }
    }
    /// getLoggedHistoryForExercise: the lift in its most recently trained sessions, newest first.
    public static func loggedHistory(exerciseId: String?, name: String?, sessions: [LiftSession], limit: Int = 3) -> [Progression.Logged] {
        let sorted = stableSort(sessions.filter { $0.type == "strength" }) { a, b in
            if a.date != b.date { return a.date > b.date }
            let ap = a.slot == "pm" ? 1 : 0, bp = b.slot == "pm" ? 1 : 0
            if ap != bp { return ap > bp }
            return (a.timestamp ?? 0) > (b.timestamp ?? 0)
        }
        var out: [Progression.Logged] = []
        for s in sorted where out.count < limit {
            let id = exerciseId?.isEmpty == false ? exerciseId : nil
            guard let m = s.lifts.first(where: { (id != nil && $0.exerciseId == id) || (id == nil && $0.name == name) }) else { continue }
            var l = m.logged; l.date = s.date; l.morningScore = s.morningScore
            out.append(l)
        }
        return out
    }
    /// The opener's working weight for the ramp: suggestProgression(opener, no focus), then
    /// applyInjuryLighter with today's flags.
    public static func openerWorkingKg(_ opener: Exercise, sessions: [LiftSession], context: Progression.Context,
                                       flags: [(movement: String, flag: InjuryFlag)], library L: ExerciseLibrary, guess: LibraryGuess?) -> Double? {
        let pe = PlannedExercise(exerciseId: opener.exerciseId, name: opener.name, area: opener.area, repLow: opener.repLow, repHigh: opener.repHigh)
        let hist = loggedHistory(exerciseId: opener.exerciseId, name: opener.name, sessions: sessions)
        let pg = Progression.suggest(pe, focusKey: nil, history: hist, context: context, library: L)
        guard injuryLighterFor(opener, flags, library: L, guess: guess) != nil else { return pg.weight }
        guard let base = pg.fromWeight ?? pg.weight else { return nil }
        return injuryLighterKg(base)
    }
}
