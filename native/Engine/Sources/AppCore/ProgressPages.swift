import Foundation
import Engine
import StoreCore

/* Progress's two pages with a chart you can read a day off: Weight and Running.

   WeightTrend   one definition of "your weight now": the mean of the weigh-ins in the seven days
                 ending on a day. The Weight page's figure and line, Plan's Weight trend tile and
                 the cut signal all read it.
   WeightPage    the Weight page: this week's average and how fast it moves (WeightGuidance's
                 four-week slope), the weigh-ins of the chosen range as dots with the seven-day
                 line through them, and the weigh-ins newest first, each one removable.
   RunningPage   easy pace at the same heart rate over eight weeks, and what Plan's goals would
                 say you could race (PlanBoard.raceNow). */

public enum WeightTrend {
    public typealias Point = (date: String, weight: Double)

    /// The mean of the weigh-ins in the seven days ending on `d`; nil with none in them.
    public static func average(_ pts: [Point], on d: String) -> Double? {
        let from = Day.shift(d, -6)
        let win = pts.filter { $0.date >= from && $0.date <= d }
        return win.isEmpty ? nil : win.reduce(0) { $0 + $1.weight } / Double(win.count)
    }

    /// rollingWeights: that average on the day of each weigh-in, oldest first (`pts` in date order).
    public static func rolling(_ pts: [Point]) -> [Point] {
        var out: [Point] = [], lo = 0, sum = 0.0
        for (i, p) in pts.enumerated() {
            sum += p.weight
            let from = Day.shift(p.date, -6)
            while pts[lo].date < from { sum -= pts[lo].weight; lo += 1 }
            out.append((p.date, sum / Double(i - lo + 1)))
        }
        return out
    }

    /// Your weight now: the average of the seven days ending on `d`, or with no weigh-in in
    /// them the average as it stood at the last one before (`thisWeek` false, `date` that weigh-in's).
    public static func now(_ pts: [Point], on d: String) -> (value: Double, thisWeek: Bool, date: String)? {
        guard let last = pts.last(where: { $0.date <= d }) else { return nil }
        if let a = average(pts, on: d) { return (a, true, last.date) }
        return average(pts, on: last.date).map { ($0, false, last.date) }
    }

    /// A weight as every screen writes it: one place, in kg or lb.
    public static func text(_ kg: Double, _ u: Units) -> String { u.lb ? Units.round1(u.shownWeight(kg)) : exactFixed(kg, 1) }
}

public struct WeightPage: Equatable {
    public enum Range: String, CaseIterable, Sendable {
        case m1 = "1M", m3 = "3M", y1 = "1Y", all = "All"
        /// The days it shows; nil for everything.
        public var days: Int? { switch self { case .m1: return 30; case .m3: return 91; case .y1: return 365; case .all: return nil } }
        public var spoken: String { switch self { case .m1: return "One month"; case .m3: return "Three months"; case .y1: return "One year"; case .all: return "All" } }
        public static let standard = Range.m3
    }
    public struct P: Equatable { public var x: Double, y: Double }
    public struct Tick: Equatable { public var y: Double; public var text: String }
    public struct Point: Equatable {
        public var date: String
        /// The weigh-in and the seven-day average on its day, in your unit.
        public var value: Double, average: Double
        /// "24 Nov · 79.1 kg"
        public var tip: String
        public var spoken: String
    }
    public struct Row: Equatable {
        /// The record's key (bodymetrics:<date>).
        public var key: String, date: String
        /// "Today", "Sun 20 Dec", "Sat 20 Dec 2025".
        public var label: String
        /// "78.2 kg"
        public var value: String
    }

