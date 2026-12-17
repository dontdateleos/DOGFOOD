import XCTest
@testable import Engine

/* The stretch totals, skills and deload signal in each review come from parts of the engine
   not ported yet, so only the planned-against-done half is compared here. */
final class WeekReviewTests: XCTestCase {
    func testGoldenReview() {
        let g = Spec.json("golden-review.json")
        let today = String((g["frozenAt"] as! String).prefix(10))
        let m = Misses()
        let wr = g["weekReviewDates"]
        m.check((WeekReview.reviewWeek(today: today) == nil) == (wr is NSNull), "reviewWeek on \(today)")
        for c in g["cases"] as! [[String: Any]] {
            let r = c["review"] as! [String: Any]
            let days = r["days"] as! [[String: Any]]
            // The inputs, read back from what the app recorded for each day.
            var planned: [String: [String]] = [:]; var sessions: [(date: String, type: String)] = []
            for d in days { planned[d["date"] as! String] = d["planned"] as? [String]
                for t in d["logged"] as! [String] { sessions.append((d["date"] as! String, t)) } }
            let got = WeekReview.build(dates: c["dates"] as! [String], today: today, plannedTypes: planned, sessions: sessions, entryDates: [])
            let n = c["name"]!
            m.check(got.planned == r["planned"] as? Int, "\(n) planned"); m.check(got.logged == r["logged"] as? Int, "\(n) logged")
            m.check(got.entries == r["entries"] as? Int, "\(n) entries"); m.check(got.entryDays == r["entryDays"] as? Int, "\(n) entryDays")
            for (i, d) in days.enumerated() {
                let x = got.days[i]
                m.check(x.dow == d["dow"] as? String && x.state == d["state"] as? String && x.future == d["future"] as? Bool, "\(n) \(x.date): \(x.dow) \(x.state) vs \(d["dow"]!) \(d["state"]!)")
            }
        }
        m.assertNone()
    }
    func testDays() {
        XCTAssertEqual(Day.string(Day.number("2026-06-17")!), "2026-06-17")
        XCTAssertEqual(Day.weekdayMon0("2026-06-17"), 2)   // a Wednesday
        XCTAssertEqual(Day.weekStart("2026-06-17"), "2026-06-15")
        XCTAssertEqual(Day.between("2026-02-27", "2026-03-02"), 3)
        XCTAssertEqual(Day.shift("2024-02-28", 1), "2024-02-29")
    }
}
