import Foundation
import Engine

/* HOW TO (lfOpenTips): the sheet a lift's name opens. Three cues and the common mistake, by the
   lift's movement pattern (LF_TIPS: the library says why a lift is ranked, not how to do it), the
   library's note on the lift when it has one, and the lift's figure as a 240 pt hero. */
public struct HowTo: Equatable {
    public let name: String
    public let cues: [String]
    public let bad: String
    public let why: String?
    /// "How to · Back Squat"
    public var title: String { "How to \u{00B7} \(name)" }

    static let tips: [String: (cues: [String], bad: String)] = [
        "squat": (["Feet about shoulder width, toes slightly out.", "Brace first, then sit down between the hips.", "Drive the floor away and keep the chest up."], "Knees caving in, or the heels lifting off the floor."),
        "hinge": (["Push the hips back, keep the shins close to vertical.", "Spine long, lats tight, bar close to the legs.", "Squeeze the glutes to stand, do not lean back."], "Rounding the lower back to reach the weight."),
        "push": (["Shoulder blades back and down before every rep.", "Elbows about 45\u{00B0} from your sides, not flared.", "Press the weight in a slight arc, finish over the shoulders."], "Bouncing the weight, or letting the shoulders roll forward."),
        "pull": (["Start by pulling the shoulder blades, then the elbows.", "Pull to the lower ribs, not the neck.", "Lower under control, full stretch at the bottom."], "Swinging the body to move the weight."),
        "lunge": (["Long step so the front shin stays near vertical.", "Torso tall, front foot flat.", "Drive up through the whole front foot."], "Front knee collapsing inward."),
        "isolation": (["Light enough to control the whole range.", "Two seconds up, two seconds down.", "Stop short of using momentum."], "Swinging the weight with the back or hips."),
        "core": (["Ribs down, pelvis tucked.", "Breathe out on the hard part.", "Move slowly, stop if the lower back takes over."], "Holding the breath and arching the back."),
        "carry": (["Stand tall, ribs over hips.", "Short quick steps.", "Squeeze the handles hard."], "Leaning to one side."),
        "power": (["Move it fast; speed is the point.", "Land quietly and reset between reps.", "Stop when speed drops."], "Grinding slow reps."),
    ]

    static let anyLift: (cues: [String], bad: String) = (["Start light, and learn the path first.", "Move under control through the whole range.", "Stop a rep or two before your form goes."], "Adding weight before every rep looks the same.")

    /// lfTipsFor: the lift's library entry (by the name guess), isolation lifts by their category,
    /// the rest by movement. A lift the library does not know gets the cues any lift takes.
    public init(name: String, content: EngineContent) {
        self.name = name
        let id = content.guess(name)?.exerciseId
        let e = id.flatMap { content.library.byId[$0] }
        let key = e?.category == "isolation" ? "isolation" : (e?.movement ?? "")
        let t = Self.tips[key] ?? (e == nil ? Self.anyLift : Self.tips["push"]!)
        cues = t.cues; bad = t.bad
        let note = id.flatMap { content.planLibraries["EXERCISE_LIBRARY"][$0]["tierNote"].str }
        why = (note?.isEmpty ?? true) ? nil : note
    }
}
