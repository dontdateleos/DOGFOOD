import Foundation
import Engine
import StoreCore

/* Track's own pages, as the old app's Studio look has them.

   MetricDetail (the Progress detail page, #s2detail): a Trends row opens it. The figure with this
   week against last (headline), Daily or Weekly, the trend chart (renderTrendChart and
   drawTrendChart: a date axis, five gridlines, at most six date labels, gaps over nine days
   dotted), the body-fat note, and on Charge what has been moving the score over the last seven
   mornings (renderScoreDrivers).

   WorkoutPage (__s2workout): one workout with its numbers, each lift against last time, the
   notes, Edit (the log sheet on the session, logTarget) and Delete.
   LiftPage (__s2lift), LiftIndex (__s2lifts: every logged lift, with a search) and
   BlockHistory (__s2blocks, renderBlockHistory). */

// MARK: - Dates and numbers, as Track writes them

public enum TrackFmt {
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let gbMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// trackDate: "12 Dec" for a day, "Oct" for a month.
    public static func trackDate(_ d: String) -> String {
        let p = d.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count >= 2, (1...12).contains(p[1]) else { return d }
        return p.count >= 3 ? "\(p[2]) \(months[p[1] - 1])" : months[p[1] - 1]
    }
    /// dstr: "Mon 15 Jun" (en-GB, so September is "Sept").
    public static func dayLong(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, Day.number(d) != nil else { return d }
        return "\(weekdays[Day.weekdayMon0(d)]) \(p[2]) \(gbMonths[p[1] - 1])"
    }
    /// r1: one place, as a JS number prints.
    public static func r1(_ v: Double) -> String { JS.str(JS.round(v * 10) / 10) }
    /// fmtPts: "+3", "−5", "0".
    public static func pts(_ p: Double) -> String { let r = JS.round(p); return r > 0 ? "+\(JS.str(r))" : r < 0 ? "\u{2212}\(JS.str(-r))" : "0" }

    /// Local epoch ms for a date and a time of day ("2026-06-17", 22, 30).
    static func localMs(_ d: String, _ h: Int, _ m: Int, _ tz: TimeZone) -> Double? {
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: h, minute: m)).map { $0.timeIntervalSince1970 * 1000 }
    }
}

// MARK: - The chart on a detail page

/* drawTrendChart's geometry, worked out here so the screen only draws it. */
public struct TrendChart: Equatable {
    public struct Tick: Equatable { public var y: Double; public var text: String }
    public struct Label: Equatable { public var x: Double; public var text: String; public var anchor: String }
    public struct P: Equatable { public var x: Double; public var y: Double }
    public static let height = 200.0, padL = 34.0, padR = 8.0, padT = 10.0, padB = 24.0
    public static let labelGap = 46.0
    public var width: Double
    public var ticks: [Tick]
    public var line: [P]
    /// Stretches of more than nine days with nothing logged, drawn dotted over the line.
    public var gaps: [(P, P)]
    public var labels: [Label]
    /// The provisional body-fat band, as a closed outline.
    public var band: [P]
    public var baseline: Double

    public static func == (a: TrendChart, b: TrendChart) -> Bool {
        a.width == b.width && a.ticks == b.ticks && a.line == b.line && a.labels == b.labels && a.band == b.band
            && a.gaps.map { [$0.0, $0.1] } == b.gaps.map { [$0.0, $0.1] }
    }

    /// trendTimeOf: a point's place on the time axis (YYYY-MM-DD, optionally THH:MM).
    static func time(_ x: String, _ tz: TimeZone) -> Double? {
        let parts = x.split(separator: "T")
        guard let d = parts.first else { return nil }
        var h = 0, m = 0
        if parts.count > 1 {
            let hm = parts[1].split(separator: ":").compactMap { Int($0) }
            guard hm.count == 2 else { return nil }
            h = hm[0]; m = hm[1]
        }
        return TrackFmt.localMs(String(d), h, m, tz)
    }

    /// A line to reach, dashed across the chart (a lift's goal, cardio's 150 minutes).
    public var goal: Tick? = nil

    public init?(points: [MetricDetail.Point], width w0: Double, band bandRange: (low: Double, high: Double)? = nil, goal aim: (value: Double, label: String)? = nil, roomAtStart: Bool = false, timeZone tz: TimeZone) {
        guard points.count >= 2 else { return nil }
        let w = max(220, w0)
        width = w
        let innerW = w - Self.padL - Self.padR, innerH = Self.height - Self.padT - Self.padB
        let ys = points.map(\.y)
        let lo = min(bandRange.map { ys.min()! + $0.low } ?? ys.min()!, aim?.value ?? .infinity), hi = max(bandRange.map { ys.max()! + $0.high } ?? ys.max()!, aim?.value ?? -.infinity)
        let span = (hi - lo) != 0 ? hi - lo : max(1, abs(hi) * 0.1)
        let pad = span * 0.12
        let yMin = lo >= 0 ? max(0, lo - pad) : lo - pad, yMax = hi + pad
        let times = points.map { Self.time($0.x, tz) }
        let dated = times.allSatisfy { $0 != nil }
        let tMin = dated ? times.map { $0! }.min()! : 0
        let tSpan = dated ? times.map { $0! }.max()! - tMin : 0
        func X(_ i: Int) -> Double {
            (dated && tSpan > 0) ? Self.padL + innerW * (times[i]! - tMin) / tSpan : Self.padL + innerW * Double(i) / Double(points.count - 1)
        }
        func Y(_ v: Double) -> Double { Self.padT + innerH * (1 - (v - yMin) / (yMax - yMin)) }
        func f1(_ v: Double) -> Double { JS.round(v * 10) / 10 }   // the path's toFixed(1)
        line = points.indices.map { P(x: f1(X($0)), y: f1(Y(points[$0].y))) }
        baseline = f1(Self.padT + innerH)
        goal = aim.map { Tick(y: f1(Y($0.value)), text: $0.label) }
        var gs: [(P, P)] = []
        if dated {
            for i in 1..<points.count where times[i]! - times[i - 1]! >= 9 * 86_400_000 { gs.append((line[i - 1], line[i])) }
        }
        gaps = gs
        if let b = bandRange {
            band = points.indices.map { P(x: f1(X($0)), y: f1(Y(points[$0].y + b.high))) }
                + points.indices.reversed().map { P(x: f1(X($0)), y: f1(Y(points[$0].y + b.low))) }
        } else { band = [] }
        let fr = [0, 0.25, 0.5, 0.75, 1.0]
        var dp = 0
        while dp < 3 && Set(fr.map { toFixed(yMax - (yMax - yMin) * $0, dp) }).count < fr.count { dp += 1 }
        ticks = fr.map { Tick(y: f1(Self.padT + innerH * $0), text: toFixed(yMax - (yMax - yMin) * $0, dp)) }
        var keep = Set<Int>(), lastX = Double.infinity
        for i in stride(from: points.count - 1, through: 0, by: -1) {
            let x = X(i)
            if i == points.count - 1 || lastX - x >= Self.labelGap * (lastX >= w - Self.padR - 1 ? 1.5 : 1) { keep.insert(i); lastX = x }
        }
        labels = points.indices.filter { keep.contains($0) }.map { i in
            let x = X(i)
            return Label(x: f1(x), text: TrackFmt.trackDate(String(points[i].x.prefix(10))),
                         anchor: x <= Self.padL + 1 ? "start" : (x >= w - Self.padR - 1 ? "end" : "middle"))
        }
        // A lift's and cardio's line: the first date sets from the left edge, so the next needs more room.
        if roomAtStart, labels.count > 2, labels[0].anchor == "start", labels[1].x - labels[0].x < Self.labelGap * 1.5 { labels.remove(at: 1) }
    }
}

