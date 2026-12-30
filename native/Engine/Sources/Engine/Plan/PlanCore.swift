import Foundation

/* The planner's world: the constants and libraries from spec/, a key-value store standing in
   for the app's storage (every record read and every weekplan block written goes through it),
   and the frozen "today". Functions keep the app's names so each can be read against the JS. */
extension Plan {
    /// A few days without a gym: {kit, from, back} (AppCore NoGym writes it, equipmentPrefs(on:) reads it).
    public static let noGymKey = "settings:nogym"
    public final class Planner {
        /// The old web app's rules, as the spec's golden plans record them. The app leaves this off:
        /// since 2026-12-21 it plans by the audit's fixes (docs/swift/WORKOUT-AUDIT.md). Tests that
        /// check the port against spec/ turn it on.
        public var webRules = false
        /// Recover is switched off (AppCore Sections): the plan reads nothing of sleep, heart rate or Charge.
        public var recoveryOff = false
        public let K: Plan.V                 // constants.json "constants"
        public let L: Plan.V                 // libraries.json "libraries"
        let lib: PV                      // EXERCISE_LIBRARY, in the app's key order
        let libIds: [String]
        public private(set) var store: [String: Plan.V]
        public let today: String
        /// CURRENT_ATHLETE_EXPERIENCE: set by generateProgramFromGoals, read by the strength picks.
        var currentExperience: String? = nil
        /// The week being planned is an easy one (set by generateProgramFromGoals).
        var planningEasy = false
        /// EXREF_ROTATION_WEEKS (a setting, 3 unless settings:rotationWeeks says 1-4).
        var exrefRotationWeeks: Double = 3
        /// PINNED_EXERCISES (settings:pinnedExercises).
        var pinnedExercises: Set<String> = []
        var glCache: [String: PV] = [:]
        var glNorm: [(a: String, id: String)] = []
        var mobilityQualityTally: PV = .undef
        var _timeLibrary: ExerciseLibrary? = nil
        /// _spineAltRotation (module state in the app; one planner here).
        var spineAltRotation = 0
        /// lastWeekUndo (offerWeekUndo): what the last week change replaced, { key, value (raw text or null), date? }.
        public internal(set) var lastWeekUndo: [(key: String, value: String?, date: String?)] = []

        public init(constants: Plan.V, libraries: Plan.V, stored: [String: Plan.V], today: String) {
            K = constants; L = libraries
            lib = libraries["EXERCISE_LIBRARY"]
            libIds = lib.keys
            store = stored
            self.today = today
            if let w = stored["settings:rotationWeeks"], let n = Optional(w.number), n >= 1, n <= 4 { exrefRotationWeeks = n.rounded(.towardZero) }
            if let p = stored["settings:pinnedExercises"], p.isArr { pinnedExercises = Set(p.strs.filter { lib.has($0) }) }
        }

        // MARK: storage
        func sget(_ k: String) -> PV? { store[k] }
        func sset(_ k: String, _ v: PV) { store[k] = v }
        func sdel(_ k: String) { store.removeValue(forKey: k) }
        func sexists(_ k: String) -> Bool { store[k] != nil }
        /// window.storage.list(prefix): keys in storage order (sorted, as the browser's local store keeps them).
        func slist(_ prefix: String) -> [String] { store.keys.filter { $0.hasPrefix(prefix) }.sorted() }
        func setup() -> PV? { sget("settings:trainingSetup") }

        // MARK: constants
        func c(_ name: String) -> PV { K[name] }
        func cn(_ name: String) -> Double { K[name].number }
        func libEx(_ id: String?) -> PV { guard let id else { return .undef }; return lib[id] }
    }
}

// MARK: - JS helpers

extension Array {
    /// Array.prototype.sort with a comparator: stable, by the sign of cmp.
    func planSorted(_ cmp: (Element, Element) -> Double) -> [Element] {
        enumerated().sorted { x, y in
            let r = cmp(x.element, y.element)
            if r < 0 { return true }
            if r > 0 { return false }
            return x.offset < y.offset
        }.map(\.element)
    }
}

