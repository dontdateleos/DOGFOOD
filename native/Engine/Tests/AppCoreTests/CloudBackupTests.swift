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

        // Keep both: the account's new rows come in, this phone's keys are marked to go up. A key on
        // both sides keeps the phone's value (neither side has a stamp to prove the account newer).
        var st = CloudBackup.State()
        let m = CloudBackup.link(.merge, remote: remote, records: mine, state: &st, uid: "u-1", nowMs: 9_000)
        XCTAssertEqual(m.writes.map(\.key), ["entry:2026-06-10"])
        XCTAssertFalse(m.clearAccount)
        XCTAssertEqual(st.uid, "u-1"); XCTAssertEqual(st.pulledAt, "c"); XCTAssertEqual(st.pushedAt, 0)
        XCTAssertEqual(st.ts["entry:2026-06-15"], .init(9_000, false))
        XCTAssertEqual(st.ts["settings:units"], .init(9_000, false))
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

    /// A made-up cipher for the tests: "enc1:<key>|<row>|<value reversed>".
    private func fakeSeal(_ key: String, _ k: String, _ v: String) -> String { BackupSeal.prefix + key + "|" + k + "|" + String(v.reversed()) }
    private func fakeOpen(_ key: String, _ k: String, _ v: String) throws -> String {
        let head = BackupSeal.prefix + key + "|" + k + "|"
        guard v.hasPrefix(head) else { throw BackupSeal.OpenError.otherPassword }
        return String(v.dropFirst(head.count).reversed())
    }

    /// Opening tries the current key, then the one kept from before a password change; rows no key
    /// opens are "locked with another password", and sealed rows with no key at all ask for it.
    func testOpenWithKeys() throws {
        let rows = [CloudBackup.Row(k: "entry:2026-06-15", v: fakeSeal("new", "entry:2026-06-15", "a"), deleted: false, updatedAt: ""),
                    CloudBackup.Row(k: "entry:2026-06-16", v: fakeSeal("old", "entry:2026-06-16", "b"), deleted: false, updatedAt: ""),
                    CloudBackup.Row(k: "settings:units", v: "kg", deleted: false, updatedAt: ""),
                    CloudBackup.Row(k: "x:1", v: nil, deleted: true, updatedAt: "")]
        let both = try BackupSeal.openRows(rows, keys: ["new", "old"], fakeOpen)
        XCTAssertEqual(both.map(\.v), ["a", "b", "kg", nil])
        XCTAssertThrowsError(try BackupSeal.openRows(rows, keys: ["new"], fakeOpen)) { XCTAssertEqual($0 as? BackupSeal.OpenError, .otherPassword) }
        XCTAssertThrowsError(try BackupSeal.openRows(rows, keys: [String](), fakeOpen)) { XCTAssertEqual($0 as? BackupSeal.OpenError, .noKey) }
        // Plain rows need no key.
        XCTAssertEqual(try BackupSeal.openRows([rows[2]], keys: [String](), fakeOpen), [rows[2]])
        XCTAssertEqual(BackupSeal.OpenError.otherPassword.localizedDescription, "Your backup was locked with your old password.")
    }

    /// Start new backup: this phone links as "Replace my account with this phone", every key
    /// goes up, and the state counts as sealed.
    func testStartNew() {
        let rec = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15"}"#)), (key: "settings:units", value: raw("kg")),
                             (key: "studio:mode", value: raw("x"))])
        var st = CloudBackup.State()
        st.pulledAt = "2026-06-01T00:00:00Z"
        CloudBackup.startNew(records: rec, state: &st, uid: "u-2", nowMs: 7_000)
        XCTAssertEqual(st.uid, "u-2"); XCTAssertNil(st.pulledAt); XCTAssertEqual(st.sealed, true); XCTAssertTrue(st.fullPush)
        XCTAssertEqual(st.dirtyRows(rec, uid: "u-2", nowMs: 7_100).map { $0.string("k")! }, ["entry:2026-06-15", "settings:units"])
    }

    /// A password change: the old key stays until a full push under the new key goes through; a
    /// push that fails leaves it all to send again; a partial push does not retire the old key.
    func testRekey() {
        let rec = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15"}"#)), (key: "settings:units", value: raw("kg"))])
        var st = CloudBackup.State()
        _ = CloudBackup.link(.merge, remote: [], records: rec, state: &st, uid: "u-1", nowMs: 1_000)
        st.resealAll(rec, nowMs: 1_000)
        XCTAssertFalse(st.pushed(startMs: 1_000, nowMs: 1_100, wasFull: true))      // nothing waiting
        XCTAssertFalse(st.fullPush)

        st.beginRekey()
        XCTAssertNil(st.sealed); XCTAssertEqual(st.rekeying, true)
        // The next pass: resealAll, then everything goes up.
        st.resealAll(rec, nowMs: 2_000)
        XCTAssertTrue(st.fullPush)
        XCTAssertEqual(st.dirtyRows(rec, uid: "u-1", nowMs: 2_000).count, 2)
        // The push failed: pushed() not called, so the next pass still sends everything.
        XCTAssertTrue(st.fullPush); XCTAssertEqual(st.rekeying, true)
        // A partial push does not let the old key go.
        var part = st; part.pushedAt = 1_500
        XCTAssertFalse(part.pushed(startMs: 2_500, nowMs: 2_600, wasFull: false)); XCTAssertEqual(part.rekeying, true)
        // The full one does.
        XCTAssertTrue(st.pushed(startMs: 3_000, nowMs: 3_100, wasFull: true))
        XCTAssertNil(st.rekeying); XCTAssertEqual(st.pushedAt, 3_000); XCTAssertEqual(st.at, 3_100)
        XCTAssertFalse(st.pushed(startMs: 4_000, nowMs: 4_100, wasFull: true))
        st.beginRekey(); st.forgetAccount(); XCTAssertNil(st.rekeying)
    }

    /// Change password's checks.
    func testPasswordChangeChecks() {
        XCTAssertEqual(PasswordChange.problem(current: "", new: "abcdefgh", rekeying: false, hasKey: true), "Enter your current password")
        XCTAssertEqual(PasswordChange.problem(current: "oldpass12", new: "short", rekeying: false, hasKey: true), "The new password needs 8+ characters")
        XCTAssertEqual(PasswordChange.problem(current: "oldpass12", new: "oldpass12", rekeying: false, hasKey: true), "The new password is the same as the current one")
        XCTAssertEqual(PasswordChange.problem(current: "oldpass12", new: "newpass12", rekeying: false, hasKey: false), "Unlock your backup first")
        XCTAssertEqual(PasswordChange.problem(current: "oldpass12", new: "newpass12", rekeying: true, hasKey: true), "Back up once before changing your password again")
        XCTAssertNil(PasswordChange.problem(current: "oldpass12", new: "newpass12", rekeying: false, hasKey: true))
    }

    // m10: a first link with Keep both never lets an older account copy or a delete marker win.
    func testFirstLinkKeepBothKeepsThePhonesEdits() {
        let mine = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":7}"#)),
                              (key: "training:2026-06-15:1", value: obj(#"{"date":"2026-06-15","type":"run","timestamp":1781500000000}"#)),
                              (key: "training:2026-06-14:1", value: obj(#"{"date":"2026-06-14","type":"run","timestamp":1781400000000}"#))])
        let remote = [
            CloudBackup.Row(k: "entry:2026-06-15", v: nil, deleted: true, updatedAt: CloudBackup.iso(1_000), syncedAt: "a"),
            CloudBackup.Row(k: "training:2026-06-15:1", v: #"{"date":"2026-06-15","type":"run","timestamp":1781500000000,"old":1}"#, deleted: false,
                            updatedAt: CloudBackup.iso(1_781_000_000_000), syncedAt: "b"),
            CloudBackup.Row(k: "training:2026-06-14:1", v: #"{"date":"2026-06-14","type":"run","timestamp":1781400000000,"newer":1}"#, deleted: false,
                            updatedAt: CloudBackup.iso(1_781_450_000_000), syncedAt: "c"),
        ]
        var st = CloudBackup.State()
        let m = CloudBackup.link(.merge, remote: remote, records: mine, state: &st, uid: "u-1", nowMs: 1_782_000_000_000)
        // The live entry is not deleted; the older account run does not replace the phone's; the
        // account's run edited after the phone's own time does.
        XCTAssertEqual(m.writes.map(\.key), ["training:2026-06-14:1"])
        XCTAssertEqual(st.ts["entry:2026-06-15"], .init(1_782_000_000_000, false))
        XCTAssertEqual(st.ts["training:2026-06-15:1"], .init(1_782_000_000_000, false))
        XCTAssertEqual(st.ts["training:2026-06-14:1"], .init(1_781_450_000_000, false))
    }

    // A time more than a day ahead is not believed, going up or coming down.
    func testFutureTimes() {
        let now = 1_782_000_000_000.0, day = 86_400_000.0
        let recs = RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":7}"#)),
                              (key: "entry:2026-06-16", value: obj(#"{"date":"2026-06-16","sleep":6}"#))])
        var st = CloudBackup.State()
        st.ts["entry:2026-06-15"] = .init(now + 400 * day, false)     // a clock set a year ahead
        st.ts["entry:2026-06-16"] = .init(now + day / 2, false)       // within a day: left alone
        let rows = st.dirtyRows(recs, uid: "u-1", nowMs: now)
        XCTAssertEqual(rows.map { $0.string("updated_at") }, [CloudBackup.iso(now), CloudBackup.iso(now + day / 2)])
        XCTAssertEqual(st.ts["entry:2026-06-15"], .init(now, false))

        // Coming down: a row dated next year counts as dated now, so the next edit here wins.
        var st2 = CloudBackup.State()
        st2.ts["entry:2026-06-15"] = .init(now - 5_000, false)
        let ahead = CloudBackup.Row(k: "entry:2026-06-15", v: #"{"date":"2026-06-15","sleep":1}"#, deleted: false, updatedAt: CloudBackup.iso(now + 400 * day), syncedAt: "a")
        let w = st2.pull([ahead], records: recs, nowMs: now)
        XCTAssertEqual(w.map(\.key), ["entry:2026-06-15"])
        XCTAssertEqual(st2.ts["entry:2026-06-15"], .init(now, false))
        var later = st2
        later.note(["entry:2026-06-15"], before: recs, after: RecordBag([(key: "entry:2026-06-15", value: obj(#"{"date":"2026-06-15","sleep":8}"#))]), nowMs: now + 60_000)
        XCTAssertEqual(later.ts["entry:2026-06-15"], .init(now + 60_000, false))
        // Pulled again, it loses to that edit.
        var bag = recs
        XCTAssertNil(later.apply(ahead, to: &bag, nowMs: now + 30_000))
        // An edit made here after "now" is not overwritten by the row dated ahead.
        var st3 = CloudBackup.State()
        st3.ts["entry:2026-06-15"] = .init(now, false)
        XCTAssertTrue(st3.pull([ahead], records: recs, nowMs: now).isEmpty)
        // Less than a day ahead (two clocks a little apart) is taken as it is.
        var st4 = CloudBackup.State()
        let soon = CloudBackup.Row(k: "entry:2026-06-15", v: "x", deleted: false, updatedAt: CloudBackup.iso(now + day / 2))
        _ = st4.pull([soon], records: recs, nowMs: now)
        XCTAssertEqual(st4.ts["entry:2026-06-15"], .init(now + day / 2, false))
    }

    func testMassDeleteRule() {
        XCTAssertFalse(CloudBackup.massDelete(25, of: 1_000))
        XCTAssertTrue(CloudBackup.massDelete(26, of: 1_000))
        XCTAssertTrue(CloudBackup.massDelete(26, of: 100_000))
        XCTAssertFalse(CloudBackup.massDelete(9, of: 12))          // a few deletes in a small store pass
        XCTAssertTrue(CloudBackup.massDelete(10, of: 49))
        XCTAssertFalse(CloudBackup.massDelete(10, of: 50))         // exactly a fifth passes
        XCTAssertFalse(CloudBackup.massDelete(0, of: 0))
        XCTAssertEqual(CloudBackup.heldWords(1), "Your account has deleted 1 record that is still on this phone. Nothing was removed here. Tap Back up now to remove them.")
        XCTAssertTrue(CloudBackup.heldWords(40).hasPrefix("Your account has deleted 40 records that are still on this phone."))
    }

    private func days(_ n: Int) -> [String] {
        var out: [String] = []
        for i in 0..<n {
            let m: Int = 1 + i / 28, d: Int = 1 + i % 28
            out.append("entry:2026-" + (m < 10 ? "0" : "") + String(m) + "-" + (d < 10 ? "0" : "") + String(d))
        }
        return out
    }

    // Too many deletes in one pull are not made: they wait, everything else goes on.
    func testMassDeleteWaits() {
        let keys = days(60)
        let recs = RecordBag(keys.map { (key: $0, value: obj(#"{"sleep":7}"#)) })
        let now = 1_782_000_000_000.0
        var rows = keys.prefix(30).enumerated().map { CloudBackup.Row(k: $0.element, v: nil, deleted: true, updatedAt: CloudBackup.iso(now - 1_000), syncedAt: String(format: "s%03d", $0.offset)) }
        rows.append(CloudBackup.Row(k: keys[59], v: #"{"sleep":5}"#, deleted: false, updatedAt: CloudBackup.iso(now - 1_000), syncedAt: "s900"))
        var st = CloudBackup.State()
        st.uid = "u-1"; st.pushedAt = now - 10_000
        st.ts[keys[0]] = .init(now - 5_000, false)                 // edited here, before the account's delete
        let w = st.pull(rows, records: recs, nowMs: now, guardDeletes: true)
        XCTAssertEqual(w.map(\.key), [keys[59]])                    // the edit from the other phone still lands
        XCTAssertNotNil(w[0].value)
        XCTAssertEqual(st.heldCount, 30)
        XCTAssertEqual(st.pulledAt, "s900")
        XCTAssertEqual(st.ts[keys[0]], .init(now - 5_000, false))  // no stamp moved for a delete not made
        // The copy here does not go back up over the account's delete while it waits.
        XCTAssertFalse(st.dirtyRows(recs, uid: "u-1", nowMs: now).contains { $0.string("k") == keys[0] })

        // Still waiting on the next pass, with nothing new pulled.
        var again = st
        XCTAssertTrue(again.pull([], records: w.reduce(into: recs) { $0.set($1.key, $1.value) }, nowMs: now + 1, guardDeletes: true).isEmpty)
        XCTAssertEqual(again.heldCount, 30)

        // An edit here after the delete takes that key off the list, and it goes up.
        var edited = st
        var bag = recs; bag.set(keys[1], obj(#"{"sleep":9}"#))
        edited.note([keys[1]], before: recs, after: bag, nowMs: now + 5_000)
        XCTAssertTrue(edited.dirtyRows(bag, uid: "u-1", nowMs: now + 6_000).contains { $0.string("k") == keys[1] && $0["deleted"] == .bool(false) })
        _ = edited.pull([], records: bag, nowMs: now + 6_000, guardDeletes: true)
        XCTAssertEqual(edited.heldCount, 29)
        XCTAssertNil(edited.held?[keys[1]])

        // Written again on the account: off the list.
        var back = st
        _ = back.pull([CloudBackup.Row(k: keys[2], v: #"{"sleep":7}"#, deleted: false, updatedAt: CloudBackup.iso(now + 100), syncedAt: "s950")],
                      records: recs, nowMs: now + 200, guardDeletes: true)
        XCTAssertEqual(back.heldCount, 29)

        // Back up now, after a copy was kept: the deletes are made.
        var go = st
        let d = go.pull([], records: recs, nowMs: now + 10, guardDeletes: true, confirmed: true)
        XCTAssertEqual(d.count, 30)
        XCTAssertTrue(d.allSatisfy { $0.value == nil })
        XCTAssertEqual(Set(d.map(\.key)), Set(keys.prefix(30)))
        XCTAssertNil(go.held)
        XCTAssertEqual(go.ts[keys[5]], .init(now - 1_000, true))

        // The list survives being saved, and signing out forgets it.
        let saved = try! JSONDecoder().decode(CloudBackup.State.self, from: JSONEncoder().encode(st))
        XCTAssertEqual(saved, st)
        XCTAssertNil(try! JSONDecoder().decode(CloudBackup.State.self, from: Data(#"{"ts":{}}"#.utf8)).held)   // a file from before
        var out = st; out.forgetAccount()
        XCTAssertNil(out.held)
    }

    // A few deletes go through as before, guarded or not.
    func testFewDeletesStillApply() {
        let keys = days(200)
        let recs = RecordBag(keys.map { (key: $0, value: obj(#"{"sleep":7}"#)) })
        let rows = keys.prefix(25).map { CloudBackup.Row(k: $0, v: nil, deleted: true, updatedAt: CloudBackup.iso(9_000), syncedAt: "s") }
        var st = CloudBackup.State()
        let w = st.pull(rows, records: recs, nowMs: 10_000, guardDeletes: true)
        XCTAssertEqual(w.count, 25)
        XCTAssertNil(st.held)
        // Deletes of records this phone does not have, or older than its edits, are not counted.
        var st2 = CloudBackup.State()
        for k in keys.prefix(20) { st2.ts[k] = .init(9_500, false) }
        let many = keys.prefix(40).map { CloudBackup.Row(k: $0, v: nil, deleted: true, updatedAt: CloudBackup.iso(9_000), syncedAt: "s") }
        let w2 = st2.pull(many, records: recs, nowMs: 10_000, guardDeletes: true)
        XCTAssertEqual(w2.count, 20)
        XCTAssertNil(st2.held)
        // Small waiting lists that add up are held together.
        var st3 = CloudBackup.State()
        st3.held = Dictionary(uniqueKeysWithValues: keys.prefix(20).map { ($0, 9_000.0) })
        let more = keys[20..<30].map { CloudBackup.Row(k: $0, v: nil, deleted: true, updatedAt: CloudBackup.iso(9_000), syncedAt: "s") }
        XCTAssertTrue(st3.pull(more, records: recs, nowMs: 10_000, guardDeletes: true).isEmpty)
        XCTAssertEqual(st3.heldCount, 30)
    }

    // The account is shared with the old app, which writes plain rows: a plain row is still read
    // after this phone's backup is sealed.
    func testPlainRowsStillReadAfterSealing() throws {
        var st = CloudBackup.State()
        st.sealed = true
        let rows = [CloudBackup.Row(k: "entry:2026-06-16", v: #"{"sleep":8}"#, deleted: false, updatedAt: CloudBackup.iso(6_000), syncedAt: "s")]
        let opened = try BackupSeal.openRows(rows, keys: ["k1"], fakeOpen)
        XCTAssertEqual(st.pull(opened, records: RecordBag([]), nowMs: 7_000, guardDeletes: true).map(\.key), ["entry:2026-06-16"])
    }

    // Once a full sealed push went through, a live plain row is nobody's with the password: not read.
    func testPlainRowsDroppedOnceSealedOnly() {
        var st = CloudBackup.State()
        st.sealed = true
        XCTAssertNil(st.sealedOnly)
        _ = st.pushed(startMs: 1, nowMs: 2, wasFull: false)
        XCTAssertNil(st.sealedOnly)
        _ = st.pushed(startMs: 3, nowMs: 4, wasFull: true)
        XCTAssertEqual(st.sealedOnly, true)
        let rows = [CloudBackup.Row(k: "entry:2026-06-16", v: #"{"sleep":8}"#, deleted: false, updatedAt: CloudBackup.iso(6_000)),
                    CloudBackup.Row(k: "entry:2026-06-17", v: "enc1:abc", deleted: false, updatedAt: CloudBackup.iso(6_000)),
                    CloudBackup.Row(k: "entry:2026-06-18", v: nil, deleted: true, updatedAt: CloudBackup.iso(6_000))]
        XCTAssertEqual(BackupSeal.ours(rows, sealedOnly: true).map(\.k), ["entry:2026-06-17", "entry:2026-06-18"])
        XCTAssertEqual(BackupSeal.ours(rows, sealedOnly: false).count, 3)
        XCTAssertFalse(BackupSeal.allSealed(rows))
        XCTAssertTrue(BackupSeal.allSealed(Array(rows.dropFirst())))
        XCTAssertFalse(BackupSeal.allSealed([rows[2]]))
        st.forgetAccount()
        XCTAssertNil(st.sealedOnly)
    }
}
