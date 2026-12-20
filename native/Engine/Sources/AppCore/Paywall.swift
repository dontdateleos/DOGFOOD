import Foundation

/* Uptempo Plus: the paywall's words and sums, and the gate (docs/LAUNCH.md).

   The App (PlusStore.swift, PaywallView.swift) reads the two products from the App Store with
   StoreKit 2 and hands each over as a `PlusPlan`: its id, price, billing period, free trial (the
   introductory offer set in App Store Connect, never written here) and whether this Apple ID can
   still have it. Prices are formatted by the product's own currency format (`format`), so the
   words are right in any App Store country; the saving is worked out from the real prices,
   since local prices are not an exact 33% apart. Nothing here imports StoreKit, so it is tested
   on Linux. */

/// A billing or trial length: 7 days, 2 weeks, 1 month, 1 year.
public struct PlusPeriod: Equatable, Sendable {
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
public struct PlusPlan {
    public var id: String
    public var price: Decimal
    public var period: PlusPeriod
    /// The free trial (an introductory offer paid as "free"), if the product has one.
    public var trial: PlusPeriod?
    /// Whether this Apple ID can still have the introductory offer (one per subscription group).
    public var eligible: Bool
    /// The product's own price format (StoreKit's `priceFormatStyle`): "$79.99", "A$129.99".
    public var format: (Decimal) -> String

    public init(id: String, price: Decimal, period: PlusPeriod, trial: PlusPeriod?, eligible: Bool, format: @escaping (Decimal) -> String) {
        self.id = id; self.price = price; self.period = period; self.trial = trial; self.eligible = eligible; self.format = format
    }

    /// The trial this person would get now: there, and still eligible.
    public var trialNow: PlusPeriod? { eligible ? trial : nil }
    var perYear: Decimal { price * period.perYear }
}

public enum PlusProducts {
    public static let group = "Uptempo Plus"
    public static let monthly = "com.touringgroup.dogfood.plus.monthly"
    public static let annual = "com.touringgroup.dogfood.plus.annual"
    public static let all = [annual, monthly]
}

/// What the paywall shows for a set of plans and the one picked.
public struct Paywall {
    public static let title = "Uptempo Plus"
    public static let tagline = "Training that keeps up with you."
    public static let features = [
        "A plan that adapts to your Charge every morning",
        "Recovery, sleep and fuel read from Apple Health",
        "Blocks, goals and progress that build week on week",
    ]
    public static let cancelLine = "Cancel anytime in Settings \u{203A} Apple ID \u{203A} Subscriptions, at least 24 hours before it renews."
    /// Apple's standard licence agreement (Settings › Legal › Terms names it).
    public static let termsURL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
    /// The privacy policy's public page (docs/privacy.html on GitHub Pages; docs/LAUNCH.md).
    public static let privacyURL = "https://dontdateleos.github.io/dogfood/privacy.html"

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

    public let plans: [PlusPlan]
    public let selectedID: String

    /// Annual is picked unless another id is given (or there is no annual).
    public init(plans: [PlusPlan], selected: String? = nil) {
        // Annual first, then monthly, then anything else.
        let order = PlusProducts.all
        self.plans = plans.sorted { (order.firstIndex(of: $0.id) ?? 9) < (order.firstIndex(of: $1.id) ?? 9) }
        let ids = self.plans.map(\.id)
        if let s = selected, ids.contains(s) { selectedID = s }
        else { selectedID = ids.contains(PlusProducts.annual) ? PlusProducts.annual : (ids.first ?? "") }
    }

    public var selected: PlusPlan? { plans.first { $0.id == selectedID } }
    var annual: PlusPlan? { plans.first { $0.period.unit == .year } }
    var monthly: PlusPlan? { plans.first { $0.period.unit == .month && $0.period.value == 1 } }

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
    public static func perMonth(_ p: PlusPlan) -> String? {
        guard p.period.unit == .year else { return nil }
        return p.format(p.price / Decimal(12 * max(p.period.value, 1))) + "/mo"
    }

    public static func trialText(_ t: PlusPeriod) -> String { "\(t.hyphenated) free trial" }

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

    /// The three lines above the button, in order.
    public var terms: [String] { selected == nil ? [] : [priceLine, renewLine, Self.cancelLine] }

    /// "Start 14-day free trial" when this Apple ID can have the selected plan's trial; else "Subscribe".
    public var button: String {
        guard let t = selected?.trialNow else { return "Subscribe" }
        return "Start \(Self.trialText(t))"
    }
}

/// The Settings row's line for the subscription.
public struct PlusStatus: Equatable {
    public var active: Bool
    /// When the current period ends.
    public var expires: Date?
    /// False when cancelled: it ends at `expires` instead of renewing.
    public var willRenew: Bool
    public var inTrial: Bool
    public init(active: Bool, expires: Date? = nil, willRenew: Bool = true, inTrial: Bool = false) {
        self.active = active; self.expires = expires; self.willRenew = willRenew; self.inTrial = inTrial
    }
    public static let none = PlusStatus(active: false)

    /// "Active · renews 12 Jan", "Trial · renews 12 Jan", "Active · ends 12 Jan", "Not subscribed".
    public func text(timeZone: TimeZone = .current) -> String {
        guard active else { return "Not subscribed" }
        let head = inTrial ? "Trial" : "Active"
        guard let e = expires else { return head }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = timeZone; f.dateFormat = "d MMM"
        return "\(head) \u{00B7} \(willRenew ? "renews" : "ends") \(f.string(from: e))"
    }
}

/* The gate: what Plus unlocks. Not decided yet, so the policy is `.off` and nothing is locked in
   this build. When it is decided, set `PlusGate.policy` and ask `PlusGate.locks(_:isPlus:)` where
   each feature starts:
     .plan       BuildView (Plan's block and week) and TrainView's adapted session
     .charge     RecoverView's Charge and why, the Low Charge note (LowChargeMorning)
     .fuel       FuelView's targets and meal plan
     .coach      the coach key / personal sync page in Settings
   Logging, history, export and restore stay free under every policy (someone who stops paying
   keeps their data and can take it with them). `.hardAfterTrial` locks everything else once the
   App Store trial ends (the trial itself is an active subscription, so `isPlus` is true during
   it); `.freeCore` keeps logging and the plain plan free and locks the adaptive parts. */
public enum PlusGate {
    public enum Policy: String, CaseIterable, Sendable { case off, hardAfterTrial, freeCore }
    public enum Feature: String, CaseIterable, Sendable {
        case logging, history, backup, plan, adaptive, charge, fuel, coach
        /// Free under every policy: the person's own data.
        public var alwaysFree: Bool { self == .logging || self == .history || self == .backup }
    }

    /// The one switch. `.off` until the owner decides.
    public static let policy: Policy = .off

    public static func locks(_ f: Feature, isPlus: Bool, policy: Policy = policy) -> Bool {
        if isPlus || f.alwaysFree { return false }
        switch policy {
        case .off: return false
        case .hardAfterTrial: return true
        case .freeCore: return f == .adaptive || f == .charge || f == .fuel || f == .coach
        }
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
