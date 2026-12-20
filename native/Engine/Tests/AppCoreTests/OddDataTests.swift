import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Launch-crash guard (docs/swift/AUDIT.md): every tab's model built from an empty store and from
   the made-up sample bent out of shape (numbers as text, fields missing or null, records of the
   wrong kind), and from a long made-up history. A trap here is a crash on the phone. */
final class OddDataTests: XCTestCase {
    static let day = TrainTests.day
    static let content = RecoverFuelTests.content
    static let sample = RecoverFuelTests.records

    static func everyTab(_ r: RecordBag, file: StaticString = #filePath, line: UInt = #line) {
        let d = day, c = content
        let rd = Readings(day: d, records: r, content: c)
        _ = BedtimeAdvice(day: d, records: r, sr: rd.sr)
        _ = Today(day: d, records: r, content: c)
        _ = TrainWeek(day: d, records: r, content: c)
        _ = RecoverScreen(day: d, records: r, content: c)
        _ = FuelScreen(day: d, records: r, content: c)
        _ = BuildScreen(day: d, records: r, content: c)
        _ = TrackScreen(day: d, records: r, content: c)
        _ = MusclesScreen(day: d, records: r, content: c)
        _ = BodyGuide(day: d, records: r, content: c)
        _ = ReviewPage(day: d, records: r, content: c)
        _ = SettingsScreen(records: r).counts
        for cat in ["exercise", "mobility"] { _ = SkillBoard(category: cat, day: d, records: r, content: c) }
        _ = Onboarding.isSetUp(r)
    }

    /// Every value, recursively, through `f`.
    static func bend(_ v: JSONValue, _ f: (JSONValue) -> JSONValue?) -> JSONValue? {
        switch v {
        case .object(let o):
            var out = JSONObject()
            for m in o.members { if let n = bend(m.value, f) { out[m.key] = n } }
            return f(.object(out))
        case .array(let a): return f(.array(a.compactMap { bend($0, f) }))
        default: return f(v)
        }
    }
    static func bent(_ f: @escaping (JSONValue) -> JSONValue?) -> RecordBag {
        RecordBag(sample.keys.map { k in (k, bend(sample[k]!, f) ?? .null) })
    }

    func testEmptyStore() { Self.everyTab(RecordBag()) }

    func testNumbersAsText() {
        Self.everyTab(Self.bent { v in if case .number(let n) = v { return .string(StoreCore.JSNumber.format(n.double)) }; return v })
    }
    func testNullsForNumbersAndArrays() {
        Self.everyTab(Self.bent { v in
            switch v { case .number, .array: return .null; default: return v }
        })
    }
    func testEmptyObjectsAndArrays() {
        Self.everyTab(Self.bent { v in
            switch v { case .object: return .object(JSONObject()); case .array: return .array([]); default: return v }
        })
    }
    func testWrongKinds() {
        // Every record replaced by a bare string, then by an array.
        Self.everyTab(RecordBag(Self.sample.keys.map { ($0, JSONValue.string("x")) }))
        Self.everyTab(RecordBag(Self.sample.keys.map { ($0, JSONValue.array([.number(1)])) }))
        Self.everyTab(RecordBag(Self.sample.keys.map { ($0, JSONValue.null) }))
    }
    func testNegativeAndHugeNumbers() {
        Self.everyTab(Self.bent { v in if case .number(let n) = v { return .number(JSONNumber(-n.double)) }; return v })
        Self.everyTab(Self.bent { v in if case .number = v { return .number(JSONNumber(1e12)) }; return v })
        Self.everyTab(Self.bent { v in if case .number = v { return .number(JSONNumber(0)) }; return v })
    }