// MARK: - The metric detail page

public struct MetricDetail {
    public enum Period: String, CaseIterable { case daily, weekly }
    public struct Point: Equatable { public var x: String; public var y: Double; public init(x: String, y: Double) { self.x = x; self.y = y } }
    public struct Driver: Equatable {
        public var label: String, pts: String
        /// The bar's length, 0 to 1, against the biggest mover (at least 4 points).
        public var bar: Double
        public var negative: Bool
        public var sub: String?
        public var fix: String?
    }
    public struct Drivers: Equatable { public var dropping: [Driver]; public var holding: [Driver] }

    public static let bodyFatBand = (low: -6.6, high: 4.6)
    public static let bodyFatNote = "Shaded band = provisional uncertainty range (-6.6 to +4.6 pts) from a study comparing hand-to-foot BIA scales against DEXA. Not calibrated to your specific unit or body \u{2014} check against a real DEXA reading if you ever get one."
    /// The body trend as a line: the weekly change against the goal's band (settings:bodyGoal),
    /// or what it still needs (four weigh-ins over ten days or more, in the last four weeks).
    public static func trendLine(_ t: Pillars.BodyTrend, weighIns n: Int) -> String {
        guard let pct = t.pct else {
            return "Needs 4 weigh-ins over 10 days or more in the last 4 weeks (\(n) so far)."
        }
        let r = JS.round(pct * 10) / 10
        let fig = (r < 0 ? "\u{2212}" : r > 0 ? "+" : "") + JS.str(abs(r)) + "% a week"
        let band = Pillars.goalBands[t.goal] ?? Pillars.goalBands["maintain"]!
        let words: String
        switch t.goal {
        case "lose": words = pct > band.1 ? "slower than your goal to lose" : pct < band.0 ? "faster than your goal to lose" : "on track to lose"
        case "gain": words = pct < band.0 ? "slower than your goal to gain" : pct > band.1 ? "faster than your goal to gain" : "on track to gain"
        default: words = pct > band.1 ? "drifting up from your goal to hold" : pct < band.0 ? "drifting down from your goal to hold" : "holding steady"
        }
        return fig + " \u{00B7} " + words
    }

    static let labels: [TrackScreen.Metric: String] = [.charge: "Charge", .restingHR: "Resting HR", .sleepHrs: "Sleep", .sleepDebt: "Sleep debt", .weight: "Weight", .bodyFat: "Body fat %"]

    public let metric: TrackScreen.Metric
    public let period: Period
    public let title: String
    public let points: [Point]
    /// The figure ("12 / 100", "53") and its unit ("bpm"; nil for Charge, whose unit is in the figure).
    public let big: String?
    public let unit: String?
    public let delta: TrackScreen.Delta?
    public let captions: [String]
    public let note: String?
    /// What the chart says when there is no line to draw.
    public let empty: String?
    public let drivers: Drivers?
    /// Weight only: the body trend under the chart ("\u{2212}0.3% a week \u{00B7} on track to lose"), moved here from Fuel.
    public let trend: String?
    /// What the chart is read out as (its aria-label).
    public let spoken: String
    let timeZone: TimeZone

