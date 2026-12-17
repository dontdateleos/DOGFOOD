import Foundation
import Engine
import StoreCore

/* Settings › About: "Why the score moved" and "What the score is made of" (renderScoreSamples,
   renderLearnedWeights, renderSettingsSummaries). Readouts for checking the engine.

   Why the score moved: every time today's score is worked out, the inputs that decide it are
   kept as a sample (recordScoreSample), one row per change, sixty at most, for the day; each
   time the number shown moves, a row says when, from what to what, and the first reason. The
   samples are this phone's own (the old app keeps them as scoreLog:<day>, which the import
   drops), so the app keeps them in its own preferences. */
public enum ScoreReadouts {
    public static let logMax = 60, keepDays = 7

    // MARK: what the score is made of

    public struct WeightRow: Equatable {
        public var key: String, label: String
        public var pct: Int
        /// "up", "down" or "level" since the start (more than 5% either way).
        public var delta: String
        /// Where the bar starts and ends, out of 100 against the largest weight.
        public var fromPct: Int, toPct: Int
        public var arrow: String { delta == "up" ? "\u{2191}" : delta == "down" ? "\u{2193}" : "\u{2013}" }
    }
    public struct Weights: Equatable {
        /// nil: starting weights.
        public var rows: [WeightRow]?
        public var note: String
        /// The row's line in About.
        public var summary: String
    }

    /// The parts the score is made of, in the app's order (HRV is off, so its parts are not shown).
    static var keys: [String] { Readiness.keys.filter { !$0.hasPrefix("hrv") } }

    public static func weights(_ inp: SignalInputs, today: String, labels: [String: String]) -> Weights {
        let st = Readiness.learnState(asOf: today, inp)
        guard let L = st.learned else {
            return Weights(rows: nil, note: "Starting weights. They tune to you after about a dozen sessions (\(st.n) so far).", summary: "starting weights")
        }
        let prior = Readiness.prior
        let ceiling = keys.map { max(L.weights[$0] ?? 0, prior[$0]!) }.max() ?? 1
        let c = ceiling == 0 ? 1 : ceiling
        let rows = keys.map { k -> WeightRow in
            let now = L.weights[k] ?? 0, p = prior[k]!
            let delta = now > p * 1.05 ? "up" : now < p * 0.95 ? "down" : "level"
            return WeightRow(key: k, label: labels[k] ?? k, pct: Int(JS.round(now * 100)), delta: delta,
                             fromPct: max(1, Int(JS.round(p / c * 100))), toPct: max(1, Int(JS.round(now / c * 100))))
        }
        return Weights(rows: rows, note: "Tuned to you from \(L.n) session\(L.n == 1 ? "" : "s"). Each part moves slowly.",
                       summary: "learned from \(L.n) session\(L.n == 1 ? "" : "s")")
    }

    // MARK: why the score moved

    /// +x.toFixed(n)
    static func fixed(_ x: Double, _ n: Int) -> JSONValue { .number(Double(String(format: "%.\(n)f", x)) ?? x) }

    /// The sample recordScoreSample keeps for today's computation (without at and load).
    public static func sample(_ sr: Readiness.Result, today: String) -> JSONObject {
        var o = JSONObject()
        o["for"] = .string(today)
        o["shown"] = .number(sr.percentile ?? sr.score)
        o["raw"] = fixed(sr.raw, 4)
        o["pct"] = sr.percentile.map { .number($0) } ?? .null
        o["gate"] = fixed(sr.gate, 3)
        o["gated"] = sr.gateReason.map { .string($0) } ?? .null
        o["present"] = fixed(sr.weightPresent, 3)
        o["complete"] = fixed(sr.completeness, 3)
        o["mature"] = fixed(sr.maturity, 3)
        o["avail"] = .bool(sr.available)
        o["learnedN"] = sr.learned.map { .number($0.n) } ?? .null
        if let l = sr.learned {
            let sum = Readiness.keys.reduce(0.0) { $0 + (l.weights[$1] ?? 0) }
            o["wsum"] = fixed(sum, 4)
        } else { o["wsum"] = .null }
        return o
    }

    /// recordScoreSample: the samples with this one added, or nil when it says nothing new (the
    /// same as the one before, apart from when it was taken). Sixty at most.
    public static func record(_ samples: [JSONObject], _ s: JSONObject, atMs: Double, load: String) -> [JSONObject]? {
        var row = s
        row["at"] = .number(atMs)
        if let last = samples.last, row.keys.allSatisfy({ $0 == "at" || last[$0] == row[$0] }) { return nil }
        row["load"] = .string(load)
        var out = samples + [row]
        if out.count > logMax { out.removeFirst(out.count - logMax) }
        return out
    }

    static let why: [(String, String)] = [
        ("raw", "Your data changed"), ("gate", "A check on your data changed"), ("gated", "A check on your data changed"),
        ("present", "New readings came in"), ("complete", "More of recent weeks is filled in"), ("mature", "More days to compare with"),
        ("avail", "Enough data to score"), ("learnedN", "Learned from another session"), ("wsum", "How the parts are weighed changed"),
    ]

    public struct Move: Equatable { public var when: String; public var what: String }

    /// renderScoreSamples: newest first; none when the score has not changed today.
    public static func moves(_ samples: [JSONObject], timeZone: TimeZone) -> [Move] {
        guard samples.count >= 2 else { return [] }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        func r(_ v: JSONValue?) -> String {
            guard let d = v?.lenientNumber, v != .null else { return "\u{2013}" }
            return JS.str(JS.round(d))
        }
        var rows: [Move] = []
        for i in 1..<samples.count {
            let a = samples[i - 1], b = samples[i]
            if a["shown"] == b["shown"] { continue }
            var said: [String] = []
            for (k, w) in why where a[k] != b[k] && !said.contains(w) { said.append(w) }
            let at = Date(timeIntervalSince1970: (b["at"]?.lenientNumber ?? 0) / 1000)
            let c = cal.dateComponents([.hour, .minute], from: at)
            let t = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
            rows.append(Move(when: "\(t) \u{00B7} \(r(a["shown"])) \u{2192} \(r(b["shown"]))",
                             what: said.isEmpty ? "How it is worked out changed" : said[0] + (said.count > 1 ? " and \(said.count - 1) more" : "")))
        }
        return rows.reversed()
    }

    /// The row's line in About: "steady" or "2 changes".
    public static func summary(_ samples: [JSONObject]) -> String {
        let n = samples.indices.filter { $0 > 0 && samples[$0]["shown"] != samples[$0 - 1]["shown"] }.count
        return n == 0 ? "steady" : "\(n) change\(n == 1 ? "" : "s")"
    }
}
