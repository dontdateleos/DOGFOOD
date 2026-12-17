import Foundation
import Engine
import StoreCore

// MARK: - A week of the block, opened (openBlockWeek)

/// Build › Block's week chips open the week: seven days, each with what was done (and its
/// score), what was planned and missed, or still to come; the week's average and how much of the
/// plan happened at the top.
public struct BlockWeek: Equatable {
    public enum Tone: String { case good, ok, low }
    public struct Bit: Equatable {
        /// strength, run or mobility (the icon).
        public var kind: String
        /// "Lift", "Run · missed", "Lift · today", "Run · planned".
        public var text: String
        public var score: Int?
        public var tone: Tone?
        /// nil: done; "missed" or "ahead".
        public var state: String?
    }
    public struct Row: Equatable {
        public var name: String
        public var bits: [Bit]
        public var today: Bool
    }
    public let title: String
    public let average: Int?
    public let averageTone: Tone?
    /// "average from 3 workouts", "Still to come" or "No scored workouts yet".
    public let summary: String
    /// "2 of 3 planned done".
    public let kept: String?
    public let rows: [Row]

    static func tone(_ v: Int) -> Tone { v >= 60 ? .good : v >= 40 ? .ok : .low }
    static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public init(day: AppDay, records: RecordBag, content: EngineContent, start first: String, week w: Int, deload dl: Bool) {
        let today = day.today
        let dates = (0..<7).map { Day.shift(first, $0) }
        let sessions = TrackSessions.all(records).map(\.sn).filter { dates.contains($0.string("date") ?? "") }
        let inp = Readings.inputs(day: day, records: records, content: content)
        let perf = Performance.forDates(dates, inp, plan: Readings.planLookup(records))
        let kinds: [String: (String, String)] = ["strength": ("strength", "Lift"), "run": ("run", "Run"), "mobility": ("mobility", "Mobility")]
        var planned = 0, kept = 0
        var scores: [Int] = []
        var rows: [Row] = []
        for (i, d) in dates.enumerated() {
            let plans = ["am", "pm"].compactMap { records.object("weekplan:\(d):\($0)")?.string("type") }.filter { $0 == "strength" || $0 == "run" }
            let done = sessions.filter { $0.string("date") == d && ($0.string("type") == "strength" || $0.string("type") == "run") }
                .sorted { ($0.number("timestamp") ?? 0) < ($1.number("timestamp") ?? 0) }
            var sc = perf[d] ?? []
            let past = d < today, isToday = d == today
            if d <= today {
                planned += past || done.count >= plans.count ? plans.count : 0
                kept += min(plans.count, done.count)
            }
            var bits: [Bit] = []
            for sn in done {
                let ty = sn.string("type") ?? "strength"
                let k = kinds[ty] ?? kinds["strength"]!
                var p: Performance.Score? = nil
                if let j = sc.firstIndex(where: { $0.kind == (ty == "run" ? "run" : "lift") }) { p = sc.remove(at: j) }
                if let p { scores.append(p.score) }
                bits.append(Bit(kind: k.0, text: k.1, score: p?.score, tone: p.map { Self.tone($0.score) }, state: nil))
            }
            var left = plans
            for sn in done { if let j = left.firstIndex(of: sn.string("type") ?? "") { left.remove(at: j) } }
            for t in left {
                let k = kinds[t] ?? kinds["strength"]!
                bits.append(Bit(kind: k.0, text: "\(k.1) \u{00B7} " + (past ? "missed" : isToday ? "today" : "planned"), score: nil, tone: nil, state: past ? "missed" : "ahead"))
            }
            let dn = Int(d.suffix(2)) ?? 0
            rows.append(Row(name: "\(dn) \(Self.names[i])", bits: bits, today: isToday))
        }
        let avg = scores.isEmpty ? nil : Int(JS.round(Double(scores.reduce(0, +)) / Double(scores.count)))
        title = "Week \(w)" + (dl ? " \u{00B7} deload" : "")
        average = avg
        averageTone = avg.map(Self.tone)
        summary = avg != nil ? "average from \(scores.count) workout\(scores.count == 1 ? "" : "s")" : (first > today ? "Still to come" : "No scored workouts yet")
        self.kept = planned > 0 ? "\(kept) of \(planned) planned done" : nil
        self.rows = rows
    }
}

