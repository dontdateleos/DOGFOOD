import Foundation
import StoreCore
import Engine

/* Quick log's words: a line as typed, put the way QuickNumbers reads it. Headings, dates, clock
   times, rests and comments come out; the many ways of writing sets, reps and weight become one.
   Only a line with one sensible meaning is rewritten here; the rest is asked about. */
enum QuickText {
    static func has(_ p: String, _ s: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
    static func sub(_ s: String, _ p: String, _ t: String) -> String { s.replacingOccurrences(of: p, with: t, options: [.regularExpression, .caseInsensitive]) }
    /// The groups of the first match, nil when there is none ("" for a group not used).
    static func groups(_ p: String, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let r = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]),
              let m = r.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
    static let unit = "(?:kgs?|kilos?|kilograms?|lbs?|pounds?)"
    static let num = "\\d+(?:\\.\\d+)?"

    // MARK: lines that are not lifts

    static let days: Set<String> = ["mon", "monday", "tue", "tues", "tuesday", "wed", "weds", "wednesday", "thu", "thur", "thurs", "thursday", "fri", "friday", "sat", "saturday", "sun", "sunday",
                                    "jan", "january", "feb", "february", "mar", "march", "apr", "april", "may", "jun", "june", "jul", "july", "aug", "august", "sep", "sept", "september",
                                    "oct", "october", "nov", "november", "dec", "december", "st", "nd", "rd", "th", "today", "yesterday", "of"]
    static let kinds: Set<String> = ["push", "pull", "leg", "legs", "upper", "lower", "body", "full", "chest", "back", "arms", "shoulders", "day", "week", "wk", "block", "phase", "workout",
                                     "session", "gym", "am", "pm", "morning", "evening", "strength", "hypertrophy", "deload", "cycle", "and", "a", "b", "lift", "lifting", "training"]
    /// "Push - 17/06/26", "Wed 17 June - Push", "Week 2 Day 1": a date or a count, and only words for days and kinds.
    static func isHeading(_ s: String) -> Bool {
        let w = s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        guard !w.isEmpty, has("\\d", s), w.allSatisfy({ days.contains($0) || kinds.contains($0) }) else { return false }
        let date = "\\b\\d{1,2}[/.\\-]\\d{1,2}[/.\\-]\\d{2,4}\\b|\\b\\d{4}-\\d{2}-\\d{2}\\b|\\b(0?[1-9]|[12]\\d|3[01])/(0?[1-9]|1[0-2])\\b|\\b(0?[1-9]|1[0-2])/(0?[1-9]|[12]\\d|3[01])\\b"
        if has(date, s) { return !has("\\d", sub(s, date, " ")) }
        return w.contains(where: { days.contains($0) && $0 != "of" }) || has("\\b(week|wk|day|block|phase|session|workout|cycle)\\s*\\d", s)
    }
    /// "45 min", "6:30am", "6:30-7:15", "Total time 1h 10": when, or how long.
    static func isTime(_ s: String) -> Bool {
        let c = "\\d{1,2}([:.]\\d{2})?\\s*(am|pm)|\\d{1,2}:\\d{2}"
        return has("^(started?|start time|time|at)?\\s*:?\\s*(\(c))(\\s*(-|\u{2013}|to)\\s*(\(c)))?$", s)
            || has("^(total|duration|time|total time|session|took|about)?\\s*:?\\s*(\\d+\\s*(h|hrs?|hours?)(\\s*\\d+\\s*(m|mins?|minutes?)?)?|\\d+\\s*(mins?|minutes?))\\s*(total|session|workout|long|in total)?$", s)
    }
    /// "90s rest", "rest 2-3 min": how long between sets is not kept.
    static func noRest(_ s: String) -> String {
        let t = "\\d+(?::\\d{2}|\\.\\d+)?(?:\\s*-\\s*\\d+)?\\s*(?:s|secs?|seconds?|m|mins?|minutes?|['\u{2019}\"\u{201D}])?"
        let o = sub(s, "[,;(]?\\s*(?<![\\dx.])\(t)\\s*(?:of\\s+)?(?:rests?|recovery|between(?: sets)?)\\b(?:\\s+between(?: sets)?)?\\)?", " ")
        return sub(o, "[,;(]?\\s*\\brest(?:ed|ing)?\\s*[:=]?\\s*(?:for\\s+)?\(t)(?:\\s+between(?: sets)?)?\\)?(?!\\s*x)", " ")
    }

