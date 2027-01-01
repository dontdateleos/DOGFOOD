import XCTest
import Engine
import StoreCore
@testable import AppCore

final class ChargeStoryTests: XCTestCase {
    typealias P = (key: String, pts: Double)
    private func story(_ v: Double?, _ took: [P] = [], _ gave: [P] = []) -> ChargeStory { ChargeStory(value: v, took: took, gave: gave) }
    private func adds(_ s: ChargeStory, _ v: Int, file: StaticString = #filePath, line: UInt = #line) {
        let t = s.took.reduce(0) { $0 + $1.pts }, g = s.gave.reduce(0) { $0 + $1.pts }
        XCTAssertEqual(50 - t + g, v, "\(s.took) \(s.gave)", file: file, line: line)
        // The bar is the same points as its side.
        if !s.pieces.isEmpty { XCTAssertEqual(s.pieces.reduce(0) { $0 + $1.part.pts }, max(t, g), file: file, line: line) }
    }

    func testTheOwnersSentence() {
        let s = story(12, [("fitFatigue", 17.2), ("localFatigue", 9), ("form", 7.8), ("rest", 4)])
        XCTAssertEqual(s.sentence, "A heavy week took 17, sore muscles 9, and weaker sessions 8. Nothing has put it back yet.")
        XCTAssertEqual(s.runs.filter(\.bold).map(\.text), ["17", "9", "8"])
        XCTAssertEqual(s.pieces.map(\.label), ["Training 17", "Sore 9", "Sessions 8", "Other 4"])
        adds(s, 12)
        let w = s.widths(346)
        XCTAssertEqual(w.reduce(0, +) + ChargeStory.gap * 3, 346, accuracy: 0.01)
        XCTAssertTrue(zip(w, w.dropFirst()).allSatisfy { $0 >= $1 }, "\(w)")
    }

    func testEveryKindOfMorning() {
        XCTAssertEqual(story(nil).sentence, "Charge fills in each morning.")
        XCTAssertTrue(story(nil, [("sleep", 9)]).pieces.isEmpty)
        XCTAssertEqual(story(50).sentence, "Nothing has moved Charge much today.")
        XCTAssertEqual(story(49).sentence, "Nothing has moved Charge much today.")
        XCTAssertTrue(story(49).pieces.isEmpty)
        XCTAssertEqual(story(41, [("sleep", 9)]).sentence, "A short night took 9. Nothing has put it back yet.")
        XCTAssertEqual(story(41, [("sleep", 9)]).pieces.map(\.label), ["Sleep 9"])
        XCTAssertEqual(story(38, [("sleep", 9), ("jetLag", 3)]).sentence, "A short night took 9 and jet lag 3. Nothing has put it back yet.")
        // A nap puts some back.
        XCTAssertEqual(story(45, [("sleep", 9)], [("nap", 4)]).sentence, "A short night took 9. A nap put back 4.")
        // A good morning starts with what added to it.
        let up = story(72, [("bedtime", 3)], [("sleep", 14), ("localFatigue", 8), ("regularity", 3)])
        XCTAssertEqual(up.sentence, "A good night added 14, fresh muscles 8, and steady wake times 3. A late bedtime took 3.")
        XCTAssertEqual(up.spokenBar, "What added to it: Sleep 14, Muscles 8, Wake time 3")
        XCTAssertEqual(story(64, [], [("sleep", 14)]).sentence, "A good night added 14. Nothing has taken from it yet.")
        // Only things with no name.
        XCTAssertEqual(story(40).sentence, "Other things took 10. Nothing has put it back yet.")
        XCTAssertEqual(story(60).sentence, "Other things added 10. Nothing has taken from it yet.")
        // Unnamed things that took more than the least named are said.
        XCTAssertEqual(story(20, [("fitFatigue", 14), ("sleep", 6)]).sentence, "A heavy week took 14, a short night 6, and other things 10. Nothing has put it back yet.")
    }

