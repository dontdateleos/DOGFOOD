# Launch: pricing, legal and what is left

## Pricing (decided 2026-12-20)

The whole app is paid by subscription after a free trial: no free version and no second tier.
One auto-renewable subscription group, **"Uptempo"**, priced from the **Australian** storefront:

| Plan | Product ID | Price | Free trial (introductory offer) |
|---|---|---|---|
| Monthly | `com.touringgroup.dogfood.monthly` | A$10.00 | 7 days ("1 week") |
| Annual | `com.touringgroup.dogfood.annual` | A$80.00 (A$6.67/mo, save 33%) | 14 days ("2 weeks") |

- Annual is pre-selected on the paywall with its saving, worked out from the real local prices
  (other countries' prices are Apple's equivalents, not exactly 33% apart).
- Launch promo: **offer codes, 1 month free**, for TestFlight testers, friends and launch-week posts
  (local gyms and run clubs). Redeemed from the paywall's "Redeem code" or the App Store.
- Trials and codes live in App Store Connect only; the app reads them from StoreKit.
- An App Store product id can't be renamed or reused once created. If the products aren't created yet,
  new ids are possible: change AppCore `SubProducts`, the StoreKit file and this table together.
- Join the **App Store Small Business Program** (under US$1M a year): Apple's cut drops from 30% to 15%.

## Legal (notes as of 23 December 2026; the policy itself is what counts)

- **Privacy policy:** rewritten with no placeholders, in Settings → Version & legal, and as a standalone page in `docs/privacy.html`. Data stays on the phone unless the person turns something on. The app reads Apple Health and, unless switched off, saves logged workouts to it. No ads, no analytics or tracking, nothing sold, and health data is never used for advertising. Section 6 names what can leave the phone, all off by default or done by hand: export, Account & backup (encrypted on the phone first), a coach key (its summary is not encrypted), and the food and exercise names people choose to send.
- **Terms:** Apple's standard licence agreement (link in the app), plus a short plain section: not medical advice, train at your own risk, subscriptions are billed by Apple, and Australian Consumer Law rights are untouched. No custom Terms needed until a lawyer looks at it.
- **Medical disclaimer:** a one-time "Before you start" screen with an **I understand** button, shown once per install. Automated test runs skip it.
- The old draft with `[COMPANY NAME]`, Stripe and Oura/Garmin sections is gone.

### Still needed from you before submitting

1. ~~A contact route.~~ Done 22 December 2026: support@thinkswim.com.au, in the policy and the app.
2. ~~A public URL for the privacy policy.~~ Done: thinkswim.com.au/uptempo-privacy.html, set in App Store Connect. Update that page when a build with new wording ships, not before (1313 has new wording in section 6, so the page is due, with the owner's word).
3. ~~Confirm how you want to be described.~~ Settled 22 December 2026: "Thinkswim, an independent app studio in Australia" (the registered business name), in the policy and in the app.
4. **Lawyer review** once a month goes well (around 100 subscribers): ask for a one-off review of the privacy policy and the medical-advice wording rather than a rewrite.

## Security and privacy (2026-12-20)

- Account backup is encrypted on the phone (AES-GCM, key from the password by PBKDF2, kept in the
  Keychain). The server holds sealed values; record names (keys such as `entry:2026-12-19`) and the
  email stay readable. A forgotten password means the backup can't be read.
- Privacy policy (in the app and `docs/privacy.html`), the Health permission text and the privacy
  manifest now describe Account & backup, the encryption, Supabase (may be outside Australia), the
  Health writes and the Low Charge note. App Privacy answers: `docs/app-store-review.md`.
- Personal sync (the coach key) is back, in Settings › Coach, so its server tables and token functions stay.
- Still yours: in the Supabase dashboard, turn on email confirmation and leaked-password
  protection, check the auth rate limits, and note the project's region for the policy; a trademark
  search for "Uptempo"; whether to publish as yourself or a company; a lawyer's look before paid
  launch.

## Subscriptions: built (StoreKit 2), the app needs one after the trial

- App: `native/App/SubStore.swift` (products, purchase, Transaction.updates, entitlements,
  Restore, Redeem code, the saved entitlement), `native/App/PaywallView.swift` (the paywall, the
  gate over the app, Settings › Subscription), words and sums in AppCore `Paywall.swift`, who gets
  in in AppCore `Access.swift` (`AccessGate`). `native/StoreKit/Uptempo.storekit` lets Xcode's
  simulator sell both products with their trials and a 1-month code (A$, Australian storefront).
- **What people see:** the first run (the setup questions) is never gated; once it is done, the
  paywall covers the app until a trial or subscription is active. Annual is pre-selected. While
  locked the paywall still offers Restore purchases, Redeem code, Export my data and Delete
  account (when signed in). Nothing is deleted or hidden while locked.
- **Never locking out a payer:** the last active entitlement is kept on the phone. While StoreKit
  hasn't answered (offline, slow), the app stays open until that period ends (plus 3 days if it was
  renewing); a renewing period that just ended stays open for 3 days while the renewal arrives.
  A refund or revocation locks at once. Details above `AccessGate`.
