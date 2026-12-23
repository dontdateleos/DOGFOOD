import Foundation
import Engine
import StoreCore

/* The content the Engine draws from: spec/libraries.json, bundled with the app, read once.
   Parsed with key order kept, because the warm-up rotation and the name guess walk the
   library in its own order. */
public struct EngineContent {
    public let library: ExerciseLibrary
    public let libraryOrder: [String]
    public let guess: LibraryGuess
    public let warmup: Warmup.Content
    /// Ids of library exercises with longLengthBias (they credit stretch time in the week's ledger).
    public let longLengthBias: Set<String>
    /// COND_BY_KEY from spec/constants.json: each finisher and metcon's effort and recovery cost
    /// (what a logged result costs Charge). Empty without the constants.
    public let condItems: [String: Charge.CondItem]
    /// The planner's view of spec/constants.json ("constants") and spec/libraries.json
    /// ("libraries"), key order kept. Constants are .undef without the constants file.
    public let planConstants: Plan.V
    public let planLibraries: Plan.V
    /// More exercises for logging and looking up, and lift by lift how-to; the planner never reads it.
    public let catalog: ExerciseCatalog
    /// SR_COMPONENT_LABELS: what each part of the score is called (empty without the constants).
    public var componentLabels: [String: String] {
        var out: [String: String] = [:]
        for (k, v) in planConstants["SR_COMPONENT_LABELS"].entries { if let s = v.str { out[k] = s } }
        return out
    }

    public init(librariesJSON data: Data, constantsJSON: Data? = nil, exercisesJSON: Data? = nil) throws {
        catalog = exercisesJSON.map(ExerciseCatalog.init(json:)) ?? ExerciseCatalog()
        if let c = constantsJSON, let root = try? JSONParser.parse(bytes: Array(c)),
           let cond = root["constants"]?["COND_BY_KEY"]?.object {
            var items: [String: Charge.CondItem] = [:]
            for m in cond.members { if let it = RecordBag.decode(m.value, as: Charge.CondItem.self) { items[m.key] = it } }
            condItems = items
        } else { condItems = [:] }
        planConstants = (constantsJSON.flatMap { try? Plan.V.parse(data: $0) } ?? .undef)["constants"]
        planLibraries = (try Plan.V.parse(data: data))["libraries"]
        let root = try JSONParser.parse(bytes: Array(data))
        guard let libs = root["libraries"]?.object, let ex = libs["EXERCISE_LIBRARY"]?.object else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var byId: [String: LibraryExercise] = [:]
        for m in ex.members { if let e = RecordBag.decode(m.value, as: LibraryExercise.self) { byId[m.key] = e } }
        library = ExerciseLibrary(byId)
        libraryOrder = ex.keys
        guess = LibraryGuess(order: ex.keys, library: library)

        let suitable = ex.members.filter { $0.value["warmupSuitable"] == .bool(true) }
        let drills = suitable.compactMap { m -> Warmup.LibraryDrill? in
            guard let o = m.value.object, let name = o.string("name") else { return nil }
            return .init(name: name, area: o.string("area"), secondaryArea: o.string("secondaryArea"))
        }
        longLengthBias = Set(ex.members.filter { $0.value["longLengthBias"] == .bool(true) }.map(\.key))
        let unsuitable = Set(ex.members.filter { $0.value["stretchingSuitable"] == .bool(false) }.map(\.key))
        let warmLib = libs["WARMUP_LIBRARY"].flatMap { RecordBag.decode($0, as: [String: [String]].self) } ?? [:]
        let mobLib = libs["MOBILITY_LIBRARY"].flatMap { RecordBag.decode($0, as: [String: Warmup.MobilityEntry].self) } ?? [:]
        warmup = Warmup.Content(warmupLibrary: warmLib, mobilityLibrary: mobLib, libraryDrills: drills,
                                stretchingUnsuitable: unsuitable, library: library, guess: guess)
    }
}

/* "Today" for the screens: the calendar day, the moment, and the phone's zone. Screenshots
   pin all three (the app's debug launch arguments) so they match the web shots. */
public struct AppDay {
    public var today: String
    public var nowMs: Double
    public var timeZone: TimeZone
    public init(today: String, nowMs: Double, timeZone: TimeZone) { self.today = today; self.nowMs = nowMs; self.timeZone = timeZone }

    /// The day as the phone's calendar has it.
    public static func current(_ now: Date = Date(), timeZone: TimeZone = .current) -> AppDay {
        AppDay(today: dayString(now, timeZone), nowMs: (now.timeIntervalSince1970 * 1000).rounded(), timeZone: timeZone)
    }
    public static func dayString(_ d: Date, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    /// "07:00": the 24-hour clock.
    public func clock(_ ms: Double) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
    /// "Wednesday 17 Jun" — the header's date line (en-GB: September is "Sept").
    public var dateLine: String {
        guard let n = Day.number(today) else { return today }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let d = Date(timeIntervalSince1970: Double(n) * 86400)
        let c = cal.dateComponents([.weekday, .day, .month], from: d)
        let wd = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][c.weekday! - 1]
        let mo = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"][c.month! - 1]
        return "\(wd) \(c.day!) \(mo)"
    }
}
