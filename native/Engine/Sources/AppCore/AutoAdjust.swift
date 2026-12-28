import Foundation
import Engine
import StoreCore

/* THE APP TAKES ITS OWN ADVICE (autoApplyAdvice). Five suggestions act on today's plan rather than
   asking: a hard run the day after a hard day moves or goes easy (spacing), a hard run on a low
   morning goes easy (readiness), a run after the week's running jumped gets shorter (runload),
   Charge trims or adds a set or shortens the run (charge), and the deload is pulled forward to
   next week (deload). Each applies once a day, is said once in a toast with Undo, and is kept in
   autoAdjust:<date> (the deload in autoAdjust:deload:<block start>) with what it replaced, so an
   Undo puts back only a field that still holds what was written. */
public enum AutoAdjust {
    public struct Fresh: Equatable { public var rule: String, date: String, notice: String }
    /// What the card stack hands over (ctx in the web).
    struct Ctx {
        var chargeReal = false
        var rxType: String? = nil, rxDeep = false
        var hasReduce = false
        var readinessSlot: String? = nil
        var deloadSignal = false, deloadLifts = false, deloadInfo = false
    }
    struct Result {
        var writes: [RecordWrite] = []
        var fresh: [Fresh] = []
        var dropReadiness = false, dropRunJump = false, dropCharge = false, dropDeload = false
    }

    static let hardRunTypes = ["tempo", "interval", "fartlek", "hills", "sprint", "race"]
    static func autoHard(_ t: String?) -> Bool { hardRunTypes.contains(t ?? "") && t != "race" }

    // MARK: paths

    static func read(_ v: JSONValue?, _ k: String) -> JSONValue? {
        switch v {
        case .array(let a)?: if let i = Int(k), i >= 0, i < a.count { return a[i] }; return nil
        case .object(let o)?: return o[k]
        default: return nil
        }
    }
    static func getPath(_ v: JSONValue?, _ path: String) -> JSONValue? {
        path.split(separator: ".").reduce(v) { x, k in x == nil || x == .null ? nil : read(x, String(k)) }
    }
    static func assign(_ v: JSONValue, _ k: String, _ new: JSONValue?) -> JSONValue {
        switch v {
        case .array(var a):
            if let i = Int(k), i >= 0 { while a.count <= i { a.append(.null) }; a[i] = new ?? .null }
            return .array(a)
        case .object(var o): o[k] = new; return .object(o)
        default: return v
        }
    }
    static func setPath(_ v: JSONValue, _ path: ArraySlice<String>, _ new: JSONValue?) -> JSONValue {
        let k = path.first!
        if path.count == 1 { return assign(v, k, new) }
        var child = read(v, k)
        switch child { case .object?, .array?: break; default: child = .object(JSONObject()) }
        return assign(v, k, setPath(child!, path.dropFirst(), new))
    }
    static func same(_ a: JSONValue?, _ b: JSONValue?) -> Bool { (a ?? .null).description == (b ?? .null).description }
    static func raw(_ v: JSONValue?) -> JSONValue {
        guard let v else { return .null }
        return .string(BackupFile.rawString(v) ?? v.description)
    }

    /// The working copy: every write goes to the bag and the list, in order.
    struct Work {
        var bag: RecordBag
        var writes: [RecordWrite] = []
        let today: String, nowMs: Double
        mutating func put(_ k: String, _ v: JSONValue?) {
            if v == nil && bag[k] == nil { return }   // nothing there to delete
            bag.set(k, v); writes.append((k, v))
        }
        func block(_ date: String, _ slot: String) -> JSONObject? { bag.object("weekplan:\(date):\(slot)") }

        /// autoEditBlock: each path set (nil deletes it), noting what it held.
        mutating func edit(_ key: String, _ edits: [(String, JSONValue?)]) -> [JSONValue] {
            guard var b = bag[key], BackupFile.rawString(b) == nil else { return [] }
            var changes: [JSONValue] = []
            for (path, to) in edits {
                let from = getPath(b, path)
                if same(from, to) { continue }
                b = setPath(b, path.split(separator: ".").map(String.init)[...], to)
                changes.append(.object(JSONObject([("k", .string("field")), ("key", .string(key)), ("path", .string(path)),
                                                   ("from", from ?? .null), ("absent", .bool(from == nil)), ("to", to ?? .null)])))
            }
            if !changes.isEmpty { put(key, b) }
            return changes
        }

