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
        /// The logged session it is, for its page and its score.
        public var timestamp: String? = nil
    }
    public struct Row: Equatable {
        public var name: String
        public var bits: [Bit]
        public var today: Bool
    }
    public let title: String
    public let average: Int?
    public let averageTone: Tone?
    /// "average score, 3 sessions", "Still to come" or "Fills in as you log sessions".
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
        let kinds: [String: (String, String)] = ["strength": ("strength", "Lift"), "run": ("run", "Run"), "cardio": ("run", "Cardio"), "mobility": ("mobility", "Mobility")]
        // Planned and done are matched as Train and Plan's tile match them (WeekCount), so a lift
        // done in place of a run does not count as the run.
        let count = WeekCount(dates, today: today, records: records)
        var scores: [Int] = []
        var rows: [Row] = []
        for (i, d) in dates.enumerated() {
            let done = sessions.filter { $0.string("date") == d }
                .sorted { ($0.number("timestamp") ?? 0) < ($1.number("timestamp") ?? 0) }
            var sc = perf[d] ?? []
            let past = d < today, isToday = d == today
            var bits: [Bit] = []
            for sn in done {
                let ty = sn.string("type") ?? "strength"
                let k = kinds[ty] ?? kinds["strength"]!
                var p: Performance.Score? = nil
                if ty == "run" || ty == "strength", let j = sc.firstIndex(where: { $0.kind == (ty == "run" ? "run" : "lift") }) { p = sc.remove(at: j) }
                if let p { scores.append(p.score) }
                bits.append(Bit(kind: k.0, text: k.1, score: p?.score, tone: p.map { Self.tone($0.score) }, state: nil, timestamp: TrackHistory.row(sn).timestamp))
            }
            for w in count.watched(on: d) { bits.append(Bit(kind: "sport", text: SessionPlan.title(w.block), score: nil, tone: nil, state: nil)) }
            for w in count.left(on: d) {
                let sport = w.block.string("type") == "sport" || w.block.object("details")?.string("sport") != nil
                let k = sport ? ("sport", SessionPlan.title(w.block)) : kinds[w.kind] ?? kinds["strength"]!
                bits.append(Bit(kind: k.0, text: "\(k.1) \u{00B7} " + (past ? "missed" : isToday ? "today" : "planned"), score: nil, tone: nil, state: past ? "missed" : "ahead"))
            }
            let dn = Int(d.suffix(2)) ?? 0
            rows.append(Row(name: "\(dn) \(Self.names[i])", bits: bits, today: isToday))
        }
        let avg = scores.isEmpty ? nil : Whole.int(JS.round(Double(scores.reduce(0, +)) / Double(scores.count)))
        title = "Week \(w)" + (dl ? " \u{00B7} easy week" : "")
        average = avg
        averageTone = avg.map(Self.tone)
        summary = avg != nil ? "average score, \(scores.count) session\(scores.count == 1 ? "" : "s")" : (first > today ? "Still to come" : "Fills in as you log sessions")
        let due = count.done + count.missed
        self.kept = due > 0 ? "\(count.done) of \(due) planned done" : nil
        self.rows = rows
    }
}

