import Foundation
import Engine
import StoreCore

/* WHAT THE OLD APP'S SAVE WRITES FOR A LIFT SESSION (logWeekSessionBtn, strength).
   The web reads the session off the log sheet's hidden boxes, so this works the same way: each
   lift becomes the three strings its boxes hold (sets, reps, weight) and the web's own parsing
   runs on them.
   - A lift with sets ticked holds what the ticks wrote (write(): reps and weights joined by commas).
   - A lift read back from the draft and not touched since holds the draft's strings.
   - A lift not touched holds what its card shows, marked as planned (repsPrefilled). It is saved
     only when nothing at all was ticked (the session logged as planned): once a set is ticked, or
     the session was saved before, a lift with none ticked was not done and is left out. (The old
     app saved those too.)
   Then: the week's block takes the session's lifts (saveBlockPlanEdits), planned_session follows
   it (syncPlannedSessionMirror), the session is written, a session that turned out to be another
   day's kind moves the week (reconcileLoggedSession), a typed-over lift is noted
   (noteExerciseSwap), and sessionSummary keeps the session (showSessionComplete). */
extension LogSheet {
    /// exerciseHistory[name]: the last strength session before today with this lift in it (by
    /// name), in training order.
    public struct LastTime: Equatable { public var sets: Double?, reps: Double?, weight: Double? }
    public static func lastTime(_ name: String, _ t: Today) -> LastTime? {
        let key = Today.histKey(name)
        guard !key.isEmpty else { return nil }
        let list = t.records.keys(prefix: "training:").compactMap { t.records.object($0) }
            .filter { $0.string("type") == "strength" && ($0.string("date") ?? "") < t.day.today }
        let sorted = list.enumerated().sorted { a, b in
            let x = a.element, y = b.element
            if (x.string("date") ?? "") != (y.string("date") ?? "") { return (x.string("date") ?? "") < (y.string("date") ?? "") }
            let xp = x.string("slot") == "pm" ? 1 : 0, yp = y.string("slot") == "pm" ? 1 : 0
            if xp != yp { return xp < yp }
            if (x.number("timestamp") ?? 0) != (y.number("timestamp") ?? 0) { return (x.number("timestamp") ?? 0) < (y.number("timestamp") ?? 0) }
            return a.offset < b.offset
        }.map(\.element)
        var out: LastTime? = nil
        for s in sorted {
            for e in s.objects("exercises") ?? [] where Today.histKey(e.string("name") ?? "") == key {
                let w = e.number("weight") ?? 0, r = e.number("reps") ?? 0
                guard w != 0 || r != 0 || !(e["repsPerSet"]?.array ?? []).isEmpty else { continue }
                out = LastTime(sets: e.number("sets"), reps: e.number("reps"), weight: e.number("weight"))
            }
        }
        return out
    }

    /// What a lift not ticked is logged with: its work sets as the card shows them, or, for a draft
    /// that left a box empty, as they would open today. Today's Charge does not move the weight: it
    /// is advice, and a weight moved for one day must not become the next session's base.
    public func plannedFill(_ l: Lift) -> (sets: Double?, reps: String, weight: String) {
        let rows = (l.draftBoxes != nil ? l.openSets : l.sets).filter { !$0.warm }
        func box(_ v: [Double?]) -> String {
            guard v.contains(where: { $0 != nil }), let f = v.first else { return "" }
            return v.allSatisfy { $0 == f } ? Self.fmt(f) : v.map(Self.fmt).joined(separator: ",")
        }
        return (rows.isEmpty ? l.exercise.number("sets") : Double(rows.count), box(rows.map(\.reps)), box(rows.map(\.weight)))
    }

