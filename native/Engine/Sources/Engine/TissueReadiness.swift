import Foundation

extension Signal {
    public static let trCapacityPctl = 0.90, trMinLoadedDays = 5

    /// computeTissueReadiness: each muscle group's damage against its own 90th percentile over
    /// the window, as 100·e^(−damage/capacity). `limited` is the groups under 40, which withhold
    /// Room to push. A group needs five loaded days on record before it is scored.
    public static func tissueReadiness(_ sessions: [TrainingRecord], asOf date: String, hrRefs: (rest: Double, max: Double)?) -> (available: Bool, areas: [String: Int], limited: [String]) {
        let damage = tissueDamage(sessions, asOf: date, hrRefs: hrRefs)
        if damage.isEmpty { return (false, [:], []) }
        var daily: [String: [Double]] = [:], loaded: [String: Int] = [:]
        for d in stride(from: trWindowDays - 1, through: 0, by: -1) {
            let ds = Day.shift(date, -d)
            let day = tissueDamage(sessions, asOf: ds, hrRefs: hrRefs)
            for (a, v) in day {
                let prev = daily[a]?.last ?? 0
                if v > prev + 1e-9 { loaded[a, default: 0] += 1 }
                daily[a, default: []].append(v)
            }
        }
        var areas: [String: Int] = [:]
        for (a, dmg) in damage {
            guard (loaded[a] ?? 0) >= trMinLoadedDays, let hist = daily[a], !hist.isEmpty else { continue }
            let v = hist.sorted()
            let cap = v[min(v.count - 1, JS.int((trCapacityPctl * Double(v.count)).rounded(.down)))]
            guard cap > 0 else { continue }
            areas[a] = JS.int(JS.clamp(JS.round(100 * exp(-dmg / cap)), 0, 100))
        }
        let limited = areas.filter { $0.value < 40 }.map(\.key).sorted()
        return (!areas.isEmpty, areas, limited)
    }
}
