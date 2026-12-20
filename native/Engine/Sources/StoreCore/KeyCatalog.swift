/* Every key the old app stores, by family, with what the Swift app does with it.
   The source is docs/swift/STORAGE.md; a test reads that file and checks every key family it
   names lands in a family here, and that every family here is one it names.

   Dispositions:
     migrate    data or a setting: imported, read by the Swift app
     todayOnly  day-scoped working state: imported as is; the Swift app only reads today's
     rebuild    a cache the Swift app can work out again: imported as is so a round trip keeps it
     carry      a flag or a value the Swift app may not use yet: imported as is
     map        a device UI preference with a native counterpart: imported as is, read into the
                Swift app's own preference by the screens step
     drop       not imported (sync and backup bookkeeping, diagnostics, runtime state, the login)
     skip       legacy keys the old app itself removes on sight: not imported
   Every key that is not drop or skip goes back out on export, so a round trip loses nothing. */

public enum Disposition: String, CaseIterable, Sendable {
    case migrate, todayOnly, rebuild, carry, map, drop, skip
    /// True when the importer keeps the key.
    public var imported: Bool { self != .drop && self != .skip }
}

public enum KeyGroup: String, Sendable { case data, settings, cache, flag, backup, device, sync, legacy, unknown }

public struct KeyFamily: Hashable, Sendable {
    public enum Match: Hashable, Sendable { case exact(String), prefix(String) }
    /// Short id, used as the record's kind in the store ("entry", "training", "settings", …).
    public let id: String
    /// The pattern as STORAGE.md writes it.
    public let pattern: String
    public let match: Match
    public let group: KeyGroup
    public let disposition: Disposition
}

/// A key, taken apart: its family and, where the family has them, its date and the rest.
public struct KeyInfo: Hashable, Sendable {
    public let key: String
    public let family: KeyFamily
    /// The YYYY-MM-DD in the key, if it has one (entry:<date>, training:<date>:<id>, …).
    public let date: String?
    /// What follows the family prefix and the date: the session id of training:<date>:<id>, the
    /// slot of weekplan:<date>:<am|pm>, the id of injury:<id>, the lift of nextkg:<exercise>.
    public let rest: String?
}

public enum KeyCatalog {
    /// The account login (access and refresh tokens). Never read, never imported, never written.
    public static let loginKey = "sync:cloud:session"

    static func f(_ id: String, _ pattern: String, _ m: KeyFamily.Match, _ g: KeyGroup, _ d: Disposition) -> KeyFamily {
        KeyFamily(id: id, pattern: pattern, match: m, group: g, disposition: d)
    }
    static func data(_ id: String, _ pattern: String, _ d: Disposition = .migrate) -> KeyFamily {
        f(id, pattern, .prefix(String(pattern.prefix { $0 != "<" })), .data, d)
    }
    static func setting(_ name: String, _ d: Disposition = .migrate) -> KeyFamily {
        f("settings", "settings:" + name, .exact("settings:" + name), .settings, d)
    }
    static func device(_ key: String, _ d: Disposition) -> KeyFamily {
        let isPrefix = key.hasSuffix("*") || key.hasSuffix(">")
        let stem = isPrefix ? String(key.prefix { $0 != "<" && $0 != "*" }) : key
        return f("device", key, isPrefix ? .prefix(stem) : .exact(key), .device, d)
    }

