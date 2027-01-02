import Foundation
import Engine
import StoreCore

/* A SESSION'S LITTLE PICTURE: the exercise figure printed in an orange square beside its name on Train
   (pictures: Resources/Body/stamp-*.png, made by tools/body/studio/stamps.py). Each shows what the session is.
   One with no true picture (a swim, the stair climber) has none. */
public enum Stamp: String, CaseIterable, Sendable {
    case lift, press, squat, run, bike, row, flow, match, rest

    /// `kind`: strength, run, cardio or mobility. `machine`: for cardio. `sport`: a match or a day's training for one.
    static func of(kind: String, title: String, machine: String? = nil, sport: Bool = false) -> Stamp? {
        if sport { return .match }
        let t = title.lowercased(), has = { (w: [String]) in w.contains { t.contains($0) } }
        switch kind {
        case "run": return .run
        case "mobility": return .flow
        case "cardio": return ["bike": .bike, "rower": .row][machine ?? ""]
        case "strength": return has(["upper", "push", "pull", "chest", "back", "shoulder", "arm"]) ? .press : has(["lower", "leg", "glute", "quad"]) ? .squat : .lift
        default: return nil
        }
    }
    /// A planned block's or a logged session's.
    static func of(_ b: JSONObject, kind: String, title: String) -> Stamp? {
        let d = b.object("details")
        return of(kind: kind, title: title, machine: b.string("machine") ?? d?.string("machine"),
                  sport: !(d?.string("sport") ?? b.string("sport") ?? "").isEmpty)
    }
}
