import XCTest
@testable import AppCore

/* Who gets into Uptempo (AccessGate), with made-up dates. */
final class AccessTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2027-03-10T08:00:00+10:00")!
    let day: TimeInterval = 86_400

    func saved(expiresIn days: Double, renew: Bool = true, trial: Bool = false, seenAgo: Double = 1) -> SavedEntitlement {
        SavedEntitlement(expires: now + days * day, willRenew: renew, inTrial: trial, seen: now - seenAgo * day)
    }

    func testTrialAndSubscribed() {
        let trial = SubStatus(active: true, expires: now + 5 * day, willRenew: true, inTrial: true)
        XCTAssertEqual(AccessGate.decide(.active(trial), saved: nil, waited: 0, now: now), .trial(trial))
        let paid = SubStatus(active: true, expires: now + 200 * day)
        XCTAssertEqual(AccessGate.decide(.active(paid), saved: nil, waited: 0, now: now), .subscribed(paid))
        // A cancelled trial is still open until it ends.
        let cancelled = SubStatus(active: true, expires: now + 2 * day, willRenew: false, inTrial: true)
        XCTAssertTrue(AccessGate.decide(.active(cancelled), saved: nil, waited: 0, now: now).open)
        // Active saves what it saw, stamped now.
        XCTAssertEqual(AccessGate.save(.active(trial), previous: nil, now: now),
                       SavedEntitlement(expires: now + 5 * day, willRenew: true, inTrial: true, seen: now))
    }

    func testExpired() {
        // Read, and nothing current: locked, and nothing kept.
        XCTAssertEqual(AccessGate.decide(.none, saved: nil, waited: 0, now: now), .locked)
        XCTAssertFalse(AccessGate.decide(.none, saved: nil, waited: 0, now: now).open)
        // A trial that ended without renewing (cancelled): locked.
        let ended = saved(expiresIn: -1, renew: false, trial: true)
        XCTAssertEqual(AccessGate.decide(.none, saved: ended, waited: 0, now: now), .locked)
        XCTAssertNil(AccessGate.save(.none, previous: ended, now: now))
        // An "active" answer whose end has passed counts as none.
        let stale = SubStatus(active: true, expires: now - 60, willRenew: false)
        XCTAssertEqual(AccessGate.decide(.active(stale), saved: nil, waited: 0, now: now), .locked)
    }

    func testRenewalNotSeenYet() {
        // Renewing, ended a day ago, StoreKit says none: the renewal may not have arrived.
        let renewing = saved(expiresIn: -1)
        XCTAssertEqual(AccessGate.decide(.none, saved: renewing, waited: 0, now: now), .grace(.renewing))
        XCTAssertEqual(AccessGate.save(.none, previous: renewing, now: now), renewing)
        // Past the three days: locked, and dropped.
        let long = saved(expiresIn: -3.5)
        XCTAssertEqual(AccessGate.decide(.none, saved: long, waited: 0, now: now), .locked)
        XCTAssertNil(AccessGate.save(.none, previous: long, now: now))
    }

    func testRefundedOrRevoked() {
        // StoreKit says none while the saved year still runs: refunded or revoked. Locked, dropped.
        let year = saved(expiresIn: 200)
        XCTAssertEqual(AccessGate.decide(.none, saved: year, waited: 0, now: now), .locked)
        XCTAssertNil(AccessGate.save(.none, previous: year, now: now))
    }

    func testOfflineGraceOnCachedExpiry() {
        // StoreKit hasn't answered (offline, slow): the saved period still covers now.
        let month = saved(expiresIn: 12)
        XCTAssertEqual(AccessGate.decide(.waiting, saved: month, waited: 60, now: now), .grace(.offline))
        XCTAssertEqual(AccessGate.save(.waiting, previous: month, now: now), month)
        // Renewing and just past its end: still covered for three days.
        XCTAssertEqual(AccessGate.decide(.waiting, saved: saved(expiresIn: -2), waited: 60, now: now), .grace(.offline))
        XCTAssertEqual(AccessGate.decide(.waiting, saved: saved(expiresIn: -4), waited: 60, now: now), .locked)
        // Cancelled: covered to its end and no further.
        XCTAssertEqual(AccessGate.decide(.waiting, saved: saved(expiresIn: 1, renew: false), waited: 60, now: now), .grace(.offline))
        XCTAssertEqual(AccessGate.decide(.waiting, saved: saved(expiresIn: -0.1, renew: false), waited: 60, now: now), .locked)
        // No end recorded: three days from when it was confirmed.
        let noEnd = SavedEntitlement(expires: nil, willRenew: true, inTrial: false, seen: now - 2 * day)
        XCTAssertEqual(AccessGate.decide(.waiting, saved: noEnd, waited: 60, now: now), .grace(.offline))
        XCTAssertEqual(AccessGate.decide(.waiting, saved: SavedEntitlement(expires: nil, willRenew: true, inTrial: false, seen: now - 4 * day), waited: 60, now: now), .locked)
    }

    func testUnknownWithNothingSaved() {
        // A fresh launch: open while StoreKit answers, locked once it has taken too long.
        XCTAssertEqual(AccessGate.decide(.waiting, saved: nil, waited: 0, now: now), .checking)
        XCTAssertEqual(AccessGate.decide(.waiting, saved: nil, waited: 14.9, now: now), .checking)
        XCTAssertEqual(AccessGate.decide(.waiting, saved: nil, waited: 15, now: now), .locked)
        // An expired saved entitlement waits the same way (no flash of the paywall for a renewal).
        XCTAssertEqual(AccessGate.decide(.waiting, saved: saved(expiresIn: -10), waited: 1, now: now), .checking)
        XCTAssertNil(AccessGate.save(.waiting, previous: nil, now: now))
    }

    func testClockSetBack() {
        // Confirmed "in the future" by more than a day: the clock went back, no grace from it.
        let future = SavedEntitlement(expires: now + 30 * day, willRenew: true, inTrial: false, seen: now + 5 * day)
        XCTAssertEqual(AccessGate.decide(.waiting, saved: future, waited: 60, now: now), .locked)
        // A few hours' drift is fine.
        let drift = SavedEntitlement(expires: now + 30 * day, willRenew: true, inTrial: false, seen: now + 3600)
        XCTAssertEqual(AccessGate.decide(.waiting, saved: drift, waited: 60, now: now), .grace(.offline))
    }

    func testSavedRoundTrips() throws {
        let s = saved(expiresIn: 7, trial: true)
        let back = try JSONDecoder().decode(SavedEntitlement.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        XCTAssertEqual(s.status, SubStatus(active: true, expires: s.expires, willRenew: true, inTrial: true))
    }
}
