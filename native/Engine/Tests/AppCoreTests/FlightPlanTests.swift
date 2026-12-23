import XCTest
@testable import AppCore
@testable import Engine
import StoreCore

/* The sleep plan for a flight, on made-up trips: west, east, over the date line, too close to
   need one, and how it runs out. Today is Wednesday 17 June 2026 in Brisbane. */
final class FlightPlanTests: XCTestCase {
    static let day = RecoverFuelTests.day, content = RecoverFuelTests.content
    var t: String { Self.day.today }
    func plan(_ zone: String, in days: Int, home: String = "Australia/Brisbane", made: Int = 0, today: Int = 0, bed: String? = "22:30") -> FlightPlan {
        FlightPlan(.init(zone: zone, home: home, depart: Day.shift(t, days), made: Day.shift(t, made)), today: Day.shift(t, today), usualBed: bed)
    }

    func testFlyingWest() {
        // Brisbane to London in June: nine hours behind. Leaves Sunday, planned today.
        let p = plan("Europe/London", in: 4)
        XCTAssertEqual(p.hours, -9); XCTAssertEqual(p.figure, "\u{2212}9 h"); XCTAssertTrue(p.needed)
        XCTAssertEqual(p.label, "Flight \u{00B7} Brisbane to London")
        XCTAssertEqual(p.line, "Four days to shift. Start tonight.")
        XCTAssertEqual(p.rows.map(\.label), ["Tonight", "Thu", "Fri", "Sat", "Sun \u{00B7} fly", "Mon \u{00B7} London"])
        // Later by an hour a night, at most.
        XCTAssertEqual(p.rows.map(\.bed), ["23:30", "00:30", "01:30", "02:30", "Sleep on board", "22:30"])
        XCTAssertEqual(p.rows.map(\.light), ["Bright evening", "Bright evening", "Bright evening", "Bright evening", "Dark after 07:00", "Morning light"])
        XCTAssertEqual(p.tonightBed, "23:30"); XCTAssertEqual(p.arrive, Day.shift(t, 5))
        // Two days' notice: two nights.
        let soon = plan("Europe/London", in: 2)
        XCTAssertEqual(soon.rows.map(\.bed), ["23:30", "00:30", "Sleep on board", "22:30"]); XCTAssertEqual(soon.line, "Two days to shift. Start tonight.")
        XCTAssertEqual(soon.rows.map(\.label), ["Tonight", "Thu", "Fri \u{00B7} fly", "Sat \u{00B7} London"])
        // Planned weeks ahead: nothing to do until four nights before.
        let far = plan("Europe/London", in: 20)
        XCTAssertEqual(far.rows.first?.date, Day.shift(t, 16)); XCTAssertNil(far.tonightBed)
        XCTAssertEqual(far.line, "Four days to shift. Starts Friday.")
    }

    func testFlyingEast() {
        // Brisbane to Los Angeles in June: 17 behind on the clock is 7 ahead the short way.
        let p = plan("America/Los_Angeles", in: 3)
        XCTAssertEqual(p.hours, 7); XCTAssertEqual(p.figure, "+7 h"); XCTAssertEqual(p.to, "Los Angeles")
        // Earlier by an hour a night.
        XCTAssertEqual(p.rows.map(\.bed), ["21:30", "20:30", "19:30", "Sleep on board", "22:30"])
        XCTAssertEqual(p.rows.map(\.light), ["Morning light", "Morning light", "Morning light", "Dark after 15:00", "Morning light"])
        // Brisbane to Auckland in June: two hours. No plan needed, and it says so.
        let nz = plan("Pacific/Auckland", in: 3)
        XCTAssertEqual(nz.hours, 2); XCTAssertFalse(nz.needed); XCTAssertEqual(nz.rows, []); XCTAssertEqual(nz.line, "Under 3 hours apart. No plan needed.")
        XCTAssertEqual(FlightPlan.preview(zone: "Pacific/Auckland", depart: Day.shift(t, 3), day: Self.day, usualBed: nil).ok, false)
        XCTAssertEqual(FlightPlan.preview(zone: "Pacific/Auckland", depart: Day.shift(t, 3), day: Self.day, usualBed: nil).line, "Under 3 hours apart. No plan needed.")
        // Three to six hours: a day flight, landing the same day. Perth to Auckland, four hours ahead.
        let day4 = plan("Pacific/Auckland", in: 2, home: "Australia/Perth")
        XCTAssertEqual(day4.hours, 4); XCTAssertEqual(day4.arrive, Day.shift(t, 2))
        XCTAssertEqual(day4.rows.map(\.bed), ["21:30", "20:30", "22:30"]); XCTAssertEqual(day4.rows.map(\.kind), [.before, .before, .arrive])
        // A small shift is never moved past the whole difference: three hours over four nights.
        let three = plan("Asia/Jakarta", in: 4)
        XCTAssertEqual(three.hours, -3); XCTAssertEqual(three.rows.filter { $0.kind == .before }.map(\.bed), ["23:30", "00:30", "01:30", "01:30"])
    }