/// Number.prototype.toFixed to the letter: rounds the double's exact binary value, a true half
/// upwards in size (65.55 is 65.549999… so it is "65.5"; AppCore's toFixed says "65.6").
func exactFixed(_ v: Double, _ digits: Int) -> String {
    let full = String(format: "%.60f", abs(v))
    guard let dot = full.firstIndex(of: ".") else { return full }
    var ip = Array(full[..<dot]), fp = Array(full[full.index(after: dot)...])
    let up = fp.count > digits && fp[digits] >= "5"
    var keep = Array(fp.prefix(digits))
    if up {
        var i = keep.count - 1, carry = true
        while carry && i >= 0 { if keep[i] == "9" { keep[i] = "0"; i -= 1 } else { keep[i] = Character(String(keep[i].wholeNumberValue! + 1)); carry = false } }
        if carry {
            var j = ip.count - 1
            while carry && j >= 0 { if ip[j] == "9" { ip[j] = "0"; j -= 1 } else { ip[j] = Character(String(ip[j].wholeNumberValue! + 1)); carry = false } }
            if carry { ip.insert("1", at: 0) }
        }
    }
    let body = String(ip) + (digits > 0 ? "." + String(keep) : "")
    return (v < 0 ? "-" : "") + body
}

// MARK: - Weight: where it is heading (weightGuidance) and its sheet (paintPlanWeightSheet)

/// The one line about weight the app says, wherever it says it: the block's target rate
/// (weightTargetFor, with the cut rules), the trend of the last 28 days' weigh-ins
/// (weightTrend), and Build › Weight's sheet: Now, Last 3 weeks, This block wants, why, the last
/// five weigh-ins, and the figure to save.
public struct WeightGuidance: Equatable {
    public struct Target: Equatable {
        public var lo: Double, hi: Double
        public var type: String?
        public var deload = false, dietBreak = false, cut = false, recomp = false
        public var why: String?
    }
    public let target: Target
    public let latest: Double?
    public let enough: Bool
    public let perWeek: Double?
    /// unknown, low, on or high.
    public let status: String
    public let band: String
    public let big: String
    public let small: String
    /// The sheet's three lines (label, value).
    public let lines: [(String, String)]
    public let why: String
    /// "14 Jun 65.5 · 18 May 65.9 · 19 Mar 66.4", newest first.
    public let recent: String?
    /// The figure the sheet opens at ("65.5"), or nil with no weigh-ins.
    public let start: String?
    /// cutDueFor's answer for this block, kept the first time it is known (settings:weightPhase).
    public let phaseWrite: (key: String, value: JSONValue)?

    public static func == (a: WeightGuidance, b: WeightGuidance) -> Bool {
        a.target == b.target && a.big == b.big && a.small == b.small && a.band == b.band && a.why == b.why && a.recent == b.recent
            && a.lines.map { $0.0 + "=" + $0.1 } == b.lines.map { $0.0 + "=" + $0.1 }
    }

    static let hold = (lo: -0.25, hi: 0.25)
    static let targets: [String: (lo: Double, hi: Double)] = ["muscle": (0.25, 0.5), "strength": (0, 0.25)]
    static let cutBF = ["male": 20.0, "female": 30.0]
    static let cutGainPct = 5.0, cutLookbackDays = 180
    static let cutRate: [String: (lo: Double, hi: Double)] = ["strength": (-0.7, -0.5), "base": (-0.5, 0)]
    public static let phaseKey = "settings:weightPhase"
    static let fitDays = 28, fitMinPoints = 4, fitMinSpan = 10

