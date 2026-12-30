/* Typed views over the stored records.

   A view wraps the record's JSON object and reads and writes fields through it, so nothing the
   view does not know about is ever lost: unknown fields keep their place, a field set to the
   value it already has keeps its text, and a new field goes at the end. Reads are lenient (see
   Lenient.swift). Each view lists every field STORAGE.md documents for its kind with the type
   it should read as; `issues()` names any documented field present with a value that does not
   read as its type, which the tests require to be none for every record in the sample. */

public protocol RecordView {
    var json: JSONObject { get set }
    init(json: JSONObject)
    /// Every documented field and the type it reads as.
    static var fields: [String: FieldType] { get }
    /// Issues in nested records (exercises, meals, …), with their path.
    func nestedIssues() -> [String]
}

extension RecordView {
    /// nil unless the value is an object.
    public init?(_ value: JSONValue) {
        guard let o = value.object else { return nil }
        self.init(json: o)
    }
    public var value: JSONValue { .object(json) }
    /// Fields present that the view does not know about (kept as they are).
    public var unknownFields: [String] { json.keys.filter { Self.fields[$0] == nil } }
    /// Documented fields present whose value does not read as their type, nested ones included.
    public func issues() -> [String] {
        json.members.compactMap { m in
            guard let t = Self.fields[m.key], !m.value.fits(t) else { return nil }
            return "\(m.key): \(m.value)"
        } + nestedIssues()
    }
    public func nestedIssues() -> [String] { [] }

    /// The issues of each object in an array field, as views of type V.
    func issues<V: RecordView>(in field: String, as: V.Type) -> [String] {
        (json[field]?.array ?? []).enumerated().flatMap { i, v in
            (v.object.map { V(json: $0).issues() } ?? []).map { "\(field)[\(i)].\($0)" }
        }
    }
    func issues<V: RecordView>(inObject field: String, as: V.Type) -> [String] {
        (json[field]?.object.map { V(json: $0).issues() } ?? []).map { "\(field).\($0)" }
    }
}

private let n = FieldType.number, s = FieldType.string, b = FieldType.bool, o = FieldType.object
private let objs = FieldType.arrayOf(.object), strs = FieldType.arrayOf(.string), nums = FieldType.arrayOf(.number)

// MARK: - entry:<date>

public struct EntryView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "date": s, "durationHrs": n, "sleepEst": n, "wakeClock": s, "bedClock": s,
        "sleepScoreOura": n, "sleepScoreGarmin": n, "wakeTimeOura": n, "wakeTimeGarmin": n, "awakeMin": n,
        "hrvGarmin": n, "hrvOura": n, "hrvApple": n, "hrvBaseline": n, "restingHR": n, "sleepingHR": n,
        "hrvStatus": s, "trainingStatus": s, "loadRatio": n, "readinessOura": n, "bodyBattery": n,
        "alcohol": n, "unwell": n, "tagStress": n, "tagTravel": n, "tagCaffeine": n,
        "respiratoryRate": n, "temperatureDeviation": n, "wristTempC": n, "spo2": n, "hrNadirFrac": n,
        "steps": n, "activeCalories": n, "mindfulMin": n, "sleepSource": s, "appleSleepStages": o,
        "appleRuns": objs, "appleWorkouts": .array, "appleHealthUnmatched": objs, "disagreements": objs, "algoVersion": s, "fromHealth": o,
    ]
    public var date: String? { get { json.string("date") } set { json.setString("date", newValue) } }
    public var durationHrs: Double? { get { json.number("durationHrs") } set { json.setNumber("durationHrs", newValue) } }
    public var wakeClock: String? { get { json.string("wakeClock") } set { json.setString("wakeClock", newValue) } }
    public var hrvOura: Double? { get { json.number("hrvOura") } set { json.setNumber("hrvOura", newValue) } }
    public var hrvGarmin: Double? { get { json.number("hrvGarmin") } set { json.setNumber("hrvGarmin", newValue) } }
    public var hrvApple: Double? { get { json.number("hrvApple") } set { json.setNumber("hrvApple", newValue) } }
    public var restingHR: Double? { get { json.number("restingHR") } set { json.setNumber("restingHR", newValue) } }
    public var alcohol: Int? { get { json.int("alcohol") } set { json.setNumber("alcohol", newValue.map(Double.init)) } }
    public var unwell: Bool? { get { json.bool("unwell") } set { json.setBool("unwell", newValue) } }
    public var steps: Double? { get { json.number("steps") } set { json.setNumber("steps", newValue) } }
}