    public init(day: AppDay, records: RecordBag, content: EngineContent, metric k: TrackScreen.Metric, period: Period, readings: Readings? = nil) {
        metric = k; self.period = period; timeZone = day.timeZone
        let u = Units(records)
        let m = TrackScreen.meta(k, units: u)
        title = m.name
        let known = k == .charge ? readings ?? Readings(day: day, records: records, content: content) : readings
        let track = TrackScreen(day: day, records: records, content: content, readings: known)
        // headline(): the latest figure and how it moved on last month.
        let v = track.series[k] ?? []
        if let last = v.last, TrackScreen.averaged.contains(k), let row = track.rows.first(where: { $0.key == k.rawValue }), !row.spark.isEmpty {
            // Charge, resting HR and sleep lead with the 28-day average Trends shows, beside the change that belongs to it.
            let month = (track.dated[k] ?? []).contains { $0.date > Day.shift(day.today, -28) && $0.date <= day.today }
            big = month ? row.value + (k == .charge ? " " + m.unit : "") : k == .sleepHrs ? TrackScreen.hoursText(last, clock: true) : TrackFmt.r1(last) + (k == .charge ? " " + m.unit : "")
            unit = k == .restingHR ? m.unit : nil
            delta = month ? row.delta : nil
            captions = [(month ? "28-day average" : "Latest") + (delta == nil ? "" : " \u{00B7} vs last month")]
        } else if let last = v.last {
            // Weight reads as the weigh-in form does (Units.round1 / toFixed), so one screen never shows 65.5 and 65.6.
            big = k == .sleepDebt ? TrackScreen.hoursText(last, clock: true) : k == .weight ? (u.lb ? Units.round1(last) : exactFixed(last, 1)) : TrackFmt.r1(last) + (k == .charge ? " " + m.unit : "")
            unit = k == .charge || k == .sleepDebt ? nil : m.unit
            // The change its row on Trends shows, the last 28 days against the 28 before; until there is
            // a month to compare, this week against last.
            var d = track.rows.first { $0.key == k.rawValue }?.delta
            let byMonth = d != nil
            if d == nil, let dd = track.weekDelta(k), abs(dd) >= 0.05 {
                let a = abs(dd)
                d = .init(text: (dd > 0 ? "\u{2191} " : "\u{2193} ") + (a >= 10 ? JS.str(JS.round(a)) : TrackFmt.r1(a)), good: m.good != 0 && ((dd > 0) == (m.good > 0)))
            }
            delta = d
            if k == .sleepDebt {
                let need = Pillars.sleepNeedWords(records)
                captions = ["Sleep debt over the last 14 days", "Hours of sleep owed against \(need.hours) h a night. A long night pays back half.\(need.learning)"]
            } else {
                captions = [m.name + (d == nil ? "" : byMonth ? " \u{00B7} vs last month" : " \u{00B7} vs last week")]
            }
        } else { big = nil; unit = nil; delta = nil; captions = [] }
        note = k == .bodyFat ? Self.bodyFatNote : nil
        trend = k == .weight && records.object("settings:bodyGoal")?.string("dir") != nil ? Self.trendLine(Pillars(day: day, records: records, content: content).bodyTrend(),
                                              weighIns: Pillars.weighIns(records).points.filter { $0.date >= Day.shift(day.today, -28) && $0.date <= day.today }.count) : nil

        // renderTrendChart's points, then aggregatePoints.
        var pts: [Point] = []
        let entries = records.keys(prefix: "entry:").compactMap { records.object($0) }
        var rd: Readings? = nil
        switch k {
        case .charge:
            let r = known!
            rd = r
            if r.sr.available {
                let series = r.sr.shownSeries
                for d in series.keys.sorted() {
                    let e = records.object("entry:\(d)")
                    let wake = e?["wakeClock"]?.string ?? "07:00"
                    pts.append(Point(x: "\(d)T\(wake)", y: series[d]!))
                    if period == .daily {
                        let c = d == day.today ? r.charge : Self.eveningCharge(d, start: series[d]!, readings: r)
                        if let c, c.spent > 0 {
                            var at = "\(d)T22:30"
                            if d == day.today {
                                var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
                                let cc = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: day.nowMs / 1000))
                                at = String(format: "%@T%02d:%02d", d, cc.hour!, cc.minute!)
                            }
                            pts.append(Point(x: at, y: c.charge))
                        }
                    }
                }
                if period != .daily { pts = pts.map { Point(x: String($0.x.prefix(10)), y: $0.y) } }
            }
        case .restingHR:
            pts = entries.compactMap { e in e["restingHR"].flatMap { $0.isNull ? nil : $0.lenientNumber }.map { Point(x: e.string("date") ?? "", y: $0) } }
        case .sleepHrs:
            pts = entries.compactMap { e in e["durationHrs"].flatMap { $0.isNull ? nil : $0.lenientNumber }.map { Point(x: e.string("date") ?? "", y: $0) } }
        case .sleepDebt:
            pts = (track.dated[.sleepDebt] ?? []).map { Point(x: $0.date, y: $0.v) }
        case .weight, .bodyFat:
            for key in records.keys(prefix: "bodymetrics:") {
                guard let b = records.object(key), let val = b[k == .weight ? "weight" : "bodyFat"], !val.isNull, let n = val.lenientNumber else { continue }
                pts.append(Point(x: String(key.dropFirst(12)), y: k == .weight ? u.shownWeight(n) : n))
            }
        }
        // Day by day, the last three months: years of mornings in one line is a smudge.
        if period == .daily {
            let from = Day.shift(day.today, -92), near = pts.filter { String($0.x.prefix(10)) > from }
            if near.count >= 2 { pts = near }
        }
        let agg = Self.aggregate(pts, period)
        points = agg
        let body = k == .weight || k == .bodyFat
        empty = agg.count >= 2 ? nil : (body && agg.isEmpty ? "Fills in when you log your \((Self.labels[k] ?? "").lowercased()): Settings \u{203A} Devices & recovery \u{203A} Body metrics, or Apple Health."
            : agg.count == 1 ? "One reading so far. A second gives it a direction." : "Fills in after 2 readings.")
        func round(_ y: Double) -> String { JS.str(abs(y) >= 100 ? JS.round(y) : JS.round(y * 10) / 10) }
        // Short: where it started, where it is, and how far it went.
        if let a = agg.first, let z = agg.last, agg.count >= 2 {
            let ys = agg.map(\.y)
            spoken = "\(Self.labels[k] ?? title), \(TrackFmt.trackDate(String(a.x.prefix(10)))) to \(TrackFmt.trackDate(String(z.x.prefix(10)))): from \(round(a.y)) to \(round(z.y)), low \(round(ys.min()!)), high \(round(ys.max()!))"
        } else { spoken = "\(Self.labels[k] ?? title), \(empty ?? "")" }
        drivers = k == .charge ? rd.flatMap(Self.drivers) : nil
    }

    /// aggregatePoints: weekly means (Monday keys), to two places.
    static func aggregate(_ pts: [Point], _ period: Period) -> [Point] {
        guard period == .weekly, !pts.isEmpty else { return pts }
        var buckets: [String: [Double]] = [:]
        for p in pts { buckets[Day.weekStart(String(p.x.prefix(10))), default: []].append(p.y) }
        return buckets.keys.sorted().map { k in
            let b = buckets[k]!
            return Point(x: k, y: JS.round(b.reduce(0, +) / Double(b.count) * 100) / 100)
        }
    }

    /// computeCharge for a past day, read at 22:30: what the day left.
    static func eveningCharge(_ d: String, start: Double, readings r: Readings) -> Charge.Result? {
        let records = r.records, content = r.content, tz = r.day.timeZone
        guard let at = TrackFmt.localMs(d, 22, 30, tz) else { return nil }
        let inp = r.inputs
        let e = inp.entries[d]
        let entry = e.map { Readings.chargeEntry($0, d, inp.sessions) }
        let usual = (1...14).compactMap { inp.entries[Day.shift(d, -$0)]?.steps }.filter { $0 > 0 }
        let conds = records.keys(prefix: "condresult:").compactMap { records.decode($0, as: Charge.CondResult.self) }
        let g = content.guess
        let pillars = Pillars(day: r.day, records: records, content: content)
        return Charge.compute(day: d, start: start, drainFactor: 1, sessions: Readings.sessions(records), bodyweight: inp.bodyweight,
                              entry: entry, usualSteps: usual, nowMs: at, nowHour: 22.5, extraParts: pillars.drains(d),
                              condResults: conds, condItems: content.condItems, hrRefs: r.sr.win.hrRefs,
                              library: content.library, guessId: { g($0)?.exerciseId })
    }

    static let goodLabel = ["sleep": "Good sleep last night", "sleepDebt": "No sleep debt", "regularity": "Steady wake time", "bedtime": "Usual bedtime",
                            "fitFatigue": "Fitness ahead of fatigue", "localFatigue": "Today\u{2019}s muscles are fresh", "form": "Training is going well",
                            "rhrTrend": "Resting HR below normal", "rhrAcute": "Low resting HR last night", "hrvTrend": "HRV above normal", "hrvAcute": "Good HRV last night",
                            "illnessCh": "Breathing and temperature normal", "activity": "A normal day on your feet", "circadian": "Good time of day to train",
                            "nadir": "Heart rate settled early", "jetLag": "No jet lag", "hydration": "Well hydrated"]

    /// renderScoreDrivers: the last seven mornings' movers, costs first with how to improve.
    static func drivers(_ r: Readings) -> Drivers? {
        guard r.sr.available else { return nil }
        let week = ChargeWhy.driversWeek(r.sr, days: 7)
        guard !week.isEmpty else { return nil }
        var today: [String: Double] = [:]
        for d in ChargeWhy.drivers(r.sr) { today[d.k] = d.pts }
        let mx = max(4, week.map { abs($0.pts) }.max() ?? 0)
        func row(_ d: ChargeWhy.Driver, _ label: String, fix: String?) -> Driver {
            Driver(label: label, pts: TrackFmt.pts(d.pts), bar: max(4, JS.round(abs(d.pts) / mx * 100)) / 100, negative: d.pts < 0,
                   sub: today[d.k].map { "today \(TrackFmt.pts($0)) \u{00B7} \(d.days) of 7 mornings" }, fix: fix)
        }
        let costs = week.filter { $0.pts <= -0.75 }.prefix(4).map { row($0, $0.label, fix: RecoverScreen.driverFix[$0.k]) }
        let helps = week.filter { $0.pts >= 0.75 }.reversed().prefix(3).map { row($0, goodLabel[$0.k] ?? $0.label, fix: nil) }
        return Drivers(dropping: Array(costs), holding: Array(helps))
    }

    public func chart(width: Double) -> TrendChart? {
        TrendChart(points: points, width: width, band: metric == .bodyFat ? Self.bodyFatBand : nil, timeZone: timeZone)
    }
}

