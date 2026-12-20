import XCTest
@testable import AppCore
import StoreCore

/* Account backup's bookkeeping, as the old app's PACEMADE CLOUD BACKUP keeps it, on made-up
   records and made-up rows. No network: the app's SyncClient sends what these give. */
final class CloudBackupTests: XCTestCase {
    func obj(_ s: String) -> JSONValue { try! JSONParser.parse(s) }
    func raw(_ s: String) -> JSONValue { .object(JSONObject([("__raw", .string(s))])) }

    func testWhichKeysGo() {
        XCTAssertTrue(CloudBackup.synced("entry:2026-06-17"))
        XCTAssertTrue(CloudBackup.synced("training:2026-06-17:1781645400000"))
        XCTAssertTrue(CloudBackup.synced("settings:units"))
        XCTAssertFalse(CloudBackup.synced("sync:cloud:session"))      // the login never leaves the phone
        XCTAssertFalse(CloudBackup.synced("settings:haptics"))
        XCTAssertFalse(CloudBackup.synced("settings:healthWeightSeen"))
        XCTAssertFalse(CloudBackup.synced("bk:ts"))
        XCTAssertFalse(CloudBackup.synced("studio:mode"))
        XCTAssertFalse(CloudBackup.synced("snapshot:1"))
        XCTAssertFalse(CloudBackup.synced("nocolon"))
        XCTAssertFalse(CloudBackup.synced(":x"))
    }

    func testTimes() {
        XCTAssertEqual(CloudBackup.iso(1_781_645_400_123), "2026-06-16T21:30:00.123Z")
        XCTAssertEqual(CloudBackup.parseISO("2026-06-16T21:30:00.123Z"), 1_781_645_400_123)
        XCTAssertEqual(CloudBackup.parseISO("2026-06-16T21:30:00.123456+00:00"), 1_781_645_400_123)
        XCTAssertEqual(CloudBackup.parseISO("2026-06-17T07:30:00+10:00"), 1_781_645_400_000)
        XCTAssertNil(CloudBackup.parseISO("yesterday"))
    }

