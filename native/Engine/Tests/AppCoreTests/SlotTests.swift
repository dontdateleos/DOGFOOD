import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Two sessions on one day, against spec/golden-slots.json: the made-up sample with an upper-body
   lift added in today's evening slot. Each case changes a few records on top of the sample, then
   asks which session each way in finds (findLoggedSession, todaysBlockAnySlot, freeSlotOn, the
   floating button and the strip), or opens one slot in the log sheet and saves it, and must write
   exactly what the old app wrote. The web's answers come from the running app (tools/spec-cases.js
   via tools/spec-dump.mjs), never by hand. */
final class SlotTests: XCTestCase {
    static let golden = try! JSONParser.parse(String(contentsOf: TrainTests.root.appendingPathComponent("spec/golden-slots.json"), encoding: .utf8)).object!
    static let T = "2026-06-17"
    static let nowMs = 1_781_645_400_000.0

    static func cases(_ name: String) -> JSONObject {
        (golden["cases"]?.array ?? []).compactMap(\.object).first { $0.string("name") == name }!
    }
    /// The sample with the case's changes (null deletes).
    static func records(_ c: JSONObject) -> RecordBag {
        var r = TrainTests.records
        for m in c.object("changes") ?? JSONObject() { r.set(m.key, m.value == .null ? nil : m.value) }
        return r
    }
    /// Today on one slot (or the card's own), with this morning's readiness and Charge, as Train has it.
    static func today(_ r: RecordBag, date: String = T, type: String? = nil, slot: String? = nil) -> Today {
        let day = AppDay(today: date, nowMs: nowMs + Double(Day.between(T, date)) * 864e5, timeZone: TrainTests.day.timeZone)
        let rd = Readings(day: day, records: r, content: TrainMoreTests.content)
        var t = Today(day: day, records: r, content: TrainMoreTests.content, sessionType: type, slot: slot)
        t.readiness = rd.sr; t.charge = rd.charge?.charge
        return t
    }
    /// The keys the old app's save writes that native keeps as records (the score log and the
    /// celebration marks live elsewhere, and spec-cases leaves them out).
    func checkWrites(_ got: [RecordWrite], over r: RecordBag, want: JSONObject, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        var g: [String: JSONValue?] = [:]
        for w in got { g[w.key] = w.value }
        let changed = g.filter { r[$0.key] != $0.value }
        XCTAssertEqual(changed.keys.sorted(), want.keys.sorted(), name, file: file, line: line)
        for m in want {
            XCTAssertEqual(changed[m.key]??.description, m.value == .null ? nil : m.value.string, "\(name): \(m.key)", file: file, line: line)
        }
    }

    // MARK: which session each way in finds

