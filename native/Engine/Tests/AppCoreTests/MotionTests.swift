import XCTest
@testable import AppCore
import StoreCore

/* Motion, confetti and haptics against the current app's own numbers: the expected values come
   from running index.html's functions (countUp, confettiRand and celebrate's loop, the sheet
   spring) under node with the screenshot clock (2026-06-17 07:30 Brisbane). */
final class MotionTests: XCTestCase {
    func testCubicBezierMatchesTheBrowserCurve() {
        let f = CubicBezier.fall
        for (x, y) in [(0.1, 0.039341), (0.25, 0.147150), (0.5, 0.426125), (0.75, 0.759638), (0.9, 0.930884)] {
            XCTAssertEqual(f(x), y, accuracy: 1e-5)
        }
        let g = CubicBezier.navPop   // overshoots
        for (x, y) in [(0.2, 0.799529), (0.5, 1.110044), (0.8, 1.029364)] { XCTAssertEqual(g(x), y, accuracy: 1e-5) }
        XCTAssertEqual(CubicBezier.studio(0), 0); XCTAssertEqual(CubicBezier.studio(1), 1)
        XCTAssertEqual(CubicBezier.linear(0.37), 0.37, accuracy: 1e-6)
    }

    func testCountUpIsTheWebsCountUp() {
        let cases: [(String, Double, String)] = [
            ("72", 0.5, "63"), ("72", 0, "0"), ("7h 42", 0.3, "5h 42"), ("12,480 kg", 0.25, "7,215 kg"),
            ("4.5 km", 0.6, "4.2 km"), ("Charge 64", 0.5, "Charge 56"), ("0", 0.5, "0"), ("-3.2", 0.5, "-2.8"),
            ("1,234.5", 0.9, "1,233.3"), ("no digits", 0.5, "no digits"), (".5", 0.5, "0.4"), ("72", 1, "72"),
        ]
        for (t, k, want) in cases { XCTAssertEqual(Motion.countUp(t, k), want, "\(t) at \(k)") }
        XCTAssertFalse(Motion.counts("0")); XCTAssertFalse(Motion.counts("—")); XCTAssertTrue(Motion.counts("64"))
    }

    func testSequencing() {
        // Tab change: 30 ms apart, the stagger stops at the sixth row.
        XCTAssertEqual((0..<8).map { Motion.tabRiseDelayMs($0) }, [0, 30, 60, 90, 120, 150, 150, 150])
        XCTAssertEqual(Motion.pageRiseDelayMs(3, base: 380), 500)
        // Bars: 200 ms in, min(18, 400/n) apart.
        XCTAssertEqual(Motion.barDelayMs(0, of: 7), 200)
        XCTAssertEqual(Motion.barDelayMs(2, of: 7), 236)
        XCTAssertEqual(Motion.barDelayMs(10, of: 28), 200 + 10 * 400 / 28, accuracy: 1e-9)
        // The gauge fills with the count-up.
        XCTAssertEqual(Motion.gaugeTicks(32, atMs: 0), 0)
        XCTAssertEqual(Motion.gaugeTicks(32, atMs: 400), 28)
        XCTAssertEqual(Motion.gaugeTicks(32, atMs: 800), 32)
        // Sweep direction follows the tab bar.
        XCTAssertEqual(Motion.sweepDirection(from: "train", to: "recover"), 1)
        XCTAssertEqual(Motion.sweepDirection(from: "track", to: "fuel"), -1)
        XCTAssertEqual(Motion.sweepDirection(from: "build", to: "settings"), 1)
        // The rest countdown waits for the tick.
        XCTAssertEqual(Motion.restDelayMs(sinceTapMs: 40), 280)
        XCTAssertEqual(Motion.restDelayMs(sinceTapMs: 500), 0)
        // Toast steps.
        XCTAssertEqual(Motion.steps(0.49, 2), 0); XCTAssertEqual(Motion.steps(0.5, 2), 0.5); XCTAssertEqual(Motion.steps(0.7, 3), 2.0 / 3)
        XCTAssertEqual(Motion.toastOffset(lastTapY: 100, screenHeight: 844), -22)
        XCTAssertEqual(Motion.toastOffset(lastTapY: 700, screenHeight: 844), 22)
        XCTAssertEqual(Motion.toastOffset(lastTapY: nil, screenHeight: 844), 20)
    }

