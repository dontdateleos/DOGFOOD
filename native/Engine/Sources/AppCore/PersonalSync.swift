import Foundation
import Engine
import StoreCore

/* Personal sync with an outside coach (the old app's DOGFOOD SYNC, brought back 2026-12-20 on the
   owner's word): a coach holding a coach key sends a plan to your account (submit_plan, the
   `plans` table), the app checks it, shows it as a proposal, and only Accept writes the week; a
   summary goes out to the `exports` table (buildExport: sessions and daily numbers), which the
   coach reads with a read key (read_export). This is the part that needs no network: checking a
   plan, laying it on the calendar, the blocks Accept writes, the summary. The app's SyncClient
   does the requests; Coach.swift has the keys, the change proposals and the export rule.

   The sync bookkeeping is device state, not records (the old app kept it in sync:* keys, which
   the import drops): `State` here, kept by the app in UserDefaults (pm.sync.state). */
public enum PersonalSync {
    public struct State: Codable, Equatable {
        public var enabled = false
        public var acceptedId: String?
        public var acceptedUpdatedAt: String?
        public var acceptedRevision: Double?
        public var lastSeenUpdatedAt: String?
        public var rejectedUpdatedAt: String?
        public var proposal = "none"
        public var lastExportAt: Double?
        /// The plan waiting for Accept, and the one accepted last (JSON text).
        public var pending: String?
        public var accepted: String?
        /// Not now on Train's card: the pending plan (by updated_at) it was said to.
        public var snoozedUpdatedAt: String?
        /// A key that can read the summary exists (the last list of keys said so).
        public var readKey: Bool?
        /// The last summary sent, without its time (CoachSync.fingerprint): the same one isn't sent again.
        public var lastExportPrint: String?
        /// The coach's change proposals waiting (the rows as JSON text).
        public var changes: String?
        /// The plan accepted, and the one turned down, by what they hold (print): a revision whose time was
        /// written wrong is still seen as new, and the same plan sent again is not.
        public var acceptedPrint: String?
        public var rejectedPrint: String?
        /// Why the coach's newest plan can't be used (nil: it can), for Train's card and the summary.
        public var refused: String?
        public init() {}

        enum K: String, CodingKey {
            case enabled, acceptedId, acceptedUpdatedAt, acceptedRevision, lastSeenUpdatedAt, rejectedUpdatedAt, proposal, lastExportAt
            case pending, accepted, snoozedUpdatedAt, readKey, lastExportPrint, changes
            case acceptedPrint, rejectedPrint, refused
        }
        /// Every field may be missing (a state saved by an older build reads as far as it goes).
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? false
            acceptedId = try? c.decodeIfPresent(String.self, forKey: .acceptedId)
            acceptedUpdatedAt = try? c.decodeIfPresent(String.self, forKey: .acceptedUpdatedAt)
            acceptedRevision = try? c.decodeIfPresent(Double.self, forKey: .acceptedRevision)
            lastSeenUpdatedAt = try? c.decodeIfPresent(String.self, forKey: .lastSeenUpdatedAt)
            rejectedUpdatedAt = try? c.decodeIfPresent(String.self, forKey: .rejectedUpdatedAt)
            proposal = (try? c.decodeIfPresent(String.self, forKey: .proposal)) ?? "none"
            lastExportAt = try? c.decodeIfPresent(Double.self, forKey: .lastExportAt)
            pending = try? c.decodeIfPresent(String.self, forKey: .pending)
            accepted = try? c.decodeIfPresent(String.self, forKey: .accepted)
            snoozedUpdatedAt = try? c.decodeIfPresent(String.self, forKey: .snoozedUpdatedAt)
            readKey = try? c.decodeIfPresent(Bool.self, forKey: .readKey)
            lastExportPrint = try? c.decodeIfPresent(String.self, forKey: .lastExportPrint)
            changes = try? c.decodeIfPresent(String.self, forKey: .changes)
            acceptedPrint = try? c.decodeIfPresent(String.self, forKey: .acceptedPrint)
            rejectedPrint = try? c.decodeIfPresent(String.self, forKey: .rejectedPrint)
            refused = try? c.decodeIfPresent(String.self, forKey: .refused)
        }

