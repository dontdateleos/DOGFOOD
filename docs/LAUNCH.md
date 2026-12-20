# Launch: pricing, legal and what is left

## Pricing (decided 2026-12-20)

One auto-renewable subscription group, **"Uptempo Plus"**, priced from the **Australian** storefront:

| Plan | Product ID | Price | Free trial (introductory offer) |
|---|---|---|---|
| Monthly | `com.touringgroup.dogfood.plus.monthly` | A$14.99 | 7 days ("1 week") |
| Annual | `com.touringgroup.dogfood.plus.annual` | A$119.99 (A$10.00/mo, save 33%) | 14 days ("2 weeks") |

- Annual is pre-selected on the paywall with its saving, worked out from the real local prices
  (other countries' prices are Apple's equivalents, not exactly 33% apart).
- Launch promo: **offer codes, 1 month free**, for TestFlight testers, friends and launch-week posts
  (local gyms and run clubs). Redeemed from the paywall's "Redeem code" or the App Store.
- Trials and codes live in App Store Connect only; the app reads them from StoreKit.
- Join the **App Store Small Business Program** (under US$1M a year): Apple's cut drops from 30% to 15%.

## Legal (done in the app, build 2026.11.30.273)

- **Privacy policy:** rewritten with no placeholders, in Settings → Version & legal, and as a standalone page in `docs/privacy.html`. It says what is true today: data stays on the phone, Apple Health is read-only, nothing is sold, no ads, no analytics. It also names the two off-by-default extras (Health Shortcut, personal sync).
- **Terms:** Apple's standard licence agreement (link in the app), plus a short plain section: not medical advice, train at your own risk, subscriptions are billed by Apple, and Australian Consumer Law rights are untouched. No custom Terms needed until a lawyer looks at it.
- **Medical disclaimer:** a one-time "Before you start" screen with an **I understand** button, shown once per install. Automated test runs skip it.
- The old draft with `[COMPANY NAME]`, Stripe and Oura/Garmin sections is gone. It described a server and account system the app does not have.

### Still needed from you before submitting

1. **A contact route.** The policy says "use the support link on Dogfood's App Store page". App Store Connect needs a real **Support URL** and the **Privacy Policy URL** (see 2).
2. **A public URL for the privacy policy.** Apple requires a web address, not only in-app text. `docs/privacy.html` is ready. Easiest: turn on GitHub Pages for the repo (Settings → Pages → deploy from `main` / `docs`), which gives `https://<owner>.github.io/dogfood/privacy.html`. Needs your go-ahead, since it publishes the page.
3. **Confirm "independent developer in Australia"** is how you want to be described, and whether you will trade as a business name.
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

## Subscriptions: built (StoreKit 2), nothing locked yet

- App: `native/App/PlusStore.swift` (products, purchase, Transaction.updates, entitlements,
  Restore, Redeem code), `native/App/PaywallView.swift` (the paywall and Settings › Uptempo Plus),
  words and sums in AppCore `Paywall.swift`. `native/StoreKit/Uptempo.storekit` lets Xcode's
  simulator sell both products with their trials and a 1-month code (A$, Australian storefront).
- **Still a decision: what is free and what is Plus.** AppCore `PlusGate.policy` is `.off`, so
  nothing is locked. `.hardAfterTrial` locks everything but logging, history and backup once the
  trial ends; `.freeCore` locks only the adaptive plan, Charge, fuel targets and the coach key.
  Where each would hook in is written above `PlusGate`.
- The paywall carries what guideline 3.1.2 asks: price, period, trial length, auto-renewal, how
  to cancel, Restore purchases, links to the licence agreement and the privacy policy.

### App Store Connect setup (yours)

1. **Agreements, Tax, and Banking:** sign the **Paid Apps** agreement; add bank and tax details.
2. **Subscriptions → create group** "Uptempo Plus" (localised display name "Uptempo Plus").
3. **Monthly:** reference name "Uptempo Plus Monthly", product ID
   `com.touringgroup.dogfood.plus.monthly`, duration 1 month; price: base country Australia,
   A$14.99 (let Apple set the others); localisation (display name, description); review
   screenshot of the paywall. **Introductory offer:** all countries, free, 1 week.
4. **Annual:** "Uptempo Plus Annual", `com.touringgroup.dogfood.plus.annual`, 1 year, A$119.99;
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
- [ ] Privacy Policy URL and Support URL set
- [ ] App Privacy answers entered (see `docs/app-store-review.md`)
- [ ] Reviewer notes pasted, plus a sandbox account note if the paywall gates anything
- [ ] Age rating: 4+; category Health & Fitness
- [ ] Screenshots (6.7" and 6.1"), subtitle, keywords
- [ ] Final TestFlight build checked on a real phone: Health permission, widget, Live Activity, notifications


## Support and policy URLs (set)
- Support URL: https://github.com/dontdateleos/dogfood/issues (public issue tracker; the policy asks people not to post personal details).
- Privacy Policy URL: https://dontdateleos.github.io/dogfood/privacy.html once GitHub Pages serves `docs/` (Settings, Pages, branch main, folder /docs). Open it in a browser to confirm it loads before submitting.
- Replace with a real support email or site when you have one.
