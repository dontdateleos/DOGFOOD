import SwiftUI
import StoreKit
import AppCore

/* The Uptempo subscription with StoreKit 2 (named SubStore: `Store` is the data module). The
   whole app is paid by subscription after a free trial. Started once at launch
   (PacemadeApp.init): loads the two products, listens to Transaction.updates for the whole run
   (renewals, refunds, Ask to Buy approvals, offer codes redeemed in the App Store), and reads
   Transaction.currentEntitlements for an active subscription; read again each time the app comes
   to the front. Every transaction is finished once its entitlement is read; an unverified one
   never counts. Apple handles the payment itself; nothing about it is stored here.

   Who gets in is AppCore `AccessGate` (Access.swift): `answer` is what StoreKit said this launch,
   `saved` the last active entitlement it confirmed (UserDefaults "pm.subSaved"), so a slow or
   offline launch never locks out someone who is paying. What the paywall says comes from AppCore
   `Paywall`. Debug launches with -PMUnlocked YES (the default for screenshot and UI test runs,
   Launch.swift) skip the gate; a Release build has no way round it. */
@MainActor @Observable
final class SubStore {
    static let shared = SubStore()

    private(set) var products: [Product] = []
    /// Per product id: whether this Apple ID can still have its introductory offer.
    private(set) var eligible: [String: Bool] = [:]
    /// What StoreKit has said about the entitlement this launch.
    private(set) var answer: StoreAnswer = .waiting
    /// The last active entitlement StoreKit confirmed on this phone.
    private(set) var saved: SavedEntitlement? = SubStore.readSaved()
    private(set) var loading = false
    private(set) var loadFailed = false
    /// Moves on every 15 s, so `access` is worked out again as time passes (the first wait ends,
    /// a period runs out).
    private var tick = Date()
    @ObservationIgnored private var startedAt = Date()
    /// Debug only: the gate is skipped (-PMUnlocked; Launch.swift).
    @ObservationIgnored private var unlocked = false
    /// Debug only: -PMScreen paywall, the gate shut whatever StoreKit says.
    @ObservationIgnored private var lockedShot = false

    @ObservationIgnored private var listener: Task<Void, Never>? = nil
    @ObservationIgnored private var clock: Task<Void, Never>? = nil

    /// The Settings line: live when StoreKit has answered, the saved one while it hasn't.
    var status: SubStatus {
        switch answer {
        case .active(let s): return s
        case .none: return .none
        case .waiting: return saved?.status ?? .none
        }
    }
    var isSubscribed: Bool { if case .active = answer { return true }; return false }
    /// StoreKit hasn't answered and nothing is saved: the Settings line says so.
    var checking: Bool { answer == .waiting && saved == nil }

    /// Who gets in now.
    var access: Access {
        if lockedShot { return .locked }
        if unlocked { return .subscribed(SubStatus(active: true)) }
        // TestFlight with no plans to sell yet (the subscriptions not set up in App Store Connect):
        // testers get in rather than meet a paywall that can't load. Once the plans load, the
        // paywall works in TestFlight as it will in the App Store.
        if Self.testFlight, loadFailed, !isSubscribed { return .subscribed(SubStatus(active: true)) }
        return AccessGate.decide(answer, saved: saved, waited: tick.timeIntervalSince(startedAt), now: tick)
    }

    /// A TestFlight install (its receipt is the sandbox one); never true in the App Store.
    static let testFlight: Bool = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    func start(unlocked: Bool = false, lockedShot: Bool = false) {
        guard listener == nil else { return }
        self.unlocked = unlocked
        self.lockedShot = lockedShot
        startedAt = Date(); tick = startedAt
        listener = Task { [unowned self] in
            for await result in StoreKit.Transaction.updates { await self.handle(result) }
        }
        clock = Task { [unowned self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                self.tick = Date()
            }
        }
        Task { await self.refresh(); await self.load() }
    }

    func load() async {
        loading = true
        defer { loading = false }
        do {
            let found = try await Product.products(for: SubProducts.all)
            products = found
            loadFailed = found.isEmpty
            var e: [String: Bool] = [:]
            for p in found {
                if let sub = p.subscription { e[p.id] = await sub.isEligibleForIntroOffer }
            }
            eligible = e
        } catch {
            loadFailed = true
        }
    }

    /// The plans as the paywall reads them.
    var plans: [SubPlan] { products.compactMap { planFor($0) } }

    private func planFor(_ p: Product) -> SubPlan? { Self.plan(p, eligible: eligible[p.id] ?? false) }

    static func plan(_ p: Product, eligible: Bool = false) -> SubPlan? {
        guard let sub = p.subscription else { return nil }
        let style = p.priceFormatStyle
        return SubPlan(id: p.id, price: p.price, period: period(sub.subscriptionPeriod), trial: trial(sub.introductoryOffer),
                        eligible: eligible, format: { style.format($0) })
    }

    /// Only a free introductory offer counts as a trial (its length times its count).
    static func trial(_ offer: Product.SubscriptionOffer?) -> SubPeriod? {
        guard let o = offer, o.paymentMode == .freeTrial else { return nil }
        var t = period(o.period)
        t.value *= max(o.periodCount, 1)
        return t
    }

