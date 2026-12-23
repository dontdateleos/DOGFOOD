import Foundation

/* A logged session as the app stores it under training:<date>:<id>. Only the fields the engine
   reads so far. */
public struct Session: Decodable {
    public var date: String
    public var type: String
    public var runType: String?
    public var distanceKm: Double?
    public var durationMin: Double?
    public var totalVolume: Double?
    public var timestamp: Double?
    /// When the session started (epoch ms), where the app recorded it.
    public var startedAt: Double?
    public var workoutTag: String?
    public var slot: String?
    public var avgHR: Double?
    /// A cardio session's effort (easy, steady, hard).
    public var cardioEffort: String?
    /// The machine a cardio session was on.
    public var machine: String?
    public var exercises: [LoggedExercise]?

    public struct LoggedExercise: Decodable {
        public var exerciseId: String?
        public var name: String?
        public var area: String?
        public var sets: Double?
        public var reps: Double?
        public var repsPerSet: [Double]?
        public var weight: Double?
        public var volume: Double?
        enum K: String, CodingKey { case exerciseId, name, area, sets, reps, repsPerSet, weight, volume }
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            exerciseId = c.str(.exerciseId); name = c.str(.name); area = c.str(.area)
            sets = c.num(.sets); reps = c.num(.reps); repsPerSet = c.numList(.repsPerSet); weight = c.num(.weight); volume = c.num(.volume)
        }
        var asPlanned: PlannedExercise { PlannedExercise(exerciseId: exerciseId, name: name, area: area) }
    }
    enum K: String, CodingKey { case date, type, runType, distanceKm, durationMin, totalVolume, timestamp, startedAt, workoutTag, slot, avgHR, exercises, machine
        case cardioEffort = "effort"
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        date = c.str(.date) ?? ""; type = c.str(.type) ?? ""
        runType = c.str(.runType); distanceKm = c.num(.distanceKm); durationMin = c.num(.durationMin)
        totalVolume = c.num(.totalVolume); timestamp = c.num(.timestamp); startedAt = c.num(.startedAt); workoutTag = c.str(.workoutTag); slot = c.str(.slot); avgHR = c.num(.avgHR)
        if type == "cardio" { cardioEffort = c.str(.cardioEffort); machine = c.str(.machine) }
        exercises = try? c.decodeIfPresent([LoggedExercise].self, forKey: .exercises)
    }

    /// A run Apple Health recorded that was not logged in the app (the window's healthRuns).
    public init(healthRun date: String, durationMin: Double, distanceKm: Double) {
        self.date = date; type = "run"; self.durationMin = durationMin; self.distanceKm = distanceKm
    }

    /// trainingSortedRaw: by date, then slot (am before pm), then time logged; ties keep their order.
    public static func chronological(_ list: [Session]) -> [Session] {
        list.enumerated().sorted { x, y in
            let a = x.element, b = y.element
            if a.date != b.date { return a.date < b.date }
            if (a.slot ?? "") != (b.slot ?? "") { return (a.slot ?? "") < (b.slot ?? "") }
            if (a.timestamp ?? 0) != (b.timestamp ?? 0) { return (a.timestamp ?? 0) < (b.timestamp ?? 0) }
            return x.offset < y.offset
        }.map(\.element)
    }
}