    func testOddNames() {
        // A new input has no words here: it is never shown by its code.
        let s = story(30, [("zzNew", 12), ("sleep", 8)])
        XCTAssertFalse(s.sentence.contains("zz")); adds(s, 30)
        XCTAssertEqual(s.sentence, "A short night took 8 and other things 12. Nothing has put it back yet.")
        XCTAssertEqual(story(36, [("hrvAcute", 14)]).sentence, "Low HRV last night took 14. Nothing has put it back yet.")
        // Two runs are one part.
        XCTAssertEqual(story(30, [("run", 12), ("run", 8)]).took.map(\.pts), [20])
        // Every input See why can name has words on its side.
        for k in ChargeWhy.labelDown.keys { XCTAssertNotNil(ChargeStory.downWords[k], k) }
        for k in ChargeWhy.labelUp.keys { XCTAssertNotNil(ChargeStory.upWords[k], k) }
        for k in ChargeWhy.partName.keys where k != "nap" { XCTAssertNotNil(ChargeStory.downWords[k], k) }
        for k in ["unwell", "strain", "injury"] { XCTAssertNotNil(ChargeStory.downWords[k], k) }
        XCTAssertNotNil(ChargeStory.upWords["nap"])
    }

    func testTheFloorAndTheTop() {
        let low = story(0, [("fitFatigue", 30), ("lift", 25), ("run", 20)])
        adds(low, 0); XCTAssertEqual(low.took.map(\.pts), [20, 17, 13])
        let high = story(100, [], [("sleep", 40), ("localFatigue", 30)])
        adds(high, 100); XCTAssertEqual(high.gave.map(\.pts), [29, 21])
    }

    /// Small parts with no room for their name go with Other, and the numbers still add up, on any made-up morning.
    func testManyMornings() {
        let down = ChargeStory.downWords.keys.sorted(), up = ChargeStory.upWords.keys.sorted()
        var seed: UInt64 = 42
        func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for _ in 0..<4000 {
            let took: [P] = (0..<next(6)).map { _ in (down[next(down.count)], Double(next(240)) / 10) }
            let gave: [P] = (0..<next(5)).map { _ in (up[next(up.count)], Double(next(200)) / 10) }
            let v = next(101), s = story(Double(v), took, gave)
            adds(s, v)
            let t = s.sentence
            XCTAssertTrue(t.hasSuffix("."), t); XCTAssertFalse(t.contains("..") || t.contains("  ") || t.contains(" ,") || t.contains(" ."), t)
            XCTAssertEqual(String(t.prefix(1)), String(t.prefix(1)).uppercased(), t)
            XCTAssertLessThanOrEqual(s.pieces.count, 4)
            XCTAssertFalse(s.runs.contains { $0.bold && (Int($0.text) ?? 0) <= 0 }, t)
            for x in [320.0, 346] {
                let w = s.widths(x)
                XCTAssertEqual(w.count, s.pieces.count)
                guard !w.isEmpty else { continue }
                XCTAssertEqual(w.reduce(0, +) + ChargeStory.gap * Double(w.count - 1), x, accuracy: 0.01, t)
                for (i, p) in s.pieces.enumerated() { XCTAssertGreaterThanOrEqual(w[i], ChargeStory.room(p) - 0.01, t) }
            }
            // "Other" in the sentence is the bar's own.
            let lead = String(t.prefix { $0 != "." }).lowercased()
            if lead.contains("other things"), let r = s.pieces.first(where: { $0.part.key == "other" }) {
                XCTAssertTrue(lead.hasSuffix("other things \(r.part.pts)") || lead == "other things took \(r.part.pts)" || lead == "other things added \(r.part.pts)", t)
            }
        }
    }

    func testTheSampleAndANap() {
        let day = RecoverFuelTests.day, content = RecoverFuelTests.content
        for extra in [[], RecoverDemo.nap(records: RecoverFuelTests.records, day: day), RecoverDemo.napAndRun(records: RecoverFuelTests.records, day: day)] {
            var r = RecoverFuelTests.records
            for w in extra { r.set(w.key, w.value) }
            let why = ChargeWhy(Readings(day: day, records: r, content: content)), s = ChargeStory(why)
            adds(s, Int(why.value ?? -1))
            XCTAssertFalse(s.sentence.contains("Nothing has moved"), s.sentence)
            // The day's parts and the morning's are each counted once, so little is left without a name.
            XCTAssertLessThanOrEqual((s.took + s.gave).first { $0.key == "other" }?.pts ?? 0, 6, s.sentence)
            print("STORY \(s.value ?? -1) \(s.sentence)")
        }
    }
}

