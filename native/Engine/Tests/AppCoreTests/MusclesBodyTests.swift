import XCTest
import Engine
import StoreCore
@testable import AppCore

/* Muscles as the body: its words, its light and what is under a finger. Made-up data. */
final class MusclesBodyTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    /// The sample with its easy week taken out.
    static let usual: MusclesScreen = {
        var r = RecoverFuelTests.records
        for k in r.keys(prefix: "weekmeta:") { r.set(k, nil) }
        return MusclesScreen(day: day, records: r, content: content)
    }()
    static let forms = ["male", "female"].map { who in
        try! Data(contentsOf: TrainTests.root.appendingPathComponent("native/App/Resources/Body/body-form-\(who).bin"))
    }
    static let stands = zip(BodyFigureTests.bodies, forms).map { BodyStand($0!, form: $1) }

    func testWords() {
        let m = Self.usual
        XCTAssertEqual(m.foot.title, "Upper back")
        XCTAssertEqual(m.foot.line, "11 sets to go")
        XCTAssertEqual(m.foot.area, "thoracic")
        XCTAssertEqual(m.beside.count, 3)
        XCTAssertFalse(m.beside.contains { $0.area == "thoracic" })
        XCTAssertTrue(m.beside.contains { $0.area == "quads_knees" })
        let q = m.opened("quads_knees")
        XCTAssertEqual(q?.title, "Quads")
        XCTAssertEqual(q?.line, "4 sets this week. 6 to go. 1.5 min stretched.")
        XCTAssertEqual(q?.low, "10"); XCTAssertEqual(q?.high, "16")
        XCTAssertEqual(q?.lifts.isEmpty, false)
        XCTAssertEqual(m.opened("chest")?.line, "No sets this week. 10 to go.")
        XCTAssertNotNil(m.opened("chest")?.why)
        XCTAssertEqual(m.opened("hips")?.line, "No sets this week. No target for this one. 6.5 min stretched.")
        XCTAssertNil(m.opened("nowhere"))
        XCTAssertEqual(m.levels["quads_knees"] ?? 0, 0.4, accuracy: 0.001)
        XCTAssertNil(m.levels["chest"]); XCTAssertNil(m.levels["hips"])
        XCTAssertEqual(m.allLine, "12 short this week")
        XCTAssertTrue(m.places.first { $0.area == "quads_knees" }!.spoken.hasPrefix("Quads, 4 sets, low, range 10 to 16 sets"))
    }

    /// Every muscle the page counts can be opened, whether it has been trained or not.
    func testEveryMuscleOpens() {
        let bare = MusclesScreen(day: Self.day, records: RecordBag([]), content: Self.content)
        for m in [Self.usual, bare] {
            XCTAssertEqual(Set(m.places.map(\.area)), Set(MusclesScreen.order))
            for a in MusclesScreen.order { XCTAssertFalse(m.opened(a)?.title.isEmpty ?? true, a) }
        }
    }

    func testEasyWeekAndNobodyYet() {
        let easy = MusclesScreen(day: Self.day, records: RecoverFuelTests.records, content: Self.content)
        XCTAssertNil(easy.shortest); XCTAssertEqual(easy.foot.title, "Fewer sets")
        XCTAssertEqual(easy.opened("quads_knees")?.line.contains("fewer on purpose"), true)
        let bare = MusclesScreen(day: Self.day, records: RecordBag([]), content: Self.content)
        XCTAssertTrue(bare.levels.isEmpty && bare.beside.isEmpty)
        XCTAssertEqual(bare.foot.line, "Each muscle lights up as you log its sets.")
        XCTAssertEqual(bare.opened("chest")?.line, "No sets this week.")
    }

    /// The screenshots' week is the owner's drawing: chest at 12, quads at 14, the back four short.
    func testDemoWeek() {
        var r = RecoverFuelTests.records
        for w in MusclesDemo.writes(records: r, day: Self.day) { r.set(w.key, w.value) }
        let m = MusclesScreen(day: Self.day, records: r, content: Self.content)
        XCTAssertEqual(m.opened("chest")?.line, "12 sets this week. On target.")
        XCTAssertEqual(m.opened("chest")?.lifts.map(\.sets), ["8 sets", "3 sets", "1 set"])
        XCTAssertEqual(m.opened("quads_knees")?.line.hasPrefix("14 sets this week. On target."), true)
        XCTAssertEqual(m.foot.title, "Upper back"); XCTAssertEqual(m.foot.line, "4 sets to go")
        XCTAssertEqual(m.levels["chest"], 1); XCTAssertEqual(m.levels["thoracic"] ?? 0, 8.0 / 12, accuracy: 0.01)
        for w in MusclesDemo.none(records: r) { r.set(w.key, w.value) }
        XCTAssertTrue(MusclesScreen(day: Self.day, records: r, content: Self.content).levels.isEmpty)
    }

    /// Every muscle has a place on both bodies, seen from the side it opens on, and a tap there finds it.
    func testEveryMuscleHasAPlace() {
        for (i, b) in Self.stands.enumerated() { for a in BodyStand.areas {
            let f = BodyStand.Frame.close(a, across: 1.1), v = b.view(BodyStand.side(a), frame: f, px: 220, levels: [a: 1], black: false)
            let mine = UInt8(BodyStand.areas.firstIndex(of: a)! + 1), at = v.under.indices.filter { v.under[$0] == mine }
            XCTAssertGreaterThan(at.count, 60, "\(a), body \(i)")
            guard let one = at.randomElement() else { continue }
            XCTAssertEqual(v.area(x: (Double(one % v.width) + 0.5) / Double(v.width), y: (Double(one / v.width) + 0.5) / Double(v.height)), a)
            // Its light falls there: more green than red or blue.
            let lime = at.filter { v.rgba[$0 * 4 + 1] > 150 && v.rgba[$0 * 4 + 2] < 60 }.count
            XCTAssertGreaterThan(lime, at.count / 4, "\(a), body \(i)")
        } }
    }

    /// The light grows with the level, in the same place; none at all is a dark body.
    func testLightGrowsWithTheLevel() {
        func lime(_ l: Double?) -> Int {
            let v = Self.stands[0].view(-25, px: 160, levels: l.map { ["chest": $0] } ?? [:], black: false)
            XCTAssertEqual(v.rgba.count, v.width * v.height * 4); XCTAssertEqual(v.under.count, v.width * v.height)
            return stride(from: 0, to: v.rgba.count, by: 4).reduce(0) { $0 + max(0, Int(v.rgba[$1 + 1]) - Int(v.rgba[$1 + 2]) - 6) }
        }
        let n = [nil, 0, 0.3, 0.6, 1].map(lime)
        XCTAssertEqual(n[0], 0); XCTAssertEqual(n[1], 0)
        XCTAssertLessThan(n[2], n[3]); XCTAssertLessThan(n[3], n[4]); XCTAssertGreaterThan(n[2], 100)
    }

    /// The back is not lit from the front; the quick picture stands where the full one does.
    func testSides() {
        let b = Self.stands[1]
        func has(_ a: String, _ d: Double) -> Int { let i = UInt8(BodyStand.areas.firstIndex(of: a)! + 1); return b.view(d, px: 160, levels: [:], black: true).under.filter { $0 == i }.count }
        XCTAssertEqual(has("glutes", 0), 0); XCTAssertGreaterThan(has("glutes", 180), 100)
        XCTAssertEqual(has("chest", 180), 0); XCTAssertGreaterThan(has("chest", 0), 100)
        let x = b.view(-32, px: 160, levels: [:], black: false), y = b.view(-32, px: 160, levels: [:], black: false, quick: true)
        let off = (0..<x.width * x.height).filter { (x.rgba[$0 * 4 + 3] > 127) != (y.rgba[$0 * 4 + 3] > 127) }.count
        XCTAssertLessThan(off, x.width * x.height / 100)
        XCTAssertNil(x.area(x: 0.02, y: 0.02))
    }
}
