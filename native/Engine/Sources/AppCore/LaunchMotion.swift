import Foundation

/* THE LAUNCH CURTAIN (window.__curtain in index.html) and the launch-in that follows it: the logo
   and "pacemade" settle on the launch image's ground, push in, then split, the top slab and the
   right half of the name leaving right, the bottom slab and the left half left; as they go, the
   band comes down, the contour lines draw in and the first screen rises. A tap skips it; Reduce
   Motion skips it. All times in ms from the curtain's first frame. */
public enum LaunchMotion {
    public static let soft = CubicBezier(0.16, 1, 0.3, 1)
    /// 1. Settle: the slabs from 96 % and nothing (620 ms); the letters from (i − 3.5)·14 apart (700 ms from 140).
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
    /// The lockup is 24 % of the screen's height wide, centred; 799 × 776.8 in its own units.
    public static let lockupShare = 0.24
    public static let lockupW = 799.0, lockupH = 776.8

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
