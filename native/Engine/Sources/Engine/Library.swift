import Foundation

/* The parts of an exercise library entry the engine reads. The whole library is spec data
   (spec/libraries.json -> EXERCISE_LIBRARY), bundled by the app and handed in, never typed. */
public struct LibraryExercise: Decodable, Equatable {
    public var name: String
    public var category: String?
    public var area: String?
    public var secondaryArea: String?
    public var movement: String?
    public var equipment: [String]
    public var resultUnit: String?
    public var aliases: [String]
    public var loadFactor: Double?

    public init(name: String, category: String? = nil, area: String? = nil, secondaryArea: String? = nil,
                movement: String? = nil, equipment: [String] = [], resultUnit: String? = nil, aliases: [String] = []) {
        self.name = name; self.category = category; self.area = area; self.secondaryArea = secondaryArea
        self.movement = movement; self.equipment = equipment; self.resultUnit = resultUnit; self.aliases = aliases
    }
    enum K: String, CodingKey { case name, category, area, secondaryArea, movement, equipment, resultUnit, aliases, loadFactor }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        name = c.str(.name) ?? ""
        category = c.str(.category); area = c.str(.area); secondaryArea = c.str(.secondaryArea)
        movement = c.str(.movement); resultUnit = c.str(.resultUnit)
        equipment = (try? c.decodeIfPresent([String].self, forKey: .equipment)) ?? []
        aliases = (try? c.decodeIfPresent([String].self, forKey: .aliases)) ?? []
        loadFactor = c.num(.loadFactor)
    }
}

public struct ExerciseLibrary {
    public var byId: [String: LibraryExercise]
    public init(_ byId: [String: LibraryExercise]) { self.byId = byId }
    public subscript(id: String?) -> LibraryExercise? { id.flatMap { byId[$0] } }

    /// Names of every power exercise, lowercased (powerNameSet).
    public var powerNames: Set<String> {
        Set(byId.values.filter { $0.category == "power" }.map { $0.name.lowercased().trimmingCharacters(in: .whitespaces) })
    }
}