    public let range: Range
    /// "78.4" and "kg": the average this week. nil with no weigh-ins.
    public let figure: String?
    public let unit: String
    public let line: String
    /// The range's weigh-ins, oldest first, and where they sit on the chart (0 to 1 each way, y down).
    public let points: [Point]
    public let dots: [P]
    public let smooth: [P]
    public let ticks: [Tick]
    /// The dates under the chart: its start, the middle (with a fortnight or more) and today.
    public let labels: [String]
    /// What the chart says with nothing to draw.
    public let empty: String?
    /// The chart in a sentence, for VoiceOver.
    public let spoken: String
    /// The range's weigh-ins, newest first.
    public let rows: [Row]
    /// "−0.3% a week · on track to lose", when you have set a body goal.
    public let bodyTrend: String?

    public static let listFirst = 7

    public init(day: AppDay, records: RecordBag, content: EngineContent, range: Range) {
        self.range = range
        let today = day.today, u = Units(records)
        unit = u.w
        let all: [WeightTrend.Point] = Pillars.weighIns(records).points.map { (date: $0.date, weight: $0.weight) }.filter { $0.date <= today }
        func fw(_ kg: Double) -> String { WeightTrend.text(kg, u) }

        // The figure: this week's average, and the four-week slope.
        let now = WeightTrend.now(all, on: today)
        figure = now.map { fw($0.value) }
        if let now {
            var s = now.thisWeek ? "Your average this week." : "Your last average, from \(TrackFmt.trackDate(now.date))."
            if let per = WeightGuidance.perWeek(all, today: today) {
                let r = JS.round(u.shownWeight(abs(per)) * 10) / 10
                s += r == 0 ? " Holding steady." : " \(per < 0 ? "Down" : "Up") \(JS.str(r)) a week."
            }
            line = s
        } else { line = "Log a weigh-in and it starts here." }

        // The range, oldest first: each weigh-in and the seven-day average on its day.
        let from = range.days.map { Day.shift(today, -$0) } ?? ""
        let roll = WeightTrend.rolling(all)
        let shown = all.indices.filter { all[$0].date > from }
        let year = today.prefix(4)
        func dated(_ d: String) -> String { TrackFmt.trackDate(d) + (d.prefix(4) == year ? "" : " " + d.prefix(4)) }
        let points: [Point] = shown.map { i in
            let v = u.shownWeight(all[i].weight), a = u.shownWeight(roll[i].weight)
            let t = fw(all[i].weight) + " " + u.w
            return Point(date: all[i].date, value: v, average: a, tip: dated(all[i].date) + " \u{00B7} " + t,
                         spoken: "\(dated(all[i].date)), \(fw(all[i].weight)) \(u.wSpoken), seven-day average \(fw(roll[i].weight))")
        }
        self.points = points
        rows = shown.reversed().map { i in
            let d = all[i].date
            return Row(key: "bodymetrics:\(d)", date: d, label: d == today ? "Today" : TrackFmt.dayLong(d) + (d.prefix(4) == year ? "" : " " + d.prefix(4)),
                       value: fw(all[i].weight) + " " + u.w)
        }

        // Geometry: time across from the first weigh-in shown to today, weight up.
        if let first = points.first {
            let span = Double(max(1, Day.between(first.date, today)))
            let vs = points.flatMap { [$0.value, $0.average] }
            var lo = vs.min()!, hi = vs.max()!
            if hi - lo < 1 { let mid = (hi + lo) / 2; lo = mid - 0.5; hi = mid + 0.5 }
            func X(_ d: String) -> Double { points.count == 1 ? 1 : Double(Day.between(first.date, d)) / span }
            func Y(_ v: Double) -> Double { 0.06 + 0.88 * (hi - v) / (hi - lo) }
            dots = points.map { P(x: X($0.date), y: Y($0.value)) }
            smooth = points.map { P(x: X($0.date), y: Y($0.average)) }
            ticks = [hi, (hi + lo) / 2, lo].map { Tick(y: Y($0), text: toFixed(JS.round($0 * 10) / 10, 1)) }
            let days = Day.between(first.date, today)
            labels = [dated(first.date)] + (days >= 14 ? [dated(Day.shift(first.date, days / 2))] : []) + (days >= 1 ? [dated(today)] : [])
            empty = nil
            let avs = points.map(\.average)
            func n(_ v: Double) -> String { toFixed(JS.round(v * 10) / 10, 1) }
            spoken = points.count == 1 ? "Weight, one weigh-in: \(points[0].spoken)"
                : "Weight, \(dated(first.date)) to \(dated(points.last!.date)), \(points.count) weigh-ins. Seven-day average from \(n(avs.first!)) to \(n(avs.last!)) \(u.wSpoken), low \(n(avs.min()!)), high \(n(avs.max()!))"
        } else {
            dots = []; smooth = []; ticks = []; labels = []
            empty = all.isEmpty ? "Fills in when you log your weight, here or from Apple Health." : "No weigh-ins in this range."
            spoken = "Weight, " + empty!
        }
        bodyTrend = records.object("settings:bodyGoal")?.string("dir") != nil
            ? MetricDetail.trendLine(Pillars(day: day, records: records, content: content).bodyTrend(),
                                     weighIns: all.filter { $0.date >= Day.shift(today, -28) }.count) : nil
    }

