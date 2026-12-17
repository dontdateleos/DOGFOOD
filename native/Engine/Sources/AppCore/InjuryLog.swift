import Foundation
import Engine
import StoreCore

/* Logging an injury (the old app's #injurySheet and addInjury), reached from the log sheet's
   Hurt something: where, when, how bad (1–10 on a wheel), the kind, the movement that hurts and
   how easily it flares. Saved as injury:<id>; then the plan from today on is checked against it
   and the swaps are offered (offerInjuryPlanUpdate), each changed day getting its mirror. */
public enum InjuryLog {
    /// The areas to tap (#injuryAreaPick).
    public static let areas = ["Knee", "Shoulder", "Lower back", "Hip", "Hamstring", "Calf / Achilles", "Ankle / foot", "Elbow / wrist", "Neck"]
    public static let types: [(v: String, label: String)] = [("general", "General"), ("tendinopathy", "Tendinopathy"), ("sprain_strain", "Sprain or strain")]
    public static let movements: [(v: String, label: String)] = [("", "Nothing in particular"), ("squat", "Squatting"), ("hinge", "Hinging \u{2014} deadlifts, RDLs"),
                                                                 ("push", "Pressing"), ("pull", "Pulling \u{2014} rows, pull-ups"), ("isolation", "Only single-joint work")]
    public static let irritabilities: [(v: String, label: String)] = [("low", "Rarely, under load"), ("moderate", "With heavier load"), ("high", "Easily \u{2014} best not loaded directly")]
    /// The bands under the questions, as the sheet lists them.
    public static let bands: [(key: String, what: String)] = [("6\u{2013}10", "swaps the lift out"), ("3\u{2013}5", "20% lighter, easy reps"), ("0\u{2013}2", "as planned")]
    /// INJURY_TYPE_HALFLIFE_DEFAULT.
    static let halfLife: [String: Double] = ["general": 14, "tendinopathy": 45, "sprain_strain": 10]

    public struct Form: Equatable {
        public var part = ""
        public var date: String
        public var severity = ""
        public var type = "general"
        public var movement = ""
        public var irritability = "low"
        public init(today: String) { date = today }
    }

    /// addInjury: the record, or what to say when it is refused.
    public static func save(_ f: Form, today: String, nowMs: Double) -> (writes: [RecordWrite], error: String?) {
        let part = f.part.trimmingCharacters(in: .whitespacesAndNewlines)
        if part.isEmpty { return ([], "Enter a body part") }
        guard let sev = Double(f.severity.trimmingCharacters(in: .whitespaces)), sev.isFinite else { return ([], "Enter a severity (1-10)") }
        if f.date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil { return ([], "Pick a date first") }
        if f.date > today { return ([], "That day has not happened yet") }
        let id = JS.str(nowMs)
        let rec = JSONObject([("id", .string(id)), ("part", .string(part)), ("type", .string(f.type)), ("date", .string(f.date)),
                              ("initialSeverity", .number(sev)), ("movement", .string(f.movement)), ("irritability", .string(f.irritability)),
                              ("halfLife", .number(halfLife[f.type] ?? 14)), ("notes", .string("")), ("resolved", .bool(false))])
        return ([("injury:\(id)", .object(rec))], nil)
    }

    /// offerInjuryPlanUpdate: what the sheet says and lists, and the writes Update makes.
    public struct Offer: Equatable {
        public let id = UUID()
        /// "3 planned lifts load your knee. Swap two for safer ones?"
        public let text: String
        /// Each change: "Back Squat → Leg Press" (or ": lighter (−20%)", "→ left out") and its day, "Thu 18".
        public let lines: [(what: String, day: String)]
        /// "And 2 more days."
        public let more: String?
        /// Swaps needing a yes (0: the lifts only go lighter, and the button is Got it).
        public let swaps: Int
        public let writes: [RecordWrite]
        public static func == (a: Offer, b: Offer) -> Bool { a.id == b.id }
        public var button: String { swaps > 0 ? "Update \(swaps) lift\(swaps == 1 ? "" : "s")" : "Got it" }
        public var appliedToast: String { "\(swaps) lift\(swaps == 1 ? "" : "s") swapped" }
        public static let notNowToast = "Injury logged \u{00B7} plan unchanged"
        public static let gotItToast = "Injury logged \u{00B7} lifts go lighter"
    }
    /// nil: nothing in the plan changes ("Injury logged · nothing in your plan needs to change").
    public static let nothingToast = "Injury logged \u{00B7} nothing in your plan needs to change"

    public static func offer(part: String, records: RecordBag, content: EngineContent, today: String) -> Offer? {
        let p = PlanBridge.planner(records, content: content, today: today)
        let changes = p.injuryPlanChanges()
        let all = changes.reduce(0) { $0 + $1.swaps.count }
        let n = changes.reduce(0) { $0 + $1.swaps.filter { !$0.lighter }.count }
        guard all > 0 else { return nil }
        let word = n == 1 ? "one" : "\(n)"
        let text = "\(all) planned lift\(all == 1 ? "" : "s") load your \(part.isEmpty ? "injury" : part)." + (n > 0 ? " Swap \(word) for safer \(n == 1 ? "one" : "ones")?" : "")
        var lines: [(String, String)] = []
        for c in changes.prefix(8) {
            for s in c.swaps { lines.append((s.from + (s.lighter ? ": lighter (\u{2212}20%)" : " \u{2192} " + (s.to ?? "left out")), dayWords(c.date))) }
        }
        // A day that only goes lighter is written back as it stands: no change.
        var w: [RecordWrite] = []
        for c in changes { if let v = PlanBridge.json(c.block) { w.append((c.key, v)) } }
        return Offer(text: text, lines: lines, more: changes.count > 8 ? "And \(changes.count - 8) more days." : nil, swaps: n,
                     writes: LogSheet.withMirrors(w, records: records).filter { records[$0.key] != $0.value })
    }

    /// "Thu 18".
    static func dayWords(_ d: String) -> String {
        guard let n = Day.number(d) else { return d }
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let wd = ((n + 4) % 7 + 7) % 7   // day 0 (1970-01-01) was a Thursday
        return "\(names[wd]) \(Int(d.suffix(2)) ?? 0)"
    }
}
