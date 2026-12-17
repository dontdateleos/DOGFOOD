import Foundation

/* The tables and the text rules behind the warm-up and the cool-down: the run budgets, the
   ground moves, the injury filters, and the notation every drill row is written in. Values are
   the ones in spec/constants.json (a test checks each); the regular expressions are the app's
   own sources, so the test compares them character for character. The drill pools themselves
   (WARMUP_LIBRARY, MOBILITY_LIBRARY, the exercise library) are spec data, handed in. */
extension Warmup {
    // MARK: budgets

    public static let warmupTimeCap = 12.0          // WARMUP_TIME_CAP
    public static let warmupTimePerArea = 3.0       // WARMUP_TIME_PER_AREA
    public static let mobilityTimeCap = 15.0        // MOBILITY_TIME_CAP
    public static let mobilityTimePerArea = 7.0     // MOBILITY_TIME_PER_AREA
    public static let runWarmupBudget: [String: Double] = ["easy": 3, "recovery": 3, "long": 6, "tempo": 9, "fartlek": 9, "interval": 12, "hills": 12, "sprint": 12, "race": 12, "race_long": 3]
    public static let runCooldownBudget: [String: Double] = ["easy": 7, "recovery": 7, "long": 14, "tempo": 14, "fartlek": 14, "interval": 14, "hills": 14, "sprint": 14, "race": 14, "race_long": 7]
    public static let runDynamicCapS = 220.0        // RUN_DYNAMIC_CAP_S
    public static let raceLongMinKm = 15.0          // RACE_LONG_MIN_KM
    public static let loadRatioThreshArea = 1.2     // LOAD_RATIO_THRESH_AREA
    public static let loadRatioThreshRun = 1.3      // LOAD_RATIO_THRESH_RUN
    public static let drillTransitionS = 18.0       // DRILL_TRANSITION_S
    public static let drillListMax = 5              // DRILL_LIST_MAX
    public static let cooldownFocusAreas = 2        // COOLDOWN_FOCUS_AREAS
    public static let pnfCycleSeconds = 16.0        // PNF_CYCLE_SECONDS
    public static let mobilitySecondsPerRep = 4.0   // MOBILITY_SECONDS_PER_REP
    public static let mobilityWeeklyTargetSeconds = 600.0   // MOBILITY_WEEKLY_TARGET_SECONDS
    public static let mobilityWeeklyFloorSeconds = 300.0    // MOBILITY_WEEKLY_FLOOR_SECONDS
    public static let mobilityTargetByLevel: [String: Double] = ["1": 600, "2": 480, "3": 300, "maintenance": 150]
    public static let mobilityLevelToCategory: [String: String] = ["0": "access", "1": "access", "2": "control", "3": "load"]
    public static let mobilityScaleVersion = 2.0    // MOBILITY_SCALE_VERSION
    public static let mobilityDomains = ["ankles", "calves", "knees", "hips", "hamstrings", "adductors", "spine", "shoulders", "chest", "scapula", "wrists"]
    public static let mobilityDomainToArea: [String: String] = ["ankles": "ankles", "calves": "calves", "knees": "quads_knees", "hips": "hips", "hamstrings": "hamstrings", "adductors": "adductors", "spine": "thoracic", "shoulders": "shoulders", "chest": "chest", "scapula": "shoulders", "wrists": "forearms"]
    public static let mobilitySkillTargetAreas: [String: [String]] = ["pike": ["hamstrings"], "frontsplits": ["hamstrings", "hips"], "bridge": ["thoracic", "shoulders"], "middlesplit": ["adductors", "hips"], "pancake": ["adductors", "hips", "hamstrings"], "deepsquat": ["quads_knees", "ankles"], "overheadsquat": ["shoulders"]]
    public static let staticExcludedModalities = ["foamroll", "foam_roll", "dynamic"]
    public static let romLoadedCategories = ["load", "eccentric", "loaded"]
    public static let rampUpSets: [String: [[Double]]] = ["light": [[0.5, 8], [0.75, 4]], "middle": [[0.4, 8], [0.6, 5], [0.8, 3]], "heavy": [[0.4, 5], [0.6, 3], [0.8, 2], [0.9, 1]]]
    public static let planTypeAreas: [String: [String]] = ["squat_legs": ["hips", "ankles", "quads_knees"], "hinge": ["hamstrings", "lower_back", "hips"], "upper_push": ["shoulders", "thoracic"], "upper_pull": ["thoracic", "shoulders"], "running": ["ankles", "calves", "hips"], "full_body": ["full_body", "hips", "thoracic"]]
    public static let runRaiseByType: [String: String] = [
        "easy": "Walk, then run the first kilometre slower than target pace — that is the warm-up",
        "recovery": "Walk, then run the first kilometre slower than target pace — that is the warm-up",
        "long": "Easy jog to open up, starting slower than feels necessary — 5-10 min",
        "tempo": "Easy jog, last 2 minutes lifting toward steady — 10-15 min",
        "interval": "Easy jog — 10-15 min",
        "fartlek": "Easy jog — 10 min",
        "hills": "Easy jog to the hill, then one relaxed uphill at half effort — 10-15 min",
        "sprint": "Easy jog. Never sprint cold — 15 min",
        "race": "Easy jog, finishing 25-30 min before the start — 10-15 min",
        "race_long": "Easy jog to loosen off, finishing 15-20 min before the start — 5-10 min. The opening kilometres are the rest of the warm-up",
    ]
    // Locals inside generateWarmup / computeWarmupAreas / primeForOpener (not in constants.json).
    static let runWarmupAreas = ["ankles", "calves", "hips", "hamstrings", "quads_knees"]
    static let qualityRuns = ["tempo", "interval", "fartlek", "hills", "sprint", "race"]
    static let staticPrepMaxScore = 2.0
    static let staticPrepCapSeconds = 60.0
    static let loadedPowerImplements = ["barbell", "trap_bar", "dumbbell", "kettlebell", "machine", "cable", "sandbag"]
    static let stridesPrime = "Strides — 4-6 × 80-100m at roughly 5K to mile pace, walking back between. Start the session within 2 minutes of the last one — 4-5 min"

