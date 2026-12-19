import Foundation
import Engine
import StoreCore

/* Made-up records for Fuel's screenshots (-PMScreen fuelplus, hydration, mealplus; debug builds):
   a food app's 5:10 breakfast in Apple Health, toast logged here at 7:20 (counted on top), a
   95 min long run this morning at 24.5° (the water target rises), and oats and a flat white
   most mornings this week (the one-tap chips). */
public enum FuelDemo {
    public static func writes(records: RecordBag, day: AppDay) -> [RecordWrite] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.timeZone
        let parts = day.today.split(separator: "-").compactMap { Int($0) }
        let midnight = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!.timeIntervalSince1970 * 1000
        func at(_ h: Double, _ k: Int = 0) -> Double { midnight + (h + Double(k) * 24) * 3_600_000 }
        func meal(_ n: String, _ c: Double, _ p: Double, _ t: Double) -> JSONValue {
            .object(JSONObject([("n", .string(n)), ("cal", .number(c)), ("p", .number(p)), ("c", .null), ("f", .null), ("t", .number(t))]))
        }
        var out: [RecordWrite] = []
        for k in [-3, -2] {
            let d = Day.shift(day.today, k)
            var r = records.object("fuel:\(d)") ?? JSONObject([("meals", .array([])), ("water", .number(1800))])
            r["meals"] = .array((r["meals"]?.array ?? []) + [meal("Oats", 420, 18, at(7.1, k)), meal("Flat white", 120, 6, at(7.6, k))])
            out.append(("fuel:\(d)", .object(r)))
        }
        let iso = ISO8601DateFormatter()
        out.append(("fuel:\(day.today)", .object(JSONObject([
            ("meals", .array([meal("Toast", 250, 8, at(7 + 1.0 / 3))])), ("water", .number(250)),
            ("health", .object(JSONObject([("cal", .number(310)), ("p", .number(22)), ("c", .number(41)), ("f", .number(6)),
                                          ("waterMl", .number(600)), ("at", .number(at(7.4))), ("times", .array([.number(at(5 + 1.0 / 6))]))])))]))))
        out.append(("training:\(day.today):demo", .object(JSONObject([
            ("date", .string(day.today)), ("slot", .string("am")), ("type", .string("run")), ("timestamp", .number(at(7 + 1.0 / 12))),
            ("runType", .string("long")), ("distanceKm", .number(16)), ("durationMin", .number(95)), ("pace", .string("5:56/km"))]))))
        var e = records.object("entry:\(day.today)") ?? JSONObject([("date", .string(day.today))])
        e["appleRuns"] = .array([.object(JSONObject([("start", .string(iso.string(from: Date(timeIntervalSince1970: at(5.5) / 1000)))),
                                                     ("durationMin", .number(95)), ("distanceKm", .number(16)), ("tempC", .number(24.5)), ("source", .string("Watch"))]))])
        out.append(("entry:\(day.today)", .object(e)))
        return out
    }
}