enum PlanRX {
    nonisolated(unsafe) private static var cache: [String: NSRegularExpression] = [:]
    /// Plans are worked out on several threads at once, so the cache is read and written under this.
    private static let lock = NSLock()
    static func get(_ p: String, _ i: Bool) -> NSRegularExpression {
        let key = (i ? "i:" : "c:") + p
        lock.lock(); defer { lock.unlock() }
        if let r = cache[key] { return r }
        let r = try! NSRegularExpression(pattern: p, options: i ? [.caseInsensitive] : [])
        cache[key] = r
        return r
    }
    static func test(_ p: String, _ s: String, i: Bool = false) -> Bool {
        get(p, i).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }
    static func test(_ re: PV, _ s: String) -> Bool {
        test(re["regex"].str ?? "", s, i: (re["flags"].str ?? "").contains("i"))
    }
    static func replace(_ p: String, _ s: String, _ with: String, i: Bool = false) -> String {
        get(p, i).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
    }
}


func planR10(_ x: Double) -> Double { JS.round(x * 10) / 10 }
func planR100(_ x: Double) -> Double { JS.round(x * 100) / 100 }

// MARK: - dates, sessions, goals

extension Plan.Planner {
    func shift(_ d: String, _ n: Int) -> String { Day.shift(d, n) }
    func weekStartFor(_ d: String) -> String { Day.weekStart(d) }
    func weekDates() -> [String] { let m = Day.weekStart(today); return (0..<7).map { Day.shift(m, $0) } }
    func weekDatesFrom(_ d: String) -> [String] { let m = Day.weekStart(d); return (0..<7).map { Day.shift(m, $0) } }
    func weekDatesForOffset(_ w: Int) -> [String] { weekDates().map { Day.shift($0, 7 * w) } }
    func weekdayOf(_ d: String) -> String { Day.names[Day.weekdayMon0(d)] }
    /// new Date('YYYY-MM-DD').getTime(): UTC midnight.
    func utcMs(_ d: String) -> Double { Double(Day.lenientNumber(d) ?? 0) * 864e5 }
    /// localDateFrom(d).getTime(): midnight in Brisbane (UTC+10, no daylight saving).
    func localMs(_ d: String) -> Double { Double(Day.lenientNumber(d) ?? 0) * 864e5 - 36e6 }
    func weekIndexLocal(_ d: String) -> Int { JS.int((localMs(d) / (7 * 864e5)).rounded(.down)) }
    func weeksBetween(_ a: String, _ b: String) -> Int { JS.int(((utcMs(b) - utcMs(a)) / (7 * 864e5)).rounded(.down)) }
    /// (new Date(todayStr) - new Date(d)) / day
    func daysAgo(_ d: String) -> Double { Double(Day.between(d, today)) }

    /// getAllTrainingSessions: parsed and in time order.
    func allSessions() -> [PV] {
        let rows = slist("training:").compactMap { sget($0) }
        return rows.planSorted { a, b in
            let da = a["date"].or("").text, db = b["date"].or("").text
            if da != db { return da < db ? -1 : 1 }
            let sa = a["slot"].or("").text, sb = b["slot"].or("").text
            if sa != sb { return sa < sb ? -1 : 1 }
            return a["timestamp"].n0 - b["timestamp"].n0
        }
    }

    func currentGoals(_ asOf: String? = nil) -> PV? {
        let on = asOf ?? today
        let dates = slist("goals:").map { String($0.dropFirst(6)) }.filter { $0 <= on }.sorted().reversed()
        guard let d = dates.first else { return nil }
        return sget("goals:\(d)")
    }

    func isDeloadWeek(_ date: String) -> Bool {
        guard let m = sget("weekmeta:\(weekStartFor(date))") else { return false }
        return m["deload"].truthy
    }

    // MARK: guessTagsFromLibrary
    func guessTags(_ name: String?) -> PV {
        func norm(_ t: String) -> String {
            var s = t.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            s = PlanRX.replace("[\\u2010-\\u2015\\-]", s, " ")
            s = PlanRX.replace("[\\u2018\\u2019'()\\[\\],.]", s, "")
            s = PlanRX.replace("\\s+", s, " ")
            return s
        }
        if glNorm.isEmpty {
            for id in libIds { for a in lib[id]["aliases"].strs { glNorm.append((norm(a), id)) } }
        }
        let n = norm(name ?? "")
        if let hit = glCache[n] { return hit }
        var best: PV = .null; var bestLen = 0
        for e in glNorm where e.a.count > bestLen && n.contains(e.a) {
            bestLen = e.a.count
            let ex = lib[e.id]
            best = ["primary": ex["area"], "secondary": ex["secondaryArea"], "movement": ex["movement"], "exerciseId": .str(e.id)]
        }
        glCache[n] = best
        return best
    }
    func libIdForName(_ name: String?) -> String? { guessTags(name)["exerciseId"].str }