    /// The three boxes of a lift as the web holds them, and which were filled by the plan.
    public struct Boxes: Equatable {
        public var sets = "", reps = "", weight = ""
        public var planned: [Bool] = [false, false, false]
        public var setTypes: String? = nil
        public var anyTyped: Bool { zip([sets, reps, weight], planned).contains { !$0.0.isEmpty && !$0.1 } }
    }
    static func fmt(_ v: Double?) -> String { v.map { JS.str((($0 * 100).rounded()) / 100) } ?? "\u{2013}" }
    public func boxes(_ li: Int) -> Boxes {
        let l = lifts[li]
        let done = l.sets.filter { $0.done && !$0.warm }
        var b = Boxes()
        if let d = l.draftBoxes, l.sets == l.restoredSets {
            // The draft read back first; the plan then fills only the boxes it left empty.
            b.sets = d.sets; b.reps = d.reps; b.weight = d.weight
            // A saved lift read back has no gaps: an empty box there means none.
            if l.savedMarks != nil { return b }
            let f = plannedFill(l)
            if b.sets.isEmpty, let v = f.sets { b.sets = JS.str(v); b.planned[0] = true }
            if b.reps.isEmpty, !f.reps.isEmpty { b.reps = f.reps; b.planned[1] = true }
            if b.weight.isEmpty, !f.weight.isEmpty { b.weight = f.weight; b.planned[2] = true }
            return b
        }
        if !done.isEmpty {
            b.reps = done.map { Self.fmt($0.reps) }.joined(separator: ",")
            b.weight = done.allSatisfy { $0.weight == nil } ? "" : done.map { Self.fmt($0.weight) }.joined(separator: ",")
            b.sets = String(done.count)
            b.setTypes = done.map { $0.type ?? "n" }.joined(separator: ",")
            return b
        }
        let f = plannedFill(l)
        if let v = f.sets { b.sets = JS.str(v); b.planned[0] = true }
        if !f.reps.isEmpty { b.reps = f.reps; b.planned[1] = true }
        if !f.weight.isEmpty { b.weight = f.weight; b.planned[2] = true }
        return b
    }

    /// A box's numbers, one a set. A set with nothing in it (a dash, or 0) keeps its place as 0, so the
    /// others stay on their own sets (the old app dropped it and they slid along); none at all is [].
    static func numbers(_ s: String) -> [Double] {
        var out: [Double] = []
        for part in s.split(separator: ",") {
            let p = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if ["\u{2013}", "\u{2014}", "-"].contains(p) { out.append(0); continue }
            out += p.split(whereSeparator: { " \t\n/\u{2013}\u{2014}-".contains($0) }).compactMap { Double($0) }.filter { $0.isFinite && $0 >= 0 }
        }
        return out.contains { $0 > 0 } ? out : []
    }
    /// parseRepsInput / parseWeightInput.
    static func parseReps(_ s: String) -> (reps: Double, perSet: [Double]?) {
        let p = numbers(s.trimmingCharacters(in: .whitespaces))
        if p.isEmpty { return (0, nil) }
        if p.count == 1 { return (p[0], nil) }
        let typed = p.filter { $0 > 0 }
        return (JS.round(typed.reduce(0, +) / Double(typed.count) * 10) / 10, p)
    }
    static func parseWeight(_ s: String) -> (weight: Double, perSet: [Double]?) {
        let p = numbers(s.trimmingCharacters(in: .whitespaces))
        if p.isEmpty { return (0, nil) }
        if p.count == 1 { return (p[0], nil) }
        return (p.max()!, p)
    }
    /// pairedVolume.
    static func pairedVolume(_ rps: [Double]?, _ reps: Double, _ sets: Double, _ wps: [Double]?, _ weight: Double) -> Double {
        if let w = wps, let r = rps {
            let n = max(r.count, w.count)
            return (0..<n).reduce(0) { $0 + r[min($1, r.count - 1)] * w[min($1, w.count - 1)] }
        }
        if let w = wps { return w.reduce(0) { $0 + $1 * reps } }
        if let r = rps { return r.reduce(0, +) * weight }
        return sets * reps * weight
    }

