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
