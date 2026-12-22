import Foundation

/* THE REST BETWEEN SETS, in one place: the timer counts it down and the session length is planned
   with it, so a day planned at an hour takes an hour by the app's own clock.
     Heavy main lifts 3 min: over two minutes helps strength in trained lifters (Grgic 2018).
     Other compounds  2 min.
     Isolation        75 s: for size a little over a minute is enough (Singer 2024, clear gains to
                      about 60 s, none past 90 s).
   A session set to 30 minutes or less trades some rest for sets. */
public enum RestTable {
    public static let heavyMain = 180.0, compound = 120.0, isolation = 75.0
    public static let shortHeavyMain = 150.0, shortCompound = 90.0, shortIsolation = 60.0

    /// Seconds after a working set of this lift.
    /// - focus: the day's planned focus; strength and power days are the heavy ones.
    /// - isMain: the plan's main lift, whatever its library category.
    /// - sessionLength: the session length set, in minutes; nil or 0 is no limit.
    public static func seconds(_ lift: LibraryExercise?, focus: String?, isMain: Bool = false, sessionLength: Double? = nil) -> Double {
        let short = (sessionLength ?? 0) > 0 && sessionLength! <= TimeEstimate.shortSessionMaxMin
        let small = lift?.category == "isolation" || lift?.movement == "isolation" || lift?.movement == "core"
        if small { return short ? shortIsolation : isolation }
        let heavy = (focus == "strength" || focus == "power") && (isMain || lift?.category == "main_strength" || lift?.category == "power")
        return heavy ? (short ? shortHeavyMain : heavyMain) : (short ? shortCompound : compound)
    }
}