    func checkWays(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let c = Self.cases(name), w = c.object("ways")!, r = Self.records(c)
        let f = w.object("find")!
        func s(_ v: JSONValue?) -> String? { v == .null ? nil : v?.string }
        XCTAssertEqual(Today.findLoggedSession(r, date: Self.T, slot: "am", type: "strength"), s(f["am"]), "\(name) find am", file: file, line: line)
        XCTAssertEqual(Today.findLoggedSession(r, date: Self.T, slot: "pm", type: "strength"), s(f["pm"]), "\(name) find pm", file: file, line: line)
        XCTAssertEqual(Today.findLoggedSession(r, date: Self.T, slot: nil, type: "strength"), s(f["any"]), "\(name) find any", file: file, line: line)
        XCTAssertEqual(Today.anySlot(r, today: Self.T, type: "strength")?.slot, s(w["anySlot"]), "\(name) todaysBlockAnySlot", file: file, line: line)
        let card = Self.today(r, type: "strength")
        XCTAssertEqual(card.block != nil ? card.slot : nil, s(w["typeSlot"]), "\(name) getTodaysBlockAndSlotForType", file: file, line: line)
        XCTAssertEqual(Today.freeSlot(r, date: Self.T), s(w["freeSlot"]), "\(name) freeSlotOn", file: file, line: line)
        XCTAssertEqual(card.fabSlot, s(w["anySlot"]) ?? s(w["freeSlot"]), "\(name) the floating button's slot", file: file, line: line)
        let fab = w.object("fab")!
        XCTAssertEqual(TrainMore.fabWord(card), fab.string("word"), "\(name) fab word", file: file, line: line)
        XCTAssertEqual(TrainMore.holdArmed(card), fab.bool("armed"), "\(name) hold armed", file: file, line: line)
        // The strip only shows once logging has started or a lift is saved; before that the web's
        // (hidden) strip reads "Swipe down to log workout".
        XCTAssertEqual(TrainMore.strip(card) ?? "Swipe down to log workout", w.string("strip"), "\(name) strip", file: file, line: line)
        // The log sheet opened on each slot edits that slot's own session.
        for sl in ["am", "pm"] where r.object("weekplan:\(Self.T):\(sl)")?.string("type") == "strength" {
            XCTAssertEqual(Self.today(r, slot: sl).loggedKey, s(f[sl]), "\(name) sheet on \(sl)", file: file, line: line)
        }
        // Train's card says done for a lift saved in either slot (__s2doneTy).
        XCTAssertEqual(TrainScreen(card).state == .done, s(f["any"]) != nil, "\(name) card done", file: file, line: line)
    }
    func testBothPlanned() { checkWays("both planned") }
    func testMorningSaved() { checkWays("morning saved") }
    func testEveningSaved() { checkWays("evening saved") }
    func testSlotlessMorningLift() { checkWays("slotless, morning lift") }
    func testSlotlessMorningRun() { checkWays("slotless, morning run") }

    // MARK: Save on one slot

    func checkSaves(_ name: String, partly: Bool = false, reps: [String: Double] = [:], kg: [String: Double] = [:], file: StaticString = #filePath, line: UInt = #line) {
        let c = Self.cases(name), r = Self.records(c)
        for s in (c["saves"]?.array ?? []).compactMap(\.object) {
            let want = s.object("writes")!
            let slot = s.string("slot")!
            let t = Self.today(r, slot: slot)
            XCTAssertEqual(t.slot, slot, file: file, line: line)
            // The morning score the web recorded with the session (its own readiness model).
            let ms = want.first { $0.key.hasPrefix("training:") }?.value.string
                .flatMap { try? JSONParser.parse($0).object?.number("morningScore") }
            checkWrites(LogSheet(t).saveRecords(nowMs: Self.nowMs, morningScore: ms), over: r, want: Self.now(want, partly: partly, reps: reps, kg: kg), "\(name) \(slot)", file: file, line: line)
        }
    }
    /// The web's writes with the lifts nobody ticked as this app saves them (WebLifting).
    static func now(_ want: JSONObject, partly: Bool = false, reps: [String: Double] = [:], kg: [String: Double] = [:]) -> JSONObject {
        var o = want
        for m in want { if let v = m.value.string.flatMap({ try? JSONParser.parse($0) }) { o[m.key] = .string(WebLifting.now(v, partly: partly, reps: reps, kg: kg).description) } }
        return o
    }
    /// Bench Press: 6 × 77.5 last time, so 7 × 77.5; the old app wrote 5 × 75, eased for a Charge of 12.
    func testSaveEvening() { checkSaves("save evening", reps: ["Bench Press": 7], kg: ["Bench Press": 77.5]) }
    func testSaveEveningAgain() { checkSaves("save evening again", partly: true) }
    func testSaveMorningAfterEvening() { checkSaves("save morning after evening", reps: ["Back Squat": 6]) }
    func testSaveEveningMorningRun() { checkSaves("save evening, morning run", reps: ["Bench Press": 7], kg: ["Bench Press": 77.5]) }