    /// Pictures out, and the marks at the end of a line.
    static func plain(_ s: String) -> String {
        var v = String.UnicodeScalarView()
        for u in s.unicodeScalars where !(u.properties.isEmojiPresentation || u.value == 0xFE0F || u.value == 0x200D || u.value == 0x20E3 || u.value >= 0x1F000
                                          || (0x2605...0x2606).contains(u.value) || (0x270A...0x270D).contains(u.value)) { v.append(u) }
        let t = sub(String(v), "(?<=\\S)\\s*[\u{2610}\u{2611}\u{2713}\u{2714}]+\\s*$", "")
        return sub(t, "[\\s!.,;:?~]+$", "").trimmingCharacters(in: .whitespaces)
    }
    /// What stands before the lift: "A1", "Superset:", "Day 1:".
    static func noLabel(_ s: String) -> String {
        var t = sub(s, "^(?:super ?-?sets?|ss|giant sets?|tri-?sets?|circuit)\\s*\\d*\\s*[:\\-\u{2013}]\\s*", "")
        t = sub(t, "^(?:day|week|wk)\\s*\\d+\\s*[:\\-\u{2013}]\\s*(?=[a-z])", "")
        return sub(t, "^(?:[a-h][1-9]|[1-9][a-h]|[a-h](?=\\s*[.):]))\\s*[.):\\-]*\\s+(?=[a-z])", "")
    }

    // MARK: numbers