    /// The weigh-in nearest a place across the chart (0 to 1).
    public func nearest(_ x: Double) -> Int? {
        dots.indices.min { abs(dots[$0].x - x) < abs(dots[$1].x - x) }
    }

    /// Removing a weigh-in: the day's weight gone, its height and body fat kept, and marked so
    /// Apple Health's reading for the day is not taken again. Undo writes back what was there.
    public static let removedFlag = "weightRemoved"
    public static func removing(_ key: String, records: RecordBag) -> RecordWrite? {
        guard key.hasPrefix("bodymetrics:"), var o = records.object(key) else { return nil }
        o["weight"] = .null
        o[removedFlag] = .bool(true)
        return (key, .object(o))
    }
}

// MARK: - Running

public struct RunningPage: Equatable {
    public struct P: Equatable { public var x: Double, y: Double }
    public struct Tick: Equatable { public var y: Double; public var text: String }
    public struct Race: Equatable {
        public var name: String
        /// "26:10", or nil with no run long enough.
        public var time: String?
        /// Without a time: what it needs.
        public var needs: String?
    }
    public enum Mode: Equatable { case empty, plain, heartRate }

    public static let window = 56, minRuns = 3, minWithHeartRate = 4, minKm = 1.0
    static let races: [(name: String, km: Double)] = [("5 km", 5), ("10 km", 10), ("Half marathon", 21.0975)]

    public let mode: Mode
    /// "5:38" and "/ km".
    public let figure: String?
    public let unit: String
    public let line: String
    /// The heart rate the paces are compared at (the middle one of the runs'); nil in plain mode.
    public let atHeartRate: Double?
    /// The change along the fitted line from the first run to the last, in seconds of your pace (minus is quicker).
    public let change: Double?
    public let dots: [P]
    /// The fitted line's two ends.
    public let fit: [P]
    public let ticks: [Tick]
    public let labels: [String]
    public let spoken: String
    public let races: [Race]
    public let racesNote: String?

    /// An easy or a long run: not one of the hard kinds AutoAdjust keeps apart.
    static func easy(_ s: JSONObject) -> Bool { !AutoAdjust.hardRunTypes.contains(s.string("runType") ?? "") }

    /// A pace at the reference heart rate: speed taken to rise in step with heart rate, so a run
    /// at 150 against a reference of 140 would have been 150/140 times slower there.
    static func paceAt(_ ref: Double, pace: Double, heartRate: Double) -> Double { pace * heartRate / ref }