    // MARK: injuries

    /// INJURY_PART_AREA: first match wins, tested on the lowercased part.
    public static let injuryPartArea: [(pattern: String, area: String)] = [
        ("calf|calves|achilles|soleus|gastroc|shin", "calves"),
        ("ankle|foot|feet|plantar|heel|arch|toe", "ankles"),
        ("hamstring", "hamstrings"),
        ("knee|patell|quad|it band|itb|iliotibial|menisc|acl|mcl", "quads_knees"),
        ("hip|groin|adductor|glute|piriformis", "hips"),
        ("shoulder|rotator|delt", "shoulders"),
        ("neck|thoracic|upper back", "thoracic"),
        ("lower back|back|lumbar|spine|sacro|\\bsi\\b", "lower_back"),
        ("elbow|wrist|forearm", "forearms"),
    ]
    public static let warmupInjuryExcludeRE = "pogo|hop|jump|bound|plyo|skip|eccentric|heel drop|single-leg calf|nordic|sprint"
    public static let warmupInjuryGentleRE = "circle|cars\\b|rock|hold|wall-sit|isometric|cat-cow|dorsiflexion|plantarflexion|alphabet|slide|swing|bridge|bird dog|dead bug|pull-apart|external rotation|terminal knee|raise, bodyweight|distraction|balance"
    public static let warmupInjuryGentleFrom = 5.0
    public static let drillDoseTail = "((?:[\\u00d7x]\\s*)?\\d+(?:\\s*[-\\u2013]\\s*\\d+)?(?:\\s*[\\u00d7x]\\s*\\d+(?:\\s*[-\\u2013]\\s*\\d+)?)?\\s*(?:s|min|m)?(?:\\/(?:side|leg|arm))?(?:\\s*\\u00b7\\s*[^<\\u00b7]+)?)(\\s*(?:<\\/[a-z]+>\\s*)*)$"

    // MARK: ground work

