import XCTest
import Foundation
@testable import AppCore

final class FlowPlayerTests: XCTestCase {
    static func step(_ id: String, secs: Int, ready: Int, reps: Int? = nil, side: String? = nil) -> FlowStep {
        FlowStep(id: id, name: id.capitalized, side: side, base: "back", secs: secs, reps: reps, per: reps.map { secs / $0 }, ready: ready,
                 phase: "work", chain: nil, cue: "slow and easy", method: "P", anchor: false)
    }
    static let made = FlowSession(date: "2027-01-04", shape: "wake", focus: "full", style: "flow", arc: "up", minutes: 1, seconds: 67, anchor: nil,
                                  steps: [step("a", secs: 20, ready: 5), step("b", secs: 24, ready: 3, reps: 6), step("c", secs: 10, ready: 5)], moves: ["a", "b", "c"])

    func testTheClockWalksEveryPart() {
        let c = FlowClock(Self.made)
        XCTAssertEqual(c.starts, [0, 25, 52]); XCTAssertEqual(c.total, 67)
        var m = c.moment(at: 0)
        XCTAssertEqual([m.index, m.left], [0, 5]); XCTAssertTrue(m.ready)
        m = c.moment(at: 5.2)
        XCTAssertEqual([m.index, m.left], [0, 20]); XCTAssertFalse(m.ready)
        m = c.moment(at: 24.9)
        XCTAssertEqual(m.left, 1)
        m = c.moment(at: 26)
        XCTAssertEqual(m.index, 1); XCTAssertTrue(m.ready); XCTAssertEqual(m.repsLeft, 6)
        m = c.moment(at: 28.1)                       // the first rep under way: all six still to count
        XCTAssertEqual(m.repsLeft, 6); XCTAssertFalse(m.ready)
        m = c.moment(at: 28 + 20.5)                  // 3.5 s left of 4 s reps: the last one
        XCTAssertEqual(m.repsLeft, 1)
        m = c.moment(at: 66.9)
        XCTAssertEqual(m.index, 2); XCTAssertFalse(m.finished)
        m = c.moment(at: 67)
        XCTAssertTrue(m.finished); XCTAssertEqual(m.progress, 1)
        XCTAssertEqual(c.moment(at: -3).index, 0)
        XCTAssertEqual([c.done(at: 0), c.done(at: 24.9), c.done(at: 25), c.done(at: 60), c.done(at: 67)], [0, 0, 1, 2, 3])
    }

    func testMorningAndNightByTheHour() {
        XCTAssertEqual([2, 3, 6, 14, 15, 21, 23, 0].map { FlowDay.part(hour: $0) }, [.night, .morning, .morning, .morning, .night, .night, .night, .night])
        XCTAssertEqual(FlowDay.step(.morning, from: 8, longer: true), 10)
        XCTAssertNil(FlowDay.step(.morning, from: 8, longer: false))
        XCTAssertNil(FlowDay.step(.night, from: 20, longer: true))
        var bag = RecordBag()
        XCTAssertEqual(FlowDay.minutes(.night, bag), 10)
        let w = FlowDay.keep(.night, minutes: 15, bag); bag.set(w.key, w.value)
        XCTAssertEqual(FlowDay.minutes(.night, bag), 15)
        XCTAssertEqual(FlowDay.minutes(.morning, bag), 8)
        XCTAssertEqual(FlowDay.line(.morning, minutes: 8), "Eight minutes, from the floor up to standing.")
        XCTAssertEqual(FlowDay.title(Self.step("a", secs: 20, ready: 5, side: "L")), "A \u{00B7} left")
        XCTAssertEqual(FlowDay.cue(Self.made.steps[0]), "Slow and easy.")
    }
}