    /// The old code: the card's Today (no slot) took the first lift, so saving "the evening"
    /// overwrote the morning's record. A slot given is the slot saved.
    func testEveningNeverWritesMorning() {
        let c = Self.cases("morning saved"), r = Self.records(c)
        let w = LogSheet(Self.today(r, slot: "pm")).saveRecords(nowMs: Self.nowMs, morningScore: 12)
        XCTAssertFalse(w.contains { $0.key == "training:\(Self.T):1781600000000" })
        XCTAssertTrue(w.contains { $0.key == "training:\(Self.T):1781645400000" && $0.value?.object?.string("slot") == "pm" })
        XCTAssertTrue(w.contains { $0.key == "weekplan:\(Self.T):pm" })
        XCTAssertFalse(w.contains { $0.key == "weekplan:\(Self.T):am" })
    }

    // MARK: Hold to log, Skip today, the day's menu

    func testHoldToLog() {
        let c = Self.cases("hold to log"), r = Self.records(c)
        let card = Self.today(r)
        XCTAssertTrue(TrainMore.holdArmed(card))
        let t = Self.today(r, slot: TrainMore.fabTarget(card)!.slot)
        let want = c.object("writes")!
        let ms = want.first { $0.key.hasPrefix("training:") }?.value.string.flatMap { try? JSONParser.parse($0).object?.number("morningScore") }
        checkWrites(LogSheet(t).saveRecords(nowMs: Self.nowMs, morningScore: ms), over: r, want: Self.now(want, reps: ["Back Squat": 6]), "hold to log")
    }

    func checkSkip(_ name: String, type: String) {
        let c = Self.cases(name), r = Self.records(c)
        let o = TrainMore.dayAction(.skip, date: Self.T, sessionType: type, day: TrainTests.day, records: r, content: TrainMoreTests.content, charge: 12)!
        checkWrites(o.writes, over: r, want: c.object("writes")!, name)
    }
    func testSkipToday() { checkSkip("skip today", type: "strength") }
    func testSkipTodayRunPicked() { checkSkip("skip today, run picked", type: "run") }

    func testDayOptions() {
        let c = Self.cases("day options"), r = Self.records(c)
        for m in (c["menus"]?.array ?? []).compactMap(\.object) {
            let date = m.string("date")!
            let o = TrainMore.dayOptions(date, day: TrainTests.day, records: r, content: TrainMoreTests.content, charge: 12)
            // What is on the day, with AM and PM when there are two.
            XCTAssertEqual(o.now.map { $0.title + ($0.slot ?? "") }, (m["now"]?.array ?? []).compactMap(\.string), date)
            let acts = (m["acts"]?.array ?? []).compactMap(\.object).filter { ["edit", "add"].contains($0.string("act") ?? "") }
            let subs = o.rows.first { $0.key == "edit" }?.subs ?? []
            XCTAssertEqual(subs.map { "\($0.act == .add ? "add" : "edit")|\($0.slot ?? "")|\($0.label)" },
                           acts.map { "\($0.string("act")!)|\($0.string("slot") ?? "")|\(($0.string("label") ?? "").replacingOccurrences(of: "+", with: ""))" }, date)
        }
        // Add a second session on Friday, Lifted: the block in the evening, the sheet opened there.
        let added = c.object("added")!
        let opened = added.object("opened")!
        let fri = opened.string("date")!, slot = opened.string("slot")!
        let w = LogSheet.withMirrors([TrainMore.placeBlock(date: fri, slot: slot, type: "strength")], records: r)
        checkWrites(w, over: r, want: added.object("writes")!, "add a second session")
        var after = r
        for x in w { after.set(x.key, x.value) }
        let t = Self.today(after, date: fri, slot: slot)
        XCTAssertEqual(t.slot, "pm")
        XCTAssertEqual(t.sessionType, "strength")
        XCTAssertNotNil(t.block)
    }

    /// The log sheet's AM and PM: each slot's session by name.
    func testSlotNames() {
        let r = Self.records(Self.cases("both planned"))
        XCTAssertEqual(Today.slotNames(r, date: Self.T).map(\.label), ["Full body", "Upper body"])
        let one = TrainTests.records
        XCTAssertEqual(Today.slotNames(one, date: Self.T).map(\.label), ["Full body", "PM"])
        XCTAssertEqual(Today.slotNames(one, date: Self.T).map(\.empty), [false, true])
    }
}