// MARK: - The small chart on the other pages (chartSvg)

public struct PageChart: Equatable {
    public struct P: Equatable { public var x: Double; public var y: Double }
    public struct Grid: Equatable { public var y: Double; public var text: String }
    public static let width = 340.0, height = 170.0, padL = 34.0, padR = 10.0, padT = 10.0, padB = 24.0
    public var line: [P]
    public var grid: [Grid]
    public var goal: (y: Double, label: String)?
    public var baseline: Double
    public static func == (a: PageChart, b: PageChart) -> Bool { a.line == b.line && a.grid == b.grid && a.goal?.y == b.goal?.y && a.goal?.label == b.goal?.label }

    public init?(_ pts: [Double], goal: Double? = nil, goalLabel: String = "Goal", fmt: ((Double) -> String)? = nil) {
        guard pts.count >= 2 else { return nil }
        let vv = pts + (goal.map { [$0] } ?? [])
        var lo = vv.min()!, hi = vv.max()!
        let sp = (hi - lo) != 0 ? hi - lo : max(1, abs(hi) * 0.5)
        let floor0 = lo >= 0
        lo -= sp * 0.1; hi += sp * 0.1
        if floor0 { lo = max(0, lo) }
        let W = Self.width, H = Self.height
        func X(_ i: Int) -> Double { Self.padL + (W - Self.padL - Self.padR) * Double(i) / Double(pts.count - 1) }
        let l = lo, h = hi
        func Y(_ v: Double) -> Double { Self.padT + (H - Self.padT - Self.padB) * (1 - (v - l) / (h - l)) }
        let f = fmt ?? { JS.str(JS.round($0)) }
        line = pts.indices.map { P(x: X($0), y: Y(pts[$0])) }
        grid = (0..<3).map { k in let gv = lo + (hi - lo) * Double(k) / 2; return Grid(y: Y(gv), text: f(gv)) }
        self.goal = goal.map { (Y($0), goalLabel) }
        baseline = H - Self.padB
    }
}

// MARK: - Sessions, as Track reads them

public enum TrackSessions {
    /// Every logged session with a date, oldest first (date, then timestamp), with its key.
    public static func all(_ records: RecordBag) -> [(key: String, sn: JSONObject)] {
        records.keys(prefix: "training:").compactMap { k in records.object(k).map { (k, $0) } }
            .filter { ($0.1.string("date") ?? "") != "" }
            .enumerated().sorted { a, b in
                let da = a.element.1.string("date")!, db = b.element.1.string("date")!
                if da != db { return da < db }
                let ta = a.element.1.number("timestamp") ?? 0, tb = b.element.1.number("timestamp") ?? 0
                return ta != tb ? ta < tb : a.offset < b.offset
            }.map { ($0.element.0, $0.element.1) }
    }
    public static func liftKey(_ n: String?) -> String { (n ?? "").trimmingCharacters(in: .whitespaces).lowercased() }
    static func weights(_ e: JSONObject) -> [Double] {
        if let w = e.numbers("weightPerSet"), !w.isEmpty { return w }
        return [e.number("weight") ?? 0]
    }
    static func reps(_ e: JSONObject) -> [Double] {
        if let r = e.numbers("repsPerSet"), !r.isEmpty { return r }
        return [e.number("reps") ?? 0]
    }
    /// bestSetE1: the set with the highest estimated max (1 to 10 reps).
    static func bestSet(_ e: JSONObject) -> (e: Double, w: Double, n: Double)? {
        guard e.bool("repsPrefilled") != true else { return nil }
        let ws = weights(e), rs = reps(e)
        var best: (e: Double, w: Double, n: Double)? = nil
        for (i, n) in rs.enumerated() {
            let w = i < ws.count ? ws[i] : ws[0]
            guard w > 0, n >= 1, n <= 10, let x = SessionDone.e1(w, n) else { continue }
            if best == nil || x > best!.e { best = (x, w, n) }
        }
        return best
    }
    /// liftSeries: each lift's best set a session, by date.
    static func series(_ sessions: [JSONObject]) -> [String: (name: String, pts: [(date: String, e: Double, w: Double)])] {
        var by: [String: (name: String, pts: [(date: String, e: Double, w: Double)])] = [:]
        for sn in sessions where sn.string("type") == "strength" {
            let d = sn.string("date") ?? ""
            for ex in sn.objects("exercises") ?? [] {
                guard let b = bestSet(ex) else { continue }
                let k = liftKey(ex.string("name"))
                var L = by[k] ?? ((ex.string("name") ?? "").trimmingCharacters(in: .whitespaces), [])
                if let last = L.pts.last, last.date == d { if b.e > last.e { L.pts[L.pts.count - 1] = (d, b.e, b.w) } }
                else { L.pts.append((d, b.e, b.w)) }
                by[k] = L
            }
        }
        return by
    }
}

// MARK: - A workout's page

public struct WorkoutPage: Equatable {
    public struct Stat: Equatable { public var value: String, label: String }
    public struct Row: Equatable { public var name: String, detail: String; public var vs: String? }
    public let key: String
    public let type: String
    public let title: String
    public let sub: String
    public let stats: [Stat]
    public let heading: String
    public let rows: [Row]
    public let notes: String?
    public let date: String
    public let timestamp: String

    static let runLabels = TrackHistory.runLabels

    /// findSession: the session on that day with that timestamp, else the day's last.
    public static func find(_ records: RecordBag, date: String, timestamp: String?) -> (key: String, sn: JSONObject)? {
        let out = TrackSessions.all(records).filter { $0.sn.string("date") == date }
        if let ts = timestamp, !ts.isEmpty, let hit = out.first(where: { ($0.sn.string("timestamp") ?? "") == ts }) { return hit }
        return out.last
    }

    public static func title(_ sn: JSONObject) -> String {
        let ty = sn.string("type") ?? "strength"
        if ty == "run" { return runLabels[sn.string("runType") ?? ""] ?? "Run" }
        if ty == "cardio" { return CardioKind.of(sn.string("machine")).label }
        if ty == "strength", let n = PersonalSync.name(sn) { return n }
        return TrackHistory.tagName(sn, ty)
    }