    static let words: [String: String] = ["one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10",
                                          "eleven": "11", "twelve": "12", "fifteen": "15", "twenty": "20"]
    /// A line's sets, reps and weights in the one way QuickNumbers reads.
    static func numbers(_ s: String) -> String {
        var t = s
        // "three sets of eight"
        for (w, n) in words where t.range(of: w, options: .caseInsensitive) != nil {
            t = sub(t, "\\b\(w)\\b(?=\\s*(?:sets?|reps?)\\b)", n)
            t = sub(t, "(?<=sets of |set of |sets x |\\dx|\\d x |for )\(w)\\b", n)
        }
        t = sub(t, "\\b(?:l\\s*/\\s*r|l\\s*&\\s*r|left\\s*/\\s*right|left and right|both sides|both legs|both arms)\\b", " ")
        // A decimal comma: "102,5 3x5", "7,5kg".
        t = sub(t, "(?<![\\d,.x])(\\d{2,3}),(5|25|75)(?=\\s+\\d+\\s*[x\u{00D7}*]\\s*\\d)", "$1.$2")
        t = sub(t, "(?<![^\\s])(\\d),(5|25|75)(?=\\s*\(unit)\\b)", "$1.$2")
        // "80kg x8 x8 x7": the reps of each set.
        while let r = t.range(of: "(?<=\\s)x\\d+(?:,?\\s+x\\d+)+(?![\\d.]|\\s*(?:\(unit)|x))", options: [.regularExpression, .caseInsensitive]) {
            let n = t[r].split(whereSeparator: { !$0.isNumber }).map(String.init)
            // Two of them, the last a few: "x8 x3" is three sets.
            if n.count == 2, let last = Int(n[1]), last <= 5, n[0] != n[1] { t.replaceSubrange(r, with: "\(n[1])x\(n[0])") }
            else { t.replaceSubrange(r, with: "x " + n.joined(separator: "/")) }
        }
        // Units glued to what follows: "60kgx10", "80kg: 8,8,7", "80kg - 3x8", "80 - 3x8".
        t = sub(t, "(?<=\\d)\\s*(\(unit))\\s*x\\s*(?=\\d)", "$1 x ")
        t = sub(t, "(\\d\\s*\(unit))\\s*[\\-\u{2013}\u{2014}:=]\\s*(?=\\d)", "$1 ")
        t = sub(t, "(\\d)\\s+[\\-\u{2013}\u{2014}]\\s+(?=\\d+\\s*(?:x|sets?\\b))", "$1 ")
        t = sub(t, "(\\d)\\s*:\\s+(?=\\d)", "$1 ")
        // Sets named after the reps, or before the weight.
        t = sub(t, "(\\d+)\\s*sets?\\s*(?:x|@|at|of|,|with)?\\s*(\(num)\\s*\(unit))\\s*(?:x|for|of|,)?\\s*(\\d+)(?!\\d)(?:\\s*reps?\\b)?", "$2 $1x$3")
        t = sub(t, "(?<![\\d.])(?:x\\s*)?(\\d+)\\s*reps?\\s*[,x(]?\\s*(?:for\\s+)?(\\d+)\\s*sets?\\b(?!\\s*(?:of|x|@\\s*\\d+\\s*x))\\)?", " $2x$1")
        t = sub(t, "\\s*x\\s*(\\d+)\\s*[,(]?\\s+\\(?(\\d+)\\s*sets?\\b\\)?(?!\\s*(?:of|x|,?\\s*\\d))", " $2x$1")
        t = sub(t, "(\\d+)\\s*sets?\\s*,\\s*(\\d+)\\s*reps?\\b", "$1x$2")
        // "8+8+7", and "80x8+3" (a set, a breath, three more).
        while let r = t.range(of: "(?<![\\d.])\\d+(?:\\s*\\+\\s*\\d+){2,}(?![\\d.]|\\s*\(unit)\\b)|(?<![\\dx.])\\d+\\+\\d+(?![\\d.]|\\s*\(unit)\\b)", options: [.regularExpression, .caseInsensitive]) {
            t.replaceSubrange(r, with: t[r].replacingOccurrences(of: "+", with: "/").replacingOccurrences(of: " ", with: ""))
        }
        t = sub(t, "(\\d{2,}(?:\\.\\d+)?\\s*\(unit)?\\s*x\\s*\\d{1,2})\\+(\\d{1,2})(?![\\d.]|\\s*\(unit)\\b)", "$1/$2")
        // A pair of dumbbells: "2x20kg 3x10", "2x20kg x 10".
        t = sub(t, "(?<![\\d.x])2\\s*x\\s*(\(num)\\s*\(unit))(?=\\s*,?\\s*(?:\\d+\\s*x\\s*\\d|x\\s*\\d))", "$1")
        // "100/5 100/5 105/3": weight and reps, when every pair can only be that.
        t = pairs(t, "/")
        // "60-10, 70-8": a range goes up, this goes down by more than half.
        t = pairs(t, "\\s*-\\s*")
        // "80,80,80 x 8": a weight for each set.
        if let g = groups("^([^\\d]*)((?:\\d{2,3}(?:\\.\\d+)?\\s*\(unit)?\\s*[,\\s]\\s*)+\\d{2,3}(?:\\.\\d+)?\\s*\(unit)?)\\s*x\\s*(\\d+(?:\\s*[,/]\\s*\\d+)*)$", t) {
            let w = weights(g[2]), r = g[3].split(whereSeparator: { !$0.isNumber }).map(String.init)
            if w.count > 1, heavy(w), r.count == 1 || r.count == w.count { t = g[1] + w.joined(separator: "/") + " x " + r.joined(separator: "/") }
        }
        return t
    }
    /// The weights of a list, each with the unit written on any of them.
    static func weights(_ s: String) -> [String] {
        let u = groups(unit, s)?[0] ?? ""
        return s.split(whereSeparator: { !$0.isNumber && $0 != "." }).map { String($0) + u }
    }
    /// Numbers too big to be reps.
    static func heavy(_ w: [String]) -> Bool { w.allSatisfy { (Double($0.filter { $0.isNumber || $0 == "." }) ?? 0) >= 20 } }
    /// Pairs joined by `sep` as "a x b", when the line after its words is all such pairs and each
    /// can only be a weight and its reps.
    static func pairs(_ s: String, _ sep: String) -> String {
        let one = "(\\d{2,3}(?:\\.\\d+)?)\(sep)(\\d{1,2})"
        guard let g = groups("^([^\\d]*)(\(one)(?:[,\\s]+\(one))*)$", s), let r = try? NSRegularExpression(pattern: one) else { return s }
        let body = g[2] as NSString
        let all = r.matches(in: g[2], range: NSRange(location: 0, length: body.length)).map { (body.substring(with: $0.range(at: 1)), body.substring(with: $0.range(at: 2))) }
        guard !all.isEmpty, all.allSatisfy({ (Double($0.0) ?? 0) >= 20 && (Double($0.0) ?? 0) >= (Double($0.1) ?? 0) * 2 }) else { return s }
        return g[1] + all.map { "\($0.0)x\($0.1)" }.joined(separator: ", ")
    }
    static let climbing = "^((?:\\d{2,3}(?:\\.\\d+)?\\s*\(unit)?[,/\\s]+){2,})([1-9]|10)x(\\d+)$"
    /// "60 80 100 3x5": several weights, then sets and reps: a set at each when the counts agree.
    static func climb(_ s: String) -> String {
        guard let g = groups(climbing, s) else { return s }
        let w = weights(g[1])
        return heavy(w) && (Int(g[2]) == w.count || g[2] == "1") ? w.joined(separator: "/") + "x" + g[3] : s
    }
    /// The same with another count: which set had which weight is not said.
    static func climbs(_ s: String) -> Bool { groups(climbing, s).map { heavy(weights($0[1])) && climb(s) == s } ?? false }

