# Launch: pricing, legal and what is left

## Pricing (decided)

| Plan | Price | Notes |
|---|---|---|
| Monthly | US$9.99 | Normal range for adaptive workout apps. Easy to raise for new users later. |
| Annual | US$64.99 (inside the US$60–70 target) | About 46% cheaper than twelve months. **Make this the default, pre-selected option.** |

- Add a free trial to the annual plan (7 days is common). Trials lift yearly sign-ups.
- Apple sets the local prices from the US tier (AUD and others). Check them after saving.
- Join the **App Store Small Business Program** (under US$1M a year): Apple's cut drops from 30% to 15%.
- Suggested product IDs: `com.touringgroup.dogfood.plus.monthly`, `com.touringgroup.dogfood.plus.annual`, one subscription group "Dogfood Plus".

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
- `Sync/supabase-4.sql` drops personal sync's tables and its public token functions. Run it once in
  the Supabase SQL editor.
- Still yours: in the Supabase dashboard, turn on email confirmation and leaked-password
  protection, check the auth rate limits, and note the project's region for the policy; a trademark
  search for "Uptempo"; whether to publish as yourself or a company; a lawyer's look before paid
  launch.

## Subscriptions: not built yet

There is no purchase code in the app. A paywall without working purchases would be misleading, so none was added. To build it:

- Needs: paid Apple Developer account, **Paid Apps agreement** with bank and tax details, the two products above created in App Store Connect, and a sandbox tester.
- Needs a decision: **what is free and what is Plus.** Everything free with a trial, or the core logging free and the adaptive plan, recovery score and coach features paid.
- App side: StoreKit 2 (Swift plugin) or RevenueCat. Either needs a device or simulator to test, so it must be built and checked with Xcode.
- Apple's paywall rules (guideline 3.1.2): show the price, billing period and that it auto-renews; links to the privacy policy and the licence agreement; a **Restore purchases** button; the free trial length stated clearly.
- Subscription copy ready to paste into the paywall and App Store description: "Dogfood Plus is US$9.99 a month or US$64.99 a year. Payment is charged to your Apple ID. It renews automatically unless you cancel at least 24 hours before the end of the period. Manage or cancel in Settings → your name → Subscriptions."

## Submission checklist

- [ ] Paid Apps agreement signed; tax and banking done
- [ ] Subscription group and two products created, with localisation and review screenshot
- [ ] Purchase flow built and tested in sandbox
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
