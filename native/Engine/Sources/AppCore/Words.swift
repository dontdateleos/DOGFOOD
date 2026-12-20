import Foundation

/* ONE WORD FOR ONE THING (docs/swift/WORDS.md). Lines written by the old app and kept in storage
   (an auto-adjust note, say) used older words; they are put into today's words as they are shown. */
public enum Words {
    static let swaps: [(String, String)] = [
        ("Readiness", "Charge"), ("readiness", "Charge"), ("recovery is down", "Charge is down"),
        ("Recovery score", "Charge"), ("recovery score", "Charge"),
        ("Consider a deload week", "Time for an easy week?"), ("Hurt something", "Log an injury"),
        ("Deload next week", "Easy week next"), ("a deload", "an easy week"), ("Deload week", "Easy week"), ("deload week", "easy week"), ("Deload", "Easy week"), ("deload", "easy week"),
    ]
    /// A stored line in today's words: "Readiness low" is "Charge low".
    public static func stored(_ s: String) -> String {
        swaps.reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Names that keep their capital inside a sentence-case title.
    static let proper: Set<String> = ["Romanian", "Bulgarian", "Copenhagen", "Nordic", "Turkish", "Jefferson", "Zercher", "Pallof",
                                      "Cossack", "Arnold", "Apple", "Health", "Charge", "Uptempo", "Oura", "Garmin", "Russian", "Spanish"]
    /// Sentence case for a name: "Deep Squat" is "Deep squat"; acronyms, numbers and proper names stay.
    public static func sentence(_ s: String) -> String {
        var first = true
        return s.split(separator: " ", omittingEmptySubsequences: false).map { w -> String in
            let word = String(w)
            defer { if !word.isEmpty { first = false } }
            if proper.contains(word) { return word }
            // Only plain capitalised words ("Squat", "Single-Leg"); "RDL", "L3", "McGill" stay.
            let lead = first
            return word.split(separator: "-", omittingEmptySubsequences: false).enumerated().map { i, p -> String in
                let part = String(p)
                guard !(lead && i == 0), part.count >= 2, let c = part.first, c.isUppercase, part.dropFirst().allSatisfy({ $0.isLowercase }) else { return part }
                return part.lowercased()
            }.joined(separator: "-")
        }.joined(separator: " ")
    }
}