    public struct GroundMove: Equatable {
        public var name: String, dose: String, tags: [String]
        public var area: String? = nil, positional: String? = nil, highOnly = false, kneeAlt: String? = nil
    }
    public static let groundMoves: [String: GroundMove] = [
        "wristPrep": .init(name: "Wrist prep: rocks, palm lifts, fist rolls", dose: "30-45s", tags: []),
        "rockBack": .init(name: "Quadruped rock-back", dose: "×8", tags: ["deepKnee"], area: "hips"),
        "hover": .init(name: "Quadruped hover, knees an inch up", dose: "2×15s", tags: ["hand"]),
        "hoverTaps": .init(name: "Hover with shoulder taps", dose: "×6/side", tags: ["hand"], positional: "hover"),
        "birdDog": .init(name: "Bird dog", dose: "×5/side", tags: []),
        "hollow": .init(name: "Hollow hold", dose: "15s", tags: ["supine"]),
        "hip9090": .init(name: "90/90 hip switch", dose: "×6/side", tags: [], area: "hips"),
        "bearCrawl": .init(name: "Bear crawl, forward then back", dose: "2×5m", tags: ["hand", "crawl"], positional: "hover"),
        "sideBear": .init(name: "Side bear crawl", dose: "2×4m/side", tags: ["hand", "crawl"], positional: "hover"),
        "crabReach": .init(name: "Crab bridge reach", dose: "×4/side", tags: ["hand", "shoulderEnd"], area: "shoulders"),
        "frogHop": .init(name: "Frog hop, soft landings", dose: "×4", tags: ["hand", "deepKnee", "jump"], positional: "squatPry", highOnly: true),
        "cossack": .init(name: "Cossack squat", dose: "×5/side", tags: ["deepKnee"], area: "adductors", kneeAlt: "Cossack squat, half depth, holding on"),
        "walkOut": .init(name: "Walk-out to plank", dose: "×5", tags: ["hand", "headDown"], area: "hamstrings"),
        "spiderman": .init(name: "Spiderman lunge with reach", dose: "×4/side", tags: [], area: "hips"),
        "squatPry": .init(name: "Deep squat hold, gentle pry", dose: "30s", tags: ["deepKnee"], area: "hips", kneeAlt: "Squat to a box, hold"),
        "scapPull": .init(name: "Scapular pulls on the bar", dose: "×8", tags: ["hang"], area: "shoulders"),
        "activeHang": .init(name: "Active hang", dose: "2×10s", tags: ["hang"], area: "shoulders"),
        "passiveHang": .init(name: "Passive hang, shoulders relaxed", dose: "30s", tags: ["hang"], area: "shoulders"),
        "squatRest": .init(name: "Resting deep squat", dose: "60s", tags: ["deepKnee"], area: "hips", kneeAlt: "Squat rest on a low box"),
        "rolls": .init(name: "Segmental rolls", dose: "×3/side", tags: []),
    ]
    public static let groundMenus: [String: (move: [String], prime: [String])] = [
        "squat": (["rockBack", "squatPry", "cossack"], ["hover"]),
        "hinge": (["walkOut", "rockBack"], ["bearCrawl", "hollow"]),
        "press": (["crabReach", "hip9090"], ["sideBear", "hoverTaps"]),
        "pull": (["crabReach", "hollow"], ["scapPull", "activeHang"]),
        "runEasy": (["spiderman", "walkOut", "cossack"], ["bearCrawl", "frogHop"]),
        "runQuality": (["spiderman"], []),
    ]

    // MARK: regular expressions, as JavaScript reads them

    struct Rx {
        let re: NSRegularExpression
        init(_ pattern: String, _ caseInsensitive: Bool = false) {
            re = try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
        }
        func test(_ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
        /// The first match's groups (nil where a group did not take part), like String.match without g.
        func match(_ s: String) -> [String?]? {
            let ns = s as NSString
            guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
            return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? nil : ns.substring(with: m.range(at: $0)) }
        }
        func matchAll(_ s: String) -> [String] {
            let ns = s as NSString
            return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
        }
        /// String.replace with a /g pattern (all) or without one (first only). `$1` templates.
        func replace(_ s: String, _ template: String, all: Bool = true) -> String {
            let ns = s as NSString, whole = NSRange(location: 0, length: ns.length)
            if all { return re.stringByReplacingMatches(in: s, range: whole, withTemplate: template) }
            guard let m = re.firstMatch(in: s, range: whole) else { return s }
            let rep = re.replacementString(for: m, in: s, offset: 0, template: template)
            return ns.replacingCharacters(in: m.range, with: rep)
        }
    }

    static let tagRx = Rx("<[^>]*>")
    static func stripTags(_ s: String) -> String { tagRx.replace(s, "") }

    // MARK: the notation