        func rec(_ date: String) -> JSONObject {
            if let r = bag.object("autoAdjust:\(date)"), r.object("applied") != nil, r.object("undone") != nil { return r }
            return JSONObject([("date", .string(date)), ("applied", .object(JSONObject())), ("undone", .object(JSONObject()))])
        }
        /// autoApplyRule: once per record; the record written, then each changed day's mirror.
        mutating func apply(_ rec: inout JSONObject, _ rule: String, _ fn: (inout Work) -> (changes: [JSONValue], notice: String, line: String, on: String?)?) -> Fresh? {
            if rec.object("applied")?[rule] != nil || rec.object("undone")?[rule] != nil { return nil }
            guard let res = fn(&self), !res.changes.isEmpty else { return nil }
            var applied = rec.object("applied") ?? JSONObject()
            applied[rule] = .object(JSONObject([("at", .number(nowMs)), ("changes", .array(res.changes)), ("notice", .string(res.notice)),
                                                ("line", .string(res.line)), ("on", res.on.map { .string($0) } ?? .null)]))
            rec["applied"] = .object(applied)
            let date = rec.string("date") ?? today
            put("autoAdjust:\(date)", .object(rec))
            for d in AutoAdjust.changeDates(res.changes) { let m = LogSheet.mirror(d, records: bag, after: []); put(m.key, m.value) }
            return Fresh(rule: rule, date: date, notice: res.notice)
        }
    }

    /// autoChangeDates: the days a change touched.
    static func changeDates(_ changes: [JSONValue]) -> [String] {
        var out: [String] = []
        for ch in changes {
            var ds: [String] = []
            if ch["k"]?.string == "week" { ds = (ch["entries"]?.array ?? []).compactMap { $0["date"]?.string } }
            else if let k = ch["key"]?.string, k.hasPrefix("weekplan:") { let p = k.split(separator: ":"); if p.count >= 2 { ds = [String(p[1])] } }
            for d in ds where !out.contains(d) { out.append(d) }
        }
        return out
    }

    // MARK: the rules

    static func easyPace(_ records: RecordBag, today: String) -> Double {
        var paces: [Double] = []
        for k in records.keys(prefix: "training:") {
            guard let s = records.object(k), s.string("type") == "run", let km = s.number("distanceKm"), km != 0,
                  let min = s.number("durationMin"), min != 0, let d = s.string("date") else { continue }
            let ago = Day.between(d, today)
            if ago < 0 || ago > 90 || s.bool("walkRun") == true { continue }
            let pace = min / km
            if !(pace >= 2.5 && pace <= 15) { continue }
            let type = (s.string("runType") ?? "").isEmpty ? "easy" : s.string("runType")!
            if type == "easy" { paces.append(pace) }
        }
        return paces.count >= 3 ? JS.median(paces)! : 6.5
    }

    /// autoDowngradeRun: distance kept; reps, pace and warm-up become an easy run's.
    static func downgrade(_ w: inout Work, slot: String, content: EngineContent) -> (changes: [JSONValue], type: String)? {
        let key = "weekplan:\(w.today):\(slot)"
        guard let b = w.block(w.today, slot), b.string("type") == "run", let d = b.object("details"), autoHard(d.string("runType")) else { return nil }
        let pace = easyPace(w.bag, today: w.today)
        var edits: [(String, JSONValue?)] = [("details.runType", .string("easy")), ("details.reps", nil), ("details.targetPace", .number(pace)),
                                             ("details.warmup", content.planConstants["RUN_WARMUP_BY_TYPE"]["easy"].str.map { .string($0) }), ("details.strides", nil)]
        if !((d.number("distanceKm") ?? 0) > 0), let r = d.object("reps"), let n = r.number("n"), n != 0 {
            let onMin = n * (r.number("onSec") ?? 0) / 60, offMin = n * (r.number("offSec") ?? 0) / 60
            let onPace = r.number("onPace") ?? 0
            let km = (r.number("warmKm") ?? 0) + (r.number("coolKm") ?? 0) + (onPace != 0 ? onMin / onPace : 0) + offMin / pace
            if km > 0 { edits.append(("details.distanceKm", .number(JS.round(km * 2) / 2))) }
        }
        let ch = w.edit(key, edits)
        return ch.isEmpty ? nil : (ch, d.string("runType") ?? "")
    }