    func testAcrossTheDateLine() {
        // Auckland (UTC+12) to Honolulu (UTC-10): 22 behind on the clock, 2 ahead the short way.
        XCTAssertEqual(FlightPlan.difference(home: "Pacific/Auckland", zone: "Pacific/Honolulu", on: "2026-06-19"), 2)
        // Tokyo to Honolulu: 19 behind is 5 ahead: east, earlier nights.
        let p = plan("Pacific/Honolulu", in: 2, home: "Asia/Tokyo")
        XCTAssertEqual(p.hours, 5); XCTAssertEqual(p.rows.first?.bed, "21:30"); XCTAssertEqual(p.rows.first?.light, "Morning light")
        // Honolulu to Tokyo: 19 ahead is 5 behind: west, later nights.
        let back = plan("Asia/Tokyo", in: 2, home: "Pacific/Honolulu")
        XCTAssertEqual(back.hours, -5); XCTAssertEqual(back.rows.first?.bed, "23:30"); XCTAssertEqual(back.rows.first?.light, "Bright evening")
        // Exactly half way round counts as west (later is the easier way).
        XCTAssertEqual(FlightPlan.difference(home: "Europe/London", zone: "Pacific/Auckland", on: "2026-01-10"), -11)   // +13 in January
        XCTAssertEqual(FlightPlan.difference(home: "Etc/GMT", zone: "Etc/GMT-12", on: "2026-01-10"), -12)
        // The same rule jet lag uses.
        XCTAssertEqual(Signal.shortWay(23), -1); XCTAssertEqual(Signal.shortWay(-17), 7); XCTAssertEqual(Signal.shortWay(9), 9)
        // Daylight saving on the day you leave counts: Brisbane to London is ten hours in January.
        XCTAssertEqual(FlightPlan.difference(home: "Australia/Brisbane", zone: "Europe/London", on: "2026-01-10"), -10)
        // Half-hour zones.
        XCTAssertEqual(FlightPlan.figure(FlightPlan.difference(home: "Australia/Brisbane", zone: "Asia/Kolkata", on: t)), "\u{2212}4.5 h")
    }

    func testDayByDayAndTheEnd() {
        // Planned Wednesday, leaving Friday. Thursday:
        let thu = plan("Europe/London", in: 2, today: 1)
        XCTAssertEqual(thu.rows.map(\.label), ["Tonight", "Fri \u{00B7} fly", "Sat \u{00B7} London"]); XCTAssertEqual(thu.line, "One day to shift. Bed at 00:30.")
        let fri = plan("Europe/London", in: 2, today: 2)
        XCTAssertEqual(fri.rows.map(\.label), ["Today \u{00B7} fly", "Sat \u{00B7} London"]); XCTAssertNil(fri.tonightBed)
        XCTAssertEqual(fri.line, "You fly today. Sleep on board when it is night there.")
        let sat = plan("Europe/London", in: 2, today: 3)
        XCTAssertEqual(sat.rows.map(\.label), ["Tonight \u{00B7} London"]); XCTAssertEqual(sat.line, "You have landed. Bed at 22:30 tonight."); XCTAssertEqual(sat.tonightBed, "22:30")
        // On record: running to the day you land, gone the day after.
        var r = RecordBag()
        let w = FlightPlan.save(zone: "Europe/London", depart: Day.shift(t, 2), day: Self.day); r.set(w.key, w.value)
        XCTAssertEqual(FlightPlan.stored(r), .init(zone: "Europe/London", home: "Australia/Brisbane", depart: Day.shift(t, 2), made: t))
        func on(_ k: Int) -> AppDay { AppDay(today: Day.shift(t, k), nowMs: Self.day.nowMs + Double(k) * 86_400_000, timeZone: Self.day.timeZone) }
        XCTAssertNotNil(FlightPlan.active(r, day: on(3), usualBed: nil)); XCTAssertFalse(FlightPlan.expired(r, day: on(3)))
        XCTAssertNil(FlightPlan.active(r, day: on(4), usualBed: nil)); XCTAssertTrue(FlightPlan.expired(r, day: on(4)))
        // A record that cannot be read is cleared too; none at all is not "expired".
        var bad = RecordBag(); bad.set(FlightPlan.key, .object(JSONObject([("zone", .string("Nowhere/At_All"))])))
        XCTAssertTrue(FlightPlan.expired(bad, day: Self.day)); XCTAssertFalse(FlightPlan.expired(RecordBag(), day: Self.day))
        XCTAssertNil(FlightPlan.remove.value)
        // With no usual bedtime to go by, 22:30.
        XCTAssertEqual(plan("Europe/London", in: 1, bed: nil).rows.first?.bed, "23:30")
    }