    public init?(records: RecordBag, date: String, timestamp: String?, content: EngineContent? = nil) {
        guard let found = Self.find(records, date: date, timestamp: timestamp) else { return nil }
        let sn = found.sn, ty = sn.string("type") ?? "strength"
        key = found.key; type = ty; self.date = date; self.timestamp = sn.string("timestamp") ?? ""
        title = Self.title(sn)
        sub = TrackFmt.dayLong(date)
        let all = TrackSessions.all(records).map(\.sn)
        let exs = sn.objects("exercises") ?? []
        let u = Units(records)
        switch ty {
        case "strength":
            let sets = exs.reduce(0.0) { $0 + ($1.number("sets") ?? 0) }
            let dur = sn.number("durationMin") ?? 0
            stats = [dur > 0 ? Stat(value: "\(JS.str(JS.round(dur))) min", label: "Duration") : nil,
                     Stat(value: JS.str(sets), label: "Sets"), Stat(value: groupedNumber(u.lb ? JS.round(u.shownWeight(sn.number("totalVolume") ?? 0)) : sn.number("totalVolume") ?? 0), label: u.text("kg moved"))].compactMap { $0 }
        case "run":
            let km = sn.number("distanceKm") ?? 0, mn = sn.number("durationMin") ?? 0
            let pace = (u.pace(km: km, minutes: mn) ?? "").replacingOccurrences(of: u.perD, with: "")
            stats = [Stat(value: (km != 0 ? (u.mi ? u.distanceNumber(km) : JS.str(JS.round(km * 100) / 100)) : "\u{2013}") + " " + u.d, label: "Distance"),
                     Stat(value: mn != 0 ? "\(JS.str(JS.round(mn))) min" : "\u{2013}", label: "Time"),
                     Stat(value: pace.isEmpty ? "\u{2013}" : pace, label: "Pace " + u.perD)]
        case "cardio":
            let k = CardioKind.of(sn.string("machine")), lv = sn.number("level") ?? 0, km = sn.number("distanceKm") ?? 0
            stats = [Stat(value: "\(JS.str(JS.round(sn.number("durationMin") ?? 0))) min", label: "Time"),
                     lv > 0 && k.level != nil ? Stat(value: JS.str(lv), label: k.level!) : km > 0 ? Stat(value: u.distance(km), label: "Distance") : nil,
                     Stat(value: JS.str(JS.round(sn.number("kcal") ?? 0)), label: "kcal")].compactMap { $0 }
        default:
            stats = [Stat(value: "\(sn["stretches"]?.array?.count ?? 0)", label: "Movements"),
                     Stat(value: "\(JS.str(JS.round((sn.number("totalHoldSeconds") ?? 0) / 60))) min", label: "Held")]
        }
        heading = ty == "strength" ? "Lifts \u{00B7} vs last time" : ty == "run" ? "Run" : ty == "cardio" ? "Session" : "Stretches"
        switch ty {
        case "strength":
            rows = Self.lifts(sn, all, u, content)
        case "run":
            rows = sn.string("plan").flatMap { $0.isEmpty ? nil : [Row(name: "Planned", detail: u.text($0))] } ?? []
        case "cardio":
            let w = sn.number("warmMin") ?? 0, c = sn.number("coolMin") ?? 0, km = sn.number("distanceKm") ?? 0
            let effort = CardioKind.efforts.first { $0.key == sn.string("effort") }?.label
            rows = [w > 0 ? Row(name: "Warm-up", detail: "\(JS.str(w)) min") : nil,
                    Row(name: effort ?? "Main", detail: "\(JS.str(max(0, (sn.number("durationMin") ?? 0) - w - c))) min"),
                    c > 0 ? Row(name: "Cooldown", detail: "\(JS.str(c)) min") : nil,
                    km > 0 && (sn.number("level") ?? 0) > 0 ? Row(name: "Distance", detail: u.distance(km)) : nil].compactMap { $0 }
        default:
            rows = (sn.objects("stretches") ?? []).map { x in
                let sets = x.number("sets") ?? 0, hold = x.number("holdSeconds") ?? 0, reps = x.number("reps") ?? 0
                return Row(name: x.string("name").flatMap { $0.isEmpty ? nil : $0 } ?? "Stretch",
                           detail: (sets != 0 ? "\(JS.str(sets)) \u{00D7} " : "") + (hold != 0 ? "\(JS.str(hold)) s" : reps != 0 ? "\(JS.str(reps))" : ""))
            }
        }
        notes = sn.string("notes").flatMap { $0.isEmpty ? nil : $0 }
    }

    /// A logged session's lifts: "4 × 5 · 100 kg", and each against the session before (`all`: every one logged).
    static func lifts(_ sn: JSONObject, _ all: [JSONObject], _ u: Units, _ content: EngineContent?) -> [Row] {
        return (sn.objects("exercises") ?? []).map { e in
            let rps = e.numbers("repsPerSet") ?? []
            let rp = !rps.isEmpty ? (rps.allSatisfy { $0 == rps[0] } ? JS.str(rps[0]) : rps.map(JS.str).joined(separator: ", ")) : (e["reps"]?.lenientString ?? "")
            let sets = JS.str(e.number("sets") ?? 0)
            // A jump or a throw: what it measured. A hold: seconds.
            if let unit = e.string("resultUnit"), !unit.isEmpty, unit != "kg" {
                let got = e.number("result").flatMap { $0 > 0 ? "best \(JS.str($0)) \(unit)" : nil }
                return Row(name: e.string("name") ?? "", detail: ["\(sets) \u{00D7} \(rp)", Self.load(e, u), got].compactMap { $0 }.joined(separator: " \u{00B7} "), vs: Self.vsResult(e, sn, all, unit))
            }
            let hold = content.map { LogSheet.kind(e.string("name") ?? "", e, content: $0).isHold } ?? (e.bool("timedHold") == true)
            return Row(name: e.string("name") ?? "", detail: "\(sets) \u{00D7} \(rp)" + (hold ? " s" : "") + (Self.load(e, u).map { " \u{00B7} " + $0 } ?? ""),
                       vs: u.text(Self.vsLast(e, sn, all)))
        }
    }

    /// The weight on the bar: "60 kg", or each set's when they differ. Nil for bodyweight alone.
    static func load(_ e: JSONObject, _ u: Units) -> String? {
        let ws = TrackSessions.weights(e)
        func n(_ w: Double) -> String { u.lb ? u.weightNumber(w) : JS.str(w) }
        guard let top = ws.max(), top > 0 else { return nil }
        if ws.allSatisfy({ $0 == ws[0] }) { return n(ws[0]) + " " + u.w }
        return ws.map(n).joined(separator: ", ") + " " + u.w
    }

    /// The same lift in the session before this one.
    static func before(_ e: JSONObject, _ sn: JSONObject, _ all: [JSONObject]) -> JSONObject? {
        let k = TrackSessions.liftKey(e.string("name"))
        let d = sn.string("date") ?? "", ts = sn.number("timestamp") ?? 0
        var prev: JSONObject? = nil
        for x in all where x.string("type") == "strength" && x != sn {
            let xd = x.string("date") ?? "", xt = x.number("timestamp") ?? 0
            if xd > d || (xd == d && xt >= ts) { continue }
            for pe in x.objects("exercises") ?? [] where TrackSessions.liftKey(pe.string("name")) == k { prev = pe }
        }
        return prev
    }

    /// A jump or a throw against the one before: "+4 cm".
    static func vsResult(_ e: JSONObject, _ sn: JSONObject, _ all: [JSONObject], _ unit: String) -> String? {
        guard let p = before(e, sn, all) else { return "first time" }
        guard let a = e.number("result"), let b = p.number("result"), a > 0, b > 0 else { return nil }
        let d = JS.round((a - b) * 10) / 10
        return d == 0 ? "same as last time" : (d > 0 ? "+" : "\u{2212}") + JS.str(abs(d)) + " " + unit
    }