// MARK: - training:<date>:<id>

public struct TrainingView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "date": s, "slot": s, "type": s, "timestamp": n, "notes": s, "source": s,
        "morningScore": n, "workoutTag": s, "focus": s, "deload": b, "durationMin": n, "startedAt": n,
        "totalVolume": n, "exercises": objs,
        "runType": s, "distanceKm": n, "pace": s, "avgHR": n, "walkRun": b, "plan": s, "planReps": o,
        "healthStart": s, "healthSource": s, "stretches": objs, "totalHoldSeconds": n,
    ]
    public func nestedIssues() -> [String] { issues(in: "exercises", as: LoggedExerciseView.self) + issues(in: "stretches", as: LoggedStretchView.self) }

    public var date: String? { get { json.string("date") } set { json.setString("date", newValue) } }
    /// Old rows have no slot: they are morning sessions.
    public var slot: String { get { json.string("slot") ?? "am" } set { json.setString("slot", newValue) } }
    public var type: String? { get { json.string("type") } set { json.setString("type", newValue) } }
    public var timestamp: Double? { get { json.number("timestamp") } set { json.setNumber("timestamp", newValue) } }
    public var notes: String? { get { json.string("notes") } set { json.setString("notes", newValue) } }
    public var durationMin: Double? { get { json.number("durationMin") } set { json.setNumber("durationMin", newValue) } }
    public var distanceKm: Double? { get { json.number("distanceKm") } set { json.setNumber("distanceKm", newValue) } }
    public var totalVolume: Double? { get { json.number("totalVolume") } set { json.setNumber("totalVolume", newValue) } }
    public var exercises: [LoggedExerciseView] {
        get { json.objects("exercises")?.map(LoggedExerciseView.init(json:)) ?? [] }
        set { json["exercises"] = .array(newValue.map(\.value)) }
    }
}

public struct LoggedExerciseView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "name": s, "exerciseId": s, "sets": n, "reps": n, "repsPerSet": nums, "weightPerSet": nums, "weight": n,
        "area": s, "secondaryArea": s, "movement": s, "volume": n, "primaryVolume": n, "secondaryVolume": n,
        "effort": o, "toFailure": b, "wasReintroSet": b, "setTypes": s, "repsPrefilled": b, "weightTyped": b,
        "result": n, "resultUnit": s,
    ]
    public var name: String? { get { json.string("name") } set { json.setString("name", newValue) } }
    public var sets: Double? { get { json.number("sets") } set { json.setNumber("sets", newValue) } }
    public var reps: Double? { get { json.number("reps") } set { json.setNumber("reps", newValue) } }
    public var weight: Double? { get { json.number("weight") } set { json.setNumber("weight", newValue) } }
    public var repsPerSet: [Double]? { json.numbers("repsPerSet") }
}

public struct LoggedStretchView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "name": s, "sets": n, "holdSeconds": n, "area": s, "skill": s, "levelIndex": n, "isReadinessTest": b,
        "reps": n, "perSide": b, "passed": b,
    ]
}

// MARK: - weekplan:<date>:<am|pm>

public struct WeekPlanView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["type": s, "details": o]
    public func nestedIssues() -> [String] {
        switch type {
        case "strength": return issues(inObject: "details", as: StrengthPlanView.self)
        case "run": return issues(inObject: "details", as: RunPlanView.self)
        case "mobility": return issues(inObject: "details", as: MobilityPlanView.self)
        default: return []
        }
    }
    public var type: String? { get { json.string("type") } set { json.setString("type", newValue) } }
    public var details: JSONObject { get { json.object("details") ?? JSONObject() } set { json["details"] = .object(newValue) } }
}

