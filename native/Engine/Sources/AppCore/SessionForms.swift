import Foundation
import Engine
import StoreCore

/* The log sheet for a run and for a stretch session (openBlockEditor's run and mobility forms,
   with the Studio layer's run chips and live pace and its guided stretching card). What they
   save is what the old app's Save writes: the week's block (saveBlockPlanEdits) and the training
   record (logWeekSessionBtn). */

/// What Save did: the records to write, the toast, and whether a session was logged (the
/// Session done page follows) or the sheet stays open (an error).
public struct FormSave {
    public var writes: [RecordWrite]
    public var toast: String
    public var isError: Bool
    public var logged: Bool
}

// MARK: a run

public struct RunLog {
    public let today: Today
    /// runType: "" when none is picked.
    public var runType: String
    /// The boxes as typed.
    public var distance: String
    public var minutes: String
    public var notes: String
    /// kg or lb, km or miles: the distance box is in your unit.
    public let units: Units
    /// The km the distance box was filled from (so a box left alone saves exactly that).
    var kmWas: Double? = nil

    /// The type chips: the select's options without their "/ …" (weekRunType).
    public static let types: [(key: String, label: String)] = [
        ("easy", "Easy"), ("long", "Long run"), ("tempo", "Tempo"), ("interval", "Intervals"),
        ("sprint", "Sprints"), ("fartlek", "Fartlek"), ("hills", "Hill repeats"), ("race", "Race"),
    ]

    public init(_ t: Today) {
        today = t
        let d = t.details
        let u = Units(t.records)
        units = u
        func box(_ km: Double) -> String { u.mi ? u.distanceNumber(km) : JS.str(km) }
        runType = d.string("runType") ?? ""
        kmWas = d.number("distanceKm")
        distance = d.number("distanceKm").map(box) ?? ""
        minutes = ""
        notes = Self.isGeneratedNote(d.string("notes")) ? "" : (d.string("notes") ?? "")
        // The logged session first (applyLoggedRun).
        if let k = t.loggedKey, let s = t.records.object(k) {
            if let r = s.string("runType"), !r.isEmpty { runType = r }
            if let v = s.number("distanceKm") { distance = box(v); kmWas = v }
            if let v = s.number("durationMin") { minutes = JS.str(v) }
            if let n = s.string("notes") { notes = n }
        }
        // Then the draft (applyLogDraft): the run's draft keeps its minutes only. A correction
        // starts from the saved run.
        if t.editKey == nil, let m = t.records.object("logdraft:\(t.day.today):\(t.slot)")?.string("runMin"), !m.isEmpty { minutes = m }
    }

    /// saveLogDraftSoon on any change to the form: logdraft keeps the minutes (collectLogDraft has
    /// no rows for a run); typing the minutes starts the session's clock (markLoggingStarted).
    public func draftRecords(nowMs: Double, records: RecordBag, minutesTyped: Bool) -> [RecordWrite] {
        let t = today.day.today
        var out: [RecordWrite] = [("logdraft:\(t):\(today.slot)", .object(JSONObject([("rows", .array([])), ("runMin", .string(minutes))])))]
        if minutesTyped && today.editKey == nil && records["logging:\(t)"] == nil { out.append(("logging:\(t)", .object(JSONObject([("at", .number(nowMs))])))) }
        return out
    }

