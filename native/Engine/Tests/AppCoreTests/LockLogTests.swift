import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Logging the set from the Lock Screen: which set is next, what the button says, what a press
   writes and what shows after it. Made-up plan and history throughout. */
final class LockLogTests: XCTestCase {
    static let T = LogDraftTests.T, now = LogDraftTests.now
    static let squat = LogDraftTests.ex("Back Squat", 4, 5, 5, #","exerciseId":"back_squat","area":"quads_knees","isMainLift":true"#)
    static let bench = LogDraftTests.ex("Bench Press", 2, 6, 8, #","exerciseId":"bench_press""#)
    static func did(_ name: String, _ w: Double, _ reps: Int, sets: Int = 3) -> String { #"{"name":"\#(name)","sets":\#(sets),"reps":\#(reps),"weight":\#(w)}"# }
    /// Squat 4 × 5 at 85 and bench 2 × 6–8 at 60 planned; both done three days ago.
    static func bag(_ plan: [String] = [squat, bench], units: String? = nil) -> RecordBag {
        var more: [(String, JSONValue)] = [("training:2026-06-14:1", LogDraftTests.done("2026-06-14", did("Back Squat", 85, 4, sets: 4) + "," + did("Bench Press", 60, 7, sets: 2)))]
        if let u = units { more.append(("settings:units", LogDraftTests.j(u))) }
        return LogDraftTests.bag(plan, more)
    }
    static func today(_ r: RecordBag) -> Today { LockLog.today(day: LogDraftTests.today(r).day, records: r, content: TrainMoreTests.content, slot: "am")! }
    /// A press, as the app handles it: log, write, read back.
    @discardableResult static func press(_ r: inout RecordBag, _ lift: String, _ set: Int, at: Double = now) -> (logged: LockLog.Logged?, shown: LockLog.Shown) {
        let done = LockLog.log(today(r), lift: lift, set: set, nowMs: at, picked: nil)
        if let done { LogDraftTests.apply(done.writes, &r) }
        return (done, LockLog.shown(today(r), lift: lift, set: set))
    }

    func testWhatTheLockScreenSays() {
        var l = LogSheet(Self.today(Self.bag()))
        XCTAssertEqual(l.lifts[0].sets.map(\.weight), [85, 85, 85, 85])
        l.lifts[0].sets[0].done = true; l.lifts[0].sets[1].done = true
        let s = l.lockState(l.upNext(after: 0))
        XCTAssertEqual(s.up?.lift, "Back Squat"); XCTAssertEqual(s.up?.set, 2)
        XCTAssertEqual(s.up?.setLine, "Set 3 of 4")
        XCTAssertEqual(s.up?.next, "Next: 85 kg \u{00D7} 5")
        XCTAssertEqual(s.up?.button, "Log 85 \u{00D7} 5")
        XCTAssertEqual(s.up?.spoken, "Log set 3 of 4, Back Squat, 85 kg \u{00D7} 5")
        XCTAssertNil(s.done); XCTAssertEqual(s.day, Self.T); XCTAssertEqual(s.slot, "am")
        // Nothing left.
        XCTAssertEqual(l.lockState(nil), LockState(up: nil, done: "Last set done. Open to finish.", day: Self.T, slot: "am"))
    }
    func testWordsInPoundsAndWithoutAWeight() {
        let lb = LogSheet(Self.today(Self.bag(units: #"{"w":"lb","d":"km"}"#)))
        let u = lb.lockState((0, 0)).up
        XCTAssertTrue(lb.units.lb, "the sample's unit setting is read")
        XCTAssertEqual(u?.next, "Next: " + lb.units.weight(lb.lifts[0].sets[0].weight!) + " \u{00D7} 5")
        XCTAssertEqual(u?.button, "Log " + lb.units.weightNumber(lb.lifts[0].sets[0].weight!) + " \u{00D7} 5")
        // Bodyweight: reps alone.
        let bw = LogSheet(Self.today(LogDraftTests.bag([LogDraftTests.ex("Pull-Up", 3, 6, 6)])))
        XCTAssertEqual(bw.lockState((0, 0)).up?.next, "Next: 6 reps"); XCTAssertEqual(bw.lockState((0, 0)).up?.button, "Log 6 reps")
        XCTAssertEqual(bw.lockState((0, 1)).up?.setLine, "Set 2 of 3")
    }

    /// The press writes exactly what the app's own tick writes, and the sheet read back shows the set.
    func testOnePath() {
        var r = Self.bag()
        var sheet = LogSheet(Self.today(r))
        let tick = sheet.tick(lift: 0, set: 0, nowMs: Self.now, picked: nil)!
        let press = LockLog.log(Self.today(r), lift: "Back Squat", set: 0, nowMs: Self.now, picked: nil)!
        XCTAssertEqual(press.writes.map(\.key), tick.writes.map(\.key))
        XCTAssertEqual(press.writes.map(\.value), tick.writes.map(\.value))
        XCTAssertEqual(press.restSeconds, tick.restSeconds); XCTAssertGreaterThan(press.restSeconds ?? 0, 0)
        // The first set starts the session's clock, as in the app.
        XCTAssertTrue(press.writes.contains { $0.key == "logging:\(Self.T)" })
        XCTAssertTrue(press.writes.contains { $0.key == "logdraft:\(Self.T):am" })
        LogDraftTests.apply(press.writes, &r)
        let back = LogSheet(LogDraftTests.today(r))
        XCTAssertEqual(back.lifts[0].sets.map(\.done), [true, false, false, false])
        XCTAssertEqual(back.lifts, sheet.lifts)
        XCTAssertEqual(tick.lock.up?.setLine, "Set 2 of 4"); XCTAssertEqual(tick.next?.set, 1)
        XCTAssertEqual(tick.lines?.detail, "Set 1 of 4 \u{00B7} 85 kg \u{00D7} 5")
        XCTAssertEqual(tick.lines?.next, "Next \u{00B7} 85 kg \u{00D7} 5")
    }

    /// Set by set through the session: on to the next lift after a lift's last set, and the last line at the end.
    func testThroughTheSession() {
        var r = Self.bag()
        for i in 0..<3 {
            let p = Self.press(&r, "Back Squat", i, at: Self.now + Double(i) * 120_000)
            XCTAssertNotNil(p.logged); XCTAssertTrue(p.shown.isIn)
            XCTAssertEqual(p.shown.lock.up?.setLine, "Set \(i + 2) of 4"); XCTAssertEqual(p.shown.lock.up?.lift, "Back Squat")
            XCTAssertEqual(p.shown.lock.up?.set, i + 1)
        }
        // The squat's last set: the bench's first is next, with its own weight and reps.
        var p = Self.press(&r, "Back Squat", 3)
        XCTAssertEqual(p.shown.lock.up?.lift, "Bench Press"); XCTAssertEqual(p.shown.lock.up?.set, 0)
        XCTAssertEqual(p.shown.lock.up?.setLine, "Set 1 of 2")
        XCTAssertEqual(p.shown.lock.up?.next, "Next: 60 kg \u{00D7} 8"); XCTAssertEqual(p.shown.lock.up?.button, "Log 60 \u{00D7} 8")
        XCTAssertEqual(p.shown.lines?.exercise, "Back Squat"); XCTAssertEqual(p.shown.lines?.next, "Next \u{00B7} Bench Press \u{00B7} 60 kg \u{00D7} 8")
        XCTAssertNotNil(p.logged?.restSeconds)
        XCTAssertEqual(p.shown.nextLift, 1); XCTAssertEqual(p.shown.nextSet, 0)
        p = Self.press(&r, "Bench Press", 0)
        XCTAssertEqual(p.shown.lock.up?.setLine, "Set 2 of 2")
        // The last set of the last lift: no rest, no button, the closing line.
        p = Self.press(&r, "Bench Press", 1)
        XCTAssertNotNil(p.logged); XCTAssertNil(p.logged?.restSeconds)
        XCTAssertNil(p.shown.lock.up); XCTAssertEqual(p.shown.lock.done, "Last set done. Open to finish.")
        XCTAssertEqual(p.shown.lines?.next, "Last set of the session")
        // Opened afterwards, the sheet has every set, and Finish saves them.
        let l = LogSheet(LogDraftTests.today(r))
        XCTAssertEqual(l.doneSets, 6); XCTAssertEqual(l.totalSets, 6)
        let saved = LogDraftTests.lifts(l.saveRecords(nowMs: Self.now + 900_000))
        XCTAssertEqual(saved.map { $0.number("sets") }, [4, 2]); XCTAssertEqual(saved.map { $0.number("weight") }, [85, 60])
    }

    /// The same press twice logs one set: by the half second, and by the set it names.
    func testOnePressOneSet() {
        XCTAssertFalse(LockLog.isRepeat(nowMs: 1000, lastMs: nil))
        XCTAssertTrue(LockLog.isRepeat(nowMs: 1400, lastMs: 1000)); XCTAssertTrue(LockLog.isRepeat(nowMs: 1500, lastMs: 1000))
        XCTAssertFalse(LockLog.isRepeat(nowMs: 1501, lastMs: 1000))
        var r = Self.bag()
        XCTAssertNotNil(Self.press(&r, "Back Squat", 0).logged)
        // A second later the Lock Screen had not redrawn and the same button is pressed: nothing more is logged.
        let again = Self.press(&r, "Back Squat", 0, at: Self.now + 1000)
        XCTAssertNil(again.logged); XCTAssertTrue(again.shown.isIn)
        XCTAssertEqual(again.shown.lock.up?.setLine, "Set 2 of 4")
        XCTAssertEqual(LogSheet(LogDraftTests.today(r)).doneSets, 1)
    }

    /// What the app had in its draft stays: an edited weight, an added set, reps in reserve.
    func testNothingInTheDraftIsLost() {
        var r = Self.bag()
        var l = LogSheet(Self.today(r))
        l.setValue(lift: 0, set: 0, field: "kg", 87.5)
        l.addSet(lift: 1)
        l.lifts[1].rir = 2
        _ = l.tick(lift: 0, set: 0, nowMs: Self.now, picked: nil)
        LogDraftTests.apply(l.draftRecords(nowMs: Self.now), &r)
        // The app is gone from memory; the press reads the draft from storage.
        let p = Self.press(&r, "Back Squat", 1, at: Self.now + 150_000)
        XCTAssertEqual(p.shown.lock.up?.next, "Next: 87.5 kg \u{00D7} 5")
        let back = LogSheet(LogDraftTests.today(r))
        XCTAssertEqual(back.lifts[0].sets.map(\.weight), [87.5, 87.5, 87.5, 87.5])
        XCTAssertEqual(back.lifts[0].sets.map(\.done), [true, true, false, false])
        XCTAssertEqual(back.lifts[1].sets.count, 3); XCTAssertEqual(back.lifts[1].rir, 2)
        // The clock's start is the first set's, not the press's.
        XCTAssertEqual(r.object("logging:\(Self.T)")?.number("at"), LogSheet.startedAt(r, date: Self.T, slot: "am"))
        XCTAssertFalse(p.logged!.writes.contains { $0.key == "logging:\(Self.T)" })
    }

    /// A press for a set that is not there logs nothing and the Lock Screen is put right.
    func testStalePresses() {
        var r = Self.bag()
        XCTAssertNil(Self.press(&r, "Deadlift", 0).logged)
        XCTAssertNil(Self.press(&r, "Back Squat", 9).logged)
        let p = Self.press(&r, "Deadlift", 0)
        XCTAssertFalse(p.shown.isIn); XCTAssertEqual(p.shown.lock.up?.lift, "Back Squat"); XCTAssertEqual(p.shown.lock.up?.set, 0)
        XCTAssertEqual(LogSheet(LogDraftTests.today(r)).doneSets, 0)
        // The session already saved: no session to log to.
        var l = LogSheet(Self.today(r)); l.allDone()
        LogDraftTests.apply(l.saveRecords(nowMs: Self.now), &r)
        XCTAssertNil(LockLog.today(day: LogDraftTests.today(r).day, records: r, content: TrainMoreTests.content, slot: "am"))
        XCTAssertNil(LockLog.today(day: LogDraftTests.today(r).day, records: r, content: TrainMoreTests.content, slot: "noon"))
        // A slot that holds a run is not a lift to log.
        let run = RecordBag([(key: "weekplan:\(Self.T):am", value: LogDraftTests.j(#"{"type":"run","details":{"distanceKm":5}}"#))])
        XCTAssertNil(LockLog.today(day: LogDraftTests.today(run).day, records: run, content: TrainMoreTests.content, slot: "am"))
    }

    /// A superset: the other half is next and no rest runs between the halves.
    func testSuperset() {
        var r = Self.bag()
        var l = LogSheet(Self.today(r))
        XCTAssertNotNil(l.toggleSuperset(lift: 0))
        LogDraftTests.apply(l.draftRecords(nowMs: Self.now), &r)
        var p = Self.press(&r, "Back Squat", 0)
        XCTAssertNil(p.logged?.restSeconds)
        XCTAssertEqual(p.shown.lock.up?.lift, "Bench Press"); XCTAssertEqual(p.shown.lock.up?.set, 0)
        p = Self.press(&r, "Bench Press", 0)
        XCTAssertNotNil(p.logged?.restSeconds)
        XCTAssertEqual(p.shown.lock.up?.lift, "Back Squat"); XCTAssertEqual(p.shown.lock.up?.set, 1)
    }

    func testPlusThirty() {
        XCTAssertEqual(LockLog.addThirty(endsMs: 100_000, nowMs: 40_000), 130_000)
        XCTAssertNil(LockLog.addThirty(endsMs: 100_000, nowMs: 100_000))
        XCTAssertNil(LockLog.addThirty(endsMs: nil, nowMs: 0))
        // The app's own +30 s moves the end by the same.
        var t = RestTimer(seconds: 90, nowMs: 0); t.addThirty()
        XCTAssertEqual(t.endsAtMs, LockLog.addThirty(endsMs: 90_000, nowMs: 10_000))
    }
}
