import SwiftUI
import StoreKit
import AppCore

/* Uptempo Plus with StoreKit 2 (named PlusStore: `Store` is the data module). Started once at
   launch (PacemadeApp.init): loads the two products, listens to Transaction.updates for the
   whole run (renewals, refunds, Ask to Buy approvals, offer codes redeemed in the App Store),
   and reads Transaction.currentEntitlements for an active Plus subscription. Every transaction
   is finished once its entitlement is read; an unverified one never grants Plus. Apple handles
   the payment itself; nothing about it is stored here. What the paywall says comes from AppCore
   `Paywall`, what Plus unlocks from AppCore `PlusGate` (off in this build). */
@MainActor @Observable
final class PlusStore {
    static let shared = PlusStore()

    private(set) var products: [Product] = []
    /// Per product id: whether this Apple ID can still have its introductory offer.
    private(set) var eligible: [String: Bool] = [:]
    private(set) var status: PlusStatus = .none
    private(set) var loading = false
    private(set) var loadFailed = false
    var isPlus: Bool { status.active }

    @ObservationIgnored private var listener: Task<Void, Never>? = nil

    func start() {
        guard listener == nil else { return }
        listener = Task { [unowned self] in
            for await result in StoreKit.Transaction.updates { await self.handle(result) }
        }
        Task { await self.load(); await self.refresh() }
    }

    func load() async {
        loading = true
        defer { loading = false }
        do {
            let found = try await Product.products(for: PlusProducts.all)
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
    var plans: [PlusPlan] { products.compactMap { planFor($0) } }

    private func planFor(_ p: Product) -> PlusPlan? { Self.plan(p, eligible: eligible[p.id] ?? false) }

    static func plan(_ p: Product, eligible: Bool = false) -> PlusPlan? {
        guard let sub = p.subscription else { return nil }
        let style = p.priceFormatStyle
        return PlusPlan(id: p.id, price: p.price, period: period(sub.subscriptionPeriod), trial: trial(sub.introductoryOffer),
                        eligible: eligible, format: { style.format($0) })
    }

    /// Only a free introductory offer counts as a trial (its length times its count).
    static func trial(_ offer: Product.SubscriptionOffer?) -> PlusPeriod? {
        guard let o = offer, o.paymentMode == .freeTrial else { return nil }
        var t = period(o.period)
        t.value *= max(o.periodCount, 1)
        return t
    }

    static func period(_ p: Product.SubscriptionPeriod) -> PlusPeriod {
        let unit: PlusPeriod.Unit
        switch p.unit {
        case .day: unit = .day
        case .week: unit = .week
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: unit = .month
        }
        return PlusPeriod(p.value, unit)
    }

    /// Reads the entitlements again: Plus is on while a verified, unrevoked Plus transaction is current.
    func refresh() async {
        var latest: StoreKit.Transaction? = nil
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, PlusProducts.all.contains(t.productID), t.revocationDate == nil else { continue }
            if let e = t.expirationDate, e < Date() { continue }
            if latest == nil || (t.expirationDate ?? .distantFuture) > (latest?.expirationDate ?? .distantPast) { latest = t }
        }
        guard let t = latest else { status = .none; return }
        let renews = await willRenew(t)
        let trial = t.offerType == StoreKit.Transaction.OfferType.introductory
        status = PlusStatus(active: true, expires: t.expirationDate, willRenew: renews, inTrial: trial)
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
            // Never grants Plus; finished so it isn't delivered again on every launch.
            await t.finish()
        }
    }

    enum Outcome: Equatable { case done, cancelled, pending, failed(String) }

    func buy(_ id: String) async -> Outcome {
        guard let p = products.first(where: { $0.id == id }) else { return .failed("That plan isn\u{2019}t available right now.") }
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
            return .failed(error.localizedDescription)
        }
    }

    /// Restore purchases: asks the App Store for this Apple ID's transactions (may ask to sign in).
    func restore() async -> Outcome {
        do {
            try await AppStore.sync()
            await refresh()
            return isPlus ? .done : .failed("No Uptempo Plus subscription found for this Apple ID.")
        } catch {
            return .failed(error.localizedDescription)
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