final class PageRowsTests: XCTestCase {
    private let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    private func recover(_ r: RecordBag, health: Bool = false) -> [PageRow] {
        let s = RecoverScreen(day: day, records: r, content: content)
        return s.pageRows(story: ChargeStory(s.why), health: health)
    }
    private func fuel(_ r: RecordBag, foods: Int = 8000) -> [PageRow] {
        FuelScreen(day: day, records: r, content: content).pageRows(meals: MealSheet(day: day, records: r), foods: foods)
    }
    private func plain(_ rows: [PageRow], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Set(rows.map(\.key)).count, rows.count, file: file, line: line)
        for r in rows {
            XCTAssertFalse(r.title.isEmpty || r.line.isEmpty, r.key, file: file, line: line)
            for w in [r.title, r.line, r.value] { XCTAssertFalse(w.contains("\u{2013}") || w.contains("\u{2014}") || w.contains("!") || w.contains("tap to"), w, file: file, line: line) }
            XCTAssertLessThan(r.line.count, 60, r.line, file: file, line: line)
        }
    }

    func testRecoverOnTheSample() {
        let rows = recover(RecoverFuelTests.records)
        plain(rows)
        print("ROWS", rows.map { "\($0.title) | \($0.line) | \($0.value)" }.joined(separator: "\n"))
        XCTAssertEqual(rows.first?.key, "night"); XCTAssertEqual(rows.last?.key, "more")
        XCTAssertTrue(rows.contains { $0.key == "took" } && rows.contains { $0.key == "week" } && rows.contains { $0.key == "help" })
        for r in rows where r.key.hasPrefix("injury:") { XCTAssertTrue(r.value.hasSuffix(" out of 10") && r.goes) }
    }
    func testSomeoneNew() {
        let none = RecordBag([(String, JSONValue)]())
        let r = recover(none)
        plain(r)
        XCTAssertEqual(r.map(\.key), ["night", "more"])
        XCTAssertTrue(r[0].goes); XCTAssertEqual(r[1].line, "Injury, flying")
        let f = fuel(none)
        plain(f)
        XCTAssertEqual(f.map(\.key).filter { $0 != "help" }, ["today", "weight", "targets", "foods"])
        XCTAssertTrue(f[0].goes)
        XCTAssertFalse(fuel(none, foods: 0).contains { $0.key == "foods" })
    }
    func testFlightAndFuel() {
        var r = RecoverFuelTests.records
        for w in RecoverDemo.flight(records: r, day: day) { r.set(w.key, w.value) }
        let rows = recover(r); plain(rows)
        XCTAssertEqual(rows[1].key, "flight"); XCTAssertTrue(rows[1].line.hasPrefix("London"))
        XCTAssertFalse(rows.last!.line.contains("flying"))
        var q = RecoverFuelTests.records
        let was = fuel(q); plain(was)
        print("ROWS", was.map { "\($0.title) | \($0.line) | \($0.value)" }.joined(separator: "\n"))
        for w in FuelDemo.writes(records: q, day: day) { q.set(w.key, w.value) }
        let f = fuel(q); plain(f)
        print("ROWS", f.map { "\($0.title) | \($0.line) | \($0.value)" }.joined(separator: "\n"))
        XCTAssertEqual(f[0].line, "One thing logged"); XCTAssertEqual(f[0].value, "560 cal")
        XCTAssertEqual(MealSheet(day: day, records: q).outside(560), 310)
        XCTAssertTrue(f.contains { $0.key == "help" && $0.value.hasSuffix("g protein") })
    }
    func testOneTapNeverTwice() {
        func meal(_ n: String) -> JSONValue { .object(JSONObject([("n", .string(n)), ("cal", .number(300))])) }
        var r = RecordBag([(String, JSONValue)]())
        r.set("fuel:\(Day.shift(day.today, -1))", .object(JSONObject([("meals", .array([meal("Oats"), meal("Soup")]))])))
        XCTAssertEqual(MealSheet(day: day, records: r).oneTap.map(\.label), ["Same as yesterday"])
        XCTAssertFalse(fuel(r)[0].goes)
        r.set("fuel:\(day.today)", .object(JSONObject([("meals", .array([meal("Soup")]))])))
        XCTAssertTrue(MealSheet(day: day, records: r).oneTap.isEmpty)
        XCTAssertEqual(FuelScreen.things(2), "Two things"); XCTAssertEqual(FuelScreen.things(12), "12 things")
    }
    func testEveryHelpHasItsLine() {
        for k in ChargeWhy.labelDown.keys.sorted() + ["unwell", "strain", "injury"] {
            guard let h = RecoverScreen.help(drivers: [.init(k: k, label: "", pts: -5)], plan: RecoverScreen(day: day, records: RecoverFuelTests.records, content: content).plan, sessionDone: false) else { XCTFail(k); continue }
            XCTAssertNotEqual(h.short, "From what took most today", k); XCTAssertLessThan(h.short.count, 46)
        }
    }
}
