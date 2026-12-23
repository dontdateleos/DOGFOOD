import Foundation
import Engine
import StoreCore

/* The session length that stands on a day. Program's "Different length each day" (off unless
   switched on) gives each weekday its own in settings:trainingSetup (perDayLength, dayLengths);
   otherwise every day has the one sessionLength. The planner reads the same two fields
   (Plan.Planner.lengthOn). */
public enum DayLength {
    /// The day's own length, when each day has one and this weekday is set.
    public static func own(on date: String, records: RecordBag) -> Double? {
        guard !PlanBridge.webRules, let s = records.object("settings:trainingSetup"), s.bool("perDayLength") == true,
              Day.number(date) != nil, let v = s.object("dayLengths")?.number(ProgramSetup.weekdays[Day.weekdayMon0(date)]), v > 0 else { return nil }
        return v.rounded(.towardZero)
    }
    /// Minutes for `date`: the day's own, else the one session length (nil with no setup).
    public static func minutes(on date: String, records: RecordBag) -> Double? {
        own(on: date, records: records) ?? records.object("settings:trainingSetup")?.number("sessionLength")
    }
}
