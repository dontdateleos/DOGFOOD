import Foundation

/* Sports (settings:sports): game days and session days placed around the lifts, the day or two
   before a game kept clear of heavy legs (and heavy upper work where the sport asks), the
   in-season block order, and the sport's load read by the week's checks. Names follow the app. */
extension Plan.Planner {
    /// sportEntryFrom(key, raw): a sport that is switched on, in one shape.
    struct SportEntry { var key: String; var def: PV; var season: String; var gameDays: [String]; var days: [String] }
    /// One sport day in the week: a game or a session.
    struct SportDay { var date: String; var key: String; var kind: String }

    /// getSportSettings: the stored record, or {} when there is none or it is not an object.
    func sportSettings() -> PV {
        guard let s = sget(cn_str("SPORTS_KEY")), s.truthy else { return [:] }
        return s
    }
    func sportEntryFrom(_ key: String, _ raw: PV) -> SportEntry? {
        let S = c("SPORTS")
        guard raw.truthy, raw["on"].truthy, S[key].truthy else { return nil }
        let gameDays = raw["gameDays"].isArr ? raw["gameDays"].arr.map(\.text) : (raw["roundDays"].isArr ? raw["roundDays"].arr.map(\.text) : [])
        let days = (raw["days"].isArr ? raw["days"].arr.map(\.text) : []).filter { !gameDays.contains($0) }
        return SportEntry(key: key, def: S[key], season: raw["season"] == "in" ? "in" : "off", gameDays: gameDays, days: days)
    }
    /// activeSports(): every sport switched on, in SPORT_ORDER.
    func activeSports() -> [SportEntry] {
        let s = sportSettings()
        return c("SPORT_ORDER").strs.compactMap { sportEntryFrom($0, s[$0]) }
    }
    /// mainSportOf: the sport with the most days a week, the earlier in the list on a tie.
    func mainSportOf(_ sports: [SportEntry]) -> SportEntry? {
        var best: (sp: SportEntry, n: Int)? = nil
        for sp in sports {
            let n = sp.days.count + sp.gameDays.count
            if best == nil || n > best!.n { best = (sp, n) }
        }
        return best?.sp
    }
    /// sportOfBlock: the sport a planned block is a day of, or nil.
    func sportOfBlock(_ block: PV?) -> String? {
        guard let b = block, b.truthy, b["details"].truthy, b["details"]["sport"].truthy, c("SPORTS")[b["details"]["sport"].text].truthy else { return nil }
        return b["details"]["sport"].text
    }
    /// sportDaysIn(dates, sports): from today on, one entry per sport and day, game before session.
    func sportDaysIn(_ dates: [String], _ sports: [SportEntry]) -> [SportDay] {
        var out: [SportDay] = []
        for d in dates where d >= today {
            let wd = weekdayOf(d)
            for sp in sports {
                if sp.gameDays.contains(wd) { out.append(SportDay(date: d, key: sp.key, kind: "game")) }
                else if sp.days.contains(wd) { out.append(SportDay(date: d, key: sp.key, kind: "session")) }
            }
        }
        return out
    }
    func heavyUpperEveSet(_ sportDays: [SportDay]) -> Set<String> {
        var eve = Set<String>()
        for sd in sportDays {
            let n = sd.kind == "game" ? JS.int(c("SPORTS")[sd.key]["heavyUpperClearDays"].n0) : 0
            if n >= 1 { for k in 1...n { eve.insert(shift(sd.date, -k)) } }
        }
        return eve
    }
    func heavyLegsEveSet(_ sportDays: [SportDay]) -> Set<String> {
        var eve = Set<String>()
        for sd in sportDays where sd.kind == "game" {
            let v = c("SPORTS")[sd.key]["heavyLegsClearDays"]
            let n = max(1, v.truthy ? JS.int(v.number) : 1)
            for k in 1...n { eve.insert(shift(sd.date, -k)) }
        }
        return eve
    }
    /// isGameEve(date, sports): inside the heavy-legs window before any game, by weekday.
    func isGameEve(_ date: String, _ sports: [SportEntry]) -> Bool {
        sports.contains { sp in
            let v = sp.def["heavyLegsClearDays"]
            let n = max(1, v.truthy ? JS.int(v.number) : 1)
            for k in 1...n where sp.gameDays.contains(weekdayOf(shift(date, k))) { return true }
            return false
        }
    }