    /// isGeneratedRunNote: a note the planner wrote, not you.
    public static func isGeneratedNote(_ s: String?) -> Bool {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("Auto-generated") || t.range(of: #"^Level \d+/\d+ —"#, options: .regularExpression) != nil
    }

    static func num(_ s: String) -> Double? { plainDecimal(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    /// Minutes as typed: "27.5", or a clock "27:30" (mm:ss) or "1:05:30" (h:mm:ss); seconds and
    /// minutes after the first part must be under 60. Kept to two decimals.
    public static func minutesText(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.contains(":") else { return num(t) }
        let parts = t.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 || parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let n = parts.compactMap { Double($0) }
        guard n.count == parts.count, n.dropFirst().allSatisfy({ $0 < 60 }) else { return nil }
        let m = parts.count == 2 ? n[0] + n[1] / 60 : n[0] * 60 + n[1] + n[2] / 60
        return JS.round(m * 100) / 100
    }
    /// The distance box in km (typed or dialed in your unit).
    public var km: Double? { units.mi ? units.km(fromInput: distance, was: kmWas) : Self.num(distance) }
    public var mins: Double? { Self.minutesText(minutes) }

    /// paceLabel: "5:30/km", or nil until both are in.
    public static func paceLabel(_ km: Double?, _ min: Double?) -> String? {
        guard let km, km > 0, let min, min > 0 else { return nil }
        let total = Int(JS.round(min / km * 60))
        return "\(total / 60):" + String(format: "%02d", total % 60) + "/km"
    }
    /// The pace as the form shows it, per km or per mile.
    public var pace: String? { units.pace(km: km, minutes: mins) }

    /// The chip tapped: picked, or unpicked when it was already.
    public mutating func pick(_ k: String) { runType = runType == k ? "" : k }
    /// The sheet's title follows the chip picked ("Tempo run"); nil keeps the day's own title.
    public var title: String? {
        guard !runType.isEmpty else { return nil }
        return Today.title(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("runType", .string(runType))])))]), sessionType: "run")
    }

    /// formatPace without its unit, runSecText, runRepsMain and runPlanText: the planned shape of
    /// a hard run as one line ("1.5 km easy · 6 × 90 s @ 4:30, 90 s jog · 1 km easy").
    static func paceText(_ v: Double) -> String { let t = Int(JS.round(v * 60)); return "\(t / 60):" + String(format: "%02d", t % 60) }
    static func secText(_ s: Double) -> String { s.truncatingRemainder(dividingBy: 60) == 0 ? "\(JS.str(s / 60)) min" : "\(JS.str(s)) s" }
    static func repsMain(_ r: JSONObject) -> String {
        let n = JS.str(r.number("n") ?? 0), on = r.number("onSec") ?? 0, off = r.number("offSec") ?? 0
        let at = (r.number("onPace").map { $0 > 0 } ?? false) ? " @ \(paceText(r.number("onPace")!))" : ""
        switch r.string("kind") {
        case "hills": return "\(n) × \(secText(on)) uphill, jog down"
        case "fartlek": return "\(n) × \(secText(on))\(at), \(secText(off)) easy"
        default: return "\(n) × \(secText(on))\(at), \(secText(off)) jog"
        }
    }
    public static func planText(_ d: JSONObject) -> String? {
        if let r = d.object("reps"), (r.number("n") ?? 0) > 0 {
            return "\(r.string("warmKm") ?? "") km easy · \(repsMain(r)) · \(r.string("coolKm") ?? "") km easy"
        }
        if let s = d.object("strides"), (s.number("n") ?? 0) > 0 {
            return "\(d.number("distanceKm").map { JS.str($0) + " km " } ?? "")easy, then \(JS.str(s.number("n")!)) × \(secText(s.number("sec") ?? 0)) strides"
        }
        return nil
    }
    public var plan: String? { Self.planText(today.details).map(units.text) }

    /// The last run before today, of the planned type when there is one (wireRunLogging's history).
    public var lastRun: String? {
        let t = today.day.today
        let runs = today.records.keys(prefix: "training:").compactMap { today.records.object($0) }
            .filter { $0.string("type") == "run" && ($0.string("date") ?? "") < t && ($0.number("distanceKm") ?? 0) != 0 }
            .sorted { ($0.string("date") ?? "") > ($1.string("date") ?? "") }
        let wanted = today.details.string("runType") ?? ""
        let same = wanted.isEmpty ? [] : runs.filter { $0.string("runType") == wanted }
        guard let r = (same.isEmpty ? runs : same).first else { return nil }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let date = r.string("date") ?? ""
        let parts = date.split(separator: "-")
        let stamp = parts.count == 3 ? "\(Int(parts[2]) ?? 0) \(months[max(0, min(11, (Int(parts[1]) ?? 1) - 1))])" : date
        var s = (same.isEmpty ? "Last run: " : "Last \(wanted) run: ") + "\(stamp) \(JS.str(r.number("distanceKm")!)) km"
        if let m = r.number("durationMin"), m > 0 { s += " \u{00B7} \(JS.str(JS.round(m))) min" }
        if let p = Self.paceLabel(r.number("distanceKm"), r.number("durationMin")) { s += " \u{00B7} " + p }
        return units.text(s)
    }

    /// The bar under the form: "0:00 · 5 km · 27:30" (the distance in your unit, the time as m:ss).
    public func barLine(clock: String) -> String {
        let time: String = mins.map { Dose.clock(minutes: $0) } ?? "\u{2013} min"
        return clock + " \u{00B7} " + (distance.isEmpty ? "\u{2013} \(units.d)" : "\(distance) \(units.d)") + " \u{00B7} " + time
    }

    /// Save run.
    public func save(nowMs: Double) -> FormSave {
        let km = self.km ?? 0, min = self.mins ?? 0
        if !(km > 0) && !(min > 0) { return FormSave(writes: [], toast: "Add the distance or the time first", isError: true, logged: false) }
        let t = today.day.today, slot = today.slot
        // The plan underneath kept; the type, distance and note from the form (saveBlockPlanEdits).
        let prev = today.details
        var details = prev
        details["runType"] = .string(runType)
        details["distanceKm"] = km > 0 ? .number(km) : .null
        details["notes"] = .string(notes.isEmpty && Self.isGeneratedNote(prev.string("notes")) ? prev.string("notes")! : notes)
        // A correction writes the week's block only over a run planned in its slot.
        let editing = today.editKey != nil
        let plan: [RecordWrite] = editing && today.block == nil ? [] : [("weekplan:\(t):\(slot)", .object(JSONObject([("type", .string("run")), ("details", .object(details))])))]
        let old = today.loggedKey.flatMap { today.records.object($0) }
        let walkRun = prev.bool("walkRun") == true || old?.bool("walkRun") == true
        if !(min > 0) || (!(km > 0) && !walkRun) {
            if editing { return FormSave(writes: [], toast: min > 0 ? "Add the distance first" : "Add the time first", isError: true, logged: false) }
            return FormSave(writes: LogSheet.withMirrors(plan, records: today.records), toast: today.loggedKey != nil
                            ? "Plan saved \u{2014} the logged run is unchanged while a number is missing"
                            : "Saved \u{2014} add distance and duration to also log it to history", isError: false, logged: false)
        }
        let ts = old?.number("timestamp") ?? nowMs
        var s = JSONObject([("date", .string(t)), ("slot", .string(slot)), ("type", .string("run")), ("timestamp", .number(ts)),
                            ("runType", .string(runType.isEmpty ? "easy" : runType)), ("distanceKm", km > 0 ? .number(km) : .null), ("durationMin", .number(min))])
        if walkRun { s["walkRun"] = .bool(true) }
        if let p = Self.planText(prev) { s["plan"] = .string(p) }
        if let r = prev.object("reps"), (r.number("n") ?? 0) > 0 { s["planReps"] = .object(r) }
        s["notes"] = .string(notes)
        s["pace"] = .string(Self.paceLabel(km, min) ?? "")
        // A saved run corrected keeps every field the form does not write (the watch's heart rate,
        // splits, start time, route), its slot as saved, and its planned shape when the plan is gone.
        if let old {
            if editing { s = LogSheet.overSaved(s, old) } else { for k in old.keys where s[k] == nil { s[k] = old[k] } }
        }
        let key = today.loggedKey ?? "training:\(t):\(JS.str(ts))"
        // showSessionComplete keeps the session as the day's summary (a correction: only when it is this run's).
        var out = LogSheet.withMirrors(plan, records: today.records) + [(key, .object(s))]
        if !editing || today.records.object("sessionSummary:\(t)")?.number("timestamp") == ts { out.append(("sessionSummary:\(t)", .object(s))) }
        out += editing ? [("logdraft:\(t):\(slot)", nil)] : [("logging:\(t)", nil), ("logdraft:\(t):\(slot)", nil)]
        return FormSave(writes: out, toast: today.loggedKey != nil ? "Run updated" : "Saved & logged", isError: false, logged: true)
    }
}