    func testSheetSpringIsTheWebsLinearPoints() {
        // linear() points 3, 16 and 18 of 32 as the app writes them (toFixed(4)).
        XCTAssertEqual(Motion.sheetSpring(3.0 / 32), 0.2265, accuracy: 5e-5)
        XCTAssertEqual(Motion.sheetSpring(16.0 / 32), 1.0162, accuracy: 5e-5)
        XCTAssertEqual(Motion.sheetSpring(18.0 / 32), 1.0199, accuracy: 5e-5)
        XCTAssertEqual(Motion.sheetSpring(1), 1)
        // SwiftUI spring: ω = (7/.78)/0.44 s.
        XCTAssertEqual(Motion.sheetStiffness, 416.0, accuracy: 0.5)
        XCTAssertEqual(Motion.sheetSpringDamping, 31.8, accuracy: 0.1)
    }

    func testKeyframedMoves() {
        // Log set: closed by 30 % of the eased run, open and gone by the end.
        XCTAssertEqual(Motion.logMorphFrame(0).closed, 0)
        XCTAssertEqual(Motion.logMorphFrame(0.25).closed, 1)
        XCTAssertEqual(Motion.logMorphFrame(1).tickOpacity, 0)
        XCTAssertEqual(Motion.logMorphFrame(1).pillOpacity, 1, accuracy: 1e-9)
        XCTAssertEqual(Motion.drillPopScale(0), 0.82, accuracy: 1e-9)
        XCTAssertEqual(Motion.drillPopScale(1), 1, accuracy: 1e-9)
        XCTAssertLessThanOrEqual((0...100).map { Motion.drillPopScale(Double($0) / 100) }.max()!, 1.06 + 1e-9)
        let pop = Motion.navPopFrame(0), end = Motion.navPopFrame(1)
        XCTAssertEqual(pop.scale, 0.88, accuracy: 1e-9); XCTAssertEqual(end.scale, 1, accuracy: 1e-9); XCTAssertEqual(end.dy, 0, accuracy: 1e-9)
    }

    func testConfettiIsTheWebsRain() {
        // celebrate() with the screenshot clock: Date.now() = 1781645400000.
        let seed = 1_781_645_400_000.0
        let cols: [UInt32] = [0x0082FD, 0xFFC24D, 0x151515, 0xFF3E9E, 0xC8F031]
        let r = Confetti.rain(seed: seed, colours: cols)
        XCTAssertEqual(r.count, 40)
        // [size, left %, duration, delay, dx, rotation] from the web's loop
        let want: [(Double, Double, Double, Double, Double, Double)] = [
            (13.4, 62.3, 1706, 185, -18, 388), (8.6, 14.9, 1704, 212, 16, -340), (14.4, 35.4, 1395, 313, 18, -569),
        ]
        for (i, w) in want.enumerated() {
            XCTAssertEqual(r[i].width, w.0, accuracy: 1e-9); XCTAssertEqual(r[i].left * 100, w.1, accuracy: 1e-9)
            XCTAssertEqual(r[i].durationMs, w.2); XCTAssertEqual(r[i].delayMs, w.3)
            XCTAssertEqual(r[i].dx, w.4); XCTAssertEqual(r[i].rotation, w.5)
        }
        XCTAssertTrue(r[0].round); XCTAssertFalse(r[1].round)
        XCTAssertEqual(r[1].height, 13.8, accuracy: 1e-9)   // 8.6 × 1.6, to one place
        XCTAssertEqual(r[39].width, 11.6, accuracy: 1e-9); XCTAssertEqual(r[39].left * 100, 87.5, accuracy: 1e-9)
        XCTAssertEqual(r[39].durationMs, 1901); XCTAssertEqual(r[39].delayMs, 90); XCTAssertEqual(r[39].dx, -24); XCTAssertEqual(r[39].rotation, 606)
        XCTAssertEqual(r.map { $0.colour }.prefix(6), [0x0082FD, 0xFFC24D, 0x151515, 0xFF3E9E, 0xC8F031, 0x0082FD])
        XCTAssertEqual(Confetti.rain(count: 200, seed: seed, colours: cols).count, 60)
        XCTAssertEqual(Confetti.rain(count: 2, seed: seed, colours: cols).count, 8)

        // Frames: waiting above the top before the delay, half way down at half the eased run,
        // past the bottom and clear at the end.
        let p = r[0], H = 844.0
        XCTAssertEqual(Confetti.frame(p, atMs: 0, height: H), .init(x: 0, y: -30, rotation: 0, opacity: 1))
        let half = Confetti.frame(p, atMs: p.delayMs + p.durationMs * 0.54, height: H)   // fall(.54) ≈ .47
        XCTAssertLessThan(half.y, H * 0.5); XCTAssertGreaterThan(half.y, H * 0.4)
        let end = Confetti.frame(p, atMs: p.delayMs + p.durationMs, height: H)
        XCTAssertEqual(end, .init(x: -18, y: H + 40, rotation: 388, opacity: 0))
        // The keyframe at .5 rounds like Math.round: -9, 422, 194.
        let k5 = r.first { $0.dx == -18 }!
        let mid = Confetti.frame(k5, atMs: k5.delayMs + k5.durationMs * 0.5689, height: H)
        XCTAssertEqual(mid.opacity, 1)
        XCTAssertEqual(Confetti.lastMs(r), r.map { $0.durationMs + $0.delayMs }.max()! + 120)
    }