    // Bent dates: every date-shaped text in every record, and the date in every key.
    static func isDateText(_ s: String) -> Bool { KeyCatalog.isDate(s) }
    static func bentDates(_ f: @escaping (String) -> String) -> RecordBag {
        RecordBag(sample.keys.map { k in
            let key = KeyCatalog.info(k).date.map { k.replacingOccurrences(of: $0, with: f($0)) } ?? k
            return (key, bend(sample[k]!) { v in if case .string(let s) = v, isDateText(s) { return .string(f(s)) }; return v } ?? .null)
        })
    }
    static func valuesOnlyBentDates(_ f: @escaping (String) -> String) -> RecordBag {
        bent { v in if case .string(let s) = v, isDateText(s) { return .string(f(s)) }; return v }
    }
    func testBentDates() {
        for f: (String) -> String in [{ $0 + "T10:00:00.000Z" }, { _ in "" }, { _ in "17/06/2026" }, { _ in "today" },
                                      { _ in "2026-02-30" }, { _ in "2026-13-01" }, { _ in "2031-01-01" }, { _ in "1999-01-01" }] {
            Self.everyTab(Self.bentDates(f))
            TrainOddDataTests.everyTrainPath(Self.bentDates(f))
            Self.everyTab(Self.valuesOnlyBentDates(f))
            TrainOddDataTests.everyTrainPath(Self.valuesOnlyBentDates(f))
        }
    }
    func testDayHelpersAreTotal() {
        XCTAssertEqual(Day.between("", "2026-06-17"), 0)
        XCTAssertEqual(Day.between("2026-06-17", "today"), 0)
        XCTAssertEqual(Day.between("2026-06-10T23:00:00Z", "2026-06-17"), 7)
        XCTAssertEqual(Day.shift("2026-06-17T10:00:00.000Z", 1), "2026-06-18")
        XCTAssertEqual(Day.shift("17/06/2026", 1), "1970-01-02")   // moves on, so a day-by-day loop ends
        XCTAssertEqual(Day.weekdayMon0("x"), 0)
        XCTAssertEqual(Day.weekStart(""), "1970-01-01")
        XCTAssertTrue(Day.isValid("2024-02-29")); XCTAssertFalse(Day.isValid("2026-02-29")); XCTAssertFalse(Day.isValid("2026-06-17T00:00:00Z"))
    }
    func testBadDateRecordsLeftOutOfTheBag() {
        let ok = JSONValue.object(JSONObject([("date", .string("2026-06-17")), ("type", .string("run"))]))
        let bag = RecordBag([("entry:today", .object(JSONObject())), ("weekplan:2026-06-18T00:00:00Z:am", .object(JSONObject())),
                             ("fuel:2026-02-30", .object(JSONObject())), ("training:2026-06-17:1", .object(JSONObject([("date", .string(""))]))),
                             ("training:2026-06-17:2", ok), ("settings:raceGoal", .object(JSONObject([("date", .string(""))])))])
        XCTAssertEqual(bag.keys, ["training:2026-06-17:2", "settings:raceGoal"])
    }

    // Number fields holding "nan", "inf", "infinity" or hex text read as no number.
    func testNumbersAsNanText() {
        for t in ["nan", "NaN", "inf", "-infinity", "Infinity", "0x1p10"] {
            Self.everyTab(Self.bent { v in if case .number = v { return .string(t) }; return v })
            TrainOddDataTests.everyTrainPath(Self.bent { v in if case .number = v { return .string(t) }; return v })
        }
        XCTAssertNil(JSONValue.string("nan").lenientNumber)
        XCTAssertNil(JSONValue.string("0x1p10").lenientNumber)
        XCTAssertEqual(JSONValue.string(" 12.5 ").lenientNumber, 12.5)
    }

    // Odd arrays: true, objects and arrays inside a list of numbers (repsPerSet) are skipped, never a hang.
    func testOddArrayItems() throws {
        for item in ["true", "{\"a\":1}", "[1,2]", "\"x\"", "null", "\"nan\""] {
            let j = "{\"name\":\"Squat\",\"sets\":3,\"reps\":5,\"repsPerSet\":[5,\(item),6],\"weight\":100}"
            let e = try JSONDecoder().decode(Session.LoggedExercise.self, from: Data(j.utf8))
            XCTAssertEqual(e.repsPerSet?.count, 3, item)
            XCTAssertEqual(e.repsPerSet?.first, 5); XCTAssertEqual(e.repsPerSet?.last, 6)
        }
        Self.everyTab(Self.bent { v in if case .array(let a) = v { return .array(a + [.bool(true), .object(JSONObject()), .array([])]) }; return v })
        TrainOddDataTests.everyTrainPath(Self.bent { v in if case .array(let a) = v { return .array(a + [.bool(true), .object(JSONObject()), .array([])]) }; return v })
    }
}