// MARK: a stretch session

public struct StretchLog {
    public struct Row: Equatable {
        public var name: String
        public var area: String
        public var sets: Int
        /// The second box: reps for a rep-based stretch, else the hold in seconds.
        public var value: Int
        public var isReps: Bool
        public var category: String
        /// A skill ladder row keeps what the plan gave it (the dataset fields).
        public var skill: JSONObject?
        /// The set ticks.
        public var ticks: [Bool]
        public var done: Int { ticks.filter { $0 }.count }
        /// The row as the flow reads it (info): a skill row has one tick and no hold box.
        public var flowSets: Int { skill != nil ? 1 : max(1, sets) }
        public var flowHold: Int { skill != nil ? 0 : value }
        public var secs: Bool { skill == nil && !isReps }
        public var displayName: String { (skill?.string("name") ?? name).isEmpty ? "Stretch" : (skill?.string("name") ?? name) }
        /// The saved stretch this row was ticked from (a session gone back into), and the row as it
        /// read then: a row still reading so saves that stretch exactly as it was.
        public var saved: JSONObject? = nil
        var savedSig: String? = nil
        var sig: String { "\(displayName)|\(area)|\(done)|\(value)|\(isReps)|\(skill?.bool("passed").map { $0 ? "y" : "n" } ?? "-")" }
    }

    public let today: Today
    public var rows: [Row]
    /// BODY_AREAS, for the area picker and the card's kicker.
    public let areaLabels: [(key: String, label: String)]

