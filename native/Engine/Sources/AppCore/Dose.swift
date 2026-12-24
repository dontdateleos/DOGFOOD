import Foundation
import StoreCore

/* Dose: the one way the app writes sets, reps, ranges, units and durations.
     sets × reps   "4 × 5", "2 × 60 s", "35 kg × 5", "× 8–10" (a true ×, a space each side)
     ranges        an en dash, no spaces: "8–10", "2–3 min"
     units         a space before the unit, lower case: "5 cm", "2 km", "60 s", "7 h"
     per side      "8–10 / side"
     minutes       a run's time as m:ss ("27:30"), a duration as whole minutes ("45 min")
   `tidy` rewrites a line written any other way (the content's "2x60s", "2-3x30-45s", "35kg×5",
   "8-10/side", "5cm", "2KM") into that style; it gives back a tidy line unchanged. */
public enum Dose {
    /// "4 × 5", "3 × 8–10": sets by reps (or seconds, "2 × 60 s").
    public static func sets(_ n: Int, _ reps: String) -> String { "\(n) \u{00D7} " + tidy(reps) }
    /// "8–10": a range with an en dash; one number when both ends are the same.
    public static func range(_ a: Double, _ b: Double) -> String {
        a == b ? num(a) : num(a) + "\u{2013}" + num(b)
    }
    /// "27:30" from 27.5 minutes; "1:05:00" past the hour.
    public static func clock(minutes m: Double) -> String {
        let total = Whole.int((m * 60).rounded())
        let h = total / 3600, mm = (total % 3600) / 60, ss = total % 60
        return h > 0 ? "\(h):" + String(format: "%02d:%02d", mm, ss) : "\(mm):" + String(format: "%02d", ss)
    }
    /// A number without a trailing ".0".
    public static func num(_ v: Double) -> String { v == v.rounded() ? String(Whole.int(v)) : String(format: "%g", (v * 100).rounded() / 100) }

    /// A line in the house style (see above).
    public static func tidy(_ s: String) -> String {
        if s.isEmpty { return s }
        var t = s
        // Ranges: "4-5", "30 - 45" → "4–5", "30–45".
        t = sub(t, #"(\d)\s*-\s*(\d)"#, "$1\u{2013}$2")
        t = sub(t, #"(\d)\s+\x{2013}\s+(\d)"#, "$1\u{2013}$2")
        // Units straight after a number: "5cm", "60s", "2KM", "35kg" → "5 cm", "60 s", "2 km", "35 kg".
        t = sub(t, #"(\d)(kg|lb|cm|km|mi|min|ml|s|h)\b"#, "$1 $2")
        t = sub(t, #"(\d)\s?(KM|KG|CM|MIN|ML)\b"#) { g in g[1] + " " + g[2].lowercased() }
        // Sets by reps: "4×5", "2x60", "5 kg×5", "×8" → "4 × 5", "2 × 60", "5 kg × 5", "× 8".
        // Only after a number, a bracket or a weight unit, so a word's x ("box 3") is left alone.
        t = sub(t, #"(\d|\)|kg|lb)\s*[x\x{00D7}]\s*(\d)"#, "$1 \u{00D7} $2")
        t = sub(t, #"(^|[\s(])\x{00D7}\s*(\d)"#, "$1\u{00D7} $2")
        // Per side: "10/side" → "10 / side".
        t = sub(t, #"(\d)\s*/\s*side\b"#, "$1 / side")
        return t
    }

    static func sub(_ s: String, _ pattern: String, _ template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        return re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: template)
    }
    static func sub(_ s: String, _ pattern: String, _ f: ([String]) -> String) -> String { Units.sub(s, pattern, f) }
}

extension Units {
    /// A dose or a line with weights and distances in it: in your units, in the house style (Dose).
    public func dose(_ s: String) -> String { Dose.tidy(text(s)) }
}

extension LogSheet {
    /// The log bar's second line: "Set 2 · 12:04 · 3 of 13 sets" (the lift's name is the line above).
    public static func barLine(set: Int, clock: String, done: Int, total: Int) -> String {
        "Set \(set + 1) \u{00B7} \(clock) \u{00B7} \(done) of \(total) sets"
    }
    /// Resting: what comes next, "NEXT · BACK SQUAT · SET 2" (two lines in the bar if it must).
    public static func restBarLine(name: String, set: Int) -> String {
        "NEXT \u{00B7} " + name.uppercased() + " \u{00B7} SET \(set + 1)"
    }
}

extension LogSheet {
    /// A set typed into and left for one further down (a later set of the lift, or another lift) is
    /// logged; going back up, or to its other box, leaves it as it is.
    public static func movedOn(from a: (lift: Int, set: Int), to b: (lift: Int, set: Int)) -> Bool {
        b.lift != a.lift || b.set > a.set
    }
}
