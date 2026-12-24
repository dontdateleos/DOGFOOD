import Foundation
import Engine

/* HOW TO (lfOpenTips): the sheet a lift's name opens. Every lift in the library has its own words
   (HowToWords*.swift, keyed by exercise id): three cues in time with the rep, its most common fault,
   set-up notes, what holds true through the move, the breath, and one thing to look for per view.
   A name the library does not know falls back to its movement family, then to the words any lift
   takes. The library's note on the lift (why it is ranked) rides along unchanged. */
public struct HowTo: Equatable {
    /// "down" is the first half of the move (k 0 to 1), "up" the return, whichever way the lift goes.
    public enum Phase: String, CaseIterable { case setup, down, up }
    public struct Cue: Equatable { public var phase: Phase; public var text: String }
    public struct Fault: Equatable {
        public var name: String
        public var fix: String
        public var cause: String?
        /// Which joint to ring: one of `HowTo.joints`, or empty for none.
        public var joint: String
    }
    public struct Callout: Equatable { public var joint: String; public var text: String }
    public enum Breath: String { case in_, hold, out }
    public struct Look: Equatable { public var title: String; public var line: String }

    /// The joints a fault or a set-up note can point at (the figure rig's names).
    public static let joints = ["head", "neck", "shoulder", "elbow", "wrist", "hand", "hip", "knee", "ankle", "foot", "bar", "back"]

    public let name: String
    public let cues: [Cue]
    public let fault: Fault
    public let setup: [Callout]
    public let setupLine: String?
    public let held: [String]
    public let breath: [Breath]
    public let breathLine: String
    public let side: Look?
    public let front: Look?
    public let why: String?
    /// What the three phases are called for this lift: "Set up", then "Down"/"Up", "Up"/"Down",
    /// "Out"/"Back", "Pull"/"Return" or "Hold"/"Finish" (a deadlift's first half goes up, a squat's goes down).
    public let phaseLabels: [String]
    /// The two ends of the track, start then finish of the first half: "Top"/"Bottom" and so on.
    public let ends: [String]
    /// The library id the words came from, nil for a family or any-lift fallback.
    public let wordsId: String?

    /// "How to · Back Squat"
    public var title: String { "How to \u{00B7} \(name)" }
    /// The fault as one sentence, for callers that only show a line.
    public var bad: String { fault.name + "." }
    /// The three cues as plain lines (until the sheet reads `cues` itself).
    public var cueTexts: [String] { cues.map(\.text) }

    /// lfTipsFor: the lift's library entry (by the name guess) gets its own words. A library lift
    /// with none, or a name the library does not know, takes its family's, then any lift's.
    public init(name: String, content: EngineContent) {
        self.name = name
        // A lift's exact library name wins over the loose guess (two lifts can share an alias).
        let exact = name.trimmingCharacters(in: .whitespaces).lowercased()
        let id = content.libraryOrder.first { content.library.byId[$0]?.name.lowercased() == exact }
            ?? content.guess(name)?.exerciseId
        let e = id.flatMap { content.library.byId[$0] }
        // A lift from the catalogue has three cues and a common mistake of its own; the rest is its family's.
        if let own = content.catalog[name] {
            let f = HowToWords.family(movement: own.movement, category: own.movement)
            wordsId = nil; why = nil
            cues = zip(Phase.allCases, own.cues).map { Cue(phase: $0, text: $1) }
            fault = Fault(name: own.bad.hasSuffix(".") ? String(own.bad.dropLast()) : own.bad,
                          fix: "Slow down and ease off until you can do it without this.", cause: nil, joint: "")
            setup = []; setupLine = nil; held = f.held
            breath = f.breath.pattern; breathLine = f.breath.line; side = nil; front = nil
            // Its cues are not written to the two halves of the rep, so they are not named after them.
            phaseLabels = ["First", "Then", "Also"]; ends = f.move.ends
            return
        }
        var from: String?
        let w: HowToWords.Words
        if let id, e != nil, let own = HowToWords.words(id) { w = own; from = HowToWords.source(id) }
        else if let e { w = HowToWords.family(movement: e.movement, category: e.category) }
        else { w = HowToWords.anyLift }
        wordsId = from
        cues = zip(Phase.allCases, w.cues).map { Cue(phase: $0, text: $1) }
        fault = w.fault; setup = w.setup; setupLine = w.setupLine; held = w.held
        breath = w.breath.pattern; breathLine = w.breath.line
        side = w.side; front = w.front
        phaseLabels = w.move.labels; ends = w.move.ends
        let note = id.flatMap { content.planLibraries["EXERCISE_LIBRARY"][$0]["tierNote"].str }
        why = (note?.isEmpty ?? true) ? nil : note
    }

    /// Which phase the loop is in at k (0...1) and whether it is going out or coming back: the
    /// set-up cue while it rests at the start, then the first half, then the return.
    public static func phase(k: Double, returning: Bool) -> Phase {
        if k < 0.1 { return .setup }
        return returning ? .up : .down
    }
    /// Which of `held` applies at k: the start, the middle or the end of the move.
    public static func heldIndex(k: Double) -> Int { k < 0.25 ? 0 : (k < 0.75 ? 1 : 2) }
}