    public init(_ t: Today) {
        today = t
        areaLabels = t.content.planConstants["BODY_AREAS"].entries.map { (key: $0.0, label: $0.1.str ?? $0.0) }
        func row(_ st: JSONObject) -> Row {
            if st.string("skill").map({ !$0.isEmpty }) == true {
                return Row(name: st.string("name") ?? "", area: "", sets: st.int("sets") ?? 0, value: 0, isReps: false,
                           category: st.string("category") ?? "goal", skill: st, ticks: [false])
            }
            let reps = st.number("reps")
            let sets = st.number("sets").map { Int($0) } ?? 2
            return Row(name: st.string("name") ?? "", area: st.string("area") ?? "", sets: sets,
                       value: Int(reps ?? st.number("holdSeconds") ?? 30), isReps: reps != nil,
                       category: st.string("category") ?? "goal", skill: nil, ticks: Array(repeating: false, count: max(1, sets)))
        }
        let list = t.details.objects("stretches") ?? []
        let saved = t.loggedKey.flatMap { t.records.object($0)?.objects("stretches") } ?? []
        var out: [Row] = []
        // By category, the five known first in their order, then any other in the order met.
        let order = ["access", "control", "load", "integrate", "goal"]
        var extra: [String] = []
        for st in list { let c = st.string("category") ?? "goal"; if !order.contains(c), !extra.contains(c) { extra.append(c) } }
        let planned = (order + extra).flatMap { c in list.filter { ($0.string("category") ?? "goal") == c } }
        if !saved.isEmpty {
            // A saved session first (as applyLoggedSession for a lift): the plan's rows with the sets
            // ticked as saved, then each saved stretch the plan does not hold, ticked. Going back
            // into it finds everything, and Save keeps it.
            func key(_ st: JSONObject) -> String { (st.string("skill").flatMap { $0.isEmpty ? nil : "skill:" + $0 } ?? "") + Today.histKey(st.string("name") ?? "") }
            var left = saved
            for st in planned {
                var r = row(st)
                if let i = left.firstIndex(where: { key($0) == key(st) }) {
                    let x = left.remove(at: i)
                    Self.tick(&r, as: x)
                }
                out.append(r)
            }
            for x in left {
                var r = row(x)
                if r.skill == nil, x.number("reps").map({ $0 > 0 }) == true, (x.number("holdSeconds") ?? 0) == 0 { r.isReps = true; r.value = Int(x.number("reps")!) }
                Self.tick(&r, as: x)
                out.append(r)
            }
        } else if !list.isEmpty {
            out = planned.map(row)
        } else {
            // NOT A BLANK FORM: the next stretching session this week, else today's cooldown, five at most.
            var pre: [JSONObject] = []
            for k in 0..<7 where pre.isEmpty {
                let d = Day.shift(t.day.today, k)
                for sl in ["am", "pm"] {
                    if let b = t.records.object("weekplan:\(d):\(sl)"), b.string("type") == "mobility",
                       let s = b.object("details")?.objects("stretches"), !s.isEmpty {
                        pre = Array(s.filter { $0.bool("isReadinessTest") != true }.prefix(5)); break
                    }
                }
            }
            if pre.isEmpty, let c = LogSheet(t).cooldown {
                pre = c.drills.prefix(5).map { d in
                    let nm = d.text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                    return JSONObject([("name", .string(nm.prefix(1).uppercased() + nm.dropFirst())), ("sets", .number(1)), ("holdSeconds", .number(30))])
                }
            }
            out = pre.map(row)
            if out.isEmpty { out = [Self.blank] }
        }
        rows = out
    }

    /// A row ticked as its saved stretch: the sets saved (a skill row: its one tick), the hold or
    /// reps saved, and a test's answer.
    static func tick(_ r: inout Row, as x: JSONObject) {
        let n = max(0, Int(x.number("sets") ?? 0))
        if var sk = r.skill {
            r.ticks = [n > 0]
            if let p = x.bool("passed") { sk["passed"] = .bool(p) }
            r.skill = sk
            r.saved = x; r.savedSig = r.sig
            return
        }
        r.sets = max(1, n)
        r.ticks = (0..<max(1, n)).map { $0 < n }
        if !r.isReps, let h = x.number("holdSeconds"), h > 0 { r.value = Int(h) }
        if r.isReps, let v = x.number("reps") ?? x.number("holdSeconds"), v > 0 { r.value = Int(v) }
        if r.area.isEmpty, let a = x.string("area") { r.area = a }
        r.saved = x; r.savedSig = r.sig
    }

    static let blank = Row(name: "", area: "", sets: 2, value: 30, isReps: false, category: "goal", skill: nil, ticks: [false, false])

