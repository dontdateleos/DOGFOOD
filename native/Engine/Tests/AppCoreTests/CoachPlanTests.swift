import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Does what a coach sends come up as that plan? A whole plan, a revision, one workout, on the
   calendar, on Train, in the log sheet and on Plan. Made-up plans and the made-up sample only. */
final class CoachPlanTests: XCTestCase {
    static let day = OddDataTests.day, content = OddDataTests.content   // Wednesday 17 June 2026
    static func u(_ n: Int) -> String { String(format: "%08d-2222-4222-8222-222222222222", n) }
    static func lift(_ n: Int, _ name: String, kg: Double? = nil, more: String = "") -> String {
        "{\"id\":\"\(u(n))\",\"exercise_id\":\"\(u(n))\",\"name\":\"\(name)\",\"sets\":4,\"reps\":{\"min\":5,\"max\":6}\(kg.map { ",\"load\":{\"type\":\"weight\",\"value\":\($0),\"unit\":\"kg\"}" } ?? "")\(more)}"
    }
    static func lower(_ kg: Double = 62.5) -> String {
        "{\"id\":\"\(u(1))\",\"kind\":\"training\",\"name\":\"Day 1: Lower heavy\",\"weekday\":\"Thu\",\"notes\":\"Leave one in the tank.\",\"exercises\":["
            + lift(11, "Back Squat", kg: kg, more: ",\"rpe\":8,\"rest_seconds\":150,\"notes\":\"Pause at the bottom\"") + "," + lift(12, "Romanian Deadlift", kg: 50) + "]}"
    }
    static let run = "{\"id\":\"\(u(2))\",\"kind\":\"run\",\"name\":\"Hill repeats\",\"weekday\":\"Sat\",\"run_type\":\"hills\",\"duration_min\":40}"
    static func plan(_ sessions: [String], id: Int = 9, at: String = "2026-06-17T08:00:00Z", rev: Int = 1, weeks: Int = 2) -> String {
        let w = (1...weeks).map { n in "{\"id\":\"\(u(100 + n))\",\"week_number\":\(n),\"theme\":\"\(n == weeks ? "Deload" : "Build")\",\"sessions\":[\(sessions.map { n == 1 ? $0 : $0.replacingOccurrences(of: "-2222-4222", with: "-3333-4222") }.joined(separator: ","))]}" }
        return "{\"schema_version\":1,\"id\":\"\(u(id))\",\"revision\":\(rev),\"updated_at\":\"\(at)\",\"source\":\"assistant\",\"status\":\"proposed\",\"title\":\"Winter strength\",\"goal\":\"A stronger squat\",\"start_date\":\"2026-06-15\",\"block\":{\"id\":\"\(u(99))\",\"length_weeks\":\(weeks),\"weeks\":[\(w.joined(separator: ","))]}}"
    }
    struct Phone {
        var st = PersonalSync.State(), bag = OddDataTests.sample
        var ahead: [String] { bag.keys(prefix: "weekplan:").filter { $0 >= "weekplan:2026-06-17" && $0 < "weekplan:2026-06-29" }.sorted() }
        mutating func send(_ text: String) -> String? { PersonalSync.check(text, state: &st) }
        @discardableResult mutating func accept() -> PersonalSync.Accepted {
            let p = st.pendingPlan!
            let a = PersonalSync.accept(p, previous: st.acceptedPlan, day: CoachPlanTests.day, records: bag, content: CoachPlanTests.content)
            for w in a.writes { bag.set(w.key, w.value) }
            st.markAccepted(p)
            return a
        }
        func session(_ id: String) -> (key: String, block: JSONObject)? {
            bag.keys(prefix: "weekplan:").compactMap { k in bag.object(k).map { (k, $0) } }.first { $0.1.object("details")?.string("planSessionId") == id }
        }
        func preview() -> [String] { PersonalSync.preview(st.pendingPlan!, previous: st.acceptedPlan, day: CoachPlanTests.day, records: bag, content: CoachPlanTests.content) }
    }
    static func on(_ p: String) -> Phone { var x = Phone(); XCTAssertNil(x.send(p)); x.accept(); return x }

    func testAWholePlanIsTheWeeksPlan() {
        var x = Phone()
        // The app's own sessions on days the coach's plan does not name.
        let own = x.bag.keys(prefix: "weekplan:").compactMap { x.bag.object($0) }.first { $0.string("type") == "strength" }!
        for d in ["18", "19", "21", "24"] { x.bag.set("weekplan:2026-06-\(d):am", .object(own)) }
        x.bag.set("weekplan:2026-06-26:am", .object(JSONObject([("type", .string("sport")), ("details", .object(JSONObject([("sportLabel", .string("Tennis"))])))])))
        XCTAssertNil(x.send(Self.plan([Self.lower(), Self.run])))
        XCTAssertTrue(x.preview().contains { $0.hasPrefix("In place of ") }, "\(x.preview())")
        x.accept()
        // Only the coach's sessions ahead, and the match.
        XCTAssertEqual(x.ahead, ["weekplan:2026-06-18:am", "weekplan:2026-06-20:am", "weekplan:2026-06-25:am", "weekplan:2026-06-26:am", "weekplan:2026-06-27:am"])
    }

    func testItShowsAsTheCoachWroteIt() throws {
        var x = Self.on(Self.plan([Self.lower(), Self.run]))
        for k in x.bag.keys(prefix: "injury:") { x.bag.set(k, nil) }   // an injury still makes it lighter
        let week = TrainWeek(day: Self.day, records: x.bag, content: Self.content)
        let thu = try XCTUnwrap(week.sessions(on: "2026-06-18").first)
        XCTAssertEqual(thu.title, "Day 1: Lower heavy"); XCTAssertEqual(thu.short, "Lower"); XCTAssertEqual(thu.note, "Leave one in the tank.")
        XCTAssertEqual(thu.lines.map(\.name), ["Back Squat", "Romanian Deadlift"])
        let sat = try XCTUnwrap(week.sessions(on: "2026-06-20").first)
        XCTAssertEqual(sat.title, "Hill repeats"); XCTAssertEqual(sat.lines.map(\.dose), ["40 min"])
        // Plan is on the coach's block.
        let b = BlockPage(day: Self.day, records: x.bag, content: Self.content)
        XCTAssertEqual(b.heading, "Winter strength \u{00B7} 2 weeks"); XCTAssertEqual(b.focus, "Build")
        XCTAssertEqual(b.weeks.map(\.easy), [false, true]); XCTAssertEqual(b.ring.next?.title, "Day 1: Lower heavy")
        let s = BuildScreen(day: Self.day, records: x.bag, content: Self.content)
        XCTAssertEqual(s.block?.name, "Winter strength"); XCTAssertEqual(s.block?.week, 1); XCTAssertEqual(s.block?.length, 2)
        // The coach's weight leads over the app's own rule, on Train and in the log sheet.
        let thursday = AppDay(today: "2026-06-18", nowMs: Self.day.nowMs + 86_400_000, timeZone: Self.day.timeZone)
        x.bag.set("training:2026-06-10:1", .object(JSONObject([("date", .string("2026-06-10")), ("type", .string("strength")), ("timestamp", .number(1)), ("exercises", .array([.object(JSONObject([
            ("name", .string("Back Squat")), ("exerciseId", .string(Self.content.guess("Back Squat")!.exerciseId)), ("sets", .number(3)), ("reps", .number(6)), ("weight", .number(100)),
            ("repsPerSet", .array([.number(6), .number(6), .number(6)])), ("weightPerSet", .array([.number(100), .number(100), .number(100)]))]))]))])))
        let t = Today(day: thursday, records: x.bag, content: Self.content)
        let row = try XCTUnwrap(TrainScreen(t).rows.first)
        XCTAssertEqual(row.weight, "62.5 kg")
        XCTAssertEqual(row.why, "Your coach set this weight. RPE 8, rest 2.5 min. Pause at the bottom.")
        let log = LogSheet(t)
        XCTAssertEqual(log.lifts[0].sets.map(\.weight), [62.5, 62.5, 62.5, 62.5])
        XCTAssertEqual(log.lifts[0].coach, "RPE 8, rest 2.5 min. Pause at the bottom")
        XCTAssertEqual(log.restSeconds(lift: 0, picked: nil), 150)
    }

    /// Back squat 62.5 to 70, stamped an hour before the plan it changes: it still arrives.
    func testARevisionWithAWrongClockArrivesAndTouchesOnlyWhatItChanges() throws {
        var x = Self.on(Self.plan([Self.lower(), Self.run]))
        // The run moved to Sunday by hand.
        let run = try XCTUnwrap(x.session(Self.u(2)))
        x.bag.set(run.key, nil); x.bag.set("weekplan:2026-06-21:am", .object(run.block))
        XCTAssertNil(x.send(Self.plan([Self.lower(), Self.run])))
        XCTAssertNil(x.st.pending, "the same plan is not offered again")
        XCTAssertNil(x.send(Self.plan([Self.lower(70), Self.run], at: "2026-06-17T07:00:00Z", rev: 2)))
        XCTAssertEqual(x.preview().first, "Changed: Day 1: Lower heavy, Thu 18")
        x.accept()
        XCTAssertEqual(x.session(Self.u(1))?.block.object("details")?.objects("exercises")?.first?.number("coachKg"), 70)
        XCTAssertEqual(x.session(Self.u(2))?.key, "weekplan:2026-06-21:am")
        XCTAssertNil(x.bag["weekplan:2026-06-20:am"])
    }

    func testADifferentPlanReplacesTheOneBefore() {
        var x = Self.on(Self.plan([Self.lower(), Self.run]))
        XCTAssertNil(x.send(Self.plan([Self.run.replacingOccurrences(of: "\"Sat\"", with: "\"Fri\"").replacingOccurrences(of: "-2222-4222", with: "-4444-4222")], id: 8, weeks: 1)))
        x.accept()
        XCTAssertEqual(x.ahead, ["weekplan:2026-06-19:am"])
    }

    func testARefusedPlanSaysSo() {
        var x = Phone()
        XCTAssertNotNil(x.send("{\"schema_version\":1}"))
        XCTAssertEqual(CoachSync.card(x.st)?.title, "A plan came that can\u{2019}t be used")
        XCTAssertNil(x.send(Self.plan([Self.lower()])))
        XCTAssertEqual(CoachSync.card(x.st)?.title, "Plan from your coach")
    }

    static func change(_ payload: String, _ x: Phone) -> CoachChange.Change {
        CoachChange.build(try! JSONParser.parse("{\"id\":\"c1\",\"type\":\"workout\",\"payload\":\(payload)}").object!, records: x.bag, today: day.today, nowMs: day.nowMs, content: content)
    }

    /// A lift with no weight and a mobility session, written by the coach, are both taken as sent.
    func testBodyweightAndMobilitySessionsAreTaken() {
        var x = Self.on(Self.plan([Self.lower(), Self.run]))
        func ex(_ n: Int, _ name: String, _ more: String) -> String { "{\"id\":\"\(Self.u(n))\",\"exercise_id\":\"\(Self.u(n))\",\"name\":\"\(name)\",\"sets\":3\(more)}" }
        let home = "{\"id\":\"\(Self.u(40))\",\"kind\":\"training\",\"name\":\"Home strength\",\"exercises\":["
            + ex(41, "Push-Up", ",\"reps\":{\"min\":8,\"max\":12},\"load\":{\"type\":\"bodyweight\"}") + ","
            + ex(42, "Bodyweight Squat", ",\"reps\":{\"min\":12,\"max\":15}") + "," + ex(43, "Plank", ",\"duration_seconds\":40,\"load\":{\"type\":\"none\"}") + "]}"
        let c = Self.change("{\"date\":\"2026-06-20\",\"session\":\(home)}", x)
        XCTAssertNil(c.bad, c.bad ?? "")
        for w in c.writes { x.bag.set(w.key, w.value) }
        let lifts = x.session(Self.u(40))?.block.object("details")?.objects("exercises") ?? []
        XCTAssertEqual(lifts.count, 3); XCTAssertNil(lifts.first?.number("coachKg"))
        let mob = "{\"id\":\"\(Self.u(50))\",\"kind\":\"mobility\",\"name\":\"Home mobility\",\"phases\":{"
            + "\"access\":{\"exercises\":[" + ex(51, "Cat-cow", ",\"reps\":{\"min\":8,\"max\":8}") + "]},"
            + "\"load\":{\"exercises\":[" + ex(52, "90/90 lift-offs", ",\"reps\":{\"min\":6,\"max\":6}") + "]},"
            + "\"integrate\":{\"exercises\":[" + ex(53, "Deep squat hold", ",\"duration_seconds\":45") + "]}}}"
        let m = Self.change("{\"date\":\"2026-06-21\",\"session\":\(mob)}", x)
        XCTAssertNil(m.bad, m.bad ?? "")
        for w in m.writes { x.bag.set(w.key, w.value) }
        XCTAssertEqual(x.session(Self.u(50))?.block.string("type"), "mobility")
    }

    func testOneWorkoutChangedLeavesTheRest() throws {
        var x = Self.on(Self.plan([Self.lower(), Self.run]))
        let before = x.ahead
        let pay = "{\"date\":\"2026-06-18\",\"session\":\(Self.lower(75))}"
        let c = Self.change(pay, x)
        XCTAssertNil(c.bad); XCTAssertEqual(c.lines.first, "Day 1: Lower heavy \u{2192} Day 1: Lower heavy, Thu 18")
        for w in c.writes { x.bag.set(w.key, w.value) }
        XCTAssertEqual(x.ahead, before)
        XCTAssertEqual(x.session(Self.u(1))?.block.object("details")?.objects("exercises")?.first?.number("coachKg"), 75)
        XCTAssertEqual(BlockPage(day: Self.day, records: x.bag, content: Self.content).heading, "Winter strength \u{00B7} 2 weeks")
        // The next whole plan is compared with the changed one.
        let p = PersonalSync.patched(x.st.acceptedPlan, with: try JSONParser.parse(pay).object!)!
        XCTAssertTrue(JSONWriter.compact(.object(p)).contains("75"))
        // Moved to another day, taken out, and what can't be.
        let m = Self.change("{\"date\":\"2026-06-19\",\"session\":\(Self.lower(75))}", x)
        XCTAssertEqual(Set(m.writes.filter { $0.key.hasPrefix("weekplan") }.map { "\($0.key) \($0.value == nil)" }), ["weekplan:2026-06-19:am false", "weekplan:2026-06-18:am true"])
        let r = Self.change("{\"date\":\"2026-06-20\",\"remove\":true}", x)
        XCTAssertNil(r.bad); XCTAssertTrue(r.writes.contains { $0.key == "weekplan:2026-06-20:am" && $0.value == nil })
        XCTAssertNotNil(Self.change("{\"date\":\"2026-06-10\",\"session\":\(Self.lower())}", x).bad)
        XCTAssertNotNil(Self.change("{\"date\":\"2026-06-18\"}", x).bad)
    }
}
