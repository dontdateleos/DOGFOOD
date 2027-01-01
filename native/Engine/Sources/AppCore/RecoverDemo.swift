import Foundation
import Engine
import StoreCore

/* Made-up records for Recover's screenshots (debug builds; -PMScreen recoversleep, sleepweek,
   recovernap, napwhy, flightplan). The sample's nights have hours but few clock times, so these
   give the last ten nights a bed and a wake time, last night its times awake, the week one short
   night, and today a nap after a short night. */
public enum RecoverDemo {
    /// A fortnight of nights from a watch, and none for last night (-PMScreen recovernonight).
    public static func noNight(records: RecordBag, day: AppDay) -> [RecordWrite] {
        (0..<14).map { k in
            let d = Day.shift(day.today, -k)
            var e = records.object("entry:\(d)") ?? JSONObject([("date", .string(d)), ("durationHrs", .number(7.4))])
            if k == 0 { for f in ["durationHrs", "wakeClock", "bedClock", "sleepEst"] { e[f] = nil } } else { e["sleepSource"] = .string("Watch") }
            return ("entry:\(d)", .object(e))
        }
    }
    /// Bed and wake times for the last ten nights; last night 22:55 to 06:27 with two times awake.
    public static func night(records: RecordBag, day: AppDay) -> [RecordWrite] {
        var out: [RecordWrite] = []
        for k in 0..<10 {
            let d = Day.shift(day.today, -k)
            var e = records.object("entry:\(d)") ?? JSONObject([("date", .string(d)), ("durationHrs", .number(7.4))])
            e["bedClock"] = .string(k == 0 ? "22:55" : "22:\(40 + (k * 7) % 20)")
            e["wakeClock"] = .string(k == 0 ? "06:27" : "06:\(20 + (k * 3) % 20)")
            if k == 0 {
                e["awakeMin"] = .number(32)
                e["sleepGaps"] = .array([(200, 12), (330, 20)].map { .object(JSONObject([("at", .number(Double($0.0))), ("min", .number(Double($0.1)))])) })
                // The night by stage (3 core, 4 deep, 5 REM), around the two times awake.
                let st: [(Int, Int, Int)] = [(0, 25, 3), (25, 55, 4), (80, 40, 3), (120, 25, 5), (145, 55, 3), (212, 30, 4), (242, 50, 3), (292, 38, 5),
                                             (350, 45, 3), (395, 40, 5), (435, 17, 3)]
                e["sleepStages"] = .array(st.map { .object(JSONObject([("at", .number(Double($0.0))), ("min", .number(Double($0.1))), ("s", .number(Double($0.2)))])) })
            }
            out.append(("entry:\(d)", .object(e)))
        }
        return out
    }

    /// The week with one short night (yesterday, 5 h 54).
    public static func shortWeek(records: RecordBag, day: AppDay) -> [RecordWrite] {
        var out = night(records: records, day: day)
        let y = "entry:\(Day.shift(day.today, -1))"
        if let i = out.firstIndex(where: { $0.key == y }), var e = out[i].value?.object {
            e["durationHrs"] = .number(5.9); e["sleepEst"] = nil
            out[i] = (y, .object(e))
        }
        return out
    }

    /// A short night (6 h 10) and a 25 minute nap that ended at 14:10.
    public static func nap(records: RecordBag, day: AppDay) -> [RecordWrite] {
        var out = night(records: records, day: day)
        let t = "entry:\(day.today)"
        if let i = out.firstIndex(where: { $0.key == t }), var e = out[i].value?.object {
            let start = Date(timeIntervalSince1970: (day.midnightMs(day.today) + 13.75 * 3_600_000) / 1000)
            e["durationHrs"] = .number(6.17); e["bedClock"] = .string("23:45"); e["sleepGaps"] = nil; e["awakeMin"] = .number(32)
            e[Naps.field] = .array([.object(JSONObject([("start", .string(ISO8601DateFormatter().string(from: start))), ("min", .number(25))]))])
            out[i] = (t, .object(e))
        }
        // The sample's last fortnight of training holds its Charge at the floor, where no night
        // could have moved it: without it and today's plan, the short night shows and the nap counts.
        let from = "training:\(Day.shift(day.today, -12))"
        for k in records.keys(prefix: "training:") where k >= from { out.append((k, nil)) }
        for k in records.keys(prefix: "weekplan:\(day.today)") { out.append((k, nil)) }
        return out
    }

    /// Follow my cycle on, with five made-up cycles of 28 days (the latest began 20 days ago) and
    /// resting heart rate three beats up in the second half, so the band steps.
    public static func cycle(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let starts = (0...5).reversed().map { Day.shift(day.today, -(20 + $0 * 28)) }
        var out: [RecordWrite] = [(CycleNormal.key, .object(JSONObject([("on", .bool(true)), ("starts", .array(starts.map { .string($0) })), ("read", .string(day.today))])))]
        guard let m = Cycle.model(starts) else { return out }
        for k in 0..<56 {
            let d = Day.shift(day.today, -k)
            var e = records.object("entry:\(d)") ?? JSONObject([("date", .string(d))])
            e["restingHR"] = .number(52 + Double((k * 7) % 4) + (Cycle.phase(d, m) == 2 ? 3 : 0))
            out.append(("entry:\(d)", .object(e)))
        }
        return out
    }

    /// The nap, and an easy run this morning, so See why's bar has a part that took and one that gave.
    public static func napAndRun(records: RecordBag, day: AppDay) -> [RecordWrite] {
        let at = day.midnightMs(day.today) + (6 + 50.0 / 60) * 3_600_000
        // What was kept that morning was another night's: the Charge woken with is this one's.
        return nap(records: records, day: day) + [("chargeWoke:\(day.today)", nil), ("training:\(day.today):demo", .object(JSONObject([
            ("date", .string(day.today)), ("slot", .string("am")), ("type", .string("run")), ("timestamp", .number(at)),
            ("runType", .string("easy")), ("distanceKm", .number(5)), ("durationMin", .number(30)), ("pace", .string("6:00/km"))])))]
    }
}

extension RecoverDemo {
    /// A flight to London the day after tomorrow, planned today, on top of the made-up nights.
    public static func flight(records: RecordBag, day: AppDay) -> [RecordWrite] {
        night(records: records, day: day) + [FlightPlan.save(zone: "Europe/London", depart: Day.shift(day.today, 2), day: day)]
    }
}
