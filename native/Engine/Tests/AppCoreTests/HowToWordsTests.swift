import XCTest
import Foundation
@testable import AppCore
import Engine

/* The How-to words: every lift in the library has its own entry (or is a declared alias of one),
   every entry has the full shape, and the copy keeps to the house rules. */
final class HowToWordsTests: XCTestCase {
    static let content = TrainTests.content
    static let ids = content.libraryOrder
    static let frontMoves: Set<String> = ["squat", "hinge", "lunge"]
    static let standingPresses: Set<String> = ["overhead_press", "dumbbell_shoulder_press", "push_press", "push_jerk"]

    func how(_ id: String) -> HowTo { HowTo(name: Self.content.library.byId[id]!.name, content: Self.content) }

    func testEveryLibraryLiftHasItsOwnWords() {
        XCTAssertEqual(Self.ids.count, 254)
        var own = 0, aliased = 0
        for id in Self.ids {
            guard let src = HowToWords.source(id) else { XCTFail("no words for \(id)"); continue }
            if src == id { own += 1 } else { aliased += 1; XCTAssertEqual(HowToWords.alias[id], src) }
        }
        XCTAssertEqual(own, 249); XCTAssertEqual(aliased, 5)
        // Nothing in the table or the alias list that the library does not have.
        let lib = Set(Self.ids)
        for k in HowToWords.all.keys { XCTAssertTrue(lib.contains(k), "stray entry \(k)") }
        for (k, v) in HowToWords.alias {
            XCTAssertTrue(lib.contains(k), k); XCTAssertNotNil(HowToWords.all[v], v); XCTAssertNil(HowToWords.all[k], "\(k) is both")
        }
    }

    /// The name on the card finds the lift's own words, not the family's.
    func testNamesResolveToTheirOwnEntry() {
        var missed: [String] = []
        for id in Self.ids {
            let h = how(id)
            if h.wordsId != HowToWords.source(id) { missed.append("\(id) -> \(h.wordsId ?? "family")") }
        }
        XCTAssertEqual(missed, [])
        // The plain lift, not the slow-lowering one that shares its alias.
        XCTAssertEqual(HowTo(name: "Reverse Wrist Curl", content: Self.content).wordsId, "reverse_wrist_curl")
    }

    func testShape() {
        var every: [String: HowToWords.Words] = HowToWords.all
        for (k, v) in HowToWords.families { every["family:" + k] = v }
        every["any"] = HowToWords.anyLift
        for (id, w) in every {
            XCTAssertEqual(w.cues.count, 3, id)
            XCTAssertTrue(HowTo.joints.contains(w.fault.joint), id)
            XCTAssertLessThanOrEqual(w.setup.count, 3, id)
            for c in w.setup {
                XCTAssertLessThan(c.text.count, 40, "\(id): \(c.text)")
                XCTAssertTrue(HowTo.joints.contains(c.joint), id)
                XCTAssertFalse(c.text.hasSuffix("."), "\(id): \(c.text)")
            }
            XCTAssertEqual(w.held.count, 3, id)
            XCTAssertEqual(w.breath.pattern.count, 3, id)
            XCTAssertFalse(w.breath.line.isEmpty, id)
            for c in w.cues { XCTAssertLessThanOrEqual(c.count, 90, "\(id): \(c)") }
            XCTAssertLessThanOrEqual(w.fault.name.count, 28, "\(id): \(w.fault.name)")
            XCTAssertLessThanOrEqual(w.fault.fix.count, 110, "\(id): \(w.fault.fix)")
            XCTAssertFalse(w.fault.name.hasSuffix("."), id)
            if let s = w.side { XCTAssertTrue((2...5).contains(s.title.split(separator: " ").count), "\(id): \(s.title)") }
            if let s = w.front { XCTAssertTrue((2...5).contains(s.title.split(separator: " ").count), "\(id): \(s.title)") }
            var all = w.cues + w.held + [w.fault.name, w.fault.fix, w.breath.line] + w.setup.map(\.text)
            all += [w.fault.cause, w.setupLine, w.side?.title, w.side?.line, w.front?.title, w.front?.line].compactMap { $0 }
            for t in all {
                XCTAssertFalse(t.isEmpty, id)
                for bad in [" - ", "\u{2014}", "\u{2013}", ";", "!", "ensure", "utilize", "utilise", " kg", " lb", " cm"] {
                    XCTAssertFalse(t.lowercased().contains(bad), "\(id): \(t)")
                }
                XCTAssertEqual(t, t.trimmingCharacters(in: .whitespaces), id)
            }
            for t in w.cues + w.held + [w.fault.fix, w.breath.line] { XCTAssertTrue(t.hasSuffix("."), "\(id): \(t)") }
        }
    }

