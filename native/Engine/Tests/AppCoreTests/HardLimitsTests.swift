import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Limits on what comes from outside (a coach's plan and changes, a restored file, a stored record that
   was bent): a number no session has, a date that is no date and a text with no end are refused or
   held inside their range, never a crash. Made-up data only. */
final class HardLimitsTests: XCTestCase {
    func testWholeNumbersNeverTrap() {
        XCTAssertEqual(Whole.int(3.9), 3)
        XCTAssertEqual(Whole.int(-3.9), -3)
        XCTAssertEqual(Whole.int(1e30), 1_000_000_000_000_000)
        XCTAssertEqual(Whole.int(-1e30), -1_000_000_000_000_000)
        XCTAssertEqual(Whole.int(.nan), 0)
        XCTAssertEqual(Whole.int(.infinity, 1...50), 50)
        XCTAssertEqual(Whole.int(-.infinity, 1...50), 1)
        XCTAssertEqual(Whole.int(.nan, 1...50), 1)
        XCTAssertEqual(Whole.int(1e30, 0...LogSheet.mostSets), 50)
        XCTAssertEqual(Whole.int(4, 1...50), 4)
        XCTAssertEqual(Whole.int(5, Int.min...Int.max), 5)
        XCTAssertEqual(Whole.int(1e300, Int.min...Int.max), 1_000_000_000_000_000)
    }

    /// The made-up plan with one thing in it changed.
    static func plan(_ change: (String) -> String) -> String { change(PersonalSyncTests.plan) }

    func testPlanNumbersOutOfRangeAreRefused() throws {
        var st = PersonalSync.State()
        let cases: [(String, String, String)] = [
            ("\"sets\":4", "\"sets\":1e30", "sets outside 1 to 20"),
            ("\"sets\":4", "\"sets\":0", "sets outside 1 to 20"),
            ("\"sets\":4", "\"sets\":21", "sets outside 1 to 20"),
            ("\"sets\":4", "\"sets\":\"many\"", "sets outside 1 to 20"),
            ("\"week_number\":1", "\"week_number\":4611686018427387904", "week_number outside 1 to 104"),
            ("\"week_number\":1", "\"week_number\":0", "week_number outside 1 to 104"),
            ("\"min\":4", "\"min\":-1", "min outside 0 to 3600"),
            ("\"max\":6", "\"max\":1e9", "max outside 0 to 3600"),
            ("\"value\":100", "\"value\":2001", "value outside 0 to 2000"),
            ("\"sets\":4", "\"sets\":4,\"rpe\":11", "rpe outside 0 to 10"),
            ("\"sets\":4", "\"sets\":4,\"rir\":-1", "rir outside 0 to 10"),
            ("\"sets\":4", "\"sets\":4,\"rest_seconds\":3601", "rest_seconds outside 0 to 3600"),
            ("\"sets\":4", "\"sets\":4,\"duration_seconds\":1e12", "duration_seconds outside 0 to 3600"),
            ("\"weekday\":\"Thu\"", "\"weekday\":\"Someday\"", "weekday that is not Mon to Sun"),
            ("\"weekday\":\"Thu\"", "\"weekday\":4", "weekday that is not Mon to Sun"),
            ("\"distance_km\":5", "\"distance_km\":1e30", "distance_km outside 0 to 1000"),
            ("\"length_weeks\":1", "\"length_weeks\":1e30", "length_weeks outside 1 to 104"),
        ]
        for c in cases {
            let text = Self.plan { $0.replacingOccurrences(of: c.0, with: c.1) }
            XCTAssertNotEqual(text, PersonalSyncTests.plan, c.1)
            let why = PersonalSync.check(text, state: &st)
            XCTAssertTrue(why?.hasPrefix("The plan from your coach was not used: ") == true, c.1)
            XCTAssertTrue(why?.contains(c.2) == true, "\(c.1): \(why ?? "accepted")")
            XCTAssertNil(st.pending, c.1)
        }
        // The limits' own ends, null and text that is a number are fine.
        for ok in [("\"sets\":4", "\"sets\":20,\"rpe\":10,\"rir\":0,\"rest_seconds\":3600,\"duration_seconds\":null"), ("\"sets\":4", "\"sets\":\"1\""),
                   ("\"week_number\":1", "\"week_number\":104"), ("\"value\":100", "\"value\":2000"), ("\"weekday\":\"Thu\"", "\"weekday\":null")] {
            XCTAssertNil(PersonalSync.validate(try JSONParser.parse(Self.plan { $0.replacingOccurrences(of: ok.0, with: ok.1) })), ok.1)
        }
        XCTAssertNil(PersonalSync.check(PersonalSyncTests.plan, state: &st))
        XCTAssertNotNil(st.pending)
    }

