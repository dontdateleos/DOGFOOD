import XCTest
import Engine
import StoreCore
@testable import AppCore

/* Plan's second group of features (docs/swift/FEATURES-2.md, Plan): a length for each day, a locked
   day, a replan seen before it is taken, the safe long run, the race countdown and the question
   after a race. Made-up records only. */
final class PlanGroupTests: XCTestCase {
    static let content = RecoverFuelTests.content
    // Wednesday.
    static let day = PlanTabTests.day
    static func bag(_ m: [String: String]) -> RecordBag { PlanTabTests.bag(m) }
    static func apply(_ w: [RecordWrite], _ b: inout RecordBag) { PlanTabTests.apply(w, &b) }
    static func plan(_ b: RecordBag) -> [String: JSONValue] { PlanTabTests.plan(b) }
    static let squat = #"{"type":"hypertrophy","role":"main"}"#
    static func minutes(_ b: RecordBag, _ key: String, len: Double) -> Double? {
        guard let v = b[key], let blk = RecordBag.decode(v, as: Block.self) else { return nil }
        return TimeEstimate.estimate(blk, sessionLength: len, library: content.library)
    }

    /// A runner with a half marathon ahead: eight weeks of three runs a week, the long one growing
    /// from 9 to 12.5 km, the last long run on the Sunday before `today`.
    static func runner(race: String, today: AppDay = day, goalTime: Double = 110) -> RecordBag {
        var b = bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[{\"type\":\"running\",\"role\":\"main\",\"targetDistance\":21.1,\"targetTime\":\(JS.str(goalTime)),\"targetDate\":\"\(race)\"}],\"skillGoals\":[]}",
                     "settings:trainingSetup": #"{"availableDays":["Tue","Thu","Sat","Sun"],"sessionLength":"60"}"#])
        let sunday = Day.shift(Day.weekStart(today.today), -1)
        for w in 0..<8 {
            let long = 12.5 - Double(w) * 0.5, sun = Day.shift(sunday, -7 * w)
            for (i, r) in [(0, long, "long", 6.0), (-4, 6.0, "easy", 6.1), (-2, 5.0, "tempo", 5.2)].enumerated() {
                let d = Day.shift(sun, r.0)
                b.set("training:\(d):\(i)", try! JSONParser.parse("{\"date\":\"\(d)\",\"type\":\"run\",\"runType\":\"\(r.2)\",\"distanceKm\":\(JS.str(r.1)),\"durationMin\":\(JS.str(r.1 * r.3))}"))
            }
        }
        return b
    }

    // MARK: O. A length for each day

    func testLengthsOffPlanTheWeekAsBefore() {
        let plain = PlanTabTests.planned(goal: Self.squat)
        // Switched off, with choices left from before: nothing reads them.
        let off = PlanTabTests.planned(goal: Self.squat, setup: #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60","perDayLength":false,"dayLengths":{"Mon":"30","Wed":"30","Fri":"90","Sun":"90"}}"#)
        XCTAssertEqual(Self.plan(plain), Self.plan(off))
        // Switched on with every day at the one length: the same plan again.
        let same = PlanTabTests.planned(goal: Self.squat, setup: #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60","perDayLength":true,"dayLengths":{"Mon":"60","Wed":"60","Fri":"60","Sun":"60"}}"#)
        XCTAssertEqual(Self.plan(plain), Self.plan(same))
        // The setup as the page opens it: off, and saving it writes neither field.
        let s = ProgramSetup(day: Self.day, records: plain, content: Self.content)
        XCTAssertFalse(s.perDay)
        XCTAssertNil(s.setupRecord(plain).object?["perDayLength"]); XCTAssertNil(s.setupRecord(plain).object?["dayLengths"])
        XCTAssertEqual(s.summary, "4 days \u{00B7} ~60 min")
    }

    // MARK: P. Some days at home, and a sport

    /// The gym equipment a planned day's lifts cannot do without (a lift that can be done with
    /// bodyweight or a band does not count), for one weekday of the two weeks planned.
    static func gymKit(_ b: RecordBag, weekday: Int) -> [String] {
        b.keys(prefix: "weekplan:").filter { Day.weekdayMon0(String($0.split(separator: ":")[1])) == weekday }
            .compactMap { b.object($0) }.filter { $0.string("type") == "strength" }
            .flatMap { $0.object("details")?.objects("exercises") ?? [] }.compactMap { $0.string("name") }
            .compactMap { content.about($0)?.equipment }.filter { !$0.contains("bodyweight") && !$0.contains("band") }
            .flatMap { $0 }.filter { ["barbell", "dumbbell", "machine", "cable", "kettlebell"].contains($0) }
    }

    func testADayAtHomeIsPlannedWithNoEquipment() {
        let plain = PlanTabTests.planned(goal: Self.squat)
        // No day marked: the plan as it was, and nothing new written.
        let none = PlanTabTests.planned(goal: Self.squat, setup: #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60","homeDays":[]}"#)
        XCTAssertEqual(Self.plan(plain), Self.plan(none))
        XCTAssertNil(ProgramSetup(day: Self.day, records: plain, content: Self.content).setupRecord(plain).object?["homeDays"])
        XCTAssertFalse(Self.gymKit(plain, weekday: 4).isEmpty)
        // Friday at home: Friday's lifts need nothing, Monday's still use the gym.
        let home = PlanTabTests.planned(goal: Self.squat, setup: #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60","homeDays":["Fri"]}"#)
        XCTAssertEqual(Self.gymKit(home, weekday: 4), [])
        XCTAssertFalse(Self.gymKit(home, weekday: 0).isEmpty)
        XCTAssertFalse(home.keys(prefix: "weekplan:").filter { Day.weekdayMon0(String($0.split(separator: ":")[1])) == 4 }.isEmpty)
        var s = ProgramSetup(day: Self.day, records: home, content: Self.content)
        XCTAssertEqual(s.summary, "4 days \u{00B7} ~60 min \u{00B7} 1 at home")
        s.homeDays = ["Fri", "Tue"]   // a day you do not train does not count
        XCTAssertEqual(s.homeCount, 1)
    }

    /// The lifting days of the week after this one, in date order, each as its session's tag.
    static func tags(_ b: RecordBag) -> [String] {
        b.keys(prefix: "weekplan:2026-06-2").sorted().compactMap { b.object($0) }.filter { $0.string("type") == "strength" }
            .compactMap { $0.object("details")?.string("workoutTag") }
    }

    func testThreeDaysWithTwoTogetherAreUpperLowerAndFull() {
        func plan(_ days: String, split: String? = nil) -> RecordBag {
            PlanTabTests.planned(goal: Self.squat, setup: "{\"availableDays\":\(days),\"sessionLength\":\"60\"\(split.map { ",\"split\":\"\($0)\"" } ?? "")}")
        }
        // Spread out: three full-body days, as before.
        XCTAssertEqual(Self.tags(plan(#"["Mon","Wed","Fri"]"#)), ["full_body", "full_body", "full_body"])
        // Two together: upper then lower on those, everything on the day alone.
        XCTAssertEqual(Self.tags(plan(#"["Mon","Tue","Fri"]"#)), ["upper", "lower", "full_body"])
        XCTAssertEqual(Self.tags(plan(#"["Mon","Thu","Fri"]"#)), ["full_body", "upper", "lower"])
        XCTAssertEqual(Self.tags(plan(#"["Tue","Wed","Thu"]"#)), ["upper", "lower", "full_body"])
        // Chosen by hand it holds on spread days too, and full body by hand stays full body.
        XCTAssertEqual(Self.tags(plan(#"["Mon","Wed","Fri"]"#, split: "upper_lower_full")), ["upper", "lower", "full_body"])
        XCTAssertEqual(Self.tags(plan(#"["Mon","Tue","Fri"]"#, split: "full_body")), ["full_body", "full_body", "full_body"])
        // Program names it, as the automatic choice and in the list.
        let b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Tue","Fri"],"sessionLength":"60"}"#])
        XCTAssertEqual(ProgramSetup(day: Self.day, records: b, content: Self.content).splitLabel, "Upper / lower / full (auto)")
        XCTAssertTrue(ProgramSetup.splits.contains { $0.value == "upper_lower_full" })
    }

    func testEveryWarmUpMoveSaysHowToDoIt() {
        let lib = Self.content.planLibraries["WARMUP_LIBRARY"]
        var n = 0
        for area in lib.keys { for name in lib[area].strs { n += 1; XCTAssertNotNil(DrillWords.how(name, content: Self.content), name) } }
        XCTAssertGreaterThan(n, 100)
        // The longest name wins, a cool-down stretch takes the stretch library's cue, and a made-up move says nothing.
        XCTAssertTrue(DrillWords.how("Band pull-aparts, overhead variation x12", content: Self.content)?.contains("overhead") == true)
        XCTAssertEqual(DrillWords.how("90/90 lift-offs", content: Self.content), "Seated 90/90, lift the front shin off the floor.")
        XCTAssertNil(DrillWords.how("Moon walk", content: Self.content))
        for w in DrillWords.words.values { XCTAssertFalse(w.contains("\u{2014}")); XCTAssertTrue(w.hasSuffix(".")) }
    }

    /// Touch (added 2026-12-26): a training day and a game day are planned as its own sessions.
    func testTouchIsASportWithItsOwnDays() {
        var b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#])
        var sp = SportSetup(day: Self.day, records: b, content: Self.content)
        sp.pick("touch", records: b); sp.inSeason = true
        sp.tap("Tue", "train"); sp.tap("Sat", "play")
        XCTAssertEqual(sp.summary, "Touch \u{00B7} train Tue \u{00B7} play Sat")
        PlanTabTests.apply(sp.saveWrites(b), &b)
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content); s.weeks = 2
        PlanTabTests.apply(s.generate(day: Self.day, records: b, content: Self.content).writes, &b)
        func on(_ weekday: Int) -> [String] {
            b.keys(prefix: "weekplan:").filter { Day.weekdayMon0(String($0.split(separator: ":")[1])) == weekday }
                .compactMap { k in b.object(k)?.object("details").flatMap { d in d.string("sport").map { _ in d.string("title") ?? "" } } }
        }
        XCTAssertEqual(Set(on(1)), ["Touch training"]); XCTAssertEqual(Set(on(5)), ["Touch game"])
    }

    /// Lifts a week and Runs a week on Plan the week: the planner's own counts until one is
    /// stepped, then that count is planned, with runs even when no goal is for running.
    /// A coach's "generate": read and checked when it arrives, run by the app's own planner on Accept.
    func testACoachCanAskTheAppToBuildThePlan() throws {
        var b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Tue","Thu","Sat"],"sessionLength":"60"}"#])
        func change(_ payload: String) throws -> CoachChange.Change {
            CoachChange.build(try JSONParser.parse("{\"id\":\"g1\",\"type\":\"generate\",\"payload\":\(payload)}").object!, records: b, today: Self.day.today, nowMs: Self.day.nowMs, content: Self.content)
        }
        let c = try change(#"{"weeks":4,"lifts_per_week":2,"runs_per_week":1,"split":"upper_lower"}"#)
        XCTAssertNil(c.bad); XCTAssertTrue(c.writes.isEmpty); XCTAssertEqual(c.title, "Your plan")
        XCTAssertEqual(c.generate, CoachChange.Generate(weeks: 4, action: "build", split: "upper_lower", lifts: 2, runs: 1))
        XCTAssertEqual(c.lines, ["The app builds 4 weeks from your goals and setup", "Empty days are filled. If every day is planned already, they are planned again", "Lifts a week: 2", "Runs a week: 1", "Split: Upper / Lower"])
        XCTAssertEqual(try change("{}").generate, CoachChange.Generate())
        // Bodyweight only: every lift it builds needs no equipment, and the setup keeps the choice.
        let bw = try change(#"{"action":"rebuild","bodyweight":true,"mobility":true}"#)
        XCTAssertNil(bw.bad); XCTAssertTrue(bw.lines.contains("Bodyweight only: no gym equipment")); XCTAssertTrue(bw.lines.contains("With mobility sessions"))
        XCTAssertEqual(try change(#"{"bodyweight":"yes"}"#).bad, "bodyweight must be true or false")
        do {
            var h = b
            let first = CoachChange.run(CoachChange.Generate(weeks: 1, bodyweight: true), day: Self.day, records: h, content: Self.content)
            XCTAssertFalse(first.failed, first.message)
            PlanTabTests.apply(first.writes, &h)
            XCTAssertEqual(h.object("settings:trainingSetup")?.bool("bodyweightAll"), true)
            let lifts = h.keys(prefix: "weekplan:").compactMap { h.object($0) }.filter { $0.string("type") == "strength" }
                .flatMap { $0.object("details")?.objects("exercises") ?? [] }.compactMap { $0.string("exerciseId") }
            XCTAssertFalse(lifts.isEmpty)
            let gym = lifts.filter { id in (Self.content.library[id]?.equipment ?? []).contains { ["barbell", "dumbbell", "cable", "machine", "kettlebell", "smith"].contains($0) } && !(Self.content.library[id]?.equipment ?? []).contains("bodyweight") }
            XCTAssertTrue(gym.isEmpty, "\(gym)")
        }
        XCTAssertEqual(try change(#"{"weeks":3}"#).bad, "weeks is 1, 4 or 8")
        XCTAssertEqual(try change(#"{"action":"wipe"}"#).bad, "action is build, rebuild or clear")
        XCTAssertEqual(try change(#"{"from":"2026-06-23"}"#).bad, "from and to go with action clear")
        XCTAssertEqual(try change(#"{"lifts_per_week":2.5}"#).bad, "lifts_per_week is a whole number from 0 to 7")
        XCTAssertEqual(try change(#"{"wipe":true}"#).bad, "\"wipe\" can not be set this way")
        XCTAssertNotNil(try change(#"{"split":"bro"}"#).bad)
        // Accepted: the weeks are built with the counts asked for, and the setup keeps them.
        let r = CoachChange.run(c.generate!, day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(r.failed, r.message)
        PlanTabTests.apply(r.writes, &b)
        let week = b.keys(prefix: "weekplan:2026-06-2").filter { $0 >= "weekplan:2026-06-22" && $0 < "weekplan:2026-06-29" }.compactMap { b.object($0)?.string("type") }
        XCTAssertEqual(week.filter { $0 == "run" }.count, 1, "\(week)"); XCTAssertEqual(week.filter { $0 == "strength" }.count, 2, "\(week)")
        XCTAssertEqual(b.object("goals:2026-06-01")?.objects("list")?.count, 1)
        // Asked again with everything planned: nothing to add, said plainly; with replace, the days ahead are planned again.
        let full = CoachChange.run(c.generate!, day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(full.failed, full.message); XCTAssertEqual(full.message, "Your days were already planned, so they were planned again")
        XCTAssertFalse(full.writes.isEmpty)
        let again = try change(#"{"action":"rebuild"}"#)
        XCTAssertEqual(again.lines.first, "The app plans the days ahead again, from your goals and setup")
        XCTAssertFalse(CoachChange.run(again.generate!, day: Self.day, records: b, content: Self.content).failed)
        // Clear: one day, then everything ahead; then there is nothing left to clear.
        func planned() -> [String] { b.keys(prefix: "weekplan:").filter { b[$0] != nil && $0 >= "weekplan:" + Self.day.today }.sorted() }
        let all = planned(), pick = String(all.last!.split(separator: ":")[1])
        let one = try change("{\"action\":\"clear\",\"from\":\"\(pick)\",\"to\":\"\(pick)\"}")
        XCTAssertNil(one.bad); XCTAssertTrue(one.lines[0].hasPrefix("Planned sessions on "), one.lines[0])
        let r1 = CoachChange.run(one.generate!, day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(r1.failed); XCTAssertTrue(r1.writes.allSatisfy { $0.value == nil && $0.key.contains(pick) })
        PlanTabTests.apply(r1.writes, &b)
        XCTAssertEqual(planned(), all.filter { !$0.contains(pick) })
        XCTAssertTrue(CoachChange.run(one.generate!, day: Self.day, records: b, content: Self.content).failed)
        let rest = try change(#"{"action":"clear"}"#)
        XCTAssertEqual(rest.lines.first, "Planned sessions from today on are taken off")
        PlanTabTests.apply(CoachChange.run(rest.generate!, day: Self.day, records: b, content: Self.content).writes, &b)
        XCTAssertEqual(planned(), [])
        XCTAssertEqual(CoachChange.run(rest.generate!, day: Self.day, records: b, content: Self.content).message, "Nothing to clear")
    }

    func testLiftsAndRunsAWeekAreSetByCount() {
        var b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Tue","Thu","Sat"],"sessionLength":"60"}"#])
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content); s.weeks = 2
        XCTAssertEqual([s.planLifts, s.planRuns], [3, 0]); XCTAssertNil(s.runs)
        XCTAssertEqual(s.whenTitle, "Mon, Tue, Thu, Sat"); XCTAssertEqual(s.whenSub, "About 60 min")
        XCTAssertEqual(s.whatTitle, "3 lifts"); XCTAssertEqual(s.whatSub, "Muscle \u{00B7} 3 to start, add more here \u{00B7} mobility on top")
        s.step(runs: 1)
        PlanTabTests.apply(s.saveWrites(day: Self.day, records: b, content: Self.content), &b)
        XCTAssertEqual(b.object("settings:trainingSetup")?.number("runsPerWeek"), 1)
        s.refresh(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual([s.planLifts, s.planRuns], [2, 1]); XCTAssertEqual(s.whatTitle, "2 lifts and 1 run")
        XCTAssertEqual(s.goalsSummary, "Muscle")   // the goal list is as it was saved
        PlanTabTests.apply(s.generate(day: Self.day, records: b, content: Self.content).writes, &b)
        let week = b.keys(prefix: "weekplan:2026-06-2").filter { $0 >= "weekplan:2026-06-22" && $0 < "weekplan:2026-06-29" }.compactMap { b.object($0)?.string("type") }
        XCTAssertEqual(week.filter { $0 == "run" }.count, 1, "\(week)"); XCTAssertEqual(week.filter { $0 == "strength" }.count, 2, "\(week)")
        XCTAssertEqual(b.object("goals:2026-06-01")?.objects("list")?.count, 1)
        // Both by hand, and back to the planner's own.
        s.step(lifts: -1); s.step(runs: 1)
        PlanTabTests.apply(s.saveWrites(day: Self.day, records: b, content: Self.content), &b); s.refresh(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual([s.planLifts, s.planRuns], [1, 2])
        s.lifts = nil; s.runs = nil
        PlanTabTests.apply(s.saveWrites(day: Self.day, records: b, content: Self.content), &b); s.refresh(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual([s.planLifts, s.planRuns], [3, 0]); XCTAssertNil(b.object("settings:trainingSetup")?["runsPerWeek"])
    }

    /// A planned week's sets by muscle, as the Muscles page will count them once logged.
    static func credit(_ b: RecordBag) -> [String: Double] {
        var sets: [String: Double] = [:]
        for k in b.keys(prefix: "weekplan:2026-06-2") where k >= "weekplan:2026-06-22" {
            guard let o = b.object(k), o.string("type") == "strength" else { continue }
            for ex in o.object("details")?.objects("exercises") ?? [] {
                guard let nm = ex.string("name"), let s = ex.number("sets"), s > 0 else { continue }
                for (a, f) in MuscleCredit.shares(name: nm, area: ex.string("area") ?? "", second: ex.string("secondaryArea") ?? "") { sets[a, default: 0] += s * f }
            }
        }
        return sets
    }

    /// The plan is balanced on the sets the Muscles page shows: with an hour or more a session,
    /// few muscles are left under their weekly minimum (24 times over these weeks before 2026-12-26, 10 after),
    /// and the ones the old count hid (hamstrings, calves) are trained.
    func testAWeekIsBalancedOnTheSetsTheMusclesPageCounts() {
        let lm = Self.content.planConstants["VOLUME_LANDMARKS"]
        let muscles = ["chest", "thoracic", "shoulders", "side_delts", "rear_delts", "biceps", "triceps", "quads_knees", "hamstrings", "glutes", "calves", "core"]
        let days = [2: #"["Mon","Thu"]"#, 3: #"["Mon","Wed","Fri"]"#, 4: #"["Mon","Tue","Thu","Fri"]"#]
        var under = 0, hamstrings: [Double] = []
        for goal in [Self.squat, #"{"type":"hypertrophy","role":"main"}"#] { for n in [2, 3, 4] { for len in ["60", "90"] {
            let c = Self.credit(PlanTabTests.planned(goal: goal, setup: "{\"availableDays\":\(days[n]!),\"sessionLength\":\"\(len)\"}"))
            under += muscles.filter { (c[$0] ?? 0) < lm[$0]["mev"].n0 }.count
            hamstrings.append(c["hamstrings"] ?? 0)
        } } }
        XCTAssertLessThanOrEqual(under, 12)
        XCTAssertGreaterThanOrEqual(hamstrings.min() ?? 0, 5, "\(hamstrings)")
    }

    func testASportIsSetAndItsDaysArePlanned() {
        var b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#])
        var sp = SportSetup(day: Self.day, records: b, content: Self.content)
        XCTAssertNil(sp.key); XCTAssertEqual(sp.summary, "None"); XCTAssertTrue(sp.saveWrites(b).isEmpty)
        XCTAssertEqual(sp.choices.first?.label, "Golf"); XCTAssertEqual(sp.choices.count, 13)
        XCTAssertTrue(sp.choices.contains { $0.label == "Touch" })
        sp.pick("soccer", records: b); sp.inSeason = true
        sp.tap("Tue", "train"); sp.tap("Thu", "train"); sp.tap("Sat", "play"); sp.tap("Thu", "train")   // the second tap clears Thursday
        XCTAssertEqual(sp.summary, "Soccer \u{00B7} train Tue \u{00B7} play Sat")
        PlanTabTests.apply(sp.saveWrites(b), &b)
        XCTAssertEqual(b["settings:sports"], try! JSONParser.parse(#"{"soccer":{"on":true,"season":"in","days":["Tue"],"gameDays":["Sat"]}}"#))
        // Read back as saved, and Program says it.
        let again = SportSetup(day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(again, sp); XCTAssertTrue(again.saveWrites(b).isEmpty)
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content); s.weeks = 2
        XCTAssertEqual(s.sportSummary, "Soccer \u{00B7} in-season")
        // Generate puts the match on Saturday and training on Tuesday.
        PlanTabTests.apply(s.generate(day: Self.day, records: b, content: Self.content).writes, &b)
        func sport(_ weekday: Int) -> [String] {
            b.keys(prefix: "weekplan:").filter { Day.weekdayMon0(String($0.split(separator: ":")[1])) == weekday }
                .compactMap { b.object($0)?.object("details")?.string("sport") }
        }
        XCTAssertEqual(Set(sport(5)), ["soccer"]); XCTAssertEqual(Set(sport(1)), ["soccer"]); XCTAssertEqual(sport(0), [])
        // Another sport: soccer goes off and keeps its days; none switches all off.
        var other = again; other.pick("tennis", records: b); other.tap("Sun", "play")
        PlanTabTests.apply(other.saveWrites(b), &b)
        XCTAssertEqual(b.object("settings:sports")?.object("soccer")?.bool("on"), false)
        XCTAssertEqual(SportSetup(day: Self.day, records: b, content: Self.content).label, "Tennis")
        var back = SportSetup(day: Self.day, records: b, content: Self.content); back.pick("soccer", records: b)
        XCTAssertEqual(back.kinds, ["Tue": "train", "Sat": "play"]); XCTAssertTrue(back.inSeason)
        back.pick(nil, records: b); PlanTabTests.apply(back.saveWrites(b), &b)
        XCTAssertEqual(SportSetup(day: Self.day, records: b, content: Self.content).summary, "None")
    }

    func testEachDayFitsItsOwnLength() throws {
        var b = Self.bag(["goals:2026-06-01": "{\"date\":\"2026-06-01\",\"list\":[\(Self.squat)],\"skillGoals\":[]}",
                          "settings:trainingSetup": #"{"availableDays":["Mon","Wed","Fri","Sun"],"sessionLength":"60"}"#])
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content)
        s.weeks = 2
        s.setPerDay(true)
        XCTAssertEqual(s.dayRows.map(\.length), ["60", "60", "60", "60"], "each day starts at the one length")
        s.dayLengths["Mon"] = "30"; s.dayLengths["Fri"] = "90"
        Self.apply(s.saveWrites(day: Self.day, records: b), &b)
        let rec = try XCTUnwrap(b.object("settings:trainingSetup"))
        XCTAssertEqual(rec.bool("perDayLength"), true); XCTAssertEqual(rec.object("dayLengths")?.string("Mon"), "30")
        XCTAssertEqual(rec.string("sessionLength"), "60", "the one length is kept for when it is switched off")
        XCTAssertEqual(ProgramSetup(day: Self.day, records: b, content: Self.content).summary, "4 days \u{00B7} 30 to 90 min")
        Self.apply(s.generate(day: Self.day, records: b, content: Self.content).writes, &b)
        // Wednesday 60 and Friday 90 this week, Monday 30 the next.
        let mon = "weekplan:2026-06-22:am", wed = "weekplan:2026-06-17:am", fri = "weekplan:2026-06-19:am"
        let m30 = try XCTUnwrap(Self.minutes(b, mon, len: 30)), m60 = try XCTUnwrap(Self.minutes(b, wed, len: 60)), m90 = try XCTUnwrap(Self.minutes(b, fri, len: 90))
        XCTAssertLessThanOrEqual(m30, 35); XCTAssertLessThanOrEqual(m60, 65); XCTAssertLessThanOrEqual(m90, 95)
        XCTAssertLessThan(m30, m60); XCTAssertLessThan(m60, m90)
        func lifts(_ k: String) -> Int { b.object(k)?.object("details")?.objects("exercises")?.count ?? 0 }
        XCTAssertLessThan(lifts(mon), lifts(fri))
        // The same week on one length of 60 gives Monday more than its 30 minutes.
        let one = PlanTabTests.planned(goal: Self.squat)
        XCTAssertGreaterThan(try XCTUnwrap(Self.minutes(one, mon, len: 60)), 40)
        // What the app shows and rests by is the day's length too.
        XCTAssertEqual(DayLength.minutes(on: "2026-06-22", records: b), 30); XCTAssertEqual(DayLength.minutes(on: "2026-06-26", records: b), 90)
        XCTAssertEqual(DayLength.minutes(on: "2026-06-23", records: b), 60, "a day with no length of its own has the one length")
        // Switched off again: the one length for every day, the choices kept.
        var t = ProgramSetup(day: Self.day, records: b, content: Self.content); t.setPerDay(false)
        Self.apply(t.saveWrites(day: Self.day, records: b), &b)
        XCTAssertEqual(DayLength.minutes(on: "2026-06-22", records: b), 60)
        XCTAssertEqual(b.object("settings:trainingSetup")?.object("dayLengths")?.string("Fri"), "90")
    }

    // MARK: L. Lock a day

    func testALockedDayIsKeptByReplanRebalanceAndClear() throws {
        var b = PlanTabTests.planned()
        let fri = "2026-06-19"
        let key = try XCTUnwrap(b.keys(prefix: "weekplan:\(fri)").first)
        let lock = PlanLock.toggle(fri, day: Self.day, records: b)
        XCTAssertFalse(lock.refused); XCTAssertTrue(lock.locked); XCTAssertEqual(lock.message, "Friday locked. A replan leaves it.")
        Self.apply(lock.writes, &b)
        let held = b[key]
        XCTAssertEqual(b.object(key)?.object("details")?.bool("locked"), true)
        XCTAssertTrue(PlannedWeek(day: Self.day, records: b).days[4].locked)
        // A replan from other goals.
        var goals = Goals.board(day: Self.day, records: b); goals[0].type = "hypertrophy"; goals[0].targetWeight = nil; goals[0].targetExercise = ""
        let r = GoalSave.save(goals, day: Self.day, records: b, content: Self.content)
        XCTAssertGreaterThan(r.rebuilt, 0)
        var after = b; Self.apply(r.writes, &after)
        XCTAssertEqual(after[key], held)
        // Rebalance.
        let rb = ProgramMore.rebalance(day: Self.day, records: b, content: Self.content)
        var moved = b; Self.apply(rb.writes, &moved)
        XCTAssertEqual(moved[key], held)
        // Clear everything.
        let cl = ProgramMore.clearAll(day: Self.day, records: b, content: Self.content)
        var cleared = b; Self.apply(cl.writes, &cleared)
        XCTAssertEqual(cleared[key], held); XCTAssertTrue(cl.message.contains("Locked days stay"))
        XCTAssertEqual(Self.plan(cleared).keys.filter { $0 >= "weekplan:2026-06-17" }.count, 1)
        // Held again: unlocked, the mark gone.
        let un = PlanLock.toggle(fri, day: Self.day, records: b)
        XCTAssertFalse(un.locked); Self.apply(un.writes, &b)
        XCTAssertNil(b.object(key)?.object("details")?["locked"])
        XCTAssertFalse(PlannedWeek(day: Self.day, records: b).days[4].locked)
    }

    func testOnlyAnOpenPlannedDayLocks() {
        var b = PlanTabTests.planned()
        XCTAssertTrue(PlanLock.toggle("2026-06-18", day: Self.day, records: b).refused, "nothing planned on Thursday")
        XCTAssertEqual(PlanLock.toggle("2026-06-18", day: Self.day, records: b).message, "Nothing is planned on Thursday to lock.")
        XCTAssertTrue(PlanLock.toggle("2026-06-15", day: Self.day, records: b).refused, "a day gone by")
        b.set("training:2026-06-17:1", try! JSONParser.parse(#"{"date":"2026-06-17","type":"strength","exercises":[{"name":"Back Squat","sets":[{"weight":100,"reps":5}]}]}"#))
        let done = PlanLock.toggle("2026-06-17", day: Self.day, records: b)
        XCTAssertTrue(done.refused); XCTAssertEqual(done.message, "Wednesday is done, so it stays as it is.")
        XCTAssertTrue(done.writes.isEmpty)
    }

    // MARK: K. A replan seen first

    func testThePreviewSaysWhatAReplanWouldDoAndWritesNothing() throws {
        var b = PlanTabTests.planned(weeks: 2)
        XCTAssertTrue(ProgramSetup(day: Self.day, records: b, content: Self.content).generate(day: Self.day, records: b, content: Self.content).full, "a full week offers a replan")
        // Friday moved to Saturday (yours), next Wednesday a coach's, Sunday locked.
        let mv = TrainMore.moveDay("2026-06-19", to: "2026-06-20", day: Self.day, records: b, content: Self.content)
        Self.apply(mv.writes, &b)
        Self.apply(PlanLock.toggle("2026-06-21", day: Self.day, records: b).writes, &b)
        let before = b
        var s = ProgramSetup(day: Self.day, records: b, content: Self.content)
        s.days = ["Mon", "Tue", "Thu", "Sat"]
        let g = s.replan(day: Self.day, records: b, content: Self.content)
        XCTAssertFalse(g.failed)
        let pv = ReplanPreview(day: Self.day, records: b, writes: g.writes)
        XCTAssertEqual(b.keys.sorted().map { "\($0)=\(String(describing: b[$0]))" }, before.keys.sorted().map { "\($0)=\(String(describing: before[$0]))" }, "seeing it writes nothing")
        // What it says is what taking it does.
        var after = b; Self.apply(g.writes, &after)
        XCTAssertEqual(pv.rows.map(\.date), ["2026-06-17", "2026-06-18", "2026-06-19", "2026-06-20", "2026-06-21"])
        for r in pv.rows + pv.later {
            XCTAssertEqual(r.changed, ReplanPreview.read(r.date, b).sig != ReplanPreview.read(r.date, after).sig, r.date)
            XCTAssertEqual(r.was, ReplanPreview.read(r.date, b).words)
            XCTAssertTrue(r.willBe.hasPrefix(ReplanPreview.read(r.date, after).words))
        }
        XCTAssertGreaterThan(pv.changed, 0)
        XCTAssertEqual(pv.changed, (pv.rows + pv.later).filter(\.changed).count)
        XCTAssertEqual(pv.headline, "\(pv.changed) day\(pv.changed == 1 ? " changes" : "s change"). Nothing is saved yet.")
        // Thursday was rest and is now a day you train.
        let thu = try XCTUnwrap(pv.rows.first { $0.date == "2026-06-18" })
        XCTAssertEqual(thu.was, "Rest"); XCTAssertTrue(thu.changed); XCTAssertNotEqual(thu.willBe, "Rest")
        // Saturday (moved) and Sunday (locked) are listed and do not change.
        for d in ["2026-06-20", "2026-06-21"] { XCTAssertEqual(pv.rows.first { $0.date == d }?.changed, false, d) }
        XCTAssertTrue(pv.later.allSatisfy { $0.date > "2026-06-21" && $0.changed })
        XCTAssertFalse(pv.later.isEmpty, "next week changes too")
        XCTAssertTrue(pv.kept.contains("Locked: Sunday stays as it is."), "\(pv.kept)")
        XCTAssertTrue(pv.kept.contains("Your Saturday session stays where you put it."), "\(pv.kept)")
        // Keep what I have: the writes dropped, nothing differs.
        XCTAssertEqual(ReplanPreview(day: Self.day, records: b, writes: []).changed, 0)
        XCTAssertEqual(ReplanPreview(day: Self.day, records: b, writes: []).headline, "No day changes. Nothing is saved yet.")
    }

    func testAGoalSaveHoldsThePlanApartFromTheGoals() {
        let b = PlanTabTests.planned()
        var goals = Goals.board(day: Self.day, records: b); goals[0].type = "hypertrophy"; goals[0].targetWeight = nil; goals[0].targetExercise = ""
        let r = GoalSave.save(goals, day: Self.day, records: b, content: Self.content)
        XCTAssertEqual(r.goalWrites.map(\.key), ["goals:2026-06-17"])
        XCTAssertFalse(r.planWrites.isEmpty); XCTAssertFalse(r.planWrites.contains { $0.key.hasPrefix("goals:") })
        XCTAssertEqual(r.goalWrites.count + r.planWrites.count, r.writes.count)
        let pv = ReplanPreview(day: Self.day, records: b, writes: r.planWrites)
        XCTAssertGreaterThan(pv.changed, 0)
        // The same goals again: nothing to see first.
        let same = GoalSave.save(Goals.board(day: Self.day, records: b), day: Self.day, records: b, content: Self.content)
        XCTAssertTrue(same.planWrites.isEmpty)
    }

    // MARK: N. Next week's safe long run

    static func planned(_ b: RecordBag, weeks: Int, day: AppDay = day) -> RecordBag {
        var b = b
        var s = ProgramSetup(day: day, records: b, content: content); s.weeks = weeks
        apply(s.generate(day: day, records: b, content: content).writes, &b)
        return b
    }
    static func longRun(_ b: RecordBag, week monday: String) -> Double? {
        (0..<7).compactMap { b.object("weekplan:\(Day.shift(monday, $0)):am") }.first { $0.object("details")?.string("runType") == "long" }?.object("details")?.number("distanceKm")
    }

    func testTheSafeLongRunIsThePlannersCeiling() throws {
        var b = Self.planned(Self.runner(race: "2026-10-04"), weeks: 2)
        let lr = try XCTUnwrap(LongRunPlan(day: Self.day, records: b, content: Self.content))
        // The longest run of the last 30 days is 12.5 km, last week: a tenth for this week and a tenth for the next.
        XCTAssertEqual(lr.cap, 15); XCTAssertEqual(lr.capWords, "15 km")
        XCTAssertEqual(lr.caption, "No more than a tenth a week over your longest run of the last 30 days, 12.5 km.")
        XCTAssertEqual(Array(lr.weeks.prefix(7)), [9.5, 10, 10.5, 11, 11.5, 12, 12.5])
        let thisLong = try XCTUnwrap(Self.longRun(b, week: "2026-06-15"))
        XCTAssertEqual(lr.thisWeek, thisLong); XCTAssertEqual(lr.weeks[7], thisLong); XCTAssertFalse(lr.done)
        XCTAssertEqual(lr.line, "Long run: this week \(JS.str(thisLong)) km; next week, up to 15 km.")
        // It is the planner's rule: the long run it placed next week is within it.
        XCTAssertLessThanOrEqual(try XCTUnwrap(Self.longRun(b, week: "2026-06-22")), lr.cap)
        XCTAssertEqual(PlanBridge.planner(b, content: Self.content, today: Self.day.today).longRunCeiling(weeksAhead: 1)?.km, lr.cap)
        // This week's long run done (13.5 km today): it is the longest now, and next week is one tenth on, not two.
        b.set("training:2026-06-17:9", try JSONParser.parse(#"{"date":"2026-06-17","type":"run","runType":"long","distanceKm":13.5,"durationMin":81}"#))
        let after = try XCTUnwrap(LongRunPlan(day: Self.day, records: b, content: Self.content))
        XCTAssertEqual(after.thisWeek, 13.5); XCTAssertTrue(after.done)
        XCTAssertEqual(after.cap, 15, "13.5 and a tenth, to the half kilometre")
        var again = b
        for k in again.keys(prefix: "weekplan:2026-06-2") { again.set(k, nil) }
        again = Self.planned(again, weeks: 2)
        XCTAssertLessThanOrEqual(try XCTUnwrap(Self.longRun(again, week: "2026-06-22")), 15)
    }

    func testTheLongRunStopsAtWhatTheRaceNeedsAndHidesWithoutRunning() throws {
        // A 5 km race: no long run past 10 km, whatever the longest was.
        var b = Self.runner(race: "2026-10-04")
        b.set("goals:2026-06-01", try JSONParser.parse(#"{"date":"2026-06-01","list":[{"type":"running","role":"main","targetDistance":5,"targetTime":25,"targetDate":"2026-10-04"}],"skillGoals":[]}"#))
        let lr = try XCTUnwrap(LongRunPlan(day: Self.day, records: b, content: Self.content))
        XCTAssertEqual(lr.cap, 10); XCTAssertEqual(lr.caption, "A 5 km needs no long run past 10 km.")
        // No runs logged: it grows from the starting point you gave.
        var n = Self.bag(["goals:2026-06-01": #"{"date":"2026-06-01","list":[{"type":"running","role":"main","targetDistance":10}],"skillGoals":[]}"#,
                          "settings:trainingSetup": #"{"availableDays":["Tue","Thu","Sat"],"sessionLength":"60"}"#])
        XCTAssertNil(LongRunPlan(day: Self.day, records: n, content: Self.content), "nothing to grow from yet")
        n.set("settings:runStartingPoint", try JSONParser.parse(#"{"longestKm":5,"perWeek":1}"#))
        let sp = try XCTUnwrap(LongRunPlan(day: Self.day, records: n, content: Self.content))
        XCTAssertEqual(sp.cap, 6); XCTAssertEqual(sp.caption, "No more than a tenth a week over the longest run you said you do, 5 km.")
        XCTAssertNil(sp.thisWeek); XCTAssertEqual(sp.line, "Long run: this week none yet; next week, up to 6 km.")
        // A lifter with no run on the plan: no row.
        XCTAssertNil(LongRunPlan(day: Self.day, records: PlanTabTests.planned(), content: Self.content))
    }

    // MARK: H. The race countdown

    func testTheCountdownShowsThePlannedKilometresToTheRace() throws {
        let bare = Self.runner(race: "2026-08-02")
        let rc = try XCTUnwrap(RaceCountdown(day: Self.day, records: bare, content: Self.content))
        XCTAssertEqual(rc.name, "Half marathon"); XCTAssertEqual(rc.days, 46); XCTAssertEqual(rc.figure, "46"); XCTAssertEqual(rc.beside, "days")
        // Eight weeks of runs at about 6 minutes a kilometre: the best of them, at 21.1 km.
        XCTAssertTrue(rc.line.hasPrefix("2 Aug. On your last eight weeks: about 2:"), rc.line)
        XCTAssertEqual(rc.weeks.map(\.label).first, "Now"); XCTAssertEqual(rc.weeks.map(\.label).last, "Race")
        XCTAssertEqual(rc.weeks.count, 7); XCTAssertEqual(rc.weeks.map(\.start).last, "2026-07-27")
        XCTAssertTrue(rc.weeks.allSatisfy { $0.km > 0 })
        // The same figures once those weeks are on the plan: it is what Generate places.
        let b = Self.planned(bare, weeks: 7)
        let planned = try XCTUnwrap(RaceCountdown(day: Self.day, records: b, content: Self.content))
        XCTAssertEqual(planned.weeks, rc.weeks)
        for w in planned.weeks.dropFirst() {
            let km = (0..<7).compactMap { b.object("weekplan:\(Day.shift(w.start, $0)):am") }.filter { $0.string("type") == "run" }.reduce(0.0) { $0 + ($1.object("details")?.number("distanceKm") ?? 0) }
            XCTAssertEqual(w.km, JS.round(km * 10) / 10, accuracy: 0.001, w.start)
        }
        // Race week holds the race itself, and the week before is a taper under the weeks before it.
        XCTAssertGreaterThanOrEqual(planned.weeks[6].km, 21.1); XCTAssertLessThan(planned.weeks[5].km, planned.weeks[4].km)
        XCTAssertTrue(planned.spoken.hasSuffix("km in race week."), planned.spoken)
        // An easy week is marked, and the race week never is.
        var easy = b
        easy.set("weekmeta:2026-06-29", try JSONParser.parse(#"{"deload":true,"manual":true}"#))
        let e = try XCTUnwrap(RaceCountdown(day: Self.day, records: easy, content: Self.content))
        XCTAssertEqual(e.weeks[2].label, "Easy"); XCTAssertTrue(e.weeks[2].easy); XCTAssertFalse(e.weeks[6].easy)
    }

    func testNoCountdownWithoutADatedRaceAhead() throws {
        // No date: nothing changes.
        var b = Self.runner(race: "2026-08-02")
        b.set("goals:2026-06-01", try JSONParser.parse(#"{"date":"2026-06-01","list":[{"type":"running","role":"main","targetDistance":21.1,"targetTime":110}],"skillGoals":[]}"#))
        XCTAssertNil(RaceCountdown(day: Self.day, records: b, content: Self.content))
        XCTAssertNil(RaceCountdown(day: Self.day, records: Self.runner(race: "2026-06-14"), content: Self.content), "a race gone by")
        XCTAssertNil(RaceCountdown(day: Self.day, records: PlanTabTests.planned(), content: Self.content), "a lifting goal")
        // Race day itself, and a race further off than the plan reaches.
        let today = try XCTUnwrap(RaceCountdown(day: Self.day, records: Self.runner(race: "2026-06-17"), content: Self.content))
        XCTAssertEqual(today.figure, "Today"); XCTAssertNil(today.beside); XCTAssertTrue(today.line.hasPrefix("Race day."))
        XCTAssertEqual(today.weeks.map(\.label), ["Race"])
        let far = try XCTUnwrap(RaceCountdown(day: Self.day, records: Self.runner(race: "2026-12-06"), content: Self.content))
        XCTAssertEqual(far.weeks.count, 8); XCTAssertEqual(far.weeks.last?.label, "W8")
        XCTAssertEqual(Race.name(42.195), "Marathon"); XCTAssertEqual(Race.name(10), "10 km"); XCTAssertEqual(Race.name(15), "15 km race")
    }

    // MARK: M. After the race

    static let monday = AppDay(today: "2026-08-03", nowMs: 1_785_751_200_000, timeZone: TimeZone(identifier: "UTC")!)
    static func on(_ d: String) -> AppDay { AppDay(today: d, nowMs: 1_785_751_200_000 + Double(Day.between("2026-08-03", d)) * 864e5, timeZone: TimeZone(identifier: "UTC")!) }
    /// The day after a half marathon on Sunday 2 August, run in 1:51:20, with the weeks ahead planned.
    static func raced() -> RecordBag {
        var a = runner(race: "2026-08-02", today: monday)
        a.set("training:2026-08-02:1", try! JSONParser.parse(#"{"date":"2026-08-02","type":"run","runType":"race","distanceKm":21.2,"durationMin":111.333}"#))
        return planned(a, weeks: 8, day: monday)
    }
    static func runWeeks(_ b: RecordBag) -> [(start: String, km: Double, why: String)] {
        var km: [String: Double] = [:], why: [String: String] = [:]
        for k in b.keys(prefix: "weekplan:") {
            guard let o = b.object(k), o.string("type") == "run", let x = o.object("details") else { continue }
            let w = Day.weekStart(String(k.split(separator: ":")[1]))
            km[w, default: 0] += x.number("distanceKm") ?? 0; why[w] = x.string("notes") ?? ""
        }
        return km.keys.sorted().map { ($0, km[$0]!, why[$0]!) }
    }

    func testTheQuestionIsAskedForAWeekAfterTheRace() throws {
        let a = Self.raced()
        XCTAssertNil(RaceAsk(day: Self.on("2026-08-01"), records: a, content: Self.content), "before the race")
        XCTAssertNil(RaceAsk(day: Self.on("2026-08-02"), records: a, content: Self.content), "race day")
        let ask = try XCTUnwrap(RaceAsk(day: Self.monday, records: a, content: Self.content))
        XCTAssertEqual(ask.label, "Half marathon \u{00B7} yesterday"); XCTAssertEqual(ask.prefill, "1:51:20")
        XCTAssertEqual(ask.next("fine"), "Next: two easy weeks, then runs build back, no more than a quarter a week.")
        XCTAssertEqual(ask.next("hard"), "Next: three easy weeks, then runs build back, no more than a quarter a week.")
        XCTAssertEqual(ask.next("hurt"), "Next: three easy weeks. Log the injury after saving and the plan works round it.")
        XCTAssertEqual(RaceAsk(day: Self.on("2026-08-09"), records: a, content: Self.content)?.label, "Half marathon \u{00B7} 7 days ago")
        XCTAssertNil(RaceAsk(day: Self.on("2026-08-10"), records: a, content: Self.content), "seven days have passed")
        // No run of about the distance that day: the time is left to type.
        var none = a; none.set("training:2026-08-02:1", nil)
        XCTAssertNil(try XCTUnwrap(RaceAsk(day: Self.monday, records: none, content: Self.content)).prefill)
        // One Health read that day fills it in as well; a short jog does not.
        none.set("entry:2026-08-02", try JSONParser.parse(#"{"date":"2026-08-02","appleRuns":[{"durationMin":20,"distanceKm":3},{"durationMin":114.5,"distanceKm":21.3}]}"#))
        XCTAssertEqual(RaceAsk(day: Self.monday, records: none, content: Self.content)?.prefill, "1:54:30")
        XCTAssertNil(RaceAsk(day: Self.monday, records: PlanTabTests.planned(), content: Self.content))
    }

    func testSavingTheResultFinishesTheGoalAndSetsTheReturn() throws {
        let a = Self.raced()
        let fine = RaceAsk.save(time: "1:51:20", felt: "fine", day: Self.monday, records: a, content: Self.content)
        XCTAssertFalse(fine.refused); XCTAssertFalse(fine.logInjury); XCTAssertEqual(fine.message, "Half marathon in 1:51:20 saved")
        XCTAssertEqual(fine.goalWrites.map(\.key), ["goals:2026-08-03"])
        var f = a; Self.apply(fine.goalWrites + fine.planWrites, &f)
        let g = try XCTUnwrap(f.object("goals:2026-08-03")?.objects("list")?.first)
        XCTAssertEqual(g.object("raceResult")?.string("felt"), "fine"); XCTAssertEqual(g.object("raceResult")?.string("date"), "2026-08-02")
        XCTAssertEqual(try XCTUnwrap(g.object("raceResult")?.number("minutes")), 111.333, accuracy: 0.001)
        // Finished as a reached target is kept: what it was and the day, with the result.
        let reached = try XCTUnwrap(g.objects("reached")?.last)
        XCTAssertEqual(reached.string("reachedOn"), "2026-08-02"); XCTAssertEqual(reached.number("targetDistance"), 21.1); XCTAssertEqual(reached.bool("race"), true)
        XCTAssertEqual(g.string("targetDate"), "2026-08-02", "the race day stays, so the easy weeks follow from it")
        XCTAssertNil(RaceAsk(day: Self.monday, records: f, content: Self.content), "answered")
        XCTAssertEqual(PlanBoard(day: Self.monday, records: f, content: Self.content).goals.first?.line, "Run in 1:51:20 on 2 Aug. Set the next one in Edit goals.")
        // Two easy weeks, then no more than a quarter a week (to the half kilometre a run).
        let fw = Self.runWeeks(f)
        XCTAssertTrue(fw[0].why.contains("easy after the race")); XCTAssertTrue(fw[1].why.contains("easy after the race"))
        XCTAssertTrue(fw[2].why.contains("building back after the race"), fw[2].why)
        XCTAssertLessThanOrEqual(fw[2].km, fw[1].km * 1.25 + 1); XCTAssertLessThanOrEqual(fw[3].km, fw[2].km * 1.25 + 1.5)
        // Hard: one more easy week, and the build back starts a week later.
        let hard = RaceAsk.save(time: "", felt: "hard", day: Self.monday, records: a, content: Self.content)
        XCTAssertEqual(hard.message, "Race result saved"); XCTAssertFalse(hard.planWrites.isEmpty)
        var h = a; Self.apply(hard.goalWrites + hard.planWrites, &h)
        let hw = Self.runWeeks(h)
        XCTAssertTrue(hw[2].why.contains("easy after the race"), hw[2].why); XCTAssertTrue(hw[3].why.contains("building back after the race"), hw[3].why)
        XCTAssertLessThan(hw[2].km, fw[2].km)
        XCTAssertGreaterThan(ReplanPreview(day: Self.monday, records: a, writes: hard.planWrites).changed, 0)
        // Hurt: the same extra week, and Log an injury comes next.
        let hurt = RaceAsk.save(time: "1h51", felt: "hurt", day: Self.monday, records: a, content: Self.content)
        XCTAssertTrue(hurt.logInjury)
        var u = a; Self.apply(hurt.goalWrites + hurt.planWrites, &u)
        XCTAssertTrue(Self.runWeeks(u)[2].why.contains("easy after the race"))
        // A time nobody runs a half in is refused, and nothing is written.
        let bad = RaceAsk.save(time: "12", felt: "fine", day: Self.monday, records: a, content: Self.content)
        XCTAssertTrue(bad.refused); XCTAssertTrue(bad.goalWrites.isEmpty); XCTAssertEqual(bad.message, "That does not read as a time for 21.1 km.")
        // Did not race: not asked again, nothing finished, nothing planned.
        let skip = RaceAsk.save(time: "", felt: nil, day: Self.monday, records: a, content: Self.content)
        XCTAssertTrue(skip.planWrites.isEmpty)
        var k = a; Self.apply(skip.goalWrites, &k)
        XCTAssertNil(RaceAsk(day: Self.monday, records: k, content: Self.content))
        XCTAssertNil(k.object("goals:2026-08-03")?.objects("list")?.first?["reached"])
    }

    // MARK: the pictures' made-up records

    func testTheDemoRecordsShowEachScreen() throws {
        let base = PlanTabTests.planned()
        func with(_ w: [RecordWrite]) -> RecordBag { var b = base; Self.apply(w, &b); return b }
        let race = PlanRace(day: Self.day, records: with(PlanDemo.runner(raceIn: 47, day: Self.day, records: base, content: Self.content)), content: Self.content)
        let rc = try XCTUnwrap(race.countdown)
        XCTAssertEqual(rc.days, 47); XCTAssertEqual(rc.name, "Half marathon"); XCTAssertEqual(rc.weeks.last?.label, "Race"); XCTAssertNil(race.ask)
        XCTAssertTrue(rc.line.contains("On your last eight weeks: about"), rc.line)
        XCTAssertNotNil(race.longRun?.thisWeek); XCTAssertTrue(race.leads)
        let after = PlanRace(day: Self.day, records: with(PlanDemo.runner(raceIn: -1, day: Self.day, records: base, content: Self.content)), content: Self.content)
        XCTAssertEqual(after.ask?.label, "Half marathon \u{00B7} yesterday"); XCTAssertEqual(after.ask?.prefill, "1:51:20"); XCTAssertNil(after.countdown)
        XCTAssertTrue(PlannedWeek(day: Self.day, records: with(PlanDemo.locked(day: Self.day, records: base, content: Self.content))).days.contains { $0.locked })
        let rp = PlanDemo.replan(day: Self.day, records: base, content: Self.content)
        let pv = ReplanPreview(day: Self.day, records: with(rp.now), writes: rp.held)
        XCTAssertGreaterThan(pv.changed, 0); XCTAssertTrue(pv.kept.contains { $0.hasPrefix("Locked:") }, "\(pv.kept)")
        let spb = with(PlanDemo.sport(day: Self.day, records: base, content: Self.content))
        XCTAssertEqual(ProgramSetup(day: Self.day, records: spb, content: Self.content).homeCount, 2)
        XCTAssertEqual(SportSetup(day: Self.day, records: spb, content: Self.content).summary, "Soccer \u{00B7} train Tue, Thu \u{00B7} play Sat")
        let len = ProgramSetup(day: Self.day, records: with(PlanDemo.lengths(day: Self.day, records: base, content: Self.content)), content: Self.content)
        XCTAssertTrue(len.perDay); XCTAssertEqual(len.dayRows.map(\.length), ["60", "30", "60", "90"])
        XCTAssertFalse(PlanRace(day: Self.day, records: base, content: Self.content).leads, "a lifter's Plan is as it was")
    }
}