    /// The area, second area and movement a row saves with (the row's selects, filled from the
    /// library guess when the area is empty), and the guessed id.
    func tags(_ l: Lift) -> (area: String, secondary: String, movement: String, id: String?) {
        var area = l.exercise.string("area") ?? "", sec = l.exercise.string("secondaryArea") ?? "", mv = l.exercise.string("movement") ?? ""
        let g = l.name.isEmpty ? nil : today.content.guess(l.name)
        // A lift the catalogue has by name: its own muscle, not the nearest library lift's.
        if area.isEmpty, let own = today.content.catalog[l.name] {
            area = own.area
            if sec.isEmpty { sec = own.secondaryArea }
            if mv.isEmpty { mv = own.movement }
        }
        if let g, area.isEmpty {
            area = g.primary ?? ""
            if sec.isEmpty { sec = g.secondary ?? "" }
            if mv.isEmpty { mv = g.movement ?? "" }
        }
        return (area, sec, mv, g?.exerciseId)
    }

    /// saveBlockPlanEdits for a lift session: the block's details kept, its exercises from the sheet.
    public func planBlock() -> JSONObject {
        var exercises: [JSONValue] = []
        for (i, l) in lifts.enumerated() {
            let name = l.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            let tg = tags(l)
            var o = l.fromPlan && l.planName == name ? l.exercise : JSONObject()
            o["name"] = .string(name); o["area"] = .string(tg.area); o["secondaryArea"] = .string(tg.secondary)
            o["movement"] = .string(tg.movement); o["exerciseId"] = tg.id.map(JSONValue.string) ?? .null
            // planExerciseFrom: a lift with no prescription takes what the boxes hold.
            if o.number("sets") == nil || o.number("repLow") == nil {
                let b = boxes(i)
                let r = Self.parseReps(b.reps)
                let typedSets = Int(b.sets.trimmingCharacters(in: .whitespaces)) ?? Int(exactly: (Double(b.sets.trimmingCharacters(in: .whitespaces)) ?? 0).rounded(.towardZero)) ?? 0
                let sets = typedSets != 0 ? Double(typedSets) : Double(r.perSet?.count ?? 0)
                if sets > 0 && r.reps > 0 {
                    if o.number("sets") == nil { o["sets"] = .number(sets) }
                    if o.number("repLow") == nil {
                        o["repLow"] = .number(r.perSet.map { $0.min()! } ?? JS.round(r.reps))
                        o["repHigh"] = .number(r.perSet.map { $0.max()! } ?? JS.round(r.reps))
                    }
                }
            }
            exercises.append(.object(o))
        }
        var details = today.details
        details["exercises"] = .array(exercises)
        return JSONObject([("type", .string("strength")), ("details", .object(details))])
    }

    /// syncPlannedSessionMirror: planned_session:<date> mirrors the day's strength block, or goes.
    public static func mirror(_ date: String, blocks: [String: JSONObject?]) -> RecordWrite {
        var strength: JSONObject? = nil
        for s in ["am", "pm"] { if let b = blocks[s] ?? nil, b.string("type") == "strength" { strength = b; break } }
        let ex = strength?.object("details")?["exercises"]?.array ?? []
        guard !ex.isEmpty, let d = strength?.object("details") else { return ("planned_session:\(date)", nil) }
        var o = JSONObject([("date", .string(date)), ("exercises", .array(ex))])
        if let tag = d["workoutTag"], tag != .null { o["workoutTag"] = tag } else if d["workoutTag"] == .null { o["workoutTag"] = .null }
        return ("planned_session:\(date)", .object(o))
    }
    /// The mirror for a date after `writes`, read over `records`.
    public static func mirror(_ date: String, records: RecordBag, after writes: [RecordWrite]) -> RecordWrite {
        var blocks: [String: JSONObject?] = [:]
        for s in ["am", "pm"] {
            let k = "weekplan:\(date):\(s)"
            if let w = writes.last(where: { $0.key == k }) { blocks[s] = w.value?.object } else { blocks[s] = records.object(k) }
        }
        return mirror(date, blocks: blocks)
    }
    /// Every date a weekplan write touches gets its mirror after it, as the web calls
    /// syncPlannedSessionMirror after each change to a day's blocks.
    public static func withMirrors(_ writes: [RecordWrite], records: RecordBag) -> [RecordWrite] {
        var dates: [String] = []
        for w in writes where w.key.hasPrefix("weekplan:") {
            let p = w.key.split(separator: ":")
            if p.count == 3, !dates.contains(String(p[1])) { dates.append(String(p[1])) }
        }
        return writes + dates.map { mirror($0, records: records, after: writes) }
    }

