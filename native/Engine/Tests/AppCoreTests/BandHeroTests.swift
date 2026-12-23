import XCTest
@testable import AppCore

/// The figure on the band: the same words the screen shows, today and for the week (made-up data).
final class BandHeroTests: XCTestCase {
    func testFuelLeadsWithCalories() {
        let f = FuelScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        let h = f.dayHero(hydration: false)
        XCTAssertEqual(h.figure, f.calories)
        XCTAssertEqual(h.beside, f.calorieTarget)
        XCTAssertTrue(h.line.hasPrefix(f.calorieSub + "."), h.line)
        let w = f.dayHero(hydration: true)
        XCTAssertEqual(w.figure + " L", f.waterDrunk)
        XCTAssertTrue(w.beside?.hasSuffix(" L") == true)
        for hydra in [false, true] {
            for h in [f.dayHero(hydration: hydra), f.weekHero(hydration: hydra)] {
                XCTAssertFalse(h.line.contains(".."), h.line)
                XCTAssertTrue(h.beside?.hasPrefix("/ ") == true)
            }
        }
    }

    func testRecoverWeekIsTheAverage() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        for c in RecoverScreen.Chip.allCases {
            let v = (s.week(c)?.values ?? []).compactMap { $0 }.filter { $0 > 0 }, h = s.weekHero(c)
            if v.isEmpty { XCTAssertEqual(h.figure, "\u{2013}") }
            else if c == .charge { XCTAssertEqual(Double(h.figure)!, v.reduce(0, +) / Double(v.count), accuracy: 0.51) }
        }
    }

    func testNothingLogged() {
        let day = RecoverFuelTests.day, bag = RecordBag([])
        let f = FuelScreen(day: day, records: bag, content: RecoverFuelTests.content)
        XCTAssertEqual(f.weekHero(hydration: false).figure, "0")
        XCTAssertEqual(RecoverScreen(day: day, records: bag, content: RecoverFuelTests.content).weekHero(.sleep).figure, "\u{2013}")
    }
}