public struct StrengthPlanView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "exercises": objs, "workoutTag": s, "plannedFocus": s, "blockType": s, "deloadApplied": b,
        "supersetPairs": .any, "dropSetCount": n, "densityMultiplier": n, "finisher": .any, "metcon": o, "notes": s,
        "cooldown": .any, "cooldownNote": s,
    ]
    public func nestedIssues() -> [String] { issues(in: "exercises", as: PlannedExerciseView.self) }
    public var exercises: [PlannedExerciseView] {
        get { json.objects("exercises")?.map(PlannedExerciseView.init(json:)) ?? [] }
        set { json["exercises"] = .array(newValue.map(\.value)) }
    }
}

public struct PlannedExerciseView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "name": s, "area": s, "secondaryArea": s, "movement": s, "exerciseId": s, "sets": n, "repLow": n, "repHigh": n,
        "isMainLift": b, "goalNamed": b, "plannedPattern": .any, "isPowerLead": b, "isSkillWork": b, "injuryFlagged": b,
        "injuryLighter": .any, "skippedForInjury": b, "supersetGroup": .any, "dropSet": b, "tempo": .any, "timedHold": b,
        "holdSeconds": n, "perSide": b, "dose": .any, "isConditioning": b, "swappedFrom": s,
    ]
    public var name: String? { get { json.string("name") } set { json.setString("name", newValue) } }
    public var sets: Double? { get { json.number("sets") } set { json.setNumber("sets", newValue) } }
    public var repLow: Double? { get { json.number("repLow") } set { json.setNumber("repLow", newValue) } }
    public var repHigh: Double? { get { json.number("repHigh") } set { json.setNumber("repHigh", newValue) } }
}

public struct RunPlanView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "runType": s, "distanceKm": n, "targetPace": n, "warmup": s, "notes": s, "weekKm": n, "strides": o, "reps": o,
        "estMin": n, "race": b, "walkRun": b, "runLevel": n, "runLevelLabel": s, "runIntervalSec": n,
        "walkIntervalSec": n, "intervalReps": n, "durationMin": n, "sessionBody": .any,
    ]
    public var runType: String? { get { json.string("runType") } set { json.setString("runType", newValue) } }
    public var distanceKm: Double? { get { json.number("distanceKm") } set { json.setNumber("distanceKm", newValue) } }
    public var targetPace: Double? { get { json.number("targetPace") } set { json.setNumber("targetPace", newValue) } }
}

public struct MobilityPlanView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["stretches": objs, "notes": s, "sport": s, "kind": s, "title": s]
    public func nestedIssues() -> [String] { issues(in: "stretches", as: PlannedStretchView.self) }
}

public struct PlannedStretchView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "name": s, "area": s, "category": s, "domain": s, "reason": s, "sets": n, "holdSeconds": n, "reps": n,
        "perSide": b, "prescriptionType": s, "skill": s, "skillLabel": s, "levelIndex": n, "levelCount": n,
        "isReadinessTest": b, "evidence": .any,
    ]
}

// MARK: - weekmeta:<monday>, bodymetrics:<date>

public struct WeekMetaView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["deload": b, "manual": b, "auto": b, "pulled": b, "validatorNotes": objs]
    public var deload: Bool { get { json.bool("deload") ?? false } set { json.setBool("deload", newValue) } }
}

public struct BodyMetricsView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["date": s, "height": n, "weight": n, "bodyFat": n, "source": s]
    public var weight: Double? { get { json.number("weight") } set { json.setNumber("weight", newValue) } }
    public var bodyFat: Double? { get { json.number("bodyFat") } set { json.setNumber("bodyFat", newValue) } }
    public var height: Double? { get { json.number("height") } set { json.setNumber("height", newValue) } }
    public var source: String? { get { json.string("source") } set { json.setString("source", newValue) } }
}

// MARK: - goals:<date>

public struct GoalsView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["date": s, "list": objs, "skillGoals": objs]
    public func nestedIssues() -> [String] { issues(in: "list", as: GoalView.self) + issues(in: "skillGoals", as: SkillGoalView.self) }
    /// Missing when the auto mobility-skill path rewrote the record: the key's date is the one to use.
    public var date: String? { get { json.string("date") } set { json.setString("date", newValue) } }
    public var list: [GoalView] {
        get { json.objects("list")?.map(GoalView.init(json:)) ?? [] }
        set { json["list"] = .array(newValue.map(\.value)) }
    }
}