    /// restoreWeekUndo: each entry put back, then each touched day's mirror worked out again
    /// from the restored blocks (not the mirror as it was).
    public static func restoreWeek(_ undo: [RecordWrite], records: RecordBag) -> [RecordWrite] {
        withMirrors(undo.filter { !$0.key.hasPrefix("planned_session:") }, records: records)
    }

    /// The session's lifts as the web's Save reads them, the areas you entered, and whether
    /// anything was entered at all.
    func sessionExercises() -> (exercises: [JSONValue], total: Double, doneAreas: [String], any: Bool) {
        var exercises: [JSONValue] = []
        var total = 0.0, any = false
        var doneAreas: [String] = []
        let split = (primary: 1.0, secondary: 0.5)   // VOLUME_SPLIT
        // A correction (Progress' Edit): a lift whose sets are still as saved is kept exactly as
        // saved (its result, effort and set types with it). Train's own re-save works the lift out
        // again, as the web's does.
        let saved = today.editKey.flatMap { today.records.object($0)?.objects("exercises") } ?? []
        let savedRows = saved.isEmpty ? [] : Self.loggedRows(today)
        // Something was ticked, or the session is already saved: only the lifts with a set ticked.
        let partly = today.loggedKey != nil || lifts.contains(where: Self.hasDone)
        for (i, l) in lifts.enumerated() {
            let name = l.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !partly || Self.hasDone(l) else { continue }
            let b = boxes(i)
            let tg = tags(l)
            // A saved lift not touched since keeps what its save said of it.
            let marks = l.sets == l.restoredSets ? l.savedMarks : nil
            if let d = l.draftBoxes, l.sets == l.restoredSets, let j = savedRows.lastIndex(where: { Today.histKey($0.string("name") ?? "") == Today.histKey(name) }),
               j < saved.count, Today.histKey(saved[j].string("name") ?? "") == Today.histKey(name),
               savedRows[j].string("sets") == d.sets, savedRows[j].string("reps") == d.reps, savedRows[j].string("weight") == d.weight,
               (savedRows[j].string("rir").flatMap { Int($0) }) == l.rir {
                any = true
                if b.anyTyped { doneAreas.append(tg.area) }
                exercises.append(.object(saved[j]))
                total += saved[j].number("volume") ?? 0
                continue
            }
            let repsPrefilled = b.planned[1] || marks?.bool("repsPrefilled") == true
            let r = Self.parseReps(b.reps)
            var w = Self.parseWeight(b.weight)
            let setsEntered = Double(b.sets.trimmingCharacters(in: .whitespaces)) ?? 0
            let sets = setsEntered != 0 ? setsEntered : Double(r.perSet?.count ?? w.perSet?.count ?? 0)
            if [b.sets, b.reps, b.weight].contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { any = true }
            if b.anyTyped { doneAreas.append(tg.area) }
            let id = tg.id
            let resultUnit = today.content.library[id ?? l.exercise.string("exerciseId")]?.resultUnit
            var result: Double? = nil
            if resultUnit != nil {
                result = w.weight > 0 ? w.weight : nil
                w = (0, nil)
            }
            let volume = resultUnit != nil ? 0 : Self.pairedVolume(r.perSet, r.reps, sets, w.perSet, w.weight)
            var effort: JSONValue = .null
            if let rp = r.perSet?.filter({ $0 > 0 }), rp.count >= 2, let f = rp.first, f > 0 {
                let drop = (f - rp.last!) / f
                let lv = drop >= 0.25 ? ("near_failure", "close to failure") : drop >= 0.1 ? ("moderate", "moderate effort") : ("submaximal", "well short of failure")
                effort = .object(JSONObject([("level", .string(lv.0)), ("label", .string(lv.1)), ("dropPct", .number(JS.round(drop * 100))),
                                             ("sets", .number(rp.count)), ("assumesConstantLoad", .bool(true))]))
            }
            if let rir = l.rir {
                var o = effort.object ?? JSONObject()
                o["rir"] = .number(rir)
                o["level"] = .string(rir <= 1 ? "near_failure" : rir <= 2 ? "moderate" : "submaximal")
                o["label"] = .string(rir >= 4 ? "4+ reps left" : "\(rir) rep\(rir == 1 ? "" : "s") left")
                o["source"] = .string("logged")
                effort = .object(o)
            }
            func nums(_ a: [Double]?) -> JSONValue { a.map { .array($0.map { .number($0) }) } ?? .null }
            var pairs: [(String, JSONValue)] = []
            if repsPrefilled { pairs.append(("repsPrefilled", .bool(true))) }
            if repsPrefilled, marks != nil ? marks!.bool("weightTyped") == true : !b.weight.isEmpty && !b.planned[2] { pairs.append(("weightTyped", .bool(true))) }
            if let st = b.setTypes, st.contains("d") || st.contains("f") { pairs.append(("setTypes", .string(st))) }
            pairs += [
                ("name", .string(name)), ("sets", .number(sets)), ("reps", .number(r.reps)), ("repsPerSet", nums(r.perSet)),
                ("effort", effort), ("weight", resultUnit != nil ? .null : .number(w.weight)), ("weightPerSet", nums(w.perSet)),
                ("area", .string(tg.area)), ("secondaryArea", .string(tg.secondary)), ("movement", .string(tg.movement)),
                ("volume", .number(volume)), ("primaryVolume", .number(tg.secondary.isEmpty ? volume : volume * split.primary)),
                ("secondaryVolume", .number(tg.secondary.isEmpty ? 0 : volume * split.secondary)),
                ("exerciseId", id.map(JSONValue.string) ?? .null), ("toFailure", .bool(false)), ("wasReintroSet", .bool(Self.usedComeback(l, w.weight))),
            ]
            if let u = resultUnit { pairs.append(("result", result.map { .number($0) } ?? .null)); pairs.append(("resultUnit", .string(u))) }
            exercises.append(.object(JSONObject(pairs)))
            total += volume
        }
        return (exercises, total, doneAreas, any)
    }

