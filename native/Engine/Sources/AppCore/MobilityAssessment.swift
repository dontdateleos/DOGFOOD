import Foundation
import Engine
import StoreCore

/* Build › Body › Mobility's assessment (index.html renderMobilityAssessment and its save). The
   section head says where you stand and offers "Take the test" or "Retest"; the sheet is eleven
   lanes, one open at a time with its rungs, "None of these yet" scoring 0. Rating one moves on to
   the next domain not yet rated. The knee-to-wall distances set the Ankles rung. A rise of two
   rungs or more on a domain rated before must be held to confirm. Saving writes the assessment,
   a dated copy, and the knee-to-wall record. */
public struct MobilityAssessment {
    public static let reassessDays = 42
    public static let jumpWarnRungs = 2
    public static let note = "Rate these at about the same time each day. For your spine, wait two hours after waking, because it\u{2019}s stiffer first thing."
    public static let ktwHelp = "Barefoot, toes against a wall, heel down. Move your foot back until your knee only just touches the wall without the heel lifting, then measure toe to wall in cm. Test each side."

    public struct Draft: Equatable {
        public var scores: [String: Int]
        /// The open lane; -1 with none open.
        public var step = 0
        public var ktwL: Double? = nil, ktwR: Double? = nil
        /// Ankles as rated before a distance typed here set it, to go back to when the boxes are cleared.
        var ankles: Int? = nil, anklesSet = false
    }
    public struct Lane: Equatable {
        public var domain: String, name: String
        public var cells: Int, score: Int?
        /// The statement ticked ("Not yet" for 0), blank when unrated or open.
        public var at: String
        public var open: Bool
        public var spoken: String
    }

