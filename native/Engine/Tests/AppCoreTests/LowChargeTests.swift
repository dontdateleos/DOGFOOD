import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Low Charge mornings (made-up drivers and sessions): the words, and the once-a-morning rule. */
final class LowChargeTests: XCTestCase {
    func d(_ k: String, _ pts: Double) -> ChargeWhy.Driver { ChargeWhy.Driver(k: k, label: k, pts: pts) }

    func testOwnersExample() {
        let s = RecoverScreen.Session(title: "Lower body", lines: ["Weights down 5% for today\u{2019}s Charge"])
        let t = LowChargeMorning.text(charge: 31.4, drivers: [d("sleep", -9), d("fitFatigue", -4), d("form", 2)], session: s, bed: nil)
        XCTAssertEqual(t.title, "Charge 31 \u{00B7} Low")
        XCTAssertEqual(t.body, "Short night after a heavy week. Today\u{2019}s session is lighter: weights down 5%. An early night tonight helps most.")
    }

    func testWords() {
        // Load first: "and"; the bedtime when there is one.
        var t = LowChargeMorning.text(charge: 25, drivers: [d("fitFatigue", -6), d("sleep", -3)], session: nil, bed: "22:15")
        XCTAssertEqual(t.body, "A heavy week and a short night. An easy day helps most.")
        t = LowChargeMorning.text(charge: 25, drivers: [d("sleepDebt", -6)], session: RecoverScreen.Session(title: "Rest day", lines: []), bed: "22:15")
        XCTAssertEqual(t.body, "Short nights adding up. Nothing planned today, which suits it. An early night tonight helps most: lights out by 22:15.")
        // Nothing costing a point: no reason given beyond the number; a session planned as is.
        t = LowChargeMorning.text(charge: 28, drivers: [d("sleep", -0.5)], session: RecoverScreen.Session(title: "Easy run", lines: ["Planned as is. Go by feel, and stop early if it drags."]), bed: nil)
        XCTAssertEqual(t.body, "Well under your normal. Go by feel today, and stop early if it drags. An early night tonight helps most.")
        // Another change the app made, and a heart-rate reason.
        t = LowChargeMorning.text(charge: 20, drivers: [d("rhrAcute", -5)], session: RecoverScreen.Session(title: "Upper body", lines: ["Trimmed: Charge low"]), bed: nil)
        XCTAssertEqual(t.body, "High resting heart rate. Today\u{2019}s session is changed: trimmed: Charge low. A few minutes of slow breathing before bed helps most.")
    }

    func testOnceAMorning() {
        func due(_ c: Double? = 25, early: Bool = false, done: Bool = false, slept: Bool = true, hour: Int = 7, last: String? = nil, on: Bool = true) -> Bool {
            LowChargeMorning.due(charge: c, early: early, sessionDone: done, sleptLastNight: slept, hour: hour, today: "2026-06-17", lastSent: last, on: on)
        }
        XCTAssertTrue(due())
        XCTAssertFalse(due(last: "2026-06-17"), "once a day")
        XCTAssertTrue(due(last: "2026-06-16"))
        XCTAssertFalse(due(31), "31 is Below normal, not Low")
        XCTAssertTrue(due(30.9))
        XCTAssertFalse(due(nil))
        XCTAssertFalse(due(early: true), "still settling in")
        XCTAssertFalse(due(done: true), "a session already done")
        XCTAssertFalse(due(slept: false), "before last night is in")
        XCTAssertFalse(due(hour: 3)); XCTAssertTrue(due(hour: 4)); XCTAssertTrue(due(hour: 11)); XCTAssertFalse(due(hour: 12))
        XCTAssertFalse(due(on: false))
    }

    func testSetting() {
        var r = RecordBag()
        XCTAssertTrue(LowChargeMorning.isOn(r), "on by default")
        r.set(LowChargeMorning.key, .string("0")); XCTAssertFalse(LowChargeMorning.isOn(r))
        r.set(LowChargeMorning.key, .string("1")); XCTAssertTrue(LowChargeMorning.isOn(r))
        XCTAssertTrue(SettingsScreen(records: r).lowChargeMornings)
    }

    func testSampleNote() {
        // The sample's morning: a note only if its Charge reads Low, and never twice.
        let day = TrainTests.day
        let s = RecoverScreen(day: day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        let n = LowChargeMorning.note(s, records: RecoverFuelTests.records, day: day, lastSent: nil)
        if let c = s.charge, c < 31, !s.readings.early { XCTAssertNotNil(n) } else { XCTAssertNil(n) }
        XCTAssertNil(LowChargeMorning.note(s, records: RecoverFuelTests.records, day: day, lastSent: day.today))
    }

    /// The radar's gate reason shows as strain, never illness; other reasons pass through.
    func testGateWordsSayStrainNotIllness() {
        let radar = Illness.scoreGate(radarFiring: true, unwell: 0, severeInjury: false).reason!
        let shown = LowChargeMorning.gateWords(radar)
        XCTAssertTrue(shown.contains("strain"))
        XCTAssertFalse(shown.lowercased().contains("ill"))
        XCTAssertEqual(LowChargeMorning.gateWords("You said you feel unwell. Keep today easy."), "You said you feel unwell. Keep today easy.")
        XCTAssertFalse(LowChargeMorning.reasonWords.values.contains { $0.contains("illness") })
    }

    /// The policy names blood oxygen and points at the marked support contact.
    func testPolicyNamesBloodOxygenAndContact() {
        XCTAssertTrue(SettingsScreen.privacy.contains { $0.1.contains("blood oxygen") })
        XCTAssertTrue(SettingsScreen.privacy.last!.1.contains(SettingsScreen.supportEmail))
        XCTAssertFalse(SettingsScreen.privacy.contains { $0.1.contains("Settings \u{203A} Account & backup") })
    }
}
