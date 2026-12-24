import Foundation

/* THE CONTOUR LINES: the owner's drawing (2026-12-20), Uptempo's mark until the four tiles
   (native/Shared/TileMarkShape.swift, 2026-12-24), a pattern on the plan card since. Four centrelines
   in a 1024 box, drawn once in tools/art/uptempo-contours.json: the inner ring, the middle ring, the
   outer arc and the top arc, stroked 34 wide with round caps and joins. The plan
   card draws them (native/Shared/ContourMarkShape.swift, written
   by tools/contour-mark.py); AppCoreTests checks these numbers against the JSON and the Shape. */
public enum UptempoMark {
    /// The drawing's box and the lines' width in it.
    public static let box = 1024.0, strokeWidth = 34.0
    /// The lines in drawing order (the launch draws them in this order): inner to outer, then the top arc.
    public static let lineNames = ["inner", "middle", "outer", "top"]
    public static let closed = [true, true, false, false]
    public static var lineCount: Int { lineNames.count }
    /// The ink's bounds in the box: the centrelines' bounds grown by half the stroke.
    public static let inkBounds = (x: 32.5, y: 62.8, w: 965.3, h: 812.4)
    /// The thinnest the lines are drawn, in points, however small the mark.
    public static let minimumLineWidth = 1.4
    /// The lines' width in points for a mark whose ink is `height` points tall.
    public static func lineWidth(markHeight height: Double) -> Double {
        max(strokeWidth * height / inkBounds.h, minimumLineWidth)
    }
    /// The brand's colours: volt (the mark on the widget, the wipe's edge), ink (the ground), cream
    /// (the mark and the name on ink, as the icon).
    public static let volt: UInt32 = 0xD8FA36, ink: UInt32 = 0x0A0A0A, cream: UInt32 = 0xF3F0E8
}
