import Foundation
import Engine
import StoreCore

/* SETTINGS › DEVICES & RECOVERY › YOUR NORMAL: "Follow my cycle" (Engine's Cycle). Off unless
   turned on. On, the app asks Apple Health for cycle days (asked only then), keeps nothing but the
   first day of each period under settings:cycleNormal, and compares each morning's resting heart
   rate, temperature and breathing with the same half of earlier cycles.

   Cycle data is sensitive. The days with flow themselves are never stored, only the start dates
   derived from them. The record goes where every other setting goes: the phone's own backup, the
   account backup (encrypted on the phone before it leaves) and a backup file you export. It is
   not in the coach summary or in diagnostics; it is never logged; turning the switch off deletes
   the dates. */
public enum CycleNormal {
    /// {on: Bool, starts: ["YYYY-MM-DD"], read: "YYYY-MM-DD"}
    public static let key = "settings:cycleNormal"
    /// How far back cycle days are read: six cycles and the sixty mornings the baseline stands on.
    public static let readDays = 300

    public static func isOn(_ r: RecordBag) -> Bool { r.object(key)?.bool("on") == true }
    /// The period start dates kept, oldest first. Empty when the switch is off.
    public static func starts(_ r: RecordBag) -> [String] {
        guard isOn(r) else { return [] }
        return (r.object(key)?["starts"]?.array ?? []).compactMap(\.string).sorted()
    }

    /// The switch. Off takes the dates away with it.
    public static func set(on: Bool, records r: RecordBag) -> RecordWrite {
        guard on else { return (key, .object(JSONObject([("on", .bool(false))]))) }
        var o = r.object(key) ?? JSONObject()
        o["on"] = .bool(true)
        if o["starts"] == nil { o["starts"] = .array([]) }
        return (key, .object(o))
    }

    /// After a read of Apple Health's days with flow: the start dates to keep, or nil when nothing
    /// changes. A read that comes back empty keeps what there is (Health never says it was refused).
    public static func merged(flowDays: [String], records r: RecordBag, today: String) -> RecordWrite? {
        guard isOn(r) else { return nil }
        let found = Cycle.starts(flowDays: flowDays.filter { $0 <= today })
        guard !found.isEmpty else { return nil }
        // Starts older than this read reaches stay, so a long history is not cut down to the window.
        let floor = found[0]
        let all = (starts(r).filter { $0 < Day.shift(floor, -Cycle.startGapDays + 1) } + found).suffix(24)
        guard Array(all) != starts(r) else { return nil }
        return (key, .object(JSONObject([("on", .bool(true)), ("starts", .array(all.map { .string($0) })), ("read", .string(today))])))
    }

    /// Two full cycles are in: the baseline follows them.
    public static func learned(_ r: RecordBag) -> Bool { Cycle.model(starts(r)) != nil }

    // MARK: words

    public static let title = "Follow my cycle"
    public static let note = "Reads cycle days from Apple Health."
    public static let explain = "Resting heart rate, temperature and breathing run a little higher in the second half of a cycle. With this on, Charge compares each morning with the same half of your earlier cycles."
    public static let privacy = "Off unless you turn it on. Nothing leaves the phone."

    /// The row's line on Devices & recovery.
    public static func rowSub(_ r: RecordBag) -> String { isOn(r) ? "Follows your cycle" : "One normal \u{00B7} can follow your cycle" }

    /// Where it stands, under the switch. Nil when off.
    public static func status(_ r: RecordBag, today: String) -> String? {
        guard isOn(r) else { return nil }
        let s = starts(r)
        if s.isEmpty { return "No cycle days in Apple Health yet. Your normal stays as it was until there are." }
        guard let m = Cycle.model(s) else { return "Still learning your cycle. It takes two full cycles." }
        guard let p = Cycle.phase(today, m) else { return "No period logged for a while, so your normal is the usual one for now." }
        return "About \(m.length) days, from \(m.cycles) cycles. Today is in the \(p == 1 ? "first" : "second") half."
    }

    // MARK: the picture

    /// Resting heart rate over this cycle and the one before, with the normal for each half as a
    /// stepped band (the middle half of that half's mornings).
    public struct Chart: Equatable {
        public struct Dot: Equatable { public var x: Double, y: Double }
        public struct Band: Equatable { public var from: Double, to: Double, lo: Double, hi: Double }
        public var dots: [Dot]
        public var bands: [Band]
        public var spoken: String
    }

    public static func chart(_ r: RecordBag, today: String) -> Chart? {
        guard let m = Cycle.model(starts(r)) else { return nil }
        let from = Day.shift(today, -55)
        var pts: [(i: Int, v: Double, p: Int)] = []
        for i in 0...55 {
            let d = Day.shift(from, i)
            guard let v = r.object("entry:\(d)")?.number("restingHR"), v > 0, let p = Cycle.phase(d, m) else { continue }
            pts.append((i, v, p))
        }
        func q(_ v: [Double], _ f: Double) -> Double {
            let s = v.sorted(), x = f * Double(s.count - 1), i = Int(x.rounded(.down))
            return i + 1 < s.count ? s[i] + (s[i + 1] - s[i]) * (x - Double(i)) : s[i]
        }
        let a = pts.filter { $0.p == 1 }.map(\.v), b = pts.filter { $0.p == 2 }.map(\.v)
        guard a.count >= Cycle.minPerPhase, b.count >= Cycle.minPerPhase else { return nil }
        let lo = (pts.map(\.v).min() ?? 0) - 2, hi = (pts.map(\.v).max() ?? 1) + 2, span = max(1, hi - lo)
        func y(_ v: Double) -> Double { (v - lo) / span }
        // The last 28 days are drawn: runs of days in the same half share one piece of the band.
        let first = 56 - 28
        var bands: [Chart.Band] = [], run: (p: Int, at: Int)? = nil
        func close(_ end: Int) {
            guard let r0 = run else { return }
            let v = r0.p == 1 ? a : b
            bands.append(.init(from: Double(r0.at - first) / 28, to: Double(end - first) / 28, lo: y(q(v, 0.25) - 0.5), hi: y(q(v, 0.75) + 0.5)))
        }
        for i in first...55 {
            let p = Cycle.phase(Day.shift(from, i), m)
            if p != run?.p { close(i); run = p.map { ($0, i) } }
        }
        close(56)
        let dots = pts.filter { $0.i >= first }.map { Chart.Dot(x: (Double($0.i - first) + 0.5) / 28, y: y($0.v)) }
        guard let ma = JS.median(a), let mb = JS.median(b) else { return nil }
        let spoken = "Resting heart rate over four weeks. Your normal is about \(JS.str(JS.round(ma))) in the first half of a cycle and \(JS.str(JS.round(mb))) in the second."
        return Chart(dots: dots, bands: bands, spoken: spoken)
    }
}
