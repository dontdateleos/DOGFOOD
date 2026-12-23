import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Logging a lifting session: nothing entered is lost, and the numbers saved are the ones shown.
   Made-up plan and history throughout. */
final class LogDraftTests: XCTestCase {
    static let T = "2026-06-17", now = 1_781_694_000_000.0
    static func j(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    static func ex(_ name: String, _ sets: Int = 3, _ lo: Int = 5, _ hi: Int = 8, _ more: String = "") -> String {
        #"{"name":"\#(name)","sets":\#(sets),"repLow":\#(lo),"repHigh":\#(hi)\#(more)}"#
    }
    static func done(_ date: String, _ list: String, _ more: String = "") -> JSONValue {
        j(#"{"date":"\#(date)","slot":"am","type":"strength","timestamp":1,"exercises":[\#(list)]\#(more)}"#)
    }
    static func plan(_ list: [String]) -> JSONValue {
        j(#"{"type":"strength","details":{"workoutTag":"full_body","plannedFocus":"hypertrophy","exercises":[\#(list.joined(separator: ","))]}}"#)
    }
    static func bag(_ plan: [String], _ more: [(String, JSONValue)] = []) -> RecordBag {
        RecordBag([(key: "weekplan:\(T):am", value: Self.plan(plan))] + more.map { (key: $0.0, value: $0.1) })
    }
    static func today(_ r: RecordBag, slot: String = "am", date: String = T, editing: String? = nil) -> Today {
        Today(day: AppDay(today: date, nowMs: now, timeZone: TrainMoreTests.day.timeZone), records: r, content: TrainMoreTests.content, slot: slot, editing: editing)
    }
    static func apply(_ w: [RecordWrite], _ r: inout RecordBag) { for x in w { r.set(x.key, x.value) } }
    static func lifts(_ w: [RecordWrite]) -> [JSONObject] { w.first { $0.key.hasPrefix("training:") }?.value?.object?.objects("exercises") ?? [] }

    // MARK: the draft

    /// Leaving mid-lift and coming back: the sheet is as it was left, ticked or not.
    func testDraftHoldsTheWholeSheet() {
        var r = Self.bag([Self.ex("Back Squat", 4), Self.ex("Bench Press"), Self.ex("Barbell Row"), Self.ex("Leg Curl")])
        var l = LogSheet(Self.today(r))
        XCTAssertEqual(l.lifts.count, 4)
        l.setValue(lift: 0, set: 0, field: "kg", 100)
        l.lifts[0].sets[0].done = true; l.lifts[0].sets[1].done = true
        l.setType(lift: 0, set: 3, "f")
        l.addSet(lift: 1)
        l.setValue(lift: 1, set: 1, field: "reps", 7)
        l.swapLift(2, to: "Dumbbell Row")
        _ = l.removeLift(3)
        l.addLift("Plank")
        XCTAssertNotNil(l.toggleSuperset(lift: 1))
        Self.apply(l.draftRecords(nowMs: Self.now), &r)
        let back = LogSheet(Self.today(r))
        XCTAssertEqual(back.lifts.map(\.name), ["Back Squat", "Bench Press", "Dumbbell Row", "Plank"])
        XCTAssertEqual(back.lifts.map(\.sets), l.lifts.map(\.sets))
        XCTAssertEqual(back.lifts.map(\.planName), l.lifts.map(\.planName))
        XCTAssertEqual(back.lifts.map(\.repLow), l.lifts.map(\.repLow))
        XCTAssertEqual(back.pairs.mapValues(\.to), ["Bench Press": "Dumbbell Row", "Dumbbell Row": "Bench Press"])
        XCTAssertEqual(back.next?.lift, 0); XCTAssertEqual(back.next?.set, 2)
        // And a second time round, from the draft of the draft.
        Self.apply(back.draftRecords(nowMs: Self.now), &r)
        XCTAssertEqual(LogSheet(Self.today(r)).lifts.map(\.sets), l.lifts.map(\.sets))
        // Saved either way, it is the same session.
        XCTAssertEqual(Self.lifts(back.saveRecords(nowMs: Self.now)), Self.lifts(l.saveRecords(nowMs: Self.now)))
    }
    /// A draft from before holds only its rows: still read, ticked as they were.
    func testOldDraftStillReads() {
        let r = Self.bag([Self.ex("Back Squat", 4), Self.ex("Bench Press")],
                         [("logdraft:\(Self.T):am", Self.j(#"{"rows":[{"name":"Back Squat","sets":"2","reps":"5,5","weight":"100,100","fail":false,"rir":"1"}],"runMin":""}"#))])
        let l = LogSheet(Self.today(r))
        XCTAssertEqual(l.lifts[0].sets, Array(repeating: LogSheet.SetRow(reps: 5, weight: 100, done: true), count: 2))
        XCTAssertEqual(l.lifts[0].rir, 1)
        XCTAssertFalse(l.lifts[1].sets.contains { $0.done })
    }
    /// The plan changed after the draft: what it gained shows, what it lost goes unless a set was done.
    func testDraftFollowsThePlan() {
        var r = Self.bag([Self.ex("Back Squat"), Self.ex("Bench Press"), Self.ex("Leg Curl")])
        var l = LogSheet(Self.today(r))
        l.lifts[0].sets[0].done = true
        Self.apply(l.draftRecords(nowMs: Self.now), &r)
        r.set("weekplan:\(Self.T):am", Self.plan([Self.ex("Bench Press"), Self.ex("Lat Pulldown")]))
        XCTAssertEqual(LogSheet(Self.today(r)).lifts.map(\.name), ["Back Squat", "Bench Press", "Lat Pulldown"])
    }
    /// A draft bent out of shape never crashes, and never invents a lift.
    func testBentDraft() {
        for bad in [#"{"sheet":{"lifts":[{"name":"","sets":[{}]},{"sets":3},7,{"name":"Bench Press","sets":[{"r":"x","w":null,"d":1}],"rir":1e99}],"pairs":[{"a":"Bench Press"}],"open":4}}"#, #"{"sheet":{}}"#, #"{"sheet":[]}"#, #"{"rows":5}"#] {
            let l = LogSheet(Self.today(Self.bag([Self.ex("Bench Press")], [("logdraft:\(Self.T):am", Self.j(bad))])))
            XCTAssertEqual(l.lifts.map(\.name), ["Bench Press"], bad)
            XCTAssertNotNil(l.saveRecords(nowMs: Self.now).first)
        }
    }

    // MARK: what Finish saves

    func testFinishSavesOnlyWhatWasDone() {
        let r = Self.bag([Self.ex("Back Squat", 4), Self.ex("Bench Press"), Self.ex("Barbell Row")])
        var l = LogSheet(Self.today(r))
        l.lifts[1].sets[0].done = true
        let w = l.saveRecords(nowMs: Self.now)
        XCTAssertEqual(Self.lifts(w).map { $0.string("name") }, ["Bench Press"])
        XCTAssertEqual(Self.lifts(w)[0].number("sets"), 1)
        // The week's plan keeps the lifts not done.
        XCTAssertEqual(w.first { $0.key == "weekplan:\(Self.T):am" }?.value?.object?.object("details")?.objects("exercises")?.count, 3)
        // Nothing ticked: the session as planned, with the numbers on the cards.
        var p = LogSheet(Self.today(r))
        p.setValue(lift: 1, set: 0, field: "kg", 62.5)
        let all = Self.lifts(p.saveRecords(nowMs: Self.now))
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(all[1].number("weight"), 62.5)
        XCTAssertTrue(all.allSatisfy { $0.bool("repsPrefilled") == true })
    }
    /// A correction never fills in a lift that was not logged.
    func testCorrectionAddsNothing() {
        let k = "training:\(Self.T):1781640000000"
        let r = Self.bag([Self.ex("Back Squat"), Self.ex("Bench Press")], [(k, Self.done(Self.T, #"{"name":"Back Squat","sets":3,"reps":5,"weight":100}"#))])
        for editing in [k, nil] {
            var l = LogSheet(Self.today(r, editing: editing))
            l.setValue(lift: 0, set: 0, field: "reps", 6)
            XCTAssertEqual(Self.lifts(l.saveRecords(nowMs: Self.now)).map { $0.string("name") }, ["Back Squat"])
        }
    }
    /// A session logged as planned, reopened and saved, is still "as planned" (kept out of the scores).
    func testAsPlannedMarksKept() {
        let k = "training:\(Self.T):1781640000000"
        let r = Self.bag([Self.ex("Back Squat"), Self.ex("Bench Press")], [(k, Self.done(Self.T,
            #"{"repsPrefilled":true,"name":"Back Squat","sets":3,"reps":5,"weight":100,"wasReintroSet":true},{"name":"Bench Press","sets":3,"reps":5,"weight":60}"#))])
        var l = LogSheet(Self.today(r))
        let e = Self.lifts(l.saveRecords(nowMs: Self.now))
        XCTAssertEqual(e.map { $0.bool("repsPrefilled") }, [true, nil])
        XCTAssertEqual(e[0].bool("wasReintroSet"), true)
        // Changed, it counts.
        l.setValue(lift: 0, set: 2, field: "reps", 4)
        XCTAssertNil(Self.lifts(l.saveRecords(nowMs: Self.now))[0].bool("repsPrefilled"))
    }
    /// 0, 10 and 10 kg stay on their own sets; so does a set with no reps.
    func testBlankKeepsItsPlace() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Pull-up")])))
        for (i, w) in [nil, 10.0, 10.0].enumerated() { l.lifts[0].sets[i] = .init(reps: 8, weight: w, done: true) }
        var e = Self.lifts(l.saveRecords(nowMs: Self.now))[0]
        XCTAssertEqual(e.numbers("weightPerSet"), [0, 10, 10])
        XCTAssertEqual(e.number("weight"), 10); XCTAssertEqual(e.number("volume"), 160)
        l.lifts[0].sets[0] = .init(reps: nil, weight: 10, done: true)
        e = Self.lifts(l.saveRecords(nowMs: Self.now))[0]
        XCTAssertEqual(e.numbers("repsPerSet"), [0, 8, 8]); XCTAssertEqual(e.number("reps"), 8)
        XCTAssertEqual(e.number("volume"), 160)
        // Read back, nothing is "0 kg".
        var r = Self.bag([Self.ex("Pull-up")])
        l.lifts[0].sets[0] = .init(reps: 8, weight: nil, done: true)
        Self.apply(l.saveRecords(nowMs: Self.now), &r)
        XCTAssertEqual(LogSheet(Self.today(r)).lifts[0].sets.map(\.weight), [nil, 10, 10])
    }

    // MARK: the numbers a lift opens with

    /// The top of the range last time: the heavier weight Train shows, from the bottom of the range.
    func testOpensAtTheSuggestedWeight() {
        let last = #"{"name":"Back Squat","exerciseId":"back_squat","sets":3,"reps":8,"repsPerSet":[8,8,8],"weight":100,"area":"quads_knees"}"#
        let plan = [Self.ex("Back Squat", 3, 5, 8, #","exerciseId":"back_squat","area":"quads_knees""#)]
        let r = Self.bag(plan, [("training:2026-06-15:1", Self.done("2026-06-15", last))])
        let l = LogSheet(Self.today(r)).lifts[0]
        XCTAssertGreaterThan(l.target ?? 0, 100)
        XCTAssertEqual(l.sets, Array(repeating: .init(reps: 5, weight: l.target, done: false), count: 3))
        XCTAssertTrue(l.aim.contains("vs last"), l.aim)
        // Logged as planned, that is what is saved.
        let e = Self.lifts(LogSheet(Self.today(r)).saveRecords(nowMs: Self.now))[0]
        XCTAssertEqual(e.number("weight"), l.target); XCTAssertEqual(e.number("reps"), 5)
        // Under the top of the range: the same weight, a rep more.
        let r2 = Self.bag(plan, [("training:2026-06-15:1", Self.done("2026-06-15", last.replacingOccurrences(of: "8", with: "6")))])
        XCTAssertEqual(LogSheet(Self.today(r2)).lifts[0].sets, Array(repeating: .init(reps: 7, weight: 100, done: false), count: 3))
        // "Next time: 110" reaches the sheet.
        var r3 = r2
        r3.set("nextkg:back squat", Self.j(#"{"kg":110,"date":"2026-06-15"}"#))
        XCTAssertEqual(LogSheet(Self.today(r3)).lifts[0].sets[0], .init(reps: 5, weight: 110, done: false))
    }
    /// Today's Charge is advice: it does not change what is saved, so it can't become next time's base.
    func testChargeNeverMovesTheSavedWeight() {
        let r = Self.bag([Self.ex("Back Squat", 3, 5, 8, #","exerciseId":"back_squat""#)],
                         [("training:2026-06-15:1", Self.done("2026-06-15", #"{"name":"Back Squat","exerciseId":"back_squat","sets":3,"reps":6,"weight":100}"#))])
        for c in [5.0, 50, 95] {
            var t = Self.today(r); t.charge = c
            XCTAssertEqual(Self.lifts(LogSheet(t).saveRecords(nowMs: Self.now))[0].number("weight"), 100)
        }
    }
    /// After three weeks off the lighter comeback weight is used, and the save says so.
    func testComebackSetIsMarked() {
        let r = Self.bag([Self.ex("Back Squat", 3, 5, 8, #","exerciseId":"back_squat","area":"quads_knees""#)],
                         [("training:2026-05-20:1", Self.done("2026-05-20", #"{"name":"Back Squat","exerciseId":"back_squat","sets":3,"reps":6,"weight":100}"#))])
        var l = LogSheet(Self.today(r))
        XCTAssertLessThan(l.lifts[0].sets[0].weight ?? 100, 100)
        l.lifts[0].sets[0].done = true
        XCTAssertEqual(Self.lifts(l.saveRecords(nowMs: Self.now))[0].bool("wasReintroSet"), true)
        l.setValue(lift: 0, set: 0, field: "kg", 100)
        XCTAssertEqual(Self.lifts(l.saveRecords(nowMs: Self.now))[0].bool("wasReintroSet"), false)
    }
    /// "Felt easy" on a light dumbbell lift adds one jump, not a 20 kg bar.
    func testFeltEasyHasNoBarFloor() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Lateral Raise"), Self.ex("Back Squat")])))
        for i in 0..<2 { for s in l.lifts[i].sets.indices { l.lifts[i].sets[s] = .init(reps: 8, weight: i == 0 ? 8 : 15, done: true) }; l.lifts[i].rir = 3 }
        XCTAssertEqual(l.nextKg(lift: 0, today: Self.T)?.kg, 10)
        XCTAssertEqual(l.nextKg(lift: 1, today: Self.T)?.kg, 20)
    }

    // MARK: kinds of lift

    func testThrowsAndJumpsInTheirUnit() {
        let plan = [Self.ex("Box Jump", 3, 1, 5)]
        var r = Self.bag(plan, [("settings:units", Self.j(#"{"w":"lb"}"#))])
        var l = LogSheet(Self.today(r))
        XCTAssertEqual(l.lifts[0].resultUnit, "cm")
        XCTAssertEqual(l.kgWheel(lift: 0).unit, "cm"); XCTAssertEqual(l.kgWheel(lift: 0).step, 1)
        l.setValue(lift: 0, set: 0, field: "kg", 60)
        XCTAssertNil(l.lifts[0].plates(min: 1.25))
        for i in 0..<3 { l.lifts[0].sets[i].done = true }
        Self.apply(l.saveRecords(nowMs: Self.now), &r)
        let k = r.keys(prefix: "training:")[0]
        XCTAssertEqual(r.object(k)?.objects("exercises")?[0].number("result"), 60)
        // Reopened from Train and saved again, the result is still there.
        let again = Self.lifts(LogSheet(Self.today(r)).saveRecords(nowMs: Self.now))[0]
        XCTAssertEqual(again.number("result"), 60); XCTAssertEqual(again.string("resultUnit"), "cm")
        XCTAssertEqual(LogSheet(Self.today(Self.bag([Self.ex("Broad Jump")]))).kgWheel(lift: 0).step, 0.1)
    }
    func testSkillsHoldsAndSides() {
        let skill = #"{"name":"Front Lever","exerciseId":"front_lever","sets":4,"repLow":null,"repHigh":null,"prescription":"4 easy sets, short of failure"}"#
        var l = LogSheet(Self.today(Self.bag([skill, Self.ex("Plank", 3, 20, 40), Self.ex("Walking Lunge"), Self.ex("Lateral Raise")])))
        XCTAssertEqual(l.lifts[0].sets, Array(repeating: .init(reps: nil, weight: nil, done: false), count: 4))
        XCTAssertEqual(l.lifts[0].aim, "4 easy sets, short of failure")
        XCTAssertTrue(l.lifts[1].aim.contains("20\u{2013}40 s"), l.lifts[1].aim)
        XCTAssertTrue(l.lifts[2].aim.contains("each side"), l.lifts[2].aim)
        XCTAssertFalse(l.lifts[3].aim.contains("each side"), l.lifts[3].aim)
        XCTAssertEqual(l.repsWheel(lift: 1).unit, "secs"); XCTAssertEqual(l.repsWheel(lift: 1).max, 180)
        l.lifts[3].sets[0].reps = 60
        XCTAssertEqual(l.repsWheel(lift: 3).max, 60)
        // An added hold opens on its own seconds; a lift with no sets can still gain one.
        XCTAssertEqual(l.newLift("Dead Hang").sets[0].reps, 20)
        l.lifts[3].sets = []
        l.addSet(lift: 3)
        XCTAssertEqual(l.lifts[3].sets.count, 1)
    }
    /// Warm-up sets change nothing said about the lift.
    func testWarmupSetsStayOut() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Back Squat", 3)])))
        l.setValue(lift: 0, set: 0, field: "kg", 100)
        let aim = l.lifts[0].aim
        l.addWarmupSets(lift: 0)
        let ramp = l.lifts[0].sets.filter(\.warm)
        XCTAssertFalse(ramp.isEmpty)
        XCTAssertEqual(l.lifts[0].aim, aim)
        l.setValue(lift: 0, set: 0, field: "kg", 25)
        XCTAssertEqual(l.lifts[0].sets.filter(\.warm).dropFirst().map(\.weight), ramp.dropFirst().map(\.weight))
        for i in l.lifts[0].sets.indices { l.lifts[0].sets[i].done = true }
        XCTAssertEqual(LiftSummary(l, lift: 0)?.sets, "3")
        XCTAssertEqual(l.lifts[0].setWords(0), "Warm-up 1 of \(ramp.count)")
        XCTAssertEqual(l.lifts[0].setWords(ramp.count), "Set 1 of 3")
    }
    func testPlatesOnlyWhenTrue() {
        let l = LogSheet(Self.today(Self.bag([Self.ex("Bicep Curl"), Self.ex("Back Squat")])))
        XCTAssertFalse(l.lifts[0].isBarbell); XCTAssertTrue(l.lifts[1].isBarbell)
        XCTAssertNil(Units.metric.plates(33.75, minPlate: 1.25))
        XCTAssertNil(Units.metric.plates(62.5, minPlate: 2.5))
        XCTAssertNotNil(Units.metric.plates(65, minPlate: 2.5))
    }

    // MARK: the clock

    /// The first set starts it, not an edit; and it reaches the save of a session done in one sitting.
    func testClockStartsAtTheFirstSet() {
        var r = Self.bag([Self.ex("Back Squat")], [("weekplan:\(Self.T):pm", Self.plan([Self.ex("Bench Press")]))])
        var am = LogSheet(Self.today(r))
        am.setValue(lift: 0, set: 0, field: "kg", 90)
        Self.apply(am.draftRecords(nowMs: Self.now, live: r), &r)
        XCTAssertNil(r.object("logging:\(Self.T)"))
        am.lifts[0].sets[0].done = true
        Self.apply(am.draftRecords(nowMs: Self.now, live: r), &r)
        am.lifts[0].sets[1].done = true
        Self.apply(am.draftRecords(nowMs: Self.now + 600_000, live: r), &r)
        XCTAssertEqual(LogSheet.startedAt(r, date: Self.T, slot: "am"), Self.now)
        // The evening has its own.
        XCTAssertNil(LogSheet.startedAt(r, date: Self.T, slot: "pm"))
        var pm = LogSheet(Self.today(r, slot: "pm"))
        pm.lifts[0].sets[0].done = true
        let six = Self.now + 6 * 3_600_000
        Self.apply(pm.draftRecords(nowMs: six, live: r), &r)
        let w = pm.saveRecords(nowMs: six + 40 * 60000, live: r)
        let s = w.first { $0.key.hasPrefix("training:") }?.value?.object
        XCTAssertEqual(s?.number("durationMin"), 40); XCTAssertEqual(s?.number("startedAt"), six)
        Self.apply(w, &r)
        XCTAssertEqual(LogSheet.startedAt(r, date: Self.T, slot: "am"), Self.now)
        // The record as it was before still counts for either.
        XCTAssertEqual(LogSheet.startedAt(RecordBag([(key: "logging:\(Self.T)", value: Self.j(#"{"at":5}"#))]), date: Self.T, slot: "pm"), 5)
    }

    // MARK: left overnight

    func testYesterdaysSetsAreSaved() {
        var r = Self.bag([Self.ex("Back Squat"), Self.ex("Bench Press")])
        var l = LogSheet(Self.today(r))
        l.lifts[0].sets[0].done = true
        Self.apply(l.draftRecords(nowMs: Self.now, live: r), &r)
        l.lifts[0].sets[1].done = true
        Self.apply(l.draftRecords(nowMs: Self.now + 1_800_000, live: r), &r)
        func open(_ date: String, _ hours: Double, _ bag: RecordBag) -> UnfinishedSession.Found? {
            UnfinishedSession.find(day: AppDay(today: date, nowMs: Self.now + hours * 3_600_000, timeZone: TrainMoreTests.day.timeZone), records: bag, content: TrainMoreTests.content)
        }
        XCTAssertNil(open(Self.T, 10, r), "the same day: still under way")
        XCTAssertNil(open("2026-06-18", 3, r), "past midnight, still lifting")
        let f = open("2026-06-18", 20, r)!
        XCTAssertEqual(f.say, "Saved 2 sets from yesterday\u{2019}s session")
        var saved = r
        Self.apply(f.writes, &saved)
        let k = saved.keys(prefix: "training:")
        XCTAssertEqual(k.count, 1)
        let s = saved.object(k[0])!
        XCTAssertEqual(s.string("date"), Self.T); XCTAssertEqual(s.number("durationMin"), 30)
        XCTAssertEqual(s.objects("exercises")?.map { $0.string("name") }, ["Back Squat"])
        XCTAssertNil(open("2026-06-18", 21, saved), "once")
        // Undo: as it was, and not asked again; the draft still opens.
        Self.apply(f.undo, &saved)
        XCTAssertTrue(saved.keys(prefix: "training:").isEmpty)
        XCTAssertNil(open("2026-06-18", 21, saved))
        XCTAssertEqual(LogSheet(Self.today(saved)).doneSets, 2)
        // Nothing ticked: nothing to save.
        var e = Self.bag([Self.ex("Back Squat")]), only = LogSheet(Self.today(e))
        only.setValue(lift: 0, set: 0, field: "kg", 90)
        Self.apply(only.draftRecords(nowMs: Self.now), &e)
        XCTAssertNil(open("2026-06-18", 20, e))
    }

    // MARK: rest, supersets, swaps

    func testRests() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Back Squat", 2), Self.ex("Bench Press", 1)])))
        XCTAssertEqual(l.restSeconds(lift: 0, picked: nil, set: 0) + RestTimer.failureExtra, { var f = l; f.setType(lift: 0, set: 0, "f"); return f.restSeconds(lift: 0, picked: nil, set: 0) }())
        XCTAssertEqual(l.restSeconds(lift: 0, picked: 60, set: 0), 60)
        XCTAssertEqual(LogSheet.smartRestWords(on: true, picked: nil), "Set by the lift")
        XCTAssertEqual(LogSheet.smartRestWords(on: true, picked: 60), "1:00 every set, as you picked")
        _ = l.toggleSuperset(lift: 0)
        l.lifts[0].sets[0].done = true
        XCTAssertFalse(l.restsAfter(lift: 0)); XCTAssertEqual(l.nextAfter(lift: 0)?.lift, 1)
        l.lifts[1].sets[0].done = true
        XCTAssertTrue(l.restsAfter(lift: 0), "its partner is finished")
        XCTAssertEqual(l.nextAfter(lift: 1)?.lift, 0)
        l.lifts[0].sets[1].done = true
        XCTAssertFalse(l.restsAfter(lift: 1), "the session is done")
    }
    func testUndoBringsTheSupersetBack() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Back Squat"), Self.ex("Bench Press"), Self.ex("Leg Curl")])))
        _ = l.toggleSuperset(lift: 0)
        let gone = l.removeLift(1)!
        XCTAssertTrue(l.pairs.isEmpty)
        l.insertLift(gone, at: 1)
        XCTAssertEqual(l.pairs["Back Squat"]?.to, "Bench Press"); XCTAssertEqual(l.pairs["Bench Press"]?.role, "b")
    }
    func testSwapsInThePlan() {
        let content = TrainMoreTests.content, day = AppDay(today: Self.T, nowMs: Self.now, timeZone: TrainMoreTests.day.timeZone)
        let r = Self.bag([Self.ex("Back Squat", 1, 3, 5, #","coachKg":140,"isTest":true,"prescription":"Test: 1 × 5""#)], [
            ("weekplan:\(Self.T):pm", Self.plan([Self.ex("Bench Press")])),
            ("training:\(Self.T):9", Self.j(#"{"date":"2026-06-17","slot":"am","type":"run","timestamp":9,"distanceKm":5}"#))])
        // A run this morning leaves the lifts there to swap; a lift session done takes its own slot only.
        XCTAssertEqual(LiftSwap.upcoming(day: day, records: r).map(\.name), ["Back Squat", "Bench Press"])
        var r2 = r
        r2.set("training:\(Self.T):10", Self.done(Self.T, #"{"name":"Back Squat","sets":1,"reps":5,"weight":100}"#))
        XCTAssertEqual(LiftSwap.upcoming(day: day, records: r2).map(\.name), ["Bench Press"])
        // The new lift does not open at the old one's load.
        let w = LiftSwap.swap(LiftSwap.upcoming(day: day, records: r)[0], to: "Goblet Squat", records: r, content: content)!.writes
        let e = w[0].value!.object!.object("details")!.objects("exercises")![0]
        for f in ["coachKg", "isTest", "prescription"] { XCTAssertNil(e[f], f) }
        XCTAssertEqual(HowTo(name: "Zercher Something Odd", content: content).cueTexts, HowToWords.anyLift.cues)
    }

    /// Undo a swap: the sets ticked on the old lift come back, and its superset.
    func testUndoASwap() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Back Squat"), Self.ex("Bench Press")])))
        l.lifts[0].sets[0].done = true
        _ = l.toggleSuperset(lift: 0)
        let was = l
        let old = l.swapLift(0, to: "Leg Press")!
        XCTAssertEqual(l.doneSets, 0)
        l.unswap(old, at: 0)
        XCTAssertEqual(l.lifts, was.lifts); XCTAssertEqual(l.pairs.mapValues(\.to), was.pairs.mapValues(\.to))
    }
    func testLockScreenLines() {
        var l = LogSheet(Self.today(Self.bag([Self.ex("Back Squat", 2), Self.ex("Bench Press", 1), Self.ex("Plank", 1, 20, 40)])))
        l.setValue(lift: 0, set: 0, field: "kg", 60)
        _ = l.toggleSuperset(lift: 0)
        l.lifts[0].sets[0].done = true
        XCTAssertEqual(l.liveLines(lift: 0, set: 0, next: l.nextAfter(lift: 0)),
                       .init(exercise: "Back Squat", detail: "Set 1 of 2 \u{00B7} 60 kg \u{00D7} 5", next: "Next \u{00B7} Bench Press \u{00B7} 20 kg \u{00D7} 5"))
        XCTAssertEqual(l.liveLines(lift: 2, set: 0, next: nil), .init(exercise: "Plank", detail: "Set 1 of 1 \u{00B7} 20 s", next: "Last set of the session"))
    }
    /// On a day with two sessions each has its own warm-up ticks; the day's log counts both.
    func testWarmupPerSession() {
        var r = TrainTests.records
        r.set("weekplan:\(Self.T):pm", Self.plan([Self.ex("Bench Press")]))
        for k in ["drills:warmup", "prepDone:\(Self.T):warmup"] { r.set(k, nil) }
        let am = LogSheet(Self.today(r)), w = am.warmup!
        Self.apply(LogSheet.toggleDrill(w.drills[0], list: "warmup", stage: w, records: r, today: Self.T, slot: "am"), &r)
        Self.apply([LogSheet.prepWrite(r, list: "warmup", date: Self.T, slot: "am", nowMs: 1)], &r)
        XCTAssertEqual(LogSheet(Self.today(r)).warmup?.doneCount, 1)
        XCTAssertEqual(LogSheet(Self.today(r, slot: "pm")).warmup?.doneCount, 0)
        XCTAssertTrue(LogSheet.prepDone(r, list: "warmup", date: Self.T, slot: "am")); XCTAssertFalse(LogSheet.prepDone(r, list: "warmup", date: Self.T, slot: "pm"))
        Self.apply(LogSheet.toggleDrill(w.drills[1], list: "warmup", stage: w, records: r, today: Self.T, slot: "pm"), &r)
        XCTAssertEqual(r.object("drills:warmup")?.strings("ids")?.count, 2)
        XCTAssertEqual(LogSheet.drillIds(r, list: "warmup", date: Self.T, slot: "am"), [w.drills[0].key])
        Self.apply([LogSheet.prepWrite(r, list: "warmup", date: Self.T, slot: "am", nowMs: 2)], &r)
        XCTAssertNil(r.object("prepDone:\(Self.T):warmup"))
        // One session: as before.
        let one = Self.bag([Self.ex("Back Squat")], [("prepDone:\(Self.T):warmup", Self.j(#"{"done":true,"at":1}"#))])
        XCTAssertTrue(LogSheet.prepDone(one, list: "warmup", date: Self.T, slot: "am"))
    }
    /// An empty box's wheel opens low, not at 100 kg.
    func testWheelOnAnEmptyBox() {
        var w = LogSheet(Self.today(Self.bag([Self.ex("Lateral Raise")]))).kgWheel(lift: 0)
        XCTAssertEqual(w.value(w.start("")), 100)
        w.opens = 0
        XCTAssertEqual(w.start(""), 0); XCTAssertEqual(w.value(w.start("12.5")), 12.5)
    }
}
