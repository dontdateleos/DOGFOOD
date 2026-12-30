import Foundation
import Engine
import StoreCore

/* BRING YOUR HISTORY from Hevy or Strong: the file either app exports (a line a set) read into sessions as
   the log sheet saves them, so bests and starting weights come from them. The file stays on the phone.
   - Lifts are matched as Quick log matches them; one it isn't sure of is asked about, or comes in under its own name.
   - Warm-up sets, rest timers, notes and cardio are left out, and the page says how many of the last.
   - A session already here (the same file twice, or one logged here within two hours) is not brought in again. */
public struct HistoryImport {
    public enum Source: String { case hevy = "Hevy", strong = "Strong" }
    public enum Fault: Error, Equatable {
        case notOne, empty, dates
        public var words: String {
            switch self {
            case .notOne: return "That isn\u{2019}t a Hevy or Strong export"
            case .dates: return "The dates in that file can\u{2019}t be read"
            case .empty: return "No lifts in that file"
            }
        }
    }
    struct SetRow: Equatable { var kg: Double, reps: Double, seconds: Double, failure: Bool }
    struct Lift: Equatable { var typed: String, sets: [SetRow], notes: String }
    struct Session: Equatable { var ms: Double, minutes: Double, title: String, lifts: [Lift] }

    public let source: Source
    var sessions: [Session]
    /// Cardio entries in the file, which are left out.
    public let cardio: Int
    /// Sessions whose date can't be read, which are left out.
    public let undated: Int
    /// The file says kg or lb without saying which: read as your units.
    public let unitGuessed: Bool
    /// Every lift's name as the file has it, most used first, and the lift it was matched to.
    public private(set) var names: [String]
    public private(set) var matched: [String: String]
    /// The nearest lift, for one it isn't sure of.
    public private(set) var near: [String: String]
    /// Already in the log.
    public private(set) var here = 0

    // MARK: reading

