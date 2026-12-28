import XCTest
import StoreCore
import Engine
@testable import AppCore

/* What the audit of 2026-12-28 found wrong, each as it was found (made-up data). */
final class AuditFixTests: XCTestCase {
    private func cal(_ s: String) -> Double { JS.round(FoodLine(s).meals().reduce(0) { $0 + $1.cal }) }

    func testSmallFoodsAreCountedOneByOne() {
        XCTAssertEqual(cal("20 almonds"), 144)
        XCTAssertEqual(cal("20 grapes"), 69)
        XCTAssertEqual(cal("almonds"), 168); XCTAssertEqual(cal("2 handfuls of almonds"), 336)
        XCTAssertEqual(cal("2 eggs"), 147)
    }
    func testAWholeAndAHalfAdd() {
        XCTAssertEqual(cal("1 1/2 cups rice"), 312); XCTAssertEqual(cal("2 1/2 cups rice"), 520)
        XCTAssertEqual(cal("1/2 cup rice"), 104); XCTAssertEqual(cal("1 half avocado"), 80)
    }
    func testDrinks() {
        XCTAssertEqual(cal("coffee with milk"), 24); XCTAssertEqual(cal("glass of milk"), 160)
        XCTAssertEqual(cal("bottle of red wine"), 630); XCTAssertEqual(cal("glass of wine"), 126)
        XCTAssertEqual(cal("glass of water"), 0); XCTAssertEqual(cal("flat white, 1 sugar"), 136)
    }

    // MARK: nights read again in another time zone

    func testNightsStayAsTheyWereReadAfterAFlight() {
        let london = AppDay(today: "2026-07-10", nowMs: 1_783_670_400_000, timeZone: TimeZone(identifier: "Europe/London")!)
        func read(_ d: String, _ h: Double) -> JSONObject { JSONObject([("date", .string(d)), ("sleepHours", .number(JSONNumber(h)))]) }
        func night(_ h: Double) -> JSONValue { .object(JSONObject([("durationHrs", .number(JSONNumber(h))), ("fromHealth", .object(JSONObject([("durationHrs", .number(JSONNumber(h)))])))])) }
        let r = RecordBag([(key: "entry:2026-07-08", value: night(8)), (key: "entry:2026-07-09", value: night(7)), (key: "entry:2026-07-10", value: night(6)),
                           (key: "settings:tzByDate", value: .object(JSONObject([("2026-07-08", .number(600)), ("2026-07-09", .number(60)), ("2026-07-10", .number(60))])))])
        let m = HealthMerge.merge(days: [read("2026-07-08", 5), read("2026-07-09", 7.5), read("2026-07-10", 6.5)], records: r, day: london)
        XCTAssertEqual(m.changed, ["2026-07-09", "2026-07-10"])
    }

    // MARK: signing in again

    private func row(_ k: String, _ v: String?, _ ms: Double) -> CloudBackup.Row { .init(k: k, v: v, deleted: v == nil, updatedAt: CloudBackup.iso(ms), syncedAt: "a") }
    private func o(_ s: String) -> JSONValue { try! JSONParser.parse(s) }

    func testKeepBothGoesByWhenEachWasEdited() {
        let mine = RecordBag([(key: "entry:2026-06-15", value: o("{\"sleep\":7}")), (key: "goals:list", value: o("{\"a\":1}")),
                              (key: "weekplan:2026-06-18:am", value: o("{\"type\":\"run\"}")), (key: "weekplan:2026-06-19:am", value: o("{\"type\":\"run\"}"))])
        var st = CloudBackup.State()
        for k in mine.keys { st.ts[k] = .init(1_000_000, false) }
        st.ts["weekplan:2026-06-19:am"] = .init(3_000_000, false)
        let m = CloudBackup.link(.merge, remote: [row("goals:list", "{\"a\":2}", 2_000_000), row("weekplan:2026-06-18:am", nil, 2_000_000), row("weekplan:2026-06-19:am", nil, 2_000_000)],
                                 records: mine, state: &st, uid: "u", nowMs: 9_000_000)
        XCTAssertEqual(m.writes.map(\.key), ["goals:list", "weekplan:2026-06-18:am"])
        XCTAssertNil(m.writes[1].value)
        XCTAssertEqual(st.ts["goals:list"]?.ms, 2_000_000)
    }

    func testANewPhoneTakesTheAccountsPlan() {
        let mine = RecordBag([(key: "goals:2026-06-10", value: o("{\"new\":1}")), (key: "weekplan:2026-06-18:am", value: o("{\"type\":\"run\"}")), (key: "fuel:2026-06-17", value: o("{\"water\":1}"))])
        var st = CloudBackup.State()
        for k in mine.keys { st.ts[k] = .init(8_000_000, false) }
        let m = CloudBackup.link(.merge, remote: [row("entry:2026-06-10", "{\"sleep\":8}", 1_000_000), row("goals:2026-06-10", "{\"old\":1}", 1_000_000)], records: mine, state: &st, uid: "u", nowMs: 9_000_000)
        var bag = mine; for w in m.writes { bag.set(w.key, w.value) }
        XCTAssertEqual(bag["goals:2026-06-10"], o("{\"old\":1}")); XCTAssertNil(bag["weekplan:2026-06-18:am"]); XCTAssertNotNil(bag["fuel:2026-06-17"])
        XCTAssertEqual(st.dirtyRows(bag, uid: "u", nowMs: 9_000_000).filter { $0.string("k") == "goals:2026-06-10" }.first?.string("updated_at"), CloudBackup.iso(1_000_000))
    }
}
