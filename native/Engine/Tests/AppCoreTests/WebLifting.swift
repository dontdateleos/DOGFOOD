import Foundation
@testable import AppCore
import StoreCore

/* What the old app's Save wrote for lifts nobody ticked, moved to what this app writes, so its
   answer files still check everything around them to the letter. Three things differ on purpose:
     - once a set is ticked, or the session was saved before, a lift with none ticked is left out
       (the old app saved it as done, marked repsPrefilled);
     - a session logged as planned saves the reps its cards show (one more than last time, up to
       the top of the range), where the old app wrote the bottom of the range;
     - and the weight the plan suggests, where the old app moved it by that day's Charge, which
       then became the next session's base. */
enum WebLifting {
    /// `partly`: the lifts the old app filled in go. `reps`, `kg`: what a lift's card shows, by name.
    static func now(_ v: JSONValue, partly: Bool = false, reps: [String: Double] = [:], kg: [String: Double] = [:]) -> JSONValue {
        guard var s = v.object, let list = s.objects("exercises"), s["totalVolume"] != nil else { return v }
        var total = 0.0
        s["exercises"] = .array(list.compactMap { e in
            var e = e
            let filled = e.bool("repsPrefilled") == true
            if filled, partly { return nil }
            if filled, let r = reps[e.string("name") ?? ""] {
                if let w = kg[e.string("name") ?? ""] { e["weight"] = .number(w) }
                let vol = (e.number("sets") ?? 0) * r * (e.number("weight") ?? 0)
                e["reps"] = .number(r); e["volume"] = .number(vol); e["primaryVolume"] = .number(vol)
                e["secondaryVolume"] = .number((e.string("secondaryArea") ?? "").isEmpty ? 0 : vol * 0.5)
            }
            total += e.number("volume") ?? 0
            return .object(e)
        })
        s["totalVolume"] = .number(total)
        return .object(s)
    }
}