    func testSessionDoneMotion() {
        XCTAssertEqual(Motion.doneHopFrame(0).dy, 0); XCTAssertEqual(Motion.doneHopFrame(1).sy, 1)
        let lows = stride(from: 0.0, through: 1.0, by: 0.0005).map { Motion.doneHopFrame($0).dy }.min()!
        XCTAssertEqual(lows, -14, accuracy: 0.05)
        XCTAssertEqual(Motion.doneShakeFrame(0.2).dx, -8); XCTAssertEqual(Motion.doneShakeFrame(0.4).rotation, 1.5)
        XCTAssertEqual(Motion.doneShakeFrame(0.5).dx, 2, accuracy: 1e-9)
        XCTAssertEqual(Motion.doneShake.delayMs, Motion.doneRowsMs + 700)
    }

    func testBannerConfetti() {
        let b = Confetti.bannerPieces()
        XCTAssertEqual(b.count, 18)
        XCTAssertEqual(b[0].width, 7.0, accuracy: 1e-9); XCTAssertEqual(b[0].left * 100, 39.3, accuracy: 1e-9)
        XCTAssertEqual(b[0].durationS, 9.90); XCTAssertEqual(b[0].delayS, -7.24); XCTAssertEqual(b[0].dx, 24); XCTAssertEqual(b[0].rotation, 630); XCTAssertEqual(b[0].y0, 167)
        XCTAssertEqual(b[1].width, 13.8, accuracy: 1e-9); XCTAssertEqual(b[1].dx, -30); XCTAssertEqual(b[1].rotation, -321)
        let f = Confetti.bannerFrame(b[0], atS: b[0].delayS)
        XCTAssertEqual(f.y, -30, accuracy: 1e-9)
    }