    /// Least squares through (x, y): the slope and the intercept. nil when the xs are all one.
    static func fitLine(_ xs: [Double], _ ys: [Double]) -> (slope: Double, at0: Double)? {
        let n = Double(xs.count)
        guard xs.count >= 2 else { return nil }
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return nil }
        let b = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
        return (b, my - b * mx)
    }

    static func clock(_ seconds: Double) -> String { let t = Whole.int(JS.round(seconds)); return "\(t / 60):" + String(format: "%02d", t % 60) }

    public init(day: AppDay, records: RecordBag) {
        let today = day.today, u = Units(records)
        unit = "/ " + u.d
        let from = Day.shift(today, -Self.window)
        let sessions = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { ($0.string("date") ?? "") != "" && ($0.string("date") ?? "") <= today }
        typealias Run = (date: String, pace: Double, hr: Double?)
        let runs: [Run] = sessions.filter { s in
            s.string("type") == "run" && (s.string("date") ?? "") > from && (s.number("distanceKm") ?? 0) >= Self.minKm && (s.number("durationMin") ?? 0) > 0 && Self.easy(s)
        }.map { s in (s.string("date")!, s.number("durationMin")! * 60 / s.number("distanceKm")!, s.number("avgHR").flatMap { $0 > 0 ? $0 : nil }) }
            .sorted { $0.date < $1.date }

        // Race estimates: Plan's own.
        var rs: [Race] = [], onlyEasy = false, any = false
        for r in Self.races {
            if let e = PlanBoard.raceNow(sessions, today: today, km: r.km) {
                rs.append(Race(name: r.name, time: Goals.timeText(e.now), needs: nil)); any = true; onlyEasy = e.easy
            } else {
                rs.append(Race(name: r.name, time: nil, needs: u.text("Needs a timed run of \(JS.str(PlanBoard.raceLeast(r.km))) km or more")))
            }
        }
        races = rs
        racesNote = any ? "From your best run of the last eight weeks." + (onlyEasy ? " Easy runs only, so race day should be faster." : "") : nil

        guard runs.count >= Self.minRuns else {
            mode = .empty; figure = nil; atHeartRate = nil; change = nil; dots = []; fit = []; ticks = []; labels = []
            line = runs.isEmpty ? "Log easy runs with a distance and a time, and the pace shows here."
                : "\(runs.count) easy run\(runs.count == 1 ? "" : "s") in eight weeks. Three give it a line."
            spoken = "Running pace, " + line
            return
        }
        let withHR = runs.filter { $0.hr != nil }
        var pts: [(date: String, pace: Double)]
        if withHR.count >= Self.minWithHeartRate {
            let hrs = withHR.map { $0.hr! }.sorted()
            let ref = JS.round(hrs.count % 2 == 1 ? hrs[hrs.count / 2] : (hrs[hrs.count / 2 - 1] + hrs[hrs.count / 2]) / 2)
            atHeartRate = ref
            pts = withHR.map { ($0.date, Self.paceAt(ref, pace: $0.pace, heartRate: $0.hr!)) }
            mode = .heartRate
        } else {
            atHeartRate = nil
            pts = runs.map { ($0.date, $0.pace) }
            mode = .plain
        }
        // In your unit (per km or per mile).
        pts = pts.map { ($0.date, u.mi ? $0.pace * Units.kmPerMi : $0.pace) }
        let xs = pts.map { Double(Day.between(from, $0.date)) }, ys = pts.map(\.pace)
        let f = Self.fitLine(xs, ys)
        let spanDays = xs.last! - xs.first!
        var ch: Double? = nil
        if let f, spanDays >= 7 { ch = JS.round(f.slope * spanDays) }
        change = ch
        let weeks = max(1, Whole.int(JS.round(spanDays / 7)))
        let over = "\(weeks) week\(weeks == 1 ? "" : "s")"
        let moved = ch.map { $0 == 0 ? "level over \(over)" : "\(JS.str(abs($0))) s \($0 < 0 ? "quicker" : "slower") in \(over)" }
        if mode == .heartRate {
            // The figure: where the line stands at the last run.
            let nowPace = f.map { $0.at0 + $0.slope * xs.last! } ?? ys.reduce(0, +) / Double(ys.count)
            figure = Self.clock(nowPace)
            line = moved.map { "Same heart rate, \($0)." } ?? "Easy pace at the same heart rate. A week of runs gives it a direction."
        } else {
            figure = Self.clock(ys.reduce(0, +) / Double(ys.count))
            let n = withHR.count
            line = "Your average easy pace" + (moved.map { ", \($0)." } ?? ".") + " \(Self.minWithHeartRate) runs with heart rate compare like with like (\(n) so far)."
        }

        // Geometry: eight weeks across, slower up.
        var lo = ys.min()!, hi = ys.max()!
        if let f { for x in [xs.first!, xs.last!] { lo = min(lo, f.at0 + f.slope * x); hi = max(hi, f.at0 + f.slope * x) } }
        if hi - lo < 10 { let mid = (hi + lo) / 2; lo = mid - 5; hi = mid + 5 }
        let w = Double(Self.window)
        func Y(_ v: Double) -> Double { 0.08 + 0.84 * (hi - v) / (hi - lo) }
        dots = pts.indices.map { P(x: xs[$0] / w, y: Y(ys[$0])) }
        fit = f.map { f in [xs.first!, xs.last!].map { P(x: $0 / w, y: Y(f.at0 + f.slope * $0)) } } ?? []
        ticks = [hi, lo].map { Tick(y: Y($0), text: Self.clock($0)) }
        labels = [TrackFmt.trackDate(Day.shift(from, 1)), TrackFmt.trackDate(today)]
        spoken = "Easy pace\(mode == .heartRate ? " at the same heart rate" : ""), \(pts.count) runs in eight weeks, from \(Self.clock(ys.first!)) to \(Self.clock(ys.last!)) a \(u.mi ? "mile" : "kilometre")" + (moved.map { ", " + $0 } ?? "")
    }
}

