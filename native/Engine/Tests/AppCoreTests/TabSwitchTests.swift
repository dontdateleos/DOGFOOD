import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The tab switch on a three-year made-up history (daily check-ins with Health numbers, about
   four sessions a week). What each tab's model costs to build from cold, what a clock tick costs
   when the records have not changed, and what a tab switch leaves on the main thread once the
   models are kept ready (ModelStore): a lookup, never a build. */
final class TabSwitchTests: XCTestCase {
    static let threeYears = BigHistoryTests.longHistory(copies: 39).bag
    static let day = TrainTests.day
    static let content = OddDataTests.content

    static func time(_ f: () -> Void) -> Double { let a = Date(); f(); return Date().timeIntervalSince(a) }
    static func ms(_ s: Double) -> String { String(format: "%.1f ms", s * 1000) }

    func testProfileReadings() {
        guard ProcessInfo.processInfo.environment["PM_PROFILE"] != nil else { return }
        let d = Self.day, r = Self.threeYears, c = Self.content
        _ = Readings(day: d, records: r, content: c)
        guard ProcessInfo.processInfo.environment["PM_PROFILE"] == "tabs" else { return }
        _ = FuelScreen(day: d, records: r, content: c)
        _ = TrainWeek(day: d, records: r, content: c)
        _ = BuildScreen(day: d, records: r, content: c)
    }

    /// Each tab's model from cold: what the old ModelCache built on the main thread on the first
    /// redraw after a save or a new minute.
    func testColdBuilds() {
        // A bag of its own: nothing decoded yet.
        let d = Self.day, r = BigHistoryTests.longHistory(copies: 39).bag, c = Self.content
        print("tab switch: \(r.keys.count) records")
        var total = 0.0
        for (name, f) in [("Readings", { _ = Readings(day: d, records: r, content: c) }),
                          ("Today", { _ = Today(day: d, records: r, content: c) }),
                          ("TrainWeek", { _ = TrainWeek(day: d, records: r, content: c) }),
                          ("Recover", { _ = RecoverScreen(day: d, records: r, content: c) }),
                          ("Fuel", { _ = FuelScreen(day: d, records: r, content: c) }),
                          ("Build", { _ = BuildScreen(day: d, records: r, content: c) }),
                          ("Track", { _ = TrackScreen(day: d, records: r, content: c) }),
                          ("Track history", { _ = TrackHistory(day: d, records: r, content: c) }),
                          ("Muscles", { _ = MusclesScreen(day: d, records: r, content: c) }),
                          ("goal checks", { _ = TrackScreen.goalChecks(day: d, records: r) })] as [(String, () -> Void)] {
            let s = Self.time(f); total += s
            print("tab switch: cold \(name) \(Self.ms(s))")
        }
        print("tab switch: cold total \(Self.ms(total))")
    }

    /// The tabs' models as the app keeps them (AppModel.tabModels): the builders it registers.
    static let tabs: [(key: String, build: @Sendable (ModelInputs) -> Any)] = [
        ("readings", { $0.readings }),
        ("today:", { Today(day: $0.day, records: $0.records, content: $0.content) }),
        ("trainWeek", { TrainWeek(day: $0.day, records: $0.records, content: $0.content, readings: $0.readings) }),
        ("recover", { RecoverScreen(day: $0.day, records: $0.records, content: $0.content, readings: $0.readings) }),
        ("fuel", { FuelScreen(day: $0.day, records: $0.records, content: $0.content) }),
        ("build", { BuildScreen(day: $0.day, records: $0.records, content: $0.content) }),
        ("track", { TrackScreen(day: $0.day, records: $0.records, content: $0.content, readings: $0.readings) }),
        ("trackHistory", { TrackHistory(day: $0.day, records: $0.records, content: $0.content) }),
        ("muscles", { MusclesScreen(day: $0.day, records: $0.records, content: $0.content) }),
        ("goalChecks", { TrackScreen.goalChecks(day: $0.day, records: $0.records) }),
    ]