    public static let families: [KeyFamily] = [
        // 1. Data kinds
        data("entry", "entry:<date>"),
        data("training", "training:<date>:<id>"),
        data("weekplan", "weekplan:<date>:<am|pm>"),
        data("weekmeta", "weekmeta:<monday>"),
        data("bodymetrics", "bodymetrics:<date>"),
        data("goals", "goals:<date>"),
        data("injury", "injury:<id>"),
        data("fuel", "fuel:<date>"),
        data("mind", "mind:<date>"),
        data("practice", "practice:<date>"),
        data("condresult", "condresult:<date>:<key>"),
        data("rec", "rec:<date>:<id>"),
        data("autoAdjust", "autoAdjust:<date>"),
        data("autoAdjustDeload", "autoAdjust:deload:<blockStart>"),
        data("todayAdjustment", "todayAdjustment:<date>", .todayOnly),
        data("exFlags", "exFlags:<date>", .todayOnly),
        data("mobilityPin", "mobilityPin:<date>"),
        data("dayoff", "dayoff:<date>"),
        data("prepDone", "prepDone:<date>:<warmup|cooldown>"),
        data("warmupLog", "warmupLog:<date>"),
        data("postMobilityLog", "postMobilityLog:<date>"),
        data("stretchLedger", "stretchLedger:<date>"),
        data("mobilityAssessHist", "mobilityAssessHist:<date>"),
        data("ktwHist", "ktwHist:<date>"),
        data("nextkg", "nextkg:<exercise name, lowercased>"),
        f("emphasis", "emphasis:history", .exact("emphasis:history"), .data, .migrate),
        data("chargeWoke", "chargeWoke:<date>", .todayOnly),
        data("morningAsked", "morningAsked:<date>", .todayOnly),
        data("logdraft", "logdraft:<date>:<slot>", .todayOnly),
        data("logging", "logging:<date>", .todayOnly),

        // 2a. Settings the person chooses
        setting("trainingSetup"), setting("goalProfile"), setting("strengthStandardSex"), setting("birthYear"),
        setting("runStartingPoint"), setting("sports"), setting("blockTypeOverride"), setting("priorityMuscles"),
        setting("rotationWeeks"), setting("pinnedExercises"), setting("weekLoadUnit"), setting("kneeToWall"),
        setting("mobilityAssessment"), setting("fuelTarget"), setting("fuelFavs"), setting("bodyGoal"),
        setting("bedtimeReminder"),
        f("settings", "practice:settings", .exact("practice:settings"), .settings, .migrate),
        setting("units"), setting("haptics"), setting("smartRest"), setting("healthWrite"),
        setting("workoutReminders"), setting("appleHealthSync"), setting("nativeHealth"),
        setting("weekRecap", .carry),            // read, never written: a dead switch
        // 2b. Learned or bookkeeping
        setting("blockConfig"), setting("runProgressionStart"), setting("returnReason"), setting("localDeloads"),
        setting("earlyDeloads"), setting("weightPhase"), setting("benchmarkPlanned"), setting("exerciseSwaps"),
        setting("swapsShown"), setting("bodyGoalCheck"),
        setting("hrvSource", .rebuild), setting("sleepNeed", .rebuild),
        setting("disclaimer", .carry),
        setting("lastExport", .drop), setting("updateValidator", .drop), setting("tzByDate"),    // readiness reads it for jet lag
        setting("nativeHealthLastSync", .drop), setting("nativeHealthAuth", .drop),
        setting("healthWriteDenied", .drop), setting("healthWeightSeen", .drop),
        // Any other settings: key, kept so nothing is lost.
        f("settings", "settings:*", .prefix("settings:"), .settings, .carry),

        // 3. Caches
        data("plannedSession", "planned_session:<date>", .rebuild).regroup(.cache),
        data("sessionSummary", "sessionSummary:<date>", .rebuild).regroup(.cache),
        data("planSummary", "planSummary:<monday>", .rebuild).regroup(.cache),
        data("scoreLog", "scoreLog:<date>", .drop).regroup(.cache),
        f("healthVO2", "health:vo2", .exact("health:vo2"), .cache, .rebuild),
        // One-shot flags
        data("celebrated", "celebrated:<key>", .carry).regroup(.flag),
        data("celebrateState", "celebrate-state:<id>", .carry).regroup(.flag),
        data("weekreviewSeen", "weekreview:seen:<monday>", .carry).regroup(.flag),
        data("planTypes", "plan:<date>", .drop).regroup(.flag),     // dead: written, never read
        // Backup and dev
        data("snapshot", "snapshot:<ms>", .drop).regroup(.backup),
        f("testdata", "testdata:seeded", .exact("testdata:seeded"), .backup, .drop),

        // Device UI prefs: five map to the Swift app, two are carried, the rest are dropped
        device("studio:mode", .map), device("studio:tabcolour", .map), device("studio:contours", .map),
        device("appearance:textScale", .map), device("appearance:highContrast", .map),
        device("masthead", .carry), device("df_plates", .carry),
        device("drills:<list>", .todayOnly),     // today's ticks, which feed warmupLog/postMobilityLog
        device("studio:*", .drop), device("eyes:*", .drop),
        device("ground", .drop), device("cardStack:open", .drop), device("collapsed:<section>", .drop),
        device("flow:auto", .drop), device("dev", .drop), device("df_sess0", .drop), device("mind:run", .drop),
        device("shell2:off", .drop), device("purge:last", .drop), device("firstLightSeen", .drop),
        device("installKey", .drop),

        // Sync and cloud backup
        f("sync", "sync:*", .prefix("sync:"), .sync, .drop),
        f("login", loginKey, .exact(loginKey), .sync, .drop),
        f("sync", "bk:*", .prefix("bk:"), .sync, .drop),
        // sessionStorage (never in localStorage, listed so a stray copy is known)
        f("session", "dogfood:autoUpdatedTo", .exact("dogfood:autoUpdatedTo"), .sync, .drop),
        f("session", "import:result", .exact("import:result"), .sync, .drop),
        f("session", "bk:reloaded", .exact("bk:reloaded"), .sync, .drop),

        // Legacy, removed on sight by the old app
        f("legacy", "collapsed:warmup", .exact("collapsed:warmup"), .legacy, .skip),
        f("legacy", "collapsed:cooldown", .exact("collapsed:cooldown"), .legacy, .skip),
        f("legacy", "collapsed:epoch", .exact("collapsed:epoch"), .legacy, .skip),
        f("legacy", "entry:", .exact("entry:"), .legacy, .skip),
    ]

