import Foundation

/* How much of a set each muscle gets from a lift (2026-12-25, the owner's rule). A full set for a
   muscle the lift is for, half for a strong helper, a quarter for a small one; several muscles can
   take a full set from one lift, and the shares are not made to add up to one.
   From the research: helpers at half fit muscle growth best (Pelland 2024, 67 studies); squats
   grow glutes and adductors and not hamstrings (Kubo 2019); hip thrusts grow glutes as squats do
   and thighs little (Plotkin 2023); pressing grows triceps less than direct work (Brandao 2020).
   The quarter level, both deadlift rows, lunges, dips, rear delts and forearms are judgement.
   A lift is known by its name first (so a typed one counts too), then by the list's own main and
   second muscle. What is shown reads this (Muscles, Plan's weekly aim, the coach's summary), and
   since 2026-12-26 so do the planner's weekly minimums, so a muscle the page shows as short is one
   the planner tops up. The planner still chooses which lift on the list's main and second muscle. */
public enum MuscleCredit {
    public typealias Share = (area: String, part: Double)

    private static let q = "quads_knees", g = "glutes", h = "hamstrings", ad = "adductors", lb = "lower_back", ub = "thoracic"
    private static let ch = "chest", sh = "shoulders", sd = "side_delts", rd = "rear_delts", bi = "biceps", tr = "triceps", fa = "forearms", co = "core", ca = "calves"

    /// By name, first match wins: the more particular lift before the family it belongs to.
    private static let rules: [(String, [Share])] = [
        // Not what their words suggest.
        ("sprint|toe curl|jefferson|calf|reverse nordic|planche|hindu|pallof|woodchop|landmine rotation|rotational|slam|rollout|plank|dead bug|bird dog|chin tuck|push.?up plus|scap", []),
        // Legs: knee-led.
        ("leg extension|sissy|spanish squat|decline squat", [(q, 1)]),
        ("leg press|hack squat", [(q, 1), (g, 0.5), (ad, 0.25)]),
        ("jump|hop\\b|bound|depth drop|drop landing|pogo", []),
        ("sumo.*squat", [(q, 1), (ad, 1), (g, 0.5)]),
        ("lateral lunge|side lunge|cossack", [(q, 1), (ad, 1), (g, 0.5)]),
        ("atg split squat", [(q, 1), (g, 0.5), (ad, 0.25)]),
        ("split squat|lunge|step.?up", [(q, 1), (g, 1), (ad, 0.5)]),
        ("goblet squat|pistol|bodyweight squat|air squat", [(q, 1), (g, 0.5), (ad, 0.5), (co, 0.25)]),
        ("squat", [(q, 1), (g, 0.5), (ad, 0.5), (lb, 0.25), (co, 0.25)]),
        // Legs: hip-led.
        ("single.leg (rdl|romanian)", [(h, 1), (g, 1), (lb, 0.25)]),
        ("good morning", [(h, 1), (g, 1), (lb, 0.5)]),
        ("romanian|\\brdl\\b|stiff.leg", [(h, 1), (g, 1), (lb, 0.5), (ub, 0.25), (fa, 0.25)]),
        ("sumo deadlift", [(g, 1), (ad, 0.5), (h, 0.5), (q, 0.5), (lb, 0.5), (ub, 0.25), (fa, 0.25)]),
        ("trap bar deadlift|hex bar deadlift", [(g, 1), (q, 0.5), (h, 0.5), (lb, 0.5), (ub, 0.25), (fa, 0.25)]),
        ("rack pull", [(lb, 1), (g, 0.5), (h, 0.5), (ub, 0.5), (fa, 0.25)]),
        ("deadlift", [(g, 1), (h, 0.5), (lb, 0.5), (q, 0.25), (ub, 0.25), (fa, 0.25)]),
        ("hip thrust|glute bridge", [(g, 1), (h, 0.25), (q, 0.25)]),
        ("glute kickback|cable kickback|donkey kick", [(g, 1)]),
        ("reverse hyper", [(lb, 1), (g, 0.5), (h, 0.5)]),
        ("back extension|hyperextension", [(lb, 1), (g, 0.5), (h, 0.5)]),
        ("superman|sorensen", [(lb, 1), (g, 0.25)]),
        ("sliding leg curl|nordic", [(h, 1), (g, 0.25)]),
        ("leg curl|hamstring curl", [(h, 1)]),
        ("snatch", [(g, 1), (h, 0.5), (q, 0.5), (ub, 0.5), (sh, 0.25), (lb, 0.25)]),
        ("clean|high pull|scoop toss", [(g, 1), (h, 0.5), (q, 0.5), (ub, 0.5), (lb, 0.25)]),
        ("swing", [(g, 1), (h, 0.5), (lb, 0.25), (fa, 0.25)]),
        // Pushing (rear delts first: a reverse fly is not a fly).
        ("pull.?apart|reverse fly|rear.delt (fly|raise)", [(rd, 1), (ub, 0.25)]),
        ("close.grip.*(bench|press|push)|diamond", [(tr, 1), (ch, 0.5), (sh, 0.5)]),
        ("bench dip", [(tr, 1), (sh, 0.5), (ch, 0.25)]),
        ("skull.?crusher|pushdown|triceps? (extension|kickback|press)|overhead extension", [(tr, 1)]),
        ("handstand|pike push", [(sh, 1), (tr, 0.5), (sd, 0.5)]),
        ("overhead press|shoulder press|military press|push press|jerk|arnold|landmine press|z press", [(sh, 1), (tr, 0.5), (sd, 0.5), (ch, 0.25)]),
        ("incline.*(press|bench|push)", [(ch, 1), (sh, 0.5), (tr, 0.5)]),
        ("\\bdips?\\b", [(ch, 1), (tr, 0.5), (sh, 0.5)]),
        ("push.?up|press.?up", [(ch, 1), (sh, 0.5), (tr, 0.5), (co, 0.25)]),
        ("bench|chest press|floor press|chest pass", [(ch, 1), (sh, 0.5), (tr, 0.5)]),
        ("\\bfl(y|ye|yes)\\b|crossover|pec deck", [(ch, 1), (sh, 0.25)]),
        // Pulling.
        ("face pull", [(rd, 1), (ub, 0.5)]),
        ("rear.delt row", [(rd, 1), (ub, 0.5), (bi, 0.5)]),
        ("upright row", [(sd, 1), (ub, 0.5), (bi, 0.25)]),
        ("shrug", [(ub, 1), (fa, 0.25)]),
        ("chin.?up", [(ub, 1), (bi, 1), (rd, 0.25), (fa, 0.25)]),
        ("pull.?up|pulldown|pull.down|muscle.?up|front lever|back lever", [(ub, 1), (bi, 0.5), (rd, 0.25), (fa, 0.25)]),
        ("barbell row|bent.over row|pendlay|t.bar row", [(ub, 1), (bi, 0.5), (rd, 0.5), (fa, 0.25), (lb, 0.25)]),
        ("\\brow\\b", [(ub, 1), (bi, 0.5), (rd, 0.5), (fa, 0.25)]),
        // Arms and carries.
        ("hammer curl|reverse curl", [(bi, 1), (fa, 0.5)]),
        ("wrist curl", [(fa, 1)]),
        ("curl", [(bi, 1), (fa, 0.25)]),
        ("suitcase carry", [(co, 1), (fa, 0.5)]),
        ("farmer", [(fa, 1), (co, 0.5), (ub, 0.5)]),
    ]