    /// vsLast: against the same lift the session before this one.
    static func vsLast(_ e: JSONObject, _ sn: JSONObject, _ all: [JSONObject]) -> String {
        guard let p = before(e, sn, all) else { return "first time" }
        func top(_ e: JSONObject) -> Double { TrackSessions.weights(e).max() ?? 0 }
        func reps(_ e: JSONObject) -> Double {
            if let r = e.numbers("repsPerSet"), !r.isEmpty { return r.reduce(0, +) }
            return (e.number("sets") ?? 1) * (e.number("reps") ?? 0)
        }
        let dw = top(e) - top(p)
        if abs(dw) >= 0.05 { return (dw > 0 ? "+" : "\u{2212}") + TrackFmt.r1(abs(dw)) + " kg" }
        let dr = reps(e) - reps(p)
        if dr != 0 { return (dr > 0 ? "+" : "\u{2212}") + JS.str(abs(dr)) + " rep" + (abs(dr) == 1 ? "" : "s") }
        return "same as last time"
    }
}

/* Progress' Edit: the log sheet, on the saved session (LogSheet, RunLog, StretchLog with
   Today's editKey), for a lift, a run or a stretch session alike. */
extension WorkoutPage {
    /// Where the log sheet opens to correct a logged session in place: its day, its slot as saved
    /// (the morning when it has none) and its kind. Save writes that same record back, whatever
    /// the slot's plan holds now. Nil only for a key that is not a saved session.
    public static func logTarget(records: RecordBag, key: String) -> (date: String, slot: String, type: String)? {
        guard key.hasPrefix("training:"), let sn = records.object(key), let date = sn.string("date"), !date.isEmpty else { return nil }
        let type = sn.string("type") ?? "strength"
        guard ["strength", "run", "cardio", "mobility"].contains(type) else { return nil }
        let given = sn.string("slot") ?? ""
        return (date, given.isEmpty ? "am" : given, type)
    }
}

// MARK: - A lift's page

public struct LiftPage: Equatable {
    public struct Row: Equatable { public var left: String, right: String; public var tag: String? }
    public let key: String
    public let title: String
    /// nil: nothing with a weight was logged (the plain list of sessions).
    public let big: String?
    public let chip: TrackScreen.Delta?
    /// The caption under the figure: "EST. MAX", with what the chip is against ("EST. MAX · +14.6 KG VS 8 WEEKS AGO" reads as
    /// "EST. MAX" over a chip and "VS 8 WEEKS AGO").
    public var caption: String { Self.caption(chip: chip != nil, since: chipSince) }
    public static func caption(chip: Bool, since: String?) -> String {
        guard chip, let since else { return "Est. max" }
        return "Est. max \u{00B7} change " + since
    }
    var chipSince: String? = nil
    public let line: String?
    public let spark: [Double]
    /// The estimated max of each session shown, by its day, in your unit.
    public let points: [MetricDetail.Point]
    public let goal: Double?
    public let goalLabel: String
    /// The big figure's unit: "kg" or "lb" (the figure, the chart and the goal are in it).
    public let unit: String
    public let prs: [Row]
    public let recent: [Row]
    /// Under the title when there is no estimated max: why.
    public let why: String?

    static let prWord = ["weight": "heaviest", "reps": "most reps", "e1rm": "best est. max"]
    static let lift4: [(String) -> Bool] = TrackScreen.standards.map(\.test)

    public struct Tracked {
        public var key: String, name: String; public var now: Double, change: Double?, rate: Double?; public var spark: [Double]
        /// What `change` is against: "vs 8 weeks ago", or "vs your first sessions".
        public var since: String? = nil
    }
    /// progressSummary's lifts: the lifts done three times or more in 16 weeks (the four the
    /// Strength score reads first, then the most done), at most five.
    public static func tracked(day: AppDay, sessions: [JSONObject]) -> [Tracked] {
        let t = day.today
        let series = TrackSessions.series(sessions)
        let d56 = Day.shift(t, -56), d112 = Day.shift(t, -112)
        var counts: [String: Int] = [:], order: [String] = []
        for sn in sessions where sn.string("type") == "strength" && (sn.string("date") ?? "") > d112 {
            for ex in sn.objects("exercises") ?? [] where TrackSessions.bestSet(ex) != nil {
                let k = TrackSessions.liftKey(ex.string("name"))
                if counts[k] == nil { order.append(k) }
                counts[k, default: 0] += 1
            }
        }
        let main = order.enumerated().filter { counts[$0.element]! >= 3 }.sorted { a, b in
            let sa = lift4.contains { $0(a.element) } ? 1 : 0, sb = lift4.contains { $0(b.element) } ? 1 : 0
            if sa != sb { return sa > sb }
            if counts[a.element]! != counts[b.element]! { return counts[a.element]! > counts[b.element]! }
            return a.offset < b.offset
        }.prefix(5).map(\.element)
        return main.map { k in
            let L = series[k]!, pts = L.pts
            let now = PlanBoard.nowBest(pts.map { ($0.date, $0.e) }, today: t)!
            var before = Array(pts.filter { $0.date <= d56 }.suffix(3))
            var since: String? = before.isEmpty ? nil : "vs 8 weeks ago"
            if before.isEmpty && pts.count >= 4 && pts[0].date <= Day.shift(t, -14) { before = Array(pts.prefix(2)); since = "vs your first sessions" }
            let then = before.isEmpty ? nil : before.map(\.e).max()
            let last8 = pts.filter { $0.date > d56 }
            var rate: Double? = nil
            if last8.count >= 3 {
                let xs = last8.map { Double(Day.between(d56, $0.date)) / 7 }, ys = last8.map(\.e)
                let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
                var sxy = 0.0, sxx = 0.0
                for (i, x) in xs.enumerated() { sxy += (x - mx) * (ys[i] - my); sxx += (x - mx) * (x - mx) }
                rate = sxx != 0 ? sxy / sxx : nil
            }
            return Tracked(key: k, name: L.name, now: now, change: then.map { now - $0 }, rate: rate, spark: pts.filter { $0.date > d112 }.map(\.e), since: since)
        }
    }