    // MARK: block anchor and position
    struct BlockConfig { var length: Int; var anchor: String; var blockIndex: Int; var started: Bool; var auto: Bool; var lengths: [Int]; var early: PV }
    func getBlockConfig() -> BlockConfig {
        let bmin = JS.int(cn("BLOCK_LENGTH_MIN")), bmax = JS.int(cn("BLOCK_LENGTH_MAX")), bdef = JS.int(cn("BLOCK_LENGTH_DEFAULT"))
        var length = bdef, anchor: String? = nil, blockIndex = 0, auto = true, lengths: [Int] = [], early: PV = [:]
        if let cfg = sget("settings:blockConfig"), cfg.isObj {
            if cfg["length"].truthy { let p = cfg["length"].number; length = min(bmax, max(bmin, p.isNaN || p == 0 ? bdef : JS.int(p))) }
            if let a = cfg["anchor"].str, !a.isEmpty { anchor = weekStartFor(a) }
            if cfg["blockIndex"].truthy { blockIndex = cfg["blockIndex"].int0 }
            auto = cfg["auto"] != .bool(false)
            if cfg["lengths"].isArr { lengths = cfg["lengths"].arr.map { $0.number }.filter { $0 >= Double(bmin) && $0 <= Double(bmax) }.map { JS.int($0) } }
            if cfg["early"].isObj { early = cfg["early"] }
            if cfg["auto"].isUndef, let a = anchor {
                let done = max(0, weeksBetween(a, weekStartFor(today))) / length
                lengths = Array(repeating: length, count: done)
                sset("settings:blockConfig", cfg.with(["auto": true, "lengths": PV(lengths.map(Double.init))]))
            }
        }
        var started = true
        if anchor == nil {
            var first: String? = nil
            for sn in allSessions() { if let d = sn["date"].str, !d.isEmpty, first == nil || d < first! { first = d } }
            started = first != nil
            anchor = weekStartFor(first ?? today)
            if started {
                sset("settings:blockConfig", ["length": PV(length), "anchor": .str(anchor!), "blockIndex": PV(blockIndex), "auto": .bool(auto), "lengths": PV(lengths.map(Double.init)), "early": early])
            }
        }
        return BlockConfig(length: length, anchor: anchor!, blockIndex: blockIndex, started: started, auto: auto, lengths: lengths, early: early)
    }
    func saveBlockLengths(_ lengths: [Int]) {
        let cur = getBlockConfig()
        sset("settings:blockConfig", ["length": PV(cur.length), "anchor": .str(cur.anchor), "blockIndex": PV(cur.blockIndex), "auto": .bool(cur.auto), "lengths": PV(lengths.map(Double.init)), "early": cur.early])
    }
    func weeksForBlockType(_ t: String?) -> Int {
        if let t, c("BLOCK_TYPES")[t]["weeks"].truthy { return JS.int(c("BLOCK_TYPES")[t]["weeks"].number) }
        return JS.int(cn("BLOCK_LENGTH_DEFAULT"))
    }
    struct Span { var i: Int; var start: String; var weeks: Int; var type: String? }
    func blockTimeline(_ date: String?) -> (cfg: BlockConfig, spans: [Span], rest: Int) {
        let cfg = getBlockConfig()
        let target = weekStartFor(date ?? today)
        let elapsed = max(0, weeksBetween(cfg.anchor, target))
        var spans: [Span] = []
        let early = cfg.early
        if !cfg.auto {
            var left = elapsed, cum = 0, k = 0
            while true {
                let start = shift(cfg.anchor, cum * 7)
                let weeks = early[start].truthy ? max(1, early[start].int0) : cfg.length
                spans.append(Span(i: k, start: start, weeks: weeks, type: nil))
                if left < weeks || k > 400 { return (cfg, spans, left) }
                left -= weeks; cum += weeks; k += 1
            }
        }
        let list = currentGoals()?["list"].arr ?? []
        let seq = blockSequenceFor(list)
        let override = sget(cn_str("BLOCK_TYPE_OVERRIDE_KEY"))
        func typeAt(_ n: Int) -> String? {
            if let o = override, let t = o["type"].str, c("BLOCK_TYPES").has(t), o["block"] == PV(n) { return t }
            guard let seq, !seq.isEmpty else { return nil }
            return seq[n % seq.count]
        }
        let nowWeeks = max(0, weeksBetween(cfg.anchor, weekStartFor(today)))
        var frozen = cfg.lengths
        var rest = elapsed, cum = 0, i = 0, wroteNew = false
        while true {
            let n = i + cfg.blockIndex
            let type = typeAt(n)
            let start = shift(cfg.anchor, cum * 7)
            let weeks = i < frozen.count ? frozen[i] : (early[start].truthy ? max(1, early[start].int0) : weeksForBlockType(type))
            spans.append(Span(i: i, start: start, weeks: weeks, type: type))
            if rest < weeks || i > 400 { break }
            if i == frozen.count && cum + weeks <= nowWeeks { frozen.append(weeks); wroteNew = true }
            rest -= weeks; cum += weeks; i += 1
        }
        if wroteNew && cfg.started { saveBlockLengths(frozen) }
        return (cfg, spans, rest)
    }
    func cn_str(_ name: String) -> String { c(name).str ?? "" }
    struct BlockPos { var length: Int; var started: Bool; var blocksCompleted: Int; var weekInBlock: Int; var prevLength: Int?; var auto: Bool; var start: String; var chainDeload = false }
    func getBlockPosition(_ date: String?) -> BlockPos {
        let t = blockTimeline(date)
        let cur = t.spans.last!
        return BlockPos(length: cur.weeks, started: t.cfg.started, blocksCompleted: t.spans.count - 1, weekInBlock: t.rest + 1,
                        prevLength: t.spans.count > 1 ? t.spans[t.spans.count - 2].weeks : nil, auto: t.cfg.auto, start: cur.start,
                        chainDeload: chainDeloadDue(t.spans))
    }
    func isDeloadPosition(_ w: Int, _ len: Int) -> Bool { w == len && Double(len) > cn("BLOCK_CHAIN_MAX_WEEKS") }
    /// The same for a block in its place on the timeline. Short blocks (3 weeks and under) chain
    /// without a lighter week in the old app; since 2026-12-21 a short block ends on a deload once
    /// five or more weeks have gone by without one (so two 3-week blocks: a deload in week 6).
    func isDeloadPosition(_ w: Int, _ pos: BlockPos) -> Bool {
        if isDeloadPosition(w, pos.length) { return true }
        return !webRules && w == pos.length && pos.chainDeload
    }
    func chainDeloadDue(_ spans: [Span]) -> Bool {
        var since = 0, due = false
        for sp in spans {
            if Double(sp.weeks) > cn("BLOCK_CHAIN_MAX_WEEKS") { since = 0; due = false; continue }
            since += sp.weeks
            due = since >= 5
            if due { since = 0 }
        }
        return due
    }
    func volumeWaveNote(_ w: Int, _ deload: Bool, _ len: Int) -> String? {
        if deload { return nil }
        if w == 1 { return "Week 1 of \(len) — baseline planned volume for this block." }
        if w == len - 1 { return "Week \(w) of \(len) — highest planned volume before deload. Back off if Today flags poor recovery." }
        return "Week \(w) of \(len) — one more set on your main lift."
    }
    func blockPhaseFor(_ w: Int, _ deload: Bool, _ len: Int) -> String? {
        if deload { return nil }
        return w >= len - 1 ? "intensification" : "accumulation"
    }
    func blockSequenceFor(_ list: [PV]) -> [String]? {
        let seqs = c("BLOCK_SEQUENCES")
        let lead = list.first(where: { !$0["isMaintenance"].truthy && seqs.has($0["type"].text) })
        // A sport takes over from a lifting goal, not from a running goal that leads.
        if let main = mainSportOf(activeSports()), !(lead?["type"] == "running") {
            let own = main.def["sequences"][main.season]
            return (own.truthy ? own : c("SPORTS")["golf"]["sequences"][main.season]).strs
        }
        guard let lead else { return nil }
        return seqs[lead["type"].text].strs
    }
    func getBlockTypeFor(_ date: String, _ goalList: [PV]) -> String? {
        let pos = getBlockPosition(date)
        let n = pos.blocksCompleted + getBlockConfig().blockIndex
        if let o = sget(cn_str("BLOCK_TYPE_OVERRIDE_KEY")), let t = o["type"].str, c("BLOCK_TYPES").has(t), o["block"] == PV(n) { return t }
        guard let seq = blockSequenceFor(goalList), !seq.isEmpty else { return nil }
        return seq[n % seq.count]
    }