    /// decideRunLoadCut: today's run comes down to what keeps the seven days to today within 30% of
    /// the larger of last week and the four-week average, and within 10% of your longest run of the
    /// last 30 days: one run past that carried about twice the injuries (Frandsen 2025, 5,205
    /// runners). Never below half or 2 km. `longest`: nil with too few runs to judge by.
    static func runLoadCut(weeks: [Double], past6: Double, planned: Double, longest: Double? = nil) -> Double? {
        guard planned > 0 else { return nil }
        let four = weeks.prefix(4), mean = four.reduce(0, +) / Double(max(1, four.count)), w1 = weeks.first ?? 0
        let base = max(w1, mean)
        // After a week off the average stands in, when two of the four weeks had running.
        let known = w1 > 0 || four.filter { $0 > 0 }.count >= 2
        var room = Double.infinity
        if known, past6 + planned > base * 1.3 { room = base * 1.3 - past6 }
        if let l = longest, l > 0, planned > l * longRunStep { room = min(room, l * longRunStep) }
        guard room < planned else { return nil }
        let half = { (x: Double) in JS.round(x * 2) / 2 }
        let floor = max(2, half(planned * 0.5))
        let km = min(planned, max(floor, half(room)))
        return km <= planned - 0.5 ? km : nil
    }
    static let longRunStep = 1.1, longRunMinRuns = 4
    /// The running behind the check: the six days before today, the four weeks before them, and the
    /// longest run of the last 30 days when there were at least four. A run only the watch saw counts
    /// on a day with none logged.
    static func runLoadInputs(_ records: RecordBag, today: String) -> (past6: Double, weeks: [Double], longest: Double?) {
        var past6 = 0.0, weeks = [0.0, 0, 0, 0], month: [Double] = [], logged = Set<String>()
        func add(_ d: String, _ km: Double) {
            let n = Day.between(d, today)
            if n >= 1 && n <= 6 { past6 += km } else if n >= 7 && n <= 34 { weeks[(n - 7) / 7] += km }
            if n >= 1 && n <= 30 { month.append(km) }
        }
        for k in records.keys(prefix: "training:") {
            guard let s = records.object(k), s.string("type") == "run", let d = s.string("date"), d < today else { continue }
            logged.insert(d)
            if let km = s.number("distanceKm"), km > 0 { add(d, km) }
        }
        for i in 1...34 {
            let d = Day.shift(today, -i)
            if logged.contains(d) { continue }
            for r in records.object("entry:\(d)")?.objects("appleRuns") ?? [] { if let km = r.number("distanceKm"), km > 0 { add(d, km) } }
        }
        return (past6, weeks, month.count >= longRunMinRuns ? month.max() : nil)
    }
    static func shorten(_ w: inout Work, slot: String, km: Double) -> [JSONValue]? {
        guard let b = w.block(w.today, slot), b.string("type") == "run", let d = b.object("details"), let was = d.number("distanceKm"), was > 0 else { return nil }
        var edits: [(String, JSONValue?)] = [("details.distanceKm", .number(km))]
        if let n = d.object("reps")?.number("n"), n > 1 { edits.append(("details.reps.n", .number(max(1, JS.round(n * km / was))))) }
        let ch = w.edit("weekplan:\(w.today):\(slot)", edits)
        return ch.isEmpty ? nil : ch
    }
    static func lowerHeavy(_ s: JSONObject) -> Bool {
        guard s.string("type") == "strength", let ex = s.objects("exercises"), !ex.isEmpty else { return false }
        var lower = 0.0, total = 0.0
        for e in ex { let v = e.number("volume") ?? 0; total += v; if ["hips", "hamstrings", "quads_knees", "calves"].contains(e.string("area") ?? "") { lower += v } }
        return total > 0 && lower / total >= 0.5
    }