    public init(day: AppDay, records: RecordBag, key: String, name: String = "", content: EngineContent? = nil) {
        self.key = key
        let u = Units(records)
        unit = u.w
        func r1(_ kg: Double) -> String { u.lb ? Units.round1(u.shownWeight(kg)) : TrackFmt.r1(kg) }
        let all = TrackSessions.all(records).map(\.sn)
        let sessions = all.filter { ($0.string("date") ?? "") <= day.today }
        let tracked = Self.tracked(day: day, sessions: sessions)
        var L = tracked.first { $0.key == key }
        if L == nil, let s = TrackSessions.series(sessions)[key], !s.pts.isEmpty {
            L = Tracked(key: key, name: s.name, now: PlanBoard.nowBest(s.pts.map { ($0.date, $0.e) }, today: day.today)!, change: nil, rate: nil, spark: s.pts.suffix(16).map(\.e))
        }
        // The goal on this lift (progressSummary's goals with a weight).
        var goalNow: (target: Double, done: Bool, eta: String?)? = nil
        let dates = records.keys(prefix: "goals:").map { String($0.dropFirst(6)) }.filter { $0 <= day.today }.sorted()
        for g in dates.last.flatMap({ records.object("goals:\($0)")?.objects("list") }) ?? [] {
            guard let ex = g.string("targetExercise"), !ex.isEmpty, let target = g.number("targetWeight"), target > 0 else { continue }
            let gk = TrackSessions.liftKey(ex)
            let bare = gk.replacingOccurrences(of: "^(barbell|back|dumbbell)\\s+", with: "", options: .regularExpression)
            let l = tracked.first { $0.key == gk } ?? tracked.first { $0.key.contains(bare) || gk.contains($0.key) }
            let gkey = l?.key ?? gk
            guard gkey == key else { continue }
            let src: Tracked? = l ?? TrackSessions.series(sessions)[gk].map { Tracked(key: gk, name: $0.name, now: PlanBoard.nowBest($0.pts.map { ($0.date, $0.e) }, today: day.today)!, change: nil, rate: nil, spark: []) }
            guard let s = src else { continue }
            let toGo = target - s.now
            var eta: String? = nil
            if toGo > 0, let r = s.rate, r > 0.05 {
                let wk = toGo / r
                if wk < 104 { eta = AppDay.dayString(Date(timeIntervalSince1970: (day.nowMs + wk * 604_800_000) / 1000), day.timeZone) }
            }
            goalNow = (target, toGo <= 0, eta)
            break
        }
        var hist: [(date: String, ex: JSONObject)] = []
        for sn in all where sn.string("type") == "strength" {
            for e in sn.objects("exercises") ?? [] where (e.string("name") ?? "") != "" && TrackSessions.liftKey(e.string("name")) == key { hist.append((sn.string("date") ?? "", e)) }
        }
        hist = hist.enumerated().sorted { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }.map(\.element)
        recent = hist.prefix(8).map { h in
            let e = h.ex, rps = e.numbers("repsPerSet") ?? []
            let reps = !rps.isEmpty ? rps.map(JS.str).joined(separator: ", ") : (e["reps"]?.lenientString ?? "")
            if let unit = e.string("resultUnit"), !unit.isEmpty, unit != "kg", let r = e.number("result"), r > 0 {
                return Row(left: TrackFmt.trackDate(h.date), right: [WorkoutPage.load(e, u), "\(JS.str(r)) \(unit)"].compactMap { $0 }.joined(separator: " \u{00B7} "))
            }
            let hold = content.map { LogSheet.kind(e.string("name") ?? "", e, content: $0).isHold } ?? false
            return Row(left: TrackFmt.trackDate(h.date), right: WorkoutPage.load(e, u).map { "\($0) \u{00D7} \(reps)" } ?? reps + (hold ? " s" : " reps"))
        }
        let prEvents = TrackHistory.prEvents(sessions, records: records, content: content).reversed().filter { TrackSessions.liftKey($0.name) == key }
        prs = prEvents.prefix(4).enumerated().map { i, b in
            Row(left: b.w > 0 ? u.text("\(JS.str(b.w)) kg") + " \u{00D7} \(JS.str(b.n))" : "\(JS.str(b.n)) reps", right: "\(TrackFmt.trackDate(b.date)) \u{00B7} \(Self.prWord[b.kind] ?? "")", tag: i == 0 ? "new" : "pr")
        }
        let loaded = hist.contains { (TrackSessions.weights($0.ex).max() ?? 0) > 0 }
        why = L != nil ? nil : loaded ? "Sets of 10 reps or fewer give an estimated max" : hist.isEmpty ? EmptyText.lift : "No weight on it, so no estimated max"
        if let L {
            title = L.name
            big = r1(L.now)
            chip = L.change.flatMap { d in abs(d) < 0.05 ? nil : TrackScreen.Delta(text: (d > 0 ? "+" : "\u{2212}") + r1(abs(d)) + " " + u.w, good: d > 0) }
            chipSince = L.since
            spark = L.spark.map(u.shownWeight)
        } else {
            title = name.isEmpty ? (hist.first?.ex.string("name") ?? key) : name
            big = nil; chip = nil; spark = []
        }
        let dated = TrackSessions.series(sessions)[key]?.pts ?? []
        let from = Day.shift(day.today, -112)
        let shown = tracked.contains { $0.key == key } ? dated.filter { $0.date > from } : Array(dated.suffix(16))
        points = L == nil ? [] : shown.map { MetricDetail.Point(x: $0.date, y: u.shownWeight($0.e)) }
        if let g = goalNow {
            line = g.done ? "Goal \(r1(g.target)) \(u.w) reached." : "Goal \(r1(g.target)) \(u.w)" + (g.eta.map { " \u{00B7} about \(TrackFmt.trackDate($0)) at this rate" } ?? " \u{00B7} not moving yet") + "."
            goal = g.done ? nil : u.shownWeight(g.target)
            goalLabel = "Goal \(JS.str(JS.round(u.shownWeight(g.target)))) \(u.w)"
        } else { line = nil; goal = nil; goalLabel = "" }
    }

    public var chart: PageChart? { PageChart(spark, goal: goal, goalLabel: goalLabel) }

    /// The same line every Trends page draws: the estimated max by day, the goal dashed across it.
    public func trend(width: Double, timeZone: TimeZone) -> TrendChart? {
        TrendChart(points: points, width: width, goal: goal.map { ($0, goalLabel) }, roomAtStart: true, timeZone: timeZone)
    }
    /// What the figure is and how it is moving, in a sentence or two.
    public var explain: String {
        "Estimated max is the most you could lift once, worked out from your best set of 10 reps or fewer." + (line.map { " " + $0 } ?? "")
    }
}

// MARK: - Every logged lift

public struct LiftIndex {
    public struct Row: Equatable {
        public var key: String, name: String; public var sessions: Int
        /// The heaviest it has gone, in your unit ("107.5 kg"); nil when no weight was logged.
        public var best: String? = nil
        /// That best against what it was four weeks ago: "+5 kg", "Same", or "New" for a lift started since.
        public var delta: TrackScreen.Delta? = nil
        /// The heaviest set of each of its last twelve sessions.
        public var spark: [Double] = []
        public var sub: String { (best.map { $0 + " \u{00B7} " } ?? "") + "\(sessions) session\(sessions == 1 ? "" : "s")" }
    }
    public let rows: [Row]
    let hay: [String: String]
    public static let max = 12

    /// buildExerciseIndex: each lift logged, by how many sessions it is in, then by name.
    public init(records: RecordBag, content: EngineContent, today: String) {
        var by: [String: (name: String, n: Int, last: String)] = [:], order: [String] = [], tops: [String: [String: Double]] = [:]
        for sn in TrackSessions.all(records).map(\.sn) {
            let d = sn.string("date") ?? ""
            var counted = Set<String>()     // twice in one session is one session
            for ex in sn.objects("exercises") ?? [] {
                let k = TrackSessions.liftKey(ex.string("name"))
                // Sets saved as planned with nothing typed say nothing about how heavy it went.
                if !k.isEmpty, d <= today, ex.bool("repsPrefilled") != true, let w = Self.heaviest(ex) { tops[k, default: [:]][d] = Swift.max(tops[k]?[d] ?? 0, w) }
                guard !k.isEmpty, counted.insert(k).inserted else { continue }
                if by[k] == nil { order.append(k); by[k] = (ex.string("name")!, 0, "") }
                by[k]!.n += 1
                if by[k]!.last.isEmpty || d > by[k]!.last { by[k]!.last = d; by[k]!.name = ex.string("name")! }
            }
        }
        var alias: [String: String] = [:]
        for x in content.library.byId.values where !x.name.isEmpty { alias[TrackSessions.liftKey(x.name)] = x.aliases.joined(separator: " ") }
        let u = Units(records), ago = Day.shift(today, -28)
        rows = order.map { k in
            var r = Row(key: k, name: by[k]!.name, sessions: by[k]!.n)
            let days = (tops[k] ?? [:]).sorted { $0.key < $1.key }
            guard let best = days.map(\.value).max() else { return r }
            r.best = u.text("\(JS.str(best)) kg")
            if let was = days.filter({ $0.key <= ago }).map(\.value).max() {
                r.delta = TrackScreen.moved(best - was, u.text("\(JS.str(JS.round((best - was) * 100) / 100)) kg"), good: true)
            } else { r.delta = TrackScreen.Delta(text: "New", good: false) }
            if days.count > 1 { r.spark = days.suffix(12).map(\.value) }
            return r
        }
            .sorted { $0.sessions != $1.sessions ? $0.sessions > $1.sessions : $0.name.localizedCompare($1.name) == .orderedAscending }
        var h: [String: String] = [:]
        for r in rows { h[r.key] = (r.key + " " + (alias[r.key] ?? "")).lowercased() }
        hay = h
    }

