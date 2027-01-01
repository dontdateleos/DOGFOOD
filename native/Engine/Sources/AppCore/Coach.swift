import Foundation
import Engine
import StoreCore

/* Settings › Phone and watch › Coach: the coach key, the summary sent to it, and what it sends back (a plan, or a
   change proposal), as the old app's DOGFOOD SYNC did them (index.html: makeKey, loadTokens,
   revoke, buildChange, queueExport). Pure: the app's SyncClient makes the requests.

   Server side (Sync/supabase.sql, supabase-2.sql): a key is made by create_agent_token(p_scope,
   p_label) with the account signed in; only its hash is stored, so the raw key is shown once.
   Scope "read" reads the summary and sends plans; "write" sends plans only. */
public enum CoachKey {
    public enum Scope: String, CaseIterable, Equatable {
        case read, write
        /// The choice on the Coach page.
        public var choice: String { self == .read ? "Read my data and send plans" : "Send plans only" }
        /// The label stored with the key (the old app's).
        public var label: String { self == .read ? "coach (plans + data)" : "coach (plans)" }
        /// A key's row on the page.
        public var title: String { self == .read ? "Reads your summary, sends plans" : "Sends plans only" }
    }

    public struct Key: Equatable, Identifiable {
        public var id: String
        public var scope: Scope
        public var label: String?
        public var createdAt: String?
        public var lastUsedAt: String?
        public var revoked: Bool
        public init?(_ o: JSONObject) {
            guard let id = o.string("id"), !id.isEmpty else { return nil }
            self.id = id
            scope = o.string("scope") == "read" ? .read : .write
            label = o.string("label"); createdAt = o.string("created_at"); lastUsedAt = o.string("last_used_at")
            revoked = o.bool("revoked") ?? false
        }
    }

    /// The rows the agent_tokens table gives (newest first), revoked ones left out.
    public static func keys(_ v: JSONValue?) -> [Key] {
        (v?.array ?? []).compactMap { $0.object.flatMap(Key.init) }.filter { !$0.revoked }
    }
    /// A key that can read the summary: only then is the summary sent.
    public static func hasRead(_ keys: [Key]) -> Bool { keys.contains { $0.scope == .read && !$0.revoked } }

    /// "Made 3 Dec · used today" (or "never used").
    public static func sub(_ k: Key, day: AppDay) -> String {
        let made = k.createdAt.flatMap { stamp($0) }.map { "Made " + dayWord($0, day: day) } ?? "Made"
        let used = k.lastUsedAt.flatMap { stamp($0) }.map { "used " + dayWord($0, day: day) } ?? "never used"
        return made + " \u{00B7} " + used
    }

    /// The raw key as the RPC answers it (a JSON string), or nil.
    public static func raw(_ v: JSONValue?) -> String? {
        guard let s = v?.string, s.hasPrefix("dfk_") else { return nil }
        return s
    }

    /// What Copy puts on the clipboard: the key and how to call with it (the old app's makeKey text).
    public static func instructions(raw: String, scope: Scope, url: String, apiKey: String) -> String {
        let base = url.hasSuffix("/") ? String(url.dropLast()) : url
        var t = "UPTEMPO coach access\nKey: \(raw)\n"
        t += "Every call: POST, headers apikey: \(apiKey) and Content-Type: application/json\n"
        t += "Send a plan: \(base)/rest/v1/rpc/submit_plan  body {\"p_token\":\"\(raw)\",\"p_plan\":<plan JSON, schema_version 1>}\n"
        t += "Read the plan on file: \(base)/rest/v1/rpc/read_plan  body {\"p_token\":\"\(raw)\"}\n"
        if scope == .read { t += "Read my summary: \(base)/rest/v1/rpc/read_export  body {\"p_token\":\"\(raw)\"}\n" }
        t += "Propose a change: \(base)/rest/v1/rpc/submit_change  body {\"p_token\":\"\(raw)\",\"p_type\":\"fuel_targets|fuel_log|body_metrics|training_setup|injury_add|goals|workout|generate\",\"p_payload\":{...},\"p_note\":\"why\"}\n"
        t += "See what happened to changes: \(base)/rest/v1/rpc/read_proposals  body {\"p_token\":\"\(raw)\"}\n"
        t += "Plans and changes are proposals: the app asks me before anything is applied."
        return t
    }

