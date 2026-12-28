import XCTest
import StoreCore
import Engine
@testable import AppCore

/* The week's cards, the block's ring and the share card's stamp, on the made-up sample. */
final class SessionCardsTests: XCTestCase {
    static let day = RecoverFuelTests.day, records = RecoverFuelTests.records, content = RecoverFuelTests.content

    func testWeekCards() {
        let w = TrainWeek(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(w.cards.map(\.day), ["MON", "WED", "FRI", "SAT"])
        XCTAssertEqual(w.cards.map(\.title), ["Lower", "Full body", "Easy run", "Tennis match"])
        XCTAssertEqual(w.cards.map(\.state), [.done, .now, .ahead, .ahead])
        XCTAssertEqual(w.cards.map(\.kind), ["strength", "strength", "run", "mobility"])
        XCTAssertEqual(w.cards[0].left, "52 min")
        XCTAssertEqual(w.cards[2].right, "8.5 km")
        XCTAssertEqual(w.sessionsPlanned, 4)
        XCTAssertNil(w.cards[1].timestamp)
        XCTAssertEqual(w.cards[1].slot, "am")
        XCTAssertEqual(w.cards[1].lines.first, TodayCard.Line(name: "Back Squat", dose: "5 \u{00D7} 3\u{2013}6"))
        XCTAssertEqual(w.cards[2].lines.map(\.name), ["Distance", "Pace"])
        XCTAssertEqual(w.cards[2].lines.map(\.dose), ["8.5 km", "6:11/km"])
        XCTAssertFalse(w.cards[0].lines.isEmpty, "a logged session lists what was done")
        XCTAssertFalse(w.cards[3].lines.isEmpty)
    }

    /// Only the planner's own mobility starts as a flow: a match, a sport's training and the coach's session are kept as they are.
    func testOnlyPlannedMobilityStartsAsAFlow() {
        func plan(_ more: [(String, JSONValue)]) -> TrainWeek.Session? {
            let moves = JSONValue.array([.object(JSONObject([("name", .string("Cat-cow")), ("sets", .number(1)), ("reps", .number(8))]))])
            let b = JSONObject([("type", .string("mobility")), ("details", .object(JSONObject([("stretches", moves)] + more)))])
            let r = RecordBag([("weekplan:\(Self.day.today):am", .object(b))])
            return TrainWeek(day: Self.day, records: r, content: Self.content).cards.first
        }
        XCTAssertEqual(plan([])?.kind, "mobility")
        XCTAssertEqual(plan([])?.flows, true)
        XCTAssertEqual(plan([("sport", .string("tennis")), ("kind", .string("game")), ("title", .string("Tennis match"))])?.flows, false)
        XCTAssertEqual(plan([("planSessionId", .string("a1")), ("planName", .string("Home mobility"))])?.flows, false)
        XCTAssertEqual(TrainWeek(day: Self.day, records: Self.records, content: Self.content).cards.last?.flows, false, "the sample's tennis match")
    }

    /// A done card's back: the sets, reps and weights logged, against the last time.
    func testADoneCardSaysWhatYouDid() {
        func lift(_ n: String, _ reps: [Double], _ kg: Double) -> JSONValue {
            .object(JSONObject([("name", .string(n)), ("sets", .number(JSONNumber(Double(reps.count)))), ("reps", .number(JSONNumber(reps[0]))),
                                ("repsPerSet", .array(reps.map { .number(JSONNumber($0)) })), ("weight", .number(JSONNumber(kg)))]))
        }
        func session(_ d: String, _ ts: Double, _ ex: [JSONValue]) -> (String, JSONValue) {
            ("training:\(d):\(JS.str(ts))", .object(JSONObject([("date", .string(d)), ("type", .string("strength")), ("timestamp", .string(JS.str(ts))), ("exercises", .array(ex))])))
        }
        let t = Self.day.today, mon = Day.weekStart(t)
        let recs = RecordBag([session(Day.shift(mon, -7), 1000, [lift("Back Squat", [5, 5, 5], 100), lift("Bench Press", [8, 8, 8], 60)]),
                              session(mon, 2000, [lift("Back Squat", [5, 5, 5], 102.5), lift("Bench Press", [8, 8, 8], 60), lift("Pull-up", [8, 7, 6], 0)])])
        let c = TrainWeek(day: Self.day, records: recs, content: Self.content).cards.first
        XCTAssertEqual(c?.state, .done)
        XCTAssertEqual(c?.lines.map(\.name), ["Back Squat", "Bench Press", "Pull-up"])
        XCTAssertEqual(c?.lines.map { Units.metric.dose($0.dose) }, ["3 \u{00D7} 5 \u{00B7} 102.5 kg", "3 \u{00D7} 8 \u{00B7} 60 kg", "3 \u{00D7} 8, 7, 6"])
        XCTAssertEqual(c?.lines.map(\.vs), ["+2.5 kg", "Same", "First time"])
    }

    func testAnEmptyWeekHasNoCards() {
        let w = TrainWeek(day: Self.day, records: RecordBag([]), content: Self.content)
        XCTAssertEqual(w.cards, [])
        XCTAssertEqual(w.sessionsPlanned, 0)
    }

    func testAMissedDayAndASessionOffThePlan() throws {
        func j(_ s: String) throws -> JSONValue { try JSONParser.parse(s) }
        let r = RecordBag([(key: "weekplan:2026-06-15:am", value: try j(#"{"type":"run","details":{"runType":"tempo"}}"#)),
                           (key: "weekplan:2026-06-16:am", value: try j(#"{"type":"run","details":{"runType":"easy"}}"#)),
                           (key: "training:2026-06-16:1", value: try j(#"{"type":"cardio","machine":"bike","date":"2026-06-16","timestamp":1,"durationMin":30}"#)),
                           (key: "training:2026-06-16:2", value: try j(#"{"type":"mobility","date":"2026-06-16","timestamp":2}"#))])
        let w = TrainWeek(day: Self.day, records: r, content: Self.content)
        XCTAssertEqual(w.cards.map(\.state), [.missed, .done, .done], "the bike stands for Tuesday's run")
        let ring = BlockRing(starts: ["2026-06-15", "2026-06-22"], day: Self.day, records: r)
        XCTAssertEqual(ring.marks, [.missed, .done, .done, .open, .open, .open])
        XCTAssertNil(ring.next)
    }

    func testBlockRing() {
        let b = BlockPage(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(b.ring.done, b.ring.marks.filter { $0 == .done }.count)
        XCTAssertGreaterThan(b.ring.done, 0)
        XCTAssertEqual(b.ring.marks.filter { $0 == .next }.count, 1)
        XCTAssertEqual(b.ring.next?.title, "Full body")
        XCTAssertEqual(b.ring.next?.day, "Today")
        XCTAssertEqual(b.ring.marks.firstIndex(of: .next).map { $0 + 1 }, b.ring.next?.number)
        XCTAssertEqual(b.ring.marks.last, .open, "week 5 is not planned yet")
        print("ring", b.ring.done, "of", b.ring.marks.count)
    }

    func testShareStamp() {
        let c = ShareCard(seed: 1, amp: 1, label: "New best", big: "x", lines: []).stamped(day: Self.day, records: Self.records)
        XCTAssertEqual(c.kind, "best")
        XCTAssertEqual(c.date, "Wednesday 17 Jun")
        XCTAssertGreaterThan(c.number, 20)
    }
}