    static func hasDone(_ l: Lift) -> Bool { l.sets.contains { $0.done && !$0.warm } }
    /// Lifted at the lighter weight Train gave for coming back from a break (or less than last time),
    /// not back at the old one: the next session works out from it as a comeback set.
    static func usedComeback(_ l: Lift, _ kg: Double) -> Bool {
        // Asked for the old weight after a break and lifted less: that is a comeback set all the same.
        if l.asBeforeBreak { return kg > 0 && kg < (l.lastWeight.max() ?? 0) - 0.01 }
        guard l.comeback, kg > 0, let to = l.target else { return false }
        return kg <= l.units.liftKg(to) + 0.01 || kg < (l.lastWeight.max() ?? 0)
    }

    /// inferDoneTag: the kind of day the areas you entered make, when it is clearly not the planned one.
    public static func inferDoneTag(_ doneAreas: [String], planned: String?, candidates: [String], content: EngineContent) -> String? {
        let tta = content.planConstants["TAG_TO_AREAS"]
        func areas(_ t: String) -> [String]? { let a = tta[t].arr.map(\.text); return a.isEmpty ? nil : a }
        guard let planned, planned != "full_body", areas(planned) != nil else { return nil }
        let neutral: Set<String> = ["core", "forearms", "neck"]
        let ar = doneAreas.filter { !$0.isEmpty && !neutral.contains($0) }
        guard ar.count >= 2 else { return nil }
        func score(_ t: String) -> Double { Double(ar.filter { areas(t)!.contains($0) }.count) / Double(ar.count) }
        if score(planned) >= 0.5 { return nil }
        for t in candidates where t != planned && t != "full_body" && areas(t) != nil {
            if score(t) >= 0.75 { return t }
        }
        return nil
    }