        /// The plan waiting for Accept.
        public var pendingPlan: JSONObject? { pending.flatMap { try? JSONParser.parse($0).object } }
        public var acceptedPlan: JSONObject? { accepted.flatMap { try? JSONParser.parse($0).object } }
        /// The change proposals waiting (rows from the proposals table).
        public var pendingChanges: [JSONObject] { changes.flatMap { try? JSONParser.parse($0).array?.compactMap(\.object) } ?? [] }

        /// Accept: the plan becomes the accepted one (its writes come from accept()).
        public mutating func markAccepted(_ plan: JSONObject) {
            accepted = JSONWriter.compact(.object(plan)); pending = nil; proposal = "accepted"; snoozedUpdatedAt = nil
            acceptedPrint = PersonalSync.print(plan)
            acceptedId = plan.string("id"); acceptedUpdatedAt = plan.string("updated_at"); acceptedRevision = plan.number("revision")
        }
        /// Turn down: this plan (by updated_at) isn't offered again; a newer one from the coach is.
        public mutating func markRejected(_ plan: JSONObject) {
            rejectedPrint = PersonalSync.print(plan)
            rejectedUpdatedAt = plan.string("updated_at"); pending = nil; proposal = "rejected"; snoozedUpdatedAt = nil
        }
        /// Not now: the card on Train goes until the coach sends something newer; the Coach page keeps it.
        public mutating func snooze() { snoozedUpdatedAt = pendingPlan?.string("updated_at") }
        /// Whether Train shows the card for the pending plan.
        public var planCardShown: Bool {
            guard let p = pendingPlan else { return false }
            return snoozedUpdatedAt == nil || snoozedUpdatedAt != p.string("updated_at")
        }
        /// A change proposal answered (accepted or turned down) leaves the waiting list.
        public mutating func dropChange(_ id: String) {
            let rest = pendingChanges.filter { $0.string("id") != id }
            changes = JSONWriter.compact(.array(rest.map { .object($0) }))
        }
    }

    static let uuid = try! NSRegularExpression(pattern: "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", options: [.caseInsensitive])
    static func isUUID(_ s: String?) -> Bool {
        guard let s else { return false }
        return uuid.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    /// validate(plan): nil when the plan can be used, else why not.
    public static func validate(_ p: JSONValue) -> String? {
        guard let o = p.object else { return "not a plan" }
        if o.number("schema_version") != 1 { return "schema_version is \(o["schema_version"].map { JSONWriter.compact($0) } ?? "undefined"), this app reads 1" }
        if !isUUID(o.string("id")) { return "plan id is not a UUID" }
        guard let u = o.string("updated_at"), parseISO(u) != nil else { return "updated_at is missing" }
        // Dates are bare calendar dates, as the plan's schema writes them; a timestamp or any other
        // shape is refused here rather than placed on no day or on the wrong one.
        if !isBareDate(o["start_date"]) { return "start_date is not a date (YYYY-MM-DD)" }
        if let bad = longText(o, ["title", "goal", "change_note"]) { return bad }
        let block = o.object("block")
        let span: ClosedRange<Double> = 1...Double(maxWeeks)
        if let bad = longText(block, ["name"]) { return bad }
        if let bad = outside(block, "length_weeks", span, "the block") { return bad }
        guard let weeks = block?.objects("weeks"), !weeks.isEmpty else { return "the block has no weeks" }
        if weeks.count > maxWeeks { return "the block has more than \(maxWeeks) weeks" }
        for (wi, w) in weeks.enumerated() {
            if let bad = outside(w, "week_number", span, "week \(wi + 1)") { return bad }
            if let bad = longText(w, ["theme"]) { return bad }
            guard let ss = w["sessions"]?.array else { return "week \(wi + 1) has no sessions list" }
            for sv in ss {
                guard let s = sv.object, isUUID(s.string("id")) else { return "a session in week \(wi + 1) has no UUID" }
                if let bad = longText(s, ["name", "notes", "tag", "focus", "run_type"]) { return bad }
                let name = String((s.string("name") ?? "").prefix(60))
                if !isBareDate(s["scheduled_date"]) { return "\"\(name)\" has a scheduled_date that is not a date (YYYY-MM-DD)" }
                if let wd = s["weekday"], !wd.isNull, !ProgramSetup.weekdays.contains(wd.string ?? "") { return "\"\(name)\" has a weekday that is not Mon to Sun" }
                let kind = s.string("kind") ?? ""
                guard ["training", "mobility", "run"].contains(kind) else { continue }
                if kind == "training" {
                    guard let ex = s["exercises"]?.array else { return "\"\(name)\" has no exercises list" }
                    for e in ex where e.object?.string("name") == nil || !isUUID(e.object?.string("id")) {
                        return "an exercise in \"\(name)\" is missing its name or UUID"
                    }
                    for e in ex { if let bad = exerciseLimits(e.object, in: name) { return bad } }
                }
                if kind == "mobility" {
                    let ph = s.object("phases")
                    if ph?.object("access") == nil || ph?.object("load") == nil || ph?.object("integrate") == nil {
                        return "\"\(name)\" needs access, load and integrate phases"
                    }
                    for k in ["access", "load", "integrate"] {
                        if let bad = longText(ph?.object(k), ["notes"]) { return bad }
                        for e in ph?.object(k)?["exercises"]?.array ?? [] { if let bad = exerciseLimits(e.object, in: name) { return bad } }
                    }
                }
                if kind == "run" {
                    if let bad = outside(s, "distance_km", 0...1000, "\"\(name)\"") { return bad }
                    if let bad = outside(s, "duration_min", 0...1440, "\"\(name)\"") { return bad }
                }
            }
        }
        return nil
    }

    /// The limits a plan is held to. The schema (Sync/Schemas/plan.schema.json) only gives the low ends; the
    /// high ends are here so that a number no session has (1e30 sets) is refused, not laid on the week.
    public static let maxWeeks = 104
    /// The longest text a coach's title, name or note may be, in characters.
    public static let maxText = 2000
    /// The largest plan, as text, the app reads (bytes).
    public static let maxPlanBytes = 1_000_000

    /// Why a number field is refused: present, and not a number inside `range` (nil: fine, or not there).
    static func outside(_ o: JSONObject?, _ k: String, _ range: ClosedRange<Double>, _ whose: String) -> String? {
        guard let v = o?[k], !v.isNull else { return nil }
        if let n = v.lenientNumber, range.contains(n) { return nil }
        return "\(whose) has \(k) outside \(JS.str(range.lowerBound)) to \(JS.str(range.upperBound))"
    }

    /// Why a text field is refused: longer than maxText.
    static func longText(_ o: JSONObject?, _ keys: [String]) -> String? {
        for k in keys { if case .string(let t)? = o?[k], t.count > maxText { return "\(k) is longer than \(maxText) characters" } }
        return nil
    }

    /// A planned exercise's numbers and texts: sets 1 to 20, reps and seconds up to an hour, effort 0 to 10,
    /// a load up to 2000.
    static func exerciseLimits(_ e: JSONObject?, in session: String) -> String? {
        guard let e else { return nil }
        if let bad = longText(e, ["name", "notes", "slug", "tempo", "group"]) { return bad }
        let whose = "\"\(String((e.string("name") ?? "an exercise").prefix(60)))\" in \"\(session)\""
        let r = e.object("reps"), hour: ClosedRange<Double> = 0...3600, effort: ClosedRange<Double> = 0...10
        let checks: [(JSONObject?, String, ClosedRange<Double>)] = [
            (e, "sets", 1...20), (r, "min", hour), (r, "max", hour), (r, "target", hour), (e, "duration_seconds", hour),
            (e, "rest_seconds", hour), (e, "rpe", effort), (e, "rir", effort), (e.object("load"), "value", 0...2000)]
        for c in checks { if let bad = outside(c.0, c.1, c.2, whose) { return bad } }
        return nil
    }

    /// Missing or null, or a real date written YYYY-MM-DD.
    static func isBareDate(_ v: JSONValue?) -> Bool {
        guard let v, !v.isNull else { return true }
        guard case .string(let s) = v else { return false }
        return Day.isValid(s)
    }

    static func parseISO(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withFullDate]
        return f.date(from: s)
    }

    public struct Placed: Equatable { public var session: JSONObject; public var date: String; public var week: Int }

    /// flatten(plan): every session with its calendar date.
    public static func flatten(_ p: JSONObject, today: String) -> [Placed] {
        let start = Day.weekStart(p.string("start_date") ?? today)
        var out: [Placed] = []
        for w in p.object("block")?.objects("weeks") ?? [] {
            // A plan kept before the limits were checked may hold any number: keep the week inside the two years.
            let wn = Whole.int(w.number("week_number") ?? 1, 1...maxWeeks)
            for s in w.objects("sessions") ?? [] {
                var date = s.string("scheduled_date")
                if date == nil {
                    var wd = ProgramSetup.weekdays.firstIndex(of: s.string("weekday") ?? "") ?? 0
                    if wd < 0 { wd = 0 }
                    date = Day.shift(start, (wn - 1) * 7 + wd)
                }
                out.append(Placed(session: s, date: date!, week: wn))
            }
        }
        return out
    }

    static func kg(_ l: JSONObject?) -> Double? {
        // Bodyweight with a figure is that much added to it.
        guard let l, let v = l.number("value"), l.string("type") == "weight" || (l.string("type") == "bodyweight" && v > 0) else { return nil }
        return l.string("unit") == "lb" ? JS.round(v * 0.45359237 * 2) / 2 : v
    }

    /// toBlock(session): the app's own weekplan block for a plan session (nil for kinds it does not apply).
    public static func toBlock(_ s: JSONObject, content: EngineContent) -> JSONValue? {
        switch s.string("kind") {
        case "training":
            var groups: [String: Int] = [:]
            var ex: [JSONObject] = (s.objects("exercises") ?? []).map { e in
                let name = e.string("name") ?? ""
                var id: String? = nil
                if let slug = e.string("slug"), content.library[slug] != nil { id = slug }
                else if let g = content.guess(name)?.exerciseId, content.library[g] != nil { id = g }
                let L = id.flatMap { content.library[$0] }
                let r = e.object("reps")
                var o = JSONObject()
                o.setString("name", name)
                o.setString("area", L?.area ?? ""); o.setString("secondaryArea", L?.secondaryArea ?? ""); o.setString("movement", L?.movement ?? "")
                if let id { o.setString("exerciseId", id) }
                o.setNumber("sets", e.number("sets") ?? 3)
                if let lo = r?.number("min") ?? r?.number("target") { o.setNumber("repLow", lo) }
                if let hi = r?.number("max") ?? r?.number("target") { o.setNumber("repHigh", hi) }
                // A hold: its seconds where the reps go, as the app's own timed lifts have them.
                if r == nil, let h = e.number("duration_seconds"), h > 0 { o.setNumber("repLow", h); o.setNumber("repHigh", h); o.setBool("timedHold", true) }
                o.setString("planExerciseId", e.string("id")); o["planLibraryId"] = e["exercise_id"]
                if let w = kg(e.object("load")) { o.setNumber("coachKg", w) }
                if let x = e.number("rpe") { o.setNumber("coachRpe", x) }
                if let x = e.number("rir") { o.setNumber("coachRir", x) }
                if let x = e.number("rest_seconds") { o.setNumber("restSec", x) }
                if let x = e.string("tempo"), !x.isEmpty { o.setString("tempo", x) }
                if let x = e.string("notes"), !x.isEmpty { o.setString("coachNote", x) }
                if e.bool("drop_set") == true { o.setBool("dropSet", true) }
                if let g = e.string("group"), !g.isEmpty { o.setString("supersetGroup", "plan-" + g); groups[g, default: 0] += 1 }
                return o
            }
            for i in ex.indices { if let g = ex[i].string("supersetGroup"), (groups[String(g.dropFirst(5))] ?? 0) < 2 { ex[i]["supersetGroup"] = nil } }
            let d = JSONObject([("exercises", .array(ex.map { .object($0) })), ("workoutTag", .string(tag(s))),
                                ("plannedFocus", .string(s.string("focus") ?? "")), ("notes", .string(s.string("notes") ?? "")),
                                ("planSessionId", s["id"] ?? .null), ("planName", s["name"] ?? .null)])
            return .object(JSONObject([("type", .string("strength")), ("details", .object(d))]))
        case "mobility":
            var st: [JSONValue] = []
            for ph in ["access", "load", "integrate"] {
                for e in s.object("phases")?.object(ph)?.objects("exercises") ?? [] {
                    var o = JSONObject([("name", e["name"] ?? .string("")), ("area", .string("")), ("sets", .number(e.number("sets") ?? 2)),
                                        ("category", .string(ph)), ("planExerciseId", e["id"] ?? .null), ("planLibraryId", e["exercise_id"] ?? .null)])
                    if let h = e.number("duration_seconds"), h > 0 { o["holdSeconds"] = .number(h); o["reps"] = .null }
                    else { o["holdSeconds"] = .null; let r = e.object("reps"); o["reps"] = .number(r?.number("target") ?? r?.number("max") ?? r?.number("min") ?? 8) }
                    st.append(.object(o))
                }
            }
            let d = JSONObject([("stretches", .array(st)), ("planSessionId", s["id"] ?? .null), ("planName", s["name"] ?? .null), ("notes", .string(s.string("notes") ?? ""))])
            return .object(JSONObject([("type", .string("mobility")), ("details", .object(d))]))
        case "run":
            let d = JSONObject([("runType", .string(s.string("run_type") ?? "easy")), ("distanceKm", s.number("distance_km").map { .number($0) } ?? .null),
                                ("durationMin", s.number("duration_min").map { .number($0) } ?? .null), ("planSessionId", s["id"] ?? .null),
                                ("planName", s["name"] ?? .null), ("notes", .string(s.string("notes") ?? ""))])
            return .object(JSONObject([("type", .string("run")), ("details", .object(d))]))
        default: return nil
        }
    }

    /// A short readable list of what the plan holds (the diff sheet's "New plan" lines).
    public static func summary(_ p: JSONObject, today: String) -> [String] {
        let rows = flatten(p, today: today)
        var out = ["\(p.string("title") ?? "Untitled"): \(p.object("block")?.number("length_weeks").map { JS.str($0) } ?? "?") weeks, \(rows.count) sessions"]
        for r in rows.prefix(30) { out.append("Week \(r.week) \u{00B7} \(r.date) \u{00B7} \(r.session.string("name") ?? "Session")") }
        return out
    }

    /// buildExport: the summary the coach reads (schema 1): completed sessions of the last 90
    /// days, readiness, sleep, bodyweight, nutrition, the targets and injuries.
    public static func buildExport(state: State, day: AppDay, records: RecordBag, content: EngineContent, nowISO: String) -> JSONValue {
        let t = day.today, since = Day.shift(t, -90)
        var sessions: [JSONValue] = []
        // exercise_library: each exercise once, by the id the sessions use (the export schema asks for it).
        var lib: [String: JSONObject] = [:], libOrder: [String] = []
        func libEntry(_ name: String) -> (id: String, slug: String?) {
            let id = stableId("exercise:" + name.lowercased())
            var slug: String? = nil
            if let g = content.guess(name)?.exerciseId, content.library[g] != nil { slug = g }
            if lib[id] == nil {
                let L = slug.flatMap { content.library[$0] }
                var e = JSONObject([("id", .string(id)), ("name", .string(name))])
                if let slug { e["slug"] = .string(slug) }
                if let a = L?.area { e["area"] = .string(a) }
                if let a = L?.secondaryArea { e["secondary_area"] = .string(a) }
                if let m = L?.movement { e["movement"] = .string(m) }
                if let q = L?.equipment.first { e["equipment"] = .string(q) }
                lib[id] = e; libOrder.append(id)
            }
            return (id, slug)
        }
        for k in records.keys(prefix: "training:") {
            let parts = k.split(separator: ":")
            guard parts.count >= 3, String(parts[1]) >= since, let s = records.object(k) else { continue }
            let date = String(parts[1])
            let type = s.string("type") ?? ""
            let kind = type == "run" ? "run" : type == "strength" ? "training" : (type.contains("mob") || type.contains("stretch") ? "mobility" : nil)
            guard let kind else { continue }
            let tag = s.string("workoutTag") ?? ""
            var o = JSONObject([("id", .string(stableId("session:" + k))), ("plan_session_id", s.string("planSessionId").map { .string($0) } ?? .null), ("date", .string(date)), ("kind", .string(kind)),
                                ("name", .string(!tag.isEmpty ? tag.prefix(1).uppercased() + tag.dropFirst() : kind == "run" ? "Run" : kind == "mobility" ? "Mobility" : "Session"))])
            if let sl = s.string("slot"), sl == "am" || sl == "pm" { o["slot"] = .string(sl) }
            if !tag.isEmpty { o["tag"] = .string(tag) }
            if let m = s.number("durationMin"), m > 0 { o["duration_min"] = .number(m) }
            if let m = s.number("morningScore"), m.isFinite { o["charge_at_start"] = .number(JS.round(m)) }
            if let n = s.string("notes"), !n.isEmpty { o["notes"] = .string(n) }
            if let ts = s.number("timestamp"), ts > 0 {
                o["completed_at"] = .string(isoLocal(ts, day.timeZone))
                if let st = s.number("startedAt"), st > 0 { o["started_at"] = .string(isoLocal(st, day.timeZone)) }
            }
            if kind == "mobility", let st = s.objects("stretches") {
                o["stretches"] = .array(st.map { x in
                    .object(JSONObject([("name", x["name"] ?? .string("")), ("category", x["category"] ?? .null), ("sets", x["sets"] ?? .null),
                                        ("hold_seconds", x["holdSeconds"] ?? .null), ("reps", x["reps"] ?? .null)]))
                })
            }
            if kind == "run" {
                if let r = s.string("runType") { o["run_type"] = .string(r) }
                if let d = s.number("distanceKm") { o["distance_km"] = .number(d) }
            }
            if kind == "training" {
                o["exercises"] = .array((s.objects("exercises") ?? []).enumerated().map { i, x in
                    let reps = x.numbers("repsPerSet") ?? []
                    let ws = x.numbers("weightPerSet")
                    let sets: [JSONValue] = reps.enumerated().map { q, r in
                        let w = ws.flatMap { q < $0.count ? $0[q] : nil } ?? x.number("weight")
                        return .object(JSONObject([("id", .string(stableId("set:\(k):\(i):\(q)"))), ("set_number", .number(q + 1)),
                                                   ("reps", r == 0 ? .null : .number(r)), ("completed", .bool(true)),
                                                   ("load", (w ?? 0) > 0 ? .object(JSONObject([("type", .string("weight")), ("value", .number(w!)), ("unit", .string("kg"))]))
                                                                        : .object(JSONObject([("type", .string("bodyweight"))])))]))
                    }
                    let le = libEntry(x.string("name") ?? "")
                    var ce = JSONObject([("id", .string(stableId("ex:\(k):\(i)"))), ("exercise_id", .string(le.id)),
                                         ("name", x["name"] ?? .string("")), ("sets", .array(sets))])
                    if let slug = le.slug { ce["slug"] = .string(slug) }
                    return .object(ce)
                })
            }
            sessions.append(.object(o))
        }
        var sleep: [JSONValue] = [], bw: [JSONValue] = [], nut: [JSONValue] = [], fuelLog: [JSONValue] = []
        for i in stride(from: 44, through: 0, by: -1) {
            let d = Day.shift(t, -i)
            if let e = records.object("entry:\(d)"), let h = e.number("durationHrs"), h > 0 {
                sleep.append(.object(JSONObject([("date", .string(d)), ("duration_min", .number(JS.round(h * 60))), ("source", .string("manual"))])))
            }
            if let b = records.object("bodymetrics:\(d)"), let w = b.number("weight"), w > 0 {
                bw.append(.object(JSONObject([("date", .string(d)), ("kg", .number(w)), ("source", .string("manual"))])))
            }
            if let f = records.object("fuel:\(d)") {
                let meals = f.objects("meals") ?? []
                let water = f.number("water") ?? 0
                if !meals.isEmpty || water > 0 {
                    let ms: [JSONValue] = meals.map { m in
                        .object(JSONObject([("name", .string(m.string("n") ?? m.string("name") ?? "")), ("calories", .number(m.number("cal") ?? 0)),
                                            ("protein_g", m.number("p").map { .number($0) } ?? .null)]))
                    }
                    fuelLog.append(.object(JSONObject([("date", .string(d)), ("meals", .array(ms)), ("water_ml", .number(water))])))
                }
                // What counts that day (Apple Health's food and meals logged here, never one twice).
                let e = Pillars.effective(f, date: d, timeZone: day.timeZone)
                if e.cal > 0 {
                    var n = JSONObject([("date", .string(d)), ("calories", .number(JS.round(e.cal)))])
                    if e.hasProtein { n["protein_g"] = .number(JS.round(e.protein)) }
                    nut.append(.object(n))
                }
            }
        }
        let r = Readings(day: day, records: records, content: content)
        var readiness: [JSONValue] = []
        if r.sr.available {
            for d in r.sr.shownSeries.keys.sorted().suffix(60) {
                readiness.append(.object(JSONObject([("date", .string(d)), ("charge", .number(JS.round(r.sr.shownSeries[d]!)))])))
            }
        }
        let goalDates = records.keys(prefix: "goals:").sorted()
        var targets = JSONObject([("fuel", records["settings:fuelTarget"] ?? .object(JSONObject())), ("training_setup", records["settings:trainingSetup"] ?? .object(JSONObject())),
                                  ("block_config", records["settings:blockConfig"] ?? .object(JSONObject())), ("sports", records["settings:sports"] ?? .null),
                                  ("block_type_override", records["settings:blockTypeOverride"] ?? .null)])
        if let g = goalDates.last, let gg = records.object(g) {
            targets["goals"] = .object(JSONObject([("date", .string(gg.string("date") ?? String(g.dropFirst(6)))), ("list", gg["list"] ?? .array([]))]))
        }
        let injuries: [JSONValue] = records.keys(prefix: "injury:").compactMap { records.object($0) }.filter { $0.string("part") != nil }.map { ij in
            .object(JSONObject([("id", ij["id"] ?? .null), ("part", ij["part"]!), ("type", ij["type"] ?? .null), ("date", ij["date"] ?? .null),
                                ("severity", ij["initialSeverity"] ?? .null), ("movement", ij["movement"] ?? .null),
                                ("irritability", ij["irritability"] ?? .null), ("resolved", .bool(ij.bool("resolved") ?? false))]))
        }
        let ps = state.pending != nil ? "proposed" : state.proposal
        return .object(JSONObject([
            ("schema_version", .number(1)), ("exported_at", .string(nowISO)), ("source", .string("app")),
            ("plan_sync", .object(JSONObject([("active_plan_id", state.acceptedId.map { .string($0) } ?? .null),
                                              ("accepted_updated_at", state.acceptedUpdatedAt.map { .string($0) } ?? .null),
                                              ("accepted_revision", state.acceptedRevision.map { .number($0) } ?? .null),
                                              ("last_seen_plan_updated_at", state.lastSeenUpdatedAt.map { .string($0) } ?? .null),
                                              ("rejected_updated_at", state.rejectedUpdatedAt.map { .string($0) } ?? .null),
                                              ("proposal_status", .string(ps)), ("refused_because", state.refused.map { .string($0) } ?? .null)]))),
            ("exercise_library", .array(libOrder.compactMap { lib[$0].map { .object($0) } })),
            ("completed_sessions", .array(sessions)), ("readiness_note", .string(readinessNote)), ("readiness", .array(readiness)), ("sleep", .array(sleep)),
            ("bodyweight", .array(bw)), ("nutrition", .array(nut)), ("fuel_log", .array(fuelLog)), ("targets", .object(targets)), ("injuries", .array(injuries)),
            ("muscles", MusclesScreen(day: day, records: records, content: content).export),
            ("plan_vs_done", PlanReview.export(day: day, records: records, content: content)),
        ]))
    }

    static let readinessNote = "charge is the score the app shows each morning (0 to 100): where that morning's reading ranks against your own history, so 80 means better than about 80% of your own days."

    /// "2026-06-17T07:30:00+10:00": a time in the phone's zone, with its offset.
    static func isoLocal(_ ms: Double, _ tz: TimeZone) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = tz
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: Date(timeIntervalSince1970: ms / 1000))
    }

    /// detId: a stable UUID from text (v5 style, from a SHA-1 of "dogfood-sync:" + the text), so
    /// the same session keeps the same id in every export.
    public static func stableId(_ s: String) -> String {
        var h = Array(SHA1.hash(Array(("dogfood-sync:" + s).utf8)).prefix(16))
        h[6] = (h[6] & 0x0f) | 0x50; h[8] = (h[8] & 0x3f) | 0x80
        let x = h.map { String(format: "%02x", $0) }.joined()
        let c = Array(x)
        return String(c[0..<8]) + "-" + String(c[8..<12]) + "-" + String(c[12..<16]) + "-" + String(c[16..<20]) + "-" + String(c[20...])
    }

    /// A plan check as the old app does it on reading a plan: what to keep as pending, or why not.
    /// `known`: the plan last accepted on any of your phones (acceptedKey), which is not offered twice.
    public static func check(_ text: String, state: inout State, known: String? = nil) -> String? {
        if text.utf8.count > maxPlanBytes { return refuse("The plan from your coach is too large to read. Nothing changed.", &state) }
        guard let v = try? JSONParser.parse(text), let plan = v.object else { return refuse("The plan from your coach is not valid JSON \u{2014} nothing changed", &state) }
        if plan["_example"] != nil { return "The plan from your coach is the example file \u{2014} ignored" }
        if let bad = validate(v) { return refuse("The plan from your coach was not used: " + bad, &state) }
        state.refused = nil
        let upd = plan.string("updated_at")!, mark = print(plan)
        state.lastSeenUpdatedAt = upd
        if plan.string("status") == "rejected" { return nil }
        // What it holds decides, not its time: a coach's clock is often wrong, and a revision
        // stamped earlier than the plan it changes was dropped without a word (2026-12-26).
        if state.acceptedId == plan.string("id"), mark == state.acceptedPrint ?? state.acceptedPlan.map(print) {
            if state.pending != nil { state.pending = nil; state.proposal = "accepted"; state.snoozedUpdatedAt = nil }
            return nil
        }
        if known == mark { state.markAccepted(plan); return nil }
        if state.rejectedUpdatedAt == upd, state.rejectedPrint == nil || state.rejectedPrint == mark { return nil }
        if let was = state.pendingPlan, print(was) != mark { state.snoozedUpdatedAt = nil }
        state.pending = text; state.proposal = "proposed"
        return nil
    }
    /// settings:coachPlan: the plan accepted, by what it holds, kept with your records so your other phone knows.
    public static let acceptedKey = "settings:coachPlan"
    public static func acceptedWrite(_ plan: JSONObject) -> RecordWrite {
        (key: acceptedKey, value: .object(JSONObject([("id", plan["id"] ?? .null), ("print", .string(print(plan)))])))
    }
    /// The same, for the app: how the accepted plan is known when it is sent again.
    public static func mark(_ plan: JSONObject) -> String { print(plan) }
    static func refuse(_ why: String, _ state: inout State) -> String { state.refused = why; return why }

    /// What a plan holds, without when it was written or what was said about it.
    static func print(_ plan: JSONObject) -> String {
        var p = plan
        for k in ["updated_at", "revision", "status", "change_note", "source"] { p[k] = nil }
        return SHA1.hash(Array(sorted(.object(p)).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    /// Text that is the same whatever order the fields came in.
    static func sorted(_ v: JSONValue) -> String {
        if let o = v.object { return "{" + o.keys.sorted().map { "\($0):" + sorted(o[$0] ?? .null) }.joined(separator: ",") + "}" }
        if let a = v.array { return "[" + a.map(sorted).joined(separator: ",") + "]" }
        return JSONWriter.compact(v)
    }
}

/// SHA-1, for the stable ids (no CryptoKit on Linux).
enum SHA1 {
    static func hash(_ message: [UInt8]) -> [UInt8] {
        var h0: UInt32 = 0x67452301, h1: UInt32 = 0xEFCDAB89, h2: UInt32 = 0x98BADCFE, h3: UInt32 = 0x10325476, h4: UInt32 = 0xC3D2E1F0
        var m = message
        let ml = UInt64(message.count) * 8
        m.append(0x80)
        while m.count % 64 != 56 { m.append(0) }
        for i in (0..<8).reversed() { m.append(UInt8((ml >> (UInt64(i) * 8)) & 0xff)) }
        for chunk in stride(from: 0, to: m.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 80)
            for i in 0..<16 {
                let b = chunk + i * 4
                w[i] = UInt32(m[b]) << 24 | UInt32(m[b + 1]) << 16 | UInt32(m[b + 2]) << 8 | UInt32(m[b + 3])
            }
            for i in 16..<80 { let x = w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16]; w[i] = (x << 1) | (x >> 31) }
            var a = h0, b = h1, c = h2, d = h3, e = h4
            for i in 0..<80 {
                let (f, k): (UInt32, UInt32) = i < 20 ? ((b & c) | (~b & d), 0x5A827999) : i < 40 ? (b ^ c ^ d, 0x6ED9EBA1)
                    : i < 60 ? ((b & c) | (b & d) | (c & d), 0x8F1BBCDC) : (b ^ c ^ d, 0xCA62C1D6)
                let temp = ((a << 5) | (a >> 27)) &+ f &+ e &+ k &+ w[i]
                e = d; d = c; c = (b << 30) | (b >> 2); b = a; a = temp
            }
            h0 = h0 &+ a; h1 = h1 &+ b; h2 = h2 &+ c; h3 = h3 &+ d; h4 = h4 &+ e
        }
        return [h0, h1, h2, h3, h4].flatMap { v in (0..<4).reversed().map { UInt8((v >> (UInt32($0) * 8)) & 0xff) } }
    }
}