    func testPlanTextIsCapped() throws {
        var st = PersonalSync.State()
        let long = String(repeating: "a", count: PersonalSync.maxText + 1), fits = String(repeating: "a", count: PersonalSync.maxText)
        for field in ["\"title\":\"Test block\"", "\"name\":\"Lower\"", "\"name\":\"Back Squat\""] {
            let key = String(field.split(separator: ":")[0])
            XCTAssertTrue(PersonalSync.check(Self.plan { $0.replacingOccurrences(of: field, with: "\(key):\"\(long)\"") }, state: &st)?
                .contains("is longer than 2000 characters") == true, field)
            XCTAssertNil(PersonalSync.validate(try JSONParser.parse(Self.plan { $0.replacingOccurrences(of: field, with: "\(key):\"\(fits)\"") })), field)
        }
        for extra in ["\"change_note\":\"\(long)\",", "\"goal\":\"\(long)\","] {
            XCTAssertNotNil(PersonalSync.check(Self.plan { $0.replacingOccurrences(of: "\"title\":", with: extra + "\"title\":") }, state: &st), extra)
        }
        XCTAssertNil(st.pending)
        // A plan over a megabyte is not read at all.
        let big = Self.plan { $0.replacingOccurrences(of: "\"title\":", with: "\"pad\":\"\(String(repeating: "x", count: PersonalSync.maxPlanBytes))\",\"title\":") }
        XCTAssertEqual(PersonalSync.check(big, state: &st), "The plan from your coach is too large to read. Nothing changed.")
        XCTAssertNil(st.pending)
        XCTAssertNil(st.lastSeenUpdatedAt)
    }

    /// A plan kept before these limits (it can no longer get in) is still laid out and shown without a trap.
    func testStoredBadPlanDoesNotTrap() throws {
        let c = RecoverFuelTests.content, r = RecoverFuelTests.records, day = TrainTests.day
        for bad in [("\"week_number\":1", "\"week_number\":4611686018427387904"), ("\"week_number\":1", "\"week_number\":1e30"),
                    ("\"week_number\":1", "\"week_number\":-9223372036854775808"), ("\"sets\":4", "\"sets\":1e30"),
                    ("\"length_weeks\":1", "\"length_weeks\":1e30"), ("\"min\":4", "\"min\":1e300"), ("\"distance_km\":5", "\"distance_km\":1e30")] {
            let p = try JSONParser.parse(Self.plan { $0.replacingOccurrences(of: bad.0, with: bad.1) }).object!
            XCTAssertNotNil(PersonalSync.validate(.object(p)), bad.1)
            let rows = PersonalSync.flatten(p, today: day.today)
            XCTAssertEqual(rows.count, 2, bad.1)
            XCTAssertTrue(rows.allSatisfy { $0.week >= 1 && $0.week <= PersonalSync.maxWeeks && Day.isValid($0.date) }, bad.1)
            XCTAssertEqual(PersonalSync.summary(p, today: day.today).count, 3, bad.1)
            var st = PersonalSync.State()
            st.pending = JSONWriter.compact(.object(p))
            XCTAssertNotNil(CoachSync.card(st), bad.1)
            // Accepted anyway (an older build's proposal): the week it writes opens on Train and in the log sheet.
            let a = PersonalSync.accept(p, previous: nil, day: day, records: r, content: c)
            var after = r
            for w in a.writes { after.set(w.key, w.value) }
            TrainOddDataTests.everyTrainPath(after)
            OddDataTests.everyTab(after)
        }
    }

    /// Every number in the made-up sample turned into one far past what an Int holds, either way.
    func testEveryStoredNumberHuge() {
        for huge in [1e30, -1e30, 9.3e18, 1e300] {
            let b = OddDataTests.bent { v in if case .number = v { return .number(JSONNumber(huge)) }; return v }
            OddDataTests.everyTab(b)
            TrainOddDataTests.everyTrainPath(b)
        }
    }

    /// Only the numbers under some names turned huge, the rest of the sample as it is: the counts a screen
    /// builds rows from (sets, levels, block lengths), where a huge one alone would be a trap or a list with no end.
    static func huge(_ v: JSONValue, under names: Set<String>, to n: Double) -> JSONValue {
        switch v {
        case .object(let o):
            var out = JSONObject()
            for m in o.members {
                if names.contains(m.key), m.value.lenientNumber != nil { out[m.key] = .number(JSONNumber(n)) }
                else if names.contains(m.key), let a = m.value.array { out[m.key] = .array(a.map { $0.lenientNumber != nil ? .number(JSONNumber(n)) : huge($0, under: names, to: n) }) }
                else { out[m.key] = huge(m.value, under: names, to: n) }
            }
            return .object(out)
        case .array(let a): return .array(a.map { huge($0, under: names, to: n) })
        default: return v
        }
    }

    func testCountsAloneHuge() {
        let sample = OddDataTests.sample
        let groups: [Set<String>] = [["sets"], ["reps", "repsPerSet", "weight", "weightPerSet", "holdSeconds"], ["levelIndex", "startLevel", "length", "lengths", "early"],
                                     ["durationMin", "distanceKm", "durationHrs", "initialSeverity", "severity", "rir", "rpe"], ["timestamp", "startedAt", "t"]]
        for names in groups {
            for n in [1e30, -1e30] {
                let b = RecordBag(sample.keys.map { ($0, Self.huge(sample[$0]!, under: names, to: n)) })
                OddDataTests.everyTab(b)
                TrainOddDataTests.everyTrainPath(b)
            }
        }
    }

