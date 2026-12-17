import Foundation

/* The finished week's checks (validateWeekPlan), the conditioning pass that runs before it,
   and whether a benchmark is due. */
extension Plan.Planner {
    func dayLoadOn(_ date: String) -> (lowerHeavy: Bool, quality: Bool, sport: Bool, any: Bool) {
        var r = (lowerHeavy: false, quality: false, sport: false, any: false)
        for slot in ["am", "pm"] {
            guard let b = sget("weekplan:\(date):\(slot)"), b.truthy else { continue }
            r.any = true
            if b["type"] == "sport" { r.sport = true }
            else if b["type"] == "run" { if c("VALIDATOR_QUALITY_RUN_TYPES").strs.contains(b["details"]["runType"].or(b["details"]["type"]).text) { r.quality = true } }
            else if b["type"] == "strength" && b["details"]["exercises"].isArr {
                if b["details"]["exercises"].arr.contains(where: { e in e.truthy && !e["skippedForInjury"].truthy && c("LOWER_BODY_AREAS").strs.contains(e["area"].text)
                    && (lib[e["exerciseId"].text].truthy ? lib[e["exerciseId"].text]["category"] == "main_strength" : e["category"] == "main_strength") }) { r.lowerHeavy = true }
            }
        }
        return r
    }

