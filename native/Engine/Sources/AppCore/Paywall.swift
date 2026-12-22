import Foundation

/* The Uptempo subscription: the paywall's words and sums (docs/LAUNCH.md). The whole app is paid
   by subscription after a free trial; there is no free version and no second tier. Who gets in is
   AccessGate (Access.swift).

   The App (SubStore.swift, PaywallView.swift) reads the two products from the App Store with
   StoreKit 2 and hands each over as a `SubPlan`: its id, price, billing period, free trial (the
   introductory offer set in App Store Connect, never written here) and whether this Apple ID can
   still have it. Prices are formatted by the product's own currency format (`format`), so the
   words are right in any App Store country; the saving is worked out from the real prices,
   since local prices are not an exact 33% apart. Nothing here imports StoreKit, so it is tested
   on Linux. */

/// A billing or trial length: 7 days, 2 weeks, 1 month, 1 year.
public struct SubPeriod: Equatable, Sendable {
    public enum Unit: String, Sendable { case day, week, month, year }
    public var unit: Unit
    public var value: Int
    public init(_ value: Int, _ unit: Unit) { self.value = value; self.unit = unit }

    /// How many of this period make a year (12 for a month, 1 for a year, 52 for a week).
    var perYear: Decimal {
        let v = Decimal(max(value, 1))
        switch unit {
        case .day: return Decimal(365) / v
        case .week: return Decimal(52) / v
        case .month: return Decimal(12) / v
        case .year: return 1 / v
        }
    }

    /// "7-day", "14-day", "1-month", "1-year": weeks read as days (App Store Connect's "1 week"
    /// trial is a 7-day trial).
    public var hyphenated: String {
        switch unit {
        case .day: return "\(value)-day"
        case .week: return "\(value * 7)-day"
        case .month: return "\(value)-month"
        case .year: return "\(value)-year"
        }
    }

    /// "month", "year", "3 months": what one renewal covers.
    public var noun: String {
        let base = unit.rawValue
        return value == 1 ? base : "\(value) \(base)s"
    }

    /// "/mo", "/yr", "/wk", "/day"; "/3 mo" for longer ones.
    public var short: String {
        let s = ["day": "day", "week": "wk", "month": "mo", "year": "yr"][unit.rawValue]!
        return value == 1 ? "/\(s)" : "/\(value) \(s)"
    }

    /// "monthly", "yearly", "every 3 months".
    public var adverb: String {
        if value == 1 { return ["day": "daily", "week": "weekly", "month": "monthly", "year": "yearly"][unit.rawValue]! }
        return "every \(noun)"
    }
}

/// One subscription as the App Store gives it, in the terms the paywall needs.
public struct SubPlan {
    public var id: String
    public var price: Decimal
    public var period: SubPeriod
    /// The free trial (an introductory offer paid as "free"), if the product has one.
    public var trial: SubPeriod?
    /// Whether this Apple ID can still have the introductory offer (one per subscription group).
    public var eligible: Bool
    /// The product's own price format (StoreKit's `priceFormatStyle`): "$79.99", "A$129.99".
    public var format: (Decimal) -> String

    public init(id: String, price: Decimal, period: SubPeriod, trial: SubPeriod?, eligible: Bool, format: @escaping (Decimal) -> String) {
        self.id = id; self.price = price; self.period = period; self.trial = trial; self.eligible = eligible; self.format = format
    }

    /// The trial this person would get now: there, and still eligible.
    public var trialNow: SubPeriod? { eligible ? trial : nil }
    var perYear: Decimal { price * period.perYear }
}

/// The two products. Their ids keep the ".plus." made before the one-tier decision: an App Store
/// product id can't be changed or reused once created, and nobody sees it.
public enum SubProducts {
    public static let group = "Uptempo"
    public static let monthly = "com.touringgroup.dogfood.monthly"
    public static let annual = "com.touringgroup.dogfood.annual"
    public static let all = [annual, monthly]
}

/// What the paywall shows for a set of plans and the one picked.
public struct Paywall {
    public static let title = "Uptempo"
    public static let tagline = "Training that keeps up with you."
    /// Over the plans when the trial or subscription has ended (the locked paywall).
    public static let lockedTagline = "Your free trial has ended. Subscribe to keep training with Uptempo."
    /// Over the plans the first time, right after the first run.
    public static let startTagline = "Start your free trial. Your first week is ready."
    /// Under the plans while locked: the person's data stays theirs.
    public static let keepLine = "Your data stays on this phone. You can export it or delete your account without subscribing."
    public static let features = [
        "A plan that adapts to your Charge every morning",
        "Recovery, sleep and fuel read from Apple Health",
        "Blocks, goals and progress that build week on week",
    ]
    public static let cancelLine = "Cancel anytime in Settings \u{203A} Apple ID \u{203A} Subscriptions, at least 24 hours before it renews."
    /// With a free trial: when cancelling costs nothing.
    public static let trialCancelLine = "Cancel at least 24 hours before the trial ends and you won\u{2019}t be charged."
    /// Apple's standard licence agreement (Settings › Legal › Terms names it).
    public static let termsURL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
    /// The privacy policy's public page on the studio's site (the same policy as docs/privacy.html, which
    /// the site is built from; the App Store listing gives this address too).
    public static let privacyURL = "https://thinkswim.com.au/uptempo-privacy.html"