- The paywall carries what guideline 3.1.2 asks: price, period, trial length, auto-renewal, how
  to cancel, Restore purchases, links to the licence agreement and the privacy policy.
- Debug builds skip the gate for screenshots and UI tests (`-PMUnlocked`, Launch.swift); Release
  builds can't.

### App Store Connect setup (yours)

1. **Agreements, Tax, and Banking:** sign the **Paid Apps** agreement; add bank and tax details.
2. **Subscriptions → create group** "Uptempo" (localised display name "Uptempo"; people see it
   in their Apple ID's subscriptions).
3. **Monthly:** reference name "Uptempo Monthly", product ID
   `com.touringgroup.dogfood.monthly`, duration 1 month; price: base country Australia,
   A$10.00 (let Apple set the others); localisation (display name, description); review
   screenshot of the paywall. **Introductory offer:** all countries, free, 1 week.
4. **Annual:** "Uptempo Annual", `com.touringgroup.dogfood.annual`, 1 year, A$80.00;
   same localisation and screenshot. **Introductory offer:** free, 2 weeks.
5. Put **Annual at level 1** and Monthly at level 2 in the group (higher level = higher tier;
   switching between them is then an upgrade/downgrade with no double billing).
6. **Offer codes** (on each product, or the one people should land on): "Launch month", free for
   1 month, new subscribers; one-time-use codes for named testers, or a custom code for posts.
7. Users and Access → **Sandbox** → add a tester to try it on a phone before review.
8. Submit both products with the first version that shows the paywall (they ride along with it).

## Submission checklist

- [ ] Paid Apps agreement signed; tax and banking done
- [ ] Subscription group and two products created, with localisation and review screenshot
- [x] Purchase flow built (StoreKit 2)
- [ ] Purchase flow tested in sandbox on a phone
- [x] Privacy Policy URL and Support URL set
- [ ] App Privacy answers entered (see `docs/app-store-review.md`)
- [ ] Reviewer notes pasted, with the sandbox account note (the app needs a subscription after the trial)
- [ ] Age rating: 4+; category Health & Fitness
- [ ] Screenshots (6.9" and 6.7"), promotional text and description pasted from `docs/appstore/listing.md` (rewritten 25 December 2026)
- [ ] Final TestFlight build checked on a real phone: Health permission, widget, Live Activity, notifications


## Support and policy URLs (set)
- Support URL: https://thinkswim.com.au/uptempo-support.html (the policy no longer points to the public issue tracker).
- Privacy Policy URL: https://thinkswim.com.au/uptempo-privacy.html (set in App Store Connect). Open it in a browser to confirm it loads and reads the same as the app before submitting.
- Support email: support@thinkswim.com.au (set 22 December 2026). The site at https://thinkswim.com.au has the support and privacy pages the store listing points to.