    // MARK: words

    public static let signedOut = "Sign in to Account & backup first"
    public static let intro = "Give an outside coach a key so it can send you plans, and read a summary of your training if you let it."
    public static let shownOnce = "Shown once. Copy it now."
    public static func pasteLine(_ scope: Scope) -> String {
        scope == .read ? "Paste this into your coach. Anyone with it can read your summary."
                       : "Paste this into your coach. Anyone with it can send you plans."
    }
    /// Said plainly on the page: the summary isn't encrypted, unlike the backup.
    public static let notEncrypted = "With a read key, a summary of the last 90 days (sessions, Charge, sleep, weight, meals, targets and injuries) is sent to your account unencrypted, so your coach can read it. Your backup stays encrypted. Revoke the key to stop: the summary is then deleted from the server."
    public static let mainSub = "Coach key \u{00B7} plans from your coach"

    static func stamp(_ s: String) -> Date? {
        // Postgres gives 6 decimals ("2026-12-20T03:05:28.123456+00:00"); the formatter wants none.
        let t = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: t) { return d }
        f.formatOptions = [.withFullDate]
        return f.date(from: String(t.prefix(10)))
    }
    static func dayWord(_ d: Date, day: AppDay) -> String {
        let s = AppDay.dayString(d, day.timeZone)
        if s == day.today { return "today" }
        if s == Day.shift(day.today, -1) { return "yesterday" }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let c = cal.dateComponents([.day, .month], from: d)
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]
        return "\(c.day!) \(months[c.month! - 1])"
    }
}

/* When the summary goes and what never goes. */
public enum CoachSync {
    /// Seconds after the last change before the summary is sent (not on every keystroke).
    public static let exportDelay = 10.0
    /// The shortest gap between automatic checks for a plan (app open, coming back), in ms.
    public static let checkGapMs = 60_000.0

    /// The records the summary is made from (the old app's storage wrapper's list).
    static let exportKeys = ["training:", "fuel:", "bodymetrics:", "entry:", "goals:", "injury:", "settings:trainingSetup",
                             "settings:fuelTarget", "settings:sports", "settings:blockConfig", "settings:blockTypeOverride", "weekplan:"]
    /// Whether a write changes what the summary says.
    public static func touchesExport(_ keys: [String]) -> Bool {
        keys.contains { k in exportKeys.contains { k.hasPrefix($0) } }
    }

    /// The sample-data demo (settings:sampleMode) is on: nothing is sent to the coach.
    public static func sampleMode(_ records: RecordBag) -> Bool {
        guard let v = records["settings:sampleMode"], v != .null else { return false }
        return v.lenientBool ?? true
    }

    /// The summary to send, or nil when none may go: signed out, no read key, the sample demo on.
    public static func export(signedIn: Bool, readKey: Bool, state: PersonalSync.State, day: AppDay, records: RecordBag,
                              content: EngineContent, nowISO: String) -> JSONValue? {
        guard signedIn, readKey, !sampleMode(records) else { return nil }
        return PersonalSync.buildExport(state: state, day: day, records: records, content: content, nowISO: nowISO)
    }

    /// The summary without its time: two summaries with the same print say the same thing.
    public static func fingerprint(_ v: JSONValue) -> String {
        guard var o = v.object else { return JSONWriter.compact(v) }
        o["exported_at"] = nil
        return JSONWriter.compact(.object(o))
    }
    /// Sent only when it says something new (or `force`, from Send now).
    public static func needsSend(_ v: JSONValue, state: PersonalSync.State, force: Bool = false) -> Bool {
        force || fingerprint(v) != state.lastExportPrint
    }

    /// The wait after a change: each change moves the send to `exportDelay` after it.
    public struct Debounce: Equatable {
        public private(set) var dueAt: Double?
        public init() {}
        public mutating func note(nowMs: Double) { dueAt = nowMs + CoachSync.exportDelay * 1000 }
        public func due(nowMs: Double) -> Bool { dueAt.map { nowMs >= $0 } ?? false }
        public mutating func sent() { dueAt = nil }
    }

