import Foundation

extension Plan {
    /// Lifts that are the same movement done two ways: one of each a session.
    static let liftFamilies: [(String, String)] = [
        ("rear", "reverse fly|rear delt (fly|raise)|pull ?apart|face pull"), ("bridge", "hip thrust|glute bridge"),
        ("split squat", "split squat|lunge|step up"), ("leg curl", "leg curl|nordic"), ("rdl", "romanian|\\brdl\\b|stiff leg|good morning"),
        ("calf", "calf raise"), ("side raise", "lateral raise"), ("pull-up", "pull up|chin up|pulldown"),
        ("press", "bench press|chest press|floor press"), ("push-up", "push up"), ("overhead", "overhead press|shoulder press|landmine press|arnold"),
        ("row", "\\brow\\b"), ("fly", "\\bfly\\b|crossover|pec deck"), ("squat", "squat|leg press"),
        ("hammer", "hammer curl"), ("curl", "curl"), ("pushdown", "pushdown"), ("extension", "extension|skull ?crusher"), ("side plank", "side plank|copenhagen"), ("leg raise", "leg raise|knee raise"),
    ]
    static func liftFamily(_ name: String) -> String? {
        let n = PlanRX.replace("[\\u2010-\\u2015-]", name.lowercased(), " ")
        if n.contains("wrist") { return nil }
        return liftFamilies.first { PlanRX.test($0.1, n) }?.0
    }
}
