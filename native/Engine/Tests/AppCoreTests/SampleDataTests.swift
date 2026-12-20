import XCTest
@testable import AppCore
import Engine
import StoreCore

/* Try with sample data (SampleData) on the made-up sample (spec/backup-sample.json) and made-up
   records: the move to this week, the keys left out, Clear, and the flag keeping the sample away
   from the account backup, Apple Health and the reminders. */
final class SampleDataTests: XCTestCase {
    static let file = try! BackupFile(contentsOf: TrainTests.root.appendingPathComponent("spec/backup-sample.json"))
    func obj(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    func raw(_ s: String) -> JSONValue { .object(JSONObject([("__raw", .string(s))])) }

    func testShiftIsWholeWeeksEndingByToday() {
        XCTAssertEqual(SampleData.lastDay(Self.file), "2026-06-17")
        XCTAssertEqual(SampleData.shiftDays(lastDay: "2026-06-17", today: "2026-06-17"), 0)
        XCTAssertEqual(SampleData.shiftDays(lastDay: "2026-06-17", today: "2026-06-23"), 0)
        XCTAssertEqual(SampleData.shiftDays(lastDay: "2026-06-17", today: "2026-06-24"), 7)
        XCTAssertEqual(SampleData.shiftDays(lastDay: "2026-06-17", today: "2026-12-20"), 182)   // 26 weeks: Wed 16 Dec
    }

    func testTextKeysAndValues() {
        XCTAssertEqual(SampleData.shift(text: "workout:2026-06-15:", days: 7), "workout:2026-06-22:")
        XCTAssertEqual(SampleData.shift(text: "2026-06-16T21:30:00.000Z", days: 182), "2026-12-15T21:30:00.000Z")
        XCTAssertEqual(SampleData.shift(text: "2026.11.30.341", days: 7), "2026.11.30.341")        // a version, not a date
        XCTAssertEqual(SampleData.shift(text: "12026-06-150", days: 7), "12026-06-150")            // inside a longer number
        XCTAssertEqual(SampleData.shift(text: "2026-13-40", days: 7), "2026-13-40")
        XCTAssertEqual(SampleData.shift(key: "training:2026-06-14:1781386200000", days: 7), "training:2026-06-21:1781991000000")
        XCTAssertEqual(SampleData.shift(key: "injury:1778189400000", days: 1), "injury:1778275800000")
        XCTAssertEqual(SampleData.shift(key: "weekplan:2026-06-17:am", days: 7), "weekplan:2026-06-24:am")
        let v = SampleData.shift(value: obj(#"{"date":"2026-06-17","at":1781644800000,"kg":107.5,"year":1990,"id":"1778189400000","by":{"2026-05-18":{"on":"2026-06-08"}},"l":[{"d":"2026-06-01"}]}"#), days: 7)
        XCTAssertEqual(JSONWriter.compact(v), #"{"date":"2026-06-24","at":1782249600000,"kg":107.5,"year":1990,"id":"1778794200000","by":{"2026-05-25":{"on":"2026-06-15"}},"l":[{"d":"2026-06-08"}]}"#)
    }

    func testRebasedSampleEndsThisWeek() {
        let today = "2026-12-20"   // a Sunday
        let f = SampleData.rebased(Self.file, today: today)
        let recs = RecordBag(file: f)
        XCTAssertTrue(SampleData.isOn(recs))
        // No date from June is left in a key, and none of the sample's keys clash.
        XCTAssertFalse(f.keys.contains { $0.contains("2026-06-") })
        // The last night moved 26 weeks (Wed 16 Dec), the nights after it filled from a week before.
        XCTAssertEqual(recs.object("entry:2026-12-16")?.string("date"), "2026-12-16")
        for d in ["2026-12-17", "2026-12-18", "2026-12-19", "2026-12-20"] {
            let o = recs.object("entry:" + d)
            XCTAssertEqual(o?.string("date"), d)
            XCTAssertEqual(o?["durationHrs"], recs.object("entry:" + Day.shift(d, -7))?["durationHrs"])
        }
        XCTAssertNil(recs["entry:2026-12-21"])
        // Weekdays kept: the week's metadata on Mondays, the plan on the same days, the block's anchor a Monday.
        for k in recs.keys(prefix: "weekmeta:") { XCTAssertEqual(Day.weekdayMon0(String(k.dropFirst(9))), 0, k) }
        XCTAssertNotNil(recs["weekplan:2026-12-16:am"])
        XCTAssertNotNil(recs["weekplan:2026-12-21:am"])
        XCTAssertEqual(recs.object("settings:blockConfig")?.string("anchor"), "2026-10-19")
        XCTAssertEqual(Day.weekdayMon0("2026-10-19"), 0)
        // Times move with the dates: the 15 Jun session's key and timestamp say 14 Dec.
        let s = recs.keys(prefix: "training:2026-12-14:")
        XCTAssertEqual(s.count, 1)
        let ts = recs.object(s[0])?["timestamp"].flatMap { if case .number(let n) = $0 { return n.double } else { return nil } }
        XCTAssertEqual(s[0], "training:2026-12-14:" + String(Int64(ts ?? 0)))
        XCTAssertEqual(CloudBackup.iso(ts ?? 0).prefix(10), "2026-12-13")      // 07:30 Brisbane is the evening before in UTC
        // An injury's id is its key's time.
        for k in recs.keys(prefix: "injury:") { XCTAssertEqual(recs.object(k)?.string("id"), String(k.dropFirst(7))) }
    }

    func testPhoneStateLeftOut() {
        let f = SampleData.rebased(Self.file, today: "2026-12-20")
        for k in ["bk:meta", "bk:ts", "sync:state", "studio:mode", "eyes:calm", "testdata:seeded", "installKey",
                  "settings:disclaimer", "settings:workoutReminders", "settings:bedtimeReminder", "settings:appleHealthSync",
                  "settings:nativeHealth", "settings:healthWrite", "settings:haptics", "appearance:textScale", "settings:updateValidator"] {
            XCTAssertNil(f[k], k)
        }
        XCTAssertNotNil(f["settings:trainingSetup"])
        XCTAssertNotNil(f["masthead"])
    }

    func testOfferedOnlyOnAnEmptyFirstRun() {
        XCTAssertTrue(SampleData.offered(RecordBag()))
        // This phone's own settings are not data.
        XCTAssertTrue(SampleData.offered(RecordBag([(key: "settings:disclaimer", value: raw("1")), (key: "studio:mode", value: raw("black"))])))
        XCTAssertFalse(SampleData.offered(RecordBag([(key: "entry:2026-12-19", value: obj(#"{"date":"2026-12-19","durationHrs":7}"#))])))
        XCTAssertFalse(SampleData.offered(RecordBag(file: SampleData.rebased(Self.file, today: "2026-12-20"))))
    }

    func testClearTakesEverythingButThePhonesOwn() {
        var recs = RecordBag(file: SampleData.rebased(Self.file, today: "2026-12-20"))
        recs.set("settings:disclaimer", raw("1"))
        recs.set("studio:mode", raw("black"))
        recs.set("appearance:textScale", .number(1.1))
        recs.set("logdraft:2026-12-20:am", obj(#"{"rows":[]}"#))            // logged on top of the sample
        for w in SampleData.clearWrites(recs) { recs.set(w.key, w.value) }
        XCTAssertEqual(Set(recs.keys), ["settings:disclaimer", "studio:mode", "appearance:textScale"])
        XCTAssertFalse(SampleData.isOn(recs))
        XCTAssertTrue(SampleData.offered(recs))
    }

    func testFlagNeverSyncsAndBackupNotesNothing() {
        XCTAssertFalse(CloudBackup.synced(SampleData.flag))
        let empty = RecordBag()
        let sample = RecordBag(file: SampleData.rebased(Self.file, today: "2026-12-20"))
        XCTAssertTrue(CloudBackup.paused(sample))
        XCTAssertFalse(CloudBackup.paused(empty))
        var st = CloudBackup.State()
        // Loading it, changing it, clearing it: nothing is noted, so nothing is pushed or deleted.
        st.note(sample.keys, before: empty, after: sample, nowMs: 1000)
        var changed = sample; changed.set("entry:2026-12-20", obj(#"{"date":"2026-12-20","durationHrs":5}"#))
        st.note(["entry:2026-12-20"], before: sample, after: changed, nowMs: 2000)
        var cleared = changed
        for w in SampleData.clearWrites(changed) { cleared.set(w.key, w.value) }
        st.note(changed.keys, before: changed, after: cleared, nowMs: 3000)
        XCTAssertEqual(st.ts, [:])
        XCTAssertTrue(st.dirtyRows(cleared, uid: "u-1", nowMs: 4000).isEmpty)
        // A real change after it is noted as usual.
        var real = cleared; real.set("entry:2026-12-20", obj(#"{"date":"2026-12-20","durationHrs":7}"#))
        st.note(["entry:2026-12-20"], before: cleared, after: real, nowMs: 5000)
        XCTAssertEqual(st.ts, ["entry:2026-12-20": .init(5000, false)])
    }

    func testNoHealthNoRemindersNoLowChargeFromSample() {
        var recs = RecordBag(file: SampleData.rebased(Self.file, today: "2026-12-20"))
        recs.set("settings:workoutReminders", .number(1))
        recs.set(ReminderTimes.bedtimeKey, obj(#"{"on":true,"at":1}"#))
        XCTAssertFalse(HealthWorkout.on(recs))
        XCTAssertFalse(LowChargeMorning.isOn(recs))
        XCTAssertFalse(ReminderTimes.workoutOn(recs))
        XCTAssertFalse(ReminderTimes.bedtimeOn(recs))
        XCTAssertFalse(ReminderTimes.weekRecapOn(recs))
        recs.set(SampleData.flag, nil)
        XCTAssertTrue(HealthWorkout.on(recs))
        XCTAssertTrue(LowChargeMorning.isOn(recs))
        XCTAssertTrue(ReminderTimes.workoutOn(recs))
        XCTAssertTrue(ReminderTimes.bedtimeOn(recs))
    }
}
