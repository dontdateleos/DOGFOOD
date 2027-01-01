import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Build, Track, Settings and the first run on the made-up sample at the frozen moment of the web
   reference shots (2026-06-17 07:30 Brisbane). Expected strings are what the current app shows
   (docs/swift/screens/web/build-*, track-*, settings-*, onboarding-*), or reads off the running
   app's pages behind the rows. */
final class BuildTrackTests: XCTestCase {
    static let content = RecoverFuelTests.content
    static let records = RecoverFuelTests.records
    static let day = TrainTests.day

    func testBuildScreen() {
        let s = BuildScreen(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(s.lastFour, 12)
        XCTAssertEqual(s.insight, "The same as the 4 weeks before.")
        XCTAssertEqual(s.weeks.count, 8)
        XCTAssertFalse(s.isEmpty)
        XCTAssertEqual(s.rows.map(\.title), ["Block", "Program", "Goals", "Body", "Weight"])
        XCTAssertEqual(s.rows.map(\.sub), ["Strength \u{00B7} Week 3 of 5", "4 days \u{00B7} ~60 min \u{00B7} Full body",
                                           "Strength Back squat 120 kg \u{00B7} Running", "1 injury \u{00B7} Deep squat L3",
                                           "Bodyweight and where it is heading"])
    }

    func testBlockAndBody() {
        let b = BlockPage(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(b.heading, "Strength \u{00B7} 5 weeks")
        XCTAssertEqual(b.weeks.map(\.label), ["\u{2713} W1", "\u{2713} W2", "W3", "W4", "W5"])
        XCTAssertEqual(b.weeks.map(\.easy), [false, false, false, false, true])
        XCTAssertEqual(b.focus, "Main lifts heavy at 3\u{2013}6 reps; accessories stay 8\u{2013}12.")
        let body = Body.page(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(body.map(\.level), ["None set", "L3/5"])
    }

    func testProgramAndGoals() {
        let p = ProgramSetup(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(p.days, ["Mon", "Wed", "Fri", "Sat"])
        XCTAssertEqual(p.summary, "4 days \u{00B7} ~60 min")
        XCTAssertEqual(p.splitLabel, "Full body (auto)")
        XCTAssertEqual(p.goalsSummary, "Strength \u{00B7} Running")
        XCTAssertEqual(p.sportSummary, "Tennis \u{00B7} off-season")
        let g = Goals.board(day: Self.day, records: Self.records)
        XCTAssertEqual(g.map(\.roleLabel), ["Main", "Also"])
        XCTAssertEqual(g.map { Goals.short($0.type) }, ["Strength", "Running"])
        XCTAssertEqual(g.map(\.lane), ["Back squat 120 kg", ""])
        // Saving writes the same list back, keeping the skill goals.
        let r = Goals.record(g, day: Self.day, records: Self.records)
        XCTAssertEqual(r.key, "goals:2026-06-17")
        XCTAssertEqual(r.value.object?.objects("skillGoals")?.count, 1)
        // The roles, as the old app's goal editor sets them.
        var e = Goals.setRole(g, g[1].id, "main")
        XCTAssertEqual(Goals.sorted(e).map(\.roleLabel), ["Main", "Also"])
        XCTAssertEqual(Goals.sorted(e).map { Goals.short($0.type) }, ["Running", "Strength"])
        e = Goals.setRole(e, g[1].id, "maintenance")
        XCTAssertEqual(Goals.sorted(e).map(\.roleLabel), ["Main", "Keeping"])   // a main again: the strength one
        e = Goals.adding(e)
        XCTAssertEqual(Goals.sorted(e).map(\.roleLabel), ["Main", "Also", "Keeping"])
        XCTAssertEqual(Goals.adding(e).count, 3)
        let kept = Goals.record(e, day: Self.day, records: Self.records).value.object?.objects("list") ?? []
        XCTAssertEqual(kept.map { $0.bool("isMaintenance") }, [false, false, true])
        XCTAssertEqual(Goals.removing([g[0]], g[0].id).count, 1)
        XCTAssertEqual(Goals.fields("running"), ["distance", "time", "date"])
        XCTAssertEqual(Goals.minutes("1:45:30"), 105.5)
        XCTAssertEqual(Goals.minutes("25:20"), 25.333)
        XCTAssertEqual(Goals.minutes("50"), 50)
        XCTAssertNil(Goals.minutes("1:x"))
        XCTAssertNil(Goals.minutes(""))
    }

    /// Generate on a week with nothing planned places sessions on the chosen days, and the
    /// writes are only weekplan, weekmeta and setup records.
    func testGenerate() {
        var recs = Self.records
        for k in recs.keys(prefix: "weekplan:") { recs.set(k, nil) }
        var p = ProgramSetup(day: Self.day, records: recs, content: Self.content)
        p.weeks = 1
        let g = p.generate(day: Self.day, records: recs, content: Self.content)
        XCTAssertFalse(g.failed, g.message)
        XCTAssertEqual(g.message, "1 week planned")
        XCTAssertTrue(g.writes.contains { $0.key.hasPrefix("weekplan:2026-06-") })
        for w in g.writes { XCTAssertTrue(["weekplan:", "weekmeta:", "settings:", "planned_session:"].contains { w.key.hasPrefix($0) }, w.key) }
        var after = recs
        for w in g.writes { after.set(w.key, w.value) }
        let week = PlannedWeek(day: Self.day, records: after)
        XCTAssertEqual(week.days.map(\.name), ProgramSetup.weekdays)
        XCTAssertFalse(week.days[2].sessions.isEmpty)   // Wednesday, today
    }

    func testTrackTrends() {
        let t = TrackScreen(day: Self.day, records: Self.records, content: Self.content)
        let h = t.hero(.charge)
        XCTAssertEqual(h.kicker, "Charge \u{00B7} 28-day average")
        XCTAssertEqual(h.figure, "47 / 100")
        XCTAssertEqual(h.caption, "Your average over the last 28 days.")
        XCTAssertEqual(t.hero(.weight).kicker, "Weight \u{00B7} latest")
        XCTAssertEqual(h.label, "Charge \u{00B7} last 28 days")
        XCTAssertEqual(h.dots, 6); XCTAssertEqual(h.dot, 0)
        XCTAssertEqual(h.bars.last, 12)
        XCTAssertEqual([h.from, h.to], ["4 weeks ago", "Today"])
        // The rows read as the big figure does, against last month: 28 days of sample is not yet enough to say.
        let rows = t.rows
        XCTAssertEqual(rows.map(\.title), ["Charge", "Resting heart rate", "Sleep", "Sleep debt \u{00B7} 14 days", "Weight", "Body fat"])
        XCTAssertEqual(rows.map(\.value), ["47", "52", "7 h 33", "4 h 24", "65.6", "23.8"])
        XCTAssertEqual(rows.map { $0.delta?.text }, [nil, nil, nil, nil, "\u{2212}0.4 kg", nil])
        XCTAssertEqual(rows.map { $0.delta?.good }, [nil, nil, nil, nil, false, nil])
        XCTAssertEqual(t.performance.map(\.title), ["Strength score", "VO2 max", "Running", "Cardio", "Deep Squat"])
        // The score was 91 against a man's figures; the sample is a woman's.
        // Cardio was 82 on the web: Tuesday's 31.5 min run, which only the watch saw, now counts (twice, as runs do).
        XCTAssertEqual(t.performance.map(\.value), ["123", "44.6", "33.7", "119", "L3 / 5"])
        XCTAssertEqual(t.performance[2].delta?.text, "+6.6 km")
        let c = TrackScreen.goalChecks(day: Self.day, records: Self.records)
        XCTAssertEqual(c.map(\.id), ["goal:squat 120:120"])
        XCTAssertEqual(c.map(\.done), [true])
        // Seen reached the first time: noted, not celebrated; reached after being seen open: celebrated.
        XCTAssertEqual(Celebration.goalStep(prev: nil, done: true).celebrate, false)
        XCTAssertEqual(Celebration.goalStep(prev: "open", done: true).celebrate, true)
    }

    func testSettings() {
        let s = SettingsScreen(records: Self.records)
        XCTAssertEqual(SettingsScreen.main.map(\.title), ["You", "Phone and watch", "Look", "Your data", "Account"])
        XCTAssertEqual(SettingsScreen.title("backup"), "Your data")
        // Every page the old list had keeps its id, so a link to it still lands.
        XCTAssertEqual(SettingsScreen.main.map(\.id), ["bodymetrics", "devices", "display", "backup", "about"])
        XCTAssertEqual(s.rows("devices").map(\.id), ["health", "notifications", "coach", "cycle"])
        XCTAssertEqual(s.rows("devices").map(\.sub), ["Connected", "Session reminders, low Charge, bedtime", CoachKey.mainSub, "One normal \u{00B7} can follow your cycle"])
        XCTAssertEqual(s.rows("display").map(\.id), ["sections"])
        XCTAssertEqual(s.rows("about").map(\.id), ["datagoes", "legal"])
        XCTAssertEqual(SettingsScreen.accountRow(email: nil, dropped: false).title, "Sign in")
        XCTAssertEqual(SettingsScreen.accountRow(email: nil, dropped: true).sub, "Signed out \u{00B7} sign in to keep backing up")
        XCTAssertEqual(SettingsScreen.accountRow(email: "sam@example.com", dropped: false).sub, "Signed in as sam@example.com")
        XCTAssertTrue(s.workoutReminders); XCTAssertFalse(s.smartRest)
        XCTAssertEqual(s.counts, "28 mornings \u{00B7} 24 sessions \u{00B7} 2 injuries")
        XCTAssertEqual(SettingsScreen.lastExport(Self.day.nowMs - 1000, nowMs: Self.day.nowMs), "last export today")
    }

    func testOnboarding() {
        XCTAssertTrue(Onboarding.isSetUp(Self.records))
        XCTAssertFalse(Onboarding.isSetUp(RecordBag()))
        var o = Onboarding()
        XCTAssertEqual(o.progress, "Step 1 of 5 \u{00B7} your goal")
        o.pick("strength", today: Self.day.today)
        XCTAssertEqual(o.progress, "Step 2 of 5 \u{00B7} muscle focus")
        o.pick("none", today: Self.day.today)
        XCTAssertEqual(o.step, .often)
        o.pick("3", today: Self.day.today)
        XCTAssertEqual(o.days, ["Wed", "Fri", "Sun"])   // spread from Wednesday, a day apart
        XCTAssertEqual(o.daysSaid, "Wed \u{00B7} Fri \u{00B7} Sun")
        o.next()
        o.pick("45", today: Self.day.today)
        XCTAssertEqual(o.step, .place)
        o.pick("gym", today: Self.day.today)
        XCTAssertEqual(o.step, .done)
        XCTAssertEqual(o.progress, "Last step \u{00B7} build your week")
        let b = o.build(day: Self.day, records: RecordBag(), content: Self.content)
        XCTAssertFalse(b.failed, b.message)
        XCTAssertTrue(b.writes.contains { $0.key == "settings:trainingSetup" })
        XCTAssertTrue(b.writes.contains { $0.key.hasPrefix("weekplan:") })
        var after = RecordBag()
        for w in b.writes { after.set(w.key, w.value) }
        XCTAssertTrue(Onboarding.isSetUp(after))
        var r = Onboarding(); r.pick("running", today: Self.day.today)
        XCTAssertEqual(r.step, .runfar)
        // Without a gym: every lift is one you can do with what you have. Just stay fit skips the muscles.
        for place in ["none", "bar"] {
            var h = Onboarding(); h.pick("general_fitness", today: Self.day.today)
            XCTAssertEqual(h.step, .often)
            h.pick("3", today: Self.day.today); h.next(); h.pick("60", today: Self.day.today); h.pick(place, today: Self.day.today)
            h.body = "female"
            let b = h.build(day: Self.day, records: RecordBag(), content: Self.content)
            XCTAssertFalse(b.failed, b.message)
            var bag = RecordBag(); for w in b.writes { bag.set(w.key, w.value) }
            XCTAssertEqual(FrontPage.body(bag), "female")
            XCTAssertEqual(bag.object("goals:\(Self.day.today)")?.objects("list")?.first?.string("type"), "general_fitness")
            let at = NoGym.at(Self.day.today, records: bag)
            XCTAssertTrue(at.home); XCTAssertEqual(at.bar, place == "bar")
            let lifts = bag.keys(prefix: "weekplan:").flatMap { bag.object($0)?.object("details")?.objects("exercises") ?? [] }.compactMap { $0.string("name") }
            XCTAssertFalse(lifts.isEmpty, "no lift day for \(place)")
            XCTAssertFalse(lifts.contains { $0.contains("Barbell") || $0.contains("Machine") || $0.contains("Cable") }, "\(place): \(lifts)")
            if place == "none" { XCTAssertFalse(lifts.contains { $0.contains("Pull-Up") || $0.contains("Chin-Up") }, "\(lifts)") }
            print("ZZ", place, lifts)
        }
        XCTAssertEqual(r.progress, "Step 2 of 5 \u{00B7} your running")
    }
}

/* Track › History and Muscles on the sample: the numbers the current app shows there
   (docs/swift/screens/web/history-*, muscles-*). */
final class TrackMoreTests: XCTestCase {
    // These compare with what the old app recorded, so they run on its warm-up and cool-down times.
    override func setUp() { TimeEstimate.webTimes = true }
    override func tearDown() { TimeEstimate.webTimes = false }

    func testHistory() {
        let h = TrackHistory(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(h.bars.map(\.height), [5, 5, 5, 100, 100, 100, 100, 100, 100, 100, 67, 33])
        XCTAssertEqual(h.bars.map(\.empty), [true, true, true] + Array(repeating: false, count: 9))
        XCTAssertEqual(h.bars.last?.current, true)
        XCTAssertEqual(h.workouts, 24)
        XCTAssertEqual(h.totalTime, "~14 h")
        XCTAssertEqual(h.prs.count, 18)
        XCTAssertEqual(h.recent.map(\.name), ["Lower", "Intervals", "Mobility"])
        XCTAssertEqual(h.recent.map(\.sub), ["Mon 15 Jun \u{00B7} 52 min \u{00B7} 7 sets", "Sun 14 Jun \u{00B7} 41 min \u{00B7} 7.2 km", "Sat 13 Jun"])
    }

    func testMuscles() {
        // The sample's last seven days are mostly an easy week: nothing is low then.
        XCTAssertTrue(MusclesScreen(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content).rows.allSatisfy { $0.word == "sets" })
        var normal = RecoverFuelTests.records
        for k in normal.keys(prefix: "weekmeta:") { normal.set(k, nil) }
        let m = MusclesScreen(day: RecoverFuelTests.day, records: normal, content: RecoverFuelTests.content)
        // A squat's sets reach glutes and adductors (half) and lower back and core (a quarter): MuscleCredit.
        XCTAssertEqual(m.rows.map(\.name), ["Chest", "Upper back", "Shoulders", "Side delts", "Triceps", "Forearms/Grip", "Core", "Lower back", "Quads/Knees", "Hamstrings", "Glutes", "Hips", "Adductors", "Ankles"])
        XCTAssertEqual(m.rows.map(\.sets), ["0", "1.5", "0", "0", "0", "3", "2.5", "1", "4", "0", "2", "0", "2", "0"])
        // Hips and ankles have no range to be low against.
        XCTAssertEqual(m.rows.map(\.word), Array(repeating: "sets \u{00B7} low", count: 11) + ["sets", "sets \u{00B7} low", "sets"])
        XCTAssertEqual(m.rows.map(\.stretched), [nil, nil, nil, nil, nil, nil, nil, nil, "1.5 min stretched", nil, nil, "6.5 min stretched", nil, "1.5 min stretched"])
        XCTAssertEqual(m.idle.count, 4)
        XCTAssertEqual(m.rows[0].band!.lowerBound, 0.463, accuracy: 0.0005)
        XCTAssertEqual(m.rows[0].band!.upperBound, 0.741, accuracy: 0.0005)
        XCTAssertEqual(m.rows[1].mark, 0.063, accuracy: 0.0005)
        XCTAssertEqual(m.rows[8].mark, 0.195, accuracy: 0.0005)
    }
}

final class BodyGuideTests: XCTestCase {
    func testList() {
        let g = BodyGuide(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(g.rotationWeeks, 2)
        let a = g.areas
        XCTAssertEqual(a.first?.sub, "8 exercises \u{00B7} 2 sub-groups \u{00B7} now: mid and lower chest")
        XCTAssertEqual(a[1].name, "Upper back")
        XCTAssertEqual(a[1].sub, "12 exercises \u{00B7} 5 sub-groups \u{00B7} now: rhomboids")
        XCTAssertEqual(a[2].sub, "9 exercises \u{00B7} 2 sub-groups \u{00B7} now: front delts")
        XCTAssertEqual(a[3].sub, "4 exercises")
        XCTAssertEqual(a[5].sub, "7 exercises \u{00B7} 2 sub-groups \u{00B7} now: biceps brachii")
        XCTAssertEqual(a[7].sub, "8 exercises \u{00B7} 5 sub-groups \u{00B7} now: supinators")
        let p = g.page("chest")
        XCTAssertEqual(p.subtitle, "In your plan right now: mid and lower chest")
        XCTAssertEqual(p.groups.map(\.title), ["This block \u{00B7} Strength", "Size", "Power", "Endurance", "Joint health"])
        XCTAssertEqual(p.groups[1].exercises.map(\.name), ["Flat dumbbell press", "Incline press", "Low-incline press"])
        XCTAssertEqual(p.groups[0].exercises[0].rx, "6\u{2013}12 sets a week \u{00B7} 3\u{2013}6 reps \u{00B7} 1\u{2013}3 reps left \u{00B7} 180\u{2013}300 s rest")
        XCTAssertEqual(p.groups[1].exercises[2].note, "Clavicular emphasis; comparative optimum uncertain. At home: feet-elevated push-up.")
        XCTAssertTrue(g.search("bench").contains(BodyGuide.Hit(name: "Barbell bench press", area: "chest", areaName: "Chest")))
        XCTAssertEqual(BodyGuide.setRotation(9).value, .number(4))
        XCTAssertEqual(p.groups.map { $0.exercises[0].grade }, ["Meta-analysis \u{00B7} Moderate", "Meta-analysis \u{00B7} Limited", "Consensus \u{00B7} Limited", "RCT \u{00B7} Limited", "Limited"])
    }
}

final class TrainWeekTests: XCTestCase {
    func testWeek() {
        let w = TrainWeek(day: RecoverFuelTests.day, records: RecoverFuelTests.records, content: RecoverFuelTests.content)
        XCTAssertEqual(w.sets, 7)
        XCTAssertEqual(w.insight, "Up 7 sets on last week so far. 1 of 4 sessions this week.")
        // One logged outside the plan and three planned: the week holds four (its list shows them all).
        XCTAssertEqual(w.statsLine, "1 of 4 sessions \u{00B7} 52 min \u{00B7} 7 sets")
        XCTAssertEqual(w.doneLine, "1 of 4 sessions done this week.")
        XCTAssertEqual(w.days.map(\.state), [.rest, .rest, .now, .rest, .plan, .plan, .rest])
        XCTAssertEqual(w.days.map(\.kinds), [[], [], ["strength"], [], ["run"], ["strength"], []])
        XCTAssertEqual(w.bars.count, 14)
        XCTAssertEqual(w.bars.filter { $0 > 0 }.count, 3)
    }
}
