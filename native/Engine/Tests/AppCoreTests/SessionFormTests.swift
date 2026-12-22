import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* A run and a stretch session logged from Train on the made-up sample at the frozen moment
   (2026-06-17 07:30 Brisbane): the type pill, the card's button, the form, Save. Expected values
   are what the current app stores there (JSON.stringify of each record, key order included). */
final class SessionFormTests: XCTestCase {
    static let content = TrainMoreTests.content
    static let records = TrainTests.records
    static let day = TrainTests.day
    static let now = 1781645400000.0

    static func today(_ type: String) -> Today { var t = Today(day: day, records: records, content: content, sessionType: type); t.charge = 12; return t }
    static func value(_ w: [RecordWrite], _ k: String) -> String? { w.first { $0.key == k }?.value.map { $0.description } }

    func testRunForm() {
        let t = Self.today("run")
        XCTAssertEqual(t.slot, "pm")   // am holds the lift, so a run with nothing planned goes in the evening
        var r = RunLog(t)
        XCTAssertEqual(r.runType, "")
        XCTAssertEqual(r.lastRun, "Last run: 14 Jun 7.2 km \u{00B7} 41 min \u{00B7} 5:42/km")
        XCTAssertNil(r.pace)
        XCTAssertEqual(r.save(nowMs: Self.now).toast, "Add the distance or the time first")
        XCTAssertTrue(r.save(nowMs: Self.now).isError)
        r.pick("tempo"); r.distance = "5"; r.minutes = "27.5"; r.notes = "windy"
        XCTAssertEqual(r.pace, "5:30/km")
        // The web's bar kept its running clock beside the time typed.
        XCTAssertEqual(r.barLine(clock: "0:00"), "5 km \u{00B7} 27:30")
        var untimed = r; untimed.minutes = ""
        XCTAssertEqual(untimed.barLine(clock: "0:42"), "0:42 \u{00B7} 5 km \u{00B7} \u{2013} min")
        XCTAssertEqual(untimed.barLine(clock: nil), "5 km \u{00B7} \u{2013} min")
        let s = r.save(nowMs: Self.now)
        XCTAssertEqual(s.toast, "Saved & logged")
        XCTAssertTrue(s.logged)
        XCTAssertEqual(Self.value(s.writes, "training:2026-06-17:1781645400000"),
                       #"{"date":"2026-06-17","slot":"pm","type":"run","timestamp":1781645400000,"runType":"tempo","distanceKm":5,"durationMin":27.5,"notes":"windy","pace":"5:30/km"}"#)
        XCTAssertEqual(Self.value(s.writes, "weekplan:2026-06-17:pm"), #"{"type":"run","details":{"runType":"tempo","distanceKm":5,"notes":"windy"}}"#)
        XCTAssertTrue(s.writes.contains { $0.key == "logging:2026-06-17" && $0.value == nil })
        r.pick("tempo")
        XCTAssertEqual(r.runType, "")
        // Distance with no time: the plan only (the web's own words were longer).
        var r2 = RunLog(t); r2.distance = "5"
        XCTAssertEqual(r2.save(nowMs: Self.now).toast, "Plan saved. Add the time to log it")
        XCTAssertEqual(r2.save(nowMs: Self.now).writes.map(\.key), ["weekplan:2026-06-17:pm", "planned_session:2026-06-17"])
        XCTAssertEqual(Self.value(s.writes, "sessionSummary:2026-06-17"), Self.value(s.writes, "training:2026-06-17:1781645400000"))
        // The mirror the web rewrites after the plan changes: the same as it stood (the lift is untouched).
        XCTAssertEqual(Self.value(s.writes, "planned_session:2026-06-17"), t.records["planned_session:2026-06-17"]?.description)
    }

    /// The web's draft kept the minutes only, and the rest was lost with the sheet. The whole form
    /// is kept now, beside those two fields, and a draft from before still reads.
    func testRunDraft() {
        let t = Self.today("run")
        var r = RunLog(t); r.pick("tempo"); r.distance = "5"; r.minutes = "27.5"
        let d = r.draftRecords(nowMs: Self.now, records: t.records, minutesTyped: true)
        XCTAssertEqual(Self.value(d, "logdraft:2026-06-17:pm"),
                       #"{"rows":[],"runMin":"27.5","form":{"kind":"run","minutes":"27.5","distance":"5","runType":"tempo","notes":"","at":1781645400000}}"#)
        XCTAssertFalse(d.contains { $0.key == "logging:2026-06-17" })   // the sample's session is already under way
        func open(_ draft: JSONValue) -> RunLog {
            var b = t.records; b.set(d[0].key, draft)
            return RunLog(Today(day: t.day, records: b, content: t.content, sessionType: "run"))
        }
        let back = open(d[0].value!)
        XCTAssertEqual([back.minutes, back.distance, back.runType], ["27.5", "5", "tempo"])
        let old = open(try! JSONParser.parse(#"{"rows":[],"runMin":"27.5"}"#))
        XCTAssertEqual([old.minutes, old.distance, old.runType], ["27.5", "", ""])
    }

    func testRunPlanText() {
        let d = try! JSONParser.parse(#"{"reps":{"n":6,"onSec":90,"offSec":90,"onPace":4.5,"warmKm":1.5,"coolKm":1}}"#).object!
        XCTAssertEqual(RunLog.planText(d), "1.5 km easy \u{00B7} 6 \u{00D7} 90 s @ 4:30, 90 s jog \u{00B7} 1 km easy")
        let h = try! JSONParser.parse(#"{"reps":{"n":8,"onSec":60,"offSec":90,"kind":"hills","warmKm":2,"coolKm":2}}"#).object!
        XCTAssertEqual(RunLog.planText(h), "2 km easy \u{00B7} 8 \u{00D7} 1 min uphill, jog down \u{00B7} 2 km easy")
        let st = try! JSONParser.parse(#"{"distanceKm":6,"strides":{"n":4,"sec":20}}"#).object!
        XCTAssertEqual(RunLog.planText(st), "6 km easy, then 4 \u{00D7} 20 s strides")
        XCTAssertTrue(RunLog.isGeneratedNote("Auto-generated easy run"))
        XCTAssertTrue(RunLog.isGeneratedNote("Level 2/8 — walk 1 min"))
        XCTAssertFalse(RunLog.isGeneratedNote("windy"))
    }

    func testStretchForm() {
        let t = Self.today("mobility")
        XCTAssertEqual(t.slot, "pm")
        var log = StretchLog(t)
        // Nothing planned today: the next stretching session this week (Saturday's), five at most.
        XCTAssertEqual(log.rows.map(\.name), ["Easy jog and skipping with arm circles", "Leg swings, front-to-back and side-to-side",
                                              "Lateral shuffle and carioca", "Walking lunge with rotation", "Band pull-aparts and external rotations"])
        var flow = StretchFlow()
        var c = flow.card(log, nowMs: Self.now)!
        XCTAssertEqual([c.kicker, c.name, c.detail, c.clock], ["Stretch 1 of 5", "Easy jog and skipping with arm circles", "Set 1 of 1", "4 reps"])
        XCTAssertEqual(c.buttons.map(\.title), ["Set done", "Skip"])
        XCTAssertEqual(c.next, "Next: Leg swings, front-to-back and side-to-side")
        XCTAssertNil(log.bar(clock: "0:00"))
        flow.act("done", &log, nowMs: Self.now)
        c = flow.card(log, nowMs: Self.now)!
        XCTAssertEqual([c.kicker, c.name, c.detail, c.clock], ["Stretch 2 of 5 \u{00B7} Hamstrings", "Leg swings, front-to-back and side-to-side", "Set 1 of 1", "10 reps"])
        XCTAssertEqual(c.next, "Next: Lateral shuffle and carioca")
        flow.act("done", &log, nowMs: Self.now)
        c = flow.card(log, nowMs: Self.now)!
        XCTAssertEqual(c.kicker, "Stretch 3 of 5 \u{00B7} Hips")
        flow.act("done", &log, nowMs: Self.now)
        c = flow.card(log, nowMs: Self.now)!
        XCTAssertEqual([c.kicker, c.detail, c.next!], ["Stretch 4 of 5 \u{00B7} Hips", "Set 1 of 1", "Next: Band pull-aparts and external rotations"])
        XCTAssertEqual(log.bar(clock: "0:00")?.title, "Save your session")
        XCTAssertEqual(log.bar(clock: "0:00")?.line, "0:00 \u{00B7} 3 of 5 sets")
        let s = log.save(nowMs: Self.now)
        XCTAssertEqual(s.toast, "Session logged")
        // The old app saved four reps as a four second hold; they are reps here.
        XCTAssertEqual(Self.value(s.writes, "training:2026-06-17:1781645400000"),
                       #"{"date":"2026-06-17","slot":"pm","type":"mobility","timestamp":1781645400000,"stretches":[{"name":"Easy jog and skipping with arm circles","sets":1,"holdSeconds":null,"area":"","skill":null,"levelIndex":null,"isReadinessTest":false,"perSide":false,"reps":4},{"name":"Leg swings, front-to-back and side-to-side","sets":1,"holdSeconds":null,"area":"hamstrings","skill":null,"levelIndex":null,"isReadinessTest":false,"perSide":false,"reps":10},{"name":"Lateral shuffle and carioca","sets":1,"holdSeconds":null,"area":"hips","skill":null,"levelIndex":null,"isReadinessTest":false,"perSide":false,"reps":4}],"totalHoldSeconds":0}"#)
        // The web put the sets done over the plan's (or two for a row not done) and dropped each side;
        // the plan keeps what it asked for, its words too.
        XCTAssertEqual(Self.value(s.writes, "weekplan:2026-06-17:pm"),
                       #"{"type":"mobility","details":{"stretches":[{"name":"Easy jog and skipping with arm circles","area":"","sets":1,"holdSeconds":null,"reps":4,"category":"before match","doseText":"4 court widths"},{"name":"Leg swings, front-to-back and side-to-side","area":"hamstrings","sets":1,"holdSeconds":null,"reps":10,"category":"before match","doseText":"10 each way, each leg"},{"name":"Lateral shuffle and carioca","area":"hips","sets":1,"holdSeconds":null,"reps":4,"category":"before match","doseText":"2 court widths each way"},{"name":"Walking lunge with rotation","area":"hips","sets":1,"holdSeconds":null,"reps":6,"category":"before match","doseText":"6 each side"},{"name":"Band pull-aparts and external rotations","area":"shoulders","sets":1,"holdSeconds":null,"reps":15,"category":"before match"}]}}"#)
        // The stretch session leaves the day's start marker alone, as the old app's does.
        XCTAssertFalse(s.writes.contains { $0.key == "logging:2026-06-17" })
    }

    /// A readiness test row: Held it / Not yet goes into the plan and the logged stretch as passed (the web's dataset.passed).
    func testReadinessTestRow() {
        var log = StretchLog(Self.today("mobility"))
        let test = try! JSONParser.parse(#"{"name":"Pike fold","skill":"pike","skillLabel":"Pike","levelIndex":2,"levelCount":6,"sets":1,"holdSeconds":30,"reps":null,"perSide":false,"isReadinessTest":true,"nextLevelLabel":"Pike fold, chest to knees","category":"goal"}"#).object!
        log.rows = [StretchLog.Row(name: "Pike fold", area: "", sets: 1, value: 0, isReps: false, category: "goal", skill: test, ticks: [false])]
        XCTAssertEqual(StretchLog.skillLine(test), "Pike level test \u{2014} next: Pike fold, chest to knees \u{00B7} 1 \u{00D7} 30 s")
        // The answer ticks the row (the web asked for the tick as well).
        log.setPassed(0, false); log.setPassed(0, true)
        XCTAssertEqual(log.rows[0].done, 1)
        let s = log.save(nowMs: Self.now)
        XCTAssertEqual(Self.value(s.writes, "training:2026-06-17:1781645400000"),
                       #"{"date":"2026-06-17","slot":"pm","type":"mobility","timestamp":1781645400000,"stretches":[{"name":"Pike fold","sets":1,"holdSeconds":30,"area":"","skill":"pike","levelIndex":2,"isReadinessTest":true,"reps":null,"perSide":false,"passed":true}],"totalHoldSeconds":30}"#)
        XCTAssertTrue(Self.value(s.writes, "weekplan:2026-06-17:pm")!.contains(#""isReadinessTest":true,"passed":true,"nextLevelLabel""#))
    }

    /// The wheels as the web's wireWheelField sets them up.
    func testWheels() {
        let d = Wheel.distance
        XCTAssertEqual(d.count, 601)
        XCTAssertEqual(d.start(""), 300)          // empty: halfway, 30 km
        XCTAssertEqual(d.start("5"), 50)
        XCTAssertEqual(d.label(73), "7.3")
        XCTAssertEqual(d.fieldText(50), "5")
        XCTAssertEqual(d.fieldText(73), "7.3")
        XCTAssertEqual(Wheel.duration.start("27.5"), 28)
        XCTAssertEqual(Wheel.duration.fieldText(28), "28")
        XCTAssertEqual(Wheel.hold.count, 36)
        XCTAssertEqual(Wheel.hold.start("30"), 5)
        XCTAssertEqual(Wheel.hold.start("2"), 0)
        XCTAssertEqual(Wheel.reps.start("99"), 49)
    }

    /// A hold counts down, ticks its set and, with Auto-start next, gets ready 5 s before the next hold.
    func testHoldFlow() {
        var log = StretchLog(Self.today("mobility"))
        log.rows = [StretchLog.Row(name: "Couch stretch", area: "hips", sets: 2, value: 45, isReps: false, category: "goal", skill: nil, ticks: [false, false]),
                    StretchLog.Row(name: "Pigeon", area: "", sets: 1, value: 30, isReps: false, category: "goal", skill: nil, ticks: [false])]
        var f = StretchFlow()
        var c = f.card(log, nowMs: 0)!
        XCTAssertEqual([c.kicker, c.detail, c.clock], ["Stretch 1 of 2 \u{00B7} Hips", "Set 1 of 2 \u{00B7} 45 s hold", "0:45"])
        XCTAssertEqual(c.buttons.map(\.title), ["Start hold", "Skip"])
        XCTAssertEqual(c.next, "Next: set 2")
        f.act("start", &log, nowMs: 0)
        c = f.card(log, nowMs: 10_000)!
        XCTAssertEqual(c.clock, "0:35")
        XCTAssertEqual(c.buttons.map(\.title), ["Pause", "Skip", "Done early"])
        f.act("pause", &log, nowMs: 10_000)
        XCTAssertEqual(f.card(log, nowMs: 99_000)!.clock, "0:35")
        XCTAssertEqual(f.card(log, nowMs: 99_000)!.buttons.map(\.title), ["Resume", "Skip"])
        f.act("resume", &log, nowMs: 100_000)
        XCTAssertFalse(f.step(&log, nowMs: 120_000))
        XCTAssertTrue(f.step(&log, nowMs: 135_000))
        XCTAssertEqual(log.rows[0].done, 1)
        XCTAssertEqual(f.mode, .rest)
        c = f.card(log, nowMs: 137_000)!
        XCTAssertEqual([c.kicker, c.clock], ["Get ready \u{00B7} Stretch 1 of 2 \u{00B7} Hips", "0:03"])
        XCTAssertEqual(c.buttons.map(\.title), ["Pause", "Skip", "Start now"])
        f.step(&log, nowMs: 140_000)
        XCTAssertEqual(f.mode, .hold)
        f.act("skip", &log, nowMs: 141_000)
        c = f.card(log, nowMs: 141_000)!
        XCTAssertEqual([c.kicker, c.name, c.next!], ["Stretch 2 of 2", "Pigeon", "Last one"])
        f.act("done", &log, nowMs: 141_000)
        c = f.card(log, nowMs: 141_000)!
        XCTAssertEqual([c.kicker, c.name, c.detail], ["Stretching", "That is the session", "2 of 3 sets done"])
        // Saved: the couch stretch with its one ticked set, the pigeon with its one.
        let s = log.save(nowMs: Self.now)
        let rec = Self.value(s.writes, "training:2026-06-17:1781645400000")!
        XCTAssertTrue(rec.hasSuffix(#""totalHoldSeconds":75}"#), rec)
    }
}

extension SessionFormTests {
    /// Session done after the run: 5 km, 27.5 min, the pace, the Charge it went in on, and the pace on your usual.
    func testRunDone() {
        var r = RunLog(Self.today("run")); r.pick("tempo"); r.distance = "5"; r.minutes = "27.5"; r.notes = "windy"
        var bag = Self.records
        for w in r.save(nowMs: Self.now).writes { bag.set(w.key, w.value) }
        let d = SessionDone(day: Self.day, records: bag, content: Self.content, charge: 12)!
        XCTAssertEqual(d.headline, "Session\ndone")
        XCTAssertEqual(d.figs.map { "\($0.value) \($0.label)" }, ["5 km", "27:30 min", "5:30 a km"])
        XCTAssertEqual(d.rows.map(\.text), ["Charge going in 12. Runs get a score after a few more."])
        XCTAssertEqual(d.rows.map(\.small), ["Score"])
        // The first tempo run has no usual: it is not compared with the easy and long ones (the web said "41 s faster").
        XCTAssertEqual(d.moved.map { [$0.name, $0.sub, $0.delta ?? ""] }, [["Run pace", "5:30 a km", ""]])
    }
}
