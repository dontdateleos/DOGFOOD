# Uptempo in Swift: the plan

The native SwiftUI app replaced the web app on TestFlight as version 2.0, under the same id, and imports the old
app's data on first launch. Older history is in `LOG.md`.

## Decisions

| | Decision | Date |
|---|---|---|
| Platforms | iPhone only, iOS 17 or later. Android would be a separate build later | 17 Dec 2026 |
| Same app | `com.touringgroup.dogfood`, version 2.0, builds from 1000. No side-by-side app. Bundle id, storage keys, widget kind and target names stay | 17 Dec 2026 |
| Web app | `index.html` stays as the reference: bug fixes only | 17 Dec 2026 |
| Storage | SwiftData, with export and import (`DATA.md`) | built |
| Left out | cut 1 to 20 in `CUTS.md`, keep 21 to 24 | 17 Dec 2026 |
| Name and mark | Uptempo, wordmark UPTEMPO, the owner's contour lines, cream on ink. "Uptempo: Gym Workout Planner" in the App Store | 20 and 21 Dec 2026 |
| Price | all paid by subscription after a free trial: A$10.00 a month (7 days free), A$80.00 a year (14 days free) | 22 Dec 2026 |
| Support address | support@thinkswim.com.au | 22 Dec 2026 |
| Food list | Australian: AUSNUT 2023, plus packaged foods read off the pack. Nothing copied from shop or maker sites; not the Australian Food Composition Database (share-alike). An American list only for a US launch, as its own file, shown there only | 23 Dec 2026 |
| Exercise list | to make logging easier; the planner doesn't pick from it | 23 Dec 2026 |

## Before the next release

- **Two branches.** `claude/voice` (food and exercise lists) and `claude/hopeful-lovelace-kjcn27` (the builds
  sent to TestFlight) have moved apart and clash in several files. Combine them before shipping from either.
- **Two files called `Sync/supabase-5.sql`.** Here it is the food names table; on the other branch it is the
  security limits. Renumber when combining. The owner has run all three (23 Dec).
- **Privacy policy on the website.** Don't deploy `docs/privacy.html` from this branch until the build with the food
  and exercise names switches ships. The owner approved both paragraphs in section 6 (23 Dec).
- **Section 3 of the policy** says nothing reaches our cloud without Account & backup or a coach key. The two names
  switches make that untrue. New wording is with the owner; settle it before shipping.
- **Keep the food credit** (`FoodList.credit`, on About) while AUSNUT is in the app: its licence asks for it.
- `SyncClient.accountPage` still opens the old GitHub address. It moves to thinkswim.com.au before the repo is
  ever renamed.

## Ideas not started

Photograph a nutrition panel to add a food; a food list that updates without a new build; reading and approving
the food and exercise names people send; swapping to the new exercises in the log sheet; figures for them.

## Last few days

Newest last. When this passes about a week, move the oldest entries to `LOG.md`.

- 2026-12-21: no Swift work. App Store Connect: the app is now "Uptempo: Gym Workout Planner" (plain
  "Uptempo" is taken), subtitle "Strength, running & recovery", new keywords (`docs/appstore/listing.md`).
  TestFlight: external group "Public" with build 1291, sent to beta review; public link
  https://testflight.apple.com/join/wvbfK3vS (works once the build is approved).
  Also filled in for version 2.0 (nothing submitted): promotional text, description, the three URLs,
  reviewer notes and contact, category Health & Fitness. Still open there: age rating, App Privacy
  answers, content rights, screenshots, copyright, choosing the build, subscriptions and the Paid Apps agreement.
  Later the same day: age rating answered (came out 9+, health topics), App Privacy answers filled in
  from `docs/app-store-review.md` (four data types; not yet published), copyright "2026 Thinkswim".
  Supabase (project "Dogfood", region ap-south-1, Mumbai): Confirm email turned on; `Sync/supabase-4.sql`'s
  delete policy (`exports_delete_own`) was missing and is now created. Still open: leaked-password
  protection needs the Pro plan; the built-in mailer sends 2 emails an hour until custom SMTP is set;
  Site URL is still localhost and Redirect URLs is empty, and `docs/account.html` (the page reset and
  confirmation emails open) is not on main, so it is not live.
- 2026-12-21 (later): a new account's confirmation email now opens the account page (`signup?redirect_to=`
  in SyncClient.signIn), as the reset email already did. It still needs that page live and in Supabase's
  Redirect URLs. Not shipped. The site's Uptempo privacy page now carries the current policy (20 December).
- 2026-12-21 (prices): subscription set to **A$10.00 a month, A$100.00 a year** (was A$14.99 and A$119.99), trials
  unchanged (7 and 14 days); the owner plans to raise it when the AI features arrive. Changed in the StoreKit
  test file, the paywall preview, the in-app terms (section 4), PaywallTests, LAUNCH.md and the store listing
  notes. Nothing is set in App Store Connect yet: confirm A$10.00 and A$100.00 exist as Australian price points
  when the products are created (else A$9.99 and A$99.99, and change these files to match). Not shipped.
