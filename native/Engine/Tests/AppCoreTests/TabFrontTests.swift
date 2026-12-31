import XCTest
import Engine
import StoreCore
@testable import AppCore

/* The first screens of Fuel, Recover, Plan and Progress. Made-up data. */
final class TabFrontTests: XCTestCase {
    let day = RecoverFuelTests.day, content = RecoverFuelTests.content, r = RecoverFuelTests.records
    var week: TrainWeek { TrainWeek(day: day, records: r, content: content) }

    private func check(_ f: TabFront, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(f.headline.count, 2, name, file: file, line: line)
        XCTAssertFalse(f.title.isEmpty || f.action.title.isEmpty, name, file: file, line: line)
        XCTAssertFalse(f.line.contains("..") || f.line.hasPrefix(" "), "\(name): \(f.line)", file: file, line: line)
        for n in f.numbers { XCTAssertFalse(n.figure.isEmpty || n.label.isEmpty || n.spoken.isEmpty, name, file: file, line: line) }
        print("FRONT", name, f.title.replacingOccurrences(of: "\n", with: "|"), "·", f.line, "·", f.numbers.map { "\($0.figure) \($0.label) [\($0.standing?.word ?? "")]" }, "·", f.action.kicker, f.action.title, f.action.button ?? "")
    }

    func testFuel() {
        let s = FuelScreen(day: day, records: r, content: content), f = s.front
        check(f, "fuel")
        XCTAssertEqual(f.numbers.map(\.key), ["protein", "carbs", "water"])
        XCTAssertTrue(f.title.hasPrefix(groupedNumber(abs(JS.round(s.targets.cal) - JS.round(s.caloriesEaten)))))
        XCTAssertEqual(FuelScreen.mealNow(8), "Breakfast"); XCTAssertEqual(FuelScreen.mealNow(12), "Lunch"); XCTAssertEqual(FuelScreen.mealNow(19), "Dinner")
    }

    func testRecover() {
        let s = RecoverScreen(day: day, records: r, content: content)
        let f = s.front(health: true, bed: s.plan.bed, set: nil)
        check(f, "recover")
        XCTAssertEqual(f.numbers.first?.figure, s.charge.map(JS.str))
        if s.last > 0, s.plan.bed != nil { XCTAssertTrue(f.action.spoken.hasPrefix("Tonight, bed by")) }
        XCTAssertEqual(s.frontLine.values.count, 7)
        XCTAssertEqual(s.frontLine.values.last ?? nil, s.charge)
        // No night in: the way to put it in, not a bedtime.
        var none = r
        for w in RecoverDemo.noNight(records: r, day: day) { none.set(w.key, w.value) }
        let e = RecoverScreen(day: day, records: none, content: content).front(health: true, bed: "22:30", set: nil)
        check(e, "recover, no night")
        XCTAssertEqual(e.action.button, "Check in")
    }

    func testPlan() {
        for (name, b) in [("planned", PlanTabTests.planned(weeks: 2)), ("bare", RecordBag([]))] {
            let d = PlanGroupTests.day, c = PlanGroupTests.content
            let s = BuildScreen(day: d, records: b, content: c), p = BlockPage(day: d, records: b, content: c)
            let f = PlanTiles.front(screen: s, tiles: PlanTiles(screen: s, records: b), block: p, week: TrainWeek(day: d, records: b, content: c), race: nil, ask: nil)
            check(f, "plan, " + name)
            XCTAssertEqual(f.numbers.map(\.key), ["goal", "skill", "weight"])
            if let bl = s.block { XCTAssertEqual(f.title, "Week \(bl.week)\nof \(bl.length)") }
        }
    }

    func testGridKeepsTilesInside() {
        for weeks in 1...12 { for most in 1...14 {
            let g = BlockPage.grid(weeks: weeks, most: most, width: 338, height: 230)
            let rows = (most + g.across - 1) / g.across, col = (338 - 12 * Double(weeks - 1)) / Double(weeks)
            XCTAssertGreaterThan(g.side, 5, "\(weeks) weeks of \(most)")
            XCTAssertLessThanOrEqual(g.side * Double(rows) + 4 * Double(rows - 1), 230.01)
            XCTAssertLessThanOrEqual(g.side * Double(g.across) + 4 * Double(g.across - 1), col + 0.01)
        } }
        XCTAssertEqual(BlockPage.grid(weeks: 5, most: 4, width: 338, height: 230).across, 1)
    }

    func testProgress() {
        let s = TrackScreen(day: day, records: r, content: content), m = MusclesScreen(day: day, records: r, content: content)
        for k in TrackScreen.Metric.allCases { check(s.front(k, week: week, muscles: m, records: r), "progress, \(k.rawValue)") }
        let e = RecordBag([])
        check(TrackScreen(day: day, records: e, content: content).front(.charge, week: TrainWeek(day: day, records: e, content: content), muscles: MusclesScreen(day: day, records: e, content: content), records: e), "progress, bare")
        XCTAssertLessThanOrEqual(m.front.title.components(separatedBy: "\n").count, 2)
    }

    func testLine() {
        let l = FrontLine(values: [50, nil, 52, 51], from: "", to: "", spoken: "", span: 20)
        XCTAssertEqual(l.points.count, 3)
        // A two point wobble stays near the middle of a picture twenty tall.
        XCTAssertTrue(l.points.allSatisfy { $0.y > 0.4 && $0.y < 0.6 })
        XCTAssertTrue(FrontLine(values: [50, nil], from: "", to: "", spoken: "").points.isEmpty)
    }
}
