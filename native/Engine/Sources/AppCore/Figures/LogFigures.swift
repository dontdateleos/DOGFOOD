import Foundation
import Engine

/* Where the log sheet shows the exercise figures, as the web does:
   - the lift being logged: a large figure at the top of its card (lf-hero), moving;
   - How to: a larger one at the top of the sheet;
   - the warm-up and cool-down rows: a small one at the row's end, on every row that has one
     (the web hid them all when a single row had none). */
extension LogSheet {
    /// The figure for each warm-up row (in stage order).
    public func warmupFigures(_ t: Figures.Tables) -> [String?] {
        Warmup.warmupLines(today.warmupDay(), content: today.content.warmup).map { Self.rowFigure($0, t) }
    }
    /// The figure for each cool-down row.
    public func cooldownFigures(_ t: Figures.Tables) -> [String?] {
        Warmup.cooldownLines(today.warmupDay(), content: today.content.warmup).map { Self.rowFigure($0, t) }
    }
    /// Rows the web never drew, by words, and the drawing that shows the same move. A move with no
    /// true drawing (a bear hover, a bear crawl) stays bare.
    static let rowWords: [(String, String)] = [
        ("squat rest on a low box|squat to a box", "d_deepsq"),
        // The standing stretch (2026-12-26). Before, these showed the all-fours figure, which is not a quad stretch.
        ("quad stretch|\\bquads? \\d", "d_quad_stand"),
        ("wrist prep", "d_wrist_rock"),
        ("walk-out to plank", "d_inchworm"),
        ("hollow hold", "d_hollow"),
        ("monster walk", "d_band_walk"),
    ]
    /// A warm-up or cool-down row's figure: its own, the lift's for a ramp-up row, or a match above.
    static func rowFigure(_ line: String?, _ t: Figures.Tables) -> String? {
        guard let line else { return nil }
        let ramp = "Ramp up on "
        if line.hasPrefix(ramp) {
            let name = line.dropFirst(ramp.count).components(separatedBy: CharacterSet(charactersIn: ":,—"))[0]
            return t.figure(for: name.trimmingCharacters(in: .whitespaces))
        }
        if let id = t.figure(for: line) { return id }
        return rowWords.first { line.range(of: $0.0, options: [.regularExpression, .caseInsensitive]) != nil }
            .map(\.1).flatMap { t.draws($0) ? $0 : nil }
    }
    /// A lift's figure, by the name on its card.
    public static func liftFigure(_ name: String, _ t: Figures.Tables) -> String? { t.figure(for: name) }
}