    /// Train's card: "Plan from your coach" with what the coach said, or the changes waiting.
    public static func card(_ st: PersonalSync.State) -> (title: String, line: String)? {
        let n = st.pendingChanges.count
        if let why = st.refused, n == 0, !st.planCardShown { return ("A plan came that can\u{2019}t be used", why) }
        if st.planCardShown, let p = st.pendingPlan {
            let said = p.string("change_note").flatMap { $0.isEmpty ? nil : $0 } ?? p.string("title").flatMap { $0.isEmpty ? nil : $0 } ?? "A new plan is waiting"
            return ("Plan from your coach", n > 0 ? said + " \u{00B7} and \(n) change\(n == 1 ? "" : "s")" : said)
        }
        if n > 0 {
            let names = st.pendingChanges.map { CoachChange.labels[$0.string("type") ?? ""] ?? "Change" }
            return ("\(n) change\(n == 1 ? "" : "s") from your coach", names.joined(separator: ", "))
        }
        return nil
    }

    /// "Last summary sent today, 7:30 AM", or not yet.
    public static func lastSent(_ st: PersonalSync.State, day: AppDay) -> String {
        guard let at = st.lastExportAt else { return "not yet" }
        return CoachKey.dayWord(Date(timeIntervalSince1970: at / 1000), day: day) + ", " + day.clock(at)
    }
}

/* The coach's change proposals (submit_change, the proposals table): nutrition targets, a day's
   meals, bodyweight, training setup, a new injury. Each is turned into the exact writes it would
   make and lines a person can read; nothing is written until Accept (the old app's buildChange). */
public enum CoachChange {
    public static let labels = ["fuel_targets": "Nutrition targets", "fuel_log": "Nutrition log", "body_metrics": "Bodyweight",
                                "training_setup": "Training setup", "injury_add": "New injury", "goals": "Goals", "workout": "Workout", "generate": "Your plan"]
    static let setupKeys: [String: String] = ["sessionLength": "str", "multiSessionOk": "bool", "bodyweightAll": "bool", "pullupBar": "bool", "finishers": "bool",
                                              "availableDays": "days", "homeDays": "days"]   // the options cut on 2026-12-21 are no longer the coach's to set
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public struct Change {
        public var id: String
        public var type: String
        public var title: String
        public var note: String
        public var lines: [String]
        public var writes: [RecordWrite]
        /// Why it can't be applied (nil: it can).
        public var bad: String?
        /// A goals change: the goals it would set. Accept saves them as the Goals page does (first
        /// targets, timelines, the days ahead planned again and read first), so it carries no writes.
        public var goals: [Goals.Goal]? = nil
        /// A generate change: the app builds the plan itself, on Accept, from the goals and setup it
        /// has then (`run`), so it carries no writes either.
        public var generate: Generate? = nil
    }

    /// What a coach may ask of the app's own Generate.
    public struct Generate: Equatable {
        public var weeks = 4
        /// build: fill the days with nothing planned. rebuild: plan the days ahead again. clear: take the
        /// planned days ahead off. In all three, what is logged, a coach's own sessions and days you moved or swapped stay.
        public var action = "build"
        /// clear only: the first and last day to clear (nil: from today, to the end of what is planned).
        public var from: String? = nil
        public var to: String? = nil
        public var split: String? = nil
        public var lifts: Int? = nil
        public var runs: Int? = nil
        /// No gym: every lift needs no equipment (Plan the week's "bodyweight only"; it is kept in the setup).
        public var bodyweight: Bool? = nil
        /// With no gym: whether there is a pull-up bar.
        public var bar: Bool? = nil
        /// With or without mobility sessions.
        public var mobility: Bool? = nil
    }