    /// A key in none of the families above: kept and carried, so nothing is lost, and named in
    /// the import report.
    public static let unknown = KeyFamily(id: "unknown", pattern: "*", match: .prefix(""), group: .unknown, disposition: .carry)

    private static let exact: [String: KeyFamily] = {
        var m: [String: KeyFamily] = [:]
        for fam in families { if case .exact(let k) = fam.match { m[k] = fam } }
        return m
    }()
    private static let prefixes: [(String, KeyFamily)] = families.compactMap { fam -> (String, KeyFamily)? in
        if case .prefix(let p) = fam.match { return (p, fam) }
        return nil
    }.sorted { $0.0.count > $1.0.count }

    /// The family a key belongs to: an exact name first, then the longest matching prefix.
    public static func family(of key: String) -> KeyFamily {
        if let e = exact[key] { return e }
        for (p, fam) in prefixes where key.hasPrefix(p) { return fam }
        return unknown
    }

    public static func info(_ key: String) -> KeyInfo {
        let fam = family(of: key)
        guard fam.group != .settings, case .prefix(let p) = fam.match, !p.isEmpty else {
            return KeyInfo(key: key, family: fam, date: nil, rest: nil)
        }
        let tail = Substring(key.dropFirst(p.count))
        if isDate(tail.prefix(10)) {
            let after = tail.dropFirst(10)
            let rest = after.hasPrefix(":") ? String(after.dropFirst()) : (after.isEmpty ? nil : String(after))
            return KeyInfo(key: key, family: fam, date: String(tail.prefix(10)), rest: rest)
        }
        return KeyInfo(key: key, family: fam, date: nil, rest: tail.isEmpty ? nil : String(tail))
    }

    /// A real calendar date written YYYY-MM-DD: month 1-12, a day the month has.
    public static func isRealDate<S: StringProtocol>(_ s: S) -> Bool {
        guard isDate(s) else { return false }
        let u = Array(s.utf8).map { Int($0) - 48 }
        let y = u[0] * 1000 + u[1] * 100 + u[2] * 10 + u[3], m = u[5] * 10 + u[6], d = u[8] * 10 + u[9]
        guard (1...12).contains(m), d >= 1 else { return false }
        let leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
        let len = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]
        return d <= len
    }
    /// A key of a dated family (entry:<date>, training:<date>:<id>, …) whose date is missing or
    /// not a real date ("entry:today", "weekplan:2026-06-18T00:00:00Z:am", "fuel:2026-02-30").
    public static func hasBadDate(_ key: String) -> Bool {
        let fam = family(of: key)
        guard fam.pattern.contains("<date>") else { return false }
        guard let d = info(key).date, isRealDate(d) else { return true }
        // Something other than ":<rest>" straight after the date ("2026-06-18T00:00:00Z:am").
        let i = info(key)
        if let rest = i.rest, !key.hasSuffix(d + ":" + rest) { return true }
        return false
    }

    /// YYYY-MM-DD.
    public static func isDate<S: StringProtocol>(_ s: S) -> Bool {
        let u = Array(s.utf8)
        guard u.count == 10, u[4] == 45, u[7] == 45 else { return false }
        return u.enumerated().allSatisfy { i, b in i == 4 || i == 7 || (b >= 48 && b <= 57) }
    }
}

extension KeyFamily {
    func regroup(_ g: KeyGroup) -> KeyFamily { KeyFamily(id: id, pattern: pattern, match: match, group: g, disposition: disposition) }
}