/// Made-up weigh-ins and runs for the screenshots.
public enum ProgressDemo {
    /// Three months of weigh-ins drifting down, four or five a week.
    public static func weighIns(day: AppDay) -> [RecordWrite] {
        var out: [RecordWrite] = []
        for ago in stride(from: 96, through: 0, by: -1) where ago % 7 != 3 && ago % 5 != 4 {
            let d = Day.shift(day.today, -ago)
            let wobble = Double((ago * 37) % 11 - 5) / 10
            let kg = JS.round((78.3 + Double(ago) * 0.045 + wobble * 0.7) * 10) / 10
            out.append(("bodymetrics:\(d)", .object(JSONObject([("date", .string(d)), ("height", .number(178)), ("weight", .number(kg)), ("bodyFat", .null)]))))
        }
        return out
    }
    /// Eight weeks of easy and long runs getting quicker at the same heart rate, and one tempo.
    public static func runs(day: AppDay) -> [RecordWrite] {
        var out: [RecordWrite] = []
        let agos = [54, 51, 47, 44, 40, 37, 33, 30, 26, 23, 19, 16, 12, 9, 5, 2]
        for (i, ago) in agos.enumerated() {
            let d = Day.shift(day.today, -ago), ts = day.nowMs - Double(ago) * 864e5
            let long = i % 4 == 3, tempo = ago == 12
            let km: Double = tempo ? 8 : long ? 12 : 6
            let hr: Double = tempo ? 168 : 138 + Double((i * 5) % 9)
            // 5:52 a km at 142 to begin with, about 14 s quicker by the end.
            let at142 = 352 - 14 * Double(54 - ago) / 52 + Double((i * 7) % 5 - 2)
            let pace = tempo ? 305 : at142 * 142 / hr
            let min = JS.round(pace * km / 60 * 10) / 10
            out.append(("training:\(d):\(JS.str(ts))", .object(JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("run")), ("timestamp", .number(ts)),
                ("runType", .string(tempo ? "tempo" : long ? "long" : "easy")), ("distanceKm", .number(km)), ("durationMin", .number(min)), ("avgHR", .number(hr)), ("notes", .string(""))]))))
        }
        return out
    }
}