    static let digitRx = Rx("\\d")
    static let rollWords = Rx("foam roll|roller|lacrosse|smash|release|distraction|traction", true)
    static let holdWords = Rx("hold|wall-sit|rock|hang|plank", true)
    static let sideWords = Rx("side|leg|arm|swing|walk|circle|lunge|rotation|twist", true)
    /// withDefaultDose: a drill with no number gets one.
    static func withDefaultDose(_ name: String) -> String {
        if digitRx.test(name) { return name }
        if rollWords.test(name) { return "\(name), 30-45s" }
        if holdWords.test(name) { return "\(name), 20-30s" }
        if sideWords.test(name) { return "\(name), 8-10 each side" }
        return "\(name), x8-10"
    }
    static let sdComma = Rx(",\\s*"), sdEachSide = Rx("\\s*\\beach side\\b", true), sdX = Rx("\\bx(?=\\d)", true)
    /// shortDose: the dose inside a sentence.
    static func shortDose(_ name: String) -> String {
        sdX.replace(sdEachSide.replace(sdComma.replace(name, " "), "/side"), "×")
    }
    static let tRules: [(Rx, String)] = [
        (Rx(",\\s*(?=[\\d\\u00d7x])", true), " "),
        (Rx(",\\s*"), " · "),
        (Rx("\\s*\\b(?:each|per)\\s+side\\b", true), "/side"),
        (Rx("\\b(\\d+(?:\\s*[-\\u2013]\\s*\\d+)?)\\s*(?:seconds|second|secs|sec)\\b", true), "$1s"),
        (Rx("\\b(\\d+)\\s*sets?\\s*(?:x|of|\\u00d7)\\s*(\\d+(?:\\s*[-\\u2013]\\s*\\d+)?)", true), "$1×$2"),
        (Rx("\\b(\\d+(?:-\\d+)?)\\s*reps\\b", true), "×$1"),
        (Rx("\\b(\\d+(?:\\s*[-\\u2013]\\s*\\d+)?)\\s*cycles?\\b", true), "×$1"),
        (Rx("\\bx(?=\\d)", true), "×"),
        (Rx("\\s{2,}"), " "),
    ]
    /// tighten: the shorthand every row on Today is written in.
    static func tighten(_ text: String) -> String {
        tRules.reduce(text) { $1.0.replace($0, $1.1) }.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static let moveOrMobility = Rx("^(move|mobility)$", true), spaceColon = Rx("\\s+:"), twoSpaces = Rx("\\s{2,}")
    /// dropStageWord: the stage tag is beside the row, so the same word inside the name goes.
    static func dropStageWord(_ text: String, _ group: String?) -> String {
        let g = (group ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if g.isEmpty || moveOrMobility.test(g) { return text }
        let once = Rx("\\s*\\b" + NSRegularExpression.escapedPattern(for: g) + "\\b", true).replace(text, "", all: false)
        return twoSpaces.replace(spaceColon.replace(once, ":"), " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static let doseTailRx = Rx(drillDoseTail, true)

    static let ddsSides = Rx("\\/side|each side|each leg|each arm|each|both")
    static let ddsRules: [Rx] = [
        Rx("(\\d+)\\s*-\\s*(\\d+)\\s*s\\b"), Rx("(\\d+)\\s*s\\b"), Rx("(\\d+)\\s*-\\s*(\\d+)\\s*min"), Rx("(\\d+)\\s*min"),
        Rx("[\\u00d7x]\\s*(\\d+)\\s*-\\s*(\\d+)"), Rx("[\\u00d7x]\\s*(\\d+)"), Rx("(\\d+)\\s*-\\s*(\\d+)\\s*reps?"), Rx("(\\d+)\\s*reps?"), Rx("\\b(\\d+)\\b"),
    ]
    /// drillDoseSeconds: [low, high] seconds a printed dose is worth.
    static func drillDoseSeconds(_ text: String) -> (Double, Double) {
        let t = stripTags(text).lowercased()
        let sides: Double = ddsSides.test(t) ? 2 : 1
        func n(_ s: String?) -> Double { Double(s ?? "") ?? .nan }
        func reps(_ a: Double, _ b: Double?) -> (Double, Double) { (a * 3 * sides, (b.map { $0 != 0 && !$0.isNaN ? $0 : a } ?? a) * 4 * sides) }
        for (i, rx) in ddsRules.enumerated() {
            guard let m = rx.match(t) else { continue }
            switch i {
            case 0: return (n(m[1]) * sides, n(m[2]) * sides)
            case 1: return (n(m[1]) * sides, n(m[1]) * sides)
            case 2: return (n(m[1]) * 60 * sides, n(m[2]) * 60 * sides)
            case 3: return (n(m[1]) * 60 * sides, n(m[1]) * 60 * sides)
            case 4, 6: return reps(n(m[1]), n(m[2]))
            default: return reps(n(m[1]), nil)
            }
        }
        return (30, 45)
    }
    /// drillMinutes: the printed doses plus a transition each, at least a minute.
    static func drillMinutes(_ items: [String]) -> Double {
        let secs = items.reduce(0.0) { $0 + drillDoseSeconds($1).1 + drillTransitionS }
        return Swift.max(1, JS.round(secs / 60))
    }
}