    func testCelebrationRules() {
        XCTAssertEqual(Celebration.bestKey(lift: "Back Squat ", day: "2026-06-17"), "pr:2026-06-17:back squat")
        XCTAssertEqual(Celebration.storageKey(Celebration.weekKey(monday: "2026-06-15")), "celebrated:week:2026-06-15")
        XCTAssertEqual(Celebration.chargeKey(day: "2026-06-17"), "morning-green:2026-06-17")
        XCTAssertEqual(Celebration.bestLine(lift: "Back squat", kg: 102.5, reps: 5), "New best \u{00b7} Back squat 102.5 kg \u{00d7} 5")
        XCTAssertTrue(Celebration.fuelTargetHit(cal: 2000, protein: 0, hasProtein: false, targetCal: 2100, targetProtein: 150))
        XCTAssertFalse(Celebration.fuelTargetHit(cal: 2000, protein: 100, hasProtein: true, targetCal: 2100, targetProtein: 150))
        XCTAssertFalse(Celebration.fuelTargetHit(cal: 1800, protein: 0, hasProtein: false, targetCal: 2100, targetProtein: 0))
        XCTAssertTrue(Celebration.weekAllPlannedDone(planned: ["a", "b"], done: ["a", "b"], today: "b", yesterday: "x"))
        XCTAssertFalse(Celebration.weekAllPlannedDone(planned: ["a", "b"], done: ["a", "b"], today: "c", yesterday: "x"))
        XCTAssertFalse(Celebration.weekAllPlannedDone(planned: [], done: ["a"], today: "a", yesterday: "x"))
        XCTAssertEqual(Celebration.goalStep(prev: nil, done: true).celebrate, false)
        XCTAssertEqual(Celebration.goalStep(prev: "open", done: true).celebrate, true)
        XCTAssertEqual(Celebration.goalStep(prev: "done", done: false).next, "done")
    }

    func testHapticGate() {
        var g = HapticGate()
        XCTAssertTrue(g.allow(.tap, nowMs: 0))
        XCTAssertFalse(g.allow(.tick, nowMs: 50))        // one press, one buzz
        XCTAssertTrue(g.allow(.success, nowMs: 60))      // a notice still says it
        XCTAssertFalse(g.allow(.success, nowMs: 300))    // the same notice again so soon
        XCTAssertFalse(g.allow(.tap, nowMs: 150))        // within 120 ms of the last buzz
        XCTAssertTrue(g.allow(.tap, nowMs: 200))
        XCTAssertTrue(g.allow(.error, nowMs: 250))       // a different notice
        XCTAssertTrue(g.allow(.error, nowMs: 700))
    }

    func testNewBestReadsEarlierSessions() throws {
        func rec(_ d: String, _ w: Double, _ name: String = "Back Squat") throws -> (key: String, value: JSONValue) {
            ("training:\(d)", try JSONParser.parse("{\"date\":\"\(d)\",\"type\":\"strength\",\"exercises\":[{\"name\":\"\(name)\",\"sets\":3,\"reps\":5,\"weight\":\(w)}]}"))
        }
        let r = RecordBag([try rec("2026-06-01", 100), try rec("2026-06-08", 95), try rec("2026-06-10", 120, "Bench"), try rec("2026-06-17", 130)])
        XCTAssertEqual(LogSheet.bestKg(" back squat", records: r, before: "2026-06-17"), 100)
        XCTAssertEqual(LogSheet.bestKg("Deadlift", records: r, before: "2026-06-17"), 0)
        XCTAssertTrue(LogSheet.isNewBest(weight: 102.5, best: 100))
        XCTAssertFalse(LogSheet.isNewBest(weight: 100, best: 100))
        XCTAssertFalse(LogSheet.isNewBest(weight: 60, best: 0))
    }
}

final class ContourRulesTests: XCTestCase {
    func testRules() {
        XCTAssertEqual(ContourRules.seed("train"), 0)
        XCTAssertEqual(ContourRules.seed("build"), 3)
        XCTAssertEqual(ContourRules.seed("settings"), 0)
        XCTAssertEqual(ContourRules.amp(charge: 12), 0.8)
        XCTAssertEqual(ContourRules.amp(charge: 100), 1.4)
        XCTAssertEqual(ContourRules.amp(charge: nil), 1)
        XCTAssertEqual(ContourRules.amp(charge: 0), 1)
        XCTAssertEqual(ContourRules.mode(nil), "on")
        XCTAssertEqual(ContourRules.mode("subtle"), "subtle")
        XCTAssertEqual(ContourRules.opacity("off"), 0)
        XCTAssertEqual(ContourRules.breath(atS: 1), 0.13)
        XCTAssertEqual(ContourRules.breath(atS: 1.8 + 5.5), 0.17, accuracy: 1e-9)
        XCTAssertEqual(ContourRules.breath(atS: 1.8 + 11), 0.13, accuracy: 1e-9)
        XCTAssertEqual(ContourRules.levelIn(0, atMs: 0), 0)
        XCTAssertEqual(ContourRules.levelIn(10, atMs: 550), 0)
        XCTAssertEqual(ContourRules.levelIn(10, atMs: 1650), 1)
    }
}

