import XCTest
@testable import AppCore

/* The studio intro's frames (StudioSplash): what is on screen at its start, middle and end, on a
   few phone sizes. The lockup's foot is worked out as the launch curtain places it. */
final class StudioSplashTests: XCTestCase {
    static let screens: [(w: Double, h: Double)] = [(390, 844), (375, 667), (430, 932), (320, 568)]

    static func lockupBottom(_ w: Double, _ h: Double) -> Double {
        let lw = LaunchMotion.lockupWidth(screenW: w)
        return h / 2 - h * LaunchMotion.lift + lw * LaunchMotion.lockupH / LaunchMotion.lockupW / 2
    }

    static func edge(_ f: StudioSplash.Frame, _ w: Double) -> (min: Double, max: Double) {
        let ys = stride(from: -10.0, through: w + 10, by: 2).map { StudioSplash.edgeY(x: $0, f) }
        return (ys.min()!, ys.max()!)
    }

    func testStartsAndEndsOnTheLaunchPicture() {
        for s in Self.screens {
            let lb = Self.lockupBottom(s.w, s.h)
            // First frame: no oat anywhere (the edge is above the top), nothing under it.
            let first = StudioSplash.frame(atMs: 0, w: s.w, h: s.h, lockupBottom: lb)
            XCTAssertLessThan(Self.edge(first, s.w).max, 0)
            XCTAssertEqual(first.floorY, first.seaY)
            XCTAssertEqual(first.lineOpacity, 0)
            XCTAssertEqual(first.wordOpacity, 0)
            XCTAssertTrue(first.heads.isEmpty)
            // Last frame: the sea past the top again, the oat under it gone.
            let last = StudioSplash.frame(atMs: StudioSplash.endMs, w: s.w, h: s.h, lockupBottom: lb)
            XCTAssertLessThan(Self.edge(last, s.w).max, 0)
            XCTAssertEqual(last.floorY, last.seaY)
            XCTAssertEqual(last.lineOpacity, 0)
            // The ink never stands over the oat's top edge, and comes up without going back.
            var before = Double.infinity
            for t in stride(from: StudioSplash.drainMs, through: StudioSplash.endMs, by: 20) {
                let f = StudioSplash.frame(atMs: t, w: s.w, h: s.h, lockupBottom: lb)
                XCTAssertGreaterThanOrEqual(f.floorY, f.seaY)
                XCTAssertLessThanOrEqual(f.floorY, before)
                before = f.floorY
            }
        }
    }

    func testTheInkDrainsOffTheBottom() {
        for s in Self.screens {
            let lb = Self.lockupBottom(s.w, s.h)
            var before = -Double.infinity
            for t in stride(from: 0.0, to: StudioSplash.drainMs, by: 20) {
                let f = StudioSplash.frame(atMs: t, w: s.w, h: s.h, lockupBottom: lb)
                XCTAssertGreaterThan(f.seaY, before)
                before = f.seaY
            }
            // Just before the drain ends the edge is under the screen: all oat.
            let end = StudioSplash.frame(atMs: StudioSplash.drainMs - 1, w: s.w, h: s.h, lockupBottom: lb)
            XCTAssertGreaterThan(Self.edge(end, s.w).min, s.h)
        }
    }

    func testTheWaterlineClearsTheLockupAndLeavesRoomForTheWords() {
        for s in Self.screens {
            let lb = Self.lockupBottom(s.w, s.h), k = s.w / StudioSplash.refW
            let f = StudioSplash.frame(atMs: 1200, w: s.w, h: s.h, lockupBottom: lb)
            XCTAssertEqual(f.seaY, f.waterline)
            XCTAssertGreaterThan(Self.edge(f, s.w).min, lb)
            XCTAssertLessThan(f.waterline + (StudioSplash.estBaseline + 10) * k, s.h)
            XCTAssertGreaterThan(f.floorY, s.h)
            XCTAssertEqual(f.lineTrim, 1, accuracy: 1e-9)
            XCTAssertEqual(f.wordOpacity, 1, accuracy: 1e-9)
        }
    }

    func testTheHeadsSurfaceBlinkAndDive() {
        let lb = Self.lockupBottom(390, 844)
        let f0 = StudioSplash.frame(atMs: 300, w: 390, h: 844, lockupBottom: lb)
        let up = StudioSplash.frame(atMs: 1200, w: 390, h: 844, lockupBottom: lb)
        let down = StudioSplash.frame(atMs: 2020, w: 390, h: 844, lockupBottom: lb)
        let size = 512 * StudioSplash.headScale
        XCTAssertEqual(up.heads.count, 3)
        for i in 0..<3 {
            // Under the line before it rises and after it dives; up, its top stands 150 pt over the line (the middle one 34 more), give or take the bob.
            XCTAssertGreaterThan(f0.heads[i].y, f0.waterline + 12)
            XCTAssertGreaterThan(down.heads[i].y, down.waterline + 12)
            XCTAssertEqual(up.heads[i].y, up.waterline - 150 - StudioSplash.headLift[i], accuracy: 6.001)
            XCTAssertLessThan(abs(up.heads[i].angle), 3.001)
            XCTAssertLessThan(up.heads[i].x + size, 390 + 6)
        }
        XCTAssertEqual(up.eyeScale, 1, accuracy: 1e-9)
        let blink = StudioSplash.frame(atMs: 1325, w: 390, h: 844, lockupBottom: lb)
        XCTAssertEqual(blink.eyeScale, 0.08, accuracy: 1e-9)
    }

    func testWhenItPlays() {
        XCTAssertTrue(StudioSplash.plays(wanted: true, reduceMotion: false, testRun: false, asked: false))
        XCTAssertFalse(StudioSplash.plays(wanted: false, reduceMotion: false, testRun: false, asked: false))
        XCTAssertFalse(StudioSplash.plays(wanted: true, reduceMotion: true, testRun: false, asked: false))
        XCTAssertFalse(StudioSplash.plays(wanted: true, reduceMotion: false, testRun: true, asked: false))
        XCTAssertTrue(StudioSplash.plays(wanted: false, reduceMotion: true, testRun: true, asked: true))
    }

    func testTheClockCapsALateFrame() {
        var c = StudioSplashClock()
        XCTAssertEqual(c.tick(nowMs: 1000), 0)
        XCTAssertEqual(c.tick(nowMs: 1016), 16)
        XCTAssertEqual(c.tick(nowMs: 1616), 66)
        XCTAssertEqual(c.tick(nowMs: 1616), 66)
    }
}