/// The weight lines' toFixed (AppCore's toFixed is the exact one now).
func exactFixed(_ v: Double, _ digits: Int) -> String { toFixed(v, digits) }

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
            // rollingWeights: the seven-day average on the day of each weigh-in (WeightTrend, the one definition).
            let roll = WeightTrend.rolling(pts)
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
        let span = Whole.int(JS.round(xs[xs.count - 1]))
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return (span, nil) }
        let b = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
        return (span, b * 7)
    }

    /// weightTrend: kg a week over the last four weeks, from four weigh-ins or more spanning ten
    /// days or more; nil with fewer. The Weight page's "Down 0.3 a week" reads it too.
    public static func perWeek(_ all: [(date: String, weight: Double)], today: String) -> Double? {
        let from = Day.shift(today, -fitDays)
        let pts = all.filter { $0.date >= from && $0.date <= today }
        guard pts.count >= fitMinPoints else { return nil }
        let f = fit(pts)
        return f.span >= fitMinSpan ? f.perWeek ?? 0 : nil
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
        // Your own goal (Fuel's targets) wins over what the block would like: one verdict, not two.
        let own = records.object("settings:bodyGoal")?.string("dir").flatMap { d in Pillars.goalBands[d].map { (dir: d, band: $0) } }
        if let own { t = Target(lo: own.band.0, hi: own.band.1, type: type) }
        target = t

        // weightTrend.
        let last = all.last
        latest = last?.weight
        let per = Self.perWeek(all, today: today)
        enough = per != nil
        perWeek = per

        // weightGuidance.
        let label = type.map { p.blockTypeDef($0) }.flatMap { $0.truthy ? $0["label"].text : nil } ?? ""
        let name = own.map { $0.dir == "maintain" ? "goal to hold" : "goal to \($0.dir)" } ?? (t.deload ? (t.dietBreak ? "Easy week (diet break)" : "Easy week")
            : type != nil ? "\(label) block" + (t.cut ? " (cut)" : t.recomp ? " (holding while a cut is due)" : "") : "This block")
        // In kg or lb: a weight to 0.1.
        let u = Units(records)
        func fw(_ v: Double) -> String { u.lb ? Units.round1(u.shownWeight(v)) : exactFixed(v, 1) }
        var bandText = ""
        if let w = latest {
            func kg(_ v: Double) -> String { fw(abs(w * v / 100)) }
            bandText = t.lo == Self.hold.lo && t.hi == Self.hold.hi ? "steady weight"
                : t.lo >= 0 ? (t.lo == 0 ? "steady to +\(kg(t.hi)) \(u.w) a week" : "+\(kg(t.lo)) to +\(kg(t.hi)) \(u.w) a week")
                : t.hi < 0 ? "a loss of \(kg(t.hi))\u{2013}\(kg(t.lo)) \(u.w) a week"
                : "steady to a loss of \(kg(t.lo)) \(u.w) a week"
        }
        band = bandText
        // "the muscle block", "this block", "your goal to lose".
        let lname = own != nil ? "your " + name : name == "This block" ? "this block" : "the " + name.lowercased()
        if let per, let w = latest {
            let pct = per / w * 100
            let st = pct < t.lo ? "low" : pct > t.hi ? "high" : "on"
            status = st
            let arrow = per > 0.05 ? "\u{2191}" : per < -0.05 ? "\u{2193}" : "\u{2192}"
            big = "\(fw(w)) \(u.w) \u{00B7} \(arrow) \(fw(abs(per)))/wk"
            small = st == "on" ? "On target \u{2014} \(lname) wants \(bandText)."
                : st == "low" ? "Below target \u{2014} \(lname) wants \(bandText). Eat a little more."
                : "Above target \u{2014} \(lname) wants \(bandText). Ease back a little."
        } else {
            status = "unknown"
            big = latest.map { "\(fw($0)) \(u.w)" } ?? "No weigh-ins yet"
            small = latest != nil ? "Weigh in a few times a week to see if eating matches \(lname)." : "Log your weight to see what this block wants."
        }

        // paintPlanWeightSheet.
        why = own.map { o in
                o.dir == "lose" ? "Your own goal leads here, not the block. Slow is what keeps muscle and strength: up to 1% of you a week."
                    : o.dir == "gain" ? "Your own goal leads here, not the block. A small surplus is enough; faster is mostly fat."
                    : "Your own goal leads here, not the block. A quarter of a percent a week either way is steady."
            } ?? (t.deload ? (t.dietBreak ? "A week at maintenance in the middle of the cut \u{2014} it keeps strength and lean mass and takes the edge off hunger." : "Easy weeks hold weight \u{2014} recovery, not a cut.")
            : t.cut ? "A cut, because \(t.why ?? ""). Strength blocks are where a deficit costs least \u{2014} strength keeps climbing, only muscle gain slows. The easy week is a break at maintenance, and the block after goes straight back to maintenance."
            : t.recomp ? "Holding instead of gaining, because \(t.why ?? ""). The next Strength block is the cut."
            : t.type == "muscle" ? "A small surplus is where muscle grows; a deficit costs muscle gain."
            : t.type == "strength" ? "Strength holds up either way; steady or slowly up keeps the lifts climbing."
            : "A fast change either way costs speed and power, so this block holds.")
        func kgWeek(_ v: Double) -> String { (v > 0 ? "+" : v < 0 ? "\u{2212}" : "") + fw(abs(v)) }
        lines = [("Now", latest.map { "\(fw($0)) \(u.w)" } ?? "No weigh-ins yet"),
                 ("Last 4 weeks", per.map { "\(kgWeek($0)) \(u.w)/wk" } ?? "Too few weigh-ins"),
                 (own != nil ? "Your goal wants" : "This block wants", bandText.isEmpty ? "Shows once you weigh in" : bandText)]
        let r5 = all.suffix(5).reversed()
        recent = r5.isEmpty ? nil : r5.map { "\(Self.shortDate($0.date)) \(fw($0.weight))" }.joined(separator: " \u{00B7} ")
        start = latest.map { fw($0) }
    }

    public enum Check: Equatable { case fine, refuse(String), sure(String) }
    /// A typo caught before it is saved: nobody weighs 8 kg, and a tenth off your last is asked twice.
    public static func check(_ kg: Double, last: Double?, units u: Units) -> Check {
        guard kg.isFinite, kg >= 30, kg <= 300 else { return .refuse("That does not read as a body weight") }
        if let last, last > 0, abs(kg / last - 1) > 0.1 {
            return .sure("That is \(u.weight(JS.round(abs(kg - last) * 10) / 10)) \(kg > last ? "over" : "under") your last. Tap again to save it")
        }
        return .fine
    }

    /// Save: today's bodymetrics record, with the height already true. Body fat only when it was
    /// read today: an old reading is not today's.
    public static func save(_ kg: Double, day: AppDay, records: RecordBag) -> (key: String, value: JSONValue) {
        let today = day.today
        let base = records.keys(prefix: "bodymetrics:").filter { String($0.dropFirst(12)) <= today }.last.flatMap { records.object($0) }
        let o = JSONObject([("date", .string(today)), ("height", base?["height"] ?? .null), ("weight", .number(kg)), ("bodyFat", records.object("bodymetrics:\(today)")?["bodyFat"] ?? .null)])
        return ("bodymetrics:\(today)", .object(o))
    }
}

/// The Goal editor's running starting point (index.html #runStartPanel): two questions, saved
/// as settings:runStartingPoint and a fresh settings:runProgressionStart.
public enum RunStart {
    public static let far: [(v: Double, label: String)] = [
        (0, "I\u{2019}m starting from scratch"), (1, "Under 2km. I can jog a few minutes"),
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
    /// Set by `stamped`: which colours it wears, the sessions logged so far, the day.
    public var kind = "strength", number = 0, date = ""

    /// Week in review's: "Week of 8 Jun", the sessions, the bests, km and tonnes.
    public static func week(_ m: ReviewPage) -> ShareCard {
        let big = (m.planned > 0 ? "\(m.done) of \(m.planned)" : "\(m.sessions)") + "\nsessions"
        let lines = [m.bestCount > 0 ? "\(m.bestCount) \(m.bestCount == 1 ? "best" : "bests")" : "", m.km > 0 ? m.units.text("\(JS.str(m.km)) km run") : "",
                     m.tonnes > 0 ? "\(m.lifted.big)\(m.units.lb ? "k lb" : " t") lifted" : ""].filter { !$0.isEmpty }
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