    /// fmtShortDate: "14 Jun" (en-GB, so September is "Sept").
    static func shortDate(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return d }
        return "\(p[2]) " + ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"][p[1] - 1]
    }

    /// cutSignal: body fat at or over the line, or weight 5 % above its six-month low.
    static func cutSignal(day: AppDay, records: RecordBag, content: EngineContent, weighIns: [(date: String, weight: Double)]) -> (due: Bool, known: Bool, why: String?) {
        let today = day.today
        let sex = records.string("settings:strengthStandardSex") ?? "male"
        let bf = Pillars(day: day, records: records, content: content).bodyFat(today)
        let limit = cutBF[sex] ?? cutBF["male"]!
        if let bf, bf >= limit { return (true, true, "body fat reads \(JS.str(bf))%, at or over \(JS.str(limit))%") }
        let from = Day.shift(today, -cutLookbackDays)
        let pts = weighIns.filter { $0.date >= from && $0.date <= today }
        if pts.count >= 6 {
            // rollingWeights: the seven-day average around each weigh-in.
            let roll = pts.indices.map { i -> (date: String, weight: Double) in
                let f = Day.shift(pts[i].date, -6)
                let win = pts[0...i].filter { $0.date >= f }
                return (pts[i].date, win.reduce(0) { $0 + $1.weight } / Double(win.count))
            }
            var low = roll[0]
            for r in roll where r.weight < low.weight { low = r }
            let up = (roll[roll.count - 1].weight / low.weight - 1) * 100
            if up >= cutGainPct { return (true, true, "weight is \(exactFixed(up, 1))% above its low on \(shortDate(low.date))") }
            return (false, true, nil)
        }
        return (false, bf != nil, nil)
    }

    /// fitWeightTrend: the least-squares slope in kg a week, and the days the points span.
    static func fit(_ pts: [(date: String, weight: Double)]) -> (span: Int, perWeek: Double?) {
        guard pts.count >= 2 else { return (0, nil) }
        let xs = pts.map { Double(Day.between(pts[0].date, $0.date)) }, ys = pts.map(\.weight), n = Double(xs.count)
        let span = Int(JS.round(xs[xs.count - 1]))
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return (span, nil) }
        let b = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
        return (span, b * 7)
    }

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let today = day.today
        let p = PlanBridge.planner(records, content: content, today: today)
        let all = Pillars.weighIns(records).points.map { (date: $0.date, weight: $0.weight) }.sorted { $0.date < $1.date }

        // weightTargetFor(today), with cutDueFor(n).
        let pos = p.position(today)
        let type = p.blockType(today)
        let n = p.blockOrdinal(today)
        let rec = records.object(Self.phaseKey)
        var cut: (due: Bool, known: Bool, why: String?)
        var write: (key: String, value: JSONValue)? = nil
        if let kept = rec?.object("decided")?.object(String(n)) {
            cut = (kept.bool("due") == true, kept.bool("known") == true, kept.string("why"))
        } else {
            cut = Self.cutSignal(day: day, records: records, content: content, weighIns: all)
            if cut.known {
                var r = rec ?? JSONObject([])
                var dec = r.object("decided") ?? JSONObject([])
                var o = JSONObject([("due", .bool(cut.due)), ("known", .bool(true))])
                if let w = cut.why { o["why"] = .string(w) }
                dec[String(n)] = .object(o)
                r["decided"] = .object(dec)
                write = (Self.phaseKey, .object(r))
            }
        }
        phaseWrite = write
        let cuts = cut.due ? type.flatMap { Self.cutRate[$0] } : nil
        var t: Target
        if pos.isDeload {
            t = Target(lo: Self.hold.lo, hi: Self.hold.hi, type: type, deload: true, dietBreak: cuts != nil)
        } else if let c = cuts {
            t = Target(lo: c.lo, hi: c.hi, type: type, cut: true, why: cut.why)
        } else if cut.due && type == "muscle" {
            t = Target(lo: Self.hold.lo, hi: Self.hold.hi, type: type, recomp: true, why: cut.why)
        } else {
            let r = type.flatMap { Self.targets[$0] } ?? Self.hold
            t = Target(lo: r.lo, hi: r.hi, type: type)
        }
        target = t

        // weightTrend.
        let from = Day.shift(today, -Self.fitDays)
        let pts = all.filter { $0.date >= from && $0.date <= today }
        let last = all.last
        latest = last?.weight
        var per: Double? = nil
        if pts.count >= Self.fitMinPoints {
            let f = Self.fit(pts)
            if f.span >= Self.fitMinSpan { per = f.perWeek ?? 0 }
        }
        enough = per != nil
        perWeek = per

        // weightGuidance.
        let label = type.map { p.blockTypeDef($0) }.flatMap { $0.truthy ? $0["label"].text : nil } ?? ""
        let name = t.deload ? (t.dietBreak ? "Deload week (diet break)" : "Deload week")
            : type != nil ? "\(label) block" + (t.cut ? " (cut)" : t.recomp ? " (holding while a cut is due)" : "") : "This block"
        var bandText = ""
        if let w = latest {
            func kg(_ v: Double) -> String { exactFixed(abs(w * v / 100), 1) }
            bandText = t.lo == Self.hold.lo && t.hi == Self.hold.hi ? "steady weight"
                : t.lo >= 0 ? (t.lo == 0 ? "steady to +\(kg(t.hi)) kg a week" : "+\(kg(t.lo)) to +\(kg(t.hi)) kg a week")
                : t.hi < 0 ? "a loss of \(kg(t.hi))\u{2013}\(kg(t.lo)) kg a week"
                : "steady to a loss of \(kg(t.lo)) kg a week"
        }
        band = bandText
        let lname = name.lowercased()
        if let per, let w = latest {
            let pct = per / w * 100
            let st = pct < t.lo ? "low" : pct > t.hi ? "high" : "on"
            status = st
            let arrow = per > 0.05 ? "\u{2191}" : per < -0.05 ? "\u{2193}" : "\u{2192}"
            big = "\(exactFixed(w, 1)) kg \u{00B7} \(arrow) \(exactFixed(abs(per), 1))/wk"
            small = st == "on" ? "On target \u{2014} the \(lname) wants \(bandText)."
                : st == "low" ? "Below target \u{2014} the \(lname) wants \(bandText). Eat a little more."
                : "Above target \u{2014} the \(lname) wants \(bandText). Ease back a little."
        } else {
            status = "unknown"
            big = latest.map { "\(exactFixed($0, 1)) kg" } ?? "No weigh-ins yet"
            small = latest != nil ? "Weigh in a few times a week to see if eating matches the \(lname)." : "Log your weight to see what this block wants."
        }

        // paintPlanWeightSheet.
        why = t.deload ? (t.dietBreak ? "A week at maintenance in the middle of the cut \u{2014} it keeps strength and lean mass and takes the edge off hunger." : "Deload weeks hold weight \u{2014} recovery, not a cut.")
            : t.cut ? "A cut, because \(t.why ?? ""). Strength blocks are where a deficit costs least \u{2014} strength keeps climbing, only muscle gain slows. The deload is a break at maintenance, and the block after goes straight back to maintenance."
            : t.recomp ? "Holding instead of gaining, because \(t.why ?? ""). The next Strength block is the cut."
            : t.type == "muscle" ? "A small surplus is where muscle grows; a deficit costs muscle gain."
            : t.type == "strength" ? "Strength holds up either way; steady or slowly up keeps the lifts climbing."
            : "A fast change either way costs speed and power, so this block holds."
        func kgWeek(_ v: Double) -> String { (v > 0 ? "+" : v < 0 ? "\u{2212}" : "") + exactFixed(abs(v), 1) }
        lines = [("Now", latest.map { "\(exactFixed($0, 1)) kg" } ?? "\u{2014}"),
                 ("Last 3 weeks", per.map { "\(kgWeek($0)) kg/wk" } ?? "not enough weigh-ins"),
                 ("This block wants", bandText.isEmpty ? "\u{2014}" : bandText)]
        let r5 = all.suffix(5).reversed()
        recent = r5.isEmpty ? nil : r5.map { "\(Self.shortDate($0.date)) \(exactFixed($0.weight, 1))" }.joined(separator: " \u{00B7} ")
        start = latest.map { exactFixed($0, 1) }
    }

    /// Save: today's bodymetrics record, keeping the height and body fat already true.
    public static func save(_ kg: Double, day: AppDay, records: RecordBag) -> (key: String, value: JSONValue) {
        let today = day.today
        let base = records.keys(prefix: "bodymetrics:").filter { String($0.dropFirst(12)) <= today }.last.flatMap { records.object($0) }
        let o = JSONObject([("date", .string(today)), ("height", base?["height"] ?? .null), ("weight", .number(kg)), ("bodyFat", base?["bodyFat"] ?? .null)])
        return ("bodymetrics:\(today)", .object(o))
    }
}

