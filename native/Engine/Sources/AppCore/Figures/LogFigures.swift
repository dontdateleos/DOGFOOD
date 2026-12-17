import Foundation
import Engine

/* Where the log sheet shows the exercise figures, as the web does:
   - the lift being logged: a large figure at the top of its card (lf-hero), moving;
   - How to: a larger one at the top of the sheet;
   - the warm-up and cool-down rows: a small one at the row's end, but only when every row in the
     list has one (a list with some rows bare shows none: s2-somefig). */
extension LogSheet {
    /// The figure for each warm-up row (in stage order), or all nil.
    public func warmupFigures(_ t: Figures.Tables) -> [String?] {
        Self.allOrNone(Warmup.warmupLines(today.warmupDay(), content: today.content.warmup).map { t.figure(for: $0) })
    }
    /// The figure for each cool-down row, or all nil.
    public func cooldownFigures(_ t: Figures.Tables) -> [String?] {
        Self.allOrNone(Warmup.cooldownLines(today.warmupDay(), content: today.content.warmup).map { t.figure(for: $0) })
    }
    /// A lift's figure, by the name on its card.
    public static func liftFigure(_ name: String, _ t: Figures.Tables) -> String? { t.figure(for: name) }

    static func allOrNone(_ ids: [String?]) -> [String?] {
        let n = ids.compactMap { $0 }.count
        return n > 0 && n < ids.count ? ids.map { _ in nil } : ids
    }
}