    public struct Option: Equatable {
        public var id: String
        public var title: String
        /// "$79.99/yr"
        public var price: String
        /// "$6.67/mo, billed $79.99/yr"
        public var detail: String
        /// "Save 33%"
        public var badge: String?
        /// "14-day free trial"
        public var trial: String?
        public var selected: Bool
    }

    public let plans: [SubPlan]
    public let selectedID: String

    /// Annual is picked unless another id is given (or there is no annual).
    public init(plans: [SubPlan], selected: String? = nil) {
        // Annual first, then monthly, then anything else.
        let order = SubProducts.all
        self.plans = plans.sorted { (order.firstIndex(of: $0.id) ?? 9) < (order.firstIndex(of: $1.id) ?? 9) }
        let ids = self.plans.map(\.id)
        if let s = selected, ids.contains(s) { selectedID = s }
        else { selectedID = ids.contains(SubProducts.annual) ? SubProducts.annual : (ids.first ?? "") }
    }

    public var selected: SubPlan? { plans.first { $0.id == selectedID } }
    var annual: SubPlan? { plans.first { $0.period.unit == .year } }
    var monthly: SubPlan? { plans.first { $0.period.unit == .month && $0.period.value == 1 } }

    /// The yearly plan's saving over twelve months of the monthly one, in whole percent rounded
    /// down (never claims more than it saves); nil when there is no saving to show.
    public var savePercent: Int? {
        guard let a = annual, let m = monthly, m.perYear > 0 else { return nil }
        let frac = (1 - a.perYear / m.perYear) * 100
        var f = frac, out = Decimal()
        NSDecimalRound(&out, &f, 0, .down)
        let n = NSDecimalNumber(decimal: out).intValue
        return n >= 1 ? n : nil
    }

    /// "$6.67/mo": a yearly price spread over its months.
    public static func perMonth(_ p: SubPlan) -> String? {
        guard p.period.unit == .year else { return nil }
        return p.format(p.price / Decimal(12 * max(p.period.value, 1))) + "/mo"
    }

    public static func trialText(_ t: SubPeriod) -> String { "\(t.hyphenated) free trial" }

    public var options: [Option] {
        plans.map { p in
            let priced = p.format(p.price) + p.period.short
            let detail: String
            if let pm = Self.perMonth(p) { detail = "\(pm), billed \(priced)" } else { detail = "Billed \(p.period.adverb)" }
            let name = p.period.unit == .year && p.period.value == 1 ? "Annual" : p.period.unit == .month && p.period.value == 1 ? "Monthly" : p.period.adverb.capitalized
            return Option(id: p.id, title: name, price: priced, detail: detail,
                          badge: p.period.unit == .year ? savePercent.map { "Save \($0)%" } : nil,
                          trial: p.trialNow.map(Self.trialText), selected: p.id == selectedID)
        }
    }

    /// "14-day free trial, then $79.99 a year." / "$9.99 a month."
    public var priceLine: String {
        guard let p = selected else { return "" }
        let price = p.format(p.price)
        let after = p.period.value == 1 ? "\(price) a \(p.period.noun)" : "\(price) every \(p.period.noun)"
        if let t = p.trialNow { return "\(Self.trialText(t).capitalizedFirst), then \(after)." }
        return "\(after.capitalizedFirst)."
    }

    /// "Renews automatically at $79.99 every year until you cancel."
    public var renewLine: String {
        guard let p = selected else { return "" }
        return "Renews automatically at \(p.format(p.price)) every \(p.period.noun) until you cancel."
    }

    /// The lines above the button, in order: price, renewal, how to cancel (and, with a trial,
    /// that cancelling before it ends costs nothing).
    public var terms: [String] {
        guard let p = selected else { return [] }
        return [priceLine, renewLine, Self.cancelLine] + (p.trialNow == nil ? [] : [Self.trialCancelLine])
    }

    /// "Start 14-day free trial" when this Apple ID can have the selected plan's trial; else "Subscribe".
    public var button: String {
        guard let t = selected?.trialNow else { return "Subscribe" }
        return "Start \(Self.trialText(t))"
    }
}

/// The Settings row's line for the subscription.
public struct SubStatus: Equatable, Sendable {
    public var active: Bool
    /// When the current period ends.
    public var expires: Date?
    /// False when cancelled: it ends at `expires` instead of renewing.
    public var willRenew: Bool
    public var inTrial: Bool
    public init(active: Bool, expires: Date? = nil, willRenew: Bool = true, inTrial: Bool = false) {
        self.active = active; self.expires = expires; self.willRenew = willRenew; self.inTrial = inTrial
    }
    public static let none = SubStatus(active: false)

    /// The Settings row's line: "Free trial · ends 27 Dec", "Renews 12 Jan", "Ends 12 Jan",
    /// "Not subscribed". A trial that will renew still "ends" on that day: billing starts then.
    public func text(timeZone: TimeZone = .current) -> String {
        guard active else { return "Not subscribed" }
        guard let e = expires else { return inTrial ? "Free trial" : "Subscribed" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = timeZone; f.dateFormat = "d MMM"
        let d = f.string(from: e)
        if inTrial { return "Free trial \u{00B7} ends \(d)" }
        return willRenew ? "Renews \(d)" : "Ends \(d)"
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