    /// The shares of one set of a lift, biggest first. `area` and `second` are the list's main and
    /// second muscle (what the session saved, or what its name found), used when no rule names it.
    public static func shares(name: String, area: String, second: String) -> [Share] {
        // The planner asks thousands of times a plan: a name's rule is found once and kept.
        let key = name + "|" + area + "|" + second
        lock.lock(); let hit = cache[key]; lock.unlock()
        if let hit { return hit }
        let out = find(name: name, area: area, second: second)
        lock.lock(); cache[key] = out; lock.unlock()
        return out
    }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: [Share]] = [:]
    private static func find(name: String, area: String, second: String) -> [Share] {
        let n = name.lowercased().replacingOccurrences(of: "[\u{2010}-\u{2015}-]", with: " ", options: .regularExpression)
        for (re, s) in rules where n.range(of: re, options: .regularExpression) != nil {
            if s.isEmpty { break }
            return s
        }
        var out: [Share] = []
        if !area.isEmpty { out.append((area, 1)) }
        if !second.isEmpty, second != area { out.append((second, 0.5)) }
        return out
    }

    /// "Full: quads. Half: glutes, adductors. Quarter: lower back, core.": for a coach, or a row.
    public static func words(_ s: [Share], name: (String) -> String) -> String {
        [(1.0, "Full"), (0.5, "Half"), (0.25, "Quarter")].compactMap { lvl, w in
            let a = s.filter { $0.part == lvl }.map { name($0.area).lowercased() }
            return a.isEmpty ? nil : w + ": " + a.joined(separator: ", ")
        }.joined(separator: ". ")
    }
}