    // MARK: settings readers
    func equipmentPrefs() -> (bodyweightAll: Bool, bodyweightMobility: Bool) {
        guard let s = setup() else { return (false, false) }
        let all = s["bodyweightAll"].truthy
        return (all, all || (webRules && s["bodyweightMobility"].truthy))   // the mobility-only box was cut (2026-12-21)
    }
    /// The same for one day: a day marked "at home" in Program (homeDays, by weekday) is planned
    /// with no equipment, whatever the rest of the week uses. The old app has no such days.
    /// `moves`: for circuits and finishers. On days without a gym these and mobility need no kit from the start; the
    /// lifts are planned as for the gym, and AppCore's NoGym then makes them from what you have and keeps the
    /// gym session, so going back early has something to go back to.
    func equipmentPrefs(on date: String, moves: Bool = false) -> (bodyweightAll: Bool, bodyweightMobility: Bool) {
        var all = equipmentPrefs()
        if !webRules, let n = sget(Plan.noGymKey), let a = n["from"].str, let b = n["back"].str, a <= date, date < b {
            if moves { return (true, true) }
            all.bodyweightMobility = true
        }
        guard !webRules, !all.bodyweightAll, let s = setup(), Day.number(date) != nil,
              s["homeDays"].strs.contains(Plan.Planner.weekDayShort[Day.weekdayMon0(date)]) else { return all }
        return (true, true)
    }
    /// A pull-up bar where there is no gym (the setup's tick): without it, nothing that hangs is planned there.
    var pullupBar: Bool { setup()?["pullupBar"].truthy ?? false }
    /// Whether any day is at home while the week as a whole is not.
    var someDaysAtHome: Bool { !webRules && !equipmentPrefs().bodyweightAll && !(setup()?["homeDays"].strs.isEmpty ?? true) }
    func timeEfficiencyPrefs() -> (supersets: Bool, dropSets: Bool) {
        guard let s = setup() else { return (false, false) }
        // Both boxes were cut (2026-12-21): a day over its time pairs accessories by itself, and
        // drop sets are not planned. A value saved before is not read.
        if !webRules { return (false, false) }
        return (s["useSupersets"].truthy, s["useDropSets"].truthy)
    }
    // getInjuryMovementFlags and applyInjurySafety live in Injury.swift.

