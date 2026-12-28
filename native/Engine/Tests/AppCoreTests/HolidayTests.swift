import XCTest
import StoreCore
import Engine
@testable import AppCore

/* Away with no gym: a coach's bodyweight session lands whatever the settings say, and the app's own
   plan needs no equipment once "No gym" is ticked (made-up data). */
final class HolidayTests: XCTestCase {
    func testNoGymPlansTheWeekAgainWithNoWeights() throws {
        let day = EaseOffTests.day, records = EaseOffTests.records, content = EaseOffTests.content
        var s = ProgramSetup(day: day, records: records, content: content)
        s.flags["bodyweightAll"] = true; s.weeks = 1
        var g = s.generate(day: day, records: records, content: content)
        if g.full { g = s.replan(day: day, records: records, content: content) }
        XCTAssertFalse(g.failed, g.message)
        var b = records; for w in g.writes { b.set(w.key, w.value) }
        XCTAssertEqual(b.object("settings:trainingSetup")?.bool("bodyweightAll"), true)
        for w in g.writes where w.key.hasPrefix("weekplan:") {
            for e in w.value?.object?.object("details")?.objects("exercises") ?? [] {
                let n = e.string("name") ?? ""
                XCTAssertFalse(n.contains("Barbell") || n.contains("Dumbbell") || n.contains("Machine") || n.contains("Cable"), n)
            }
        }
    }
}