/* RecordBag's decode cache: a copy changed after the other read nothing never serves the old value. */
final class RecordBagCacheTests: XCTestCase {
    static func rec(_ k: String) -> JSONValue { .object(JSONObject([("date", .string("2026-01-01")), ("key", .string(k))])) }
    func testCopyThenWriteThenDecode() {
        let a = RecordBag([("k", Self.rec("old"))])
        var b = a
        b.set("k", Self.rec("new"))
        XCTAssertEqual(a.decode("k", as: Charge.CondResult.self)?.key, "old")
        XCTAssertEqual(b.decode("k", as: Charge.CondResult.self)?.key, "new")
        // And the other way round: the changed bag read first.
        var c = a
        c.set("k", Self.rec("newer"))
        XCTAssertEqual(c.decode("k", as: Charge.CondResult.self)?.key, "newer")
        XCTAssertEqual(a.decode("k", as: Charge.CondResult.self)?.key, "old")
    }
    func testCopiesOnTwoThreads() {
        let base = RecordBag([("k", Self.rec("old"))])
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            var b = base
            if i % 2 == 0 {
                b.set("k", Self.rec("new\(i)"))
                XCTAssertEqual(b.decode("k", as: Charge.CondResult.self)?.key, "new\(i)")
            } else {
                XCTAssertEqual(b.decode("k", as: Charge.CondResult.self)?.key, "old")
            }
        }
    }
}

/* A long made-up history: the sample's dated records copied back 26 times, four weeks apart
   (about two years). Prints how long the store's reload and each tab's model take, the work done
   on the main thread after every write (AppModel.reload and the tab's body). */
final class BigHistoryTests: XCTestCase {
    static func longHistory(copies: Int) -> (payloads: [(String, String)], bag: RecordBag) {
        let s = OddDataTests.sample
        var pairs: [(String, String)] = []
        for k in s.keys { pairs.append((k, JSONWriter.compact(s[k]!))) }
        for k in s.keys {
            let info = KeyCatalog.info(k)
            guard let d = info.date, d >= "2026-05-01", d < "2026-06-17" else { continue }
            let text = JSONWriter.compact(s[k]!)
            for i in 1...copies {
                let nd = Day.shift(d, -28 * i)
                pairs.append((k.replacingOccurrences(of: d, with: nd), text.replacingOccurrences(of: d, with: nd)))
            }
        }
        let bag = RecordBag(pairs.map { ($0.0, (try? JSONParser.parse($0.1)) ?? .null) })
        return (pairs, bag)
    }

    func testTwoYears() {
        let t0 = Date()
        let (pairs, bag) = Self.longHistory(copies: 26)
        let built = Date().timeIntervalSince(t0)
        let d = TrainTests.day, c = OddDataTests.content
        func time(_ name: String, _ f: () -> Void) -> Double {
            let a = Date(); f(); let s = Date().timeIntervalSince(a)
            print("big history: \(name) \(String(format: "%.3f", s)) s"); return s
        }
        print("big history: \(pairs.count) records, \(pairs.reduce(0) { $0 + $1.1.utf8.count } / 1024) KB, parsed into a bag in \(String(format: "%.3f", built)) s")
        let reload = time("reload (parse every payload)") { _ = RecordBag(pairs.map { ($0.0, (try? JSONParser.parse($0.1)) ?? .null) }) }
        var total = 0.0
        total += time("Readings") { _ = Readings(day: d, records: bag, content: c) }
        total += time("Today") { _ = Today(day: d, records: bag, content: c) }
        total += time("TrainWeek") { _ = TrainWeek(day: d, records: bag, content: c) }
        total += time("RecoverScreen") { _ = RecoverScreen(day: d, records: bag, content: c) }
        total += time("FuelScreen") { _ = FuelScreen(day: d, records: bag, content: c) }
        total += time("BuildScreen") { _ = BuildScreen(day: d, records: bag, content: c) }
        total += time("TrackScreen") { _ = TrackScreen(day: d, records: bag, content: c) }
        total += time("MusclesScreen") { _ = MusclesScreen(day: d, records: bag, content: c) }
        OddDataTests.everyTab(bag)
        // Linux debug build, so generous: a release build on a phone is in the same range.
        XCTAssertLessThan(reload, 10)
        XCTAssertLessThan(total, 30)
    }
}

