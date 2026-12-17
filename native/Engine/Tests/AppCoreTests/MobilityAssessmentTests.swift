import XCTest
@testable import AppCore
import Engine
import StoreCore

/* The mobility assessment on the made-up sample, against the web: Ankles opened and rated 4,
   Calves "None of these yet", left knee-to-wall 4.5 and right 12 cm, then saved. */
final class MobilityAssessmentTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func testRateAndSave() {
        let m = MobilityAssessment(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(m.summary, "5 of 11 domains assessed")
        XCTAssertEqual(m.label, "Retest")
        var d = m.draft
        func lanes() -> [String] { m.lanes(d).map { "\($0.spoken)\($0.open ? " open" : "")" } }
        XCTAssertEqual(lanes(), ["Ankles, rated 3 of 5 open", "Calves, not rated", "Knees, not rated", "Hips, rated 2 of 5", "Hamstrings, rated 2 of 5",
                                 "Adductors, not rated", "Spine, rated 4 of 5", "Shoulders, rated 3 of 5", "Chest, not rated", "Scapula, not rated", "Wrists, not rated"])
        XCTAssertEqual(m.lanes(d)[3].at, "Hold a deep squat, feet flat, for 30 seconds")
        XCTAssertEqual(m.count(d), "Tick the last one you can do \u{00B7} 5 of 11 rated")
        d = m.rate(d, 4)
        XCTAssertEqual(Array(lanes().prefix(2)), ["Ankles, rated 4 of 5", "Calves, not rated open"])
        XCTAssertEqual(m.lanes(d)[0].at, "Same, with your toes 10cm back from the wall")
        d = m.rate(d, 0)
        XCTAssertEqual(Array(lanes().prefix(3)), ["Ankles, rated 4 of 5", "Calves, none of these yet", "Knees, not rated open"])
        XCTAssertEqual(m.lanes(d)[1].at, "Not yet")
        d = m.setKTW(d, left: true, "4.5")
        XCTAssertEqual(MobilityAssessment.ktwReadout(d), "Weaker side 4.5 cm \u{2014} Ankles set to rung 2. Sides differ by 6.5 cm.")
        d = m.setKTW(d, left: false, "12")
        XCTAssertEqual(MobilityAssessment.ktwReadout(d), "Weaker side 4.5 cm \u{2014} Ankles set to rung 2. Sides differ by 7.5 cm.")
        XCTAssertNil(m.jumps(d))
        let w = Dictionary(uniqueKeysWithValues: m.save(d).map { ($0.key, $0.value!.description) })
        XCTAssertEqual(w["settings:mobilityAssessment"], #"{"scores":{"ankles":2,"calves":0,"hips":2,"hamstrings":2,"spine":4,"shoulders":3},"lastUpdated":"2026-06-17","scaleVersion":2}"#)
        XCTAssertEqual(w["mobilityAssessHist:2026-06-17"], #"{"scores":{"ankles":2,"calves":0,"hips":2,"hamstrings":2,"spine":4,"shoulders":3},"date":"2026-06-17","scaleVersion":2}"#)
        XCTAssertEqual(w["settings:kneeToWall"], #"{"l":4.5,"r":12,"date":"2026-06-17"}"#)
        var after = Self.records
        for x in m.save(d) { after.set(x.key, x.value) }
        XCTAssertEqual(MobilityAssessment(day: Self.day, records: after, content: Self.content).summary, "6 of 11 domains assessed")
    }

    func testJumpAndClear() {
        let m = MobilityAssessment(day: Self.day, records: Self.records, content: Self.content)
        var d = m.rate(m.draft, 5)
        XCTAssertEqual(m.jumps(d), "Ankles 3 \u{2192} 5")
        d.step = 0
        d = m.rate(d, 5)
        XCTAssertNil(d.scores["ankles"])
        XCTAssertEqual(d.step, 0)
        XCTAssertEqual(m.open(d, 0).step, -1)
    }
}
