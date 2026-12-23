import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The Train screen and the log sheet on the made-up sample (spec/backup-sample.json) at the
   frozen moment the web reference shots use (2026-06-17 07:30 Brisbane). Every expected string
   is what the current app shows on that page (docs/swift/screens/web/train-*.png, log-*.png,
   loglifts-*.png). */
final class TrainTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../..").standardized
    static let content = try! EngineContent(librariesJSON: Data(contentsOf: root.appendingPathComponent("spec/libraries.json")))
    static let records = RecordBag(file: try! BackupFile(contentsOf: root.appendingPathComponent("spec/backup-sample.json")))
    static let day = AppDay(today: "2026-06-17", nowMs: 1_781_645_400_000, timeZone: TimeZone(identifier: "Australia/Brisbane")!)
    static var today: Today { Today(day: day, records: records, content: content) }

    func testDay() {
        XCTAssertEqual(Self.day.dateLine, "Wednesday 17 Jun")
        XCTAssertEqual(Self.day.clock(1_781_643_600_000), "07:00")
        XCTAssertEqual(AppDay.dayString(Date(timeIntervalSince1970: 1_781_645_400), Self.day.timeZone), "2026-06-17")
    }

    func testTrainScreen() {
        let s = TrainScreen(Self.today)
        XCTAssertEqual(s.state, .inProgress)
        XCTAssertEqual(s.label, "Today \u{00B7} in progress")
        XCTAssertEqual(s.title, "Full body")
        XCTAssertEqual(s.caption, "Started at 07:00. Pick up where you left off.")
        XCTAssertEqual(s.button, "Resume")
        XCTAssertEqual(s.heading, "The session")
        XCTAssertEqual(s.rows.map(\.name), ["Back Squat", "Medicine Ball Rotational Throw", "Barbell Row", "90/90 External Rotation"])
        XCTAssertEqual(s.rows.map(\.dose), ["5 \u{00D7} 3\u{2013}6", "3 \u{00D7} 1\u{2013}5", "3 \u{00D7} 6\u{2013}10", "3 \u{00D7} 8\u{2013}12"])
        XCTAssertEqual(s.rows.map(\.sub), ["85 kg \u{00B7} lighter for injury", nil, nil, nil])
    }

    func testWarmup() {
        let l = LogSheet(Self.today)
        let w = try! XCTUnwrap(l.warmup)
        XCTAssertEqual(w.drills.map(\.text), ["Band monster walks", "FIFA 11+ walking lunge", "Quadruped reach-throughs", "Wrist/forearm rotations",
                                              "Ramp up on Back Squat: 35kg\u{00D7}5, 50kg\u{00D7}3, 67.5kg\u{00D7}2, 77.5kg\u{00D7}1 \u{2014} 3 min"])
        XCTAssertEqual(w.drills.map(\.dose), ["8-10/side", "10/side", "\u{00D7}8-10", "8-10/side", nil])
        XCTAssertEqual(w.drills.map(\.stage), ["MOVE", "MOVE", "MOVE", "MOVE", "PRIME"])
        XCTAssertEqual(w.drills.map(\.key), ["d1nyz9gr", "df0z1v0", "d1oedodq", "d1e6uj7r", "d8z7ekh"])
        XCTAssertEqual(w.line, "6 min \u{00B7} 1 of 5")
        XCTAssertEqual(w.big.value, "5"); XCTAssertEqual(w.big.unit, "min left")
        XCTAssertEqual(w.ticks.filter(\.tall).count, 5)
        XCTAssertEqual(w.ticks.filter(\.on).count, 10)
        XCTAssertEqual(l.cooldown?.drills.count, 5)
    }

    func testLiftActions() {
        var l = LogSheet(Self.today)
        let n = l.lifts[1].sets.count
        l.addSet(lift: 1)
        XCTAssertEqual(l.lifts[1].sets.count, n + 1)
        XCTAssertEqual(l.lifts[1].sets.last?.done, false)
        XCTAssertEqual(l.lifts[1].sets.last?.weight, l.lifts[1].sets[n - 1].weight)
        l.lifts[1].sets[n].weight = 99
        l.sameAsFirst(lift: 1)
        XCTAssertEqual(l.lifts[1].sets[n].weight, l.lifts[1].sets[0].weight)
        let gone = l.deleteSet(lift: 1, set: 0)
        XCTAssertNotNil(gone)
        XCTAssertEqual(l.lifts[1].sets.count, n)
        l.insertSet(gone!, lift: 1, at: 0)
        XCTAssertEqual(l.lifts[1].sets.count, n + 1)
        XCTAssertEqual(l.roundKg(108.6), 107.5)
        XCTAssertEqual(l.roundKg(5), 20)
        // Only a barbell has a floor.
        XCTAssertEqual(l.roundKg(10.5, barbell: false), 10)
        // Felt easy: every set done, 2 or more in reserve → nextkg at the next plate jump.
        l.lifts[0].rir = 2
        let nk = try! XCTUnwrap(l.nextKg(lift: 0, today: "2026-06-17"))
        XCTAssertEqual(nk.key, "nextkg:back squat")
        XCTAssertEqual(nk.kg, 110)
    }

    func testLifts() {
        let l = LogSheet(Self.today)
        XCTAssertEqual(l.progressLine, "4 of 13 sets \u{00B7} Medicine Ball Rotational Throw")
        let sq = l.lifts[0]
        XCTAssertEqual(sq.aim, "4 sets \u{00B7} Aim 3\u{2013}6 reps at 107.5 kg \u{2191} +2.5 vs last")
        XCTAssertEqual(sq.range, "3\u{2013}6")
        XCTAssertEqual(sq.last(0), "last 105 kg")
        XCTAssertEqual(sq.sets, Array(repeating: LogSheet.SetRow(reps: 5, weight: 107.5, done: true), count: 4))
        XCTAssertEqual(sq.plates(min: 1.25), "20 kg bar + 25 + 15 + 2.5 + 1.25 each side")
        XCTAssertEqual(sq.rir, 2)
        XCTAssertEqual(sq.feltEasy(jump: l.plateJump), "Felt easy. +2.5 kg next time?")
        XCTAssertEqual(l.lifts.map { $0.sets.count }, [4, 3, 3, 3])
    }

    func testSave() {
        var l = LogSheet(Self.today)
        l.lifts[1].sets[0].done = true
        let out = l.saveRecords(nowMs: Self.day.nowMs, morningScore: 41.5)
        let tr = out.first { $0.key.hasPrefix("training:") }!
        XCTAssertEqual(tr.value?.object?.number("morningScore"), 41.5)
        XCTAssertEqual(out.map(\.key), ["weekplan:2026-06-17:am", "planned_session:2026-06-17", "training:2026-06-17:1781645400000",
                                        "sessionSummary:2026-06-17", "logging:2026-06-17", "logdraft:2026-06-17:am"])
        let s = try! XCTUnwrap(tr.value?.object)
        XCTAssertEqual(s.string("type"), "strength"); XCTAssertEqual(s.string("workoutTag"), "full_body")
        XCTAssertEqual(s.number("durationMin"), 30); XCTAssertEqual(s.number("startedAt"), 1_781_643_600_000)
        let ex = s.objects("exercises")!
        // The lifts with nothing ticked were not done: left out (the old app saved them as planned).
        XCTAssertEqual(ex.map { $0.string("name") }, ["Back Squat", "Medicine Ball Rotational Throw"])
        XCTAssertEqual(ex.map { $0.bool("repsPrefilled") ?? false }, [false, false])
        XCTAssertEqual(out[0].value?.object?.object("details")?.objects("exercises")?.count, 4)
        XCTAssertEqual(ex[0].number("sets"), 4); XCTAssertEqual(ex[0].number("weight"), 107.5); XCTAssertEqual(ex[0].number("volume"), 2150)
        XCTAssertEqual(ex[0].object("effort")?.number("rir"), 2)
        // Read back through the typed view the Store's screens use.
        let v = try! XCTUnwrap(TrainingView(tr.value!))
        XCTAssertEqual(v.exercises.count, 2)
        XCTAssertTrue(v.issues().isEmpty, "\(v.issues())")
        // Every set ticked (the web's Finish workout): 2,510 kg moved, as the web saves it. Barbell
        // Row has no history, so it opens at the bare bar (startingLoadFor), 3 × 6 × 20 = 360;
        // the throw keeps its number as a result and moves nothing.
        var all = LogSheet(Self.today)
        for i in all.lifts.indices { for j in all.lifts[i].sets.indices { all.lifts[i].sets[j].done = true } }
        let sv = try! XCTUnwrap(all.saveRecords(nowMs: Self.day.nowMs).first { $0.key.hasPrefix("training:") }!.value?.object)
        XCTAssertEqual(sv.number("totalVolume"), 2510)
        let ex2 = sv.objects("exercises")!
        XCTAssertEqual(ex2.map { $0.number("volume") }, [2150, 0, 360, 0])
        XCTAssertEqual(ex2[2].number("weight"), 20)
        XCTAssertEqual(ex2[1]["weight"], .null); XCTAssertEqual(ex2[1].string("resultUnit"), "m")
        // The draft keeps what is done.
        let dr = l.draftRecords(nowMs: Self.day.nowMs)
        XCTAssertEqual(dr.map(\.key), ["logdraft:2026-06-17:am"])
    }
}

