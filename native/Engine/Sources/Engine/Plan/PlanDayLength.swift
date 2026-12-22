import Foundation

/* A session length for each day (Program's "Different length each day", off unless switched on):
   settings:trainingSetup carries perDayLength and dayLengths ({"Mon": "30", "Sat": "90"}). With it
   on, a day's session is built and trimmed to that day's length; with it off, or for a day with no
   length of its own, the one session length stands and nothing here changes a plan. */
extension Plan.Planner {
    /// The length for `date`: the day's own when each day has one, else `base`.
    func lengthOn(_ date: String, _ base: Double) -> Double {
        guard !webRules, let s = setup(), s["perDayLength"].truthy, Day.number(date) != nil else { return base }
        let v = parseIntJS(s["dayLengths"][Plan.Planner.weekDayShort[Day.weekdayMon0(date)]])
        return v.isNaN || v <= 0 ? base : v
    }
    /// Whether each day has its own length.
    var lengthsByDay: Bool { !webRules && (setup()?["perDayLength"].truthy ?? false) }
}

extension Plan.Planner {
    /// The length the week as a whole is shaped on (how many lifts and runs it holds): the one
    /// session length, or the mean of the chosen days' own lengths.
    func weekLength(_ setup: PV) -> PV {
        guard lengthsByDay else { return setup["sessionLength"] }
        let base = parseIntJS(setup["sessionLength"])
        let own = setup["availableDays"].strs.map { d -> Double in
            let v = parseIntJS(setup["dayLengths"][d]); return v.isNaN || v <= 0 ? base : v
        }.filter { !$0.isNaN && $0 > 0 }
        guard !own.isEmpty else { return setup["sessionLength"] }
        return PV(jsRoundD(own.reduce(0, +) / Double(own.count)))
    }
}
