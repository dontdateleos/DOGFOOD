import Foundation
import Engine
import StoreCore

/* A RUN ON A HOT DAY. Given the hours' "feels like" for where you are, a run still to do today that would be
   run in the heat is offered a slower pace, and the cooler hours of the day are named. How much slower is a
   coach's rule of thumb (3% from 27, 5% from 30, 8% from 33, 12% from 36), not a study's figure; nothing changes
   unless you tap it. Races are left alone. Where the hours come from is the app's business (HeatReader). */
public struct HotRun: Equatable {
    public struct Hour: Equatable {
        public var ms: Double, feels: Double
        public init(ms: Double, feels: Double) { self.ms = ms; self.feels = feels }
    }
    public static let from = 27.0
    /// Asked and answered on this run.
    public static let mark = "heat"

    public var kicker: String, headline: String
    /// "Slow it to 6:30 /km"; nil when the run has no pace to slow.
    public var button: String?
    public var feels: Double
    let key: String, share: Double

    static func share(_ feels: Double) -> Double { feels >= 36 ? 0.12 : feels >= 33 ? 0.08 : feels >= 30 ? 0.05 : 0.03 }

    /// The hour you usually run: the middle one of the last ten runs, or five in the afternoon.
    static func usualHour(day: AppDay, records: RecordBag) -> Int {
        let runs = records.keys(prefix: "training:").compactMap { records.object($0) }.filter { $0.string("type") == "run" }
        let at = runs.compactMap { s -> Double? in s.number("startedAt") ?? s.number("timestamp") }.sorted().suffix(10)
        guard at.count >= 3 else { return 17 }
        let hs = at.map { hour($0, day) }.sorted()
        return hs[hs.count / 2]
    }
    static func hour(_ ms: Double, _ day: AppDay) -> Int { Int(day.clock(ms).prefix(2)) ?? 0 }
    /// "17:00".
    static func words(_ h: Int) -> String { (h < 10 ? "0" : "") + "\(h):00" }

    public static func find(day: AppDay, records: RecordBag, hours: [Hour], fahrenheit: Bool = false) -> HotRun? {
        let t = day.today
        guard let p = WeekCount([t], today: t, records: records).left(on: t).first(where: { $0.kind == "run" }),
              let d = p.block.object("details"), d.string("runType") != "race", d[mark] == nil else { return nil }
        // What is left of today, one reading an hour.
        var by: [Int: Double] = [:]
        for h in hours where AppDay.dayString(Date(timeIntervalSince1970: h.ms / 1000), day.timeZone) == t { by[hour(h.ms, day)] = h.feels }
        let now = hour(day.nowMs, day), at = max(now, usualHour(day: day, records: records))
        guard let feels = by[at], feels >= from else { return nil }
        let shown = Whole.int((fahrenheit ? feels * 9 / 5 + 32 : feels).rounded())
        let u = Units(records), s = share(feels)
        var button: String?
        if let pace = d.number("targetPace") ?? d.object("reps")?.number("onPace"), pace > 0 { button = "Slow it to " + u.text(HealthMerge.pace(1, slower(pace, s))) }
        return HotRun(kicker: "Feels like \(shown)\u{00B0} at \(words(at))", headline: cooler(by, now: now, at: at, feels: feels), button: button, feels: feels,
                      key: "weekplan:\(t):\(p.slot)", share: s)
    }

    /// The cooler hours left today: 4 degrees or more below, and below the line.
    static func cooler(_ by: [Int: Double], now: Int, at: Int, feels: Double) -> String {
        func cool(_ h: Int) -> Bool { by[h].map { $0 < from && $0 <= feels - 4 } ?? false }
        if now < at, now >= 4, cool(now), let end = (now...at).first(where: { !cool($0) }), end > now { return "Cooler before \(words(end))" }
        if at < 21, let h = ((at + 1)...21).first(where: cool) { return "Cooler after \(words(h))" }
        return "It stays hot all day"
    }

    /// The pace slowed, to the nearest five seconds.
    static func slower(_ p: Double, _ s: Double) -> Double { JS.round(p * (1 + s) * 12) / 12 }

    public func slow(records: RecordBag) -> ProgramMore.Outcome { write(records, slowed: true) }
    /// Left as it is: not asked again about this run.
    public func leave(records: RecordBag) -> ProgramMore.Outcome { write(records, slowed: false) }
    private func write(_ records: RecordBag, slowed: Bool) -> ProgramMore.Outcome {
        guard var b = records.object(key), var d = b.object("details") else { return .init(writes: [], undo: [], message: "That run is no longer planned", isError: true) }
        d[Self.mark] = .string(slowed ? "slowed" : "left")
        if slowed {
            if let p = d.number("targetPace"), p > 0 { d["targetPace"] = .number(JSONNumber(Self.slower(p, share))) }
            if var r = d.object("reps"), let p = r.number("onPace"), p > 0 { r["onPace"] = .number(JSONNumber(Self.slower(p, share))); d["reps"] = .object(r) }
        }
        b["details"] = .object(d)
        return .init(writes: [(key: key, value: .object(b))], undo: [(key: key, value: records[key])],
                     message: slowed ? "Pace eased for the heat" : "Left as planned", isError: false)
    }

    /// Screenshots: a run planned for five this afternoon at 33 degrees (made-up).
    public static func demo(day: AppDay, records: RecordBag) -> HotRun? {
        let z = day.nowMs - Double(hour(day.nowMs, day)) * 36e5
        return find(day: day, records: records, hours: (0..<24).map { .init(ms: z + Double($0) * 36e5, feels: $0 > 18 ? 24 : 33) })
    }
    public static func demoWrites(day: AppDay, records: RecordBag) -> [RecordWrite] {
        [(key: "weekplan:\(day.today):am", value: records["weekplan:\(Day.shift(day.today, 2)):am"]), (key: "logdraft:\(day.today):am", value: nil), (key: "logging:\(day.today)", value: nil)]
    }
}