    /// sportDayBlock(sd): a mobility block marked with the sport: the warm-up, then the after-session holds.
    func sportDayBlock(_ sd: SportDay) -> PV {
        let def = c("SPORTS")[sd.key]
        let word = sd.kind == "game" && def["gameWord"].truthy ? def["gameWord"].text.lowercased() : "session"
        let stretches = def["beforeSession"].arr.map { $0.with(["category": .str("before \(word)")]) }
            + def["afterSession"].arr.map { $0.with(["category": .str("after \(word)")]) }
        let title = sd.kind == "game"
            ? (def["gameTitle"].truthy ? def["gameTitle"].text : "\(def["label"].text) \((def["gameWord"].truthy ? def["gameWord"].text : "day").lowercased())")
            : (def["sessionTitle"].truthy ? def["sessionTitle"].text : "\(def["label"].text) session")
        return ["type": "mobility",
                "details": ["sport": .str(sd.key), "kind": .str(sd.kind), "title": .str(title), "stretches": .arr(stretches),
                            "notes": "Warm up moving, not holding — long held stretches straight before you play cost speed and power. The held stretches are for after."]]
    }
    /// creditSportStretches(date, keys): the after-session holds count toward the week's mobility.
    func creditSportStretches(_ date: String, _ keys: [String]) {
        var spent: [(String, Double)] = []
        for key in keys {
            for st in c("SPORTS")[key]["afterSession"].arr {
                let secs = romSecondsFor(st)
                if secs == 0 || secs.isNaN || !st["area"].truthy { continue }
                let a = st["area"].text
                if let j = spent.firstIndex(where: { $0.0 == a }) { spent[j].1 += secs } else { spent.append((a, secs)) }
            }
        }
        saveStretchLedgerFor(date, spent)
    }
    /// placeSportDays(gameDays): onto empty days only; two games on one day take am and pm.
    func placeSportDays(_ sportDays: [SportDay]) {
        var order: [String] = [], byDate: [String: [SportDay]] = [:]
        for sd in sportDays {
            if byDate[sd.date] == nil { order.append(sd.date); byDate[sd.date] = [] }
            byDate[sd.date]!.append(sd)
        }
        for date in order {
            if hasBlock(date) { continue }
            let put = Array(byDate[date]!.prefix(2))
            for (i, sd) in put.enumerated() { sset("weekplan:\(date):\(i == 0 ? "am" : "pm")", sportDayBlock(sd)) }
            creditSportStretches(date, put.map(\.key))
        }
    }
    /// placeSportSessions(sessionDays): last, into the free slot, or over a plain mobility evening.
    func placeSportSessions(_ sessionDays: [SportDay]) {
        for sd in sessionDays {
            let am = sget("weekplan:\(sd.date):am"), pm = sget("weekplan:\(sd.date):pm")
            if sportOfBlock(am) != nil || sportOfBlock(pm) != nil { continue }
            let slot: String? = am == nil ? "am" : pm == nil ? "pm" : (pm!["type"] == "mobility" ? "pm" : nil)
            guard let slot else { continue }
            sset("weekplan:\(sd.date):\(slot)", sportDayBlock(sd))
            creditSportStretches(sd.date, [sd.key])
        }
    }

    func isHeavyUpperTag(_ tag: String) -> Bool { ["upper", "push", "pull", "full_body"].contains(tag) }
    /// keepHeavyUpperOffEve: swap heavy upper days off the eves that ask for it, never onto a heavy-legs eve.
    func keepHeavyUpperOffEve(_ tagsIn: [String], _ dates: [String], _ upperEve: Set<String>, _ legsEve: Set<String>) -> (tags: [String], stuck: Bool) {
        var tags = tagsIn, stuck = false
        func dateAt(_ i: Int) -> String? { i < dates.count ? dates[i] : nil }
        for i in tags.indices {
            let tag = tags[i]
            guard let di = dateAt(i), upperEve.contains(di), isHeavyUpperTag(tag) else { continue }
            let j = tags.indices.first { k in
                k != i && !isHeavyUpperTag(tags[k]) && !(dateAt(k).map(upperEve.contains) ?? false)
                    && !(legsEve.contains(di) && isHeavyStrengthTag(tags[k]))
            }
            guard let j else { stuck = true; continue }
            tags.swapAt(i, j)
        }
        return (tags, stuck)
    }
    /// keepHeavyOffRoundEve: swap heavy-legs days off a game's eve where a lighter day can take it.
    func keepHeavyOffRoundEve(_ tagsIn: [String], _ dates: [String], _ eve: Set<String>) -> (tags: [String], stuck: Bool) {
        var tags = tagsIn, stuck = false
        func dateAt(_ i: Int) -> String? { i < dates.count ? dates[i] : nil }
        for i in tags.indices {
            let tag = tags[i]
            guard let di = dateAt(i), eve.contains(di), isHeavyStrengthTag(tag) else { continue }
            let j = tags.indices.first { k in k != i && !isHeavyStrengthTag(tags[k]) && !(dateAt(k).map(eve.contains) ?? false) }
            guard let j else { stuck = true; continue }
            tags.swapAt(i, j)
        }
        return (tags, stuck)
    }

    /// sportWeekLoad(sportDays): cardio, impact, lower and upper load; a session counts SPORT_SESSION_WEIGHT of a game.
    func sportWeekLoad(_ sportDays: [SportDay]) -> (cardio: Double, impact: Double, lower: Double, upper: Double) {
        var t = (cardio: 0.0, impact: 0.0, lower: 0.0, upper: 0.0)
        let SL = c("SPORT_LOAD")
        for sd in sportDays {
            let l = SL[sd.key]; guard l.truthy else { continue }
            let w = sd.kind == "game" ? 1 : cn("SPORT_SESSION_WEIGHT")
            t.cardio += l["cardio"].number * w
            t.impact += l["impact"].number * w
            t.lower += l["lower"].number * w
            t.upper += l["upper"].number * w
        }
        return t
    }
}