    func isDayOff(_ d: String) -> Bool { sexists(cn_str("DAY_OFF_PREFIX") + d) }
    func hasBlock(_ d: String) -> Bool { sexists("weekplan:\(d):am") || sexists("weekplan:\(d):pm") }

    func getAvailableEmptyDates(_ dates: [String]) -> [String] {
        let all = dates.filter { $0 >= today }
        let empty = all.filter { !isDayOff($0) && !hasBlock($0) }
        if let s = setup(), s["availableDays"].count > 0 {
            let avail = s["availableDays"].strs
            return empty.filter { avail.contains(weekdayOf($0)) }
        }
        return empty
    }
    func trainableDatesIn(_ dates: [String]) -> [String] {
        let avail: [String]? = { if let s = setup(), s["availableDays"].count > 0 { return s["availableDays"].strs }; return nil }()
        return dates.filter { !isDayOff($0) && (avail == nil || avail!.contains(weekdayOf($0))) }
    }
    func availableDaysRemaining(_ dates: [String]) -> Int { trainableDatesIn(dates.filter { $0 >= today }).count }

    func rotationIndexFor(_ date: String) -> Int {
        let pos = getBlockPosition(date)
        return JS.int((utcMs(pos.start) / (7 * 864e5)).rounded(.down))
    }
    func rotationTurnIndex(_ weekIdx: Int) -> Int { JS.int((Double(weekIdx) / max(1, exrefRotationWeeks)).rounded(.down)) }
}