    func validateWeekPlan(_ dates: [String]) -> PV {
        var notes: [PV] = []
        func dn(_ d: String) -> String { ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][Day.weekdayMon0(d)] }
        let st = setup() ?? [:]
        let slv = parseIntJS(st["sessionLength"])
        let sessionLength: Double? = slv.isNaN || slv == 0 ? nil : slv
        let beginner = getAthleteState([]).experience == "beginner"
        let personalSets = personalSetsByCategory()
        struct Day_ { var date: String; var lowerHeavy = false; var quality = false; var any = false; var carried = false }
        var days: [Day_] = []
        let prev = shift(dates[0], -1)
        let pl = dayLoadOn(prev)
        days.append(Day_(date: prev, lowerHeavy: pl.lowerHeavy, quality: pl.quality, any: false, carried: true))
        var setsByArea: [(String, Double)] = []
        func addSets(_ a: String, _ n: Double) { if let i = setsByArea.firstIndex(where: { $0.0 == a }) { setsByArea[i].1 += n } else { setsByArea.append((a, n)) } }
        var trainingDays = 0
        for date in dates {
            var day = Day_(date: date)
            for slot in ["am", "pm"] {
                let key = "weekplan:\(date):\(slot)"
                guard var block = sget(key), block.truthy, block["details"].truthy else { continue }
                if block["type"] == "strength" && block["details"]["exercises"].isArr {
                    day.any = true
                    let exs = block["details"]["exercises"].arr.filter { $0.truthy && !$0["skippedForInjury"].truthy }
                    if exs.contains(where: { e in c("LOWER_BODY_AREAS").strs.contains(e["area"].text) && (e["category"] == "main_strength" || lib[e["exerciseId"].text]["category"] == "main_strength") }) { day.lowerHeavy = true }
                    for e in exs where e["area"].truthy { let n = e["sets"].number; addSets(e["area"].text, n.isNaN || n == 0 ? 3 : n) }
                    if let len = sessionLength, !block["details"]["metcon"].truthy, date >= today {
                        var mins = estimateDuration(block, personalSets: personalSets, sessionLength: len)
                        var trimmed = 0
                        while let m = mins, m > len + cn("VALIDATOR_MAX_SESSION_MIN_OVER"),
                              Double(block["details"]["exercises"].arr.filter { !$0["skippedForInjury"].truthy }.count) > cn("VALIDATOR_MIN_EXERCISES_AFTER_TRIM") {
                            var exArr = block["details"]["exercises"].arr
                            let idx = exArr.indices.filter { !exArr[$0]["skippedForInjury"].truthy }.last!
                            exArr.remove(at: idx); trimmed += 1
                            block["details"]["exercises"] = .arr(exArr)
                            mins = estimateDuration(block, personalSets: personalSets, sessionLength: len)
                        }
                        if trimmed > 0 {
                            sset(key, block)
                            notes.append(["kind": "trimmed", "date": .str(date), "text": .str("\(dn(date)): dropped \(trimmed) accessor\(trimmed > 1 ? "ies" : "y") so the session fits your ~\(JS.str(len)) min.")])
                        }
                    }
                } else if block["type"] == "run" {
                    day.any = true
                    let rt = block["details"]["runType"].or(block["details"]["type"]).or("easy").text
                    if c("VALIDATOR_QUALITY_RUN_TYPES").strs.contains(rt) { day.quality = true }
                } else if block["type"] == "sport" { day.any = true }
            }
            if day.any { trainingDays += 1 }
            days.append(day)
        }
        for i in 0..<(days.count - 1) {
            let gap = Int(cn("VALIDATOR_MIN_DAYS_BETWEEN_HARD"))
            if days[i].lowerHeavy && i + gap < days.count && days[i + gap].quality && gap == 1 {
                notes.append(["kind": "spacing", "date": .str(days[i + 1].date), "text": .str("Heavy legs on \(dn(days[i].date)) sit right before a quality run — keep the run easy if your legs feel it.")])
            }
            if days[i].quality && days[i + 1].lowerHeavy {
                notes.append(["kind": "spacing", "date": .str(days[i + 1].date), "text": .str("Heavy legs on \(dn(days[i + 1].date)) come straight after \(dn(days[i].date))'s hard run — consider lighter legs or moving one.")])
            }
            if days[i].lowerHeavy && days[i + 1].lowerHeavy {
                notes.append(["kind": "spacing", "date": .str(days[i + 1].date), "text": .str("Heavy lower-body work two days running (\(dn(days[i].date)), \(dn(days[i + 1].date))).")])
            }
        }
        // Sport load note: no sport blocks in what the port places.
        let hard = days.filter { !$0.carried && ($0.lowerHeavy || $0.quality) }.count
        if Double(hard) > cn("VALIDATOR_MAX_HARD_DAYS_PER_WEEK") { notes.append(["kind": "load", "text": .str("\(hard) demanding days in one week is a lot — treat the lightest as optional.")]) }
        if Double(days.filter { !$0.carried && $0.lowerHeavy }.count) > cn("VALIDATOR_MAX_LOWER_HEAVY_DAYS") { notes.append(["kind": "load", "text": "More than three heavy lower-body days this week."]) }
        let maxBeg = cn("VALIDATOR_MAX_BEGINNER_TRAINING_DAYS")
        if beginner && Double(trainingDays) > maxBeg {
            notes.append(["kind": "capacity", "text": .str("\(trainingDays) training days is more than a new lifter usually recovers from; \(JS.str(maxBeg)) is plenty to start.")])
        }
        let cap = beginner ? cn("VALIDATOR_BEGINNER_MAX_SETS_PER_MUSCLE") : cn("VALIDATOR_MAX_WEEKLY_SETS_PER_MUSCLE")
        for (a, n) in orderedObjectKeys(setsByArea) where n > cap {
            let label = a.range(of: "_").map { a.replacingCharacters(in: $0, with: " ") } ?? a
            notes.append(["kind": "volume", "text": .str("\(label): \(JS.str(n)) sets this week is above the \(JS.str(cap)) a week most people recover from.")])
        }
        let mk = "weekmeta:\(dates[0])"
        var meta = sget(mk) ?? [:]
        if !meta.isObj { meta = [:] }
        meta["validatorNotes"] = .arr(notes)
        sset(mk, meta)
        return ["ok": .bool(notes.isEmpty), "notes": .arr(notes)]
    }
    /// Object.keys order: integer-like keys first, ascending, then the rest in insertion order.
    func orderedObjectKeys<T>(_ pairs: [(String, T)]) -> [(String, T)] {
        func intKey(_ s: String) -> Int? { guard let n = Int(s), n >= 0, String(n) == s else { return nil }; return n }
        let ints = pairs.filter { intKey($0.0) != nil }.sorted { intKey($0.0)! < intKey($1.0)! }
        return ints + pairs.filter { intKey($0.0) == nil }
    }

    /// Finishers and metcons are the only thing it tunes, and the port places neither.
    func tuneConditioningForRecovery(_ dates: [String]) -> Int {
        for d in dates where d >= today {
            for slot in ["am", "pm"] {
                if let b = sget("weekplan:\(d):\(slot)"), b["type"] == "strength", b["details"]["finisher"].truthy || (b["details"]["metcon"].truthy && !b["details"]["metcon"]["benchmark"].truthy) {
                    fatalError("conditioning tuning is not ported")
                }
            }
        }
        return 0
    }

    func benchmarkDueOn(_ date: String) -> (key: String, overdue: Bool)? {
        if isDeloadWeek(date) { return nil }
        if !slist("condresult:").isEmpty || !slist("condResult:").isEmpty { fatalError("conditioning results are not ported") }
        var lastDate: String? = nil
        if let p = sget("settings:benchmarkPlanned"), let d = p["date"].str, !d.isEmpty, d >= today { lastDate = d }
        if let l = lastDate, Double(Day.between(l, date)) < cn("BENCHMARK_EVERY_DAYS") { return nil }
        let from = shift(date, -28)
        let n = allSessions().filter { $0.truthy && $0["date"].text >= from && $0["date"].text < date }.count
        if n < 6 { return nil }
        return (c("BENCHMARK_ORDER")[0].text, false)
    }
}