    func testChangeDatesAreRealDates() throws {
        XCTAssertTrue(CoachChange.okDate("2026-06-17"))
        for d in ["2026-99-99", "2026-02-30", "2026-06-17\n", "2026-06-17 ", "2026-6-17", "", "\u{0662}\u{0660}\u{0662}\u{0666}-06-17"] {
            XCTAssertFalse(CoachChange.okDate(d), d.debugDescription)
        }
        XCTAssertFalse(CoachChange.okDate(nil))
        for d in ["2026-99-99", "2026-06-17\\n"] {
            let row = try JSONParser.parse(#"{"id":"c1","type":"body_metrics","payload":{"date":"\#(d)","weight_kg":80}}"#).object!
            let c = CoachChange.build(row, records: RecordBag(), today: "2026-06-17", nowMs: 1_781_680_000_000)
            XCTAssertEqual(c.bad, "Needs a date and a weight between 30 and 300 kg", d)
            XCTAssertTrue(c.writes.isEmpty, d)
            let meal = try JSONParser.parse(#"{"id":"c2","type":"fuel_log","payload":{"date":"\#(d)","meals":[{"name":"Rice","calories":400}]}}"#).object!
            let m = CoachChange.build(meal, records: RecordBag(), today: "2026-06-17", nowMs: 1_781_680_000_000)
            XCTAssertEqual(m.bad, "Needs a date", d)
            XCTAssertTrue(m.writes.isEmpty, d)
        }
        // An injury with a date that is no date starts today, as before.
        let inj = try JSONParser.parse(#"{"id":"c3","type":"injury_add","payload":{"part":"Knee","severity":4,"date":"2026-99-99"}}"#).object!
        let i = CoachChange.build(inj, records: RecordBag(), today: "2026-06-17", nowMs: 1_781_680_000_000)
        XCTAssertNil(i.bad)
        XCTAssertEqual(i.writes.first?.value?.object?.string("date"), "2026-06-17")
    }

    func testChangesKeptAreCapped() throws {
        func row(_ id: String, note: String = "Eat more", pad: Int = 0) -> JSONObject {
            JSONObject([("id", .string(id)), ("type", .string("fuel_targets")), ("note", .string(note)),
                        ("payload", .object(JSONObject([("calories", .number(2600)), ("pad", .string(String(repeating: "x", count: pad)))])))])
        }
        let long = String(repeating: "n", count: 5000)
        let kept = try JSONParser.parse(CoachChange.keep([row("a"), row("b", note: long), row("c", pad: 70_000), row("d")], answered: ["a"])).array!.compactMap(\.object)
        XCTAssertEqual(kept.map { $0.string("id") }, ["b", "d"], "an answered one and one too big to be a change are left out")
        XCTAssertEqual(kept[0].string("note")?.count, PersonalSync.maxText)
        XCTAssertEqual(kept[1].string("note"), "Eat more")
        let many = (0..<40).map { row("r\($0)") }
        XCTAssertEqual(try JSONParser.parse(CoachChange.keep(many, answered: [])).array?.count, 20)
        XCTAssertEqual(CoachChange.keep([], answered: []), "[]")
        // A note kept by an older build is cut where it is shown too.
        let c = CoachChange.build(row("z", note: long), records: RecordBag(), today: "2026-06-17", nowMs: 1_781_680_000_000)
        XCTAssertEqual(c.note.count, PersonalSync.maxText)
    }

    func testUndoCopyAndRestoreLimits() {
        let now = Date(timeIntervalSince1970: 1_781_680_000)
        XCTAssertFalse(RestoreUndo.expired(writtenAt: now.addingTimeInterval(-6.9 * 86_400), now: now))
        XCTAssertTrue(RestoreUndo.expired(writtenAt: now.addingTimeInterval(-7.1 * 86_400), now: now))
        XCTAssertTrue(RestoreUndo.expired(writtenAt: nil, now: now))
        XCTAssertFalse(RestoreUndo.expired(writtenAt: now.addingTimeInterval(3600), now: now), "a clock set back keeps it")
        XCTAssertFalse(RestoreUndo.refuses(bytes: 50_000_000))
        XCTAssertTrue(RestoreUndo.refuses(bytes: 50_000_001))
        XCTAssertFalse(RestoreUndo.refuses(bytes: nil))
        XCTAssertFalse(RestoreUndo.refuses(bytes: 0))
        XCTAssertTrue(RestoreUndo.isExportLeftover("uptempo-backup-2026-06-17.json"))
        for other in ["restore-undo.json", "uptempo-backup-2026-06-17.json.tmp", "backup.json", "my-uptempo-backup-1.json"] {
            XCTAssertFalse(RestoreUndo.isExportLeftover(other), other)
        }
    }
}
