import XCTest
import Foundation
@testable import AppCore

/* The Uptempo subscription's paywall words and sums, with made-up products (US and Australian prices). */
final class PaywallTests: XCTestCase {
    /// "$6.67": two places, rounded half up, as a currency format does.
    func usd(_ d: Decimal) -> String { "$" + money(d) }
    func aud(_ d: Decimal) -> String { "A$" + money(d) }
    func money(_ d: Decimal) -> String {
        var v = d, r = Decimal()
        NSDecimalRound(&r, &v, 2, .plain)
        return String(format: "%.2f", NSDecimalNumber(decimal: r).doubleValue)
    }

    func plans(monthly: Decimal = 9.99, annual: Decimal = 79.99, eligible: Bool = true, fmt: ((Decimal) -> String)? = nil) -> [SubPlan] {
        let f = fmt ?? usd
        return [SubPlan(id: SubProducts.monthly, price: monthly, period: SubPeriod(1, .month), trial: SubPeriod(1, .week), eligible: eligible, format: f),
                SubPlan(id: SubProducts.annual, price: annual, period: SubPeriod(1, .year), trial: SubPeriod(14, .day), eligible: eligible, format: f)]
    }

    func testAnnualPreselectedWithSaving() {
        let p = Paywall(plans: plans())
        XCTAssertEqual(p.selectedID, SubProducts.annual)
        XCTAssertEqual(p.options.map(\.id), [SubProducts.annual, SubProducts.monthly])
        let a = p.options[0], m = p.options[1]
        XCTAssertEqual(a.title, "Annual")
        XCTAssertTrue(a.selected)
        XCTAssertEqual(a.price, "$79.99/yr")
        XCTAssertEqual(a.detail, "$6.67/mo, billed $79.99/yr")
        XCTAssertEqual(a.badge, "Save 33%")
        XCTAssertEqual(a.trial, "14-day free trial")
        XCTAssertEqual(m.title, "Monthly")
        XCTAssertEqual(m.price, "$9.99/mo")
        XCTAssertEqual(m.detail, "Billed monthly")
        XCTAssertNil(m.badge)
        XCTAssertEqual(m.trial, "7-day free trial")
        XCTAssertFalse(m.selected)
    }

    func testSaveFromRealPrices() {
        // 79.99 against 119.88 is 33.27% off: rounded down.
        XCTAssertEqual(Paywall(plans: plans()).savePercent, 33)
        // Local prices that aren't 33% apart (made-up AUD tiers): 129.99 against 12 × 14.99 = 179.88 → 27.7%.
        let au = Paywall(plans: plans(monthly: 14.99, annual: 129.99, fmt: aud))
        XCTAssertEqual(au.savePercent, 27)
        XCTAssertEqual(au.options[0].badge, "Save 27%")
        XCTAssertEqual(au.options[0].detail, "A$10.83/mo, billed A$129.99/yr")
        // The launch prices (Australian storefront): 119.99 against 12 × 14.99 = 179.88 → 33.3%.
        let launch = Paywall(plans: plans(monthly: 14.99, annual: 119.99, fmt: aud))
        XCTAssertEqual(launch.options[0].badge, "Save 33%")
        XCTAssertEqual(launch.options[0].detail, "A$10.00/mo, billed A$119.99/yr")
        XCTAssertEqual(launch.priceLine, "14-day free trial, then A$119.99 a year.")
        // No saving: no badge.
        XCTAssertNil(Paywall(plans: plans(monthly: 5, annual: 60)).savePercent)
        XCTAssertNil(Paywall(plans: plans(monthly: 5, annual: 70)).options[0].badge)
        // One plan only: nothing to compare.
        XCTAssertNil(Paywall(plans: [plans()[1]]).savePercent)
    }

    func testPerMonth() {
        let ps = plans()
        XCTAssertEqual(Paywall.perMonth(ps[1]), "$6.67/mo")
        XCTAssertNil(Paywall.perMonth(ps[0]))
    }

    func testTrialWording() {
        XCTAssertEqual(Paywall.trialText(SubPeriod(7, .day)), "7-day free trial")
        XCTAssertEqual(Paywall.trialText(SubPeriod(1, .week)), "7-day free trial")
        XCTAssertEqual(Paywall.trialText(SubPeriod(2, .week)), "14-day free trial")
        XCTAssertEqual(Paywall.trialText(SubPeriod(14, .day)), "14-day free trial")
        XCTAssertEqual(Paywall.trialText(SubPeriod(1, .month)), "1-month free trial")
    }

    func testTermsAboveButton() {
        let p = Paywall(plans: plans())
        XCTAssertEqual(p.terms, ["14-day free trial, then $79.99 a year.",
                                 "Renews automatically at $79.99 every year until you cancel.",
                                 "Cancel anytime in Settings \u{203A} Apple ID \u{203A} Subscriptions, at least 24 hours before it renews.",
                                 "Cancel at least 24 hours before the trial ends and you won\u{2019}t be charged."])
        let m = Paywall(plans: plans(), selected: SubProducts.monthly)
        XCTAssertEqual(m.priceLine, "7-day free trial, then $9.99 a month.")
        XCTAssertEqual(m.renewLine, "Renews automatically at $9.99 every month until you cancel.")
        // Trial already used: the price alone.
        let used = Paywall(plans: plans(eligible: false))
        XCTAssertEqual(used.priceLine, "$79.99 a year.")
        XCTAssertNil(used.options[0].trial)
        // No trial to cancel: no trial line.
        XCTAssertEqual(used.terms.count, 3)
        // Nothing loaded: nothing claimed.
        XCTAssertEqual(Paywall(plans: []).terms, [])
    }

    func testButton() {
        XCTAssertEqual(Paywall(plans: plans()).button, "Start 14-day free trial")
        XCTAssertEqual(Paywall(plans: plans(), selected: SubProducts.monthly).button, "Start 7-day free trial")
        XCTAssertEqual(Paywall(plans: plans(eligible: false)).button, "Subscribe")
        var noTrial = plans(); noTrial[1].trial = nil
        XCTAssertEqual(Paywall(plans: noTrial).button, "Subscribe")
        // An unknown selection falls back to annual.
        XCTAssertEqual(Paywall(plans: plans(), selected: "nope").selectedID, SubProducts.annual)
    }

    func testStatus() {
        let tz = TimeZone(identifier: "Australia/Brisbane")!
        let jan12 = ISO8601DateFormatter().date(from: "2027-01-12T09:00:00+10:00")!
        XCTAssertEqual(SubStatus.none.text(timeZone: tz), "Not subscribed")
        XCTAssertEqual(SubStatus(active: true, expires: jan12).text(timeZone: tz), "Renews 12 Jan")
        XCTAssertEqual(SubStatus(active: true, expires: jan12, willRenew: false).text(timeZone: tz), "Ends 12 Jan")
        XCTAssertEqual(SubStatus(active: true, expires: jan12, inTrial: true).text(timeZone: tz), "Free trial \u{00B7} ends 12 Jan")
        XCTAssertEqual(SubStatus(active: true, expires: jan12, willRenew: false, inTrial: true).text(timeZone: tz), "Free trial \u{00B7} ends 12 Jan")
    }

    func testNoPlusWording() {
        // One subscription, no tier: nothing the person reads says "Plus".
        let words = [Paywall.title, Paywall.tagline, Paywall.lockedTagline, Paywall.startTagline, Paywall.keepLine,
                     Paywall.cancelLine, Paywall.trialCancelLine, SubProducts.group] + Paywall.features + Paywall(plans: plans()).terms
        for w in words { XCTAssertFalse(w.contains("Plus"), w) }
    }
}