final class FigureStageTests: XCTestCase {
    func testThreeNearestTheMiddle() {
        let f: [Int: (top: Double, bottom: Double)] = [1: (0, 100), 2: (380, 480), 3: (500, 600), 4: (700, 800), 5: (900, 1000), 6: (-200, -10)]
        let live = FigureStage.live(f, screenHeight: 844)
        XCTAssertEqual(live, [2: 0, 3: 1, 4: 2])
        XCTAssertNil(live[5])  // off screen
        XCTAssertEqual(FigureStage.live([1: (10, 50)], screenHeight: 844), [1: 0])
    }
}

final class LaunchMotionTests: XCTestCase {
    func testTheBeatQuickens() {
        XCTAssertEqual((0...4).map(LaunchMotion.beatMs), [140, 380, 560, 695, 795])
        XCTAssertEqual(LaunchMotion.exitMs, 795)
        // One beat per line of the mark, each gap shorter than the one before, by about a quarter.
        XCTAssertEqual(LaunchMotion.lineCount, UptempoMark.lineCount)
        let g = LaunchMotion.beatGapsMs
        for i in 1..<g.count { XCTAssertLessThan(g[i], g[i - 1]); XCTAssertEqual(g[i] / g[i - 1], 0.75, accuracy: 0.02) }
        // A tick on each line and on the exit, each a little stronger.
        XCTAssertEqual(LaunchMotion.beatIntensity.count, LaunchMotion.lineCount + 1)
        XCTAssertEqual(LaunchMotion.beatIntensity, LaunchMotion.beatIntensity.sorted())
        XCTAssertEqual(LaunchMotion.beatIntensity.last, 1)
    }

    func testOneRedraw() {
        // Whole before its beat and from the next beat on.
        XCTAssertNil(LaunchMotion.gap(line: 0, atMs: 140))
        XCTAssertNil(LaunchMotion.gap(line: 0, atMs: 380))
        XCTAssertNil(LaunchMotion.gap(line: 1, atMs: 300))
        // The inner ring halfway through its redraw: the gap's front at 71 %, its back at 29 %.
        let mid = try! XCTUnwrap(LaunchMotion.gap(line: 0, atMs: 260))
        XCTAssertEqual(mid.to, 0.71, accuracy: 1e-9); XCTAssertEqual(mid.from, 0.29, accuracy: 1e-9)
        // It opens at the start and closes at the end, never longer than 42 % of the line.
        var last = (from: -1.0, to: -1.0)
        for ms in stride(from: 141.0, to: 380, by: 1) {
            let g = try! XCTUnwrap(LaunchMotion.gap(line: 0, atMs: ms))
            XCTAssertLessThanOrEqual(g.to - g.from, LaunchMotion.gapLength + 1e-9)
            XCTAssertGreaterThanOrEqual(g.from, last.from); XCTAssertGreaterThanOrEqual(g.to, last.to)
            XCTAssertTrue(g.from >= 0 && g.to <= 1 && g.from < g.to)
            last = g
        }
        XCTAssertEqual(try XCTUnwrap(LaunchMotion.gap(line: 0, atMs: 142)).from, 0)
        XCTAssertEqual(try XCTUnwrap(LaunchMotion.gap(line: 0, atMs: 379)).to, 1)
        // One line at a time: no two lines have a gap at once.
        for ms in stride(from: 0.0, through: 900, by: 5) {
            XCTAssertLessThanOrEqual((0..<4).filter { LaunchMotion.gap(line: $0, atMs: ms) != nil }.count, 1)
        }
        // The top arc's redraw is the shortest and ends on the exit.
        XCTAssertNotNil(LaunchMotion.gap(line: 3, atMs: 745))
        XCTAssertNil(LaunchMotion.gap(line: 3, atMs: LaunchMotion.exitMs))
    }

