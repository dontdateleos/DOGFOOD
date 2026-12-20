import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The native shell's arithmetic (NativeShell.swift), on made-up sessions and the made-up sample
   at the web reference shots' moment (2026-06-17 07:30 Brisbane). Expected values are the web's
   own sums (healthWorkouts.plan, liveSessionSet, bedtimeRemindAt, scheduleWeekRecap,
   pushChargeToWidget) worked by hand. */
final class NativeShellTests: XCTestCase {
    static let records = RecoverFuelTests.records
    static let content = RecoverFuelTests.content
    static let day = TrainTests.day

    func obj(_ s: String) -> JSONObject { try! JSONParser.parse(s).object! }

    // MARK: Apple Health workouts

    func testWorkoutPlanForEachKind() {
        let end = 1_781_472_600_000.0
        // A lift with 12 sets and no duration: 30 min, (5 - 1) x 80 kg x 0.5 h = 160 kcal.
        let lift = obj(#"{"type":"strength","date":"2026-06-15","timestamp":\#(JS.str(end)),"exercises":[{"sets":4},{"sets":"5"},{"repsPerSet":[8,8,8]}]}"#)
        XCTAssertEqual(HealthWorkout.plan(key: "training:a", session: lift, kg: 80),
                       .init(id: "training:a", kind: "strength", startMs: end - 30 * 60000, endMs: end, kcal: 160, km: 0))
        // startedAt is kept when it is plausible (within 1.5 x the duration plus ten minutes).
        var started = lift; started["startedAt"] = .number(end - 40 * 60000)
        XCTAssertEqual(HealthWorkout.plan(key: "k", session: started, kg: 80)?.startMs, end - 40 * 60000)
        started["startedAt"] = .number(end - 120 * 60000)
        XCTAssertEqual(HealthWorkout.plan(key: "k", session: started, kg: 80)?.startMs, end - 30 * 60000)
        // A run: 8.456 km, no duration: 51 min; calories from distance, 8.456 x 70 x 0.95.
        let run = obj(#"{"type":"run","timestamp":\#(JS.str(end)),"distanceKm":"8.456"}"#)
        let w = HealthWorkout.plan(key: "r", session: run, kg: 70)!
        XCTAssertEqual(w.kind, "run"); XCTAssertEqual(w.startMs, end - 51 * 60000)
        XCTAssertEqual(w.kcal, 562); XCTAssertEqual(w.km, 8.46)
        // Mobility from hold seconds: 600 s -> 15 min; a weight out of range counts as 75 kg.
        let mob = obj(#"{"type":"mobility","timestamp":\#(JS.str(end)),"totalHoldSeconds":600}"#)
        XCTAssertEqual(HealthWorkout.plan(key: "m", session: mob, kg: 20)?.kcal, JS.round(1.5 * 75 * 0.25))
        XCTAssertEqual(HealthWorkout.plan(key: "m", session: mob, kg: 20)?.startMs, end - 15 * 60000)
        // Conditioning and the rest.
        XCTAssertEqual(HealthWorkout.kind(obj(#"{"type":"Metcon"}"#)), "conditioning")
        XCTAssertEqual(HealthWorkout.kind(obj(#"{"type":"bike"}"#)), "cycle")
        XCTAssertEqual(HealthWorkout.plan(key: "x", session: obj(#"{"type":"yoga","timestamp":\#(JS.str(end))}"#), kg: 75)?.startMs, end - 20 * 60000)
    }

    func testWhatNeverGoesToHealth() {
        let end = 1_781_472_600_000.0
        for s in [#"{"type":"run","source":"Apple Health","timestamp":\#(JS.str(end)),"distanceKm":5}"#,
                  #"{"type":"run","healthStart":1,"timestamp":\#(JS.str(end)),"distanceKm":5}"#,
                  #"{"type":"strength","timestamp":\#(JS.str(end)),"exercises":[]}"#,          // no sets
                  #"{"type":"run","timestamp":\#(JS.str(end))}"#,                               // no distance
                  #"{"type":"mobility","timestamp":\#(JS.str(end))}"#,                          // nothing held
                  #"{"type":"strength","exercises":[{"sets":3}]}"#,                              // no time
                  #"{"type":"run","timestamp":\#(JS.str(end)),"durationMin":400}"#] {           // too long
            XCTAssertNil(HealthWorkout.plan(key: "k", session: obj(s), kg: 75), s)
        }
        // Old history is not back-filled, and the switch turns it all off.
        let rec = RecordBag([("training:2026-05-01:a", .object(obj(#"{"type":"run","date":"2026-05-01","timestamp":\#(JS.str(end)),"distanceKm":5}"#)))])
        XCTAssertNil(HealthWorkout.workout(key: "training:2026-05-01:a", records: rec, today: "2026-06-17"))
        XCTAssertTrue(HealthWorkout.on(rec))
        XCTAssertFalse(HealthWorkout.on(RecordBag([("settings:healthWrite", .object(JSONObject([("__raw", .string("off"))])))])))
        XCTAssertEqual(HealthWorkout.deletesToSend(["a", "b", "c"]), ["a", "b", "c"])
        XCTAssertEqual(HealthWorkout.deletesToSend(["a", "b", "c", "d"]), [])
    }

    func testTheSampleSessionsThatGoToHealth() {
        let sent = Self.records.keys(prefix: "training:").compactMap { HealthWorkout.workout(key: $0, records: Self.records, today: Self.day.today) }
        XCTAssertEqual(sent.map(\.id), ["training:2026-06-04:s13", "training:2026-06-06:s11", "training:2026-06-07:r10",
                                        "training:2026-06-13:m1", "training:2026-06-15:1781472600000"])
        // Heart rate is looked for only on the last three days' sessions logged here, none of them runs.
        let due = HealthWorkout.heartRateDue(records: Self.records, today: Self.day.today, nowMs: Self.day.nowMs)
        XCTAssertEqual(due.map(\.id), ["training:2026-06-15:1781472600000"])
        let s = obj(#"{"type":"strength","hrTries":2}"#)
        XCTAssertEqual(JSONWriter.compact(.object(HealthWorkout.withHeartRate(s, n: 3, avg: 120, max: 150))), #"{"type":"strength","hrTries":3}"#)
        XCTAssertEqual(JSONWriter.compact(.object(HealthWorkout.withHeartRate(s, n: 40, avg: 121, max: 162))), #"{"type":"strength","avgHR":121,"maxHR":162}"#)
    }

    // MARK: the lock screen

    func testLiveSessionLines() {
        let sets: [(reps: Double?, weight: Double?, done: Bool)] = [(8, 60, true), (8, 62.5, false), (6, nil, false)]
        XCTAssertEqual(LiveSessionText.set(name: "Back squat", index: 0, sets: sets),
                       .init(exercise: "Back squat", detail: "Set 1 of 3 \u{00B7} 60 kg \u{00D7} 8", next: "Next \u{00B7} 62.5 kg \u{00D7} 8"))
        XCTAssertEqual(LiveSessionText.set(name: "Back squat", index: 1, sets: sets)?.next, "Next \u{00B7} 6 reps")
        XCTAssertEqual(LiveSessionText.set(name: "", index: 2, sets: sets),
                       .init(exercise: "Set", detail: "Set 3 of 3 \u{00B7} 6 reps", next: "Last set of this lift"))
        XCTAssertNil(LiveSessionText.set(name: "x", index: 3, sets: sets))
    }

    // MARK: reminders and links

    func testReminderTimes() {
        let tz = TimeZone(identifier: "Australia/Brisbane")!
        // Wednesday 2026-06-17 07:30 -> Sunday 21 June 19:00 Brisbane (09:00 UTC).
        XCTAssertEqual(ReminderTimes.weekRecap(nowMs: Self.day.nowMs, timeZone: tz), 1_782_032_400_000)
        // On Sunday after 19:00 it is the next Sunday.
        XCTAssertEqual(ReminderTimes.weekRecap(nowMs: 1_782_032_400_000, timeZone: tz), 1_782_032_400_000 + 7 * 86_400_000)
        XCTAssertEqual(ReminderTimes.weekRecap(nowMs: 1_782_032_400_000 - 1, timeZone: tz), 1_782_032_400_000)
        XCTAssertEqual(Self.day.midnightMs("2026-06-17"), 1_781_618_400_000)
        // The sample has the Sunday recap switched off and the bedtime reminder on.
        XCTAssertFalse(ReminderTimes.weekRecapOn(Self.records))
        XCTAssertTrue(ReminderTimes.weekRecapOn(RecordBag()))
        XCTAssertTrue(ReminderTimes.bedtimeOn(Self.records))
        XCTAssertFalse(ReminderTimes.bedtimeOn(RecordBag([("settings:bedtimeReminder", .object(obj(#"{"on":false}"#)))])))
    }

    func testDeepLinks() {
        XCTAssertEqual(DeepLink(scheme: "dogfood", host: "session"), .session)
        XCTAssertEqual(DeepLink(scheme: "dogfood", host: "review"), .review)
        XCTAssertEqual(DeepLink(scheme: "dogfood", host: "recover"), .recover)
        XCTAssertEqual(DeepLink(scheme: "dogfood", host: nil), .today)
        XCTAssertEqual(DeepLink(scheme: "dogfood", host: "anything"), .today)
        XCTAssertNil(DeepLink(scheme: "https", host: "today"))
    }

    // MARK: the widget

    func testWidgetSnapshotOnTheSample() {
        let r = Readings(day: Self.day, records: Self.records, content: Self.content)
        // Not 14 scored nights with a hard day tomorrow in the sample: no bedtime line.
        XCTAssertNil(BedtimeAdvice(day: Self.day, records: Self.records, sr: r.sr))
        let snap = WidgetSnapshot.build(r, bedtime: nil)
        // The day's line: waking at 07:00 on 12, flat to now (nothing spent).
        let wakeMin = Int((Self.day.midnightMs("2026-06-17") + 7 * 3_600_000) / 60000)
        let nowMin = Int(JS.round(max(Self.day.nowMs, Self.day.midnightMs("2026-06-17") + 7 * 3_600_000 + 60000) / 60000))
        let lineText = "\(wakeMin),12,\(nowMin),12"
        // Charge 12, nothing spent; the long day starts 12 h after a 07:00 wake (19:00 Brisbane);
        // today's full-body session is still to do, priced at the typical 13.
        XCTAssertEqual(JSONWriter.compact(.object(snap)),
                       #"{"day":"2026-06-17","charge":12,"base":12,"start":12,"drain":"","session":"Full body","longFrom":1781686800000,"longMax":6,"nextLabel":"Lift","nextCost":13,"link":"session","bedtimeFrom":1781686800000,"bedAt":\#(wakeMin + 960),"line":[\#(lineText)]}"#)
        // A day with no reading sends only the day.
        let none = WidgetSnapshot.build(Readings(day: Self.day, records: RecordBag(), content: Self.content), bedtime: nil)
        XCTAssertEqual(JSONWriter.compact(.object(none)), #"{"day":"2026-06-17"}"#)
    }

    func testWidgetSaysSampleDataIsOn() {
        var recs = Self.records
        recs.set(SampleData.flag, .string("1"))
        let snap = WidgetSnapshot.build(Readings(day: Self.day, records: recs, content: Self.content), bedtime: nil)
        XCTAssertEqual(JSONWriter.compact(.object(snap)), #"{"day":"2026-06-17","sample":true}"#)
    }

    func testWidgetDayEndsAtUsualBedtime() {
        // Made up: bed at 22:30, 23:10 and 00:20 (late, not early) on the last three nights; the median is 23:10.
        let rec = RecordBag([("entry:2026-06-17", .object(obj(#"{"bedClock":"22:30"}"#))),
                             ("entry:2026-06-16", .object(obj(#"{"bedClock":"23:10"}"#))),
                             ("entry:2026-06-15", .object(obj(#"{"bedClock":"00:20"}"#)))])
        let mid = Self.day.midnightMs("2026-06-17"), wake = mid + 7 * 3_600_000
        XCTAssertEqual(WidgetSnapshot.bedAt(rec, day: Self.day, wakeMs: wake), mid + (23 * 60 + 10) * 60_000)
        // Fewer than three nights: sixteen hours after waking.
        XCTAssertEqual(WidgetSnapshot.bedAt(RecordBag(), day: Self.day, wakeMs: wake), wake + 16 * 3_600_000)
    }

    func testWidgetLineDropsAtSessions() {
        // Made up: woke on 80 at 06:00, 10 points of steady drain, a lift at 09:00 for 12; now 12:00.
        let wake = 1_000_000_000_000.0, h = 3_600_000.0
        let ch = Charge.Result(charge: 58, start: 80, spent: 22,
                               parts: [Charge.Part(label: "day", pts: 10), Charge.Part(label: "lift", pts: 12, at: wake + 3 * h),
                                       Charge.Part(label: "long day", pts: 4)], drainFactor: 1)
        let l = WidgetSnapshot.line(ch, wakeMs: wake, nowMs: wake + 6 * h)
        XCTAssertEqual(l.map { $0.ms }, [wake, wake + 3 * h, wake + 3 * h + 40 * 60_000, wake + 6 * h])
        XCTAssertEqual(l.map { JS.round($0.v) }, [80, 75, 62, 58])
        // Before waking or with nothing spent: flat from wake.
        let flat = WidgetSnapshot.line(Charge.Result(charge: 70, start: 70, spent: 0, parts: [], drainFactor: 1), wakeMs: wake, nowMs: wake - h)
        XCTAssertEqual(flat.map { $0.v }, [70, 70])
    }

    func testBedtimeAdviceBeforeAHardDay() {
        // Made up: 20 nights of 7.5 h waking at 06:30 (40 min awake each night), each scoring 60 + 10 x (h - 7),
        // and a lift planned tomorrow.
        var pairs: [(key: String, value: JSONValue)] = [("weekplan:2026-06-18:am", .object(obj(#"{"type":"strength","details":{"workoutTag":"upper"}}"#)))]
        var series: [String: Double] = [:]
        for i in 1...20 {
            let d = Day.shift("2026-06-17", -i), h = i % 2 == 0 ? 7.0 : 8.0
            pairs.append(("entry:\(d)", .object(obj(#"{"durationHrs":\#(JS.str(h)),"wakeClock":"06:30","bedClock":"\#(h == 7 ? "22:50" : "21:50")"}"#))))
            series[d] = 60 + 10 * (h - 7)
        }
        let rec = RecordBag(pairs)
        var sr = Readiness.compute(asOf: "2026-06-17", SignalInputs(today: "2026-06-17", library: Self.content.library))
        sr.available = true; sr.shownSeries = series
        let a = BedtimeAdvice(day: Self.day, records: rec, sr: sr)!
        // Best quarter of mornings came after 8 h; 40 min awake each night; 06:30 - 8 h - 40 min = 21:50.
        XCTAssertEqual(a.need, 8); XCTAssertEqual(a.overhead, 40)
        XCTAssertEqual(a.bed, "21:50"); XCTAssertEqual(a.wake, "06:30"); XCTAssertEqual(a.pred, 70)
        XCTAssertEqual(a.kind, "lift"); XCTAssertEqual(a.title, "Upper body")
        XCTAssertEqual(ReminderTimes.bedtime(a, day: Self.day), Self.day.midnightMs("2026-06-17") + (21 * 60 + 50 - 30) * 60000)
        XCTAssertEqual(ReminderTimes.bedtimeText(a).title, "Bed by 21:50")
        XCTAssertEqual(ReminderTimes.bedtimeText(a).body, "Tomorrow is Upper body. A night like that has you waking near 70.")
        let snap = WidgetSnapshot.build(Readings(day: Self.day, records: Self.records, content: Self.content), bedtime: a)
        XCTAssertEqual(snap["bedtime"], .string("Bed by 21:50 for tomorrow\u{2019}s lift"))
        // The note on Train: nothing before 19:00, the offer at 20:00, none once it is on or bedtime has passed.
        let mid = Self.day.midnightMs("2026-06-17")
        XCTAssertNil(BedtimeNote(a, day: Self.day, nowMs: mid + 18 * 3_600_000, records: rec))
        let n = BedtimeNote(a, day: Self.day, nowMs: mid + 20 * 3_600_000, records: rec)!
        XCTAssertEqual(n.time, "Bed by 21:50"); XCTAssertEqual(n.forecast, "wake near 70"); XCTAssertEqual(n.remindAt, "21:20")
        XCTAssertEqual(n.text, "Tomorrow is Upper body. You need about 8 h asleep, you usually wake at 06:30 and spend about 40 min of the night awake.")
        var on = rec; on.set(ReminderTimes.bedtimeKey, .object(obj(#"{"on":true}"#)))
        XCTAssertNil(BedtimeNote(a, day: Self.day, nowMs: mid + 20 * 3_600_000, records: on)!.remindAt)
        let late = BedtimeNote(a, day: Self.day, nowMs: mid + 22 * 3_600_000, records: rec)!
        XCTAssertEqual(late.time, "Past 21:50"); XCTAssertNil(late.remindAt); XCTAssertTrue(late.text.hasSuffix(" Sooner is still better than later."))
    }

    /// Made-up plan: lift today and tomorrow (tomorrow two sessions), rest the day after, a run on day 3 already done.
    func testWorkoutReminders() {
        let d = Self.day, t = d.today
        var rec = RecordBag([
            ("weekplan:\(t):am", .object(obj(#"{"type":"strength","details":{"workoutTag":"upper"}}"#))),
            ("weekplan:\(Day.shift(t, 1)):am", .object(obj(#"{"type":"strength","details":{"workoutTag":"lower"}}"#))),
            ("weekplan:\(Day.shift(t, 1)):pm", .object(obj(#"{"type":"run","details":{"runType":"easy"}}"#))),
            ("weekplan:\(Day.shift(t, 2)):am", .object(obj(#"{"type":"rest"}"#))),
            ("weekplan:\(Day.shift(t, 3)):am", .object(obj(#"{"type":"run","details":{"runType":"tempo"}}"#))),
            ("training:\(Day.shift(t, 3)):1", .object(obj(#"{"type":"run"}"#))),
        ])
        XCTAssertEqual(ReminderTimes.workouts(rec, day: d), [])
        rec.set("settings:workoutReminders", .string("1"))
        let n = ReminderTimes.workouts(rec, day: d)
        let todayAt = d.midnightMs(t) + 7 * 3_600_000
        // Today's only if 7:00 is still ahead; tomorrow's names both.
        XCTAssertEqual(n.map(\.id), (todayAt > d.nowMs ? ["workout:\(t)"] : []) + ["workout:\(Day.shift(t, 1))"])
        XCTAssertEqual(n.last?.title, "Lower body and Easy run today")
        XCTAssertEqual(n.last?.atMs, d.midnightMs(Day.shift(t, 1)) + 7 * 3_600_000)
        XCTAssertEqual(ReminderTimes.workoutIds(d).count, 9)
    }
}
