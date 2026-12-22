import Foundation

/* Goal trends and strength level: is a goal's lift improving, flat or going backwards
   (classifyGoalAdaptation, from the same metric the goal ring tracks), how hard a goal's
   timeline pushes (computeStrengthDemandPressure), the strength level against bodyweight
   standards (computeStrengthLevel), and the first target the app offers (benchmarkAndSuggestTarget,
   which for someone brand new is a calibration week, not a made-up number). */
extension Plan.Planner {
    struct MetricPoint { var date: String; var value: Double; var daysAgo: Double }

    // MARK: small readers
    /// parseFloat: the leading number of a string, NaN if there is none.
    func parseFloatJS(_ v: PV) -> Double {
        if case .num(let d) = v { return d }
        let s = v.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let re = try? NSRegularExpression(pattern: "^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?"),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s) else {
            return s.hasPrefix("Infinity") ? .infinity : .nan
        }
        return Double(s[r]) ?? .nan
    }
    /// e1RM: Epley, a single is the max, a logged RIR counted up to E1RM_RIR_CAP.
    func e1RMJS(_ weight: Double, _ reps: Double, _ rir: Double?) -> Double? {
        if weight == 0 || weight.isNaN || reps == 0 || reps.isNaN { return nil }
        var n = reps
        let maxReps = cn("E1RM_MAX_REPS")
        if let rir, rir.isFinite, rir > 0, n < maxReps { n = min(maxReps, n + min(cn("E1RM_RIR_CAP"), rir)) }
        return n <= 1 ? weight : weight * (1 + n / 30)
    }
    /// loggedRirOf: the RIR you logged, not an estimate.
    func loggedRirOf(_ ex: PV) -> Double? {
        let e = ex["effort"]
        guard e.truthy, e["source"] == "logged", !e["rir"].isNullish, e["rir"] != "" else { return nil }
        let r = e["rir"].number
        return r.isFinite ? r : nil
    }
    /// The sets of a logged lift as (weight, reps) pairs that were really done together.
    func realSets(_ e: PV) -> [(kg: Double, reps: Double)] {
        let rs = e["repsPerSet"].isArr && e["repsPerSet"].count > 0 ? e["repsPerSet"].arr.map(\.number) : [parseFloatJS(e["reps"])]
        let ws = e["weightPerSet"].isArr && e["weightPerSet"].count > 0 ? e["weightPerSet"].arr.map(\.number) : []
        let top = parseFloatJS(e["weight"])
        return rs.enumerated().map { i, n in (i < ws.count && ws[i] > 0 ? ws[i] : top, n) }.filter { $0.0 > 0 && $0.1 > 0 }
    }
    /// The best estimated max of a lift that day over its real sets. Reps past 20 add nothing: an estimate from them says little.
    func bestSetMax(_ e: PV, rir: Double? = nil) -> (kg: Double, reps: Double)? {
        realSets(e).compactMap { st in e1RMJS(st.kg, min(20, st.reps), rir).map { ($0, st.reps) } }.max { $0.0 < $1.0 }
    }
    /// Saved as planned with nothing typed: the plan's figures, not what was lifted.
    func untouched(_ e: PV) -> Bool { e["repsPrefilled"].truthy && !e["weightTyped"].truthy }
    func exerciseAreaVolume(_ e: PV, _ area: String) -> Double {
        var v = 0.0
        if e["area"] == .str(area) { v += !e["primaryVolume"].isNullish ? e["primaryVolume"].number : e["volume"].number }
        if e["secondaryArea"] == .str(area) { v += e["secondaryVolume"].n0 }
        return v
    }
    /// areaLoadRatio: this week's volume for an area against the week before, nil without a week before.
    func areaLoadRatio(_ area: String) -> Double? {
        var recent = 0.0, prior = 0.0
        for s in allSessions() where s["type"] == "strength" && s["exercises"].truthy {
            let ago = daysAgo(s["date"].text)
            let vol = s["exercises"].arr.reduce(0.0) { $0 + exerciseAreaVolume($1, area) }
            if ago >= 0 && ago < 7 { recent += vol } else if ago >= 7 && ago < 14 { prior += vol }
        }
        if prior == 0 { return nil }
        return recent / prior
    }
    func nameMatches(_ e: PV, _ target: PV) -> Bool {
        e["name"].truthy && e["name"].text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == target.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: the adaptation engine
    /// A lift is followed by its estimated max a session, so added reps count as progress (Plotkin 2022:
    /// adding reps and adding weight gain about the same). The web app compared the weight alone.
    func getGoalMetricHistory(_ goal: PV, _ daysBack: Double) -> [MetricPoint] {
        var points: [MetricPoint] = []
        let sessions = allSessions()
        if (goal["type"] == "strength" || goal["type"] == "hypertrophy") && goal["targetExercise"].truthy {
            for s in sessions where s["type"] == "strength" && s["exercises"].truthy {
                let ago = daysAgo(s["date"].text)
                if ago < 0 || ago > daysBack { continue }
                for e in s["exercises"].arr where nameMatches(e, goal["targetExercise"]) && e["weight"].truthy && !untouched(e) {
                    if let m = bestSetMax(e) { points.append(MetricPoint(date: s["date"].text, value: m.kg, daysAgo: ago)) }
                }
            }
        } else if goal["type"] == "running" && goal["targetDistance"].truthy {
            let td = goal["targetDistance"].number
            for s in sessions where s["type"] == "run" && s["distanceKm"].truthy {
                let ago = daysAgo(s["date"].text)
                if ago < 0 || ago > daysBack { continue }
                if goal["targetTime"].truthy && !s["durationMin"].truthy { continue }
                let d = s["distanceKm"].number
                if goal["targetTime"].truthy {
                    if abs(d - td) / td <= 0.15 { points.append(MetricPoint(date: s["date"].text, value: s["durationMin"].number / d * td, daysAgo: ago)) }
                } else {
                    points.append(MetricPoint(date: s["date"].text, value: d, daysAgo: ago))
                }
            }
        }
        return points
    }
    func classifyGoalAdaptation(_ goal: PV) -> PV {
        let W = cn("ADAPTATION_WINDOW_DAYS"), noise = cn("ADAPTATION_NOISE_THRESHOLD")
        let lower = goal["type"] == "running" && goal["targetTime"].truthy
        let points = getGoalMetricHistory(goal, W * 2)
        let recent = points.filter { $0.daysAgo < W }, prior = points.filter { $0.daysAgo >= W }
        if recent.isEmpty { return ["status": "insufficient_data", "reason": .str("No qualifying sessions logged in the last \(JS.str(W)) days.")] }
        if prior.isEmpty { return ["status": "insufficient_data", "reason": "Recent data exists, but nothing from before that to compare against yet."] }
        let rv = recent.map(\.value), pv = prior.map(\.value)
        let recentBest = lower ? rv.min()! : rv.max()!
        let priorBest = lower ? pv.min()! : pv.max()!
        let pct = lower ? (priorBest - recentBest) / priorBest : (recentBest - priorBest) / priorBest
        let status: String
        if pct > noise { status = pct > noise * 3 ? "improving_fast" : "improving" }
        else if pct < -noise { status = "declining" }
        else { status = "plateauing" }
        var loadTrend: PV = .null
        var area: String? = nil
        if goal["type"] == "running" { area = "hamstrings" }
        else if (goal["type"] == "strength" || goal["type"] == "hypertrophy") && goal["targetExercise"].truthy {
            let tags = guessTags(goal["targetExercise"].text)
            if tags.truthy, tags["primary"].truthy { area = tags["primary"].text }
        }
        if let area, let ratio = areaLoadRatio(area) { loadTrend = .str(ratio > 1.15 ? "rising" : (ratio < 0.85 ? "falling" : "stable")) }
        let interpretation: String
        if status == "declining" && loadTrend == "rising" { interpretation = "Load has been climbing while this is trending backward — worth checking whether fatigue/tolerance is the limiter before pushing harder." }
        else if status == "declining" { interpretation = "Trending backward — worth a closer look at recovery, exercise execution, or whether this is genuine regression vs. noise." }
        else if status == "plateauing" { interpretation = "Flat over the last few weeks. If recovery and consistency have been fine, this may call for a stimulus change (new variation, more volume, or a deliberate progression push) rather than just more of the same." }
        else if status == "improving_fast" { interpretation = "Improving faster than the noise threshold by a wide margin — this may be a good candidate to progress sooner than originally planned." }
        else { interpretation = "Genuine forward progress over the last few weeks." }
        return ["status": .str(status), "recentBest": PV(recentBest), "priorBest": PV(priorBest), "pctChange": PV(JS.round(pct * 1000) / 10),
                "recentCount": PV(recent.count), "priorCount": PV(prior.count), "loadTrend": loadTrend, "interpretation": .str(interpretation)]
    }

    // MARK: goal values and demand
    /// getGoalCurrentValue: the best weight for a lift goal; the best projected time, or the longest run, for a running goal.
    func getGoalCurrentValue(_ p: PV) -> (value: Double, unit: String, better: String)? {
        let sessions = allSessions()
        if (p["type"] == "strength" || p["type"] == "hypertrophy") && p["targetExercise"].truthy && p["targetWeight"].truthy {
            var best: Double? = nil
            for s in sessions where s["type"] == "strength" && s["exercises"].truthy {
                for e in s["exercises"].arr where nameMatches(e, p["targetExercise"]) && e["weight"].truthy {
                    let w = e["weight"].number
                    if best == nil || w > best! { best = w }
                }
            }
            return best.map { ($0, "kg", "higher") }
        }
        if p["type"] == "running" && p["targetDistance"].truthy && p["targetTime"].truthy {
            let td = p["targetDistance"].number
            var best: Double? = nil
            for s in sessions where s["type"] == "run" && s["distanceKm"].truthy && s["durationMin"].truthy {
                let ago = daysAgo(s["date"].text), d = s["distanceKm"].number
                if ago >= 0 && ago <= 60 && abs(d - td) / td <= 0.15 {
                    let t = s["durationMin"].number / d * td
                    if best == nil || t < best! { best = t }
                }
            }
            return best.map { ($0, "min", "lower") }
        }
        if p["type"] == "running" && p["targetDistance"].truthy {
            var longest: Double? = nil
            for s in sessions where s["type"] == "run" && s["distanceKm"].truthy {
                let ago = daysAgo(s["date"].text), d = s["distanceKm"].number
                if ago >= 0 && ago <= 30 && (longest == nil || d > longest!) { longest = d }
            }
            return longest.map { ($0, "km", "higher") }
        }
        return nil
    }
    func strengthStandardSex() -> String {
        if let s = sget("settings:strengthStandardSex"), s.truthy { return s.text }
        return "male"
    }
    func computeStrengthDemandPressure(_ goal: PV) -> (pressure: Double, tier: String?)? {
        guard goal.truthy, goal["targetExercise"].truthy, goal["targetWeight"].truthy, goal["targetDate"].truthy else { return nil }
        guard let current = getGoalCurrentValue(goal), current.value != 0, !current.value.isNaN else { return nil }
        let weeks = Double(Day.between(today, goal["targetDate"].text)) / 7
        if weeks <= 0 { return nil }
        let required = ((goal["targetWeight"].number - current.value) / current.value) / weeks
        if required <= 0 { return (0, nil) }
        let level = computeStrengthLevel(strengthStandardSex())
        var tier = "intermediate"
        if !level["error"].truthy {
            let nameLower = goal["targetExercise"].text.lowercased()
            let KW = c("STANDARD_LIFT_KEYWORDS")
            if let key = KW.keys.first(where: { k in KW[k].strs.contains { nameLower == $0 || nameLower == $0 + "s" } }), level["lifts"][key].truthy {
                tier = level["lifts"][key]["tier"].text
            }
        }
        let E = c("STRENGTH_PROGRESS_EXPECTATIONS")
        let exp = E[tier].truthy ? E[tier] : E["intermediate"]
        return (required / (exp["pct"].number / exp["weeks"].number), tier)
    }

    // MARK: strength level
    func getLatestBodyMetrics(_ asOf: String) -> PV? {
        let dates = slist("bodymetrics:").map { String($0.dropFirst("bodymetrics:".count)) }.filter { $0 <= asOf }.sorted().reversed()
        guard let d = dates.first, var o = sget("bodymetrics:\(d)") else { return nil }
        if o.truthy && !o["date"].truthy { o["date"] = .str(d) }
        return o
    }
    func bodyweightTimeline() -> [(date: String, weight: Double)] {
        var out: [(date: String, weight: Double)] = []
        for k in slist("bodymetrics:") {
            guard let v = sget(k), v.truthy else { continue }
            let w = parseFloatJS(v["weight"])
            if w > 0 { out.append((String(k.dropFirst("bodymetrics:".count)), w)) }
        }
        return out.planSorted { $0.date < $1.date ? -1 : ($0.date > $1.date ? 1 : 0) }
    }
    /// bodyweightOn: the smoothed trend (seven-day time constant) on a date, carried both ways.
    func bodyweightOn(_ timeline: [(date: String, weight: Double)], _ date: String) -> Double? {
        guard let first = timeline.first else { return nil }
        let tau = cn("BW_TREND_TAU_DAYS")
        var t: Double? = nil, last = ""
        for r in timeline {
            if r.date > date { break }
            guard let cur = t else { t = r.weight; last = r.date; continue }
            let gap = max(1.0, Double(Day.between(last, r.date)))
            let a = 1 - exp(-gap / tau)
            t = cur + a * (r.weight - cur); last = r.date
        }
        return t.map { JS.round($0 * 10) / 10 } ?? first.weight
    }
    func calculateE1RM(_ weight: PV, _ reps: PV, _ rir: Double?) -> (value: Double?, confidence: String)? {
        if reps.isNullish || weight.isNullish || reps.number < 1 { return nil }
        let r = reps.number
        let value = e1RMJS(weight.number, r, rir)
        let conf = r <= 6 ? "good" : r <= 10 ? "ok" : r <= 15 ? "low" : "discard"
        return (value, conf)
    }
    func classifyStrengthTier(_ ratio: Double, _ lift: String, _ sex: String) -> String {
        let bands = c("STRENGTH_STANDARDS_MALE")[lift]
        let adj = sex == "female" ? ratio / c("FEMALE_ADJUSTMENT")[lift].number : ratio
        for t in ["elite", "advanced", "intermediate", "novice", "beginner"] where adj >= bands[t].number { return t }
        return "below beginner"
    }
    func computeStrengthLevel(_ sex: String) -> PV {
        guard var bm = getLatestBodyMetrics(today), bm["weight"].truthy else { return ["error": "no-bodyweight"] }
        if let tw = bodyweightOn(bodyweightTimeline(), today), tw > 0 { bm["weight"] = PV(tw) }
        let bw = bm["weight"].number
        let sessions = allSessions()
        var results: PV = [:]
        let KW = c("STANDARD_LIFT_KEYWORDS")
        for lift in KW.keys {
            let keywords = KW[lift].strs
            var best: (value: Double, confidence: String, date: String)? = nil
            for s in sessions where s["type"] == "strength" && s["exercises"].truthy {
                let ago = daysAgo(s["date"].text)
                if ago < 0 || ago > 42 { continue }
                for e in s["exercises"].arr {
                    if !e["name"].truthy || !e["weight"].truthy || !e["reps"].truthy { continue }
                    let n = e["name"].text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !keywords.contains(where: { n == $0 || n == $0 + "s" }) { continue }
                    // Each set on its own: the heaviest weight never goes with another set's reps.
                    for st in realSets(e) {
                        guard let r = calculateE1RM(PV(st.kg), PV(st.reps), loggedRirOf(e)), let v = r.value, v != 0, !v.isNaN, r.confidence != "discard" else { continue }
                        if best == nil || v > best!.value { best = (v, r.confidence, s["date"].text) }
                    }
                }
            }
            if let b = best {
                let ratio = b.value / bw
                results[lift] = ["e1RM": PV(JS.round(b.value * 10) / 10), "ratio": PV(JS.round(ratio * 100) / 100), "confidence": .str(b.confidence),
                                 "tier": .str(classifyStrengthTier(ratio, lift, sex)), "date": .str(b.date)]
            } else {
                results[lift] = .null
            }
        }
        return ["bodyweight": PV(bw), "lifts": results]
    }
    func computeRunningPaceProfile() -> PV {
        let hard = allSessions().filter { s in
            guard s["type"] == "run", s["distanceKm"].truthy, s["durationMin"].truthy, ["tempo", "interval", "race", "long"].contains(s["runType"].str ?? "") else { return false }
            let ago = daysAgo(s["date"].text)
            return ago >= 0 && ago <= 90
        }
        if hard.isEmpty { return ["error": "no-hard-runs"] }
        var results: PV = [:]
        for (label, stdV) in c("STANDARD_DISTANCES").entries {
            let std = stdV.number
            var best: PV = .undef
            for r in hard {
                let d = r["distanceKm"].number, dur = r["durationMin"].number
                let ratio = d / std, pace = dur / d
                let t: Double, method: String
                if ratio >= 0.9 && ratio <= 1.1 { t = pace * std; method = "direct" }
                else if ratio >= 0.5 && ratio <= 2.0 { t = dur * pow(std / d, 1.06); method = "riegel" }
                else { continue }
                if !best.truthy || t < best["time"].number { best = ["time": PV(t), "method": .str(method), "fromDistance": r["distanceKm"], "fromDate": r["date"]] }
            }
            if best.truthy { results[label] = best }
        }
        return ["results": results, "hardRunCount": PV(hard.count)]
    }

    // MARK: first targets
    /// isCalibrationPhase: fewer than two sessions ever.
    func isCalibrationPhase() -> Bool { allSessions().count < 2 }
    func benchmarkAndSuggestTarget(_ goalType: String) -> PV? {
        if isCalibrationPhase() {
            if goalType == "strength" || goalType == "hypertrophy" {
                return ["phase": "calibration",
                        "reason": "Brand new here — this first week is about establishing a real baseline, not guessing at one. A specific weight target would just be a fabricated number with nothing behind it yet.",
                        "starterExercises": ["Goblet Squat", "Push-up (or Bench Press if you have a bar)", "Dumbbell Row (or Lat Pulldown)", "Plank"],
                        "starterNote": "Simple, low-skill-barrier movements — the point this week is establishing what you can actually do, not maximizing load."]
            }
            if goalType == "running" {
                return ["phase": "calibration",
                        "reason": "Brand new here — this first week is about establishing a real baseline, not guessing at one.",
                        "starterRunType": "Easy and long runs only this week — no intervals or tempo work yet. There's no current pace data to base intensity targets on, and starting with hard efforts before any baseline exists is how new runners get hurt.",
                        "starterNote": "Once this week is logged, a real target becomes possible from what you actually ran, not a guess."]
            }
        }
        if goalType == "strength" || goalType == "hypertrophy" {
            let level = computeStrengthLevel(strengthStandardSex())
            if level["error"].truthy { return ["phase": "benchmarking", "reason": "No bodyweight logged yet — log your weight (Settings → Body metrics) so a target can be calculated."] }
            var lifts = level["lifts"].entries.filter { $0.1.truthy }
            if lifts.isEmpty { return ["phase": "benchmarking", "reason": "No Back Squat, Bench Press, Deadlift, or Overhead Press logged in the last 6 weeks yet — log a few sets of one of these so a target can be calculated."] }
            lifts = lifts.planSorted { Double(Day.between($0.1["date"].text, $1.1["date"].text)) }
            let (key, data) = lifts[0]
            let name = key == "squat" ? "Back Squat" : key == "bench" ? "Bench Press" : key == "deadlift" ? "Deadlift" : "Overhead Press"
            let E = c("STRENGTH_PROGRESS_EXPECTATIONS")
            let exp = E[data["tier"].text].truthy ? E[data["tier"].text] : E["intermediate"]
            let pct = exp["pct"].number, weeks = exp["weeks"].number
            let e1 = data["e1RM"].number
            return ["phase": "suggested", "exerciseName": .str(name), "currentValue": data["e1RM"], "tier": data["tier"],
                    "targetWeight": PV(JS.round(e1 * (1 + pct) * 2) / 2), "targetDate": .str(shift(today, JS.int(weeks * 7))),
                    "reason": .str("Estimated from your current \(name) (\(JS.str(e1))kg e1RM, \(data["tier"].text) tier) — a \(JS.str(JS.round(pct * 100)))% increase over \(JS.str(weeks)) weeks is a reasonable, evidence-informed starting expectation for that tier, not a guarantee.")]
        }
        if goalType == "running" {
            let profile = computeRunningPaceProfile()
            if profile["error"].truthy { return ["phase": "benchmarking", "reason": "No hard-effort run (tempo/interval/long/race) logged in the last 90 days yet — log one so a target can be calculated. Easy runs alone understate real fitness."] }
            let b = profile["results"]["5K"]
            if !b.truthy { return ["phase": "benchmarking", "reason": "No run close enough to 5K distance to project from yet — a run at least half that distance is needed."] }
            let R = c("RUNNING_PROGRESS_EXPECTATION"), pct = R["pct"].number, weeks = R["weeks"].number
            let t = b["time"].number
            return ["phase": "suggested", "targetDistance": 5, "currentValue": PV(JS.round(t * 10) / 10), "targetTime": PV(JS.round(t * (1 - pct) * 10) / 10),
                    "targetDate": .str(shift(today, JS.int(weeks * 7))),
                    "reason": .str("Projected from your best recent hard effort (\(b["method"] == "direct" ? "run at" : "Riegel-projected from") \(b["fromDistance"].text)km on \(b["fromDate"].text)) — a \(JS.str(JS.round(pct * 100)))% improvement over \(JS.str(weeks)) weeks is a reasonable general starting expectation, not tier-specific (no age-graded running-tier system exists here) or a guarantee.")]
        }
        return nil
    }
}
