import XCTest
import Foundation
@testable import AppCore
import Engine

/* The flow composer against spec/flow-answers.json (tools/flow-dump.mjs writes it from the reference,
   tools/flow/flow.mjs): every input must give the session the reference gives, step for step, and nil where
   the reference gives none. The library is spec/flow.json, the file the app ships. */
final class FlowTests: XCTestCase {
    static let library = try! FlowLibrary(json: Data(contentsOf: TrainTests.root.appendingPathComponent("spec/flow.json")))
    static let file = try! JSONSerialization.jsonObject(with: Data(contentsOf: TrainTests.root.appendingPathComponent("spec/flow-answers.json"))) as! [String: Any]
    static let strings = file["strings"] as! [String]
    static let answers = file["answers"] as! [[String: Any]]

    static func text(_ v: Any?) -> String? { (v as? NSNumber).map { strings[$0.intValue] } }

    static func input(_ a: [String: Any]) -> FlowInput {
        let i = a["input"] as! [String: Any]
        var o = FlowInput(date: i["date"] as! String, minutes: (i["minutes"] as! NSNumber).intValue, shape: i["shape"] as! String, focus: i["focus"] as? String)
        o.slot = i["slot"] as? String ?? ""
        o.style = i["style"] as? String
        o.arc = i["arc"] as? String
        if let pairs = i["areas"] as? [[Any]] {
            o.areas = Dictionary(uniqueKeysWithValues: pairs.map { ($0[0] as! String, ($0[1] as! NSNumber).doubleValue) })
            o.areaOrder = pairs.map { $0[0] as! String }
        }
        o.rung = i["rung"] as? [String: String] ?? [:]
        o.gear = i["gear"] as? [String] ?? []
        o.avoid = i["avoid"] as? [String] ?? []
        o.block = i["block"] as? String
        o.again = (i["again"] as? NSNumber)?.intValue ?? 0
        o.history = (i["history"] as? [[String: Any]] ?? []).map { h in
            FlowPast(date: h["date"] as! String, shape: h["shape"] as! String, focus: h["focus"] as! String, style: h["style"] as! String,
                     arc: h["arc"] as! String, moves: (h["moves"] as! [Any]).map { text($0)! })
        }
        return o
    }

    static func session(_ a: [String: Any]) -> FlowSession? {
        guard let s = a["session"] as? [String: Any] else { return nil }
        func int(_ v: Any) -> Int? { (v as? NSNumber)?.intValue }
        let steps = (s["steps"] as! [[Any]]).map { x in
            FlowStep(id: text(x[0])!, name: text(x[1])!, side: text(x[2]), base: text(x[3])!, secs: int(x[4])!, reps: int(x[5]), per: int(x[6]), ready: int(x[7])!,
                     phase: text(x[8])!, chain: text(x[9]), cue: text(x[10])!, method: text(x[11])!, anchor: int(x[12]) == 1)
        }
        return FlowSession(date: s["date"] as! String, shape: s["shape"] as! String, focus: s["focus"] as! String, style: s["style"] as! String,
                           arc: s["arc"] as! String, minutes: int(s["minutes"]!)!, seconds: (s["seconds"] as! NSNumber).doubleValue, anchor: s["anchor"] as? String,
                           steps: steps, moves: (s["moves"] as! [Any]).map { text($0)! })
    }

    /// The first thing that differs, in a few words; nil when they are the same.
    static func difference(_ got: FlowSession?, _ want: FlowSession?) -> String? {
        guard let got, let want else { return (got == nil) == (want == nil) ? nil : got == nil ? "nil, wanted a session" : "a session, wanted nil" }
        if got.date != want.date || got.shape != want.shape || got.focus != want.focus || got.minutes != want.minutes { return "the heading differs" }
        if got.style != want.style { return "style \(got.style), wanted \(want.style)" }
        if got.arc != want.arc { return "arc \(got.arc), wanted \(want.arc)" }
        if got.anchor != want.anchor { return "anchor \(got.anchor ?? "nil"), wanted \(want.anchor ?? "nil")" }
        for (i, (g, w)) in zip(got.steps, want.steps).enumerated() where g != w {
            func line(_ s: FlowStep) -> String { "\(s.id) \(s.side ?? "-") \(s.base) \(s.secs)s reps \(s.reps.map(String.init) ?? "-")/\(s.per.map(String.init) ?? "-") ready \(s.ready) \(s.phase) \(s.chain ?? "-") \(s.method)\(s.anchor ? " anchor" : "")\(s.name == w.name && s.cue == w.cue ? "" : " (name or cue)")" }
            return "step \(i): \(line(g)), wanted \(line(w))"
        }
        if got.steps.count != want.steps.count { return "\(got.steps.count) steps, wanted \(want.steps.count)" }
        if abs(got.seconds - want.seconds) > 1e-9 { return "seconds \(got.seconds), wanted \(want.seconds)" }
        if got.moves != want.moves { return "the moves list differs" }
        return nil
    }

    func testEveryAnswerIsTheReferences() {
        let lib = Self.library
        XCTAssertGreaterThan(Self.answers.count, 400)
        var bad: [String] = [], none = 0
        let cases = Self.answers.map { (Self.input($0), Self.session($0), $0["input"]!) }
        let t0 = Date()
        for (i, c) in cases.enumerated() {
            let got = Flow.compose(c.0, lib)
            if c.1 == nil { none += 1 }
            if let d = Self.difference(got, c.1) {
                let raw = (try? JSONSerialization.data(withJSONObject: c.2, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
                bad.append("#\(i) \(raw.prefix(160)): \(d)")
            }
        }
        let took = Date().timeIntervalSince(t0)
        print(String(format: "flow: %d answers (%d with no session) composed in %.2f s, %.1f ms each", cases.count, none, took, took * 1000 / Double(cases.count)))
        XCTAssertEqual(bad.count, 0, "\(bad.count) of \(cases.count) differ:\n" + bad.prefix(12).joined(separator: "\n"))
    }

    func testTheSameInputGivesTheSameSession() {
        let lib = Self.library
        var n = 0
        for a in Self.answers.prefix(60) + Self.answers.suffix(30) {
            let o = Self.input(a), one = Flow.compose(o, lib), two = Flow.compose(o, lib)
            XCTAssertEqual(one, two)
            if one != nil { n += 1 }
        }
        XCTAssertGreaterThan(n, 60)
    }

    func testTheLibraryReads() {
        let lib = Self.library
        XCTAssertEqual(lib.moves.count, 232)
        XCTAssertEqual(lib.chainIds.count, 69)
        let m = lib.move("knee-to-wall-hold")
        XCTAssertEqual(m?.name, "Knee-to-wall hold")
        XCTAssertEqual(m?.bases, ["wall"])
        XCTAssertEqual(m?.areas, ["ankles": 1, "calves": 0.5])
        XCTAssertEqual(m?.needs, "wall")
        XCTAssertEqual(m?.flags, ["am"])
        XCTAssertFalse(m?.cue.isEmpty ?? true)
        XCTAssertNil(lib.move("not-a-move"))
        XCTAssertThrowsError(try FlowLibrary(json: Data("[]".utf8)))
    }

    func testTheSeededChanceIsTheReferences() {
        // hash('anchor|hips') and the first draws of rng('2027-01-04||focus|lower|20|0#0'), from the reference.
        XCTAssertEqual(FlowChance.hash("anchor|hips"), 4142500800)
        var r = FlowChance.Rng("2027-01-04||focus|lower|20|0#0")
        XCTAssertEqual([r.next(), r.next(), r.next()], [0.926415280206129, 0.763440397568047, 0.0553537723608315])
    }
}