    /// autoApplyAdvice, rules one to five, over `t`'s records.
    static func run(_ t: Today, _ ctx: Ctx) -> Result {
        let today = t.day.today
        var w = Work(bag: t.records, today: today, nowMs: t.day.nowMs.rounded())
        var out = Result()
        var rec = w.rec(today)
        let sessions = t.records.keys(prefix: "training:").compactMap { t.records.object($0) }
        let busy = t.startedAtMs != nil || sessions.contains { $0.string("date") == today }
        let runs = ["am", "pm"].compactMap { s in w.block(today, s).flatMap { $0.string("type") == "run" ? (slot: s, block: $0) : nil } }
        let strength = ["am", "pm"].contains { w.block(today, $0)?.string("type") == "strength" }
        let planner = PlanBridge.planner(t.records, content: t.content, today: today)
        let deload = planner.deloadWeek(today)
        func applied(_ r: String) -> Bool { rec.object("applied")?[r] != nil }
        func undone(_ r: String) -> Bool { rec.object("undone")?[r] != nil }
        let runTouched = { ["spacing", "readiness", "runload"].contains { applied($0) } }
        let runSettled = { (rec.object("undone") ?? JSONObject()).contains { $0.value.string == "run" } || rec.object("applied")?.object("charge")?.string("on") == "run" }

        if !busy && !runs.isEmpty && !runSettled() {
            // 1. spacing
            if let run = runs.first(where: { autoHard($0.block.object("details")?.string("runType")) }) {
                let yest = Day.shift(today, -1)
                let hardYest = sessions.contains { $0.string("date") == yest && (($0.string("type") == "run" && hardRunTypes.contains($0.string("runType") ?? "")) || lowerHeavy($0)) }
                if hardYest {
                    let tom = Day.shift(today, 1), after = Day.shift(today, 2)
                    func heavyPlanned(_ b: JSONObject?) -> Bool {
                        guard let b else { return false }
                        if b.string("type") == "run", let d = b.object("details") { return hardRunTypes.contains(d.string("runType") ?? "") }
                        if b.string("type") == "strength", let d = b.object("details") { return ["lower", "legs"].contains(d.string("workoutTag") ?? "") }
                        return false
                    }
                    var target: String? = nil
                    let free = !sessions.contains { $0.string("date") == tom } && t.records.object("logging:\(tom)")?["at"].map { $0 != .null } != true && t.records["dayoff:\(tom)"] == nil
                    if free {
                        let tb = ["am": w.block(tom, "am"), "pm": w.block(tom, "pm")]
                        let easy = ["am", "pm"].first { sl in
                            guard let b = tb[sl] ?? nil, b.string("type") == "run", let d = b.object("details") else { return false }
                            return ["easy", "recovery"].contains(d.string("runType") ?? "") && d.bool("walkRun") != true
                        }
                        let otherHard = easy.map { heavyPlanned(tb[$0 == "am" ? "pm" : "am"] ?? nil) } ?? false
                        let afterHard = heavyPlanned(w.block(after, "am")) || heavyPlanned(w.block(after, "pm"))
                        if let easy, !otherHard, !afterHard { target = easy }
                    }
                    let type = run.block.object("details")?.string("runType") ?? "run"
                    let name = type.prefix(1).uppercased() + type.dropFirst()
                    if let f = w.apply(&rec, "spacing", { w in
                        if let sw = target {
                            let kT = "weekplan:\(today):\(run.slot)", kM = "weekplan:\(tom):\(sw)"
                            guard let a = w.bag[kT], let b = w.bag[kM] else { return nil }
                            w.put(kT, b); w.put(kM, a)
                            return ([.object(JSONObject([("k", .string("raw")), ("key", .string(kT)), ("before", raw(a)), ("after", raw(b))])),
                                     .object(JSONObject([("k", .string("raw")), ("key", .string(kM)), ("before", raw(b)), ("after", raw(a))]))],
                                    "\(name) run moved to tomorrow", "Swapped: hard day yesterday", "run")
                        }
                        guard let dg = downgrade(&w, slot: run.slot, content: t.content) else { return nil }
                        return (dg.changes, "Today\u{2019}s \(name.lowercased()) run made easy", "Made easy: hard day yesterday", "run")
                    }) { out.fresh.append(f) }
                }
            }
            // 2. recovery signals before a hard run
            if let slot = ctx.readinessSlot, let f = w.apply(&rec, "readiness", { w in
                guard let dg = downgrade(&w, slot: slot, content: t.content) else { return nil }
                return (dg.changes, "Today\u{2019}s \(dg.type) run made easy", "Made easy: recovery is down", "run")
            }) { out.fresh.append(f) }
            // 3. the week's running has jumped
            if let run = runs.first(where: { r in
                guard let d = r.block.object("details") else { return false }
                return (d.number("distanceKm") ?? 0) > 0 && d.bool("walkRun") != true && d.string("runType") != "race" && d.bool("isTest") != true }) {
                let inp = runLoadInputs(t.records, today: today)
                if let cur = w.block(today, run.slot), let pk = cur.object("details")?.number("distanceKm"),
                   let km = runLoadCut(weeks: inp.weeks, past6: inp.past6, planned: pk, longest: inp.longest),
                   let f = w.apply(&rec, "runload", { w in
                       guard let ch = shorten(&w, slot: run.slot, km: km) else { return nil }
                       return (ch, "Today\u{2019}s run shortened to \(JS.str(km)) km", runLoadCut(weeks: inp.weeks, past6: inp.past6, planned: pk) == nil ? "Shortened: far past your longest run" : "Shortened: running rose fast", "run")
                   }) { out.fresh.append(f) }
            }
        }
        if applied("readiness") || undone("readiness") || applied("spacing") { out.dropReadiness = true }
        if applied("runload") || undone("runload") { out.dropRunJump = true }

        // 4. Charge
        if ctx.chargeReal {
            let dir: String? = ctx.rxType == "prescription_reduce" ? "reduce" : ctx.rxType == "prescription_add" ? "add" : ctx.hasReduce ? "reduce" : nil
            let manual = t.records.object("todayAdjustment:\(today)")?["lever"].map { v in v != .null && v != .string("") && v != .bool(false) } ?? false
            var pick: (lever: String, delta: Double)? = nil
            // A session made easy already (EaseOff) is left as it is.
            let eased = ["am", "pm"].contains { w.block(today, $0)?.object("details")?.bool(EaseOff.mark) == true }
            if let dir, !deload, !manual, !busy, !eased {
                if strength { pick = ("sets", dir == "add" ? 1 : (ctx.rxDeep ? -2 : -1)) }
                else if !runs.isEmpty && dir == "reduce" && !(runTouched() || runSettled()) { pick = ("distance", ctx.rxDeep ? -20 : -10) }
            }
            if let pick, let f = w.apply(&rec, "charge", { w in
                var changes: [JSONValue] = []
                for slot in ["am", "pm"] {
                    guard let b = w.block(today, slot), let d = b.object("details") else { continue }
                    if pick.lever == "sets" && b.string("type") == "strength" {
                        let ex = d["exercises"]?.array ?? []
                        let anyMain = ex.contains { $0["isMainLift"].map { $0 != .null && $0 != .bool(false) } ?? false }
                        var edits: [(String, JSONValue?)] = []
                        for (i, e) in ex.enumerated() {
                            guard case .number(let sn)? = e["sets"], e["isSkillWork"].map({ $0 == .null || $0 == .bool(false) }) ?? true else { continue }
                            let main = anyMain ? (e["isMainLift"].map { $0 != .null && $0 != .bool(false) } ?? false) : i == 0
                            if pick.delta > 0 && !main { continue }
                            let n = max(1, sn.double + pick.delta)
                            if n != sn.double { edits.append(("details.exercises.\(i).sets", .number(n))) }
                        }
                        changes += w.edit("weekplan:\(today):\(slot)", edits)
                    }
                    if pick.lever == "distance" && b.string("type") == "run", let km0 = d.number("distanceKm"), km0 > 0, d.bool("walkRun") != true {
                        let km = max(1, JS.round(km0 * (1 + pick.delta / 100) * 2) / 2)
                        if km < km0, let c = shorten(&w, slot: slot, km: km) { changes += c }
                    }
                }
                if changes.isEmpty { return nil }
                let up = pick.delta > 0
                let notice = pick.lever == "sets"
                    ? (up ? "One set more on the main lifts: Charge is high" : "\(abs(pick.delta) == 1 ? "One set" : "Two sets") fewer per lift: Charge is low")
                    : "Today\u{2019}s run cut \(JS.str(abs(pick.delta)))%: Charge is low"
                let line = pick.lever == "sets" ? (up ? "Added a set: Charge high" : "Trimmed: Charge low") : "Shortened: Charge low"
                return (changes, notice, line, pick.lever == "sets" ? "strength" : "run")
            }) { out.fresh.append(f) }
            let runDone = !strength && dir == "reduce" && (runTouched() || runSettled())
            if applied("charge") || undone("charge") || deload || eased || dir == nil || runDone { out.dropCharge = true }
        }

        // 5. Deload: next week, once per block.
        if ctx.deloadSignal || ctx.deloadInfo {
            let step = planner.autoDeloadStep { start in
                let r = w.bag.object("autoAdjust:deload:\(start)")
                return r?.object("applied")?["deload"] != nil || r?.object("undone")?["deload"] != nil
            }
            if step.drop { out.dropDeload = true }
            else if let n = step.pull {
                var drec = w.rec("deload:\(step.start)")
                let why = ctx.deloadLifts ? "lifts have stalled" : ctx.deloadSignal ? "goals have stalled" : "6 weeks without a lighter one"
                let p = PlanBridge.planner(w.bag, content: t.content, today: today)
                if let f = w.apply(&drec, "deload", { w in
                    let before = w.bag
                    guard p.pullDeloadAuto(n), !p.lastWeekUndo.isEmpty else { return nil }
                    for c in PlanBridge.changes(from: before, p) { w.put(c.key, c.value) }
                    let entries: [JSONValue] = p.lastWeekUndo.map { e in
                        var o = JSONObject([("key", .string(e.key)), ("value", e.value.map { .string($0) } ?? .null)])
                        if let d = e.date { o["date"] = .string(d) }
                        return .object(o)
                    }
                    return ([.object(JSONObject([("k", .string("week")), ("entries", .array(entries))]))],
                            "Next week is a deload: \(why)", "Deload next week: \(why)", nil)
                }) { out.fresh.append(f); out.dropDeload = true }
            }
        }
        out.writes = w.writes
        return out
    }