    /// Add a stretch.
    public mutating func addRow() { rows.append(Self.blank) }
    public mutating func removeRow(_ i: Int) { if rows.indices.contains(i) { rows.remove(at: i) } }
    /// A new sets count keeps as many ticks as were on.
    public mutating func setSets(_ i: Int, _ n: Int) {
        guard rows.indices.contains(i), rows[i].skill == nil else { return }
        let on = rows[i].done, m = max(1, n)
        rows[i].sets = n
        rows[i].ticks = (0..<m).map { $0 < on }
    }
    public mutating func toggleTick(_ i: Int, _ j: Int) {
        guard rows.indices.contains(i), rows[i].ticks.indices.contains(j) else { return }
        rows[i].ticks[j].toggle()
    }
    /// A readiness test row's answer: Held it (true) or Not yet (false), kept on the row as the web's dataset.passed.
    public mutating func setPassed(_ i: Int, _ p: Bool) {
        guard rows.indices.contains(i), rows[i].skill?.bool("isReadinessTest") == true else { return }
        rows[i].skill?["passed"] = .bool(p)
    }
    /// mobilityDoseLabel.
    public static func dose(_ st: JSONObject) -> String {
        if let t = st.string("doseText"), !t.isEmpty { return t }
        let sets = st.number("sets").map { JS.str($0) } ?? "2"
        let side = st.bool("perSide") == true ? "/side" : ""
        if let r = st.number("reps") { return "\(sets) \u{00D7} \(JS.str(r))\(side)" }
        return "\(sets) \u{00D7} \(st.number("holdSeconds").map { JS.str($0) } ?? "30") s\(side)"
    }
    /// The line under a skill row's name, as the web's row: a test names the next level; else the level.
    public static func skillLine(_ sk: JSONObject) -> String {
        let label = sk.string("skillLabel") ?? ""
        if sk.bool("isReadinessTest") == true {
            return "\(label) level test \u{2014} next: \(sk.string("nextLevelLabel") ?? "") \u{00B7} \(dose(sk))"
        }
        let n = sk.number("levelCount").map { "/" + JS.str($0) } ?? ""
        return "\(label) \u{2014} Level \((sk.int("levelIndex") ?? 0) + 1)\(n) \u{00B7} \(dose(sk))"
    }

    /// The next unticked set of a row (tickSet).
    public mutating func tickNext(_ i: Int) {
        guard rows.indices.contains(i), let j = rows[i].ticks.firstIndex(of: false) else { return }
        rows[i].ticks[j] = true
    }

    /// The rows the flow and the bar count: those with a name, and the skill rows (rowsOf).
    public var live: [Int] { rows.indices.filter { rows[$0].skill != nil || !rows[$0].name.trimmingCharacters(in: .whitespaces).isEmpty } }
    public var total: Int { live.reduce(0) { $0 + rows[$1].ticks.count } }
    public var doneSets: Int { live.reduce(0) { $0 + rows[$1].done } }
    public func areaLabel(_ k: String) -> String? { k.isEmpty ? nil : areaLabels.first { $0.key == k }?.label }

    /// The bar: shown once a set is ticked (nil before).
    public func bar(clock: String) -> (title: String, line: String)? {
        let d = doneSets, n = total
        guard d > 0 else { return nil }
        return (d >= n ? "All sets done" : "Save your session", "\(clock) \u{00B7} \(d) of \(n) sets")
    }