    static func period(_ p: Product.SubscriptionPeriod) -> SubPeriod {
        let unit: SubPeriod.Unit
        switch p.unit {
        case .day: unit = .day
        case .week: unit = .week
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: unit = .month
        }
        return SubPeriod(p.value, unit)
    }

    /// Reads the entitlements again: open while a verified, unrevoked transaction for one of the
    /// two products is current. Then keeps (or drops) the saved entitlement (AccessGate.save).
    func refresh() async {
        var latest: StoreKit.Transaction? = nil
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, SubProducts.all.contains(t.productID), t.revocationDate == nil else { continue }
            if let e = t.expirationDate, e < Date() { continue }
            if latest == nil || (t.expirationDate ?? .distantFuture) > (latest?.expirationDate ?? .distantPast) { latest = t }
        }
        if let t = latest {
            let renews = await willRenew(t)
            let trial = t.offerType == StoreKit.Transaction.OfferType.introductory
            answer = .active(SubStatus(active: true, expires: t.expirationDate, willRenew: renews, inTrial: trial))
        } else {
            answer = .none
        }
        tick = Date()
        saved = AccessGate.save(answer, previous: saved, now: tick)
        Self.writeSaved(saved)
    }

    private static let savedKey = "pm.subSaved"

    nonisolated private static func readSaved() -> SavedEntitlement? {
        guard let d = UserDefaults.standard.data(forKey: savedKey) else { return nil }
        return try? JSONDecoder().decode(SavedEntitlement.self, from: d)
    }

    private static func writeSaved(_ s: SavedEntitlement?) {
        if let s, let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: savedKey) }
        else { UserDefaults.standard.removeObject(forKey: savedKey) }
    }

    /// Whether the group's subscription renews (false once cancelled in Settings). Read by the
    /// transaction's group, so it does not need the products to have loaded; when StoreKit cannot
    /// say, false (never "renews" for a subscription that may have been cancelled).
    private func willRenew(_ t: StoreKit.Transaction) async -> Bool {
        var states: [Product.SubscriptionInfo.Status] = []
        if let group = t.subscriptionGroupID, let got = try? await Product.SubscriptionInfo.status(for: group) { states = got }
        else if let sub = products.first?.subscription, let got = try? await sub.status { states = got }
        for s in states {
            if case .verified(let info) = s.renewalInfo, s.state == .subscribed || s.state == .inGracePeriod { return info.willAutoRenew }
        }
        return false
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>) async {
        switch result {
        case .verified(let t):
            await t.finish()
            await refresh()
        case .unverified(let t, _):
            // Never counts; finished so it isn't delivered again on every launch.
            await t.finish()
        }
    }

    /// How a purchase or restore went. `.failed` carries words for the person, never StoreKit's own.
    enum Outcome: Equatable { case done, cancelled, pending, nothing, failed(String) }

    static let offlineText = "Couldn\u{2019}t reach the App Store. Check your connection and try again."

    /// StoreKit's errors in plain words.
    static func outcome(_ error: Error) -> Outcome {
        if let e = error as? StoreKitError {
            switch e {
            case .userCancelled: return .cancelled
            case .networkError: return .failed(offlineText)
            case .notAvailableInStorefront: return .failed("Uptempo isn\u{2019}t sold in this country\u{2019}s App Store yet.")
            default: return .failed("The App Store couldn\u{2019}t finish that. Try again in a moment.")
            }
        }
        if let e = error as? Product.PurchaseError, case .purchaseNotAllowed = e {
            return .failed("Purchases aren\u{2019}t allowed on this iPhone (Screen Time). Check Settings and try again.")
        }
        if (error as NSError).domain == NSURLErrorDomain { return .failed(offlineText) }
        return .failed("The App Store couldn\u{2019}t finish that. Try again in a moment.")
    }

    func buy(_ id: String) async -> Outcome {
        if products.isEmpty { await load() }
        guard let p = products.first(where: { $0.id == id }) else { return .failed("That plan isn\u{2019}t available right now. Try again in a moment.") }
        do {
            let r = try await p.purchase()
            switch r {
            case .success(let v):
                switch v {
                case .verified(let t):
                    await t.finish()
                    await refresh()
                    return .done
                case .unverified(let t, _):
                    await t.finish()
                    return .failed("Apple couldn\u{2019}t confirm the purchase. Try Restore purchases.")
                }
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .cancelled
            }
        } catch {
            return Self.outcome(error)
        }
    }

    /// Restore purchases: asks the App Store for this Apple ID's transactions (may ask to sign in).
    func restore() async -> Outcome {
        do {
            try await AppStore.sync()
            await refresh()
            return isSubscribed ? .done : .nothing
        } catch {
            return Self.outcome(error)
        }
    }

    /// Redeem code: Apple's offer code sheet. A redeemed code arrives through Transaction.updates.
    func redeemCode() async {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let s = scene else { return }
        try? await AppStore.presentOfferCodeRedeemSheet(in: s)
        await refresh()
    }
}