    func testTheExitAndTheWipe() {
        // The rightmost piece goes first, U last; letters a touch after.
        XCTAssertEqual(LaunchMotion.exitDelayMs(x: LaunchMotion.lockupW, letter: false), 0)
        XCTAssertEqual(LaunchMotion.exitDelayMs(x: 0, letter: true), 60)
        XCTAssertEqual(LaunchMotion.exitProgress(atMs: 0, delayMs: 0), 0)
        XCTAssertEqual(LaunchMotion.exitProgress(atMs: 320, delayMs: 0), 1)
        XCTAssertLessThan(LaunchMotion.exitProgress(atMs: 160, delayMs: 0), 0.3)    // speeding up
        XCTAssertEqual(LaunchMotion.letterOpacity(0), 1); XCTAssertEqual(LaunchMotion.letterOpacity(0.5), 0)
        // The edge leans 15°: up it is up and a little right.
        XCTAssertEqual(LaunchMotion.slant.x, 0.2588, accuracy: 1e-4)
        XCTAssertEqual(LaunchMotion.slant.y, -0.9659, accuracy: 1e-4)
        // The ink covers the screen until 70 ms in, and has left its far corner by the end.
        let far = LaunchMotion.wipeNormal.x * 390 + LaunchMotion.wipeNormal.y * 844
        XCTAssertEqual(far, 595.1, accuracy: 0.1)
        XCTAssertEqual(LaunchMotion.wipeEdge(atMs: 70, screenW: 390, screenH: 844), -40)
        XCTAssertEqual(LaunchMotion.wipeEdge(atMs: 470, screenW: 390, screenH: 844) - LaunchMotion.wipeBand, far + 40, accuracy: 1e-9)
        XCTAssertEqual(LaunchMotion.exitTotalMs, 480)
        // About 1.3 s in all.
        XCTAssertEqual(LaunchMotion.exitMs + LaunchMotion.exitTotalMs, 1275)
    }

    func testTheClockOnTime() {
        var c = CurtainClock()
        var stages: [Int] = []
        for f in 0...200 { c.tick(nowMs: 5000 + Double(f) * 1000 / 60); stages.append(c.stage) }
        XCTAssertEqual(c.exitAt, 795)
        XCTAssertTrue(c.done)
        XCTAssertEqual(Array(Set(stages)).sorted(), Array(0...LaunchMotion.doneStage))
        XCTAssertEqual([LaunchMotion.exitStage, LaunchMotion.inStage, LaunchMotion.doneStage], [5, 6, 7])
        XCTAssertEqual(c.holdMs, 0)
    }

    func testAHitchPausesInsteadOfJumping() {
        var c = CurtainClock()
        c.tick(nowMs: 0); c.tick(nowMs: 16)
        c.tick(nowMs: 916)                       // the main thread was busy for 0.9 s
        XCTAssertEqual(c.ms, 66)                 // counted as 50 ms
        XCTAssertEqual(c.stage, 0)
    }

    func testSlowLaunchHoldsOnTheBeat() {
        var c = CurtainClock()
        var now = 0.0
        c.tick(nowMs: now)
        // Frames every 16 ms, but a 40 ms hitch every fourth frame from 600 ms to 2000 ms (curtain time).
        var i = 0
        while !c.done && c.ms < 6000 {
            i += 1
            now += (c.ms > 600 && c.ms < 2000 && i % 4 == 0) ? 40 : 16
            c.tick(nowMs: now)
            if c.ms > 1000 && c.exitAt == nil { XCTAssertGreaterThan(c.holdMs, 0) }
        }
        // It left at the end of a pulsing cycle, after 2000.
        let e = try! XCTUnwrap(c.exitAt)
        XCTAssertGreaterThan(e, 2000)
        XCTAssertEqual((e - 795).truncatingRemainder(dividingBy: 720), 0, accuracy: 1e-9)
        // At a cycle's end every line is at rest; they pulse in turn, inner first.
        for line in 0..<4 {
            XCTAssertEqual(LaunchMotion.breath(line: line, holdMs: 720), 0, accuracy: 1e-9)
            XCTAssertEqual(LaunchMotion.breath(line: line, holdMs: 719.9), 0, accuracy: 1e-3)
        }
        XCTAssertGreaterThan(LaunchMotion.breath(line: 0, holdMs: 252), 0.99)
        XCTAssertGreaterThan(LaunchMotion.breath(line: 3, holdMs: 468), 0.99)
        XCTAssertEqual(LaunchMotion.breath(line: 3, holdMs: 100), 0)
    }