    // MARK: undo

    /// undoAutoAdjust: each change put back while the field still holds what was written, the
    /// mirrors, and the rule kept as undone (with what it changed).
    public static func undo(_ rule: String, date: String, records: RecordBag) -> [RecordWrite] {
        guard var rec = records.object("autoAdjust:\(date)"), var appliedAll = rec.object("applied"), let a = appliedAll.object(rule) else { return [] }
        var w = Work(bag: records, today: date, nowMs: 0)
        let changes = a["changes"]?.array ?? []
        for ch in changes.reversed() {
            let key = ch["key"]?.string ?? ""
            switch ch["k"]?.string {
            case "field":
                guard let b = w.bag[key], let path = ch["path"]?.string, same(getPath(b, path), ch["to"]) else { continue }
                let back: JSONValue? = ch["absent"] == .bool(true) ? nil : (ch["from"] ?? .null)
                w.put(key, setPath(b, path.split(separator: ".").map(String.init)[...], back))
            case "raw":
                guard let cur = w.bag[key], same(raw(cur), ch["after"]) else { continue }
                w.put(key, ch["before"]?.string.flatMap { try? JSONParser.parse($0) })
            case "week":
                for e in ch["entries"]?.array ?? [] {
                    guard let k = e["key"]?.string else { continue }
                    w.put(k, e["value"]?.string.flatMap { try? JSONParser.parse($0) })
                }
            default: break
            }
        }
        for d in changeDates(changes) { let m = LogSheet.mirror(d, records: w.bag, after: []); w.put(m.key, m.value) }
        appliedAll[rule] = nil
        rec["applied"] = .object(appliedAll)
        var undoneAll = rec.object("undone") ?? JSONObject()
        undoneAll[rule] = a["on"].flatMap { $0 == .null ? nil : $0 } ?? .bool(true)
        rec["undone"] = .object(undoneAll)
        w.put("autoAdjust:\(date)", .object(rec))
        return w.writes
    }

    /// The note on today's session (autoAdjustNoteHtml): the first rule applied to this kind of
    /// session, its line split at the colon.
    public static func note(_ t: Today) -> (rule: String, title: String, sub: String)? {
        guard let type = t.block?.string("type"), let applied = t.records.object("autoAdjust:\(t.day.today)")?.object("applied") else { return nil }
        for m in applied {
            guard let on = m.value["on"]?.string, on == type else { continue }
            let line = Units(t.records).text(Words.stored((m.value["line"]?.string ?? "").trimmingCharacters(in: .whitespaces)))
            if let i = line.firstIndex(of: ":") {
                return (m.key, String(line[..<i]), line[line.index(after: i)...].trimmingCharacters(in: .whitespaces))
            }
            return (m.key, line, "")
        }
        return nil
    }
}
