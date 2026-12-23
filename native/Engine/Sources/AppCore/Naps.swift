import Foundation
import Engine
import StoreCore

/* NAPS. Apple Health's sleep outside the night (HealthMerge.naps) is kept on the day's entry as
   appleNaps: [{start: ISO time, min: minutes asleep}], never in the night's hours, so it never
   counts toward your sleep need or debt. A nap of 20 to 90 minutes that ended before 6 pm gives
   Charge a little back the same day (Charge.napPoints): a point per six minutes, eight a day at
   most, and never past the morning a full night would have given. */
public enum Naps {
    public static let field = "appleNaps"

    public struct Shown: Equatable {
        /// "25 min · 14:10": how long and when it ended.
        public var sub: String
        public var clock: String
        public var minutes: Double
        public var pts: Double
    }

    /// The day's naps as Charge reads them, in the order they ended.
    public static func on(_ date: String, records: RecordBag, timeZone: TimeZone) -> [Charge.Nap] {
        guard let list = records.object("entry:\(date)")?.objects(field) else { return [] }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        return list.compactMap { o -> Charge.Nap? in
            guard let start = Engine.HealthWorkout.parseMs(o.string("start")), let m = o.number("min"), m > 0, m.isFinite else { return nil }
            let end = start + m * 60_000
            // On this calendar day here: after a flight the sample may sit on another day.
            let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: end / 1000))
            return Charge.Nap(endMs: end, endHour: Double(c.hour!) + Double(c.minute!) / 60, minutes: m)
        }.sorted { $0.endMs < $1.endMs }
    }

    /// What the morning would have been after a full night, less what it was: the most naps can give back.
    public static func room(_ inp: SignalInputs, today t: String, shown: Double) -> Double {
        let need = Signal.sleepNeed(inp.sleepNeedLearned)
        var full = inp
        var e = full.entries[t] ?? SignalEntry()
        guard (e.durationHrs ?? 0) < need else { return 0 }
        e.durationHrs = need
        full.entries[t] = e
        let again = Readiness.compute(asOf: t, full)
        return again.available ? max(0, JS.round(again.shown) - JS.round(shown)) : 0
    }

    /// Today's naps with what each gave, for Recover's row.
    public static func shown(_ r: Readings) -> [Shown] {
        guard r.charge != nil else { return [] }
        let naps = on(r.day.today, records: r.records, timeZone: r.day.timeZone)
        return Charge.napPoints(naps, room: r.napRoom).map { x in
            let m = Whole.int(JS.round(x.nap.minutes)), at = r.day.clock(x.nap.endMs)
            return Shown(sub: "\(m) min \u{00B7} \(at)", clock: at, minutes: x.nap.minutes, pts: x.pts)
        }
    }

    /// Recover's row: "Nap", "25 min · 14:10", "+4". Two naps are one row with the last one's time.
    public static func row(_ r: Readings) -> RecoverScreen.Row? {
        let s = shown(r)
        guard let last = s.last else { return nil }
        let pts = s.reduce(0) { $0 + $1.pts }
        let sub = s.count == 1 ? last.sub : "\(s.count) naps \u{00B7} \(Whole.int(JS.round(s.reduce(0) { $0 + $1.minutes }))) min \u{00B7} last \(last.clock)"
        // Nothing back: the night was long enough already, or sleep is not what holds today's number down.
        let full = (r.records.object("entry:\(r.day.today)")?.number("durationHrs") ?? 0) >= Signal.sleepNeed(r.inputs.sleepNeedLearned)
        let none = full ? "last night was long enough" : "sleep is not the limit today"
        return RecoverScreen.Row(key: "nap", icon: "moon", title: "Nap", sub: pts > 0 ? sub : sub + " \u{00B7} " + none, value: pts > 0 ? "+\(JS.str(pts))" : "")
    }
    /// Points naps gave today.
    public static func gained(_ r: Readings) -> Double { -(r.charge?.parts.filter { $0.label == "nap" }.reduce(0) { $0 + $1.pts } ?? 0) }
}
