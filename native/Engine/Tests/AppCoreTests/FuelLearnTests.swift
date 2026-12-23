import XCTest
@testable import AppCore
@testable import Engine
import StoreCore

/* The calorie target that corrects itself, on made-up people whose real burn is known: they eat
   what the app says (more or less), forget some of what they eat, skip days and weigh in on a scale
   that water moves. PM_FUELSIM=1 prints the table for docs/swift/FUEL-AUDIT.md. */
final class FuelLearnTests: XCTestCase {
    static let tz = TimeZone(identifier: "UTC")!
    struct Rng { var s: UInt64
        mutating func u() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double((s >> 11) & 0xFFFFFFFFFFFFF) / Double(0x10000000000000) }
        mutating func n() -> Double { (-2 * log(max(1e-12, u()))).squareRoot() * cos(2 * .pi * u()) }
    }
    struct Person { var goal = "maintain", off = 0.0, forgets = 0.0, days = 0.85, weighs = 0.7, kg = 78.0 }
    struct Out { var perWeek = 0.0, target = 0.0, late = 0.0, jumps = 0.0 }

    static func day(_ d: String) -> AppDay {
        AppDay(today: d, nowMs: (Double(Day.number(d)!) * 86400 + 12 * 3600) * 1000, timeZone: tz)
    }
    /// `weeks` of a person following the app's target; learning on or off (off: the formula's).
    static func live(_ p: Person, seed: UInt64, learns: Bool, weeks: Int = 20, content: EngineContent) -> Out {
        var r = Rng(s: seed &* 7919 &+ 13), kg = p.kg, water = 0.0, out = Out()
        var bag = RecordBag()
        bag.set("settings:bodyGoal", .object(JSONObject([("dir", .string(p.goal))])))
        bag.set("settings:birthYear", .string("1990"))
        var d = "2026-01-05", last: Double? = nil, start = kg, asked = 0.0, askedN = 0.0
        for i in 0..<(weeks * 7) {
            water = 0.8 * water + 0.3 * r.n()
            if i == 0 || r.u() < p.weighs {
                bag.set("bodymetrics:\(d)", .object(JSONObject([("date", .string(d)), ("weight", .number(((kg + water) * 10).rounded() / 10)), ("height", .number(178))])))
            }
            if [0, 2, 4].contains(i % 7) {
                bag.set("training:\(d):1", .object(JSONObject([("date", .string(d)), ("slot", .string("am")), ("type", .string("strength")), ("timestamp", .number(day(d).nowMs)), ("durationMin", .number(60)), ("exercises", .array([]))])))
            }
            let pl = Pillars(day: day(d), records: bag, content: content)
            let t = pl.targets(d)
            // The formula's own answer, for the "off" run and for the truth: real burn is it plus `off`.
            let adj = t.learned == nil ? 0 : t.adj
            let need = t.maint - adj
            var aim = t.cal
            if !learns { let g = Pillars.goalPct[p.goal].map { g in (g.pct > 0 ? 1 : -1) * Pillars.clamp(abs(need * g.pct), g.min, g.max) } ?? 0; aim = need + g }
            let logged = max(900, aim + 220 * r.n()), eaten = logged / (1 - p.forgets)
            if r.u() < p.days {
                let meal = { (s: Double) -> JSONValue in .object(JSONObject([("n", .string("Meal")), ("cal", .number((logged * s).rounded()))])) }
                bag.set("fuel:\(d)", .object(JSONObject([("meals", .array([meal(0.5), meal(0.5)])), ("water", .number(0))])))
            }
            kg += (eaten - (need + p.off)) / 7700
            // The change a week the goal asks for, once it has had time to learn.
            if i == 84 { start = kg }
            if i >= 84 { asked += Pillars.goalPct[p.goal].map { g in (g.pct > 0 ? 1 : -1) * Pillars.clamp(abs((need + p.off) * g.pct), g.min, g.max) } ?? 0; askedN += 1 }
            if learns, i % 7 == 0, let l = last { out.jumps = max(out.jumps, abs(t.adj - l)) }
            if i % 7 == 0 { last = t.adj }
            d = Day.shift(d, 1)
        }
        out.perWeek = (kg - start) / Double(weeks - 12)
        out.target = asked / askedN * 7 / 7700
        return out
    }
    static let content = RecoverFuelTests.content

    /// How far from the change asked for (kg a week), over weeks 13 to 20, for a crowd.
    static func miss(_ p: Person, learns: Bool, n: Int) -> (avg: Double, jump: Double) {
        var sum = 0.0, jump = 0.0
        for k in 0..<n { let o = live(p, seed: UInt64(k + 1), learns: learns, content: content); sum += abs(o.perWeek - o.target); jump = max(jump, o.jumps) }
        return (sum / Double(n), jump)
    }
    func testLearnsWhatYouReallyBurn() {
        let show = ProcessInfo.processInfo.environment["PM_FUELSIM"] == "1", n = show ? 12 : 2
        let people: [(String, Person)] = [
            ("maintain, formula right", Person()),
            ("maintain, burns 350 more", Person(off: 350)), ("maintain, burns 350 less", Person(off: -350)),
            ("lose, burns 350 less", Person(goal: "lose", off: -350)), ("lose, forgets 15%", Person(goal: "lose", forgets: 0.15)),
            ("gain, burns 350 more", Person(goal: "gain", off: 350)), ("lose, logs 6 days in 10, weighs twice a week", Person(goal: "lose", off: -350, days: 0.6, weighs: 0.3)),
        ]
        let only = ProcessInfo.processInfo.environment["PM_FUELONE"].flatMap { Int($0) }
        for (i, (name, p)) in people.enumerated() where only == nil || only == i {
            let off = Self.miss(p, learns: false, n: n), on = Self.miss(p, learns: true, n: n)
            if show { print(String(format: "SIM %@ | %.2f | %.2f | %.0f", name, off.avg, on.avg, on.jump)) }
            if p.off != 0 || p.forgets != 0 { XCTAssertLessThan(on.avg, off.avg * 0.75, name) } else { XCTAssertLessThan(on.avg, 0.12, name) }
            XCTAssertLessThanOrEqual(on.jump, 150, name)    // 100 a week, shown to the nearest 50
        }
    }
}
