import Foundation

/* Each tab's model, worked out once per version of the records (and once a minute, for the parts
   that move with the clock: Charge drains through the day), instead of on every redraw of the
   tab's body. On a long history a tab's model takes half a second; a redraw that finds it here
   takes microseconds. Main thread only, like the views that ask for it. */
public final class ModelCache {
    private var version = -1
    private var stamp = ""
    private var values: [String: Any] = [:]
    public private(set) var builds = 0
    public init() {}

    /// The value for `key` at this records version and clock stamp, made with `make` only when
    /// there is none yet. A new version or stamp drops everything kept.
    public func value<T>(_ key: String, version: Int, stamp: String, _ make: () -> T) -> T {
        if version != self.version || stamp != self.stamp { values = [:]; self.version = version; self.stamp = stamp }
        if let v = values[key] as? T { return v }
        let v = make()
        values[key] = v
        builds += 1
        return v
    }

    /// The clock part of the key: the day and the minute.
    public static func stamp(_ day: AppDay) -> String { day.today + "|" + String(Int((day.nowMs / 60_000).rounded(.down))) }
}
