import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The card stack and what the app applies itself (generateRecommendations, autoApplyAdvice), on
   made-up variants of the sample. Each fixture is the old app's queue and the records it wrote,
   made by the web probe on the same variant (never by hand). */
final class StackTests: XCTestCase {
    struct Fixture { var queue: [JSONObject]; var writes: [String: JSONValue?] }
    static func fixture(_ name: String) -> Fixture {
        let url = TrainTests.root.appendingPathComponent("native/Engine/Fixtures/\(name).json")
        let o = try! JSONParser.parse(String(contentsOf: url, encoding: .utf8)).object!
        var w: [String: JSONValue?] = [:]
        for m in o["writes"]?.object ?? JSONObject() { w[m.key] = m.value == .null ? .some(nil) : .some(m.value) }
        return Fixture(queue: (o["queue"]?.array ?? []).compactMap(\.object), writes: w)
    }
    /// The sample with some records changed, on `date` at 07:30 Brisbane.
    static func today(_ change: (inout RecordBag) -> Void, date: String = "2026-06-17") -> Today {
        var r = TrainTests.records
        change(&r)
        let ms = 1_781_645_400_000.0 + Double(Day.between("2026-06-17", date)) * 864e5
        let day = AppDay(today: date, nowMs: ms, timeZone: TimeZone(identifier: "Australia/Brisbane")!)
        let rd = Readings(day: day, records: r, content: TrainMoreTests.content)
        var t = Today(day: day, records: r, content: TrainMoreTests.content)
        t.readiness = rd.sr; t.charge = rd.charge?.charge
        return t
    }
    static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: " Change it", with: "").trimmingCharacters(in: .whitespaces)
    }
    /// The generator's note on a rebuilt week lists what it trimmed; that list is the planner's
    /// own (Build), so a rebuild is compared without it.
    static func noNotes(_ v: JSONValue?) -> String? {
        guard var o = v?.object, var d = o["details"]?.object else { return v?.description }
        d["notes"] = nil; o["details"] = .object(d)
        return JSONValue.object(o).description
    }
    func check(_ t: Today, _ name: String, ignoreNotes: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let f = Self.fixture(name)
        let r = TrainMore.stackAndAuto(t)
        XCTAssertEqual(r.cards.map { "\($0.type) | \($0.title)" }, f.queue.map { "\($0.string("type") ?? "") | \($0.string("title") ?? "")" }, file: file, line: line)
        for (c, q) in zip(r.cards, f.queue) {
            XCTAssertEqual(c.signals.map(Self.plain), (q["signals"]?.array ?? []).compactMap(\.string).map(Self.plain), c.title, file: file, line: line)
            XCTAssertEqual(JSONValue.object(c.meta).description, (q["meta"] ?? .object(JSONObject())).description, c.title, file: file, line: line)
        }
        var got: [String: JSONValue?] = [:]
        for w in r.writes { got[w.key] = w.value }
        XCTAssertEqual(Set(got.keys), Set(f.writes.keys), file: file, line: line)
        for (k, v) in f.writes {
            if ignoreNotes && k.hasPrefix("weekplan:") { XCTAssertEqual(Self.noNotes(got[k] ?? nil), Self.noNotes(v), k, file: file, line: line) }
            else { XCTAssertEqual(got[k]??.description, v?.description, k, file: file, line: line) }
        }
    }

    /// No adjustment yet and nothing under way: Charge (deep low) takes two sets off every lift.
    func testAutoCharge() {
        check(Self.today { r in
            for k in ["autoAdjust:2026-06-17", "logging:2026-06-17", "todayAdjustment:2026-06-17"] { r.set(k, nil) }
        }, "web-auto-charge")
    }

    static func json(_ s: String) -> JSONValue { try! JSONParser.parse(s) }

    /// Sunday: the week closes (planned against logged, the sets, what was missed); a rest day,
    /// so only the review and the injury check.
    func testSunday() {
        check(Self.today({ r in
            var e = r.object("entry:2026-06-17")!; e["date"] = .string("2026-06-21"); r.set("entry:2026-06-21", .object(e))
        }, date: "2026-06-21"), "web-stack-sunday")
    }

    /// Monday's lift gone: back after 11 days (Yes, I was ill / No); the deep squat moved a level
    /// yesterday, so the mobility screen asks for a retest.
    func testBreakAndRetest() {
        check(Self.today { r in
            r.set("training:2026-06-15:1781472600000", nil)
            var g = r.object("goals:2026-06-17")!
            var sg = g["skillGoals"]!.array!; var first = sg[0].object!; first["advancedOn"] = .string("2026-06-16"); sg[0] = .object(first)
            g["skillGoals"] = .array(sg); r.set("goals:2026-06-17", .object(g))
        }, "web-stack-break")
    }

    /// A squat every week for seven weeks: Back Squat is due a rotation.
    func testRotation() {
        check(Self.today { r in
            var s = r.object("training:2026-06-04:s13")!
            s["date"] = .string("2026-06-10"); s["timestamp"] = .number(s.number("timestamp")! + 6 * 864e5)
            r.set("training:2026-06-10:s99", .object(s))
        }, "web-stack-rotation")
    }

    /// A 15 km tempo yesterday and a tempo run planned this evening on a short night: the run is
    /// made easy (spacing) and cut to 5 km (the week jumped), Charge takes two sets off the lifts;
    /// the readiness and jump cards leave, the longest-run and hard-share cards stay.
    func testAutoRun() {
        check(Self.today { r in
            r.set("training:2026-06-16:r99", Self.json(#"{"date":"2026-06-16","type":"run","runType":"tempo","distanceKm":15,"durationMin":80,"timestamp":1781600000000}"#))
            r.set("weekplan:2026-06-17:pm", Self.json(#"{"type":"run","details":{"runType":"tempo","distanceKm":10,"targetPace":5.6,"warmup":"x","notes":""}}"#))
            var e = r.object("entry:2026-06-17")!; e["durationHrs"] = .number(5.5); e["restingHR"] = .number(62); r.set("entry:2026-06-17", .object(e))
            for k in ["autoAdjust:2026-06-17", "logging:2026-06-17", "todayAdjustment:2026-06-17"] { r.set(k, nil) }
        }, "web-auto-run")
    }

    /// A tempo run this evening after a short night and a high resting heart rate, with the
    /// session already under way (so nothing is applied): Consider downgrading today's tempo run.
    func testReadinessCard() {
        check(Self.today { r in
            r.set("autoAdjust:2026-06-17", nil)
            r.set("weekplan:2026-06-17:pm", Self.json(#"{"type":"run","details":{"runType":"tempo","distanceKm":10,"targetPace":5.6,"warmup":"x","notes":""}}"#))
            var e = r.object("entry:2026-06-17")!; e["durationHrs"] = .number(5.5); e["restingHR"] = .number(70); r.set("entry:2026-06-17", .object(e))
        }, "web-stack-readiness")
    }

    /// Two more lifting days so the last eight weeks hold steady volume and no lighter week: the
    /// deload is pulled forward to next week, which is planned again as a deload.
    func testAutoDeload() {
        check(Self.today { r in
            for (src, d, id) in [("training:2026-06-04:s13", "2026-06-10", "s98"), ("training:2026-06-06:s11", "2026-06-12", "s99")] {
                var s = r.object(src)!; s["date"] = .string(d); s["timestamp"] = .number(s.number("timestamp")! + 6 * 864e5)
                r.set("training:\(d):\(id)", .object(s))
            }
            r.set("autoAdjust:deload:2026-06-08", nil)
        }, "web-auto-deload", ignoreNotes: true)
    }

    /// Undo on the Charge change: each set back to what it was, the mirror, and the rule kept as
    /// undone (on strength), so it does not apply again today.
    func testAutoUndo() {
        let t = Self.today { r in
            for k in ["autoAdjust:2026-06-17", "logging:2026-06-17", "todayAdjustment:2026-06-17"] { r.set(k, nil) }
        }
        var bag = t.records
        for w in TrainMore.stackAndAuto(t).writes { bag.set(w.key, w.value) }
        let u = AutoAdjust.undo("charge", date: "2026-06-17", records: bag)
        let want = Self.fixture("web-auto-charge-undo").writes
        var got: [String: JSONValue?] = [:]
        for w in u { got[w.key] = w.value }
        XCTAssertEqual(Set(got.keys), Set(want.keys))
        for (k, v) in want { XCTAssertEqual(got[k]??.description, v?.description, k) }
        for w in u { bag.set(w.key, w.value) }
        var t2 = t; t2 = Today(day: t.day, records: bag, content: t.content); t2.readiness = t.readiness
        XCTAssertTrue(TrainMore.stackAndAuto(t2).writes.isEmpty)
    }

    /// A 4 km run yesterday: the week's running is up 18% on its base, the soft flag.
    func testRunRising() {
        check(Self.today { r in
            r.set("training:2026-06-16:r99", Self.json(#"{"date":"2026-06-16","type":"run","runType":"easy","distanceKm":4,"durationMin":25,"timestamp":1781600000000}"#))
        }, "web-stack-runsoft")
    }

    /// Yes, I was ill: the answer, and the return reason the first lifts back read.
    func testBreakAnswer() {
        let t = Self.today { r in r.set("training:2026-06-15:1781472600000", nil) }
        let c = TrainMore.cards(t).first { $0.type == "return_break" }!
        let w = TrainMore.decide(c, accepted: true, today: "2026-06-17", nowMs: t.day.nowMs, records: t.records, content: t.content)
        let want = Self.fixture("web-decide-break").writes
        XCTAssertEqual(Set(w.map(\.key)), Set(want.keys))
        for x in w { XCTAssertEqual(x.value?.description, want[x.key]??.description, x.key) }
    }
}