    public let domains: [String]
    public let tests: [String: [String]]
    /// The head: "5 of 11 domains assessed", or what is stale.
    public let summary: String
    /// "Take the test" or "Retest".
    public let label: String
    /// The scores saved on this scale (none when the scale changed).
    public let saved: [String: Int]
    let day: AppDay, savedKTW: (l: Double?, r: Double?)

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        self.day = day
        domains = content.planConstants["MOBILITY_DOMAINS"].strs
        var t: [String: [String]] = [:]
        for d in domains { t[d] = content.planLibraries["MOBILITY_DOMAIN_TESTS"][d].strs }
        tests = t
        let existing = records.object("settings:mobilityAssessment")
        let outdated = existing != nil && existing?.number("scaleVersion") != Warmup.mobilityScaleVersion
        var sc: [String: Int] = [:]
        if !outdated, let s = existing?.object("scores") { for m in s { if let n = s.number(m.key) { sc[m.key] = Whole.int(n) } } }
        saved = sc
        let assessed = domains.filter { sc[$0] != nil }.count
        var age: Int? = nil
        if let lu = existing?.string("lastUpdated"), let a = Day.number(lu), let b = Day.number(day.today), b - a >= 0 { age = b - a }
        if outdated { summary = "The levels changed \u{2014} worth running through them again" }
        else if assessed == 0 { summary = "Not assessed yet \u{2014} tick what you can do in each area" }
        else if let a = age, a >= Self.reassessDays { summary = "Last rated \(Self.stamp(existing?.string("lastUpdated") ?? "")) \u{2014} worth re-testing" }
        else { summary = "\(assessed) of \(domains.count) domains assessed" }
        label = assessed == 0 ? "Take the test" : "Retest"
        let k = records.object("settings:kneeToWall")
        savedKTW = (k?.number("l"), k?.number("r"))
    }

    /// The draft as the sheet opens: the saved scores, the first lane open, the saved distances.
    public var draft: Draft { Draft(scores: saved, step: 0, ktwL: savedKTW.l, ktwR: savedKTW.r) }

    static let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    /// stamp: "08 MAY".
    static func stamp(_ date: String) -> String {
        let p = date.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return "" }
        return String(format: "%02d ", p[2]) + months[p[1] - 1]
    }
    static func cap(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    public func lanes(_ d: Draft) -> [Lane] {
        domains.enumerated().map { i, dom in
            let t = tests[dom] ?? [], score = d.scores[dom]
            let at = score.map { $0 == 0 ? "Not yet" : ($0 - 1 < t.count ? t[$0 - 1] : "") } ?? ""
            let spoken = "\(Self.cap(dom)), \(score == 0 ? "none of these yet" : score != nil ? "rated \(score!) of \(t.count)" : "not rated")"
            return Lane(domain: dom, name: Self.cap(dom), cells: t.count, score: score, at: i == d.step ? "" : at, open: i == d.step, spoken: spoken)
        }
    }

    /// "Tick the last one you can do · 5 of 11 rated".
    public func count(_ d: Draft) -> String {
        "Tick the last one you can do \u{00B7} \(domains.filter { d.scores[$0] != nil }.count) of \(domains.count) rated"
    }

    /// A lane tapped: it opens, or closes when it was the open one.
    public func open(_ d: Draft, _ i: Int) -> Draft {
        var d = d
        d.step = i == d.step ? -1 : max(0, min(domains.count - 1, i))
        return d
    }

    /// A rung of the open lane tapped (0 is "None of these yet"). Tapping the rung it is on clears
    /// the domain; otherwise it is rated and the next domain not rated opens (wrapping), or none.
    public func rate(_ d: Draft, _ level: Int) -> Draft {
        guard d.step >= 0, d.step < domains.count else { return d }
        var d = d
        let dom = domains[d.step]
        if d.scores[dom] == level { d.scores[dom] = nil; return d }
        d.scores[dom] = level
        let n = domains.count, idx = d.step
        let next = domains.indices.filter { d.scores[domains[$0]] == nil }
            .sorted { (($0 - idx + n) % n) < (($1 - idx + n) % n) }.first
        d.step = next ?? -1
        return d
    }

    /// A knee-to-wall field changed: 0 to 30 cm, and the weaker side sets the Ankles rung.
    public func setKTW(_ d: Draft, left: Bool, _ text: String) -> Draft {
        var d = d
        let v = Self.parseFloat(text).map { max(0, min(30, $0)) }
        if left { d.ktwL = v } else { d.ktwR = v }
        if let r = Self.ktwRung(d) {
            if !d.anklesSet { d.ankles = d.scores["ankles"]; d.anklesSet = true }
            d.scores["ankles"] = r
        } else if d.anklesSet { d.scores["ankles"] = d.ankles; d.anklesSet = false }
        return d
    }
    /// parseFloat: the leading number of the text, nil when there is none.
    static func parseFloat(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        var end = t.startIndex, best: Double? = nil
        while end < t.endIndex {
            end = t.index(after: end)
            if let v = Double(t[t.startIndex..<end]), v.isFinite { best = v }
        }
        return best
    }
    /// ktwRung: 10 cm or more is rung 4, 5 is 3, over 0 is 2, else 1.
    public static func ktwRung(_ d: Draft) -> Int? {
        guard let w = [d.ktwL, d.ktwR].compactMap({ $0 }).min() else { return nil }
        return w >= 10 ? 4 : w >= 5 ? 3 : w > 0 ? 2 : 1
    }
    public static func ktwReadout(_ d: Draft) -> String {
        let v = [d.ktwL, d.ktwR].compactMap { $0 }
        guard let w = v.min() else { return "Enter a distance and the Ankles rating follows it." }
        var t = "Weaker side \(JS.str(w)) cm \u{2014} Ankles set to rung \(ktwRung(d)!)."
        if let l = d.ktwL, let r = d.ktwR, abs(l - r) >= 2 { t += " Sides differ by \(JS.str(abs(l - r))) cm." }
        return t
    }
    static func field(_ v: Double?) -> String { v.map { JS.str($0) } ?? "" }
    public static func ktwText(_ d: Draft, left: Bool) -> String { field(left ? d.ktwL : d.ktwR) }

    /// mobilityRungJumps, named: "Spine 2 → 4". Nil when nothing jumped.
    public func jumps(_ d: Draft) -> String? {
        let j = domains.filter { dom in
            guard let p = saved[dom], let n = d.scores[dom] else { return false }
            return n - p >= Self.jumpWarnRungs
        }
        guard !j.isEmpty else { return nil }
        return j.map { "\(Self.cap($0)) \(saved[$0]!) \u{2192} \(d.scores[$0]!)" }.joined(separator: ", ")
    }
    public static func jumpText(_ named: String) -> String {
        "\(named). Range usually moves about one rung across four to six weeks, and the rating picks how hard the loaded movement is, not just how much of it \u{2014} so a jump this size prescribes a harder variant straight away. Hold Save to confirm it, or step it back and let the next retest carry it."
    }
    public static func notSavedText(_ named: String) -> String {
        "Not saved. \(named) is still ticked \u{2014} adjust it, or hold Save to confirm."
    }

    /// The save: the knee-to-wall record (when a distance is set) and its dated copy, then the
    /// assessment in the domains' order and its dated copy.
    public func save(_ d: Draft) -> [(key: String, value: JSONValue?)] {
        let t = day.today
        var out: [(key: String, value: JSONValue?)] = []
        if d.ktwL != nil || d.ktwR != nil {
            let rec = JSONValue.object(JSONObject([("l", d.ktwL.map { .number($0) } ?? .null), ("r", d.ktwR.map { .number($0) } ?? .null), ("date", .string(t))]))
            out.append(("settings:kneeToWall", rec)); out.append(("ktwHist:\(t)", rec))
        }
        var sc = JSONObject()
        for dom in domains { if let s = d.scores[dom] { sc[dom] = .number(s) } }
        let v = Warmup.mobilityScaleVersion
        out.append(("settings:mobilityAssessment", .object(JSONObject([("scores", .object(sc)), ("lastUpdated", .string(t)), ("scaleVersion", .number(v))]))))
        out.append(("mobilityAssessHist:\(t)", .object(JSONObject([("scores", .object(sc)), ("date", .string(t)), ("scaleVersion", .number(v))]))))
        return out
    }
}