    /// Save: each row set to the sets ticked (applyTicks), the week's block rebuilt from the rows,
    /// and the session of what was ticked.
    public func save(nowMs: Double) -> FormSave {
        let t = today.day.today, slot = today.slot
        var plan: [JSONValue] = [], logged: [JSONValue] = []
        var totalHold = 0.0, any = false
        var verbatim = 0
        for r in rows {
            let d = r.done
            // A correction: a row still as saved logs its saved stretch exactly.
            let keep: JSONObject? = today.editKey != nil && r.savedSig == r.sig ? r.saved : nil
            if let sk = r.skill {
                func put(_ o: inout JSONObject, _ k: String, _ v: JSONValue?) { if let v { o[k] = v } }
                var o = JSONObject([("name", .string(sk.string("name") ?? "")), ("area", .string("")), ("skill", .string(sk.string("skill") ?? "")),
                                    ("skillLabel", .string(sk.string("skillLabel") ?? "")), ("levelIndex", sk.number("levelIndex").map { .number($0) } ?? .null)])
                put(&o, "levelCount", sk.number("levelCount").map { .number($0) })
                o["sets"] = .number(Double(d))
                o["holdSeconds"] = (sk.number("holdSeconds") ?? 0) > 0 ? .number(sk.number("holdSeconds")!) : .null
                o["reps"] = (sk.number("reps") ?? 0) > 0 ? .number(sk.number("reps")!) : .null
                o["perSide"] = .bool(sk.bool("perSide") == true)
                o["isReadinessTest"] = .bool(sk.bool("isReadinessTest") == true)
                put(&o, "passed", sk.bool("passed").map { .bool($0) })
                put(&o, "evidence", sk.string("evidence").flatMap { $0.isEmpty ? nil : .string($0) })
                put(&o, "nextLevelLabel", sk.string("nextLevelLabel").flatMap { $0.isEmpty ? nil : .string($0) })
                o["category"] = .string(r.category)
                plan.append(.object(o))
                guard d > 0 else { continue }
                let hold = (sk.number("holdSeconds") ?? 0).rounded(.towardZero)
                if d > 0 || hold > 0 || sk.number("reps") != nil { any = true }
                if let keep { logged.append(.object(keep)); verbatim += 1; totalHold += Double(d) * hold; continue }
                var l = JSONObject([("name", .string(sk.string("name") ?? "")), ("sets", .number(Double(d))), ("holdSeconds", .number(hold)), ("area", .string("")),
                                    ("skill", .string(sk.string("skill") ?? "")), ("levelIndex", sk.number("levelIndex").map { .number($0) } ?? .null),
                                    ("isReadinessTest", .bool(sk.bool("isReadinessTest") == true))])
                l["reps"] = (sk.number("reps") ?? 0) > 0 ? .number(sk.number("reps")!) : .null
                l["perSide"] = .bool(sk.bool("perSide") == true)
                if sk.bool("isReadinessTest") == true, let p = sk.bool("passed") { l["passed"] = .bool(p) }
                logged.append(.object(l))
                totalHold += Double(d) * hold
            } else {
                let name = r.name.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { continue }
                plan.append(.object(JSONObject([("name", .string(name)), ("area", .string(r.area)), ("sets", .number(Double(d > 0 ? d : 2))),
                                                ("holdSeconds", r.isReps ? .null : .number(Double(r.value > 0 ? r.value : 30))),
                                                ("reps", r.isReps ? .number(Double(r.value > 0 ? r.value : 8)) : .null), ("category", .string(r.category))])))
                guard d > 0 else { continue }
                any = true
                if let keep { logged.append(.object(keep)); verbatim += 1; totalHold += Double(d * r.value); continue }
                // The second box goes in as holdSeconds whatever it holds, as the old app's save reads it.
                logged.append(.object(JSONObject([("name", .string(name)), ("sets", .number(Double(d))), ("holdSeconds", .number(Double(r.value))), ("area", .string(r.area)),
                                                  ("skill", .null), ("levelIndex", .null), ("isReadinessTest", .bool(false)), ("perSide", .bool(false))])))
                totalHold += Double(d * r.value)
            }
        }
        // A correction writes the week's block only over a stretch session planned in its slot.
        let editing = today.editKey != nil
        let planW: [RecordWrite] = editing && today.block == nil ? [] : [("weekplan:\(t):\(slot)", .object(JSONObject([("type", .string("mobility")), ("details", .object(JSONObject([("stretches", .array(plan))])))])))]
        guard any else {
            if editing { return FormSave(writes: [], toast: "Tick a set first", isError: true, logged: false) }
            return FormSave(writes: LogSheet.withMirrors(planW, records: today.records), toast: "Saved \u{2014} add sets/hold time to also log it to history", isError: false, logged: false)
        }
        let old = today.loggedKey.flatMap { today.records.object($0) }
        let ts = old?.number("timestamp") ?? nowMs
        // Every saved stretch as it was, and nothing added: the saved total stands (it may count
        // each side, as older saves did).
        if editing, verbatim == logged.count, verbatim == (old?["stretches"]?.array?.count ?? -1), let tot = old?.number("totalHoldSeconds") { totalHold = tot }
        var s = JSONObject([("date", .string(t)), ("slot", .string(slot)), ("type", .string("mobility")), ("timestamp", .number(ts)),
                            ("stretches", .array(logged)), ("totalHoldSeconds", .number(totalHold))])
        // A saved session corrected keeps every field the form does not write (notes, duration,
        // the watch's times and heart rate), and its slot as saved.
        if let old {
            if editing { s = LogSheet.overSaved(s, old) } else { for k in old.keys where s[k] == nil { s[k] = old[k] } }
        }
        let key = today.loggedKey ?? "training:\(t):\(JS.str(ts))"
        var out = LogSheet.withMirrors(planW, records: today.records) + [(key, .object(s))]
        if !editing || today.records.object("sessionSummary:\(t)")?.number("timestamp") == ts { out.append(("sessionSummary:\(t)", .object(s))) }
        if editing { out.append(("logdraft:\(t):\(slot)", nil)) }
        return FormSave(writes: out, toast: today.loggedKey != nil ? "Session updated" : "Session logged", isError: false, logged: true)
    }

