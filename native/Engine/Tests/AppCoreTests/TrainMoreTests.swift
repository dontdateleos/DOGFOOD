import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Train's rows, card, injury check and day options on the made-up sample at the frozen moment
   (2026-06-17 07:30 Brisbane). Expected values are what the current app shows or writes there
   (each day option run through the old app's own functions on the same sample). */
final class TrainMoreTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    static let root = TrainTests.root
    static let content = try! EngineContent(librariesJSON: Data(contentsOf: root.appendingPathComponent("spec/libraries.json")),
                                            constantsJSON: Data(contentsOf: root.appendingPathComponent("spec/constants.json")))
    static let records = TrainTests.records
    static let day = TrainTests.day
    /// With the sample's Charge (12, as Readings works it out), which sets the ground work's band.
    static let sr = Readings(day: day, records: records, content: content).sr
    static var today: Today { var t = Today(day: day, records: records, content: content); t.charge = 12; t.readiness = sr; return t }

    func testRows() {
        let t = Self.today, l = LogSheet(t)
        XCTAssertEqual(TrainMore.warmupRow(t, l), .init(title: "Warm-up", sub: "5 moves", meta: "~6 min"))
        XCTAssertEqual(TrainMore.cooldownRow(t, l), .init(title: "Cooldown", sub: "5 moves", meta: "~9 min"))
        XCTAssertEqual(TrainMore.alertRow(t), .init(title: "\u{2212}1 rep", sub: "You accepted this today", meta: ""))
        XCTAssertEqual(TrainMore.fabWord(t), "Resume")
        XCTAssertFalse(TrainMore.holdArmed(t))
    }

    func testChargeOfSample() {
        XCTAssertEqual(Readings(day: Self.day, records: Self.records, content: Self.content).charge?.charge, 12)
    }

    func testCharge() {
        let a = TrainMore.chargeAdjust("lift", charge: 12, learned: nil)!
        XCTAssertEqual(a.adj, -0.038, accuracy: 1e-9)
        XCTAssertFalse(a.flat)
        XCTAssertEqual(TrainMore.chargeWeight(85, adj: a.adj), 82.5)
        XCTAssertEqual(TrainMore.chargeWeight(8, adj: a.adj), 7.5)
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "lift", pred: 60, learned: nil), "Wake near 60 and tomorrow\u{2019}s weights go up 1%.")
        XCTAssertNil(TrainMore.bedtimeNext(kind: "lift", pred: 55, learned: nil))
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "lift", pred: 90, learned: nil), "Wake near 90 and tomorrow\u{2019}s weights go up 4%.")
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "lift", pred: 20, learned: nil), "Wake near 20 and tomorrow\u{2019}s weights go down 3%.")
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "run", pred: 72, learned: nil), "Wake near 72 and tomorrow\u{2019}s run gets strides.")
    }

    /// The stack as the old app builds it on the sample: the injury check, Take today down (Charge 12, the
    /// bottom of the range), Modify around the knee, and the leg day a day after Sunday's intervals.
    func testCards() {
        let c = TrainMore.cards(Self.today)
        XCTAssertEqual(c.map(\.type), ["injury_check", "prescription_reduce", "modify", "modify"])
        XCTAssertEqual(c.map(\.title), ["How is the left knee today?", "Take today down", "Modify around: left knee", "A heavy leg day is close to a hard run"])
        XCTAssertEqual(c[0].signals, ["left knee: last rated 4 out of 10, 30 days ago.", "Check opens on that number. If nothing changed it is one tap."])
        XCTAssertEqual(TrainMore.shownLines(c[0]), ["Left knee: 4/10, 30 days ago.", "Same today? One tap."])
        XCTAssertEqual(c[1].signals, ["Aerobic work or rest. Nothing novel, nothing maximal.", "Lifting: technique work only, four or more reps in reserve.",
                                      "These limits are yours. Your effort setting is Balanced."])
        XCTAssertTrue(c[1].profileLink)
        XCTAssertEqual(JSONValue.object(c[1].meta).description, #"{"taxonomy":"Reduce","signalCount":4}"#)
        XCTAssertEqual(Array(c[2].signals.prefix(3)), ["Current severity 3.0 (onset 2026-05-08)", "Avoid movements loading this area directly today",
            "Planned exercises affected: Back Squat \u{2014} consider reducing load/volume or substituting"])
        XCTAssertTrue(c[2].signals[3].hasPrefix("Tendinopathy protocol (patellar): "))
        XCTAssertEqual(c[3].signals[0], "interval run on 2026-06-14 and lower-body strength on 2026-06-15 \u{2014} 24h apart")
        // Answered today: gone from the stack.
        var r = Self.records
        for w in TrainMore.decide(c[0], accepted: false, today: Self.day.today, nowMs: Self.day.nowMs) { r.set(w.key, w.value) }
        var t = Today(day: Self.day, records: r, content: Self.content); t.readiness = Self.sr
        XCTAssertEqual(TrainMore.cards(t).first?.type, "prescription_reduce")
        // Accepting Take today down: four signals' worth, so the weight lever, 10% off.
        let w = TrainMore.decide(c[1], accepted: true, today: Self.day.today, nowMs: Self.day.nowMs)
        XCTAssertEqual(w.last?.key, "todayAdjustment:2026-06-17")
        XCTAssertEqual(w.last?.value?.description, #"{"date":"2026-06-17","lever":"weight","delta":-10}"#)
        XCTAssertEqual(w.first?.value?.object?["meta"]?.description, #"{"taxonomy":"Reduce","signalCount":4}"#)
        // No check-in this morning: no stack.
        var r2 = Self.records; r2.set("entry:2026-06-17", nil)
        XCTAssertTrue(TrainMore.cards(Today(day: Self.day, records: r2, content: Self.content)).isEmpty)
    }

    func testInjuryCheck() {
        let items = TrainMore.injuryItems(Self.records)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].question, "How is the left knee today?")
        XCTAssertEqual(items[0].hint, "Starts on your last rating, 4. 0 means gone.")
        XCTAssertEqual(items[0].chips.map(\.label), ["Popped, then swelled", "Can\u{2019}t put weight on it", "Numb or weak", "Hurts at night or rest", "Calf hot and swollen"])
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [4]), "Same as last time")
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [2]), "Better \u{00B7} save 2/10")
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [6]), "Worse \u{00B7} save 6/10")
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [0]), "Gone \u{00B7} mark it healed")
        let same = TrainMore.saveInjuryCheck(items, picks: [4], flags: [[]], records: Self.records, day: Self.day)
        XCTAssertEqual(same.toast, "Injury check saved")
        let o = same.writes[0].value!.object!
        XCTAssertEqual(o.string("confirmedOn"), "2026-06-17")
        XCTAssertEqual(o.string("decayFrom"), "2026-06-17")
        XCTAssertEqual(o.objects("checkins")?.last?.number("v"), 4)
        XCTAssertEqual(TrainMore.saveInjuryCheck(items, picks: [0], flags: [[]], records: Self.records, day: Self.day).toast, "Saved \u{00B7} marked healed")
        XCTAssertEqual(TrainMore.saveInjuryCheck(items, picks: [4], flags: [["night"]], records: Self.records, day: Self.day).toast, "Saved \u{00B7} see a physio or doctor")
    }

    func testDayOptions() {
        let o = TrainMore.dayOptions("2026-06-17", day: Self.day, records: Self.records, content: Self.content, charge: 12)
        XCTAssertEqual(o.title, "Wednesday 17 Jun \u{00B7} today")
        XCTAssertEqual(o.now.map(\.title), ["Full body"])
        XCTAssertEqual(o.note, "Charge is 12, low for a lifting session. Keep the main lifts and drop the rest, or move it to a fresher day.")
        XCTAssertEqual(o.rows.map(\.title), ["Trim it", "Swap days", "Different session", "Edit", "Remove"])
        XCTAssertEqual(o.rows.map(\.sub), ["Main lifts only, same weights", "Another day this week", "The best one for this day", "Change or add a session", "Take it out, or the whole day off"])
        XCTAssertEqual(o.rows[3].subs.map(\.label), ["Edit Full body", "Add a second session"])
        XCTAssertEqual(o.rows[4].subs.map(\.label), ["Remove Full body", "Not training this day"])
        XCTAssertEqual(o.strip.map(\.wd), ["Wed", "Thu", "Fri", "Sat", "Sun"])
        XCTAssertTrue(o.startAsPlanned)
        let past = TrainMore.dayOptions("2026-06-15", day: Self.day, records: Self.records, content: Self.content, charge: 12)
        XCTAssertTrue(past.locked)
        XCTAssertEqual(past.tip, "This day has been and gone, so it stays where it is.")
    }

    /// Each option as the old app wrote it on the sample (moveDayPlan, the day menu's acts,
    /// swapDayForBest, chargeTrimBtn, skipTodayWorkoutBtn).
    /// Accept on each card under the injury check writes the old app's rec: record (by its probe).
    func testCardRecords() {
        let t = Self.today
        let cards = TrainMore.cards(t)
        let want = [#"{"date":"2026-06-17","type":"prescription_reduce","title":"Take today down","meta":{"taxonomy":"Reduce","signalCount":4},"decision":"accepted","timestamp":1781645400000}"#, #"{"date":"2026-06-17","type":"modify","title":"Modify around: left knee","meta":{"injuryId":"1778189400000","part":"left knee"},"decision":"accepted","timestamp":1781645400000}"#, #"{"date":"2026-06-17","type":"modify","title":"A heavy leg day is close to a hard run","meta":{},"decision":"accepted","timestamp":1781645400000}"#]
        for (c, w) in zip(cards.dropFirst(), want) {
            let out = TrainMore.decide(c, accepted: true, today: "2026-06-17", nowMs: t.day.nowMs)
            XCTAssertEqual(out.first?.value?.description, w, c.title)
        }
    }

    func testPlaceBlock() {
        XCTAssertEqual(TrainMore.placeBlock(date: "2026-06-18", slot: "pm", type: "run").value?.description, #"{"type":"run","details":{"distanceKm":null,"notes":""}}"#)
        XCTAssertEqual(TrainMore.placeBlock(date: "2026-06-18", slot: "pm", type: "strength").key, "weekplan:2026-06-18:pm")
        XCTAssertEqual(TrainMore.placeBlock(date: "2026-06-18", slot: "am", type: "mobility").value?.description, #"{"type":"mobility","details":{"stretches":[]}}"#)
    }

    func testDayActions() {
        func keys(_ o: ProgramMore.Outcome) -> [String: String?] {
            var out: [String: String?] = [:]
            for w in o.writes {
                guard let v = w.value?.object else { out[w.key] = .some(nil); continue }
                if let ty = v.string("type") {
                    let d = v.object("details")
                    out[w.key] = "\(ty)|\(d?.string("workoutTag") ?? "")|\((d?.objects("exercises") ?? []).map { $0.string("name") ?? "" }.joined(separator: ";"))"
                } else { out[w.key] = "{\(v.keys.joined(separator: ","))}" }
            }
            return out
        }
        let d = Self.day, r = Self.records, c = Self.content
        var o = TrainMore.moveDay("2026-06-17", to: "2026-06-19", day: d, records: r, content: c)
        XCTAssertEqual(o.message, "Today and Fri 19 Jun swapped")
        XCTAssertEqual(keys(o)["weekplan:2026-06-19:am"], "strength|full_body|Back Squat;Medicine Ball Rotational Throw;Barbell Row;90/90 External Rotation")
        XCTAssertEqual(keys(o)["weekplan:2026-06-17:am"], "run||")
        XCTAssertEqual(keys(o)["planned_session:2026-06-17"], .some(String?.none))
        o = TrainMore.moveDay("2026-06-18", to: "2026-06-19", day: d, records: r, content: c)
        XCTAssertEqual(o.message, "Easy run moved to Thu 18 Jun")
        XCTAssertEqual(Set(keys(o).keys), ["weekplan:2026-06-19:am", "weekplan:2026-06-18:am"])
        o = TrainMore.dayAction(.clear, date: "2026-06-19", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Fri 19 Jun cleared")
        XCTAssertEqual(Set(keys(o).keys), ["weekplan:2026-06-19:am"])
        o = TrainMore.dayAction(.off, date: "2026-06-18", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Nothing will be planned for Thu 18 Jun")
        XCTAssertEqual(keys(o), ["dayoff:2026-06-18": "{date,at}"])
        o = TrainMore.dayAction(.best, date: "2026-06-18", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "The day swapped for upper body and mobility")
        // The two after the row are the week's short muscles, added where the day has the time (2026-12-26).
        XCTAssertEqual(keys(o)["weekplan:2026-06-18:am"], "strength|upper|Bench Press;Medicine Ball Rotational Throw;Seated Cable Row;Tricep Pushdown;Hanging Leg Raise")
        XCTAssertEqual(keys(o)["weekplan:2026-06-18:pm"], "mobility||")
        o = TrainMore.dayAction(.best, date: "2026-06-19", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Easy run swapped for upper body and mobility (no heavy legs before your game)")
        o = TrainMore.dayAction(.trim, date: "2026-06-17", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Trimmed to the main lifts")
        XCTAssertEqual(keys(o)["weekplan:2026-06-17:am"], "strength|full_body|Back Squat")
        o = TrainMore.dayAction(.skip, date: "2026-06-17", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Full body removed from today")
        XCTAssertEqual(keys(o), ["weekplan:2026-06-17:am": String?.none, "planned_session:2026-06-17": String?.none])
    }
}

/* The log sheet's ⋯ menu on the sample, without today's draft (so nothing is done yet). */
final class LogMenuTests: XCTestCase {
    static var sheet: LogSheet {
        var r = TrainMoreTests.records
        for k in r.keys(prefix: "logdraft:") { r.set(k, nil) }
        return LogSheet(Today(day: TrainMoreTests.day, records: r, content: TrainMoreTests.content))
    }

    func testWarmupSets() {
        XCTAssertEqual(LogSheet.rampUpSets(107.5, reps: 5, jump: 2.5).map(\.kg), [42.5, 65, 85, 97.5])
        XCTAssertEqual(LogSheet.rampUpSets(100, reps: 8, jump: 2.5).map(\.reps), [8, 4])
        XCTAssertEqual(LogSheet.rampUpSets(100, reps: 6, jump: 2.5).map(\.kg), [40, 60, 80])
        var s = Self.sheet
        XCTAssertTrue(s.canWarm(lift: 0))
        XCTAssertFalse(s.canWarm(lift: 2))
        let before = s.lifts[0].sets.count, total = s.totalSets
        s.addWarmupSets(lift: 0)
        // Work sets of 6 (last time's 5, one more): the middle ramp, 40/60/80%.
        XCTAssertEqual(s.lifts[0].sets[3].reps, 6)
        XCTAssertEqual(s.lifts[0].sets.count, before + 3)
        XCTAssertEqual(s.lifts[0].sets.prefix(3).map(\.reps), [8, 5, 3])
        XCTAssertEqual(s.lifts[0].sets.prefix(4).map(\.warm), [true, true, true, false])
        XCTAssertEqual(s.workIndex(lift: 0).prefix(5).map { $0 }, [-1, -1, -1, 0, 1])
        XCTAssertEqual(s.totalSets, total)
        XCTAssertFalse(s.canWarm(lift: 0))
        // Warm-up sets are not saved.
        for j in s.lifts[0].sets.indices { s.lifts[0].sets[j].done = true }
        let ex = s.saveRecords(nowMs: 1).first { $0.key.hasPrefix("training:") }!.value!.object!.objects("exercises")!
        XCTAssertEqual(ex[0].number("sets"), Double(before))
    }

    func testSetTypes() {
        var s = Self.sheet
        s.setType(lift: 0, set: 1, "d")
        s.setType(lift: 0, set: 2, "f")
        XCTAssertEqual(s.lifts[0].sets[1].badge(1), "D")
        XCTAssertEqual(s.lifts[0].sets[2].badge(2), "F")
        for j in s.lifts[0].sets.indices { s.lifts[0].sets[j].done = true }
        let ex = s.saveRecords(nowMs: 1).first { $0.key.hasPrefix("training:") }!.value!.object!.objects("exercises")!
        XCTAssertEqual(ex[0].string("setTypes"), "n,d,f,n,n")
        s.setType(lift: 0, set: 0, "w")
        XCTAssertEqual(s.lifts[0].sets[0].badge(-1), "W")
    }

    func testSupersetAndLifts() {
        var s = Self.sheet
        XCTAssertEqual(s.toggleSuperset(lift: 2), "Paired with 90/90 External Rotation")
        XCTAssertEqual(s.pairOf(lift: 3), "Barbell Row")
        XCTAssertFalse(s.restsAfter(lift: 2))
        XCTAssertTrue(s.restsAfter(lift: 3))
        XCTAssertNil(s.toggleSuperset(lift: 3))
        XCTAssertNil(s.pairOf(lift: 2))
        XCTAssertFalse(s.canPair(lift: 3))
        let gone = s.removeLift(1)
        XCTAssertEqual(gone?.name, "Medicine Ball Rotational Throw")
        XCTAssertEqual(s.lifts.count, 3)
        s.insertLift(gone!, at: 1)
        XCTAssertEqual(s.lifts[1].name, "Medicine Ball Rotational Throw")
        s.addLift("Bench Press")
        XCTAssertEqual(s.lifts.last?.name, "Bench Press")
        XCTAssertEqual(s.lifts.last?.sets.count, 3)
        let a = s.alternatives(lift: 0)
        XCTAssertEqual(a.lead.prefix(25), "Instead of Back Squat (Qu")
        XCTAssertFalse(a.list.isEmpty)
        XCTAssertLessThanOrEqual(a.list.count, 8)
        s.swapLift(2, to: a.list.isEmpty ? "Seated Cable Row" : "Seated Cable Row")
        XCTAssertEqual(s.lifts[2].name, "Seated Cable Row")
        XCTAssertEqual(s.lifts[2].sets.count, 3)
    }
}
