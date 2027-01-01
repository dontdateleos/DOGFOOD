import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* Settings › Phone and watch › Coach with made-up data: the key's words and list, when the summary goes (and that the
   sample demo never goes), the bookkeeping, and the coach's change proposals. */
final class CoachTests: XCTestCase {
    static let day = AppDay(today: "2026-06-17", nowMs: 1_781_680_000_000, timeZone: TimeZone(identifier: "Australia/Brisbane")!)

    func testScopeWords() {
        XCTAssertEqual(CoachKey.Scope.read.choice, "Read my data and send plans")
        XCTAssertEqual(CoachKey.Scope.write.choice, "Send plans only")
        XCTAssertEqual(CoachKey.Scope.read.rawValue, "read")
        XCTAssertEqual(CoachKey.Scope.write.rawValue, "write")
        XCTAssertEqual(CoachKey.pasteLine(.read), "Paste this into your coach. Anyone with it can read your summary.")
        XCTAssertTrue(CoachKey.notEncrypted.contains("unencrypted"))
        XCTAssertEqual(SettingsScreen(records: RecordBag()).rows("devices").first { $0.id == "coach" }?.title, "Coach")
    }

    func testKeysListAndRaw() throws {
        let rows = try JSONParser.parse("""
        [{"id":"k1","scope":"read","label":"coach (plans + data)","created_at":"2026-06-17T01:05:28.123456+00:00","last_used_at":null,"revoked":false},
         {"id":"k2","scope":"write","label":"coach (plans)","created_at":"2026-06-10T01:00:00+00:00","last_used_at":"2026-06-16T03:00:00+00:00","revoked":false},
         {"id":"k3","scope":"read","created_at":"2026-06-01T01:00:00+00:00","revoked":true}]
        """)
        let keys = CoachKey.keys(rows)
        XCTAssertEqual(keys.map(\.id), ["k1", "k2"])
        XCTAssertTrue(CoachKey.hasRead(keys))
        XCTAssertFalse(CoachKey.hasRead(Array(keys.dropFirst())))
        XCTAssertEqual(CoachKey.sub(keys[0], day: Self.day), "Made today \u{00B7} never used")
        XCTAssertEqual(CoachKey.sub(keys[1], day: Self.day), "Made 10 Jun \u{00B7} used yesterday")
        XCTAssertEqual(CoachKey.raw(.string("dfk_abc123")), "dfk_abc123")
        XCTAssertNil(CoachKey.raw(.string("nope")))
        // The RPC answers with a bare JSON string.
        XCTAssertEqual(CoachKey.raw(try JSONParser.parse(bytes: Array(#""dfk_0a1b""#.utf8))), "dfk_0a1b")
        let r = CoachKey.instructions(raw: "dfk_x", scope: .read, url: "https://example.test/", apiKey: "pub_1")
        XCTAssertTrue(r.contains("https://example.test/rest/v1/rpc/read_export"))
        XCTAssertTrue(r.contains("\"p_token\":\"dfk_x\""))
        XCTAssertFalse(CoachKey.instructions(raw: "dfk_x", scope: .write, url: "https://example.test", apiKey: "pub_1").contains("read_export"))
    }

    func testExportRule() {
        XCTAssertTrue(CoachSync.touchesExport(["training:2026-06-17:am"]))
        XCTAssertTrue(CoachSync.touchesExport(["settings:fuelTarget"]))
        XCTAssertFalse(CoachSync.touchesExport(["studio:mode"]))
        // The summary says what was planned against what was done, so a changed plan is news too.
        XCTAssertTrue(CoachSync.touchesExport(["weekplan:2026-06-18:am"]))
        var d = CoachSync.Debounce()
        XCTAssertFalse(d.due(nowMs: 0))
        d.note(nowMs: 1000)
        XCTAssertFalse(d.due(nowMs: 9000))
        d.note(nowMs: 9000)            // another change moves it on
        XCTAssertFalse(d.due(nowMs: 12_000))
        XCTAssertTrue(d.due(nowMs: 19_000))
        d.sent()
        XCTAssertFalse(d.due(nowMs: 99_000))
    }

    func testNothingGoesWithoutReadKeyOrInSampleMode() {
        let recs = RecoverFuelTests.records, c = RecoverFuelTests.content
        let st = PersonalSync.State()
        XCTAssertNotNil(CoachSync.export(signedIn: true, readKey: true, state: st, day: TrainTests.day, records: recs, content: c, nowISO: "x"))
        XCTAssertNil(CoachSync.export(signedIn: true, readKey: false, state: st, day: TrainTests.day, records: recs, content: c, nowISO: "x"))
        XCTAssertNil(CoachSync.export(signedIn: false, readKey: true, state: st, day: TrainTests.day, records: recs, content: c, nowISO: "x"))
        var sample = recs
        sample.set("settings:sampleMode", .string("on"))
        XCTAssertNil(CoachSync.export(signedIn: true, readKey: true, state: st, day: TrainTests.day, records: sample, content: c, nowISO: "x"))
        sample.set("settings:sampleMode", .bool(true))
        XCTAssertNil(CoachSync.export(signedIn: true, readKey: true, state: st, day: TrainTests.day, records: sample, content: c, nowISO: "x"))
        sample.set("settings:sampleMode", .string("off"))
        XCTAssertNotNil(CoachSync.export(signedIn: true, readKey: true, state: st, day: TrainTests.day, records: sample, content: c, nowISO: "x"))
    }

    func testSameSummaryNotSentTwice() {
        let a = CoachSync.export(signedIn: true, readKey: true, state: .init(), day: TrainTests.day, records: RecoverFuelTests.records,
                                 content: RecoverFuelTests.content, nowISO: "2026-06-17T07:30:00Z")!
        let b = CoachSync.export(signedIn: true, readKey: true, state: .init(), day: TrainTests.day, records: RecoverFuelTests.records,
                                 content: RecoverFuelTests.content, nowISO: "2026-06-17T07:31:00Z")!
        var st = PersonalSync.State()
        XCTAssertTrue(CoachSync.needsSend(a, state: st))
        st.lastExportPrint = CoachSync.fingerprint(a)
        XCTAssertFalse(CoachSync.needsSend(b, state: st))
        XCTAssertTrue(CoachSync.needsSend(b, state: st, force: true))
        let o = a.object!
        XCTAssertNotNil(o["readiness_note"])
        XCTAssertNotNil(o["fuel_log"])
    }

    func testStateReadsOldSaveAndProposalFlow() throws {
        let old = try JSONDecoder().decode(PersonalSync.State.self, from: Data(#"{"enabled":true,"proposal":"accepted","acceptedId":"x"}"#.utf8))
        XCTAssertEqual(old.acceptedId, "x")
        XCTAssertNil(old.readKey)
        var st = PersonalSync.State()
        XCTAssertNil(PersonalSync.check(PersonalSyncTests.plan, state: &st))
        XCTAssertTrue(st.planCardShown)
        XCTAssertEqual(CoachSync.card(st)?.title, "Plan from your coach")
        XCTAssertEqual(CoachSync.card(st)?.line, "Test block")
        st.snooze()
        XCTAssertFalse(st.planCardShown)
        XCTAssertNotNil(st.pendingPlan)          // still on the Coach page
        XCTAssertNil(CoachSync.card(st))
        let plan = st.pendingPlan!
        st.markAccepted(plan)
        XCTAssertNil(st.pending)
        XCTAssertEqual(st.acceptedId, "11111111-2222-4333-8444-555555555555")
        // The same plan again is not offered.
        XCTAssertNil(PersonalSync.check(PersonalSyncTests.plan, state: &st))
        XCTAssertNil(st.pending)
        var st2 = PersonalSync.State()
        _ = PersonalSync.check(PersonalSyncTests.plan, state: &st2)
        st2.markRejected(st2.pendingPlan!)
        _ = PersonalSync.check(PersonalSyncTests.plan, state: &st2)
        XCTAssertNil(st2.pending)
        XCTAssertEqual(st2.proposal, "rejected")
    }

    func testChanges() throws {
        let recs = RecordBag([("settings:fuelTarget", .object(JSONObject([("cal", .number(2400))]))),
                              ("bodymetrics:2026-06-16", .object(JSONObject([("date", .string("2026-06-16")), ("weight", .number(81))])))])
        func change(_ s: String) throws -> CoachChange.Change {
            CoachChange.build(try JSONParser.parse(s).object!, records: recs, today: "2026-06-17", nowMs: 1_781_680_000_000)
        }
        let f = try change(#"{"id":"p1","type":"fuel_targets","note":"More protein","payload":{"calories":2600,"protein_g":170}}"#)
        XCTAssertNil(f.bad)
        XCTAssertEqual(f.title, "Nutrition targets")
        XCTAssertEqual(f.lines, ["Calories: 2400 \u{2192} 2600 kcal", "Protein: auto \u{2192} 170 g"])
        XCTAssertEqual(f.writes.first?.value?.object?.number("cal"), 2600)
        XCTAssertEqual(try change(#"{"id":"p2","type":"fuel_targets","payload":{"calories":100}}"#).bad, "Calories must be between 500 and 8000")
        let b = try change(#"{"id":"p3","type":"body_metrics","payload":{"date":"2026-06-16","weight_kg":80.5}}"#)
        XCTAssertEqual(b.lines, ["Bodyweight 2026-06-16: 81 \u{2192} 80.5 kg"])
        XCTAssertEqual(b.writes.first?.key, "bodymetrics:2026-06-16")
        let m = try change(#"{"id":"p4","type":"fuel_log","payload":{"date":"2026-06-17","meals":[{"name":"Oats","calories":450,"protein_g":20}],"water_ml":1500}}"#)
        XCTAssertNil(m.bad)
        XCTAssertEqual(m.writes.first?.value?.object?.objects("meals")?.first?.string("n"), "Oats")
        let t = try change(#"{"id":"p5","type":"training_setup","payload":{"sessionLength":45,"availableDays":["Mon","Wed","Fri"]}}"#)
        XCTAssertNil(t.bad)
        XCTAssertEqual(t.writes.first?.value?.object?.string("sessionLength"), "45")
        XCTAssertEqual(try change(#"{"id":"p6","type":"training_setup","payload":{"secret":1}}"#).bad, "\"secret\" can not be changed this way")
        let i = try change(#"{"id":"p7","type":"injury_add","payload":{"part":"Knee","severity":4,"injury_type":"tendinopathy"}}"#)
        XCTAssertEqual(i.writes.first?.value?.object?.number("halfLife"), 45)
        XCTAssertEqual(try change(#"{"id":"p8","type":"wipe","payload":{}}"#).bad, "This version of the app does not know this kind of change. Update the app, then open this page again")
        // Goals: the list it would set, saved on Accept as the Goals page saves them (no writes of its own).
        let g = try change(#"{"id":"p9","type":"goals","payload":{"goals":[{"type":"strength","lift":"Back Squat","target_kg":120},{"type":"running","role":"maintenance","distance_km":10,"time_min":55}]}}"#)
        XCTAssertNil(g.bad); XCTAssertTrue(g.writes.isEmpty)
        XCTAssertEqual(g.goals?.map(\.type), ["strength", "running"]); XCTAssertEqual(g.goals?.first?.targetWeight, 120)
        XCTAssertTrue(g.lines.contains { $0.hasPrefix("+ Get stronger: ") && $0.contains("120 kg") }, g.lines.joined(separator: " | ")); XCTAssertTrue(g.lines.last?.hasSuffix("(just keeping it)") == true)
        XCTAssertEqual(try change(#"{"id":"p10","type":"goals","payload":{"goals":[{"type":"marathon"}]}}"#).bad, "A goal's type is strength, hypertrophy, running or general_fitness")
        XCTAssertEqual(try change(#"{"id":"p11","type":"goals","payload":{"goals":[{"type":"strength"},{"type":"running","role":"main"}]}}"#).bad, "Exactly one goal is the main one")
        XCTAssertNil(try change(#"{"id":"p12","type":"goals","payload":{"goals":[{"type":"general_fitness"}]}}"#).bad)
        // Waiting changes show on Train's card and leave when answered.
        var st = PersonalSync.State()
        st.changes = #"[{"id":"p1","type":"fuel_targets","payload":{}},{"id":"p3","type":"body_metrics","payload":{}}]"#
        XCTAssertEqual(CoachSync.card(st)?.title, "2 changes from your coach")
        XCTAssertEqual(CoachSync.card(st)?.line, "Nutrition targets, Bodyweight")
        st.dropChange("p1")
        XCTAssertEqual(st.pendingChanges.count, 1)
    }

    func testLastSent() {
        var st = PersonalSync.State()
        XCTAssertEqual(CoachSync.lastSent(st, day: Self.day), "not yet")
        st.lastExportAt = Self.day.nowMs
        XCTAssertTrue(CoachSync.lastSent(st, day: Self.day).hasPrefix("today, "))
    }
}