extension FlowPlayerTests {
    static let library: FlowLibrary = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return try! FlowLibrary(json: Data(contentsOf: url.appendingPathComponent("spec/flow.json")))
    }()

    /// Every length offered, morning and night, over a fortnight with each session fed back: a session
    /// every time, near its length, and the saved record reads back as the next one's history.
    func testEveryMorningAndNightHasASession() {
        let lib = Self.library
        for p in [FlowDay.Part.morning, .night] { for m in FlowDay.lengths(p) {
            var bag = RecordBag()
            for d in 0..<14 {
                let date = String(format: "2027-01-%02d", 4 + d)
                guard let s = FlowDay.session(p, date: date, minutes: m, records: bag, library: lib) else { XCTFail("\(p) \(m) \(date)"); continue }
                XCTAssertEqual(s.minutes, m)
                XCTAssertLessThan(abs(FlowClock(s).total - Double(m * 60)), 30, "\(p) \(m) \(date)")
                XCTAssertEqual(s.shape, p == .morning ? "wake" : "wind")
                for w in FlowDay.record(s, part: p, done: s.steps.count, date: date, nowMs: 1_800_000_000_000 + Double(d) * 86_400_000, startedMs: nil, library: lib) { bag.set(w.key, w.value) }
            }
            XCTAssertEqual(FlowDay.history(bag).count, 12)
            XCTAssertEqual(FlowDay.history(bag).first?.date, "2027-01-17")
        } }
    }

    /// Every focus, morning and night, every length, a fortnight fed back: always a session, and the upper
    /// back one spends most of its work on the mid-back, shoulder blades, chest, shoulders and neck.
    func testEveryFocusHasASession() {
        let lib = Self.library, near: Set<String> = ["spine", "scap", "chest", "shoulders", "neck"]
        for f in FlowDay.Focus.allCases where f != .full { for p in [FlowDay.Part.morning, .night] { for m in FlowDay.lengths(p) {
            var bag = RecordBag(); var on = 0.0, all = 0.0
            for d in 0..<14 {
                let date = String(format: "2027-01-%02d", 4 + d)
                guard let s = FlowDay.session(p, focus: f, date: date, minutes: m, records: bag, library: lib) else { XCTFail("\(f) \(p) \(m) \(date)"); continue }
                XCTAssertEqual(s.minutes, m)
                for st in s.steps where st.phase == "work" {
                    let a = lib.move(st.id)?.areas ?? [:]
                    all += Double(st.secs); on += Double(st.secs) * a.filter { near.contains($0.key) }.values.reduce(0, +) / max(0.0001, a.values.reduce(0, +))
                }
                for w in FlowDay.record(s, part: p, done: s.steps.count, date: date, nowMs: 1_800_000_000_000 + Double(d) * 86_400_000, startedMs: nil, library: lib) { bag.set(w.key, w.value) }
            }
            XCTAssertEqual(FlowDay.history(bag).count, 12)
            if f == .upperBack { XCTAssertGreaterThan(on / all, 0.6, "\(p) \(m): \(on / all)") }
        } } }
        var bag = RecordBag()
        XCTAssertEqual(FlowDay.focus(bag), .full)
        let w = FlowDay.keep(.upperBack, bag); bag.set(w.key, w.value)
        let k = FlowDay.keep(.night, minutes: 15, bag); bag.set(k.key, k.value)
        XCTAssertEqual(FlowDay.focus(bag), .upperBack); XCTAssertEqual(FlowDay.minutes(.night, bag), 15)
        XCTAssertEqual(FlowDay.line(.night, focus: .upperBack, minutes: 10), "Ten minutes of slow holds for your upper back. It ends lying down.")
        XCTAssertEqual(FlowDay.line(.morning, focus: .lower, minutes: 8), "Eight minutes for your hips and legs, from the floor up to standing.")
    }

    func testTheRecordIsAMobilitySession() {
        let lib = Self.library, bag = RecordBag()
        let s = FlowDay.session(.night, date: "2027-01-04", minutes: 10, records: bag, library: lib)!
        XCTAssertTrue(FlowDay.record(s, part: .night, done: 0, date: "2027-01-04", nowMs: 1, startedMs: nil, library: lib).isEmpty)
        let w = FlowDay.record(s, part: .night, done: s.steps.count, date: "2027-01-04", nowMs: 1_800_000_000_000, startedMs: 1_799_999_400_000, library: lib)
        XCTAssertEqual(w.map(\.key), ["training:2027-01-04:1800000000000", "sessionSummary:2027-01-04"])
        let r = w[0].value!.object!
        XCTAssertEqual([r.string("type"), r.string("slot"), r.string("date")], ["mobility", "pm", "2027-01-04"])
        let rows = r["stretches"]!.array!.compactMap(\.object)
        XCTAssertEqual(Set(rows.compactMap { $0.string("name") }).count, rows.count)          // one row a move, both sides in it
        XCTAssertEqual(rows.count, Set(s.steps.map(\.id)).count)
        XCTAssertTrue(rows.allSatisfy { ($0.number("holdSeconds") != nil) != ($0.number("reps") != nil) })
        XCTAssertEqual(r.number("totalHoldSeconds"), Double(s.steps.filter { $0.reps == nil }.reduce(0) { $0 + $1.secs }))
        XCTAssertEqual(r["flow"]?.object?.string("part"), "night")
        // Left early after three steps: only those are logged.
        let early = FlowDay.record(s, part: .night, done: 3, date: "2027-01-04", nowMs: 2, startedMs: nil, library: lib)[0].value!.object!
        XCTAssertEqual(early["stretches"]!.array!.count, Set(s.steps.prefix(3).map(\.id)).count)
        XCTAssertFalse(FlowDay.meta(s, library: lib).isEmpty)
        XCTAssertEqual(FlowDay.strip(s).count, 5)
    }
}