final class DrillLogTests: XCTestCase {
    func testTicks() throws {
        let l = LogSheet(TrainTests.today)
        let w = try XCTUnwrap(l.warmup), c = try XCTUnwrap(l.cooldown)
        let wd = try XCTUnwrap(w.drills.first { !($0.area ?? "").isEmpty })
        let out = LogSheet.toggleDrill(wd, list: "warmup", stage: w, records: TrainTests.records, today: "2026-06-17")
        XCTAssertEqual(out.map(\.key), ["drills:warmup", "warmupLog:2026-06-17"])
        let log = try XCTUnwrap(out[1].value?.object)
        XCTAssertEqual(log.strings("areas"), [wd.area!])
        XCTAssertEqual(log.object("secondsByArea")?.number(wd.area!), 0)
        let cd = try XCTUnwrap(c.drills.first { $0.seconds > 0 && !($0.area ?? "").isEmpty })
        let co = LogSheet.toggleDrill(cd, list: "cooldown", stage: c, records: TrainTests.records, today: "2026-06-17")
        XCTAssertEqual(co[1].key, "postMobilityLog:2026-06-17")
        XCTAssertEqual(co[1].value?.object?.object("secondsByArea")?.number(cd.area!), cd.seconds)
    }
}

final class LiftSummaryTests: XCTestCase {
    func testSummary() throws {
        var l = LogSheet(TrainTests.today)
        l.lifts[0].sets[0].done = false
        XCTAssertNil(LiftSummary(l, lift: 0))
        for i in l.lifts[0].sets.indices { l.lifts[0].sets[i].done = true }
        let s = try XCTUnwrap(LiftSummary(l, lift: 0))
        XCTAssertEqual(s.kicker, "Lift 1 of 4 done")
        XCTAssertEqual(s.sets, "4")
        XCTAssertEqual(s.moved, "2,150")
        XCTAssertEqual(s.movedLabel, "Kg moved")
        XCTAssertEqual(s.bars.first?.label, "107.5\u{00D7}5")
        XCTAssertEqual(s.button, "Next \u{00B7} Medicine Ball Rotational Throw")
        XCTAssertEqual(s.vsLast, "+50")
        XCTAssertEqual(s.bars.first?.last, 525)
    }
}

