import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Recover beyond the chips' figures (RecoverMore.swift): tomorrow's Charge, what would help, sleep
   timing, today's session as Charge changed it, and the body. Made-up records only. */
final class RecoverMoreTests: XCTestCase {
    static let day = AppDay(today: "2026-06-17", nowMs: 1_781_645_400_000, timeZone: TimeZone(identifier: "Australia/Brisbane")!)
    static func bag(_ pairs: [(String, String)]) -> RecordBag {
        RecordBag(pairs.map { (key: $0.0, value: try! JSONParser.parse($0.1)) })
    }

    func testOnTheSample() {
        let s = RecoverScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(s.plan.nights, 26); XCTAssertTrue(s.plan.predSure)
        XCTAssertEqual(s.rows(.charge).last?.value, "~51")
        // Training load pulls today's 12 down most: an easy day, with Train a tap away.
        XCTAssertEqual(s.help?.driver, "fitFatigue")
        XCTAssertEqual(s.help?.title, "An easy day")
        XCTAssertEqual(s.help?.link, .train)
        XCTAssertEqual(s.session, .init(title: "Full body", lines: ["Readiness low", "-1 rep from a card you accepted", "Weights down 3.8% for today\u{2019}s Charge"]))
        XCTAssertEqual(s.body.map(\.title), ["Left knee", "Something else hurts", "Mobility routine"])
        XCTAssertEqual(s.body.map(\.value), ["3/10", "", ""])
        XCTAssertEqual(s.body.map(\.link), [.injuryCheck, .injuryLog, .mobility])
        XCTAssertEqual(s.body[2].sub, "Gentle range of motion for the left knee")
    }