    // MARK: what needs the lift to be known

    /// Lifts counted in seconds.
    static func isHold(_ lift: String) -> Bool { has("plank|\\bhold|\\bhang\\b|l-sit|lever|planche|carry|isometric|wall sit", lift) }
    /// "1 min", "1:00" and "60s x 3" as seconds, sets first.
    static func holds(_ s: String) -> String {
        var t = s
        while let g = groups("(\\d+):(\\d{2})(?!\\d)", t) { t = t.replacingOccurrences(of: g[0], with: "\((Int(g[1]) ?? 0) * 60 + (Int(g[2]) ?? 0))s") }
        while let g = groups("(\(num))\\s*(?:mins?|minutes?)\\b(?:\\s*(\\d+)\\s*(?:s|secs?|seconds?)\\b)?", t) {
            t = t.replacingOccurrences(of: g[0], with: "\(Whole.int((Double(g[1]) ?? 0) * 60) + (Int(g[2]) ?? 0))s")
        }
        return sub(t, "(?<![\\dx])(\\d+)\\s*(?:s|secs?|seconds?)\\s*x\\s*(\\d+)(?!\\d|\\s*(?:s|\(unit))\\b)", "$2x$1s")
    }
    /// A bare "@8" that can be an effort (5 to 10).
    static let atEffort = "@\\s*(10|[5-9](?:\\.5)?)(?![\\d.x/]|\\s*(?:kg|kilo|lb|pound|x|/))"
    /// "20kg each side": plates, not the whole weight.
    static let eachSide = "(?<![x\\d.])\\d+(?:\\.\\d+)?\\s*(?:\(unit)\\s*(?:plates?\\s*)?(?:each|per|a|/)\\s*side|(?:each|per|a|/)\\s*side(?=\\s*,?\\s*\\d+\\s*x\\s*\\d))"
    /// "-20kg" on a pull-up: help, not weight.
    static let assisted = "(?<![\\w.)])[\\-\u{2212}]\\d+(?:\\.\\d+)?\\s*(?:\(unit)\\b|(?=\\s+\\d+\\s*x\\s*\\d))|\\bassist"
}