    /// A change typed into a stretch row (an input event in the old sheet) writes the draft,
    /// which for a stretch session holds nothing but the empty minutes. Ticks write nothing.
    public func draftRecords() -> [RecordWrite] {
        [("logdraft:\(today.day.today):\(today.slot)", .object(JSONObject([("rows", .array([])), ("runMin", .string(""))])))]
    }
}

// MARK: the guided stretching card (the Flow bar)

/* GUIDED STRETCHING: the stretch you are on has a card at the top. A hold counts down, ticks the
   set when it ends and, with Auto-start next on, gets ready for 5 s and starts the next hold; a
   rep-based stretch shows its reps and Set done. Pause and Skip; a skipped stretch stays unticked. */
public struct StretchFlow: Equatable {
    public enum Mode: Equatable { case idle, hold, rest, paused }
    public var mode: Mode = .idle
    public var endAt: Double = 0
    public var total: Double = 0
    /// Seconds left when paused.
    public var left: Double = 0
    public var skip: Set<Int> = []
    public var auto = true
    public init(auto: Bool = true) { self.auto = auto }

    public struct Card: Equatable {
        public struct Button: Equatable { public var act: String, title: String, main: Bool }
        public var kicker: String, name: String, detail: String, clock: String
        /// The thin bar under the clock, 0…1.
        public var bar: Double
        public var buttons: [Button]
        /// "Next: set 2", "Next: Couch stretch", "Last one"; nil on the end card.
        public var next: String?
        /// The bar is shown only for a timed hold (how far in); a set of reps has no bar.
        public var showsBar: Bool { clock.contains(":") }
    }

    /// The stretch on now: the first live row with a set to tick that was not skipped.
    public func current(_ log: StretchLog) -> Int? {
        let live = log.live
        for (i, r) in live.enumerated() where !skip.contains(i) && log.rows[r].done < log.rows[r].ticks.count { return i }
        return nil
    }

    static func fmt(_ sec: Double) -> String { let s = max(0, Int(ceil(sec))); return "\(s / 60):" + String(format: "%02d", s % 60) }

    public func secondsLeft(_ nowMs: Double) -> Double { mode == .paused ? left : (endAt - nowMs) / 1000 }

    public func card(_ log: StretchLog, nowMs: Double) -> Card? {
        let live = log.live
        guard !live.isEmpty else { return nil }
        let tot = log.total, dn = log.doneSets
        guard let ci = current(log) else {
            return Card(kicker: "Stretching", name: dn > 0 ? "That is the session" : "Nothing left to do", detail: "\(dn) of \(tot) sets done",
                        clock: "", bar: 1, buttons: [], next: nil)
        }
        let r = log.rows[live[ci]]
        let setNo = r.done + 1
        let n = r.ticks.count
        var kk = "Stretch \(ci + 1) of \(live.count)"
        if let a = log.areaLabel(r.area) { kk += " \u{00B7} " + a }
        let later = (ci + 1..<live.count).filter { !skip.contains($0) }
        let next = r.done + 1 < n ? "Next: set \(setNo + 1)" : later.first.map { "Next: " + log.rows[live[$0]].displayName } ?? "Last one"
        let hold = r.flowHold
        // The reps are the big figure below, so the line says only which set (a hold keeps its length).
        let detail = "Set \(setNo) of \(n)" + (hold > 0 && r.secs ? " \u{00B7} \(hold) s hold" : "")
        let left = secondsLeft(nowMs)
        let frac = total > 0 ? min(1, max(0, 1 - left / total)) : 0
        switch mode {
        case .hold, .rest:
            return Card(kicker: (mode == .rest ? "Get ready \u{00B7} " : "") + kk, name: r.displayName, detail: detail, clock: Self.fmt(left), bar: frac,
                        buttons: [.init(act: "pause", title: "Pause", main: false), .init(act: "skip", title: "Skip", main: false),
                                  mode == .hold ? .init(act: "done", title: "Done early", main: true) : .init(act: "now", title: "Start now", main: true)], next: next)
        case .paused:
            return Card(kicker: kk, name: r.displayName, detail: detail, clock: Self.fmt(left), bar: frac,
                        buttons: [.init(act: "resume", title: "Resume", main: true), .init(act: "skip", title: "Skip", main: false)], next: next)
        case .idle where r.secs:
            return Card(kicker: kk, name: r.displayName, detail: detail, clock: Self.fmt(Double(hold > 0 ? hold : 30)), bar: 0,
                        buttons: [.init(act: "start", title: "Start hold", main: true), .init(act: "skip", title: "Skip", main: false)], next: next)
        case .idle:
            return Card(kicker: kk, name: r.displayName, detail: detail, clock: hold > 0 ? "\(hold) reps" : "", bar: Double(dn) / Double(max(1, tot)),
                        buttons: [.init(act: "done", title: "Set done", main: true), .init(act: "skip", title: "Skip", main: false)], next: next)
        }
    }