    /// noteExerciseSwap: settings:exerciseSwaps counts a planned lift typed over with another.
    public static func noteSwap(from: String, to: String, swaps: JSONObject, nowMs: Double) -> JSONObject {
        let f = from.trimmingCharacters(in: .whitespaces), t = to.trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty, !t.isEmpty, Today.histKey(f) != Today.histKey(t) else { return swaps }
        var s = swaps
        let key = Today.histKey(f)
        let prior = s.object(key)
        let count = (prior != nil && Today.histKey(prior!.string("to") ?? "") == Today.histKey(t)) ? (prior!.number("count") ?? 0) + 1 : 1
        s[key] = .object(JSONObject([("from", .string(f)), ("to", .string(t)), ("count", .number(count)), ("at", .number(nowMs))]))
        return s
    }

    /// When this session was started, from logging:<date>. The record holds the day's latest start
    /// ("at", what Train reads) and each session's own ("am", "pm"), so a morning session left
    /// unsaved does not hand its start to the evening's. With "at" alone (older), either's.
    public static func startedAt(_ records: RecordBag, date: String, slot: String) -> Double? {
        guard let o = records.object("logging:\(date)") else { return nil }
        if let v = o.number(slot) { return v }
        return o["am"] == nil && o["pm"] == nil ? o.number("at") : nil
    }
    /// The first set ticked: this session's start, beside the other's.
    static func startWrite(_ records: RecordBag, date: String, slot: String, nowMs: Double) -> RecordWrite? {
        guard startedAt(records, date: date, slot: slot) == nil else { return nil }
        var o = records.object("logging:\(date)") ?? JSONObject()
        o["at"] = .number(nowMs); o[slot] = .number(nowMs)
        return ("logging:\(date)", .object(o))
    }
    /// Saved: this session's start goes, the other one's stays.
    static func startClear(_ records: RecordBag, date: String, slot: String) -> RecordWrite {
        let other = slot == "pm" ? "am" : "pm"
        guard let v = records.object("logging:\(date)")?.number(other) else { return ("logging:\(date)", nil) }
        return ("logging:\(date)", .object(JSONObject([("at", .number(v)), (other, .number(v))])))
    }

