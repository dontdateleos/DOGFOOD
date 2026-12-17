import Foundation
import Engine

/* The rules around the Studio contour lines (paintStudio, stAmp and the #stContours CSS in
   index.html): which landscape each tab gets, how far the main hill swells with the Charge, and
   how they come in and breathe. The drawing itself is the app's Contours. */
public enum ContourRules {
    /// The landscape per tab: Train 0, Fuel 1, Recover 2, Build 3, Track 4; anything else 0.
    public static func seed(_ tab: String) -> Int {
        ["train": 0, "insights": 0, "fuel": 1, "recover": 2, "build": 3, "plan": 3, "track": 4, "data": 4][tab] ?? 0
    }

    /// stAmp: 0.7 plus 0.7 of the Charge, to one place; 1 with no Charge.
    public static func amp(charge: Double?) -> Double {
        guard let n = charge.map({ JS.round($0) }), n > 0, n <= 100 else { return 1 }
        return (((0.7 + 0.7 * n / 100) * 10).rounded()) / 10
    }

    /// studio:contours: "on" (the default), "subtle" or "off".
    public static func mode(_ raw: String?) -> String { raw == "subtle" || raw == "off" ? raw! : "on" }

    /// The layer's opacity at rest: 13% on, 7% subtle, none off.
    public static func opacity(_ mode: String) -> Double { mode == "on" ? 0.13 : mode == "subtle" ? 0.07 : 0 }

    /// stContourBreath: 13% to 17% and back over 11 s, from 1.8 s after the layer shows (on only).
    public static func breath(atS t: Double) -> Double {
        guard t > 1.8 else { return 0.13 }
        let p = (t - 1.8).truncatingRemainder(dividingBy: 11) / 11
        let half = p < 0.5 ? p * 2 : (1 - p) * 2
        return 0.13 + 0.04 * CubicBezier.easeInOut(half)
    }

    /// stContourIn per level: 1100 ms on (.2,.7,.2,1), 55 ms apart; from 0 and 82% size to full.
    public static let drawIn = MotionTiming(1100, CubicBezier(0.2, 0.7, 0.2, 1))
    public static let staggerMs = 55.0
    /// Level i's draw-in progress (0...1) at ms after the paint.
    public static func levelIn(_ i: Int, atMs ms: Double) -> Double { drawIn.progress(atMs: ms - Double(i) * staggerMs) }
}