    mutating func startHold(_ log: StretchLog, _ ci: Int, nowMs: Double) {
        let h = log.rows[log.live[ci]].flowHold
        mode = .hold; total = Double(h > 0 ? h : 30); endAt = nowMs + total * 1000
    }

    /// A button on the card. Returns true when a set was ticked (the buzz).
    @discardableResult
    public mutating func act(_ a: String, _ log: inout StretchLog, nowMs: Double) -> Bool {
        let ci = current(log)
        switch a {
        case "start": if let ci { startHold(log, ci, nowMs: nowMs) }
        case "now": if let ci, log.rows[log.live[ci]].secs { startHold(log, ci, nowMs: nowMs) }
        case "pause": left = (endAt - nowMs) / 1000; mode = .paused
        case "resume": mode = .hold; endAt = nowMs + left * 1000
        case "done": if let ci { mode = .idle; log.tickNext(log.live[ci]); return true }
        case "skip": if let ci { mode = .idle; skip.insert(ci) }
        default: break
        }
        return false
    }

    /// The quarter-second step while a hold or a get-ready runs. Returns true when a hold ended
    /// and ticked its set.
    @discardableResult
    public mutating func step(_ log: inout StretchLog, nowMs: Double) -> Bool {
        guard mode == .hold || mode == .rest else { return false }
        guard let ci = current(log) else { mode = .idle; return false }
        let left = (endAt - nowMs) / 1000
        if mode == .hold && left <= 0 {
            log.tickNext(log.live[ci])
            if current(log) != nil && auto { mode = .rest; total = 5; endAt = nowMs + 5000 } else { mode = .idle }
            return true
        }
        if mode == .rest && left <= 0 {
            if let nx = current(log), log.rows[log.live[nx]].secs { startHold(log, nx, nowMs: nowMs) } else { mode = .idle }
        }
        return false
    }
}

/// The old app's wheel picker (openWheelPicker / wireWheelField): a column of values from min to
/// max by step, opened on the field's value (else halfway), and what the field reads after.
public struct Wheel: Equatable {
    public var title: String
    public var min: Double, max: Double, step: Double
    public var decimals = 0
    public var unit: String
    public init(title: String, min: Double, max: Double, step: Double, decimals: Int = 0, unit: String) {
        self.title = title; self.min = min; self.max = max; self.step = step; self.decimals = decimals; self.unit = unit
    }
    public var count: Int { Int(((max - min) / step).rounded()) + 1 }
    public func value(_ i: Int) -> Double { min + Double(i) * step }
    /// wheelRowLabel: 7 reads "7", 7.5 keeps its decimal.
    public func label(_ i: Int) -> String { Self.text(value(i), decimals) }
    /// Where a wheel on an empty field opens, when not the middle.
    public var opens: Double? = nil
    /// Where it opens: the field's number, else `opens`, else the middle.
    public func start(_ field: String) -> Int {
        let v = Double(field.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil }
        let at = v.map { Swift.min(Swift.max($0, min), max) } ?? opens ?? (min + max) / 2
        return Swift.max(0, Swift.min(count - 1, Int(((at - min) / step).rounded())))
    }
    static func text(_ v: Double, _ decimals: Int) -> String {
        if decimals == 0 { return JS.str(v.rounded()) }
        var s = String(format: "%.\(decimals)f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
    /// What the field holds after the wheel commits on row i.
    public func fieldText(_ i: Int) -> String { decimals > 0 ? Self.text(value(i), decimals) : JS.str(value(i)) }

    public static let distance = Wheel(title: "Distance", min: 0, max: 60, step: 0.1, decimals: 2, unit: "km")
    public static let duration = Wheel(title: "Duration", min: 0, max: 240, step: 1, unit: "min")
    public static let sets = Wheel(title: "Sets", min: 0, max: 8, step: 1, unit: "sets")
    public static let reps = Wheel(title: "Reps", min: 1, max: 50, step: 1, unit: "reps")
    public static let hold = Wheel(title: "Hold", min: 5, max: 180, step: 5, unit: "secs")
}
