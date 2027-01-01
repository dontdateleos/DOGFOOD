import Foundation
import Engine
import StoreCore

/* THE BAND BEHIND A LINE (owner, 1 January 2027): what is good, usual or aimed for, as a soft strip with its
   name, in place of a coloured dot at the line's end. It uses the same cuts as the word beside the number
   (`Standing`), so the two never disagree. Where nothing is judged (weight, sleep debt) there is none. */
public struct ChartBand: Equatable, Sendable {
    public var lo: Double
    /// Nil: from `lo` up.
    public var hi: Double?
    public var label: String
    public init(lo: Double, hi: Double? = nil, label: String) { self.lo = lo; self.hi = hi; self.label = label }

    /// Charge from Good up.
    public static let charge = ChartBand(lo: 56, label: "Good")
    /// The hours whose score is Good (85) against the need.
    public static func sleep(need: Double) -> ChartBand? { need > 4 ? ChartBand(lo: 4 + 0.85 * (need - 4), label: "Good") : nil }
    /// Resting heart rate either side of your usual, up to where the word becomes "A bit high".
    public static func heart(before: [Double]) -> ChartBand? {
        guard let u = Standing.usualHeart(before) else { return nil }
        let lo = (u - 4).rounded(.down) + 1, hi = (u + 4).rounded(.up) - 1
        return ChartBand(lo: lo, hi: hi, label: "Your usual, \(JS.str(lo)) to \(JS.str(hi))")
    }
    /// A measure's own, from the records as they are today.
    public static func of(_ m: TrackScreen.Metric, records r: RecordBag, today: String, early: Bool) -> ChartBand? {
        switch m {
        case .charge: return early ? nil : .charge
        case .sleepHrs: return sleep(need: Pillars.sleepNeed(r))
        case .restingHR: return heart(before: Standing.heartBefore(records: r, today: today))
        default: return nil
        }
    }

    /// The least and the most a chart shows: every value, and enough of the band to see it. All of a narrow
    /// one; of a tall or open one a strip, so the line is not pressed flat. `span`: the least the height stands for.
    public static func range(_ v: [Double], band: ChartBand?, span: Double) -> (lo: Double, hi: Double) {
        var lo = v.min() ?? 0, hi = v.max() ?? 1
        if let b = band {
            let tall = hi - lo
            if lo >= b.lo { lo = b.lo - 0.12 * max(hi - b.lo, span) }
            if let h = b.hi, h - b.lo <= max(span, tall) { hi = max(hi, h) }
            else { hi = max(hi, min(b.hi ?? .infinity, b.lo + max(b.lo - lo, span) / 3)) }
        }
        let t = max(hi - lo, span, 0.0001), mid = (hi + lo) / 2
        return (mid - t / 2, mid + t / 2)
    }

    /// Where its name goes: the first place clear of the line, or the clearest. `line` left to right and the
    /// strip from `top` to `bottom`, y down, in a chart `width` by `height`. The name's top left corner.
    public static func place(line: [(x: Double, y: Double)], top: Double, bottom: Double, name w: Double, _ h: Double, width: Double, height: Double) -> (x: Double, y: Double) {
        let ys = [bottom - h - 6, top + 6, bottom + 6, top - h - 6]
        var best = (x: 0.0, y: ys[0], room: -Double.infinity)
        for (x, y) in [0, width - w].flatMap({ x in ys.map { (x, $0) } }) {
            let inside = y >= top && y + h <= bottom, outside = y + h <= top || y >= bottom
            guard inside || outside, y >= 0, y + h <= height else { continue }
            let room = clear(line, x0: x, x1: x + w, y0: y, y1: y + h)
            if room >= 5 { return (x, y) }
            if room > best.room { best = (x, y, room) }
        }
        return (best.x, max(0, min(height - h, best.y)))
    }
    /// How far the line stays from a box, up and down; under 0 where it crosses.
    private static func clear(_ line: [(x: Double, y: Double)], x0: Double, x1: Double, y0: Double, y1: Double) -> Double {
        var room = Double.infinity
        for (a, b) in zip(line, line.dropFirst()) where b.x >= x0 && a.x <= x1 {
            for i in 0...6 {
                let f = Double(i) / 6, x = a.x + (b.x - a.x) * f
                guard x >= x0 - 4, x <= x1 + 4 else { continue }
                let y = a.y + (b.y - a.y) * f * f * (3 - 2 * f)   // the curve is level at each point
                room = min(room, max(y0 - y, y - y1))
            }
        }
        return room
    }
}
