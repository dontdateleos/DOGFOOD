import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Recover, Fuel and the rest timer on the made-up sample at the frozen moment of the web
   reference shots (2026-06-17 07:30 Brisbane). The records are the ones the Swift store holds
   after importing the sample (the dropped keys left out). Every expected string is what the
   current app shows (docs/swift/screens/web/recover-*, fuel-*, rest-*), or reads off the
   running app on that page (the Week views, the other chips). */
final class RecoverFuelTests: XCTestCase {
    static let root = TrainTests.root
    static let content = try! EngineContent(librariesJSON: Data(contentsOf: root.appendingPathComponent("spec/libraries.json")),
                                            constantsJSON: Data(contentsOf: root.appendingPathComponent("spec/constants.json")))
    static let records: RecordBag = {
        let file = try! BackupFile(contentsOf: root.appendingPathComponent("spec/backup-sample.json"))
        return RecordBag(Migration.records(from: file).records.map { ($0.key, $0.value) })
    }()
    static let day = TrainTests.day

    func testReadingsAndCharge() {
        let r = Readings(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertTrue(r.sr.available)
        XCTAssertEqual(r.sr.shown, 12)
        XCTAssertEqual(r.sr.maturity, 0.8916666666666666, accuracy: 1e-12)
        XCTAssertEqual(r.charge?.charge, 12)
        XCTAssertEqual(r.charge?.parts, [])
        XCTAssertEqual(r.chargeWokeWrite, 12)       // the sample kept 68; nothing logged today, so it follows the score
        XCTAssertEqual(r.normal, 50)
        XCTAssertFalse(r.early)
        XCTAssertLessThan(Readings.drainDays(r.sr, sessions: Readings.sessions(Self.records), today: Self.day.today), 4)
        XCTAssertEqual(Self.content.condItems.count, 55)
        XCTAssertNil(Self.content.condItems["cindy"])   // the sample's logged result is not in the catalogue: it costs nothing
    }

    func testPillars() {
        let p = Pillars(day: Self.day, records: Self.records, content: Self.content)
        let t = p.targets()
        XCTAssertEqual(t.cal, 2000); XCTAssertEqual(t.water, 2300); XCTAssertEqual(t.protein, 140)
        XCTAssertEqual(t.weight, 65.6); XCTAssertEqual(t.rmr, 1365); XCTAssertEqual(t.sessionKcal, 262)
        XCTAssertEqual(t.maint, 2150); XCTAssertEqual(t.floor, 1750);        // 1,500 and the day's 262 of training (the web left training out)
        XCTAssertEqual(t.adj, -150)
        XCTAssertEqual(t.fat, 56); XCTAssertEqual(t.carbs, 234)
        XCTAssertEqual(t.dayType, "heavy"); XCTAssertEqual(t.dayLabel, "heavy lift day")
        let s = p.scores()
        XCTAssertTrue(s.early); XCTAssertEqual(s.frac, 0.0375, accuracy: 1e-12)
        XCTAssertEqual(s.eff.cal, 250); XCTAssertEqual(s.eff.water, 250); XCTAssertEqual(s.eff.mealCount, 1)
        XCTAssertNil(s.fuel); XCTAssertNil(s.hydration)
        XCTAssertEqual(s.sleep, 80); XCTAssertTrue(s.ahead); XCTAssertFalse(s.over)
        XCTAssertEqual(p.drains(), [])
    }

    func testRecoverCharge() {
        let s = RecoverScreen(day: Self.day, records: Self.records, content: Self.content)
        let h = s.hero(.charge)
        XCTAssertEqual(h.title, "Charge"); XCTAssertEqual(h.figure, "12 / 100"); XCTAssertEqual(h.button, "See why")
        XCTAssertEqual(h.band, Band.Mark(k: "low", label: "Low"))
        XCTAssertEqual(s.gauge, RecoverScreen.Gauge(value: 12, on: 6, normal: "Your normal ~50", normalAt: 50, normalTick: 25))
        XCTAssertEqual(s.insight(.charge), "An easy session or rest.")
        XCTAssertEqual(s.rows(.charge), [
            .init(key: "sleep", icon: "moon", title: "Sleep score", sub: "7 h last night", value: "80"),
            .init(key: "rhr", icon: "heart", title: "Resting heart rate", sub: "This morning", value: "53 bpm"),
            .init(key: "tomorrow", icon: "moon", title: "Charge tomorrow", sub: "If you sleep 7 h 45, bed by 22:35", value: "~51")])
        XCTAssertEqual(s.writes.map(\.key), ["chargeWoke:2026-06-17", "settings:sleepNeed"])
        let w = s.week(.charge)!
        XCTAssertEqual(w.note, "Your normal 43 to 58")      // the range drawn behind the bars; the average is on the band
        XCTAssertEqual(w.text, ["29", "15", "12", "", "", "", ""])
        XCTAssertEqual(w.labels, ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"])
    }

    func testRecoverOtherChips() {
        let s = RecoverScreen(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(s.hero(.sleep).figure, "7 h")
        XCTAssertEqual(s.insight(.sleep), "A little under a full night.")
        XCTAssertEqual(s.rows(.sleep).map(\.title), ["Sleep timing", "Tonight", "Your sleep need", "Training and sleep score", "Flying soon?"])
        XCTAssertEqual(s.rows(.sleep).map(\.sub), ["Fills in after 5 timed nights \u{00B7} 1 of 5", "Bed by 22:35 for 7 h 45", "Still learning from your nights", "Training 126% of your usual week", "A sleep plan for the time change"])
        XCTAssertEqual(s.rows(.sleep).first { $0.key == "balance" }?.value, "91")
        XCTAssertEqual(RecoverScreen.Chip.allCases, [.charge, .sleep])
        // The training streak moved to Train's Week.
        XCTAssertEqual(RecoverScreen.trainStreakLine(Self.records, Self.day), "No streak yet \u{00B7} 1 more session this week starts one")
    }

    func testFuel() {
        let f = FuelScreen(day: Self.day, records: Self.records, content: Self.content)
        XCTAssertEqual(f.insight(hydration: false).text, "Good start. Your score shows after a few days.")
        XCTAssertNil(f.insight(hydration: false).band)
        XCTAssertEqual(f.calories, "250"); XCTAssertEqual(f.calorieTarget, "/ 2,000"); XCTAssertEqual(f.calorieSub, "1,750 left")
        XCTAssertEqual(f.protein, "\u{2013}"); XCTAssertEqual(f.proteinTarget, " / 140 g")
        XCTAssertEqual(f.rows(hydration: false), [
            // The lift is this morning (am): a snack before rather than a meal 2 to 3 h ahead (differs from the web on purpose).
            .init(key: "meal", title: "Heavy lift today", sub: "A carb snack 30 to 60 min before, 25 g protein after.", value: nil),
            .init(key: "plan", title: "Targets \u{00B7} heavy lift day", sub: "Carbs 234 g (3.6 g/kg) \u{00B7} protein 2.1 g/kg", value: nil),
            .init(key: "more", title: "More details", sub: "1 meal, 250 cal", value: nil)])
        XCTAssertEqual(f.waterTitle, "Water \u{00B7} target 2.3 L"); XCTAssertEqual(f.waterDrunk, "0.3 L")
        XCTAssertEqual(f.rows(hydration: true), [
            .init(key: "hscore", title: "Hydration score", sub: "Shows after a few days", value: ""),
            .init(key: "targets", title: "Water target", sub: "2.0 L + 0.3 L for today\u{2019}s 60 min lift", value: nil)])
        let w = f.weekBars
        XCTAssertEqual(w.map(\.title), ["Calories", "Protein", "Water"])
        XCTAssertEqual(w[0].labels, ["Th", "Fr", "Sa", "Su", "Mo", "Tu", "We"])
        XCTAssertEqual(w[0].text, ["", "", "", "", "", "1,890", "250"])
        XCTAssertEqual(w[1].text, ["", "", "", "", "", "112 g", ""])
        XCTAssertEqual(w[2].note, "1.8 L avg")    // water here and in Health add up (the web took the larger)
        XCTAssertEqual(w[2].text, ["", "", "", "", "", "3.3 L", "0.3 L"])
    }

    func testRestTimer() {
        let l = LogSheet(Today(day: Self.day, records: Self.records, content: Self.content))
        // The next set is the throw's first; the sample turns smart rest off, so 90 s.
        XCTAssertEqual(l.next?.lift, 1)
        XCTAssertEqual(l.restSeconds(lift: 1, picked: nil), 90)
        var after = l
        after.lifts[1].sets[0].done = true
        XCTAssertEqual(after.restNext?.name, "Medicine Ball Rotational Throw")
        XCTAssertEqual(after.restNext?.line, "Set 2 of 3 \u{00B7} 1 rep")
        var t = RestTimer(seconds: 90, nowMs: 0)
        XCTAssertEqual(t.clock(0), "1:30"); XCTAssertEqual(t.totalText, "1:30"); XCTAssertEqual(t.ticksOn(0), 50)
        XCTAssertEqual(t.clock(500), "1:30"); XCTAssertEqual(t.clock(45_000), "0:45"); XCTAssertEqual(t.ticksOn(45_000), 25)
        t.addThirty()
        XCTAssertEqual(t.totalText, "2:00"); XCTAssertEqual(t.clock(0), "2:00")
        XCTAssertFalse(t.running(120_000))
        // Smart rest on: as planned (RestTable): a main lift on a strength day rests 3 min, isolation 75 s, failure adds 30 s.
        XCTAssertEqual(RestTimer.seconds(name: "Back Squat", rir: nil, focus: "strength", main: true, smartRest: true, content: Self.content), 180)
        XCTAssertEqual(RestTimer.seconds(name: "Back Squat", rir: nil, focus: nil, main: false, smartRest: true, content: Self.content), 120)
        XCTAssertEqual(RestTimer.seconds(name: "Back Squat", rir: 0, focus: "hypertrophy", main: false, smartRest: true, content: Self.content), 150)
        XCTAssertEqual(RestTimer.seconds(name: "Lateral Raise", rir: nil, focus: nil, main: false, smartRest: true, content: Self.content), 75)
    }
}