    func testHowToCarriesTheShape() {
        for id in Self.ids {
            let h = how(id)
            XCTAssertEqual(h.cues.map(\.phase), [.setup, .down, .up], id)
            XCTAssertEqual(h.held.count, 3, id); XCTAssertEqual(h.breath.count, 3, id)
            XCTAssertEqual(h.phaseLabels.count, 3, id); XCTAssertEqual(h.ends.count, 2, id)
            XCTAssertEqual(h.bad, h.fault.name + ".", id)
            XCTAssertEqual(h.cueTexts, h.cues.map(\.text), id)
        }
    }

    func testNoTwoLiftsShareTheirCues() {
        var seen: [String: String] = [:]
        for (id, w) in HowToWords.all.sorted(by: { $0.key < $1.key }) {
            let k = w.cues.joined(separator: "|")
            if let other = seen[k] { XCTFail("\(id) and \(other) have the same cues") }
            seen[k] = id
        }
    }

    /// A front look-for only where a front view teaches something: squats, hinges, lunges, standing presses.
    func testFrontOnlyWhereItTeaches() {
        var n = 0
        for (id, w) in HowToWords.all where w.front != nil {
            n += 1
            let mv = Self.content.library.byId[id]?.movement ?? ""
            XCTAssertTrue(Self.frontMoves.contains(mv) || Self.standingPresses.contains(id), id)
        }
        XCTAssertGreaterThan(n, 20)
        for (k, w) in HowToWords.families { XCTAssertNil(w.front, k) }
    }

    /// Holds, carries and gentle drills never tell anyone to hold their breath.
    func testNoBreathHoldingOnHoldsAndLongWork() {
        for (id, w) in HowToWords.all where w.move == .hold || Self.content.library.byId[id]?.movement == "carry" {
            XCTAssertFalse(w.breath.pattern.contains(.hold), id)
        }
        for (id, w) in HowToWords.all where w.breath.pattern.contains(.hold) {
            let e = Self.content.library.byId[id]
            XCTAssertTrue(["main_strength", "secondary_strength", "power"].contains(e?.category ?? ""), id)
        }
    }

    func testPhaseAndHeld() {
        XCTAssertEqual(HowTo.phase(k: 0, returning: false), .setup)
        XCTAssertEqual(HowTo.phase(k: 0.05, returning: true), .setup)
        XCTAssertEqual(HowTo.phase(k: 0.5, returning: false), .down)
        XCTAssertEqual(HowTo.phase(k: 1, returning: false), .down)
        XCTAssertEqual(HowTo.phase(k: 1, returning: true), .up)
        XCTAssertEqual(HowTo.phase(k: 0.3, returning: true), .up)
        XCTAssertEqual([0, 0.2, 0.25, 0.5, 0.74, 0.75, 1].map(HowTo.heldIndex), [0, 0, 1, 1, 1, 2, 2])
    }

    func testFallbacks() {
        let odd = HowTo(name: "Zercher Something Odd", content: Self.content)
        XCTAssertNil(odd.wordsId); XCTAssertEqual(odd.cueTexts, HowToWords.anyLift.cues); XCTAssertNil(odd.front)
        XCTAssertEqual(HowToWords.family(movement: "squat", category: "power").fault.joint, "knee")
        XCTAssertEqual(HowToWords.family(movement: "push", category: "isolation").fault.name, "Swinging the weight")
        XCTAssertEqual(HowToWords.family(movement: nil, category: nil).cues, HowToWords.families["push"]!.cues)
        let sq = HowTo(name: "Back Squat", content: Self.content)
        XCTAssertEqual(sq.fault.joint, "knee"); XCTAssertEqual(sq.setup.count, 3)
        XCTAssertEqual(sq.breath, [.in_, .hold, .out]); XCTAssertEqual(sq.phaseLabels, ["Set up", "Down", "Up"])
        XCTAssertEqual(sq.side?.title, "Bar over mid-foot"); XCTAssertEqual(sq.front?.title, "Knees over the toes")
        XCTAssertEqual(HowTo(name: "Deadlift", content: Self.content).phaseLabels, ["Set up", "Up", "Down"])
        XCTAssertEqual(HowTo(name: "Seated Calf Raise (machine)", content: Self.content).wordsId, "seated_calf_raise")
    }
}
