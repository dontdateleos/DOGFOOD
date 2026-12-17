import Foundation

/* A planned session as the app stores it under weekplan:<date>:<slot>. Only the fields the
   engine reads so far; more are added as more of the engine is ported. */
public struct Block: Decodable {
    public var type: String
    public var details: Details?
    public init(type: String, details: Details? = nil) { self.type = type; self.details = details }
}

public struct Details: Decodable {
    public var exercises: [PlannedExercise]?
    public var plannedFocus: String?
    public var workoutTag: String?
    public var metcon: Metcon?
    public var runType: String?
    public var distanceKm: Double?
    public var durationMin: Double?
    public var repsN: Double?
    public var estMin: Double?
    public var stretches: [Stretch]?
    public struct Metcon: Decodable { public var minutes: Double?
        public init(from d: Decoder) throws { minutes = try d.container(keyedBy: AnyKey.self).num(AnyKey("minutes")) } }
    enum K: String, CodingKey { case exercises, plannedFocus, workoutTag, metcon, runType, distanceKm, durationMin, reps, estMin, stretches }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        exercises = try? c.decodeIfPresent([PlannedExercise].self, forKey: .exercises)
        plannedFocus = c.str(.plannedFocus); workoutTag = c.str(.workoutTag)
        metcon = try? c.decodeIfPresent(Metcon.self, forKey: .metcon)
        runType = c.str(.runType); distanceKm = c.num(.distanceKm); durationMin = c.num(.durationMin); estMin = c.num(.estMin)
        if let r = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: .reps) { repsN = r.num(AnyKey("n")) }
        stretches = try? c.decodeIfPresent([Stretch].self, forKey: .stretches)
    }
}

public struct PlannedExercise: Decodable {
    public var exerciseId: String?
    public var name: String?
    public var area: String?
    public var sets: Double?
    public var reps: Double?
    public var repLow: Double?
    public var repHigh: Double?
    public var skippedForInjury = false
    public var supersetGroup = false
    public var dropSet = false
    public var restPause = false
    public var isMainLift = false
    public var goalNamed = false
    public init(exerciseId: String? = nil, name: String? = nil, area: String? = nil, repLow: Double? = nil, repHigh: Double? = nil) {
        self.exerciseId = exerciseId; self.name = name; self.area = area; self.repLow = repLow; self.repHigh = repHigh
    }
    enum K: String, CodingKey { case exerciseId, name, area, sets, reps, repLow, repHigh, skippedForInjury, supersetGroup, dropSet, restPause, isMainLift, goalNamed }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        exerciseId = c.str(.exerciseId); name = c.str(.name); area = c.str(.area)
        sets = c.num(.sets); reps = c.num(.reps); repLow = c.num(.repLow); repHigh = c.num(.repHigh)
        skippedForInjury = c.truthy(.skippedForInjury); supersetGroup = c.truthy(.supersetGroup)
        dropSet = c.truthy(.dropSet); restPause = c.truthy(.restPause); isMainLift = c.truthy(.isMainLift); goalNamed = c.truthy(.goalNamed)
    }
}

public struct Stretch: Decodable {
    public var name: String?
    public var holdSeconds: Double?
    public var reps: Double?
    public var sets: Double?
    public var perSide = false
    public var doseText: String?, prescription: String?, hold: String?
    enum K: String, CodingKey { case name, holdSeconds, reps, sets, perSide, doseText, prescription, hold }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        name = c.str(.name); holdSeconds = c.num(.holdSeconds); reps = c.num(.reps); sets = c.num(.sets)
        perSide = c.truthy(.perSide); doseText = c.str(.doseText); prescription = c.str(.prescription); hold = c.str(.hold)
    }
}
