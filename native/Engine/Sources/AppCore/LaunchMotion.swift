import Foundation

/* THE LAUNCH CURTAIN (window.__curtain in index.html) and the launch-in that follows it: the mark
   and UPTEMPO settle on the launch image's ink, push in, then split, the big leaf and MPO leaving
   right, the two small leaves and UPTE left; as they go, the band comes down, the contour lines
   draw in and the first screen rises. A tap skips it; Reduce
   Motion skips it. All times in ms from the curtain's first frame. */
public enum LaunchMotion {
    public static let soft = CubicBezier(0.16, 1, 0.3, 1)
    /// 1. Settle: the leaves from 96 % and nothing (620 ms); the letters from (i − 3)·14 apart (700 ms from 140).
    public static let settle = MotionTiming(620, soft)
    public static let letters = MotionTiming(700, delay: 140, soft)
    /// 2. Push in to 118 % (460 ms from 940).
    public static let push = MotionTiming(460, delay: 940, CubicBezier(0.33, 0, 0.15, 1))
    public static let pushScale = 1.18
    /// 3. Split (460 ms from 1420; the letters 40 ms later); the ground holds to 62 % of 600 ms, then fades.
    public static let splitAt: Double = 1420
    public static let split = MotionTiming(460, delay: 1420, CubicBezier(0.62, 0, 0.78, 0.18))
    public static let splitLetters = MotionTiming(460, delay: 1460, CubicBezier(0.62, 0, 0.78, 0.18))
    public static let groundOutMs: Double = 600
    /// Gone at 2040 ms (the split, then 160 ms), or 4600 ms whatever happens; a tap fades it over 160 ms.
    public static let endMs: Double = 2040
    public static let tapFadeMs: Double = 160
    /// The lockup (tools/art/uptempo-word.json): 1033.2 × 509.8 in its own units, 1000 of which are
    /// 56 % of the screen's width; centred across, its middle 2 % of the height above the screen's.
    /// The launch image (tools/build-launch.mjs) places it by the same rule.
    public static let unitsShare = 0.56, lift = 0.02
    public static let lockupW = 1033.2, lockupH = 509.8
    /// Where the mark's 706 × 330 viewBox sits in the lockup; the letters are CurtainArt's.
    public static let markBox = (x: 206.6, y: 0.0, w: 620.0, h: 289.8)
    /// The lockup's width on a screen this wide, in points.
    public static func lockupWidth(screenW: Double) -> Double { screenW * unitsShare * lockupW / 1000 }
    /// Which way each piece leaves when it splits: the two small leaves and UPTE left (−1), the rest right.
    public static func leafSide(_ i: Int) -> Double { i < 2 ? -1 : 1 }
    public static func letterSide(_ i: Int) -> Double { i < 4 ? -1 : 1 }

    /// The ground's opacity: 1, then from 62 % of the way through its 600 ms, to 0 (ease-out).
    public static func ground(atMs t: Double) -> Double {
        let k = (t - splitAt) / groundOutMs
        if k <= 0.62 { return 1 }
        if k >= 1 { return 0 }
        return 1 - CubicBezier.easeOut((k - 0.62) / 0.38)
    }
    /// How far the pieces leave, in screen points: three quarters of the width plus the lockup.
    public static func far(screenW: Double, lockup: Double) -> Double { screenW * 0.75 + lockup }

    // The launch-in, from the split (launch-in class on for 1900 ms).

    /// tfWash: the band comes down 70 pt and in (950 ms).
    public static let wash = MotionTiming(950, CubicBezier(0.2, 0.7, 0.2, 1))
    public static let washFrom: Double = -70
    /// tfLines: the contour lines from nothing and 106 % (1.3 s, ease-out).
    public static let lines = MotionTiming(1300, .easeOut)
    public static let linesFrom = 1.06
    /// tfUp: the first screen's rows from 55 % and 6 pt down (550 ms; 240, 300, 360, 420, then 480 ms in).
    public static let rowUp = MotionTiming(550, CubicBezier(0.2, 0.7, 0.2, 1))
    public static func rowDelayMs(_ i: Int) -> Double { 240 + Double(min(max(i, 0), 4)) * 60 }
    public static let rowFromOpacity = 0.55, rowFrom: Double = 6
    /// The tab bar the same way, 500 ms from 200.
    public static let navUp = MotionTiming(500, delay: 200, CubicBezier(0.2, 0.7, 0.2, 1))
    public static let inMs: Double = 1900
}
