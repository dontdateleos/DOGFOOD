import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Empty states (EmptyStates.swift) and one word for one thing (Words.swift): each blank spot says
   when it fills in, counting real progress. Made-up records only. */
final class EmptyStatesTests: XCTestCase {
    /// A Wednesday.
    static let day = RecoverMoreTests.day
    static func nights(_ dates: [String], bed: Bool = false) -> RecordBag {
        RecordBag(dates.map { d in
            (key: "entry:\(d)", value: try! JSONParser.parse(bed ? #"{"date":"\#(d)","durationHrs":7.5,"bedClock":"22:30","wakeClock":"06:15"}"#
                                                             : #"{"date":"\#(d)","durationHrs":7.5}"#))
        })
    }

    func testChargeCountsMornings() {
        XCTAssertEqual(RecoverScreen.chargeWaitLine(records: RecordBag(), day: Self.day, health: true),
                       "Charge starts after 3 mornings with sleep from Apple Health. 0 of 3 so far: check back Friday.")
        XCTAssertEqual(RecoverScreen.chargeWaitLine(records: Self.nights(["2026-06-16"]), day: Self.day, health: false),
                       "Charge starts after 3 mornings with sleep. 1 of 3 so far: check back Thursday.")
        XCTAssertEqual(RecoverScreen.chargeWaitLine(records: Self.nights(["2026-06-16", "2026-06-17"]), day: Self.day, health: true),
                       "Charge starts after 3 mornings with sleep from Apple Health. 2 of 3 so far: check back Thursday.")
        // Nights over a fortnight ago do not count.
        XCTAssertEqual(RecoverScreen.sleepMornings(Self.nights(["2026-06-01", "2026-06-17"]), Self.day).n, 1)
    }

    /// The count matches when Charge really starts: two mornings give none, three give one.
    func testThreeMorningsStartCharge() {
        let c = RecoverFuelTests.content
        XCTAssertNil(RecoverScreen(day: Self.day, records: Self.nights(["2026-06-16", "2026-06-17"]), content: c).charge)
        let s = RecoverScreen(day: Self.day, records: Self.nights(["2026-06-15", "2026-06-16", "2026-06-17"]), content: c)
        XCTAssertNotNil(s.charge)
    }

    func testRecoverWithNothingLogged() {
        let s = RecoverScreen(day: Self.day, records: RecordBag(), content: RecoverFuelTests.content)
        // Sleep without Apple Health: where it comes from, and Connect.
        XCTAssertEqual(s.hero(.sleep, health: false).button, "Check in", "the check-in itself offers Apple Health")
        XCTAssertEqual(s.insight(.sleep, health: false), "From Apple Health each morning. Connect, or check in.")
        XCTAssertEqual(s.hero(.sleep).button, "Check in")
        XCTAssertEqual(s.insight(.charge, health: false), "Charge starts after 3 mornings with sleep. 0 of 3 so far: check back Friday.")
        let rows = s.rows(.charge, health: false)
        XCTAssertEqual(rows.map(\.sub), ["From Apple Health each morning", "Needs a watch or ring worn to bed", "Fills in after a week \u{00B7} 0 of 7"])
        XCTAssertEqual(rows.map(\.value), ["", "", ""])
        XCTAssertEqual(s.rows(.sleep).first?.sub, "Fills in after 5 timed nights \u{00B7} 0 of 5")
        XCTAssertEqual(s.rows(.sleep).first { $0.key == "balance" }?.sub, "Fills in after 3 nights this week \u{00B7} 0 of 3")
    }

    func testTimingAndBalanceCount() {
        let r = Self.nights(["2026-06-15", "2026-06-16"], bed: true)
        XCTAssertEqual(RecoverScreen.timedNights(r, Self.day), 2)
        XCTAssertEqual(RecoverScreen.timingRow(nil, nights: 2).sub, "Fills in after 5 timed nights \u{00B7} 2 of 5")
        let s = RecoverScreen(day: Self.day, records: r, content: RecoverFuelTests.content)
        XCTAssertEqual(s.rows(.sleep).first?.sub, "Fills in after 5 timed nights \u{00B7} 2 of 5")
        XCTAssertEqual(s.rows(.sleep).first { $0.key == "balance" }?.sub, "Fills in after 3 nights this week \u{00B7} 2 of 3")
    }

    func testProgressWaitLines() {
        XCTAssertEqual(TrackScreen.waitLine(.charge), "Fills in after 3 mornings with sleep.")
        XCTAssertEqual(TrackScreen.waitLine(.restingHR), "Needs a watch or ring worn to bed.")
    }

    func testWords() {
        XCTAssertEqual(Words.sentence("Deep Squat"), "Deep squat")
        XCTAssertEqual(Words.sentence("Single-Leg Romanian Deadlift"), "Single-leg Romanian deadlift")
        XCTAssertEqual(Words.sentence("Full Body"), "Full body")
        XCTAssertEqual(Words.sentence("RDL L3"), "RDL L3")
        XCTAssertEqual(Words.stored("Readiness low"), "Charge low")
        XCTAssertEqual(Words.stored("Made easy: recovery is down"), "Made easy: Charge is down")
        XCTAssertEqual(Words.stored("Next week is a deload: lifts have stalled"), "Next week is an easy week: lifts have stalled")
        XCTAssertEqual(Words.stored("Deload next week: lifts have stalled"), "Easy week next: lifts have stalled")
    }
}
