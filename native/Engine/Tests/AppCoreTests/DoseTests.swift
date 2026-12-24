import XCTest
@testable import AppCore
import Engine
import StoreCore

/* Dose: one style for sets × reps, ranges, units and durations. Made-up strings only. */
final class DoseTests: XCTestCase {
    func testTidiesTheContentsShorthand() {
        XCTAssertEqual(Dose.tidy("4×5"), "4 \u{00D7} 5")
        XCTAssertEqual(Dose.tidy("2x60s"), "2 \u{00D7} 60 s")
        XCTAssertEqual(Dose.tidy("2-3x30-45s"), "2\u{2013}3 \u{00D7} 30\u{2013}45 s")
        XCTAssertEqual(Dose.tidy("35kg×5, 50kg×3"), "35 kg \u{00D7} 5, 50 kg \u{00D7} 3")
        XCTAssertEqual(Dose.tidy("×8-10"), "\u{00D7} 8\u{2013}10")
        XCTAssertEqual(Dose.tidy("8-10/side"), "8\u{2013}10 / side")
        XCTAssertEqual(Dose.tidy("5cm"), "5 cm")
        XCTAssertEqual(Dose.tidy("2KM"), "2 km")
        XCTAssertEqual(Dose.tidy("stop 4-5 reps short"), "stop 4\u{2013}5 reps short")
        XCTAssertEqual(Dose.tidy("2-3 min ankle work + 2x20-30s hold"), "2\u{2013}3 min ankle work + 2 \u{00D7} 20\u{2013}30 s hold")
    }

    func testLeavesTidyAndOrdinaryWordsAlone() {
        for s in ["5 \u{00D7} 3\u{2013}6", "105 kg \u{00D7} 5", "7.2 km", "Box jump", "box 3 times", "front-to-back", "3-rep max", "06:02\u{2013}07:00", ""] {
            XCTAssertEqual(Dose.tidy(s), s, s)
        }
        XCTAssertEqual(Dose.tidy(Dose.tidy("2-3x30-45s")), Dose.tidy("2-3x30-45s"))
    }

    func testNumbersRangesAndClock() {
        XCTAssertEqual(Dose.sets(4, "5"), "4 \u{00D7} 5")
        XCTAssertEqual(Dose.sets(3, "8-10"), "3 \u{00D7} 8\u{2013}10")
        XCTAssertEqual(Dose.range(8, 10), "8\u{2013}10")
        XCTAssertEqual(Dose.range(5, 5), "5")
        XCTAssertEqual(Dose.clock(minutes: 27.5), "27:30")
        XCTAssertEqual(Dose.clock(minutes: 65), "1:05:00")
    }

    func testDoseGoesThroughUnits() {
        XCTAssertEqual(Units.metric.dose("35kg×5"), "35 kg \u{00D7} 5")
        XCTAssertEqual(Units(lb: true, mi: true).dose("Ramp up: 35 kg×5"), "Ramp up: 77.2 lb \u{00D7} 5")
    }

    func testLogBarLinesKeepTheWholeName() {
        XCTAssertEqual(LogSheet.barLine(set: 1, clock: "12:04", done: 3, total: 13), "Set 2 \u{00B7} 12:04 \u{00B7} 3 of 13 sets")
        XCTAssertEqual(LogSheet.restBarLine(name: "Medicine Ball Rotational Throw", set: 1), "NEXT \u{00B7} MEDICINE BALL ROTATIONAL THROW \u{00B7} SET 2")
    }
}

final class DevicesAboutTests: XCTestCase {
    func testDevicesSaysNameStatusAndLastRead() {
        XCTAssertEqual(DevicesPage.status(connected: true, lastRead: "Wed 06:02"), "Connected \u{00B7} last read Wed 06:02")
        XCTAssertEqual(DevicesPage.status(connected: true, lastRead: nil), "Connected \u{00B7} not read yet")
        XCTAssertEqual(DevicesPage.status(connected: false, lastRead: "Wed 06:02"), "Not connected")
        XCTAssertTrue(DevicesPage.reads.hasPrefix("Reads sleep"))
    }
    func testAboutShowsVersionAndBuild() {
        XCTAssertEqual(SettingsScreen.versionLine(short: "2026.11.30", build: "412"), "2026.11.30 \u{00B7} build 412")
    }
}

final class CardWordsTests: XCTestCase {
    func testCardButtonsSayWhatTheyDo() {
        XCTAssertEqual(TrainMore.cardButtons("injury_check").yes, "Check in")
        XCTAssertEqual(TrainMore.cardButtons("injury_check").no, "Not now")
        XCTAssertEqual(TrainMore.cardButtons("return_break").yes, "Yes, I was ill")
        XCTAssertEqual(TrainMore.cardButtons("deload").no, "Dismiss")
    }
}

final class LiftCaptionTests: XCTestCase {
    func testCaptionSaysWhatTheChipIsAgainst() {
        XCTAssertEqual(LiftPage.caption(chip: true, since: "vs 8 weeks ago"), "Est. max \u{00B7} change vs 8 weeks ago")
        XCTAssertEqual(LiftPage.caption(chip: true, since: nil), "Est. max")
        XCTAssertEqual(LiftPage.caption(chip: false, since: "vs 8 weeks ago"), "Est. max")
    }
}

final class TitleFollowsTests: XCTestCase {
    func testRunTitleFollowsChip() {
        XCTAssertEqual(Today.title(JSONObject([("type", .string("run")), ("details", .object(JSONObject([("runType", .string("tempo"))])))]), sessionType: "run"), "Tempo run")
    }

    /// A set typed into and left for one further down is logged; back up, or its other box, is not.
    func testTypedSetLogsWhenYouMoveOn() {
        XCTAssertTrue(LogSheet.movedOn(from: (0, 0), to: (0, 1)))
        XCTAssertTrue(LogSheet.movedOn(from: (0, 2), to: (1, 0)))
        XCTAssertFalse(LogSheet.movedOn(from: (0, 1), to: (0, 1)))
        XCTAssertFalse(LogSheet.movedOn(from: (0, 2), to: (0, 0)))
    }
}
