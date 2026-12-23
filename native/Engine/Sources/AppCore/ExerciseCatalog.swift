import Foundation
import Engine

/* MORE EXERCISES, for logging and looking up (the owner's ask, 2026-12-23): the ones people do that
   the plan's library does not have, with how-to in our own words, and lift by lift how-to for the
   library's main ones (the lists in tools/exercises; tools/exercises-build.mjs makes the app's
   Resources/exercises.json). The planner never sees these: a plan is still drawn from the library
   alone, so adding one here changes nobody's plan. */
public struct ExerciseCatalog {
    public struct Item: Decodable, Equatable {
        public var name: String, aliases: [String], area: String, secondaryArea: String, movement: String
        public var equipment: [String], level: Int, cues: [String], bad: String
        /// The same facts in the library's shape.
        public var asLibrary: LibraryExercise {
            LibraryExercise(name: name, area: area, secondaryArea: secondaryArea, movement: movement, equipment: equipment, aliases: aliases)
        }
    }
    public struct How: Decodable, Equatable { public var cues: [String], bad: String }
    private struct File: Decodable { var exercises: [Item]; var cues: [String: How] }

    public let items: [Item]
    /// How-to for the library's own lifts, by id.
    public let cues: [String: How]
    private let byName: [String: Int]

    public init() { items = []; cues = [:]; byName = [:] }
    /// From the app's exercises.json; an unreadable file adds nothing.
    public init(json: Data) {
        let f = (try? JSONDecoder().decode(File.self, from: json)) ?? File(exercises: [], cues: [:])
        items = f.exercises; cues = f.cues
        var by: [String: Int] = [:]
        for (i, x) in f.exercises.enumerated() { for n in [x.name] + x.aliases where by[LibraryGuess.norm(n)] == nil { by[LibraryGuess.norm(n)] = i } }
        byName = by
    }

    /// The exercise by its name or another name for it, written any way; never a near miss.
    public subscript(name: String) -> Item? { byName[LibraryGuess.norm(name)].map { items[$0] } }

    static func words(_ s: String) -> [Substring] { LibraryGuess.norm(s).split(separator: " ") }
    /// Every typed word starts a word of the text, in any order: "db row", "row dumb".
    public static func matches(_ text: String, _ typed: String) -> Bool {
        let q = words(typed), w = words(text)
        return !q.isEmpty && q.allSatisfy { t in w.contains { $0.hasPrefix(t) } }
    }
}

public extension EngineContent {
    /// What is known about a lift by name: the catalogue's own entry when it has one by exactly that
    /// name, else the library's best guess.
    func about(_ name: String) -> LibraryExercise? { catalog[name]?.asLibrary ?? library[guess(name)?.exerciseId] }

    /// Whether a lift is known by exactly this name (or another name for it), not by a near miss.
    func knows(_ name: String) -> Bool {
        if catalog[name] != nil { return true }
        guard let e = library[guess(name)?.exerciseId] else { return false }
        let n = LibraryGuess.norm(name)
        return ([e.name] + e.aliases).contains { LibraryGuess.norm($0) == n }
    }
}

/* LIFTS WE DON'T HAVE (off unless switched on in Settings › Backup & data). When someone adds a lift by
   typing a name the app does not know, the name alone can be sent, so the ones asked for often can be
   looked at and added: no account, no sets, weights, day or time (Sync/supabase-6.sql keeps a name and
   a count). This decides whether a typed name is worth sending, and tidies it. */
public enum LiftWanted {
    /// UserDefaults: true when the owner of the phone has switched it on.
    public static let key = "liftNames"
    static let never: Set<String> = ["my", "our", "workout", "session", "test", "warmup", "stuff", "something", "other", "misc", "rehab", "physio", "injury",
                                     "pain", "sore", "dr", "doctor"]
    static let units: Set<String> = ["kg", "kgs", "lb", "lbs", "x", "reps", "rep", "sets", "set", "sec", "secs", "min", "mins", "rpe", "rir"]

    public static func name(for typed: String, content: EngineContent) -> String? {
        guard !content.knows(typed) else { return nil }
        let lower = typed.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        // A possessive is a person's own.
        if lower.contains("'s ") || lower.contains("\u{2019}s ") { return nil }
        let words = LibraryGuess.norm(lower).split(whereSeparator: { !("a"..."z").contains($0) }).map(String.init).filter { !units.contains($0) }
        guard (1...5).contains(words.count), !words.contains(where: never.contains) else { return nil }
        let name = words.joined(separator: " ")
        guard (3...50).contains(name.count), !content.knows(name) else { return nil }
        return name
    }
}