    func testChangesAndPush() {
        var st = CloudBackup.State()
        let before = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":7}"#)),
                                (key: "settings:units", value: raw("kg"))])
        var after = before
        after.set("entry:2026-06-16", obj(#"{"date":"2026-06-16","sleep":6.5}"#))
        after.set("entry:2026-06-15", obj(#"{"date":"2026-06-15","sleep":7}"#))   // the same value: not a change
        after.set("settings:units", raw("lb"))
        after.set("settings:haptics", raw("off"))                                   // device-only
        st.note(["entry:2026-06-16", "entry:2026-06-15", "settings:units", "settings:haptics"], before: before, after: after, nowMs: 1000)
        XCTAssertEqual(st.ts, ["entry:2026-06-16": .init(1000, false), "settings:units": .init(1000, false)])
        var gone = after; gone.set("entry:2026-06-16", nil)
        st.note(["entry:2026-06-16"], before: after, after: gone, nowMs: 2000)
        XCTAssertEqual(st.ts["entry:2026-06-16"], .init(2000, true))

        let rows = st.dirtyRows(gone, uid: "u-1", nowMs: 3000)
        XCTAssertEqual(rows.map { JSONWriter.compact(.object($0)) }, [
            #"{"user_id":"u-1","k":"entry:2026-06-16","v":null,"deleted":true,"updated_at":"1970-01-01T00:00:02.000Z"}"#,
            #"{"user_id":"u-1","k":"settings:units","v":"lb","deleted":false,"updated_at":"1970-01-01T00:00:01.000Z"}"#,
        ])
        st.pushedAt = 1500
        XCTAssertEqual(st.dirtyRows(gone, uid: "u-1", nowMs: 3000).count, 1)        // only what changed since
    }

    func testPull() {
        var st = CloudBackup.State()
        st.ts["entry:2026-06-15"] = .init(5_000, false)
        let recs = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":7}"#)),
                              (key: "entry:2026-06-14", value: obj(#"{"date":"2026-06-14"}"#))])
        let rows = [
            CloudBackup.Row(k: "entry:2026-06-15", v: #"{"date":"2026-06-15","sleep":5}"#, deleted: false, updatedAt: CloudBackup.iso(4_000), syncedAt: "2026-06-16T00:00:01Z"),
            CloudBackup.Row(k: "entry:2026-06-16", v: #"{"date":"2026-06-16","sleep":8}"#, deleted: false, updatedAt: CloudBackup.iso(6_000), syncedAt: "2026-06-16T00:00:03Z"),
            CloudBackup.Row(k: "entry:2026-06-14", v: nil, deleted: true, updatedAt: CloudBackup.iso(6_000), syncedAt: "2026-06-16T00:00:02Z"),
            CloudBackup.Row(k: "settings:units", v: "lb", deleted: false, updatedAt: CloudBackup.iso(6_000)),
            CloudBackup.Row(k: "sync:cloud:session", v: "{}", deleted: false, updatedAt: CloudBackup.iso(6_000)),
        ]
        let w = st.pull(rows, records: recs)
        XCTAssertEqual(w.map(\.key), ["entry:2026-06-16", "entry:2026-06-14", "settings:units"])   // this phone's newer edit to the 15th stays
        XCTAssertEqual(w[0].value.map(JSONWriter.compact), #"{"date":"2026-06-16","sleep":8}"#)
        XCTAssertNil(w[1].value)
        XCTAssertEqual(w[2].value, raw("lb"))                                    // a bare string goes back as it was
        XCTAssertEqual(st.pulledAt, "2026-06-16T00:00:03Z")
        XCTAssertEqual(st.ts["entry:2026-06-16"], .init(6_000, false))
        XCTAssertNil(st.ts["sync:cloud:session"])
        XCTAssertEqual(CloudBackup.Row(obj(#"{"k":"entry:x","v":"1","deleted":false,"updated_at":"2026-06-16T00:00:00Z","synced_at":"s"}"#).object!)?.syncedAt, "s")
    }

    func testFirstLink() {
        let mine = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":7}"#)),
                              (key: "settings:units", value: raw("kg")),
                              (key: "studio:mode", value: raw("black"))])
        let remote = [
            CloudBackup.Row(k: "entry:2026-06-10", v: #"{"date":"2026-06-10"}"#, deleted: false, updatedAt: CloudBackup.iso(1_000), syncedAt: "a"),
            CloudBackup.Row(k: "settings:units", v: "lb", deleted: false, updatedAt: CloudBackup.iso(1_000), syncedAt: "c"),
            CloudBackup.Row(k: "entry:2026-06-01", v: nil, deleted: true, updatedAt: CloudBackup.iso(1_000), syncedAt: "b"),
        ]
        XCTAssertEqual(CloudBackup.needsAsking(remote: remote, records: mine).map { [$0.phone, $0.account] }, [1, 1])
        XCTAssertNil(CloudBackup.needsAsking(remote: [], records: mine))
        XCTAssertNil(CloudBackup.needsAsking(remote: remote, records: RecordBag([(key: "settings:units", value: raw("kg"))])))

        // Keep both: the account's rows come in, this phone's keys are marked to go up.
        var st = CloudBackup.State()
        let m = CloudBackup.link(.merge, remote: remote, records: mine, state: &st, uid: "u-1", nowMs: 9_000)
        XCTAssertEqual(m.writes.map(\.key), ["entry:2026-06-10", "settings:units"])
        XCTAssertFalse(m.clearAccount)
        XCTAssertEqual(st.uid, "u-1"); XCTAssertEqual(st.pulledAt, "c"); XCTAssertEqual(st.pushedAt, 0)
        XCTAssertEqual(st.ts["entry:2026-06-15"], .init(9_000, false))
        XCTAssertEqual(st.ts["settings:units"], .init(1_000, false))
        XCTAssertNil(st.ts["studio:mode"])

        // Replace this phone with the account: this phone's keys go, the account's come in.
        var st2 = CloudBackup.State()
        let a = CloudBackup.link(.account, remote: remote, records: mine, state: &st2, uid: "u-1", nowMs: 9_000)
        XCTAssertEqual(a.writes.map(\.key), ["entry:2026-06-15", "entry:2026-06-10", "settings:units"])
        XCTAssertNil(a.writes[0].value)
        XCTAssertEqual(a.writes[2].value, raw("lb"))
        XCTAssertEqual(st2.pushedAt, 9_000)

        // Replace the account with this phone: the account is cleared and every key goes up.
        var st3 = CloudBackup.State()
        let d = CloudBackup.link(.device, remote: remote, records: mine, state: &st3, uid: "u-1", nowMs: 9_000)
        XCTAssertTrue(d.writes.isEmpty); XCTAssertTrue(d.clearAccount)
        XCTAssertNil(st3.pulledAt)
        XCTAssertEqual(st3.dirtyRows(mine, uid: "u-1", nowMs: 9_500).map { $0.string("k")! }, ["entry:2026-06-15", "settings:units"])
    }

    /// Encryption's format: live values sealed with the row's key, deletes left bare, plain rows from
    /// before encryption still read, and an old phone's next pass sends everything again.
    func testSealedRows() {
        let rec = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":7}"#)),
                             (key: "settings:units", value: raw("kg"))])
        var st = CloudBackup.State()
        st.note(["entry:2026-06-15"], before: RecordBag([]), after: rec, nowMs: 1_000)
        st.pushedAt = 5_000
        XCTAssertTrue(st.dirtyRows(rec, uid: "u-1", nowMs: 6_000).isEmpty)
        st.resealAll(rec, nowMs: 6_000)
        XCTAssertEqual(st.sealed, true)
        let rows = st.dirtyRows(rec, uid: "u-1", nowMs: 6_000)
        XCTAssertEqual(rows.map { $0.string("k")! }, ["entry:2026-06-15", "settings:units"])
        XCTAssertEqual(rows[0].string("updated_at"), CloudBackup.iso(1_000))      // edit time kept
        let fake: (String, String) -> String = { k, v in BackupSeal.prefix + k + "|" + String(v.reversed()) }
        let sealed = BackupSeal.sealRows(rows + [JSONObject([("k", .string("x:1")), ("v", .null), ("deleted", .bool(true))])], fake)
        XCTAssertTrue(sealed[0].string("v")!.hasPrefix("enc1:entry:2026-06-15|"))
        XCTAssertFalse(sealed[0].string("v")!.contains("sleep"))
        XCTAssertNil(sealed[2].string("v"))
        XCTAssertEqual(BackupSeal.sealRows(sealed, fake), sealed)              // never sealed twice
        let pulled = [CloudBackup.Row(k: "entry:2026-06-15", v: sealed[0].string("v"), deleted: false, updatedAt: ""),
                      CloudBackup.Row(k: "settings:units", v: "kg", deleted: false, updatedAt: "")]
        let opened = BackupSeal.openRows(pulled) { k, v in String(v.dropFirst(BackupSeal.prefix.count + k.count + 1).reversed()) }
        XCTAssertEqual(opened[0].v, rows[0].string("v"))
        XCTAssertEqual(opened[1].v, "kg")
        st.forgetAccount(); XCTAssertNil(st.sealed)
        XCTAssertNotEqual(BackupSeal.salt(uid: "a"), BackupSeal.salt(uid: "b"))
    }
}