- 2026-12-22 (store screenshots): the owner asked for the six 6.9-inch App Store screenshots to be uploaded.
  `tools/asc-shots.mjs` puts `docs/appstore/shots/*-6.9.png` on the version being prepared (replacing that set
  only) and `.github/workflows/store-shots.yml` runs it on a push whose message contains [store-shots].
  Screenshots only; nothing was submitted for review and no build was uploaded.
- 2026-12-22 (prices): annual set to **A$80.00** (monthly stays A$10.00; 33% off, A$6.67 a month), after
  comparing planners that discount the year by about half. Same files as the 21 Dec price entry. When the
  products are created in App Store Connect, confirm A$10.00 and A$80.00 exist as Australian price points
  (else A$9.99 and A$79.99). The description and review notes already in App Store Connect were typed on
  21 Dec with the first prices and need the new ones. Not shipped.
- 2026-12-22 (contact): the support address is **support@thinkswim.com.au** (the owner set up mail on thinkswim.com.au). It replaces
  the "[support email]" mark in `docs/privacy.html` and `SettingsScreen.supportEmail` (in-app privacy and terms
  text), and LAUNCH.md notes it. In the app from the next build; not shipped.
- 2026-12-22 (policy wording): the repo copy of the privacy policy and the in-app text now match the site: "made
  by Thinkswim, an independent app studio in Australia", and the sentence pointing to the public issue tracker is
  gone (contact is the support address). In the app from the next build; not shipped.
- 2026-12-22 (store text): the owner asked for the App Store description and reviewer notes to say A$10.00 a month and
  A$80.00 a year. `tools/asc-prices.mjs` (workflow `store-prices.yml`, runs on `[store-prices]`) swaps the price figures
  only on the version being prepared; nothing is submitted for review.
- 2026-12-22 (studio intro): the owner asked for a Thinkswim opening before the app's own, and the studio's crest
  small at the foot of Settings. `native/App/StudioSplash.swift` (views) and AppCore `StudioSplash` (times, places,
  tests): the ink drains off the launch picture to oat, the three heads surface through a waterline, blink and dive,
  the sea rises in ink and the launch curtain plays as before (it waits on its first frame under the intro:
  `LaunchSequence` in RootView, `LaunchCurtain(hold:)`). About 2.3 s, cold start only, not with Reduce Motion, off in
  screenshot and test runs (`-PMScreen splash -PMCurtainMs n` holds a frame, `-PMSplash YES` plays it), a touch fades
  it out, and Settings › Display › Appearance has a switch (kept in UserDefaults `studioIntro`, not in the records).
  Art: `tools/studio-art.py` writes `native/App/StudioArt.swift` from `tools/art/thinkswim.json` and Space Grotesk
  (outlines, the font is not in the app). Settings' foot: `StudioFoot` (crest, Made by Thinkswim, Brisbane · Est.
  2026, version); shot `settingsfoot`. The launch image is unchanged. Swift app only; not shipped.
- 2026-12-22 (waiting head): the owner asked for the app's own head where it waits or has nothing to show. `BlinkHead`
  (StudioSplash.swift, the blue head, one blink every 2.6 s, still with Reduce Motion) replaces the spinner in
  `BusyOverlay` (Restoring…) and beside Sign in, and sits over the paywall's loading / could-not-load text. No wording
  changed. Not shipped.
- 2026-12-23 (overnight tidy, the owner asked for App Store and renaming tidies): `tools/asc-status.mjs` (workflow
  `asc-status.yml`, `[asc-status]`) reads where the app stands in App Store Connect and flags old names; it prints no
  contact details because the log is public. `tools/asc-urls.mjs` (`asc-urls.yml`, `[asc-urls]` to look, `[asc-urls]
  [apply]` to change) pointed the draft 2.0 listing's support, marketing and privacy addresses and one address in the
  description at thinkswim.com.au; nothing was submitted. The paywall's Privacy link now opens
  thinkswim.com.au/uptempo-privacy.html (same policy). Left as they are: `SyncClient.accountPage`
  (dontdateleos.github.io/dogfood/account.html has no copy on the new domain yet), the sku "Dogfood" (Apple does not
  let it change) and the Pacemade target names. State read 2026-12-23: 2.0 PREPARE_FOR_SUBMISSION, no build attached,
  no subscription groups yet, newest build 1300.
- 2026-12-23 (food list): Log a meal searches 3,502 Australian foods. `[food-ausnut]` fetches them to
  `tools/food/ausnut/raw.jsonl` as published; `names.txt` has our names, other words and serves for the common ones;
  `tools/ausnut-build.py` then `node tools/food-build.mjs --write` make `Resources/foods.json`. No figure is changed.
  Packaged foods go in `tools/food/packs.txt`. With no list, food search and its switch hide themselves. Settings ›
  Backup & data › Help grow the food list (off by default) sends only the name of a food the list lacks.
- 2026-12-23 (exercise list): 200 more exercises and cues for 61 of the library's, from `tools/exercises/`. Add a lift
  and the Body guide find them.
- 2026-12-23: the web build's npm tools are on fixed versions (`overrides` in package.json), and `npm audit` finds
  nothing. GitHub's 23 alerts close when this reaches `main`.
- 2026-12-23: rules cleaned up: CLAUDE.md, this file and IOS.md shortened, the older log moved to `LOG.md`.
