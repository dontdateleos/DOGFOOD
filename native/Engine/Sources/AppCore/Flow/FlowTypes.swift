import Foundation

/* Flow: a guided mobility session, one move after another. The rules are in docs/swift/FLOW.md; the
   reference is tools/flow/flow.mjs, and spec/flow.json holds the library and the answers the Swift
   composer is checked against. */

/// One move in a session, with the seconds to get into it first.
public struct FlowStep: Equatable, Sendable {
    public let id: String
    public let name: String
    /// "L" or "R" for a one-sided move, nil when both sides work together.
    public let side: String?
    /// The position it is done in (stand, wall, hang, squat, lunge, kneel, fours, dog, prone, sit, back, side).
    public let base: String
    public let secs: Int
    public let reps: Int?
    /// Seconds a rep, when it is counted in reps.
    public let per: Int?
    /// Seconds to get ready before it starts.
    public let ready: Int
    /// arrive, open, work, close or rest.
    public let phase: String
    public let chain: String?
    public let cue: String
    /// P passive hold, X press and release, M moving, A active, L loaded, C control, R rest.
    public let method: String
    public let anchor: Bool

    public init(id: String, name: String, side: String?, base: String, secs: Int, reps: Int?, per: Int?, ready: Int,
                phase: String, chain: String?, cue: String, method: String, anchor: Bool) {
        self.id = id; self.name = name; self.side = side; self.base = base; self.secs = secs; self.reps = reps; self.per = per
        self.ready = ready; self.phase = phase; self.chain = chain; self.cue = cue; self.method = method; self.anchor = anchor
    }
}

public struct FlowSession: Equatable, Sendable {
    public let date: String
    public let shape: String
    public let focus: String
    public let style: String
    public let arc: String
    public let minutes: Int
    /// The whole length, get-ready times included.
    public let seconds: Double
    public let anchor: String?
    public let steps: [FlowStep]
    /// Every move in it that is not a neutral one, for the next session's history.
    public let moves: [String]

    public init(date: String, shape: String, focus: String, style: String, arc: String, minutes: Int, seconds: Double,
                anchor: String?, steps: [FlowStep], moves: [String]) {
        self.date = date; self.shape = shape; self.focus = focus; self.style = style; self.arc = arc; self.minutes = minutes
        self.seconds = seconds; self.anchor = anchor; self.steps = steps; self.moves = moves
    }
}

/// A session already done, newest first in `FlowInput.history`.
public struct FlowPast: Equatable, Sendable {
    public let date: String, shape: String, focus: String, style: String, arc: String
    public let moves: [String]
    public init(date: String, shape: String, focus: String, style: String, arc: String, moves: [String]) {
        self.date = date; self.shape = shape; self.focus = focus; self.style = style; self.arc = arc; self.moves = moves
    }
}

public struct FlowInput: Sendable {
    public var date: String
    public var slot = ""
    public var minutes: Int
    /// wake, primer, cooldown, wind, focus, recover or reset.
    public var shape: String
    public var style: String?
    public var arc: String?
    /// lower, upper or full; or leave nil and give `areas`.
    public var focus: String?
    public var areas: [String: Double]?
    /// The order `areas` is read in (the reference reads its keys in the order they were written, and the order
    /// of the sums can show). Nil for the usual order: ankles, calves, knees, hips, hams, adds, spine, shoulders,
    /// chest, scap, wrists, neck.
    public var areaOrder: [String]?
    public var rung: [String: String] = [:]
    public var gear: [String] = []
    public var avoid: [String] = []
    public var history: [FlowPast] = []
    public var block: String?
    public var again = 0

    public init(date: String, minutes: Int, shape: String, focus: String? = "full") {
        self.date = date; self.minutes = minutes; self.shape = shape; self.focus = focus
    }
}
