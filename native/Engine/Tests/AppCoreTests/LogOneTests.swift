import XCTest
@testable import AppCore
import Engine
import StoreCore

/* One set at a time: the set in front, its words, plus and minus, and where a logged set leads.
   Made-up plan and history throughout. */
final class LogOneTests: XCTestCase {
    typealias L = LogDraftTests
    static let sidePlank = L.ex("Side Plank", 2, 30, 45, #","timedHold":true"#)
    static func sheet(_ plan: [String] = [LockLogTests.squat, LockLogTests.bench], units: String? = nil) -> LogSheet {
        LogSheet(LockLogTests.today(LockLogTests.bag(plan, units: units)))
    }
    @discardableResult static func log(_ s: inout LogSheet, _ li: Int, _ si: Int) -> LogSheet.Tick? { s.tick(lift: li, set: si, nowMs: L.now, picked: nil) }

    func testTheSetInFront() {
        var s = Self.sheet()
        XCTAssertEqual(s.oneLift(nil), 0)
        var o = s.one(lift: 0)!
        XCTAssertEqual(o.name, "Back squat"); XCTAssertEqual(o.line, "Set 1 of 4 \u{00B7} aim for 5 reps")
        XCTAssertEqual(o.load, "85"); XCTAssertEqual(o.loadUnit, "kg"); XCTAssertEqual(o.reps, "5"); XCTAssertEqual(o.repsUnit, "reps")
        XCTAssertEqual(o.rows.map(\.done), [false, false, false, false]); XCTAssertEqual(o.last, "85 kg \u{00D7} 4"); XCTAssertEqual(o.act, .log); XCTAssertEqual(o.button, "Log set 1")
        Self.log(&s, 0, 0)
        o = s.one(lift: 0)!
        XCTAssertEqual(o.set, 1); XCTAssertEqual(o.rows[0], .init(set: 0, label: "Set 1", load: "85", loadUnit: "kg", reps: "5", repsUnit: "reps", done: true)); XCTAssertEqual(o.button, "Log set 2")
        XCTAssertEqual(s.one(lift: 1)!.line, "Set 1 of 2 \u{00B7} aim for 6 to 8 reps")
    }

    /// A row tapped opens that set; the button goes back to the one to do.
    func testAnEarlierSet() {
        var s = Self.sheet()
        Self.log(&s, 0, 0)
        let o = s.one(lift: 0, picked: 0)!
        XCTAssertTrue(o.logged); XCTAssertEqual(o.set, 0); XCTAssertEqual(o.line, "Set 1 of 4 \u{00B7} logged")
        XCTAssertEqual(o.act, .back); XCTAssertEqual(o.button, "Back to set 2")
        // A set that is gone falls back to the next one.
        XCTAssertEqual(s.one(lift: 0, picked: 9)!.set, 1)
    }

    func testThroughToTheEnd() {
        var s = Self.sheet()
        for i in 0..<3 { Self.log(&s, 0, i) }
        XCTAssertNil(s.oneAsks(lift: 0))
        XCTAssertEqual(s.oneSaid(lift: 0, set: 2, front: 0), "Set 3 logged")
        XCTAssertEqual(Self.log(&s, 0, 3)?.next?.lift, 1)
        XCTAssertEqual(s.oneSaid(lift: 0, set: 3, front: 1), "Back squat done. Now bench press")
        XCTAssertEqual(s.oneAsks(lift: 0), "Back squat: how many more reps could you do?")
        // Back on the finished lift: its last set, and the way on.
        XCTAssertEqual(s.one(lift: 0)!.act, .next); XCTAssertEqual(s.one(lift: 0)!.set, 3)
        XCTAssertNil(s.oneTurn(from: 1, by: 1), "no last page while a set is left")
        XCTAssertEqual(s.oneTurn(from: 1, by: -1), 0)
        Self.log(&s, 1, 0)
        XCTAssertNil(Self.log(&s, 1, 1)?.next)
        XCTAssertNil(s.oneLift(s.lifts.count)); XCTAssertEqual(s.oneEnd, "6 sets logged")
        XCTAssertEqual(s.oneSaid(lift: 1, set: 1, front: nil), "Bench press done")
        XCTAssertEqual(s.one(lift: 1)!.act, .end); XCTAssertEqual(s.oneTurn(from: 1, by: 1), 2); XCTAssertEqual(s.oneTurn(from: 2, by: -1), 1)
        // Taken back: the last page gives way to the set, and nothing says it is logged.
        s.lifts[1].sets[1].done = false
        XCTAssertEqual(s.oneLift(s.lifts.count), 1); XCTAssertNil(s.oneSaid(lift: 1, set: 1, front: 1))
    }

    func testBodyweightHoldsAndSides() {
        let s = Self.sheet([L.ex("Pull-Up", 3, 6, 10), Self.sidePlank])
        let p = s.one(lift: 0)!
        XCTAssertNil(p.load); XCTAssertEqual(p.line, "Set 1 of 3 \u{00B7} aim for 6 to 10 reps"); XCTAssertNil(p.last)
        let h = s.one(lift: 1)!
        XCTAssertNil(h.load); XCTAssertEqual(h.repsUnit, "seconds"); XCTAssertEqual(h.line, "Set 1 of 2 \u{00B7} aim for 30 to 45 s each side")
        XCTAssertEqual(s.stepped(lift: 1, set: 0, field: "reps", up: true), 35)
        XCTAssertEqual(s.lifts[0].setText(weight: nil, reps: 8), "8 reps"); XCTAssertEqual(s.lifts[1].setText(weight: 10, reps: 30), "10 kg \u{00D7} 30 s")
    }

    func testWarmUpAndTypes() {
        var s = Self.sheet()
        s.addWarmupSets(lift: 0)
        let n = s.lifts[0].sets.filter(\.warm).count
        XCTAssertEqual(s.one(lift: 0)!.line, "Warm-up 1 of \(n)"); XCTAssertNil(s.one(lift: 0)!.last)
        Self.log(&s, 0, 0)
        XCTAssertEqual(s.one(lift: 0)!.rows.first?.label, "Warm-up 1"); XCTAssertEqual(s.oneSaid(lift: 0, set: 0, front: 0), "Warm-up 1 logged")
        s.setType(lift: 1, set: 1, "f"); s.setType(lift: 1, set: 0, "d")
        XCTAssertEqual(s.one(lift: 1, picked: 1)!.line, "Set 2 of 2 \u{00B7} to failure")
        XCTAssertEqual(s.one(lift: 1)!.line, "Set 1 of 2 \u{00B7} drop set \u{00B7} aim for 6 to 8 reps")
    }

    func testSuperset() {
        var s = Self.sheet()
        _ = s.toggleSuperset(lift: 0)
        XCTAssertEqual(s.oneNote(lift: 1), "Superset with back squat")
        XCTAssertEqual(["RDL", "T-Bar Row", "Romanian Deadlift", "Push-Up"].map(LogSheet.inSentence), ["RDL", "T-bar row", "Romanian deadlift", "push-up"])
        let t = Self.log(&s, 0, 0)
        XCTAssertEqual(t?.next?.lift, 1); XCTAssertNil(t?.restSeconds)
        XCTAssertEqual(s.oneSaid(lift: 0, set: 0, front: 1), "Set 1 logged. Now bench press")
    }

    func testPlusAndMinus() {
        var s = Self.sheet()
        s.plateJump = 2.5
        XCTAssertEqual(s.stepped(lift: 0, set: 0, field: "kg", up: true), 87.5)
        XCTAssertEqual(s.stepped(lift: 0, set: 0, field: "reps", up: false), 4)
        // A weight of your own keeps its odd part, and the jump stays the plates'.
        s.setValue(lift: 0, set: 0, field: "kg", 41.3)
        XCTAssertEqual(s.stepped(lift: 0, set: 0, field: "kg", up: true), 43.8)
        // Never under nothing, never under one rep; no weight starts at one jump.
        s.setValue(lift: 0, set: 0, field: "kg", 1)
        XCTAssertEqual(s.stepped(lift: 0, set: 0, field: "kg", up: false), 0)
        s.setValue(lift: 0, set: 0, field: "kg", 0)
        XCTAssertNil(s.stepped(lift: 0, set: 0, field: "kg", up: false)); XCTAssertEqual(s.stepped(lift: 0, set: 0, field: "kg", up: true), 2.5)
        s.setValue(lift: 0, set: 0, field: "reps", 1)
        XCTAssertNil(s.stepped(lift: 0, set: 0, field: "reps", up: false))
        // Pounds go by five.
        var lb = Self.sheet(units: #"{"w":"lb","d":"km"}"#)
        lb.plateJump = 2.5
        let was = Double(lb.units.weightNumber(lb.lifts[0].sets[0].weight!))!
        lb.setValue(lift: 0, set: 0, field: "kg", lb.stepped(lift: 0, set: 0, field: "kg", up: true))
        XCTAssertEqual(lb.one(lift: 0)!.load, JS.str(was + 5))
    }

    /// A lift done with a weight asks for it when it has none; a push-up, a plank and a jump never do.
    func testAsksForAWeight() {
        func loaded(_ n: String) -> Bool { LogSheet.kind(n, JSONObject([]), content: TrainMoreTests.content).loaded }
        for n in ["Goblet Squat", "Lat Pulldown", "Leg Press", "Back Squat"] { XCTAssert(loaded(n), n) }
        for n in ["Push-Up", "Side Plank", "Pull-Up", "Box Jump"] { XCTAssertFalse(loaded(n), n) }
        var s = Self.sheet()
        XCTAssertFalse(s.one(lift: 0)!.asksLoad)
        for i in s.lifts[0].sets.indices { s.lifts[0].sets[i].weight = nil }
        XCTAssert(s.one(lift: 0)!.asksLoad)
    }

    func testThePictures() {
        let day = TrainMoreTests.day
        func open(_ k: String) -> LogSheet {
            var r = TrainMoreTests.records
            for w in LogOneDemo.writes(k, day: day, records: r, content: TrainMoreTests.content) { r.set(w.key, w.value) }
            return LogSheet(Today(day: day, records: r, content: TrainMoreTests.content, sessionType: "strength", slot: "am"))
        }
        let a = open("logone"), o = a.one(lift: 0)!
        XCTAssertEqual(o.line, "Set 2 of 4 \u{00B7} aim for 3 to 6 reps"); XCTAssertEqual(o.load, "107.5"); XCTAssertEqual(o.last, "105 kg \u{00D7} 5")
        let h = open("logonehold").one(lift: 0)!
        XCTAssertEqual(h.name, "Side plank"); XCTAssertEqual(h.repsUnit, "seconds"); XCTAssertNil(h.load); XCTAssertEqual(h.set, 1)
        XCTAssertEqual(open("logonenext").next?.set, 3)
        XCTAssertNil(open("logonedone").oneLift(nil))
    }
}