    /// A CSV's rows: quotes, doubled quotes, line breaks inside them, comma or semicolon.
    static func rows(_ text: String) -> [[String]] {
        var t = Substring(text); if t.first == "\u{FEFF}" { t = t.dropFirst() }
        let head = t.prefix { $0 != "\n" && $0 != "\r\n" && $0 != "\r" }
        let sep: Character = head.filter { $0 == ";" }.count > head.filter { $0 == "," }.count ? ";" : ","
        var out: [[String]] = [], row: [String] = [], cell = "", quoted = false
        var it = t.makeIterator(), c = it.next()
        while let ch = c {
            c = it.next()
            if quoted {
                if ch == "\"" { if c == "\"" { cell.append("\""); c = it.next() } else { quoted = false } } else { cell.append(ch) }
            } else if ch == "\"" { quoted = true }
            else if ch == sep { row.append(cell); cell = "" }
            else if ch == "\n" || ch == "\r\n" || ch == "\r" {
                row.append(cell); cell = ""
                if row.contains(where: { !$0.isEmpty }) { out.append(row) }
                row = []
            } else { cell.append(ch) }
        }
        row.append(cell)
        if row.contains(where: { !$0.isEmpty }) { out.append(row) }
        return out
    }
    /// A number however it is written: "62.5", "62,5", "1,250.5".
    static func number(_ s: String?) -> Double {
        var t = (s ?? "").trimmingCharacters(in: .whitespaces)
        if t.contains(",") { t = t.contains(".") ? t.replacingOccurrences(of: ",", with: "") : t.replacingOccurrences(of: ",", with: ".") }
        guard let n = Double(t), n.isFinite, n >= 0 else { return 0 }
        return n
    }
    /// Reads the dates of one file: a formatter a pattern, made once, and every answer kept (a set a line repeats them).
    final class Dates {
        private var made: [(f: DateFormatter, words: Bool)] = [], seen: [String: Double?] = [:], last = 0
        init(_ tz: TimeZone) {
            // English as both apps write it, then month names in the phone's language and the likely others.
            var tongues = ["en_US_POSIX"], had = Set<String>()
            tongues += (Locale.preferredLanguages + ["en_AU", "fr", "es", "de", "pt", "it", "nl"]).filter { had.insert($0).inserted }
            let plain = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd HH:mm", "yyyy-MM-dd h:mm:ss a"]
            let worded = ["d MMM yyyy, HH:mm", "MMM d, yyyy, HH:mm", "MMM d, yyyy, h:mm a", "d MMM yyyy, h:mm a", "d MMM yyyy HH:mm"]
            for (i, l) in tongues.enumerated() {
                for p in (i == 0 ? plain : []) + worded {
                    let f = DateFormatter(); f.locale = Locale(identifier: l); f.timeZone = tz; f.calendar = Calendar(identifier: .gregorian); f.isLenient = false
                    f.dateFormat = p; made.append((f, worded.contains(p)))
                }
            }
        }
        func ms(_ s: String) -> Double? {
            if let known = seen[s] { return known }
            let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "Sept ", with: "Sep ")
            var r: Double? = nil
            let words = t.contains(where: \.isLetter)
            for i in [last] + made.indices.filter({ $0 != last }) where words || !made[i].words {
                if let d = made[i].f.date(from: t) { r = d.timeIntervalSince1970 * 1000; last = i; break }
            }
            seen[s] = .some(r)
            return r
        }
    }
    static func date(_ s: String, _ tz: TimeZone) -> Double? { Dates(tz).ms(s) }
    /// "1h 5m", "45m", "1:05:00", or a count of seconds.
    static func minutes(_ s: String) -> Double {
        let t = s.lowercased()
        if let n = Double(t.trimmingCharacters(in: .whitespaces)) { return JS.round(n / 60) }
        // "1:05:00", "45:00".
        let p = t.split(separator: ":").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        if p.count > 1, !p.contains(nil) { return JS.round(p.reduce(0) { $0 * 60 + $1! } / 60) }
        var m = 0.0, n = ""
        for c in t {
            if c.isNumber { n.append(c); continue }
            if let v = Double(n) { if c == "h" { m += v * 60 } else if c == "m" { m += v } else if c == "s" { m += v / 60 } }
            if !c.isWhitespace { n = "" }
        }
        return JS.round(m)
    }

    public init(_ text: String, day: AppDay, records: RecordBag, content: EngineContent) throws {
        let rows = Self.rows(text)
        guard let head = rows.first.map({ $0.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } }) else { throw Fault.notOne }
        func col(_ n: String...) -> Int? { for x in n { if let i = head.firstIndex(of: x) { return i } }; return nil }
        let hevy = col("exercise_title") != nil && col("start_time") != nil
        guard hevy || (col("exercise name") != nil && col("date") != nil && col("set order") != nil) else { throw Fault.notOne }
        source = hevy ? .hevy : .strong
        let cName = col("exercise_title", "exercise name")!, cDate = col("start_time", "date")!
        let kgCol = col("weight_kg", "weight (kg)"), lbCol = col("weight_lbs", "weight_lb", "weight (lbs)", "weight (lb)"), plain = col("weight")
        let cUnit = col("weight unit")
        unitGuessed = kgCol == nil && lbCol == nil && cUnit == nil
        let lb = Units(records).lb
        let cReps = col("reps"), cSecs = col("duration_seconds", "seconds"), cType = col("set_type", "set order"), cTitle = col("title", "workout name")
        let cEnd = col("end_time"), cLong = col("duration", "duration (sec)", "duration (seconds)"), cNote = col("exercise_notes", "notes")
        let cDist = col("distance_km", "distance_miles", "distance (meters)", "distance")
        var by: [String: Int] = [:], list: [Session] = [], left = Set<String>()
        let dates = Dates(day.timeZone)
        var lost = Set<String>()
        for r in rows.dropFirst() {
            func at(_ i: Int?) -> String { i.flatMap { r.indices.contains($0) ? r[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? "" }
            let name = at(cName), when = at(cDate)
            guard !name.isEmpty, !when.isEmpty else { continue }
            guard let ms = dates.ms(when) else { lost.insert(when); continue }
            guard ms <= day.nowMs else { continue }
            let type = at(cType).lowercased()
            if ["w", "warmup", "warm up", "warm-up", "rest timer", "note"].contains(type) { continue }
            var kg = 0.0
            if let k = kgCol { kg = Self.number(at(k)) }
            else if let l = lbCol { kg = Self.number(at(l)) * Units.kgPerLb }
            else { let v = Self.number(at(plain)); kg = (cUnit.map { at($0).lowercased().hasPrefix("lb") } ?? lb) ? v * Units.kgPerLb : v }
            let reps = Self.number(at(cReps)), secs = Self.number(at(cSecs)), far = Self.number(at(cDist))
            if reps <= 0 && (far > 0 || secs > 600) { left.insert(when + name); continue }
            // The weight on an assisted lift is help, not load.
            if Self.assisted(name) { kg = 0 }
            guard reps > 0 || secs > 0, reps < 1000, kg < 1500 else { continue }
            let title = at(cTitle), k = when + "|" + title
            let i: Int
            if let x = by[k] { i = x } else {
                let mins = cEnd.flatMap { dates.ms(at($0)) }.map { JS.round(($0 - ms) / 60000) } ?? cLong.map { Self.minutes(at($0)) } ?? 0
                i = list.count; by[k] = i
                list.append(Session(ms: ms, minutes: mins, title: title, lifts: []))
            }
            let set = SetRow(kg: JS.round(kg * 100) / 100, reps: reps, seconds: secs, failure: ["f", "failure"].contains(type))
            if let j = list[i].lifts.firstIndex(where: { $0.typed == name }) { list[i].lifts[j].sets.append(set) }
            else { list[i].lifts.append(Lift(typed: name, sets: [set], notes: at(cNote))) }
        }
        list.sort { $0.ms < $1.ms }
        guard !list.isEmpty else { throw lost.isEmpty ? Fault.empty : Fault.dates }
        undated = lost.count
        cardio = left.count
        // Not twice: the same file again, or one logged here about then.
        let old = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("type") ?? "strength") == "strength" }
        // Brought in before and read again in another time zone, the same clock time is another moment: by its sets then.
        var sums: [String: [Double]] = [:]
        for s in old where ["Hevy", "Strong"].contains(s.string("source") ?? "") {
            guard let a = s.number("startedAt") else { continue }
            let ex = s.objects("exercises") ?? []
            sums["\(JS.str(ex.reduce(0) { $0 + ($1.number("sets") ?? 0) }))|\(s.string("planName") ?? "")", default: []].append(a)
        }
        func again(_ s: Session) -> Bool {
            let k = "\(s.lifts.reduce(0) { $0 + $1.sets.count })|\(String(s.title.prefix(60)))"
            return (sums[k] ?? []).contains { let d = abs($0 - s.ms); return d <= 26 * 36e5 && d.truncatingRemainder(dividingBy: 9e5) == 0 }
        }
        var times: [String: [Double]] = [:]
        for s in old { times[s.string("date") ?? "", default: []] += [s.number("startedAt"), s.number("timestamp")].compactMap { $0 } }
        let before = list.count
        list = list.filter { s in !(times[Self.day(s.ms, day)] ?? []).contains { abs($0 - s.ms) < 2 * 36e5 } && !again(s) }
        here = before - list.count
        sessions = list
        var uses: [String: Int] = [:]
        for s in list { for l in s.lifts { uses[l.typed, default: 0] += 1 } }
        names = uses.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        // What is planned today says nothing about an old session's lifts.
        var past = records
        for s in ["am", "pm"] { past.set("weekplan:\(day.today):\(s)", nil) }
        past.set("planned_session:\(day.today)", nil)
        let q = QuickNames(Today(day: day, records: past, content: content))
        var m: [String: String] = [:], maybe: [String: String] = [:], kitted: [String: String] = [:]
        let lib = content.planLibraries["EXERCISE_LIBRARY"]
        for n in names {
            if let own = content.catalog[n] { m[n] = own.name; continue }
            if QuickNames.norm(n) == "tricep dip", q.remembered[QuickNames.norm(n)] == nil { m[n] = "Dip"; continue }
            switch q.match(n, slips: false) {
            // "Squat (Bodyweight)" is not the Back Squat, nor an assisted pull-up the Pull-up: asked about.
            case .sure(let l) where q.remembered[QuickNames.norm(n)] == nil && (Self.assisted(n) && !Self.assisted(l) || Self.bodyweight(n) && !q.isBodyweight(l)): maybe[n] = l
            case .sure(let l): m[n] = l
            case .maybe(let l): maybe[n] = l
            case .unknown: break
            }
            guard m[n] == nil, let e = Self.kit(n), case .sure(let l) = q.match(e.plain, slips: false),
                  let id = content.guess(l)?.exerciseId, lib[id]["name"].text == l, lib[id]["equipment"].strs.contains(e.kit) else { continue }
            // "Leg Press (Machine)" is the Leg Press. Two of them on different equipment are not one lift:
            // the loads don't compare, so the one done less is asked about.
            if m.values.contains(l) || kitted[l] != nil { maybe[n] = l } else { m[n] = l; kitted[l] = n; maybe[n] = nil }
        }
        matched = m; near = maybe
    }
    static func assisted(_ s: String) -> Bool { s.range(of: "assisted", options: .caseInsensitive) != nil }
    static func bodyweight(_ s: String) -> Bool { s.range(of: "bodyweight", options: .caseInsensitive) != nil }
    /// "Leg Press (Machine)": the lift, and what it is done on.
    static func kit(_ s: String) -> (plain: String, kit: String)? {
        guard s.hasSuffix(")"), let i = s.lastIndex(of: "(") else { return nil }
        let k = s[s.index(after: i)...].dropLast().lowercased()
        guard ["barbell", "dumbbell", "cable", "machine", "kettlebell"].contains(k) else { return nil }
        return (s[..<i].trimmingCharacters(in: .whitespaces), k)
    }
    static func day(_ ms: Double, _ d: AppDay) -> String { AppDay.dayString(Date(timeIntervalSince1970: ms / 1000), d.timeZone) }

    // MARK: words

    public var count: Int { sessions.count }
    public var unmatched: [String] { names.filter { matched[$0] == nil } }
    /// "214 sessions".
    public var headline: String { count == 0 ? "Nothing new" : "\(count) session\(count == 1 ? "" : "s")" }
    /// "March 2024 to last week."
    public func span(today: String, _ d: AppDay) -> String {
        guard let a = sessions.first, let b = sessions.last else { return "Every session in that file is here already." }
        func month(_ s: String) -> String { let p = s.split(separator: "-"); return Self.months[(Int(p[1]) ?? 1) - 1] + " " + p[0] }
        let from = Self.day(a.ms, d), to = Self.day(b.ms, d), ago = Day.between(Day.weekStart(to), Day.weekStart(today)) / 7
        let end = ago <= 0 ? "this week" : ago == 1 ? "last week" : month(to)
        return month(from) == end ? "\(end)." : "\(month(from)) to \(end)."
    }
    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    /// "61 of 64 lifts matched."
    public var matchLine: String {
        let n = names.count, k = n - unmatched.count
        return n == 0 ? "" : k == n ? (n == 1 ? "Its lift matched." : "All \(n) lifts matched.") : "\(k) of \(n) lifts matched."
    }
    /// What is left out, said plainly; nil: nothing.
    public var leftOut: String? {
        var l: [String] = []
        if cardio > 0 { l.append("\(cardio) cardio \(cardio == 1 ? "entry is" : "entries are") left out.") }
        if undated > 0 { l.append("\(undated) session\(undated == 1 ? " is" : "s are") left out: \(undated == 1 ? "its date" : "their dates") can\u{2019}t be read.") }
        if here > 0, count > 0 { l.append("\(here) session\(here == 1 ? " is" : "s are") here already.") }
        return l.isEmpty ? nil : l.joined(separator: " ")
    }

    public mutating func match(_ typed: String, to lift: String) { matched[typed] = lift }

    // MARK: the lifts, one by one

    public struct Match: Equatable { public var typed: String, lift: String, sub: String, sure: Bool }
    /// Every lift in the file: the ones it isn't sure of first, then the rest, most used first. `sub` is the lift it
    /// goes under here, "" where that is the name it already has.
    public var matches: [Match] {
        func one(_ n: String) -> Match {
            let l = matched[n]
            return Match(typed: n, lift: l ?? n, sub: l == nil ? "Keeps its own name" : l == n ? "" : l!, sure: l != nil)
        }
        return unmatched.map(one) + names.filter { matched[$0] != nil }.map(one)
    }
    /// "All 64 lifts matched", "61 of 64 lifts matched": the row that opens them.
    public var matchTitle: String { String(matchLine.dropLast()) }
    /// Back to its own name.
    public mutating func keepName(_ typed: String) { matched[typed] = nil }

    // MARK: taking it out again

    /// What was brought in and is still here, for the row that takes it out.
    public struct Brought {
        public var keys: [String], source: String
        public var title: String { "Take it out again" }
        public var line: String { "\(keys.count) session\(keys.count == 1 ? "" : "s") from \(source)" }
        public var ask: String { "Take out \(keys.count) session\(keys.count == 1 ? "" : "s")?" }
        public var why: String { "The sessions brought in from \(source) go, and your bests with them. What you logged here stays." }
        /// The sessions go; each day's other sessions, and the names learnt, stay.
        public func out(records: RecordBag) -> ProgramMore.Outcome {
            let w: [RecordWrite] = keys.map { (key: $0, value: nil) }
            return .init(writes: w, undo: keys.map { ($0, records[$0]) }, message: "\(keys.count) session\(keys.count == 1 ? "" : "s") taken out", isError: false)
        }
    }
    public static func brought(_ records: RecordBag) -> Brought? {
        var from = Set<String>(), keys: [String] = []
        for k in records.keys(prefix: "training:") {
            guard let s = records.object(k)?.string("source"), Source(rawValue: s) != nil else { continue }
            keys.append(k); from.insert(s)
        }
        return keys.isEmpty ? nil : Brought(keys: keys.sorted(), source: from.sorted().joined(separator: " and "))
    }

    // MARK: saving

    public func save(day: AppDay, records: RecordBag, content: EngineContent) -> ProgramMore.Outcome {
        var w: [RecordWrite] = [], taken = Set(records.keys(prefix: "training:"))
        let holds = content.planConstants["TIMED_HOLD_SECONDS"]
        for s in sessions {
            var ex: [JSONValue] = [], total = 0.0, areas: [String] = [], at: [String: Int] = [:], sets: [(name: String, sets: [SetRow])] = []
            for l in s.lifts {
                // Two names in the file for one lift are one lift here.
                let name = matched[l.typed] ?? l.typed
                if let i = at[name] { sets[i].sets += l.sets } else { at[name] = sets.count; sets.append((name, l.sets)) }
            }
            for l in sets {
                let own = content.catalog[l.name], g = content.guess(l.name)
                let near: String? = content.library[g?.exerciseId]?.name
                let sure = near.map { Today.histKey($0) == Today.histKey(l.name) } ?? false
                let id = sure ? g?.exerciseId : nil
                let area = own?.area ?? g?.primary ?? "", sec = own?.secondaryArea ?? g?.secondary ?? ""
                let hold = id.map { holds[$0].count == 2 } ?? false
                // A hold keeps its seconds as the app does, where reps go.
                var rows: [SetRow] = []
                for r in l.sets {
                    var x = r
                    if hold || x.reps <= 0 { x.reps = r.seconds > 0 ? r.seconds : r.reps }
                    if x.reps > 0 { rows.append(x) }
                }
                guard !rows.isEmpty else { continue }
                let volume: Double = rows.reduce(0.0) { $0 + $1.kg * $1.reps }
                if !area.isEmpty { areas.append(area) }
                var o = Self.numbers(rows)
                o["name"] = .string(l.name)
                o["area"] = .string(area); o["secondaryArea"] = .string(sec); o["movement"] = .string(own?.movement ?? g?.movement ?? "")
                o["volume"] = .number(JSONNumber(volume)); o["primaryVolume"] = .number(JSONNumber(volume))
                o["secondaryVolume"] = .number(JSONNumber(sec.isEmpty ? 0 : volume * 0.5))
                o["exerciseId"] = id.map { JSONValue.string($0) } ?? .null
                o["toFailure"] = .bool(false); o["wasReintroSet"] = .bool(false)
                ex.append(.object(o)); total += volume
            }
            guard !ex.isEmpty else { continue }
            let d = Self.day(s.ms, day)
            // Saved as finished: its start is kept beside it.
            let long = s.minutes >= 4 && s.minutes <= 240 ? s.minutes : 0
            var end = min(s.ms + long * 60000, day.nowMs), key = "training:\(d):\(JS.str(end))"
            while taken.contains(key) { end += 1; key = "training:\(d):\(JS.str(end))" }
            taken.insert(key)
            var o = JSONObject([("date", .string(d)), ("slot", .string(HotRun.hour(s.ms, day) >= 12 ? "pm" : "am")), ("type", .string("strength")), ("timestamp", .number(JSONNumber(end))),
                                ("morningScore", .null), ("workoutTag", .string(Self.tag(areas, content))), ("focus", .string("")), ("notes", .string("")),
                                ("exercises", .array(ex)), ("totalVolume", .number(JSONNumber(total))), ("startedAt", .number(JSONNumber(s.ms))), ("source", .string(source.rawValue))])
            if long > 0 { o["durationMin"] = .number(JSONNumber(long)) }
            if !s.title.isEmpty { o["planName"] = .string(String(s.title.prefix(60))) }
            w.append((key: key, value: .object(o)))
        }
        // The names you matched are known from now on, in Quick log too.
        var quick = records.object(QuickNames.key) ?? JSONObject(), added = false
        for (typed, l) in matched where near[typed] != nil || QuickNames.norm(typed) != QuickNames.norm(l) { quick[QuickNames.norm(typed)] = .string(l); added = true }
        let n = w.count
        if added { w.append((key: QuickNames.key, value: .object(quick))) }
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: "\(n) session\(n == 1 ? "" : "s") brought in", isError: n == 0)
    }
    /// A lift's sets as the log sheet writes them.
    static func numbers(_ rows: [SetRow]) -> JSONObject {
        let reps: [Double] = rows.map { $0.reps }, kgs: [Double] = rows.map { $0.kg }
        let mean: Double = reps.reduce(0.0, +) / Double(max(1, reps.count))
        var o = JSONObject()
        if rows.contains(where: { $0.failure }) { o["setTypes"] = .string(rows.map { $0.failure ? "f" : "n" }.joined()) }
        o["sets"] = .number(JSONNumber(Double(rows.count)))
        o["reps"] = .number(JSONNumber(JS.round(mean * 10) / 10))
        o["repsPerSet"] = .array(reps.map { .number(JSONNumber($0)) })
        o["weight"] = .number(JSONNumber(kgs.max() ?? 0))
        o["weightPerSet"] = Set(kgs).count > 1 ? .array(kgs.map { .number(JSONNumber($0)) }) : .null
        return o
    }
    /// The kind of day its lifts make: a leg day, an upper body day, or both.
    static func tag(_ areas: [String], _ content: EngineContent) -> String {
        let a = areas.filter { !["core", "forearms", "neck"].contains($0) }
        guard !a.isEmpty else { return "full_body" }
        let t = content.planConstants["TAG_TO_AREAS"]
        for tag in ["push", "pull", "legs", "upper"] {
            let own = t[tag].arr.map(\.text)
            if !own.isEmpty, a.allSatisfy({ own.contains($0) }) { return tag }
        }
        return "full_body"
    }

    // Made-up, for screenshots and tests.
    public static func demo(day: AppDay) -> String {
        var out = "title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe\n"
        let days: [(String, [(String, Double, Int)])] = [
            ("Push", [("Bench Press (Barbell)", 60, 8), ("Overhead Press (Barbell)", 35, 8), ("Triceps Pushdown", 20, 12), ("Pec Deck Thing", 40, 12)]),
            ("Pull", [("Deadlift (Barbell)", 100, 5), ("Bent Over Row (Barbell)", 55, 8), ("Bicep Curl (Dumbbell)", 12, 10)]),
            ("Legs", [("Squat (Barbell)", 80, 6), ("Romanian Deadlift (Barbell)", 60, 8), ("Leg Press (Machine)", 120, 10)]),
        ]
        for i in 0..<90 {
            let d = Day.shift(day.today, -8 - (89 - i) * 3), s = days[i % 3]
            for e in s.1 { for k in 0..<3 { out += "\(s.0),\(d) 17:30:00,\(d) 18:25:00,,\"\(e.0)\",,,\(k),normal,\(JS.str(e.1 + Double(i / 9) * 2.5)),\(e.2),,,\n" } }
        }
        return out
    }
}