    /// The training streak, now on Train's Week: two sessions a week, a week ill paused (made up).
    func testTrainStreakLine() {
        var p: [(String, String)] = []
        for d in ["2026-06-15", "2026-06-02", "2026-06-04", "2026-05-26", "2026-05-28"] { p.append(("training:\(d):1", #"{"date":"\#(d)","type":"strength"}"#)) }
        for d in ["2026-06-08", "2026-06-09", "2026-06-10"] { p.append(("entry:\(d)", #"{"date":"\#(d)","unwell":1}"#)) }
        let r = Self.bag(p)
        XCTAssertEqual(RecoverScreen.trainStreakLine(r, Self.day), "2-week streak \u{00B7} 1 more session this week keeps it going \u{00B7} 1 week paused")
        XCTAssertEqual(TrainWeek(day: Self.day, records: r, content: RecoverFuelTests.content).streak, RecoverScreen.trainStreakLine(r, Self.day))
        XCTAssertEqual(RecoverScreen.trainStreakLine(RecordBag(), Self.day), "No streak yet \u{00B7} 2 more sessions this week starts one")
    }

    func testNothingLoggedIsHonest() {
        let s = RecoverScreen(day: Self.day, records: RecordBag(), content: RecoverFuelTests.content)
        XCTAssertEqual(s.rows(.charge).last, .init(key: "tomorrow", icon: "moon", title: "Tomorrow morning", sub: "Needs 7 nights with a Charge (0 so far)", value: "-"))
        XCTAssertNil(s.help)
        XCTAssertNil(s.timing)
        XCTAssertNil(s.session)         // no Charge, no band: nothing to say about the session
        XCTAssertEqual(s.body.map(\.title), ["Injuries"])
        XCTAssertEqual(s.body.map(\.link), [.injuryLog])
    }

    func testHelpPicksTheWorstInput() {
        let plan = RecoverScreen(day: Self.day, records: RecordBag(), content: RecoverFuelTests.content).plan
        func d(_ k: String, _ p: Double) -> ChargeWhy.Driver { .init(k: k, label: k, pts: p) }
        XCTAssertNil(RecoverScreen.help(drivers: [d("sleep", -0.6), d("form", 2)], plan: plan, sessionDone: false))
        let m = RecoverScreen.help(drivers: [d("rhrAcute", -3), d("sleep", -1.5)], plan: plan, sessionDone: false)
        XCTAssertEqual(m?.title, "A breathing session"); XCTAssertNil(m?.link); XCTAssertNil(m?.button)
        XCTAssertEqual(m?.text, "Resting heart rate was high last night. A few minutes of slow breathing before bed helps you settle.")
        XCTAssertEqual(RecoverScreen.help(drivers: [d("localFatigue", -2)], plan: plan, sessionDone: false)?.link, .mobility)
        XCTAssertEqual(RecoverScreen.help(drivers: [d("hydration", -2)], plan: plan, sessionDone: false)?.link, .water)
        // After today's session, an easy day has nothing left to open.
        let e = RecoverScreen.help(drivers: [d("fitFatigue", -4)], plan: plan, sessionDone: true)
        XCTAssertEqual(e?.title, "An easy day"); XCTAssertNil(e?.button); XCTAssertNil(e?.link)
        XCTAssertEqual(RecoverScreen.help(drivers: [d("sleep", -2)], plan: plan, sessionDone: false)?.text, "Last night was short. In bed at your usual time tonight.")
    }

    func testSleepTiming() {
        let beds = ["22:30", "22:50", "23:00", "22:40", "22:35", "22:55", "22:45"], wakes = ["06:30", "06:40", "06:35", "06:45", "06:30", "06:50", "06:40"]
        var pairs: [(String, String)] = []
        for i in 1...7 { pairs.append(("entry:\(Day.shift(Self.day.today, -i))", #"{"bedClock":"\#(beds[i - 1])","wakeClock":"\#(wakes[i - 1])","durationHrs":7.5}"#)) }
        let t = RecoverScreen.timing(Self.bag(pairs), day: Self.day)!
        XCTAssertEqual(t.bed, "22:45"); XCTAssertEqual(t.wake, "06:40"); XCTAssertEqual(t.nights, 7)
        XCTAssertEqual(t.word, "Steady")
        XCTAssertEqual(RecoverScreen.timingRow(t).sub, "Bed ~22:45, up ~06:40, \u{00B1}9 min")
        // Last night after midnight: counted as late, not as early evening.
        pairs.append(("entry:\(Self.day.today)", #"{"bedClock":"00:30","wakeClock":"07:30","durationHrs":6.5}"#))
        let late = RecoverScreen.timing(Self.bag(pairs), day: Self.day)!
        XCTAssertEqual(late.lastBedOff, 102.5)
        XCTAssertEqual(RecoverScreen.timingRow(late).sub, "Last night 105 min late \u{00B7} usual 22:50")
        // Bedtimes all over: irregular.
        let wild = ["21:00", "01:30", "23:00", "20:30", "02:00", "22:00"].enumerated().map { ("entry:\(Day.shift(Self.day.today, -$0.offset - 1))", #"{"bedClock":"\#($0.element)","wakeClock":"07:00"}"#) }
        XCTAssertEqual(RecoverScreen.timing(Self.bag(wild), day: Self.day)?.word, "Irregular")
        XCTAssertNil(RecoverScreen.timing(Self.bag(Array(wild.prefix(4))), day: Self.day))
    }

    func testSessionOnALowDay() {
        let low = Band.Mark(k: "low", label: "Low")
        XCTAssertEqual(RecoverScreen.session(records: RecordBag(), day: Self.day, charge: 20, band: low, learned: nil, sessionDone: false),
                       .init(title: "Rest day", lines: ["Nothing planned. That suits a low Charge."]))
        let lift = Self.bag([("weekplan:2026-06-17:am", #"{"type":"strength","details":{"workoutTag":"upper"}}"#)])
        XCTAssertEqual(RecoverScreen.session(records: lift, day: Self.day, charge: 20, band: low, learned: nil, sessionDone: false),
                       .init(title: "Upper body", lines: ["Weights down 3% for today\u{2019}s Charge"]))
        // A normal day with nothing changed: no card.
        XCTAssertNil(RecoverScreen.session(records: lift, day: Self.day, charge: 55, band: .init(k: "normal", label: "Normal"), learned: nil, sessionDone: false))
        // Done today: no card.
        XCTAssertNil(RecoverScreen.session(records: lift, day: Self.day, charge: 20, band: low, learned: nil, sessionDone: true))
    }

    func testBodyRows() {
        let r = Self.bag([
            ("injury:1", #"{"id":"1","part":"lower back","date":"2026-06-10","initialSeverity":6,"halfLife":14,"confirmedOn":"2026-06-17","resolved":false}"#),
            ("injury:2", #"{"id":"2","part":"Ankle","date":"2026-05-01","initialSeverity":3,"halfLife":10,"resolved":true}"#),
            ("weekplan:2026-06-17:pm", #"{"type":"mobility"}"#)])
        let b = RecoverScreen.body(records: r, day: Self.day, muscleFatigue: false)
        XCTAssertEqual(b.map(\.title), ["Lower back", "Something else hurts", "Mobility"])
        XCTAssertEqual(b[0].sub, "Checked today \u{00B7} 7 days")
        XCTAssertEqual(b[0].value, "5/10")
        XCTAssertEqual(b[2], .init(key: "mobility", title: "Mobility", sub: "Planned today", value: "", link: .mobility))
        // Nothing planned: a routine for the injured area.
        let noPlan = RecordBag(r.keys(prefix: "injury:").map { (key: $0, value: r[$0]!) })
        XCTAssertEqual(RecoverScreen.body(records: noPlan, day: Self.day, muscleFatigue: false)[2].sub, "Gentle range of motion for the lower back")
        XCTAssertEqual(RecoverScreen.body(records: RecordBag(), day: Self.day, muscleFatigue: true).map(\.title), ["Injuries", "Mobility routine"])
    }
}