public struct GoalView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "type": s, "role": s, "detail": s, "targetExercise": s, "targetWeight": n, "targetDistance": n, "targetTime": n,
        "targetDate": s, "isMaintenance": b, "autoBenchmarked": b, "timeline": .array, "timelineUnit": s,
    ]
    public var type: String? { get { json.string("type") } set { json.setString("type", newValue) } }
    public var targetWeight: Double? { get { json.number("targetWeight") } set { json.setNumber("targetWeight", newValue) } }
}

public struct SkillGoalView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "category": s, "skill": s, "levelIndex": n, "isMaintenance": b, "autoGenerated": b, "advancedOn": s,
    ]
}

// MARK: - injury:<id>

public struct InjuryView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "id": s, "part": s, "type": s, "date": s, "initialSeverity": n, "onsetSeverity": n, "prevSeverity": n,
        "movement": s, "irritability": s, "halfLife": n, "notes": s, "resolved": b, "resolvedOn": s, "decayFrom": s,
        "confirmedOn": s, "checkins": objs, "redFlags": strs,
    ]
    public var part: String? { get { json.string("part") } set { json.setString("part", newValue) } }
    public var resolved: Bool { get { json.bool("resolved") ?? false } set { json.setBool("resolved", newValue) } }
    public var initialSeverity: Double? { get { json.number("initialSeverity") } set { json.setNumber("initialSeverity", newValue) } }
}

// MARK: - fuel:<date>, condresult:<date>:<key>

public struct FuelView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["meals": objs, "water": n, "health": o]
    public func nestedIssues() -> [String] { issues(in: "meals", as: MealView.self) }
    public var water: Double? { get { json.number("water") } set { json.setNumber("water", newValue) } }
    public var meals: [MealView] {
        get { json.objects("meals")?.map(MealView.init(json:)) ?? [] }
        set { json["meals"] = .array(newValue.map(\.value)) }
    }
}

public struct MealView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["n": s, "cal": n, "p": n, "c": n, "f": n, "t": n]
    public var name: String? { get { json.string("n") } set { json.setString("n", newValue) } }
    public var calories: Double? { get { json.number("cal") } set { json.setNumber("cal", newValue) } }
}

public struct CondResultView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = ["date": s, "key": s, "kind": s, "bm": b, "score": s, "rpe": n, "at": n]
    public var score: String? { get { json.string("score") } set { json.setString("score", newValue) } }
    public var rpe: Double? { get { json.number("rpe") } set { json.setNumber("rpe", newValue) } }
}

// MARK: - settings

/// One settings key. Most hold JSON; a few hold a bare string (`balanced`, `off`, an ISO date),
/// which the export file tags {"__raw": …}.
public struct SettingView {
    public enum Shape: Equatable, Sendable {
        /// A bare string (or one JSON.parse happens to read as a number, like `1990`).
        case bare
        /// `off`/`on`/`1`/`0`, or absent.
        case toggle
        case json(FieldType)
    }
    public let key: String
    public var value: JSONValue
    public init(key: String, value: JSONValue) { self.key = key; self.value = value }

    public static let shapes: [String: Shape] = [
        "settings:trainingSetup": .json(o), "settings:goalProfile": .bare, "settings:strengthStandardSex": .bare,
        "settings:birthYear": .bare, "settings:runStartingPoint": .json(o), "settings:sports": .json(o),
        "settings:blockTypeOverride": .json(o), "settings:priorityMuscles": .json(strs), "settings:rotationWeeks": .json(n),
        "settings:pinnedExercises": .json(strs), "settings:weekLoadUnit": .json(o), "settings:kneeToWall": .json(o),
        "settings:mobilityAssessment": .json(o), "settings:fuelTarget": .json(o), "settings:fuelFavs": .json(objs),
        "settings:bodyGoal": .json(o), "settings:bedtimeReminder": .json(o), "practice:settings": .json(o),
        "settings:units": .json(o), "settings:flow": .json(o), "settings:ease": .json(o), "settings:nogym": .json(o), "settings:coachPlan": .json(o), "settings:haptics": .toggle, "settings:smartRest": .toggle,
        "settings:healthWrite": .toggle, "settings:workoutReminders": .toggle, "settings:appleHealthSync": .toggle,
        "settings:nativeHealth": .toggle, "settings:weekRecap": .toggle,
        "settings:blockConfig": .json(o), "settings:runProgressionStart": .json(o), "settings:returnReason": .json(o),
        "settings:localDeloads": .json(o), "settings:earlyDeloads": .json(o), "settings:weightPhase": .json(o),
        "settings:benchmarkPlanned": .json(o), "settings:exerciseSwaps": .json(o), "settings:swapsShown": .json(o),
        "settings:hrvSource": .json(o), "settings:sleepNeed": .json(o), "settings:bodyGoalCheck": .json(o),
        "settings:lastExport": .json(o), "settings:updateValidator": .json(o), "settings:disclaimer": .toggle,
        "settings:tzByDate": .json(o), "settings:nativeHealthLastSync": .bare, "settings:nativeHealthAuth": .bare,
        "settings:healthWriteDenied": .toggle, "settings:healthWeightSeen": .json(o),
    ]
    public var shape: Shape? { Self.shapes[key] }

