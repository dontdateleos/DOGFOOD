import XCTest
@testable import Engine

/* What the score learns about you, on made-up people whose truth is known: someone whose sessions
   follow their sleep, and someone whose sessions follow nothing. */
final class LearnedScoreTests: XCTestCase {
    struct RNG: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 {
            s &+= 0x9E3779B97F4A7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        mutating func normal() -> Double {
            let u = Double.random(in: 1e-12..<1, using: &self), v = Double.random(in: 0..<1, using: &self)
            return (-2 * log(u)).squareRoot() * cos(2 * Double.pi * v)
        }
    }
    /// `n` lifts: seven inputs that move about on their own, and how the session went: `effect`
    /// spreads per point of last night's sleep, over a spread of 1.
    func people(_ seed: UInt64, n: Int, effect: Double) -> [Readiness.Pair] {
        var g = RNG(s: seed &* 7919 &+ 13)
        return (0..<n).map { _ in
            var p: Readiness.Parts = [:]
            for k in ["form", "fitFatigue", "rhrTrend", "rhrAcute", "sleepDebt", "sleep", "regularity"] { p[k] = 0.7 * g.normal() }
            let y = effect * p["sleep"]! + g.normal()
            return (y: y, r: 0.03 * y, kind: "lift", parts: p)
        }
    }
    func score(_ p: Readiness.Pair, _ w: [String: Double]) -> Double { Readiness.rawFrom(p.parts, maturity: 1, w, budget: 0.744).z }

    func testSleepCountsForMoreWhenSessionsFollowIt() {
        var learned = 0.0, plain = 0.0
        for seed in 0..<20 {
            let w = Readiness.fitWeights(people(UInt64(seed), n: 60, effect: 0.7), Readiness.prior)
            XCTAssertGreaterThan(w["sleep"]!, 1.5 * Readiness.prior["sleep"]!, "seed \(seed)")
            XCTAssertEqual(w.values.reduce(0, +), Readiness.prior.values.reduce(0, +), accuracy: 1e-9)
            // An input nobody measured keeps its place.
            XCTAssertEqual(w["hydration"], Readiness.prior["hydration"])
            // On sessions it has not seen, the learned score follows the truth better than the starting one.
            let fresh = people(UInt64(seed + 1000), n: 200, effect: 0.7), truth = fresh.map { $0.parts["sleep"]! }
            learned += Readiness.pearson(fresh.map { score($0, w) }, truth) / 20
            plain += Readiness.pearson(fresh.map { score($0, Readiness.prior) }, truth) / 20
        }
        XCTAssertGreaterThan(learned, plain + 0.2)
    }
    /// With few sessions the starting weights hold; twelve of them do not turn the score over.
    func testAFewSessionsMoveItLittle() {
        for seed in 0..<20 {
            let w = Readiness.fitWeights(people(UInt64(seed), n: 12, effect: 0), Readiness.prior)
            let moved = Readiness.keys.reduce(0) { $0 + abs(w[$1]! - Readiness.prior[$1]!) } / 2
            XCTAssertLessThan(moved, 0.45, "seed \(seed)")
        }
        XCTAssertEqual(Readiness.fitWeights(people(1, n: 11, effect: 0), Readiness.prior), Readiness.prior)
    }
    /// The slope settles on the truth: none when sessions ignore the score, the real one when they follow it.
    func testCalibrationSettles() {
        var none = 0.0, real = 0.0
        for seed in 0..<20 {
            var g = RNG(s: UInt64(seed) &+ 99)
            let z = (0..<300).map { _ in 0.3 * g.normal() }
            let noise = z.map { _ in 0.03 * g.normal() }
            none += Readiness.calibrate(z: z, raw: z, y: noise)!.per10 / 20
            // 0.8% per ten points: ten points are 0.3 x 10 / (50 x 0.25) of z.
            let perZ = 0.008 * 5 * Readiness.stdK / 0.3
            real += Readiness.calibrate(z: z, raw: z, y: zip(z, noise).map { $0 * perZ + $1 })!.per10 / 20
        }
        XCTAssertLessThan(none, 0.002)
        XCTAssertEqual(real, 0.008, accuracy: 0.0015)
        XCTAssertNil(Readiness.calibrate(z: [1, 1, 1, 1], raw: [1, 1, 1, 1], y: [0, 1, 0, 1]))
    }
}