    func testPlaces() {
        XCTAssertEqual(FlightPlan.city("America/Argentina/Buenos_Aires"), "Buenos Aires")
        let all = ["Europe/London", "Europe/Lisbon", "America/Los_Angeles", "Australia/Brisbane", "Asia/Hong_Kong", "UTC", "America/Argentina/Buenos_Aires"]
        func find(_ q: String) -> [String] { FlightPlan.zones(matching: q, home: "Australia/Brisbane", on: t, all: all).map(\.city) }
        XCTAssertEqual(find(""), []); XCTAssertEqual(find("  "), [])          // no default place
        XCTAssertEqual(find("lo"), ["London", "Los Angeles"])
        XCTAssertEqual(find("L"), ["Lisbon", "London", "Los Angeles"])
        XCTAssertEqual(find("hong k"), ["Hong Kong"]); XCTAssertEqual(find("bris"), [])      // not home itself
        XCTAssertEqual(find("europe"), ["Lisbon", "London"]); XCTAssertEqual(find("aires"), ["Buenos Aires"])
        XCTAssertEqual(FlightPlan.zones(matching: "london", home: "Australia/Brisbane", on: t, all: all).first?.sub, "Europe \u{00B7} \u{2212}9 h")
        XCTAssertFalse(FlightPlan.zones(matching: "new york", home: "Australia/Brisbane", on: t).isEmpty, "the phone's own list has it")
        // The sheet before saving.
        let p = FlightPlan.preview(zone: "Europe/London", depart: Day.shift(t, 2), day: Self.day, usualBed: "22:30")
        XCTAssertEqual(p.figure, "\u{2212}9 h"); XCTAssertEqual(p.line, "Two days to shift. Start tonight."); XCTAssertTrue(p.ok)
        XCTAssertFalse(FlightPlan.preview(zone: nil, depart: Day.shift(t, 2), day: Self.day, usualBed: nil).ok)
        XCTAssertFalse(FlightPlan.preview(zone: "Europe/London", depart: Day.shift(t, -1), day: Self.day, usualBed: nil).ok)
        XCTAssertFalse(FlightPlan.preview(zone: "Europe/London", depart: Day.shift(t, 90), day: Self.day, usualBed: nil).ok)
    }

    func testOnRecover() {
        var b = RecoverFuelTests.records
        for w in RecoverDemo.flight(records: b, day: Self.day) { b.set(w.key, w.value) }
        let s = RecoverScreen(day: Self.day, records: b, content: Self.content)
        let usual = s.usualBed!, base = MorningCheckIn.minutes(usual)!
        XCTAssertEqual(s.hero(.sleep), RecoverScreen.Hero(title: "Flight \u{00B7} Brisbane to London", figure: "\u{2212}9 h", button: "Remind me", band: nil))
        XCTAssertEqual(s.insight(.sleep), "Two days to shift. Start tonight.")
        XCTAssertEqual(s.flight?.rows.map(\.bed), [MorningCheckIn.clock(base + 60), MorningCheckIn.clock(base + 120), "Sleep on board", usual])
        // One bedtime: the usual "Tonight" row steps aside, and the last row changes the plan.
        XCTAssertNil(s.rows(.sleep).first { $0.key == "bed" })
        XCTAssertEqual(s.rows(.sleep).last, RecoverScreen.Row(key: "flight", icon: "moon", title: "Flight plan", sub: "London \u{00B7} leaving Friday", value: "Change"))
        XCTAssertEqual(s.removes, [])
        XCTAssertNotNil(s.nightBar, "last night is still there, as the bar")
        // Charge is not touched by a plan.
        XCTAssertEqual(s.charge, RecoverScreen(day: Self.day, records: RecoverFuelTests.records.with(RecoverDemo.night(records: RecoverFuelTests.records, day: Self.day)), content: Self.content).charge)
        // The day after landing the plan is taken away and Sleep is Sleep again.
        let later = AppDay(today: Day.shift(t, 4), nowMs: Self.day.nowMs + 4 * 86_400_000, timeZone: TimeZone(identifier: "Europe/London")!)
        let after = RecoverScreen(day: later, records: b, content: Self.content)
        XCTAssertNil(after.flight); XCTAssertEqual(after.removes, [FlightPlan.key]); XCTAssertEqual(after.hero(.sleep).title, "Sleep")
        XCTAssertEqual(after.rows(.sleep).last?.title, "Flying soon?")
        // Sample data on: no reminder is offered, the button changes the plan instead.
        var sample = b; sample.set("settings:sampleMode", .string("on"))
        if SampleData.isOn(sample) { XCTAssertEqual(RecoverScreen(day: Self.day, records: sample, content: Self.content).hero(.sleep).button, "Change flight") }
    }
}

private extension RecordBag {
    func with(_ w: [RecordWrite]) -> RecordBag { var b = self; for x in w { b.set(x.key, x.value) }; return b }
}