/* ModelStore on the two-year history: the first look builds the tab's model, the next ones find
   it; a save by the user is never served stale; anything else is served while it is redone. */
final class ModelCacheTests: XCTestCase {
    func testRedrawsAfterTheFirstAreFree() {
        let (_, bag) = BigHistoryTests.longHistory(copies: 26)
        let d = TrainTests.day, c = OddDataTests.content, store = ModelStore()
        func inp(_ v: Int, _ day: AppDay = d) -> ModelInputs { ModelInputs(day: day, records: bag, content: c, version: v) }
        let s1 = ModelStamp(version: 1, day: d)
        var t = Date()
        _ = store.value("recover", at: s1, inputs: { inp(1) }) { RecoverScreen(day: $0.day, records: $0.records, content: $0.content) }
        _ = store.value("track", at: s1, inputs: { inp(1) }) { TrackScreen(day: $0.day, records: $0.records, content: $0.content) }
        let first = Date().timeIntervalSince(t)
        t = Date()
        for _ in 0..<100 {
            _ = store.value("recover", at: s1, inputs: { inp(1) }) { RecoverScreen(day: $0.day, records: $0.records, content: $0.content) }
            _ = store.value("track", at: s1, inputs: { inp(1) }) { TrackScreen(day: $0.day, records: $0.records, content: $0.content) }
        }
        let next = Date().timeIntervalSince(t) / 100
        print("model cache: first \(String(format: "%.3f", first)) s, each redraw after \(String(format: "%.6f", next)) s")
        XCTAssertEqual(store.builds, 2)
        XCTAssertLessThan(next, 0.005)
        // A change the app made itself (version 2, floor still 1): the old one is served, marked stale.
        let s2 = ModelStamp(version: 2, day: d)
        XCTAssertTrue(store.value("recover", at: s2, inputs: { inp(2) }) { RecoverScreen(day: $0.day, records: $0.records, content: $0.content) }.stale)
        XCTAssertEqual(store.builds, 2)
        // The user's save (floor 2): built where it is asked for.
        store.floor = 2
        XCTAssertFalse(store.value("recover", at: s2, inputs: { inp(2) }) { RecoverScreen(day: $0.day, records: $0.records, content: $0.content) }.stale)
        XCTAssertEqual(store.builds, 3)
        // A new minute: served as it is, then redone off the main thread.
        var later = d; later.nowMs += 60_000
        let s3 = ModelStamp(version: 2, day: later)
        XCTAssertTrue(store.value("recover", at: s3, inputs: { inp(2, later) }) { RecoverScreen(day: $0.day, records: $0.records, content: $0.content) }.stale)
        XCTAssertEqual(store.due(at: s3, also: ["recover"]), ["recover"])
        store.refresh(["recover"], inp(2, later))
        XCTAssertEqual(store.backgroundBuilds, 1)
        XCTAssertFalse(store.value("recover", at: s3, inputs: { inp(2, later) }) { RecoverScreen(day: $0.day, records: $0.records, content: $0.content) }.stale)
        // Two keys never share a value, even of the same type.
        XCTAssertEqual(store.value("a", at: s3, inputs: { inp(2, later) }) { _ in 1 }.value, 1)
        XCTAssertEqual(store.value("b", at: s3, inputs: { inp(2, later) }) { _ in 2 }.value, 2)
    }
}