/* The Session done page after the sample's session is saved, against what the current app's page
   says for the same save (docs/swift/screens/web/done-*.png). */
final class SessionDoneTests: XCTestCase {
    func testAfterSave() throws {
        var l = LogSheet(TrainTests.today)
        for i in l.lifts.indices { for j in l.lifts[i].sets.indices { l.lifts[i].sets[j].done = true } }
        let out = l.saveRecords(nowMs: TrainTests.day.nowMs, morningScore: 41.5)
        var pairs = TrainTests.records.keys.map { (key: $0, value: TrainTests.records[$0]!) }
        for w in out { pairs.removeAll { $0.key == w.key }; if let v = w.value { pairs.append((w.key, v)) } }
        let d = try XCTUnwrap(SessionDone(day: TrainTests.day, records: RecordBag(pairs), content: TrainTests.content))
        XCTAssertEqual(d.headline, "New\nbest")
        XCTAssertEqual(d.figs.map(\.label), ["Sets", "kg moved", "min"])
        XCTAssertEqual(d.figs.last?.value, "30")
        let best = try XCTUnwrap(d.rows.first { $0.kind == .best })
        XCTAssertEqual(best.text, "Back Squat \u{00B7} 107.5 kg \u{00D7} 5")
        XCTAssertEqual(best.tag, "PR")
        let m = try XCTUnwrap(d.moved.first)
        XCTAssertEqual(m.name, "Back Squat")
        XCTAssertEqual(m.sub, "125.5 kg est. max")
        XCTAssertEqual(m.delta, "+3 kg")
        // The page says it once: one row for the squat, none below.
        let s = d.shown, b = try XCTUnwrap(s.rows.first { $0.kind == .best })
        XCTAssertEqual([b.small, b.text, b.tag], ["Back Squat", "107.5 kg \u{00D7} 5 \u{00B7} 125.5 kg est. max", "+3 kg"])
        XCTAssertFalse(s.moved.contains { $0.name == "Back Squat" }); XCTAssertEqual(s.moved.count, d.moved.count - 1)
        // The web said 89, +3.6%: it added the reps in reserve logged today to a history without them. Weight for
        // weight the squat rose 2.5 kg a week to 105 on 4 June, so 107.5 on the 17th is a best but a little under that line.
        XCTAssertEqual(d.rows.last?.text, "26 \u{00B7} \u{2212}2.0% on your trend")
        XCTAssertEqual(d.rows.last?.band, "Settling in")
        XCTAssertEqual(d.week.map(\.letter).joined(), "MTWTFSS")
        XCTAssertEqual(d.week.map(\.done), [true, false, true, false, false, false, false])
        XCTAssertEqual(d.week.map(\.today), [false, false, true, false, false, false, false])
        XCTAssertNil(SessionDone(day: TrainTests.day, records: TrainTests.records, content: TrainTests.content))
    }
}

/* How to: each library lift's own words, the fault as one line and the library's note. */
final class HowToTests: XCTestCase {
    func testTips() {
        let c = TrainTests.content
        let sq = HowTo(name: "Back Squat", content: c)
        XCTAssertEqual(sq.title, "How to \u{00B7} Back Squat")
        XCTAssertEqual(sq.cueTexts.first, "Bar on the upper back. Big breath in and brace before you move.")
        XCTAssertEqual(sq.cues.map(\.phase), [.setup, .down, .up])
        XCTAssertNil(sq.why)
        XCTAssertEqual(HowTo(name: "Barbell Row", content: c).bad, "Standing up with each rep.")
        let mb = HowTo(name: "Medicine Ball Rotational Throw", content: c)
        XCTAssertEqual(mb.cueTexts.first, "Stand side on to a wall with the ball at the back hip.")
        XCTAssertTrue(mb.why?.hasPrefix("The only rotational power movement in th") ?? false)
        XCTAssertEqual(HowTo(name: "90/90 External Rotation", content: c).wordsId, "ninety_ninety_external_rotation")
        XCTAssertTrue(HowTo(name: "Goblet Squat", content: c).why?.hasPrefix("Front-loaded squat pattern") ?? false)
    }
}