/// The Goal editor's running starting point (index.html #runStartPanel): two questions, saved
/// as settings:runStartingPoint and a fresh settings:runProgressionStart.
public enum RunStart {
    public static let far: [(v: Double, label: String)] = [
        (0, "I\u{2019}m starting from scratch"), (1, "Under 2km \u{2014} I can jog a few minutes"),
        (3, "Around 3km, or 20\u{2013}30 minutes"), (5, "Around 5km"), (10, "10km or more"), (18, "Half marathon or beyond"),
    ]
    public static let often: [(v: Double, label: String)] = [
        (0, "Not at all"), (1, "Once or twice a week"), (3, "Three or four times"), (5, "Five or more"),
    ]
    public static let labels = [
        "beginner": "Beginner / run-walk", "consolidation": "Consolidating / post-beginner",
        "base": "Base-building / novice", "intermediate": "Intermediate", "advanced": "Advanced recreational",
    ]

    /// The saved answers, snapped to the highest option at or under each stored value.
    public static func picked(_ records: RecordBag) -> (far: Double?, often: Double?) {
        let sp = records.object("settings:runStartingPoint")
        func pick(_ opts: [(v: Double, label: String)], _ n: Double?) -> Double? {
            guard let n else { return nil }
            return opts.map(\.v).filter { $0 <= n }.last
        }
        return (pick(far, sp?.number("longestKm")), pick(often, sp?.number("perWeek")))
    }