    /// Generate as Plan the week runs it, with what the coach asked for on top of the setup in the app.
    public static func run(_ g: Generate, day: AppDay, records: RecordBag, content: EngineContent) -> ProgramSetup.Generated {
        if g.action == "clear" {
            let o = ProgramMore.clearAll(day: day, records: records, content: content)
            let ranged = g.from != nil || g.to != nil
            let w = o.writes.filter { x in
                let parts = x.key.split(separator: ":")
                guard parts.count >= 2, parts[0] != "planSummary" else { return !ranged }
                return String(parts[1]) >= (g.from ?? "") && String(parts[1]) <= (g.to ?? "9999")
            }
            let n = w.filter { $0.key.hasPrefix("weekplan:") }.count
            return ProgramSetup.Generated(writes: n > 0 ? w : [], message: n > 0 ? "Cleared \(n) session\(n == 1 ? "" : "s")" : ranged ? "Nothing to clear on those days" : o.message, placed: n, failed: n == 0)
        }
        var s = ProgramSetup(day: day, records: records, content: content)
        s.weeks = g.weeks
        if let sp = g.split { s.split = sp }
        if let n = g.lifts { s.lifts = max(0, min(s.days.count, n)) }
        if let n = g.runs { s.runs = max(0, min(s.days.count, n)) }
        if let b = g.bodyweight { s.flags["bodyweightAll"] = b }
        if let b = g.bar { s.bar = b }
        if let b = g.mobility { s.flags["includeMobility"] = b }
        if g.action == "rebuild" { return s.replan(day: day, records: records, content: content) }
        let built = s.generate(day: day, records: records, content: content)
        // Nothing to fill because every day is planned already: you accepted a new plan, so the days ahead are planned again.
        guard built.failed, built.full else { return built }
        var again = s.replan(day: day, records: records, content: content)
        if !again.failed { again.message = "Your days were already planned, so they were planned again" }
        return again
    }

    /// A real calendar date and nothing else ("2026-99-99" or a date with a line break after it is not one).
    static func okDate(_ d: String?) -> Bool { d.map { KeyCatalog.isRealDate($0) } ?? false }

    /// The rows kept as waiting: not the ones already answered, twenty at most, and none bigger than a change
    /// can be. The coach's note is cut to the longest text the app keeps.
    public static func keep(_ rows: [JSONObject], answered: Set<String>) -> String {
        var out: [JSONValue] = []
        for var r in rows where !answered.contains(r.string("id") ?? "") {
            if case .string(let n)? = r["note"], n.count > PersonalSync.maxText { r["note"] = .string(String(n.prefix(PersonalSync.maxText))) }
            if JSONWriter.compact(.object(r)).utf8.count > maxRowBytes { continue }
            out.append(.object(r))
            if out.count == 20 { break }
        }
        return JSONWriter.compact(.array(out))
    }
    static let maxRowBytes = 64_000
    static func num(_ v: JSONValue?) -> Double? { v?.lenientNumber.flatMap { $0.isFinite ? $0 : nil } }
    static func show(_ v: JSONValue?) -> String { v.map { $0 == .null ? "\u{2014}" : JSONWriter.compact($0) } ?? "\u{2014}" }

