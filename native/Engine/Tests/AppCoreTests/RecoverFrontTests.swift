import XCTest
import Engine
@testable import AppCore

final class RecoverFrontTests: XCTestCase {
    func testWhyBarsKeepTwoAndTheRest() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        let why = ChargeWhy(s.readings)
        let bars = RecoverScreen.whyBars(why)
        XCTAssertLessThanOrEqual(bars.count, 3)
        if let first = bars.first { XCTAssertEqual(first.share, 1, accuracy: 1e-9) }
        for b in bars { XCTAssertTrue(b.pts.hasPrefix("\u{2212}")); XCTAssertTrue(b.share > 0 && b.share <= 1) }
        if bars.count == 3, why.down.count > 2 { XCTAssertEqual(bars[2].label, "The rest") }
    }

    func testSmallCardsAndWhatTheyOpen() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(s.smalls.map(\.key), ["tonight", "heart", "tomorrow"])
        for c in s.smalls {
            XCTAssertFalse(c.figure.isEmpty)
            let o = s.opened(c.key)
            XCTAssertFalse(o.headline.isEmpty)
            XCTAssertFalse(o.lines.contains { $0.isEmpty || $0.hasSuffix("..") })
        }
    }

    func testSleepCardAndWeek() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        if let c = s.sleepCard { XCTAssertFalse(c.score.isEmpty); XCTAssertTrue(c.spoken.hasPrefix("Sleep")) }
        XCTAssertFalse(s.weekSay.title.isEmpty)
        XCTAssertFalse(s.weekSay.line.isEmpty)
    }
}