    /// runTierFromSelfReport.
    public static func tier(_ km: Double, _ per: Double) -> String {
        if km < 2 { return "beginner" }
        if km < 5 { return "consolidation" }
        if km >= 10 && per >= 5 { return "intermediate" }
        if km >= 18 { return per == 0 ? "base" : "intermediate" }
        return per == 0 ? "consolidation" : "base"
    }

    public struct Saved { public let writes: [(key: String, value: JSONValue?)]; public let result: String }

    /// The save button: nil answers give the web's prompt and write nothing.
    public static func save(far: Double?, often: Double?, today: String) -> Saved {
        guard let km = far, let per = often else { return Saved(writes: [], result: "Answer both to set a starting point.") }
        let start: Double = km < 1 ? 0 : km < 2 ? 3 : 0
        let t = tier(km, per)
        return Saved(writes: [
            ("settings:runStartingPoint", .object(JSONObject([("longestKm", .number(km)), ("perWeek", .number(per)), ("date", .string(today))]))),
            ("settings:runProgressionStart", .object(JSONObject([("date", .string(today)), ("startLevel", .number(start))]))),
        ], result: "Starting at: \(labels[t] ?? t). Regenerate your week to apply it.")
    }
}

/// The share card (stShareCard): a 1080 x 1350 picture of a moment on a contour background, what
/// Share on Week in review and Session done hands to the share sheet.
public struct ShareCard: Equatable {
    public var seed: Int, amp: Double
    public var label: String, big: String, lines: [String]

    /// Week in review's: "Week of 8 Jun", the sessions, the bests, km and tonnes.
    public static func week(_ m: ReviewPage) -> ShareCard {
        let big = (m.planned > 0 ? "\(m.done) of \(m.planned)" : "\(m.sessions)") + "\nsessions"
        let lines = ["\(m.bestCount) \(m.bestCount == 1 ? "best" : "bests")", m.km > 0 ? "\(JS.str(m.km)) km run" : "",
                     m.tonnes > 0 ? "\(JS.str(m.tonnes)) t lifted" : ""].filter { !$0.isEmpty }
        return ShareCard(seed: 3, amp: m.allDone ? 1.4 : 1.1, label: "Week of " + ReviewPage.dm(m.start), big: big, lines: lines)
    }

    /// Session done's: a new best leads; otherwise the day and the headline. The lines are what
    /// today moved, up to three (the web runs each name into its figure; a space is kept here).
    public static func done(_ d: SessionDone, today: String) -> ShareCard {
        let lines = d.moved.prefix(3).map { "\($0.name) \($0.sub)" }
        if let b = d.rows.first(where: { $0.kind == .best }) {
            return ShareCard(seed: 1, amp: 1.4, label: "New best", big: b.text.replacingOccurrences(of: " \u{00B7} ", with: " "), lines: lines)
        }
        return ShareCard(seed: 1, amp: 1.25, label: longDay(today), big: d.headline, lines: lines)
    }

    /// en-GB { weekday: long, day: numeric, month: short } without its comma: "Wednesday 17 Jun".
    public static func longDay(_ d: String) -> String {
        let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return d }
        return "\(days[(Day.weekdayMon0(d) + 1) % 7]) \(p[2]) \(months[p[1] - 1])"
    }
}

/// Week in review on its own, once a week (__weeklyReview.tick): Sunday shows the week now
/// ending; Monday and Tuesday catch a missed Sunday. Waits, on Sunday before 5 pm, while a
/// session planned today is not logged; never for someone who has logged nothing ever.
public enum WeekReviewAuto {
    public static let types = ["strength", "run", "mobility"]

    /// The weekreview:seen:<monday> key to write as it opens, or nil when it should not open now.
    public static func due(day: AppDay, records: RecordBag) -> String? {
        let t = day.today, dow = (Day.weekdayMon0(t) + 1) % 7
        guard dow == 0 || dow == 1 || dow == 2 else { return nil }
        let dates = ReviewPage.dates(today: t)
        let key = "weekreview:seen:\(dates[0])"
        guard records[key] == nil else { return nil }
        let all = records.keys(prefix: "training:").compactMap { records.object($0) }
        if dates.last == t && hour(day) < 17 {
            let due = ["am", "pm"].compactMap { records.object("weekplan:\(t):\($0)")?.string("type") }.filter { types.contains($0) }
            if due.contains(where: { ty in !all.contains { $0.string("date") == t && $0.string("type") == ty } }) { return nil }
        }
        return all.isEmpty ? nil : key
    }

    static func hour(_ day: AppDay) -> Int {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        return cal.component(.hour, from: Date(timeIntervalSince1970: day.nowMs / 1000))
    }
}
