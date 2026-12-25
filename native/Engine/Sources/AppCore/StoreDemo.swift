import Foundation
import Engine
import StoreCore

/* The App Store pictures (-PMStore YES, screenshots only): the made-up person in an ordinary week rather than
   the hard fortnight the sample ends on. Ten good nights, four sessions in the last ten days, meals through the
   day, and a goal still ahead. Every number on the screens is still worked out by the app from these records. */
public enum StoreDemo {
    public static func writes(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let t = day.today
        var out: [RecordWrite] = RecoverDemo.night(records: records, day: day).enumerated().map { i, w in
            guard var e = w.value?.object else { return w }
            e["durationHrs"] = .number([7.9, 8.1, 7.7, 8.0, 7.8, 8.2, 7.6, 8.0, 7.9, 8.1][i % 10])
            e["restingHR"] = .number(i == 0 ? 50 : 51); e["hrvOura"] = .number(i == 0 ? 63 : 59); e["sleepEst"] = nil
            if i == 0 { e["bedClock"] = .string("22:05") }
            // No ride, run or late drink the day before.
            for f in ["alcohol", "tagStress", "tagTravel", "tagCaffeine", "appleRuns", "appleWorkouts", "wakeTimeGarmin"] { e[f] = nil }
            e["wakeTimeOura"] = .number(12)
            return (w.key, .object(e))
        }
        // The fortnight's hardest sessions out: Saturday's stretches and the ones 10 and 11 days ago stay.
        let keep = Set([4, 10, 11].map { Day.shift(t, -$0) }), from = Day.shift(t, -14)
        for k in records.keys where k.hasPrefix("injury:") { out.append((k, nil)) }
        for k in records.keys where k.hasPrefix("training:") || k.hasPrefix("condresult:") {
            let d = String(k.split(separator: ":")[1])
            if d >= from, d <= t, !keep.contains(d) { out.append((k, nil)) }
        }
        for k in ["autoAdjust:\(t)", "todayAdjustment:\(t)", "exFlags:\(t)", "logdraft:\(t):am", "logging:\(t)", "chargeWoke:\(t)", "scoreLog:\(t)"] { out.append((k, nil)) }
        // Half the day's food, in four meals.
        let mid = day.midnightMs(t)
        func meal(_ n: String, _ c: Double, _ p: Double, _ cb: Double, _ f: Double, _ h: Double) -> JSONValue {
            .object(JSONObject([("n", .string(n)), ("cal", .number(c)), ("p", .number(p)), ("c", .number(cb)), ("f", .number(f)), ("t", .number(mid + h * 3_600_000))]))
        }
        let meals: [JSONValue] = [meal("Oats", 420, 18, 60, 9, 6.4), meal("Flat white", 120, 6, 10, 5, 6.6),
                                  meal("Chicken & rice", 610, 45, 50, 25, 7.0), meal("Yoghurt & berries", 260, 21, 28, 6, 7.3)]
        var fuel = JSONObject(); fuel["meals"] = .array(meals); fuel["water"] = .number(1250)
        out.append(("fuel:\(t)", .object(fuel)))
        // The squat still to come.
        if let k = records.keys.filter({ $0.hasPrefix("goals:") }).max(), var g = records.object(k), var list = g["list"]?.array, var first = list.first?.object {
            first["targetWeight"] = .number(130); first["detail"] = .string("Squat 130"); list[0] = .object(first); g["list"] = .array(list)
            out.append((k, .object(g)))
        }
        return out
    }
}