    /// The heaviest set done (a set of no reps is not one).
    static func heaviest(_ ex: JSONObject) -> Double? {
        let ws = TrackSessions.weights(ex), rs = TrackSessions.reps(ex)
        return ws.enumerated().filter { $0.element > 0 && ($0.offset < rs.count ? rs[$0.offset] : rs[0]) > 0 }.map(\.element).max()
    }

    /// renderExerciseSearch: names that start with what you typed first, then a word in the name,
    /// then a word anywhere (an alias); twelve at most.
    public func search(_ text: String) -> [Row] {
        let q = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return Array(rows.prefix(Self.max)) }
        func words(_ s: String) -> [Substring] { s.split(whereSeparator: { $0 == " " || $0 == "-" || $0.isWhitespace }) }
        func rank(_ r: Row) -> Int {
            if r.key.hasPrefix(q) { return 0 }
            if words(r.key).contains(where: { $0.hasPrefix(q) }) { return 1 }
            if words(hay[r.key] ?? "").contains(where: { $0.hasPrefix(q) }) { return 2 }
            return 3
        }
        return Array(rows.enumerated().filter { (hay[$0.element.key] ?? "").contains(q) }
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element).prefix(Self.max))
    }
}

// MARK: - Blocks

public struct BlockHistory: Equatable {
    public struct Row: Equatable {
        public var title: String, right: String, sub: String
        public var bar: Double
        public var current: Bool
        /// "+12% volume" or "in progress", after the lifts.
        public var delta: String?
    }
    public let rows: [Row]
    public let summary: String?
    /// Nothing to list: what to say instead.
    public let empty: String?

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let sessions = TrackSessions.all(records).map(\.sn).filter { $0.string("type") == "strength" }
        guard !sessions.isEmpty else {
            rows = []; summary = nil; empty = "Fills in as you log strength sessions."; return
        }
        let p = PlanBridge.planner(records, content: content, today: day.today)
        let spans = p.blockSpans(day.today)
        let anchor = Day.lenientNumber(spans[0].start) ?? 0, len = p.blockLength * 7
        let dayNums = sessions.compactMap { Day.number($0.string("date") ?? "") }
        let earliest = dayNums.min() ?? anchor
        let firstIdx = min(0, Whole.int((Double(earliest - anchor) / Double(len)).rounded(.down)))
        var ranges: [(idx: Int, start: Int, end: Int)] = []
        for k in stride(from: firstIdx, to: 0, by: 1) { ranges.append((k, anchor + k * len, anchor + (k + 1) * len)) }
        for (i, sp) in spans.enumerated() { let st = Day.lenientNumber(sp.start) ?? anchor; ranges.append((i, st, st + sp.weeks * 7)) }
        let nowIdx = spans.count - 1
        struct B { var idx: Int; var start: Int; var sessions: Int; var volume: Double; var top: [(String, Double)]; var current: Bool }
        var blocks: [B] = []
        for r in ranges {
            let inB = sessions.filter { s in Day.number(s.string("date") ?? "").map { $0 >= r.start && $0 < r.end } ?? false }
            guard !inB.isEmpty else { continue }
            var vol = 0.0, best: [String: Double] = [:], seen: [String: Int] = [:], order: [String] = []
            for s in inB {
                vol += s.number("totalVolume") ?? 0
                for e in s.objects("exercises") ?? [] {
                    guard let n = e.string("name"), !n.isEmpty, let w = e.number("weight"), w != 0 else { continue }
                    if seen[n] == nil { order.append(n) }
                    seen[n, default: 0] += 1
                    if best[n] == nil || w > best[n]! { best[n] = w }
                }
            }
            let isMain = { (n: String) in LiftPage.lift4.contains { $0(TrackSessions.liftKey(n)) } ? 1 : 0 }
            let top = order.enumerated().sorted { a, b in
                let x = a.element, y = b.element
                if isMain(x) != isMain(y) { return isMain(x) > isMain(y) }
                if seen[x]! != seen[y]! { return seen[x]! > seen[y]! }
                if best[x]! != best[y]! { return best[x]! > best[y]! }
                return a.offset < b.offset
            }.prefix(3).map { ($0.element, best[$0.element]!) }
            blocks.append(B(idx: r.idx, start: r.start, sessions: inB.count, volume: JS.round(vol), top: Array(top), current: r.idx == nowIdx))
        }
        guard !blocks.isEmpty else { rows = []; summary = nil; empty = "Fills in when your first block ends."; return }
        let maxVol = max(blocks.map(\.volume).max()!, 1)
        let u = Units(records)
        rows = blocks.enumerated().map { i, b in
            var delta: String? = nil
            if i > 0, blocks[i - 1].volume > 0 {
                let pct = JS.round((b.volume - blocks[i - 1].volume) / blocks[i - 1].volume * 100)
                delta = b.current ? "in progress" : pct == 0 ? "same volume" : "\(pct > 0 ? "+" : "\u{2212}")\(JS.str(abs(pct)))% volume"
            }
            let lifts = b.top.isEmpty ? "no loads logged" : b.top.map { "\($0.0) " + u.text("\(JS.str($0.1)) kg") }.joined(separator: " \u{00B7} ")
            return Row(title: "Block \(b.idx - firstIdx + 1)" + (b.current ? " (current)" : ""),
                       right: u.text("\(b.sessions) session\(b.sessions == 1 ? "" : "s") \u{00B7} \(groupedNumber(b.volume)) kg"),
                       sub: "from \(TrackFmt.trackDate(Day.string(b.start))) \u{00B7} \(lifts)", bar: JS.round(b.volume / maxVol * 100) / 100, current: b.current, delta: delta)
        }
        let fin = blocks.filter { !$0.current }
        if fin.count >= 2 {
            let a = fin[0].volume, z = fin[fin.count - 1].volume
            let pct = a > 0 ? JS.round((z - a) / a * 100) : 0
            summary = pct == 0 ? "Volume is level across \(fin.count) finished blocks." : "Volume is \(pct > 0 ? "up" : "down") \(JS.str(abs(pct)))% across \(fin.count) finished blocks."
        } else { summary = nil }
        empty = nil
    }
}