/// The words table and its small builders. Entries live in HowToWords*.swift, one file per group.
enum HowToWords {
    /// Which way the first half goes, for the labels.
    enum Move {
        case lower, lift, out, hold, pull
        var labels: [String] {
            switch self {
            case .lower: return ["Set up", "Down", "Up"]
            case .lift: return ["Set up", "Up", "Down"]
            case .out: return ["Set up", "Out", "Back"]
            case .hold: return ["Set up", "Hold", "Finish"]
            case .pull: return ["Set up", "Pull", "Return"]
            }
        }
        var ends: [String] {
            switch self {
            case .lower: return ["Top", "Bottom"]
            case .lift: return ["Bottom", "Top"]
            case .out: return ["Start", "Finish"]
            case .hold: return ["Start", "Hold"]
            case .pull: return ["Start", "Finish"]
            }
        }
    }
    enum J: String { case head, neck, shoulder, elbow, wrist, hand, hip, knee, ankle, foot, bar, back }

    /// The breath for set-up, first half, return, and the line under the pills.
    struct Br: Equatable {
        var pattern: [HowTo.Breath]
        var line: String
        init(_ p: [HowTo.Breath], _ line: String) { pattern = p; self.line = line }
        /// Heavy, lowering first (squat, bench): brace and hold through the hard part.
        static let brace = Br([.in_, .hold, .out], "In at the top and brace. Hold it on the way down, breathe out as you pass the hard part.")
        /// Heavy, lifting first (deadlift, press): brace before it moves.
        static let braceLift = Br([.in_, .hold, .out], "In and brace before the weight moves. Hold it through the lift, breathe out at the top.")
        /// Lighter, lowering first.
        static let inDown = Br([.in_, .in_, .out], "Breathe in on the way down. Breathe out as you come back up.")
        /// Lighter, effort first.
        static let outUp = Br([.in_, .out, .in_], "Breathe out as you lift. Breathe in as you lower.")
        static let outPull = Br([.in_, .out, .in_], "Breathe out as you pull. Breathe in as you let it back.")
        static let outPush = Br([.in_, .out, .in_], "Breathe out as you press. Breathe in as it comes back.")
        static let outMove = Br([.in_, .out, .in_], "Breathe out as you move. Breathe in on the way back.")
        /// Holds, carries, slow control work.
        static let steady = Br([.in_, .out, .in_], "Slow, steady breaths the whole time. Do not hold your breath.")
        static let snap = Br([.in_, .out, .in_], "Quick breath in as you load. Sharp breath out as you jump.")
        static let toss = Br([.in_, .out, .in_], "Breathe in as you wind up. Sharp breath out as you throw.")
        static let land = Br([.in_, .out, .in_], "Breathe in before you leave the box. Let it out as you land and settle.")
        static let run = Br([.in_, .out, .in_], "Let the breathing run free. Do not hold it.")
    }

    struct Words {
        var move: Move
        var cues: [String]
        var fault: HowTo.Fault
        var setup: [HowTo.Callout]
        var setupLine: String?
        var held: [String]
        var breath: Br
        var side: HowTo.Look?
        var front: HowTo.Look?
    }

    static func W(_ move: Move, _ c1: String, _ c2: String, _ c3: String, _ fault: HowTo.Fault, _ setup: [HowTo.Callout],
                  _ setupLine: String?, _ h1: String, _ h2: String, _ h3: String, _ breath: Br,
                  side: HowTo.Look? = nil, front: HowTo.Look? = nil) -> Words {
        Words(move: move, cues: [c1, c2, c3], fault: fault, setup: setup, setupLine: setupLine, held: [h1, h2, h3],
              breath: breath, side: side, front: front)
    }
    static func F(_ name: String, _ joint: J, _ fix: String, _ cause: String? = nil) -> HowTo.Fault {
        HowTo.Fault(name: name, fix: fix, cause: cause, joint: joint.rawValue)
    }
    static func C(_ joint: J, _ text: String) -> HowTo.Callout { HowTo.Callout(joint: joint.rawValue, text: text) }
    static func L(_ title: String, _ line: String) -> HowTo.Look { HowTo.Look(title: title, line: line) }

    /// Every group's entries, by exercise id.
    static let all: [String: Words] = {
        var out: [String: Words] = [:]
        for t in [legs, jumps, hinges, pushes, pulls, core, arms, shoulders, lowerSmall, feet, hipsNeck, running] {
            out.merge(t) { a, _ in a }
        }
        return out
    }()

    /// Lifts that are the same lift under a second id, and so share one entry.
    static let alias: [String: String] = [
        "seated_calf_raise_machine": "seated_calf_raise",
        "face_pull_rope": "face_pull",
        "ref_bodyweight_calf_raise": "calf_raise",
        "ref_light_band_eversion": "ref_band_ankle_eversion",
        "ref_light_band_inversion": "ref_band_ankle_inversion",
    ]
    /// The id whose entry a lift uses: itself, or the lift it is an alias of.
    static func source(_ id: String) -> String? { all[id] != nil ? id : alias[id].flatMap { all[$0] != nil ? $0 : nil } }
    static func words(_ id: String) -> Words? { source(id).flatMap { all[$0] } }

    /// A lift the table does not know: isolation lifts by their category, the rest by movement.
    static func family(movement: String?, category: String?) -> Words {
        let key = category == "isolation" ? "isolation" : (movement ?? "")
        return families[key] ?? families["push"]!
    }
}
