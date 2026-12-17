import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Train's rows, card, injury check and day options on the made-up sample at the frozen moment
   (2026-06-17 07:30 Brisbane). Expected values are what the current app shows or writes there
   (each day option run through the old app's own functions on the same sample). */
final class TrainMoreTests: XCTestCase {
    static let root = TrainTests.root
    static let content = try! EngineContent(librariesJSON: Data(contentsOf: root.appendingPathComponent("spec/libraries.json")),
                                            constantsJSON: Data(contentsOf: root.appendingPathComponent("spec/constants.json")))
    static let records = TrainTests.records
    static let day = TrainTests.day
    /// With the sample's Charge (12, as Readings works it out), which sets the ground work's band.
    static var today: Today { var t = Today(day: day, records: records, content: content); t.charge = 12; return t }

    func testRows() {
        let t = Self.today, l = LogSheet(t)
        XCTAssertEqual(TrainMore.warmupRow(t, l), .init(title: "Warm-up", sub: "5 moves", meta: "~6 min"))
        XCTAssertEqual(TrainMore.cooldownRow(t, l), .init(title: "Cooldown", sub: "5 moves", meta: "~9 min"))
        XCTAssertEqual(TrainMore.alertRow(t), .init(title: "-1 rep", sub: "From an accepted recommendation today \u{00B7} Back to as planned", meta: ""))
        XCTAssertEqual(TrainMore.fabWord(t), "Resume")
        XCTAssertFalse(TrainMore.holdArmed(t))
        XCTAssertEqual(TrainMore.strip(t), "Swipe down to resume logging")
    }

    func testChargeOfSample() {
        XCTAssertEqual(Readings(day: Self.day, records: Self.records, content: Self.content).charge?.charge, 12)
    }

    func testCharge() {
        let a = TrainMore.chargeAdjust("lift", charge: 12, learned: nil)!
        XCTAssertEqual(a.adj, -0.038, accuracy: 1e-9)
        XCTAssertFalse(a.flat)
        XCTAssertEqual(TrainMore.chargeWeight(85, adj: a.adj), 82.5)
        XCTAssertEqual(TrainMore.chargeWeight(8, adj: a.adj), 7.5)
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "lift", pred: 60, learned: nil), "Wake near 60 and tomorrow\u{2019}s weights go up 1%.")
        XCTAssertNil(TrainMore.bedtimeNext(kind: "lift", pred: 55, learned: nil))
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "lift", pred: 90, learned: nil), "Wake near 90 and tomorrow\u{2019}s weights go up 4%.")
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "lift", pred: 20, learned: nil), "Wake near 20 and tomorrow\u{2019}s weights go down 3%.")
        XCTAssertEqual(TrainMore.bedtimeNext(kind: "run", pred: 72, learned: nil), "Wake near 72 and tomorrow\u{2019}s run gets strides.")
    }

    func testCards() {
        let c = TrainMore.cards(Self.today)
        XCTAssertEqual(c.first?.title, "How is the left knee today?")
        XCTAssertEqual(c.first?.signals, ["left knee: last rated 4 out of 10, 30 days ago.", "Check opens on that number. If nothing changed it is one tap."])
        XCTAssertEqual(c.last?.title, "Modify around: left knee")
        XCTAssertEqual(Array(c.last!.signals.prefix(3)), ["Current severity 3.0 (onset 2026-05-08)", "Avoid movements loading this area directly today",
            "Planned exercises affected: Back Squat \u{2014} consider reducing load/volume or substituting"])
        XCTAssertTrue(c.last!.signals[3].hasPrefix("Tendinopathy protocol (patellar): "))
        // Answered today: gone from the stack.
        var r = Self.records
        for w in TrainMore.decide(c[0], accepted: false, today: Self.day.today, nowMs: Self.day.nowMs) { r.set(w.key, w.value) }
        XCTAssertEqual(TrainMore.cards(Today(day: Self.day, records: r, content: Self.content)).first?.type, "modify")
    }

    func testInjuryCheck() {
        let items = TrainMore.injuryItems(Self.records)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].question, "How is the left knee today?")
        XCTAssertEqual(items[0].hint, "Outlined is your last rating, 4. 0 means gone.")
        XCTAssertEqual(items[0].chips.map(\.label), ["Popped, then swelled", "Can\u{2019}t put weight on it", "Numb or weak", "Hurts at night or rest", "Calf hot and swollen"])
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [4]), "Same as last time")
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [2]), "Better \u{00B7} save 2/10")
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [6]), "Worse \u{00B7} save 6/10")
        XCTAssertEqual(TrainMore.injuryButton(items, picks: [0]), "Gone \u{00B7} mark it healed")
        let same = TrainMore.saveInjuryCheck(items, picks: [4], flags: [[]], records: Self.records, day: Self.day)
        XCTAssertEqual(same.toast, "Injury check saved")
        let o = same.writes[0].value!.object!
        XCTAssertEqual(o.string("confirmedOn"), "2026-06-17")
        XCTAssertEqual(o.string("decayFrom"), "2026-06-17")
        XCTAssertEqual(o.objects("checkins")?.last?.number("v"), 4)
        XCTAssertEqual(TrainMore.saveInjuryCheck(items, picks: [0], flags: [[]], records: Self.records, day: Self.day).toast, "Saved \u{00B7} marked healed")
        XCTAssertEqual(TrainMore.saveInjuryCheck(items, picks: [4], flags: [["night"]], records: Self.records, day: Self.day).toast, "Saved \u{00B7} see a physio or doctor")
    }

    func testDayOptions() {
        let o = TrainMore.dayOptions("2026-06-17", day: Self.day, records: Self.records, content: Self.content, charge: 12)
        XCTAssertEqual(o.title, "Wednesday 17 Jun \u{00B7} today")
        XCTAssertEqual(o.now.map(\.title), ["Full body"])
        XCTAssertEqual(o.note, "Charge is 12, low for a lifting session. Keep the main lifts and drop the rest, or move it to a fresher day.")
        XCTAssertEqual(o.rows.map(\.title), ["Trim it", "Move", "Swap", "Edit", "Skip"])
        XCTAssertEqual(o.rows.map(\.sub), ["Main lifts only, same weights", "Another day this week", "For a better session", "Change or add a session", "Clear it or take the day off"])
        XCTAssertEqual(o.rows[3].subs.map(\.label), ["Edit Full body", "Add a second session"])
        XCTAssertEqual(o.rows[4].subs.map(\.label), ["Skip today", "Not training this day"])
        XCTAssertEqual(o.strip.map(\.wd), ["Wed", "Thu", "Fri", "Sat", "Sun"])
        XCTAssertTrue(o.startAsPlanned)
        let past = TrainMore.dayOptions("2026-06-15", day: Self.day, records: Self.records, content: Self.content, charge: 12)
        XCTAssertTrue(past.locked)
        XCTAssertEqual(past.tip, "This day has been and gone, so it stays where it is.")
    }

    /// Each option as the old app wrote it on the sample (moveDayPlan, the day menu's acts,
    /// swapDayForBest, chargeTrimBtn, skipTodayWorkoutBtn).
    func testDayActions() {
        func keys(_ o: ProgramMore.Outcome) -> [String: String?] {
            var out: [String: String?] = [:]
            for w in o.writes {
                guard let v = w.value?.object else { out[w.key] = .some(nil); continue }
                if let ty = v.string("type") {
                    let d = v.object("details")
                    out[w.key] = "\(ty)|\(d?.string("workoutTag") ?? "")|\((d?.objects("exercises") ?? []).map { $0.string("name") ?? "" }.joined(separator: ";"))"
                } else { out[w.key] = "{\(v.keys.joined(separator: ","))}" }
            }
            return out
        }
        let d = Self.day, r = Self.records, c = Self.content
        var o = TrainMore.moveDay("2026-06-17", to: "2026-06-19", day: d, records: r, content: c)
        XCTAssertEqual(o.message, "Today and Fri 19 Jun swapped")
        XCTAssertEqual(keys(o)["weekplan:2026-06-19:am"], "strength|full_body|Back Squat;Medicine Ball Rotational Throw;Barbell Row;90/90 External Rotation")
        XCTAssertEqual(keys(o)["weekplan:2026-06-17:am"], "run||")
        XCTAssertEqual(keys(o)["planned_session:2026-06-17"], .some(String?.none))
        o = TrainMore.moveDay("2026-06-18", to: "2026-06-19", day: d, records: r, content: c)
        XCTAssertEqual(o.message, "Easy run moved to Thu 18 Jun")
        XCTAssertEqual(Set(keys(o).keys), ["weekplan:2026-06-19:am", "weekplan:2026-06-18:am"])
        o = TrainMore.dayAction(.clear, date: "2026-06-19", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Fri 19 Jun cleared")
        XCTAssertEqual(Set(keys(o).keys), ["weekplan:2026-06-19:am"])
        o = TrainMore.dayAction(.off, date: "2026-06-18", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Nothing will be planned for Thu 18 Jun")
        XCTAssertEqual(keys(o), ["dayoff:2026-06-18": "{date,at}"])
        o = TrainMore.dayAction(.best, date: "2026-06-18", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "The day swapped for upper body and mobility")
        XCTAssertEqual(keys(o)["weekplan:2026-06-18:am"], "strength|upper|Bench Press;Medicine Ball Rotational Throw;Seated Cable Row")
        XCTAssertEqual(keys(o)["weekplan:2026-06-18:pm"], "mobility||")
        o = TrainMore.dayAction(.best, date: "2026-06-19", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Easy run swapped for upper body and mobility (no heavy legs before your game)")
        o = TrainMore.dayAction(.trim, date: "2026-06-17", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Trimmed to the main lifts")
        XCTAssertEqual(keys(o)["weekplan:2026-06-17:am"], "strength|full_body|Back Squat")
        o = TrainMore.dayAction(.skip, date: "2026-06-17", day: d, records: r, content: c, charge: 12)!
        XCTAssertEqual(o.message, "Skipped today \u{2014} undo is available in Weekly")
        XCTAssertEqual(keys(o), ["weekplan:2026-06-17:am": String?.none, "planned_session:2026-06-17": String?.none])
    }
}