    /// Save: every record the web's Save writes for a lift session. `live`: the records as they are
    /// now, for the start written since the sheet opened. `moveWeek`: a session that turned out to be
    /// another day's kind may move the week.
    public func saveRecords(nowMs: Double, morningScore: Double? = nil, live: RecordBag? = nil, moveWeek: Bool = true) -> [(key: String, value: JSONValue?)] {
        let t = today.day.today, slot = today.slot
        let rec = today.records
        // A correction (Progress' Edit) leaves the day's live session alone, and writes the week's
        // block only over a plan of its own kind (never a new block, never another kind's).
        let editing = today.editKey != nil
        let clear: [RecordWrite] = editing ? [("logdraft:\(t):\(slot)", nil)] : [Self.startClear(live ?? rec, date: t, slot: slot), ("logdraft:\(t):\(slot)", nil)]
        let planBefore = rec.object("weekplan:\(t):\(slot)")
        var block = planBlock()
        var writes: [RecordWrite] = editing && today.block == nil ? [] : [("weekplan:\(t):\(slot)", .object(block))]
        let swapsToNote: [(String, String)] = lifts.compactMap { l in
            guard let p = l.planName, !p.isEmpty, !l.name.trimmingCharacters(in: .whitespaces).isEmpty,
                  p != l.name.trimmingCharacters(in: .whitespaces) else { return nil }
            return (p, l.name.trimmingCharacters(in: .whitespaces))
        }
        func swapWrites() -> [RecordWrite] {
            guard !swapsToNote.isEmpty else { return [] }
            var s = rec.object("settings:exerciseSwaps") ?? JSONObject()
            for (f, to) in swapsToNote { s = Self.noteSwap(from: f, to: to, swaps: s, nowMs: nowMs) }
            return [("settings:exerciseSwaps", .object(s))]
        }
        let ex = sessionExercises()
        guard ex.any else {
            return Self.withMirrors(writes, records: rec) + swapWrites() + clear
        }
        let d = today.details
        let logged = today.loggedKey.flatMap { rec.object($0) }
        var s = JSONObject([("date", .string(t)), ("slot", .string(slot)), ("type", .string("strength")),
                            ("timestamp", .number(logged?.number("timestamp") ?? nowMs)),
                            ("morningScore", morningScore.map { .number($0) } ?? .null), ("workoutTag", .string(d.string("workoutTag") ?? "")), ("focus", .string(d.string("plannedFocus") ?? ""))])
        if d.bool("deloadApplied") == true { s["deload"] = .bool(true) }
        // A coach's session keeps the coach's name, and answers that session in the summary.
        if let n = PersonalSync.name(d) { s["planName"] = .string(n) }
        if let id = d.string("planSessionId") { s["planSessionId"] = .string(id) }
        // applyLoggedSession puts a logged session's note back in the form, so a correction keeps it.
        s["notes"] = .string(logged?.string("notes") ?? "")
        s["exercises"] = .array(Self.keepSavedFields(ex.exercises, saved: logged?.objects("exercises") ?? []))
        s["totalVolume"] = .number(ex.total)
        if !editing, let st = Self.startedAt(live ?? rec, date: t, slot: slot) {
            let mins = JS.round((nowMs - st) / 60000)
            if mins >= 4 && mins <= 240 { s["durationMin"] = .number(mins) }
            s["startedAt"] = .number(st)
        }
        // Confirmed from the watch: the watch's times and heart rate, and the link is used up.
        var linkClear: [RecordWrite] = []
        if let w = watch {
            WatchMatch.stamp(&s, link: w, isNew: logged == nil)
            linkClear = [(WatchMatch.linkKey, nil)]
        }
        // A correction (a session already saved in this slot, as Progress' Edit opens) keeps the
        // saved session's own time, duration and morning score, and every field this sheet does
        // not write (the watch's heart rate and times).
        if let logged {
            for k in ["durationMin", "startedAt", "morningScore"] { if let v = logged[k], !v.isNull { s[k] = v } }
            if editing {
                // Its own morning score (none stays none) and its kind of day when the plan says
                // nothing; then the sheet's fields over the saved record, in its own order, its slot
                // as saved.
                s["morningScore"] = logged["morningScore"]
                for k in ["workoutTag", "focus"] where (s.string(k) ?? "").isEmpty { s[k] = logged[k] }
                s = Self.overSaved(s, logged)
            } else {
                for k in logged.keys where s[k] == nil { s[k] = logged[k] }
            }
        }
        let key = today.loggedKey ?? "training:\(t):\(JS.str(s.number("timestamp") ?? nowMs))"

        // reconcileLoggedSession: a session that turned out to be another kind of day.
        var swapped = false
        if !editing, moveWeek, let planned = d.string("workoutTag"), !planned.isEmpty {
            let horizon = Day.shift(t, 7)
            let loggedSlots = Set(rec.keys(prefix: "training:").compactMap { rec.object($0) }.filter { !isCardio($0) }.map { "\($0.string("date") ?? ""):\($0.string("slot") ?? "am")" })
            var upcoming: [(date: String, slot: String, raw: JSONObject, tag: String)] = []
            var dd = Day.shift(t, 1)
            while dd <= horizon {
                for sl in ["am", "pm"] where !loggedSlots.contains("\(dd):\(sl)") {
                    if let b = rec.object("weekplan:\(dd):\(sl)"), b.string("type") == "strength", let tag = b.object("details")?.string("workoutTag"), !tag.isEmpty {
                        upcoming.append((dd, sl, b, tag))
                    }
                }
                dd = Day.shift(dd, 1)
            }
            var cands: [String] = []
            for c in upcoming.map(\.tag) + ["upper", "lower", "push", "pull", "legs"] where !cands.contains(c) { cands.append(c) }
            if let done = Self.inferDoneTag(ex.doneAreas, planned: planned, candidates: cands, content: today.content) {
                swapped = true
                s["workoutTag"] = .string(done)
                var bd = block.object("details") ?? JSONObject()
                bd["workoutTag"] = .string(done)
                block["details"] = .object(bd)
                writes[0] = ("weekplan:\(t):\(slot)", .object(block))
                if let pb = planBefore, let target = upcoming.first(where: { $0.tag == done }) {
                    writes.append(("weekplan:\(target.date):\(target.slot)", .object(pb)))
                }
            }
        }
        writes = Self.withMirrors(writes, records: rec)
        writes.append((key, .object(s)))
        if !swapped { writes += swapWrites() }
        // The day's summary follows a correction only when it is this session's.
        if !editing || rec.object("sessionSummary:\(t)")?.number("timestamp") == s.number("timestamp") {
            writes.append(("sessionSummary:\(t)", .object(s)))
        }
        return writes + clear + linkClear
    }

