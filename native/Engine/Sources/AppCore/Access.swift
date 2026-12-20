import Foundation

/* Who gets into Uptempo. The whole app is paid by subscription after a free trial (no free
   version, no second tier). The trial is the App Store's introductory offer, so a trial is an
   active subscription as StoreKit sees it.

   The App (SubStore.swift) asks StoreKit for the current entitlement at launch and on every
   transaction, and hands the answer over as a `StoreAnswer`:
     .waiting      not read yet this launch
     .active(s)    a verified, unrevoked subscription whose period hasn't ended (trial or paid)
     .none         read, and there is none
   It also keeps the last active entitlement StoreKit confirmed on this phone (`SavedEntitlement`,
   in UserDefaults; `AccessGate.save` says what to keep after each answer), so a slow or offline
   launch never locks out someone who is paying.

   The rules (`AccessGate.decide`), in order:
   1. Active: open (trial or subscribed).
   2. None: locked, unless the saved entitlement was set to renew and its period ended less than
      `renewalGrace` (3 days) ago: the renewal may not have reached this phone yet (offline, or
      Apple still retrying the payment). StoreKit saying "none" while the saved period has not
      ended means it was refunded or revoked: locked, and the saved one is dropped.
   3. Waiting: open while the saved entitlement still covers now (its end, plus `renewalGrace` if
      it was renewing). With nothing saved (a new install, or one that never subscribed), open
      for at most `firstWait` (15 s) so a fresh launch doesn't flash the paywall before StoreKit
      answers; past that, locked. StoreKit reads entitlements from the phone, so it normally
      answers in well under a second, offline too.
   A saved entitlement confirmed more than a day after the phone's clock now says (the clock was
   set back) is not trusted for grace.

   Nothing is ever deleted or hidden while locked: the paywall covers the app, and still offers
   export and account deletion. The first run (onboarding) is never gated, so people see what
   they are getting before the paywall; that rule is the App's (RootView), not this file's. */

/// What StoreKit has said this launch.
public enum StoreAnswer: Equatable, Sendable {
    case waiting
    case active(SubStatus)
    case none
}

/// The last active entitlement StoreKit confirmed on this phone.
public struct SavedEntitlement: Codable, Equatable, Sendable {
    /// When the confirmed period (trial or paid) ends.
    public var expires: Date?
    public var willRenew: Bool
    public var inTrial: Bool
    /// When StoreKit confirmed it.
    public var seen: Date
    public init(expires: Date?, willRenew: Bool, inTrial: Bool, seen: Date) {
        self.expires = expires; self.willRenew = willRenew; self.inTrial = inTrial; self.seen = seen
    }

    /// As the Settings row shows it while StoreKit hasn't answered.
    public var status: SubStatus { SubStatus(active: true, expires: expires, willRenew: willRenew, inTrial: inTrial) }
}

public enum Access: Equatable, Sendable {
    case trial(SubStatus)
    case subscribed(SubStatus)
    /// Open on the saved entitlement: StoreKit hasn't answered (`.offline`), or the period just
    /// ended and the renewal hasn't arrived (`.renewing`).
    case grace(Grace)
    /// Open for a few seconds at a fresh launch while StoreKit answers (nothing saved).
    case checking
    case locked

    public enum Grace: String, Sendable { case offline, renewing }

    public var open: Bool { self != .locked }
}

public enum AccessGate {
    /// How long after a renewing period ends it stays open without the renewal seen.
    public static let renewalGrace: TimeInterval = 3 * 86_400
    /// How long a launch with nothing saved waits for StoreKit before locking.
    public static let firstWait: TimeInterval = 15
    /// How far the phone's clock may sit before the saved confirmation and still be trusted.
    static let clockSlack: TimeInterval = 86_400

    /// Who gets in now. `waited`: seconds since this launch began asking StoreKit.
    public static func decide(_ answer: StoreAnswer, saved: SavedEntitlement?, waited: TimeInterval, now: Date) -> Access {
        switch answer {
        case .active(let s):
            if let e = s.expires, e <= now { return decide(.none, saved: saved, waited: waited, now: now) }
            return s.inTrial ? .trial(s) : .subscribed(s)
        case .none:
            if let sv = trusted(saved, now), sv.willRenew, let e = sv.expires, e <= now, now < e + renewalGrace { return .grace(.renewing) }
            return .locked
        case .waiting:
            if let sv = trusted(saved, now), now < coveredUntil(sv) { return .grace(.offline) }
            return waited < firstWait ? .checking : .locked
        }
    }

    /// What to keep after an answer: the new entitlement when active; the old one while waiting,
    /// or when StoreKit says none but a renewal may still be on its way; else nothing.
    public static func save(_ answer: StoreAnswer, previous: SavedEntitlement?, now: Date) -> SavedEntitlement? {
        switch answer {
        case .active(let s):
            if let e = s.expires, e <= now { return save(.none, previous: previous, now: now) }
            return SavedEntitlement(expires: s.expires, willRenew: s.willRenew, inTrial: s.inTrial, seen: now)
        case .waiting:
            return previous
        case .none:
            guard let p = previous, p.willRenew, let e = p.expires, e <= now, now < e + renewalGrace else { return nil }
            return p
        }
    }

    /// The end of what a saved entitlement covers while StoreKit is silent.
    static func coveredUntil(_ s: SavedEntitlement) -> Date {
        guard let e = s.expires else { return s.seen + renewalGrace }
        return s.willRenew ? e + renewalGrace : e
    }

    static func trusted(_ s: SavedEntitlement?, _ now: Date) -> SavedEntitlement? {
        guard let s, s.seen <= now + clockSlack else { return nil }
        return s
    }
}