    /// The bare string: a {"__raw": …} value, a JSON string, or a number's text.
    public var bare: String? { BackupFile.rawString(value) ?? value.lenientString }
    /// Store a bare string the way the old app does: as written, so JSON-looking text ("1990")
    /// becomes the value JSON.parse would read and anything else is tagged __raw.
    public mutating func setBare(_ s: String) {
        if bare == s { return }
        value = BackupFile.backupValue(fromStorage: s)
    }
    /// For a toggle: `off` and `0` are off, anything else stored is on. nil when nothing sensible is stored.
    public var toggle: Bool? { bare.flatMap { JSONValue.string($0).lenientBool } }
    /// The object, for the JSON-shaped settings.
    public var object: JSONObject? {
        get { value.object.flatMap { BackupFile.rawString(value) == nil ? $0 : nil } }
        set { if let newValue { value = .object(newValue) } }
    }

    /// Empty when the stored value reads as the shape STORAGE.md gives the key.
    public func issues() -> [String] {
        guard let shape else { return [] }
        switch shape {
        case .bare: return bare == nil ? ["\(key): not a bare string: \(value)"] : []
        case .toggle: return toggle == nil ? ["\(key): not a toggle: \(value)"] : []
        case .json(let t):
            if BackupFile.rawString(value) != nil || !value.fits(t) { return ["\(key): \(value)"] }
            if key == "settings:trainingSetup", let ob = object { return TrainingSetupView(json: ob).issues() }
            return []
        }
    }
}

public struct TrainingSetupView: RecordView {
    public var json: JSONObject
    public init(json: JSONObject) { self.json = json }
    public static let fields: [String: FieldType] = [
        "availableDays": strs, "sessionLength": s, "multiSessionOk": b, "bodyweightAll": b, "bodyweightMobility": b, "pullupBar": b,
        "useSupersets": b, "useDropSets": b, "finishers": b, "runnerLift": b, "growth": b, "mobilitySlot": s,
    ]
    public var availableDays: [String] { get { json.strings("availableDays") ?? [] } set { json.setStrings("availableDays", newValue) } }
    /// Stored as a string ("45"); read as minutes.
    public var sessionMinutes: Double? {
        get { json.number("sessionLength") }
        set { json.setString("sessionLength", newValue.map(JSNumber.format)) }
    }
    public var mobilitySlot: String? { get { json.string("mobilitySlot") } set { json.setString("mobilitySlot", newValue) } }
}

/// The view type for a data kind, by key family id.
public enum Views {
    public static func issues(family: String, value: JSONValue) -> [String]? {
        switch family {
        case "entry": return EntryView(value)?.issues()
        case "training": return TrainingView(value)?.issues()
        case "weekplan": return WeekPlanView(value)?.issues()
        case "weekmeta": return WeekMetaView(value)?.issues()
        case "bodymetrics": return BodyMetricsView(value)?.issues()
        case "goals": return GoalsView(value)?.issues()
        case "injury": return InjuryView(value)?.issues()
        case "fuel": return FuelView(value)?.issues()
        case "condresult": return CondResultView(value)?.issues()
        default: return nil
        }
    }
    /// Families with a typed view.
    public static let families = ["entry", "training", "weekplan", "weekmeta", "bodymetrics", "goals", "injury", "fuel", "condresult", "settings"]
}
