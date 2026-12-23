import Foundation
@testable import Engine

/* How the web app learned from your sessions (learnWeights in index.html), kept only so the answer
   files, which were made with it, still check everything around it to the last digit. The app
   itself uses Readiness.fitWeights and calibrate (LearnedScoreTests say why). */
enum WebLearning {
    static let learnFullAt = 60.0, learnMaxShift = 0.6

    static func learn(_ date: String, _ inp: SignalInputs) -> Readiness.Learned? {
        let (paired, _) = Readiness.pairs(asOf: date, inp)
        if paired.count < Readiness.learnMinSessions { return nil }

        func learnFrom(_ pairs: [(y: Double, r: Double, kind: String, parts: Readiness.Parts)], _ base: [String: Double]) -> [String: Double] {
            var learned: [String: Double] = [:]
            for k in Readiness.keys {
                let pts = pairs.filter { Readiness.has($0.parts, k) }
                if pts.count < Readiness.learnMinSessions { learned[k] = base[k]!; continue }
                let xs = pts.map { $0.parts[k]! }, ys = pts.map(\.y)
                let r = Readiness.pearson(xs, ys)
                let rho = Signal.lag1Autocorr(xs)
                let nEff = max(2, Signal.effectiveN(pts.count, rho))
                let se = (1 - r * r) / (nEff - 1).squareRoot()
                let shrunk = (r > 0 ? 1.0 : r < 0 ? -1.0 : 0.0) * max(0, abs(r) - se)
                let lambda = min(1, nEff / learnFullAt) * learnMaxShift
                let factor = 1 + lambda * (max(0, shrunk) * 2 - 1)
                learned[k] = max(0, base[k]! * factor)
            }
            let total = Readiness.keys.reduce(0) { $0 + learned[$1]! }
            let priorTotal = Readiness.keys.reduce(0) { $0 + base[$1]! }
            if total > 0 { for k in Readiness.keys { learned[k] = learned[k]! * priorTotal / total } }
            return learned
        }
        let all = learnFrom(paired, Readiness.prior)
        var byKind: [String: [String: Double]] = [:]
        for kind in ["lift", "run"] {
            let these = paired.filter { $0.kind == kind }
            if these.count >= Readiness.learnMinSessions { byKind[kind] = learnFrom(these, Readiness.kindPriors(kind)) }
        }
        let budget = Readiness.keys.filter { k in paired.contains { Readiness.has($0.parts, k) } }.reduce(0) { $0 + Readiness.prior[$1]! }
        var calib: [String: Readiness.Calib] = [:]
        for kind in ["lift", "run"] {
            let these = paired.filter { $0.kind == kind }
            if these.count < Readiness.learnMinSessions || budget == 0 { continue }
            let W = byKind[kind] ?? Readiness.kindPriors(kind)
            let xs = these.map { Readiness.rawFrom($0.parts, maturity: 1, W, budget: budget).raw }
            let zs = these.map { Readiness.rawFrom($0.parts, maturity: 1, W, budget: budget).z }
            let ys = these.map(\.r)
            let mx = Signal.sum(xs) / Double(xs.count), my = Signal.sum(ys) / Double(ys.count)
            var sxx = 0.0, sxy = 0.0
            for (k, x) in xs.enumerated() { sxx += (x - mx) * (x - mx); sxy += (x - mx) * (ys[k] - my) }
            if sxx == 0 { continue }
            let r = Readiness.pearson(xs, ys)
            let mz = Signal.sum(zs) / Double(zs.count)
            var szy = 0.0, szz = 0.0
            for (k, z) in zs.enumerated() { szy += (z - mz) * (ys[k] - my); szz += (z - mz) * (z - mz) }
            calib[kind] = Readiness.Calib(r: JS.round(r * 100) / 100, n: these.count, mx: JS.round(mx * 100) / 100, mz: mz, zSlope: szz != 0 ? szy / szz : nil,
                                per10: JS.round(sxy / sxx * 10 * 10000) / 10000)
        }
        return Readiness.Learned(weights: all, byKind: byKind, calib: calib, n: paired.count)
    }
}
