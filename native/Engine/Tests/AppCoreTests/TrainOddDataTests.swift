import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Crash guard for Train, the log sheet and the session forms (docs/swift/AUDIT.md, third pass):
   every model and every save built from the bent sample OddDataTests uses, then timed on the
   two-year made-up history. A trap here is a crash on the phone. */
final class TrainOddDataTests: XCTestCase {
    static func everyTrainPath(_ r: RecordBag) {
        let d = OddDataTests.day, c = OddDataTests.content
        var t = Today(day: d, records: r, content: c)
        let rd = Readings(day: d, records: r, content: c)
        t.readiness = rd.sr; t.charge = rd.charge?.charge
        _ = TrainScreen(t)
        _ = TrainWeek(day: d, records: r, content: c)
        let l = LogSheet(t)
        _ = l.saveRecords(nowMs: 1_781_645_400_000)
        _ = TrainMore.warmupRow(t, l); _ = TrainMore.cooldownRow(t, l); _ = TrainMore.alertRow(t)
        _ = TrainMore.strip(t); _ = TrainMore.fabWord(t); _ = TrainMore.holdArmed(t)
        _ = TrainMore.stackAndAuto(t)
        _ = RunLog(t).save(nowMs: 1_781_645_400_000)
        _ = StretchLog(t).save(nowMs: 1_781_645_400_000)
        _ = SessionDone(day: d, records: r, content: c, charge: t.charge)
        let items = TrainMore.injuryItems(r)
        _ = TrainMore.saveInjuryCheck(items, picks: items.map { _ in 0 }, flags: items.map { _ in [] }, records: r, day: d)
        for i in 0..<7 {
            let date = Day.shift(Day.weekStart(d.today), i)
            _ = TrainMore.dayOptions(date, day: d, records: r, content: c, charge: t.charge)
            for act in [TrainMore.DayOptions.Act.trim, .best, .liftFirst, .skip, .clear, .off, .on] {
                _ = TrainMore.dayAction(act, date: date, day: d, records: r, content: c, charge: t.charge)
            }
        }
        _ = TrainMore.moveDay(d.today, to: Day.shift(d.today, 1), day: d, records: r, content: c)
    }

    func testEmptyStore() { Self.everyTrainPath(RecordBag()) }
    func testSample() { Self.everyTrainPath(OddDataTests.sample) }
    func testNumbersAsText() {
        Self.everyTrainPath(OddDataTests.bent { v in if case .number(let n) = v { return .string(StoreCore.JSNumber.format(n.double)) }; return v })
    }
    /// Numbers replaced by text that is not a number (NaN wherever the planner reads a number).
    func testNumbersAsWords() {
        let b = OddDataTests.bent { v in if case .number = v { return .string("x") }; return v }
        Self.everyTrainPath(b)
        OddDataTests.everyTab(b)
    }
    func testNullsAndEmpties() {
        Self.everyTrainPath(OddDataTests.bent { v in switch v { case .number, .array: return .null; default: return v } })
        Self.everyTrainPath(OddDataTests.bent { v in switch v { case .object: return .object(JSONObject()); case .array: return .array([]); default: return v } })
    }
    func testWrongKinds() {
        Self.everyTrainPath(RecordBag(OddDataTests.sample.keys.map { ($0, JSONValue.string("x")) }))
        Self.everyTrainPath(RecordBag(OddDataTests.sample.keys.map { ($0, JSONValue.array([.number(1)])) }))
    }
    func testNegativeZeroAndLargeNumbers() {
        Self.everyTrainPath(OddDataTests.bent { v in if case .number(let n) = v { return .number(JSONNumber(-n.double)) }; return v })
        Self.everyTrainPath(OddDataTests.bent { v in if case .number = v { return .number(JSONNumber(0)) }; return v })
        Self.everyTrainPath(OddDataTests.bent { v in if case .number = v { return .number(JSONNumber(1e6)) }; return v })
    }

    /// Opening Train and the log sheet on two years of made-up history.
    func testTwoYears() {
        let (_, bag) = BigHistoryTests.longHistory(copies: 26)
        let d = TrainTests.day, c = OddDataTests.content
        func time(_ name: String, _ f: () -> Void) -> Double {
            let a = Date(); f(); let s = Date().timeIntervalSince(a)
            print("big history: \(name) \(String(format: "%.3f", s)) s"); return s
        }
        var t = Today(day: d, records: bag, content: c)
        var total = time("Today") { t = Today(day: d, records: bag, content: c) }
        total += time("TrainScreen") { _ = TrainScreen(t) }
        var l: LogSheet? = nil
        total += time("LogSheet") { l = LogSheet(t) }
        total += time("LogSheet save") { _ = l!.saveRecords(nowMs: 1_781_645_400_000) }
        total += time("card stack") { _ = TrainMore.stackAndAuto(t) }
        total += time("RunLog + StretchLog") { _ = RunLog(t); _ = StretchLog(t) }
        total += time("SessionDone") { _ = SessionDone(day: d, records: bag, content: c) }
        total += time("dayOptions") { _ = TrainMore.dayOptions(d.today, day: d, records: bag, content: c, charge: nil) }
        // Linux debug build, so generous.
        XCTAssertLessThan(total, 30)
    }
}