    func testNeverHoldsForever() {
        var c = CurtainClock()
        var now = 0.0
        c.tick(nowMs: now)
        // Every frame late: never "ready".
        while !c.done && c.ms < 10000 { now += 45; c.tick(nowMs: now) }
        XCTAssertEqual(c.exitAt, 795 + 4 * 720)
        XCTAssertTrue(c.done)
    }

    func testAHeldFrame() {
        // -PMCurtainMs 450: the middle ring mid-redraw, the exit not yet decided.
        XCTAssertNil(CurtainClock(fixedAt: 450).exitAt)
        XCTAssertEqual(CurtainClock(fixedAt: 450).stage, 2)
        XCTAssertNotNil(LaunchMotion.gap(line: 1, atMs: 450))
        // 0 is the launch image: every line whole.
        XCTAssertTrue((0..<4).allSatisfy { LaunchMotion.gap(line: $0, atMs: 0) == nil })
        XCTAssertEqual(CurtainClock(fixedAt: 1000).sinceExit, 205)
        var c = CurtainClock(fixedAt: 300); c.tick(nowMs: 1); c.tick(nowMs: 99)
        XCTAssertEqual(c.ms, 300)
    }

    func testTheLaunchIn() {
        XCTAssertEqual(LaunchMotion.rowDelayMs(0), 240)
        XCTAssertEqual(LaunchMotion.rowDelayMs(3), 420)
        XCTAssertEqual(LaunchMotion.rowDelayMs(9), 480)
        XCTAssertEqual(LaunchMotion.launchInAtMs, 70)
        XCTAssertEqual(LaunchMotion.reducedFade.progress(atMs: 500), 1)
        XCTAssertEqual(LaunchMotion.reducedFade.progress(atMs: 200), 0)
    }
}

final class TabSwipeTests: XCTestCase {
    func testSwipe() {
        XCTAssertNil(TabSwipe.lock(dx: 5, dy: 3))
        XCTAssertEqual(TabSwipe.lock(dx: 20, dy: 5), true)
        XCTAssertEqual(TabSwipe.lock(dx: 5, dy: 20), false)
        XCTAssertEqual(TabSwipe.offset(dx: 40, at: 0, count: 5), 10)
        XCTAssertEqual(TabSwipe.offset(dx: -40, at: 0, count: 5), -40)
        XCTAssertTrue(TabSwipe.over(dx: -140, at: 1, count: 5, width: 418))
        XCTAssertFalse(TabSwipe.over(dx: 140, at: 0, count: 5, width: 418))
        XCTAssertEqual(TabSwipe.target(dx: -140, velocity: 0, at: 1, count: 5, width: 418, reduced: false), 2)
        XCTAssertNil(TabSwipe.target(dx: -60, velocity: 0.1, at: 1, count: 5, width: 418, reduced: false))
        XCTAssertEqual(TabSwipe.target(dx: -60, velocity: -0.6, at: 1, count: 5, width: 418, reduced: false), 2)
        XCTAssertNil(TabSwipe.target(dx: -60, velocity: 0.6, at: 1, count: 5, width: 418, reduced: false))
        XCTAssertEqual(TabSwipe.target(dx: 60, velocity: 0, at: 1, count: 5, width: 418, reduced: true), 0)
        XCTAssertEqual(TabSwipe.settleMs(left: 418, velocity: 0), 340)
        XCTAssertEqual(TabSwipe.settleMs(left: 100, velocity: 2), 170)
    }
}