    /// After a change to the records, every tab in one background pass (the readings shared), and
    /// a clock tick on the same records (the readiness window reused).
    func testBackgroundPasses() {
        let d = Self.day, r = Self.threeYears, c = Self.content
        let store = ModelStore()
        let inp = ModelInputs(day: d, records: r, content: c, version: 1)
        for t in Self.tabs { _ = store.value(t.key, at: ModelStamp(version: 0, day: d), keep: true, peek: true, inputs: { inp }) { _ in 0 } }
        for t in Self.tabs { store.store(t.key, 0, at: ModelStamp(version: 0, day: d)) }
        let full = Self.time {
            for t in Self.tabs {
                let s = Self.time { _ = t.build(inp) }
                print("tab switch: background \(t.key) \(Self.ms(s))")
            }
        }
        print("tab switch: background pass after a save \(Self.ms(full))")
        var later = d; later.nowMs += 60_000
        let tick = ModelInputs(day: later, records: r, content: c, version: 1, reusing: inp.readings)
        let ts = Self.time {
            for t in Self.tabs {
                let s = Self.time { _ = t.build(tick) }
                print("tab switch: clock tick \(t.key) \(Self.ms(s))")
            }
        }
        print("tab switch: background pass on a clock tick \(Self.ms(ts))")
        // The tick's Charge is worked out at the new minute; the readiness is the same.
        XCTAssertEqual(tick.readings.sr.shown, inp.readings.sr.shown)
        XCTAssertEqual(tick.readings.charge?.charge, Readings(day: later, records: r, content: c).charge?.charge)
        XCTAssertEqual(tick.readings.drainFactor, Readings(day: later, records: r, content: c).drainFactor)
    }

    /// The switch itself: every tab's model looked up as the views do, after the background pass,
    /// after the minute rolls over, and after a change the app made on its own. No model is built on
    /// the main thread in any of them.
    func testSwitchNeverBuilds() {
        let d = Self.day, r = Self.threeYears, c = Self.content
        let store = ModelStore()
        var version = 1, day = d
        func inputs() -> ModelInputs { ModelInputs(day: day, records: r, content: c, version: version) }
        func look(_ peek: Bool = false) -> (worst: Double, stale: Int) {
            var worst = 0.0, stale = 0
            for t in Self.tabs {
                var st = false
                let s = Self.time { st = store.value(t.key, at: ModelStamp(version: version, day: day), keep: true, peek: peek, inputs: inputs, build: t.build).stale }
                worst = max(worst, s); if st { stale += 1 }
            }
            return (worst, stale)
        }
        // Launch: registered and built once in the background.
        for t in Self.tabs { store.store(t.key, 0, at: ModelStamp(version: 0, day: d)) }
        _ = look(true)
        store.refresh(store.due(at: inputs().stamp), inputs())
        let built = store.builds
        var w = look()
        print("tab switch: main thread, models ready: worst \(Self.ms(w.worst)) per tab")
        XCTAssertEqual(w.stale, 0); XCTAssertEqual(store.builds, built)
        // The minute rolls over: the last models are served, and redone in the background.
        day.nowMs += 60_000
        w = look()
        print("tab switch: main thread, a new minute: worst \(Self.ms(w.worst)) per tab (\(w.stale) served while redone)")
        XCTAssertEqual(w.stale, Self.tabs.count); XCTAssertEqual(store.builds, built)
        let prev = store.current("readings", version: version, as: Readings.self)
        store.refresh(store.due(at: inputs().stamp), ModelInputs(day: day, records: r, content: c, version: version, reusing: prev))
        XCTAssertEqual(look().stale, 0)
        // Apple Health wrote (not the user): the same.
        version = 2
        w = look()
        XCTAssertEqual(w.stale, Self.tabs.count); XCTAssertEqual(store.syncBuilds, 0)
        XCTAssertLessThan(w.worst, 0.016)
        store.refresh(store.due(at: inputs().stamp), inputs())
        // The user saved: the screen that asks builds it at once (here, all of them).
        version = 3; store.floor = 3
        let save = Self.time { _ = store.value("recover", at: ModelStamp(version: version, day: day), inputs: inputs, build: Self.tabs[3].build) }
        print("tab switch: Recover redrawn at once after a save there \(Self.ms(save))")
        XCTAssertEqual(store.syncBuilds, 1)
        // ... and a peek at another tab still only glances.
        XCTAssertGreaterThan(look(true).stale, 0)
        XCTAssertEqual(store.syncBuilds, 1)
    }
}