    /// A correction: the sheet's fields written over the saved record, which keeps its own order
    /// and every field the sheet does not write; the slot stays as saved (none stays none).
    public static func overSaved(_ s: JSONObject, _ saved: JSONObject) -> JSONObject {
        var o = saved
        for m in s { o[m.key] = m.value }
        o["slot"] = saved["slot"]
        return o
    }

    /// A corrected lift keeps every field of its saved self the sheet does not write (by name).
    /// The fields the sheet owns, written or left out on purpose, are not put back.
    static let sheetOwned: Set<String> = ["repsPrefilled", "weightTyped", "setTypes", "result", "resultUnit", "repsPerSet", "weightPerSet", "effort"]
    static func keepSavedFields(_ exercises: [JSONValue], saved: [JSONObject]) -> [JSONValue] {
        guard !saved.isEmpty else { return exercises }
        return exercises.map { v in
            guard var o = v.object else { return v }
            let k = Today.histKey(o.string("name") ?? "")
            guard let old = saved.last(where: { Today.histKey($0.string("name") ?? "") == k }) else { return v }
            if let r = old["wasReintroSet"], !r.isNull { o["wasReintroSet"] = r }
            for f in old.keys where o[f] == nil && !sheetOwned.contains(f) { o[f] = old[f] }
            // Drop and failure sets kept while the sets are as saved (the boxes read back untouched).
            if o["setTypes"] == nil, let st = old["setTypes"], o["repsPerSet"] == old["repsPerSet"], o["weightPerSet"] == old["weightPerSet"], o["sets"] == old["sets"] { o["setTypes"] = st }
            return .object(o)
        }
    }

    /// logdraft:<date>:<slot>: the old app's rows (collectLogDraft: every lift's boxes as typed, a box
    /// the plan filled counting as empty), and beside them the sheet itself, ticked or not
    /// (draftSheet). logging:<date> goes with the first set ticked, not before.
    public func draftRecords(nowMs: Double, live: RecordBag? = nil) -> [(key: String, value: JSONValue?)] {
        let t = today.day.today
        var out: [(String, JSONValue?)] = []
        if today.editKey == nil, lifts.contains(where: { $0.sets.contains { $0.done } }),
           let w = Self.startWrite(live ?? today.records, date: t, slot: today.slot, nowMs: nowMs) { out.append(w) }
        let rows: [JSONValue] = lifts.indices.map { i in
            let b = boxes(i)
            func typed(_ v: String, _ p: Bool) -> JSONValue { .string(p ? "" : v) }
            return .object(JSONObject([("name", .string(lifts[i].name)), ("sets", typed(b.sets, b.planned[0])), ("reps", typed(b.reps, b.planned[1])),
                                       ("weight", typed(b.weight, b.planned[2])), ("fail", .bool(false)), ("rir", .string(lifts[i].rir.map(String.init) ?? ""))]))
        }
        out.append(("logdraft:\(t):\(today.slot)", .object(JSONObject([("rows", .array(rows)), ("runMin", .string("")), ("sheet", .object(draftSheet(nowMs: nowMs)))]))))
        return out
    }
}