    public static func build(_ p: JSONObject, records: RecordBag, today: String, nowMs: Double, content: EngineContent? = nil) -> Change {
        let pl = p.object("payload") ?? JSONObject()
        let type = p.string("type") ?? ""
        var L: [String] = [], W: [RecordWrite] = [], bad: String? = nil
        var G: [Goals.Goal]? = nil
        var N: Generate? = nil
        switch type {
        case "fuel_targets":
            let cur = records.object("settings:fuelTarget") ?? JSONObject()
            var nx = cur
            let fields: [(String, String, String, String, Double, Double)] = [("calories", "cal", "Calories", "kcal", 500, 8000),
                                                                             ("protein_g", "protein", "Protein", "g", 20, 500),
                                                                             ("water_l", "waterL", "Water", "L", 0.5, 10)]
            for f in fields {
                guard let v = num(pl[f.0]) else { continue }
                if v < f.4 || v > f.5 { bad = "\(f.2) must be between \(JS.str(f.4)) and \(JS.str(f.5))"; continue }
                nx[f.1] = .number(v)
                L.append("\(f.2): \(cur.number(f.1).map { JS.str($0) } ?? "auto") \u{2192} \(JS.str(v)) \(f.3)")
            }
            if L.isEmpty && bad == nil { bad = "No targets in this change" }
            if bad == nil { W.append(("settings:fuelTarget", .object(nx))) }
        case "fuel_log":
            let date = pl.string("date")
            guard okDate(date), let date else { bad = "Needs a date"; break }
            var rec = records.object("fuel:\(date)") ?? JSONObject([("meals", .array([])), ("water", .number(0)), ("energy", .null)])
            var meals = rec.objects("meals") ?? []
            if pl.string("mode") == "replace" {
                for m in meals { L.append("\u{2212} \(m.string("n") ?? "meal") \u{2014} \(JS.str(m.number("cal") ?? 0)) kcal") }
                meals = []
            }
            for m in (pl.objects("meals") ?? []).prefix(20) {
                guard let c = num(m["calories"]), c >= 0, c <= 5000 else { bad = "A meal needs calories between 0 and 5000"; continue }
                let pr = num(m["protein_g"])
                let name = String((m.string("name") ?? "Meal").prefix(60))
                meals.append(JSONObject([("n", .string(name)), ("cal", .number(JS.round(c))), ("p", pr.map { .number(JS.round($0)) } ?? .null), ("t", .number(nowMs))]))
                L.append("+ \(name) \u{2014} \(JS.str(JS.round(c))) kcal" + (pr.map { ", \(JS.str(JS.round($0))) g protein" } ?? ""))
            }
            if let wm = num(pl["water_ml"]) {
                if wm < 0 || wm > 10000 { bad = "Water must be 0\u{2013}10000 ml" }
                else { L.append("Water: \(JS.str(rec.number("water") ?? 0)) \u{2192} \(JS.str(JS.round(wm))) ml"); rec["water"] = .number(JS.round(wm)) }
            }
            rec["meals"] = .array(meals.map { .object($0) })
            if L.isEmpty && bad == nil { bad = "Nothing to log" }
            if bad == nil { W.append(("fuel:\(date)", .object(rec))) }
        case "body_metrics":
            let date = pl.string("date")
            guard okDate(date), let date, let kg = num(pl["weight_kg"]), kg >= 30, kg <= 300 else { bad = "Needs a date and a weight between 30 and 300 kg"; break }
            var bm = records.object("bodymetrics:\(date)") ?? JSONObject([("date", .string(date))])
            let u = Units(records)
            L.append("Bodyweight \(date): \(bm.number("weight").map { u.lb ? u.weight($0) : JS.str($0) } ?? "\u{2014}") \u{2192} \(u.lb ? u.weight(kg) : JS.str(kg) + " kg")")
            bm["weight"] = .number(kg)
            // Yours now: the scale does not write over it, and a weigh-in removed that day is not removed any more.
            bm["source"] = .string("manual"); bm[WeightPage.removedFlag] = nil
            W.append(("bodymetrics:\(date)", .object(bm)))
        case "training_setup":
            let cs = records.object("settings:trainingSetup") ?? JSONObject()
            var ns = cs
            for m in pl {
                let k = m.key, v = m.value
                guard let t = setupKeys[k] else { bad = "\"\(k)\" can not be changed this way"; continue }
                var nv = v
                if t == "bool" {
                    guard case .bool = v else { bad = "\(k) must be true or false"; continue }
                } else if t == "str" {
                    let s = v.lenientString ?? ""
                    guard ["15", "20", "30", "45", "60", "75", "90"].contains(s) else { bad = "sessionLength must be 15, 20, 30, 45, 60, 75 or 90"; continue }
                    nv = .string(s)
                } else {
                    let days = v.array?.compactMap(\.string) ?? []
                    guard let a = v.array, k == "homeDays" || !a.isEmpty, days.count == a.count, days.allSatisfy({ weekdays.contains($0) }) else {
                        bad = "\(k) must be a list like [\"Mon\",\"Wed\"]"; continue
                    }
                }
                ns[k] = nv
                L.append("\(k): \(show(cs[k])) \u{2192} \(JSONWriter.compact(nv))")
            }
            if L.isEmpty && bad == nil { bad = "No settings in this change" }
            if bad == nil { W.append(("settings:trainingSetup", .object(ns))) }
        case "injury_add":
            let part = String((pl.string("part") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            let ty = ["general", "tendinopathy", "sprain_strain"].contains(pl.string("injury_type") ?? "") ? pl.string("injury_type")! : "general"
            guard !part.isEmpty, let sev = num(pl["severity"]), sev >= 1, sev <= 10 else { bad = "Needs a body part and severity 1\u{2013}10"; break }
            let date = okDate(pl.string("date")) ? pl.string("date")! : today
            let id = JS.str(nowMs)
            let mv = pl.string("movement") ?? "", ir = pl.string("irritability") ?? ""
            let inj = JSONObject([("id", .string(id)), ("part", .string(part)), ("type", .string(ty)), ("date", .string(date)),
                                  ("initialSeverity", .number(sev)),
                                  ("movement", .string(["squat", "hinge", "push", "pull", "isolation"].contains(mv) ? mv : "")),
                                  ("irritability", .string(["low", "moderate", "high"].contains(ir) ? ir : "")),
                                  ("halfLife", .number(InjuryLog.halfLife[ty] ?? 14)), ("notes", .string(String((pl.string("notes") ?? "").prefix(200)))),
                                  ("resolved", .bool(false))])
            L.append("+ \(part) (\(ty.replacingOccurrences(of: "_", with: " "))), severity \(JS.str(sev)), from \(date)")
            W.append(("injury:\(id)", .object(inj)))
        case "workout":
            // One session set, changed or taken out; the rest of the plan stays as it is.
            guard let content else { bad = "Open the Coach page to read this one"; break }
            let r = PersonalSync.change(pl, day: today, records: records, content: content)
            L = r.lines; W = r.writes; bad = r.bad
        case "goals":
            // Up to three, the first the main one unless it says otherwise: what you want, and its numbers.
            let rows = pl.objects("goals") ?? []
            guard !rows.isEmpty, rows.count <= 3 else { bad = "Needs one to three goals"; break }
            var list: [Goals.Goal] = []
            for (i, r) in rows.enumerated() {
                let type = r.string("type") ?? ""
                guard Goals.wants.contains(where: { $0.key == type }) else { bad = "A goal's type is strength, hypertrophy, running or general_fitness"; continue }
                let role = r.string("role") ?? (i == 0 ? "main" : "maintenance")
                guard role == "main" || role == "maintenance" else { bad = "A goal's role is main or maintenance"; continue }
                var g = Goals.Goal(type: type, role: role)
                if type == "strength" {
                    g.targetExercise = String((r.string("lift") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                    if let kg = num(r["target_kg"]) {
                        guard kg >= 5, kg <= 600, !g.targetExercise.isEmpty else { bad = "A target needs a lift and 5 to 600 kg"; continue }
                        g.targetWeight = kg
                    }
                } else if type == "running" {
                    if let km = num(r["distance_km"]) {
                        guard km >= 0.4, km <= 200 else { bad = "A distance is 0.4 to 200 km"; continue }
                        g.targetDistance = km
                    }
                    if let t = num(r["time_min"]) {
                        guard g.targetDistance != nil, t >= 1, t <= 2000 else { bad = "A time needs a distance, and is 1 to 2000 minutes"; continue }
                        g.targetTime = t
                    }
                    if let d = r.string("race_date") {
                        guard okDate(d), d >= today else { bad = "A race day is a real date, today or later"; continue }
                        g.targetDate = d
                    }
                }
                list.append(g)
            }
            if bad == nil, list.filter({ $0.role == "main" }).count != 1 { bad = "Exactly one goal is the main one" }
            if bad == nil {
                let now = Goals.board(day: AppDay(today: today, nowMs: nowMs, timeZone: .current), records: records)
                func say(_ g: Goals.Goal) -> String {
                    (Goals.wants.first { $0.key == g.type }?.title ?? g.type) + (g.lane.isEmpty ? "" : ": " + g.lane) + (g.role == "maintenance" ? " (just keeping it)" : "")
                }
                let saved = records.keys(prefix: "goals:").contains { String($0.dropFirst(6)) <= today }
                for g in (saved ? now : []) { L.append("\u{2212} " + say(g)) }
                for g in list { L.append("+ " + say(g)) }
                G = list
            }
        case "generate":
            // The app's own planner builds the weeks, from the goals and setup in the app when you accept.
            var g = Generate()
            for m in pl {
                switch m.key {
                case "weeks":
                    guard let n = num(m.value), [1, 4, 8].contains(n) else { bad = "weeks is 1, 4 or 8"; continue }
                    g.weeks = Int(n)
                case "action":
                    guard let v = m.value.string, ["build", "rebuild", "clear"].contains(v) else { bad = "action is build, rebuild or clear"; continue }
                    g.action = v
                case "from", "to":
                    guard okDate(m.value.string), let d = m.value.string, d >= today else { bad = "\(m.key) is a real date, today or later"; continue }
                    if m.key == "from" { g.from = d } else { g.to = d }
                case "split":
                    guard let v = m.value.string, v == "auto" || ProgramSetup.splits.contains(where: { $0.value == v }) else {
                        bad = "split is auto, " + ProgramSetup.splits.map(\.value).joined(separator: ", "); continue
                    }
                    g.split = v
                case "bodyweight", "pullup_bar", "mobility":
                    guard case .bool(let b) = m.value else { bad = "\(m.key) must be true or false"; continue }
                    if m.key == "bodyweight" { g.bodyweight = b } else if m.key == "pullup_bar" { g.bar = b } else { g.mobility = b }
                case "lifts_per_week", "runs_per_week":
                    guard let n = num(m.value), n >= 0, n <= 7, n == n.rounded() else { bad = "\(m.key) is a whole number from 0 to 7"; continue }
                    if m.key == "lifts_per_week" { g.lifts = Int(n) } else { g.runs = Int(n) }
                default: bad = "\"\(m.key)\" can not be set this way"
                }
            }
            if bad == nil, g.action != "clear", g.from != nil || g.to != nil { bad = "from and to go with action clear" }
            if bad == nil, let f = g.from, let t = g.to, f > t { bad = "from is after to" }
            if bad == nil, g.action == "clear" {
                let days = g.from == nil && g.to == nil ? "from today on"
                    : g.from == g.to ? "on " + ProgramMore.dateWords(g.from!, today: today)
                    : (g.from.map { "from " + ProgramMore.dateWords($0, today: today) } ?? "from today") + (g.to.map { " to " + ProgramMore.dateWords($0, today: today) } ?? " on")
                L.append("Planned sessions \(days) are taken off")
                L.append("What you logged, your coach\u{2019}s sessions and days you moved or swapped stay")
                N = g
            } else if bad == nil {
                L.append(g.action == "rebuild" ? "The app plans the days ahead again, from your goals and setup" : "The app builds \(g.weeks) week\(g.weeks == 1 ? "" : "s") from your goals and setup")
                L.append(g.action == "rebuild" ? "What you logged, moved or swapped stays" : "Empty days are filled. If every day is planned already, they are planned again")
                if let n = g.lifts { L.append("Lifts a week: \(n)") }
                if let n = g.runs { L.append("Runs a week: \(n)") }
                if let b = g.bodyweight { L.append(b ? "Bodyweight only: no gym equipment" : "With gym equipment") }
                if let b = g.bar { L.append(b ? "A pull-up bar at home" : "No pull-up bar at home") }
                if let b = g.mobility { L.append(b ? "With mobility sessions" : "No mobility sessions") }
                if let sp = g.split, sp != "auto" { L.append("Split: " + (ProgramSetup.splits.first { $0.value == sp }?.label ?? sp)) }
                N = g
            }
        default:
            bad = "This version of the app does not know this kind of change. Update the app, then open this page again"
        }
        var out = Change(id: p.string("id") ?? "", type: type, title: labels[type] ?? String(type.prefix(60)), note: String((p.string("note") ?? "").prefix(PersonalSync.maxText)), lines: L, writes: W, bad: bad)
        out.goals = G
        out.generate = N
        return out
    }
}

/// The summary worked out off the main thread (Readings over the whole history is not free).
public struct CoachExportJob: @unchecked Sendable {
    let state: PersonalSync.State, day: AppDay, records: RecordBag, content: EngineContent, nowISO: String
    public init(state: PersonalSync.State, day: AppDay, records: RecordBag, content: EngineContent, nowISO: String) {
        self.state = state; self.day = day; self.records = records; self.content = content; self.nowISO = nowISO
    }
    /// nil when the sample demo is on (the caller has checked the account and the read key).
    public func run() -> JSONValue? {
        CoachSync.export(signedIn: true, readKey: true, state: state, day: day, records: records, content: content, nowISO: nowISO)
    }
}
