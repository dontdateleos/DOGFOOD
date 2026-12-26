# Uptempo: the plan

The move to Swift is done: the Swift app in `native/` is the app, on TestFlight as 2.0 since 2026-12-18.
This file holds the decisions, what is in progress and the last few days. When you add to the log, move
days older than that to the end of `PLAN-LOG.md`, which also has the steps of the move.

## Decisions

| | Decision | Since |
|---|---|---|
| Platforms | iPhone only, iOS 17 or later. Android would be a separate build | 2026-12-17 |
| Name | Uptempo (was Pacemade, before that Dogfood). The logo is the owner's contour lines beside UPTEMPO; details in `LOOK.md` | 2026-12-22 |
| Ids that stay | bundle id `com.touringgroup.dogfood`, the app group, the Keychain service, the storage keys and the widget kind keep their old names: changing one cuts people off from their data or their updates | 2026-12-18 |
| Storage | SwiftData, one record per key the old app used, in kg and km; screens convert (`DATA.md`, `STORAGE.md`). The key names are also the backup's format | 2026-12-17 |
| Login tokens | the old app's `sync:cloud:session` holds them: never migrate, export or write it | 2026-12-17 |
| Backup | sealed on the phone before it is sent. Backend changes are SQL files in `Sync/` that the owner runs in Supabase | 2026-12-20 |
| Money | one subscription after a free trial: A$10.00 a month (7 days free) or A$80.00 a year (14 days free). No free version, no "Plus". TestFlight installs are never paywalled (`docs/LAUNCH.md`) | 2026-12-21 |
| Cut features | `CUTS.md`: don't bring one back unless the owner asks | 2026-12-17 |
| Differences from the web app | on purpose in places. The old rule stays behind `webRules` or `ownRules` so the answer files in `spec/` still check the rest; never loosen those tests | 2026-12-21 |
| Sessions | about 30, 60 or 90 min; one strength skill and one mobility skill at most in each | 2026-12-21 |
| Food | high level: calories and protein first | 2026-12-22 |
| Food list | Australian: AUSNUT 2023, plus packaged foods read off the pack. Nothing copied from shop or maker sites; not the Australian Food Composition Database (share-alike). An American list only for a US launch, as its own file, shown there only. Keep the credit on About (`FoodList.credit`): the licence asks for it | 2026-12-23 |
| Exercise list | to make logging easier; the planner doesn't pick from it | 2026-12-23 |
| Who and where | made by Thinkswim; support@thinkswim.com.au | 2026-12-22 |
| Certificates | a TestFlight run may replace only Uptempo's own signing certificate, never one another of the team's apps uses | 2026-12-22 |

## Where things live

```
native/project.yml          the Xcode project, made by XcodeGen (Uptempo.xcodeproj is never edited or committed)
native/Engine/              Swift package, no UI, builds and tests on Linux. Engine is the training logic,
                            AppCore what the screens show, Store and StoreCore the data,
                            WebKitStorage the import from the old app
native/App/                 SwiftUI screens, and Apple Health (HealthReader, HealthWriter)
native/Widget/              the widgets and the Live Activity
Sync/                       the backend's SQL and the coach's prompt
spec/                       answer files the Engine must match
.github/workflows/native.yml      compiles, tests and takes screenshots on GitHub's Macs
.github/workflows/testflight.yml  uploads (only when told to ship)
```

There is no Mac in a cloud session: anything in `App/` or `Widget/` is only compiled by `native.yml`.

## Before the next release

- **Section 3 of the privacy policy** says nothing reaches our cloud without Account & backup or a coach key. The food
  and exercise names switches make that untrue. New wording is with the owner; settle it first.
- The policy is in two places with the same words, `docs/privacy.html` and `SettingsModel.swift`. The website's copy is
  updated when a build with the new wording ships, not before.
- One branch from here: work on `claude/voice`. `claude/hopeful-lovelace-kjcn27` is in it up to 5858c58f.

## In progress

- New layout for Fuel, Recover, Plan and Progress: every tab is agreed as pictures; Progress is built. The rule is Recover's Heart card: one headline, one line, one picture, one button.
  Each tab becomes one page (no headings along the top; the date sits there as on Train), and a card opens in place,
  full width, in the tab's second colour with BACK.
  - Fuel, agreed: Protein, Carbs and Water as tall cards that fill. Opened: what is left, two foods with a plus,
    Log a meal; Water opens to glasses to tap. Week is one sentence and the bars that show it (today left out of the
    average). Log a meal: swipe the usual meals for that time (half, one, double), under a typing box that
    suggests as you type, your own meals first; an unknown food asks how big it was. Your targets has three boxes.
  - Recover, agreed: Charge and Sleep on one page. Last night, Tonight (drag the bedtime), Heart and Tomorrow open in
    place; the Charge figure and See why open the same card. The sleep-stage picture needs the time of each stage,
    which the app does not save yet (totals only). Injury in two steps; its warning signs stay.
  - Plan, main page agreed: the block leads as logo tiles, one a session, a cluster a week, two across (three from
    seven sessions a week; smaller in a long block), with "5 of 6" in words under each week. Blue done, green today,
    outline missed, grey ahead; the shapes mean nothing. Goal, Skill and Weight under it, opening in place. The goal
    does not lead, because it may be a general one with no number. Open: "Just stay fit" as a goal.
  - Progress, built: stays close to what it was. Trends' bars sit in a white card and one list under them says each
    measure as the big figure does, against last month, mint when better. History's bars and sessions, Lifts (best
    weight and how far it moved in four weeks) and Cardio match. Muscles stays as it is, the owner's call.
  - Still to build, in this order: Fuel, Recover, Plan, with real screenshots to the owner after each.
  - Simplify pass, tab by tab, as pictures before building. Train, agreed: logging a lift (logged sets turn
    dark and the tick column goes, one plain line for the aim, "+ Set" and the dots become More, Injury
    leaves the header), warm-up (cards to tick, one Start lifts button, a skip link) and session done (one
    line for the week in place of the score row and week dots). Train's main page, cardio card and week stay
    as they are. Fuel, agreed: only the logged toast changes (the meal's name
    and Undo, no "Save meal"; a meal logged twice becomes a usual by itself). The rest of Fuel stays as first agreed.
    Recover, agreed: the front changes. Charge and its three "why" bars (Training, Tired muscles, The rest)
    sit together in the blue, with one line under the number ("Low. An easy session or rest.") and no Low
    pill or See why button: tapping the number or the bars opens the why card. Under it a Sleep card leads
    with the sleep score, "7 h · 45 min short" and the night's picture. Tonight, Heart and Tomorrow peek at
    the foot and come up on a scroll, then the injury, What would help, Log an injury and Flying soon.
    Everything else in Recover stays as first agreed.
    Plan, agreed: Make my week makes the week at once and lands on Plan with "New week made · Undo" (no
    "Check it first" page); Measurements leaves the scroll and opens from the Weight card in place of See
    trend; and "Just stay fit" is added as a goal. The rest of Plan stays as first agreed. Colours: decided, see LOOK.md (black
    cards and one acid accent on every tab).
- The latest build on TestFlight is 2.0 (1307), from `claude/hopeful-lovelace-kjcn27`, which holds everything on
  `claude/studio-orange` too. Work from there.
- The owner has run all the SQL in `Sync/` (23 Dec). Waiting on the owner: the GitHub steps from the security
  pass (`AUDIT.md`); whether the app
  should stop reading sleep and heart rate when Recover is off.
- The account page the app opens is still on the old GitHub address: move it to thinkswim.com.au before the repo is
  ever renamed.
- App Store set-up still to do: the checklist in `docs/LAUNCH.md`.
- Next to look at: How to's movement on a phone, and more fault poses so more lifts act theirs out.

## Progress

- 2026-12-21: TestFlight installs are never paywalled (sandbox receipt); the App Store build is paid. Settings › Subscription › Subscribe still opens the paywall there to test buying.
- 2026-12-21: TestFlight 2.0 (1292) uploaded (no paywall in TestFlight).
- 2026-12-21: Tab bar words moved up out of the home indicator strip (taps there were lost), the whole bar takes taps (nearest word), and a tab swipe's settle can no longer leave later swipes dead (a timed finish beside the animation's completion). Launch: the Swift launch image is the name alone and the curtain draws the mark in, line by line (300 ms each, overlapping, quickening), then the exit; the hold pulse is gentler.
- 2026-12-21: TestFlight 2.0 (1293) uploaded (tab bar taps, swipe fix, drawn-in launch, more drift).
- 2026-12-21: Workout generation audited across 20–90 min (docs/swift/WORKOUT-AUDIT.md; SessionAuditDumpTests dumps the sessions). Seven findings, none fixed yet.
- 2026-12-21: Session length is About 30, 60 or 90 min (Plan and the first run); a length saved before stays until changed; the default is 60.
- 2026-12-21: Planner fixes from the workout audit. The app now diverges from the old app's planner on purpose: push/pull/legs only from 5 lifting days, a heavy day every week on a strength goal, the planned pull rotates (row, pulldown, one-arm row) and a whole-body week gets an overhead press, no third lift for one muscle in a day, calves/abs/rear delts added to the weekly floors, deloads keep two sets. The old rules stay behind `Planner.webRules` (and `PlanBridge.webRules`) so the spec's golden plans still check the port. AuditFixTests covers the new rules; 517 tests pass. Not on TestFlight yet.
- 2026-12-21: Leaner warm-up and cool-down for lifting (owner's request): general warm-up 2 min at 30 and under, 4 min above (was 4 and 7); the cool-down counts 3 min above 30 and sits outside the session length at 30 and under. Ramp-up sets unchanged. The freed time goes to lifts: 3.2 → 4.0 a day at 30 min, 4.9 → 5.3 at 60, 7.9 → 8.2 at 90. `TimeEstimate.webTimes` keeps the times before for tests against spec/. 517 tests pass. Not on TestFlight yet.
- 2026-12-21: Second planner pass after an outside critique of a six-day week. Back sets now keep level with chest and shoulder sets over the week (a pull gains a set, taken from an accessory when the time is full); two lifts a muscle a day at most on every split (was only in the gap fill); whole-body days spread first-to-last over the open days; a 3-week block ends on a deload once five weeks have passed without one; rests 3 min heavy / 60 s isolation, later ramp-ups 1 min, and trimmed lifts come back when they fit at any length. A made-up six-day lifter joins the audit dump and AuditFixTests. 521 tests pass. Open: abs at 3 × 60 min, and thin pull days (one back lift) in a six-day week, which the old rules had too. Not on TestFlight yet.
- 2026-12-21: Setup options cut (owner's request). Plan the week is days, length, goals and Generate; under More: three checkboxes (No gym, Mobility sessions, Optional finisher; were nine), then two-a-day, the split and the deload box, which moved there. Supersets are the planner's own call at 60 min and under (5.6 → 6.3 lifts a day at 60); drop sets, morning mobility, bodyweight-only mobility, the runner's-lift box and "grow every muscle" are gone, and a value saved before is not read. The goal form offers Main or Keeping; the first run's running question has three answers. The coach can no longer set the cut options. 526 tests pass. Not on TestFlight yet.
- 2026-12-21: A swipe to the right goes back on every pushed page (Build's tiles, Program, Goals, Settings pages, the body guide), as the round button does; not on the paywall or the mobility assessment.
- 2026-12-21: Skills limited to one movement a session, strength and mobility each (`placeOneSkill`, `MobilityArgs.oneSkill`): 3 sets (2 at 30 min), the least-trained skill first, goals taking turns. Standalone mobility days are not limited. The old rules stay behind `webRules`.
- 2026-12-21: Warm-up and cool-down rows each show their small figure when they have one (the web hid them all if one row had none); ramp-up rows show the lift's, and near names are matched in `LogFigures.swift`.
- 2026-12-21: Cardio. The Train pill is Cardio, with Run first and stairs, bike, rower, elliptical, incline walk and swim beside it; each logs warm-up, main and cool-down minutes, level, effort, distance and calories (estimated unless typed). These are `training:` records of type "cardio" and never stand in for a planned day; runs are unchanged. Track gains a Cardio row and page: minutes over 7 days against 150, running and hard minutes counting double.
- 2026-12-21: Quick log (Train, on a lifting day): a workout pasted or typed ("Bench 80kg 3x8", a lift with its sets on the lines under it) read into lifts by rules in `QuickLog.swift` (no model, no network), checked, then saved through the log sheet's own save. What it can't read is marked and stays in the note; a name it doesn't know is picked once and kept in `settings:quickNames`; numbers that read two ways offer the other. Today or yesterday. Not yet: sharing a note from Notes, or many days in one paste.
- 2026-12-21: TestFlight 2.0 (1294) uploaded (cardio, one skill a session, warm-up figures). It still has the wide log sheet fixed below; Quick log is not in it.
- 2026-12-21: Log sheet no longer wider than the screen on long sessions (owner's 26-set Pull day: the ticks and Log set were off the right edge). The set marks had a fixed 22 pt; they now share the width, and the sheet's column is held to the screen. Screens `loglong` and `logreps` check it.
- 2026-12-21: Wheel picker: the unit ("REPS") sits right of the number, not on it.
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
- 2026-12-22: Signing (`tools/asc-sign.mjs`): with the owner's OK, a certificate only this app used is held back for this app's own builds in review, not for another app's sent after it (its key never leaves our run).
- 2026-12-22: TestFlight 2.0 (1296) uploaded (log sheet width fix, Quick log, reps picker).
- 2026-12-22: Hand-cut symbols on the heroes were tried and taken back out (out of place beside the thin type; art in git at 3bd3b0c). The app is as in 2.0 (1296).
- 2026-12-22: Moment screens (owner's picks): a new best after saving (two people cheering, then the Session done page), Fuel the first time the app opens after 8 pm, Sleep score the first time in the morning. Black cut-out pictures on the tab's colour, once a day, off in Settings › Appearance (`settings:moments`). Rules and words in `Moment.swift`, art from `tools/moment-art.py`. A push with `[shot name name]` in its message shoots only those screens.
- 2026-12-22: Two colours on the loud ones only (owner's call, after trying them on every screen):
  New best, Fuel, Sleep, Session done and the share card wear bright pairs, swapped in Black
  (`Theme.moment`). Session cards are plain tiles, the current one in ink. Everything else is as it was. New:
  the week as cards (Train › Week), the block as a ring of numbered sessions, the last three sessions
  stacked (History), the share card as a poster (SessionCards.swift, SessionCardViews.swift). The
  tap check failed once because the morning Sleep
  screen opened over its taps; moments now stay out of -PMSample runs.
- 2026-12-22: One layout for every tab's top (owner's pick, "way way better"): label, number, line and buttons at the same heights on all five tabs and their other views (BandTop.swift: `BandHero`, `tabTop`). New band colours (D739EE, E95428, 3F8CF6, 0E8F4F, 7D17F5) with white words on them (`theme.on`), the colour solid behind the white words then a long soft fade (a short one was tried; the owner did not like it). Fuel leads with calories, Plan with the block's sessions. Week cards centred. Pages and sheets with a coloured top follow. Not on TestFlight.
- 2026-12-22: the planner's pattern cache (PlanRX) is locked. Train's stack and the refresh used it from two threads, which could stop the app; a screenshot run caught it. PatternCacheTests crashes without the lock.
- 2026-12-22: 2.0 (1297) sent to TestFlight. After it: Train's Today is three cards, Strength, Cardio and Mobility (TodayCards.swift, AppCore TodayCard), the planned one first and in ink; a tap starts it, a swipe brings the next onto the colour above. The largest text sizes keep the pills and the list.
- 2026-12-22: The workout is one lift a card, swiped sideways (owner's pick): a short head with a line a lift, the card's sets, the log bar for the card in front, and the whole session on the last card (Add a lift, rest lengths, Finish). Hold a set to delete it (the row fills red, then Undo); the swipe on a row is gone, and the set number's menu has Delete too. After a lift's last set the card asks how many reps were left, then moves on. The largest text sizes, runs and stretch sessions keep the long page. Shots `logafter`, `logsession`; `trainlines`, `tracklines`, `buildlines` show the contour lines (the sample has them off). Taps: `testLiftCards`.
- 2026-12-22: New name drawing (owner's pick D): UPTEMPO in Archivo Bold Italic, narrow, for the launch image, both curtains and the top of Train, where it stands beside the mark instead of the session's name (`UptempoLogo`). Settings is two lines in a hairline circle on every tab. Tried and turned down: a second colour on the tabs' main cards, rolling numbers. Calmer tops (picked): no mark or "01 — TRAIN" on the tabs; each tab's views, or the date on Train, share the top row with settings (`TabHeader`), Today / Week sits right of the label (`BandHero.week`); Train's card starts the session, so Resume is only there, with Quick log on the band.
- 2026-12-22: 2.0 (1298) sent to TestFlight: workout cards, Train's three cards, the new logo, calmer tab tops. Next: the cardio picker's row goes up under the logo (half hidden by the tab bar now).
- 2026-12-22: The owner's poster colours in full (picked from mock-ups): each tab's band at the same strength in both themes with that poster's second colour on its buttons (`Tab.pop`), white words, black on Plan's lime. Charts keep ink bars in White and take the second colour in Black. Train's plan has no card (owner's C): Strength, Cardio and Mobility as underlined words, the lifts between hairlines, Start or Resume back on the colour, the cardio machines wrapped so all show (TodayPlan.swift). Turned down: a coloured workout card, blue words on Plan. Not sent to TestFlight.
- 2026-12-22: The rest of the poster look (owner agreed from mock-ups): the loud screens in the poster pairs with white words, the same in both themes; Train's week is a list of the seven days (WeekList.swift), a day's name opens its options, held and dragged it trades; Settings on plain paper, the paywall in Train's magenta; outlined buttons white. A week's count now includes sessions logged outside the plan, on Train and Plan (it said 1/3 over four). Not sent to TestFlight.
- 2026-12-22: Models tested on simulated people (`docs/swift/MODELS.md`). The score's learning is the app's own now (`Readiness.fitWeights`, `calibrate`), the learned drain factor is gone. The web's old rule lives in the tests (`WebLearning.swift`) so the answer files still check the rest exactly. Screens and taps run on newer Mac runners (macos-26, macos-15-intel), as does the TestFlight build: macos-15 had none free. Calories learning from the weight trend is the next one to look at.
- 2026-12-22: Fuel audit (`docs/swift/FUEL-AUDIT.md`): the calorie target corrects itself from meals and weigh-ins (`FuelLearn.swift`, tested on made-up people), a Your targets sheet (goal and own numbers), and 13 rule fixes. Screens not looked at yet. Train's audit fixes are being made on local branches (`docs/swift/TRAIN-AUDIT.md`). Neither is on TestFlight.
- 2026-12-22: Fuel features (owner asked): a meal typed in a line, What fits, less deficit on big days, a day opened from Week. Then, on the owner's word: barcode scan (Open Food Facts), lines behind solid buttons, no icons on Train, new best said once, a smaller tier on skills, the macro ring in Fuel's colours. The share card's corner stays lime. Food stays high level: calories and protein first.
- 2026-12-22: Train's audit finished (run, cardio, mobility and quick log fixes merged). Recover's audit begun (`docs/swift/RECOVER-AUDIT.md`): a night now fills in as Health gets more of it, naps are left out, the check-in has time wheels, one bedtime rule. 130 test classes pass; not seen on an iPhone yet, not on TestFlight.
- 2026-12-22: Every tab audited and every button fixed: Recover's formulas and four features, the buttons in Settings, account, first run and the log sheet (`BUTTONS-AUDIT.md`), Plan (`PLAN-TAB-AUDIT.md`) and Progress (`PROGRESS-AUDIT.md`). 135 test classes pass. Mock-ups A to J wait for the owner's pick. Nothing since 2.0 (1300) is on TestFlight.
- 2026-12-22: 37 screens looked at in both themes after the audits (simulator build): nothing crashed. Two fixes: the logged meal row grows with its words, and Plan's smoothed weight is labelled a trend. Engine tests, the Release build and the screens all pass on GitHub at 7580881.
- 2026-12-22: Owner picked every idea A to T, plus switches to turn Fuel or Recover off (Settings › Sections). Built in five groups and merged: Recover (night bar, normal tick and band, See why bar, nap points, cycle normal, flight plan), Plan (replan page, locked days, a length per day as an opt-in tick, race countdown, after-race question, safe long run), Progress (weight chart, muscle lifts, running page), first screen (kg or lb, account or backup), Train (why lines, welcome back, Lock Screen log). 143 test classes pass on Linux; notes in `FEATURES-2.md` and the audits. Not on TestFlight. `docs/privacy.html` gained a sentence on cycle data: on this branch only, not published.
- 2026-12-22: security pass. Three reviews (backend and sync, the app on the phone, the build pipeline); findings and what was done are in `docs/swift/AUDIT.md` (Security pass). Backend: `Sync/supabase-5.sql` (least privilege, key and size limits, no future edit times; tried on a local Postgres as each role; **the owner runs it in Supabase**). App: sign-out ends the session on the server, our own error words, a mass-delete guard on pull, parser depth and number limits, coach plan limits, the old web app's storage removed (Start fresh, or 30 days after import), no tabs before set-up, an app-switcher cover, undo copy kept 7 days, barcode lookup on a throwaway session. Pipeline: signing files removed after a run, XcodeGen installed before any key exists, profiles named Uptempo (the certificate guard takes both names), account page locked down. **Owner, in GitHub: required reviewer and branch limit on the `testflight` environment, the Apple secrets moved into it, a rule on `main`.** Also: Train › Week has its session cards again over the list of days; a Beta flag on Fuel. Not yet: the old web app retired (asked), unencrypted backup rows refused, targets renamed from Pacemade.
- 2026-12-22: after the security pass: the old web app's shell, its workflow and the web TestFlight option are gone (index.html stays as the source of the answer files); plain backup rows are refused once an account is sealed-only; the targets are named Uptempo. Train's Week has its session cards back over the list; Fuel carries a Beta flag. How to is rebuilt (owner picked all six ideas from the mock-ups in `docs/swift/screens/sec/howto-*.png`): every library lift has its own words (`HowToWords*.swift`, 249 own, 5 shared), the figures have a fault form a family and front views for squats, hinges, lunges and standing presses (`Figures/FigureForms.swift`, sheets `figures-*.png`), and the sheet shows set-up first, cues lit in time, a track to drag, the breath, Right / Common fault and Side / Front (`HowToSheet.swift`, `HowToStage.swift`). The figure acts out the fault only where its pose shows the joint the words name (77 lifts); for the rest it keeps right form and rings the joint. Not yet: the sheet seen on a Mac or a phone; more fault poses so more lifts act theirs out.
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
- 2026-12-23: 2.0 (1301) uploaded to TestFlight on the owner's word: How to rebuilt, week cards, the Beta flag, Sections, ideas A to T and the security pass, and the first upload under the Uptempo target names. Mac build and engine tests green. The owner has the GitHub and Supabase steps (Apple key into the testflight environment, a ruleset on main, `Sync/supabase-5.sql`) and will do them; not confirmed done. Not yet: How to's movement seen on a phone.
- 2026-12-23: Train's sessions are one card on Today and Week (`App/PlanCard.swift`): the lifts between hairlines, the contour lines faint behind, set ticks, and the card you are on lit as you swipe. Owner picked it from `docs/swift/screens/sec/cards-*.png`. On Today a tap on the card starts the session and a lift's name opens How to; weights, why lines and lifts past the fourth sit under it. The lit card is in Train's second colour (`Theme.litSecond`). Same day the owner moved the poster pairs (`docs/swift/screens/sec/order-1.png`): Train violet with yellow, Progress magenta with mint; Fuel, Recover and Plan as before. Not uploaded.
- 2026-12-23: 2.0 (1302) uploaded to TestFlight on the owner's word, from 43e9227: the session cards and the new colour order. The tap checks' two swipes (Today's cards, the workout's lift cards) had not passed when it went; stronger strokes are in `TapCheckTests` and still to be read.
- 2026-12-23: on Week a card shows the workout's name alone (the owner's ask); a tap brings out its lifts in place and a button on the card starts, opens or changes it. Not uploaded.
- 2026-12-23: the rules cleaned up (owner's ask): `CLAUDE.md` cut to a page, the look and logo moved to `LOOK.md`, this file's older log and finished steps moved to `PLAN-LOG.md`, stale name, logo and target notes fixed. No app code.
- 2026-12-23: Week's card says Resume and counts the sets when today's session is under way (it said Start beside Today's Resume). Not uploaded.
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
- 2026-12-23: the two lines of work are one again, on `claude/voice` (the owner's ask): the food list, the exercise list,
  the studio intro and crest, the Thinkswim wording, the new prices and support address from here; the poster look,
  session cards, How to, audits and security work from `claude/hopeful-lovelace-kjcn27`, up to 5858c58f. Where both changed
  a screen, that branch's look won. The food and exercise SQL are now `Sync/supabase-6.sql` and `7`; 5 is the security
  one. A catalogue lift's How to shows its own three cues and mistake. Our how-to for 61 library lifts went: every
  library lift has its own words now. Not uploaded.
- 2026-12-23: tap checks read: Today's swipe passes with a real stroke. In the workout a swipe that starts on a set row does nothing on the newest iOS; a plain SwiftUI hold did not cure it, so hold to delete now uses UIKit's own recogniser on iOS 18 and later (`HoldPress`), being checked. `-PMNoHold` turns the hold off for the check. Not uploaded.
- 2026-12-23: privacy policy section 3 names the food and exercise names people choose to send (approved by the owner), in both copies. The swipe from a set row passes its tap check. The website's copy changes when this ships.
- 2026-12-23: a tab change's sliding colour kept the old header's height (solid to half, then a straight fade), so its foot did not move with the rest (the owner saw it). It now draws the band's own shape (`BandBackground.fade`), and the strip behind the clock slides with it instead of fading by itself. `-PMScreen sweep` holds it half way. Not uploaded.
- 2026-12-24: new app icon, the owner's choice: four tiles (two squares, two quarter-rounds) for training blocks, cream on ink, in tools/art/uptempo-icon.svg; tools/build-icon.mjs redrew every icon file. The contour lines stay the mark inside the app and on launch. The old web app's tests: 310 of 312, the same two charge tests failing before and after this change. Not uploaded.
- 2026-12-24: the name drawing is upright now (owner's pick): UPTEMPO in Archivo ExtraBold, narrow, the same lettering as the website, for the launch image, both curtains and the top of Train (tools/uptempo-word.py, tools/art/fonts/Archivo-var.woff2). The mark over it is still the contour lines; the app icon is the tiles. Old web app tests 310 of 312, the same two charge tests as before. Not uploaded.
- 2026-12-24: the opening animation's mark is the icon's four tiles (owner's pick): one arrives each beat, sliding in one place round, then the lockup leaves as before (LaunchCurtain.swift; the times in LaunchMotion are unchanged, and the hold no longer pulses). The contour lines stay at the top of Train, on the plan card and in the widgets. Written without a compile here; native.yml checks it. Not uploaded.
- 2026-12-24: Fuel takes the studio's orange, FF5A1F, with ink words on it instead of white (the owner's call: one orange across every Thinkswim app, ink on it everywhere). On `claude/studio-orange`, from `claude/voice`; not merged, not uploaded.
- 2026-12-23: tap checks read: Today's swipe passes with a real stroke. In the workout a swipe that starts on a set row does nothing on the newest iOS; a plain SwiftUI hold did not cure it, so hold to delete now uses UIKit's own recogniser on iOS 18 and later (`HoldPress`), and every tap check passes on GitHub's Mac. `-PMNoHold` turns the hold off for the check. Not uploaded.
- 2026-12-23: 2.0 (1303) uploaded to TestFlight on the owner's word, from fff660f: name-only Week cards, Resume on Week, contour lines stopping at the cards, the workout's cards swiping from the set rows. GitHub had no Mac for its engine job on that code; the engine tests pass on Linux. Mock-ups drawn for Today so the workout shows once.
- 2026-12-23: Today's card (owner's idea, on option A): the name and a Start / Resume button on the front; a tap turns it over to today's lifts, each opening to its why line, Swap, sets − and +, How to and Remove, with Add a lift at the foot (`PlanCardBack.swift`, AppCore `CardEdit`). Before anything is entered the plan itself changes (marked yours); once the log sheet has a draft, the draft does, logged sets kept. Undo on each. The list under the card is gone; a planned run's machines are on its back. The card keeps its size: past four lifts the back's list scrolls and fades out at the foot, and an added lift scrolls into view. The list on the back fades at the foot while there is more below and at the top while there is more above; an opened or added lift settles in the middle. Tap checks pass on the Mac (run 51436702568, before the top fade). In 2.0 (1304).
- 2026-12-23: Log a weight the plates can't make (owner asked): the weight wheel has Type it, a number box with the wheel one tap back. Two decimals, a comma or a point, up to 700 kg (1,500 lb); it fills the later sets as the wheel does. Screens `logweight`, `logtype`; tap check `testTypedWeight`. In 2.0 (1304).
- 2026-12-24: 2.0 (1304) uploaded to TestFlight on the owner's word, from f5577b4: Today's card turns over to edit its lifts, the list's fades, Type it on the weight wheel. Tap checks passed on 623da2d; only the number box's padding changed after.
- 2026-12-24: the newest work of `claude/hopeful-lovelace-kjcn27` (Today's card turns over, Type it on the weight wheel, the tap checks, up to cb8180a) merged in on `claude/studio-orange`: an upload from `claude/voice` alone would have taken those away from the testers. Not uploaded.
- 2026-12-24: the four tiles are the logo inside the app too (owner's ask): headers, the app-switcher cover, the share card and both widgets. The contour lines stay as the pattern behind the pages and on the plan card. Not uploaded.
- 2026-12-24: 2.0 (1305) uploaded to TestFlight on the owner's word, from 19159d8 on `claude/studio-orange`: both branches as one, the tiles logo throughout, Fuel in the studio orange. The website's privacy page took the app's wording the same day (the owner approved it, the period dates line included).
- 2026-12-24: Contour lines no longer show through UPTEMPO, the tabs' big figures or the lit half of Today / Week (owner saw it on 1304). Week's cards turn over (owner asked): a done one shows the sets, reps and weights logged and the change since last time (`WorkoutPage.lifts`), today's is changed there as on Today, a session known only from Apple Health says "As planned". Screens `weekopen`, `weekdone`. Not on TestFlight.
- 2026-12-24: 758632a of `claude/studio-orange` (1305, with the food and exercise lists and the tiles logo) merged in here before the next upload, so 1306's number was used and stopped: from this branch alone it would have taken 1305's work off the phones. Before any upload, check what the last one was built from.
- 2026-12-24: TestFlight 2.0 (1307) uploaded: no lines through the UPTEMPO title, and Train's Week cards turn over to show what was done. New layouts for the other tabs being drawn (In progress, above); nothing of them built.
- 2026-12-24: Progress tidied as agreed (Trends, History, Lifts, Cardio; Muscles left alone): bars in a white card, one list against last month. TestFlight 2.0 (1308) uploaded with it (the first try never got a Mac; rerun).
- 2026-12-24: Train's simplify pass built (owner picked logging, warm-up and session done; main page, cardio card and week stay). A lift card's sets have no tick: a logged set's boxes go dark, Log set logs the next, and a set typed into is logged when you move on to one further down. A set's number opens Log this set / Not done yet, its type and Delete. The foot is Swap, How to, More (More has Add a set and Log an injury; Injury left the header). The aim and the why are one line. Warm-up and cooldown are cards to tick with one button (Start lifts) and a skip link; the ruler, stage headings and glossary went. Session done drops the score row and the seven dots for one line ("2 of 4 sessions done this week."). The larger-text long page keeps its ticks.
- 2026-12-24: Fuel rebuilt as one page (not on TestFlight). Protein, Carbs and Water are cards that fill and open in place (what is left, two of your own meals to tap, Log a meal; Water as glasses); today's meals, the before and after tips, Your targets and the food list under them; Week is one sentence (FuelScreen.weekSay) and its bars. Log a meal leads with your usuals as cards to swipe (Half, One, Double), then a typing box that adds up as you type, with foods to tap and a size for a food it doesn't know (logged under its own name, so it is known next time); the numbers by hand sit behind a link. Your targets is three boxes. The Nutrition and Hydration headings, More details, the macro ring, What fits and the Saved and Recent chips are gone from the screens. Not built from the pictures: changing one line's amount with plus and minus (type "3 eggs" instead).
- 2026-12-24: colours settled (not on TestFlight). The owner tried red, pastels and neon sets, then chose black cards with one acid accent, C8FF00, on every tab, in place of a second colour per tab. `Tab.pop` is the accent everywhere; `theme.lit` is the lit card (black, white words, acid button; a light card with a black button in Studio Black); main buttons on a band are acid (black on Plan's lime). Progress's charts sit in a lit card with white bars, at the owner's ask. Recover and Plan are not rebuilt yet and take the same rule when they are.
- 2026-12-24: Recover rebuilt as one page (not on TestFlight): Charge on the band with what took most of it as three bars (a tap shows why), last night as a lit card with its score and the night as a bar, Tonight, Heart and Tomorrow as small cards that open in place, then injuries with Update, What would help, Log an injury and Flying soon. Week is a sentence and both sets of bars. The Charge and Sleep chips are gone; the words are in `RecoverFront.swift`. Not built from the pictures: the night drawn by sleep stage (the app does not save stages), a bedtime you drag, the one-question check-in and the injury log in two steps; those sheets are as they were.
- 2026-12-24: Plan rebuilt as one page (not on TestFlight): the week of the block on the band with what is next and Plan my week; every session of the block as a tile, week by week (two across up to six a week, three beyond); Goal, Skill and Weight as small cards that open in place (Change goal, Practise and All skills, Weigh in and Measurements). Plan my week is a sheet (which days, about 30, 60 or 90, More choices) that makes the week at once with Undo on the toast. Injuries are only on Recover now. "Just stay fit" is a goal (`general_fitness`): the planner reads it as lifting for muscle with running kept up (`PlanBridge.planValue`), and the saved goal is never rewritten. Not built: the Next block card, Change goal in two steps, moving Clear everything to Settings.
- 2026-12-24: TestFlight 2.0 (1309) uploaded: black cards with one acid accent, the Train changes, the Fuel rebuild, and Recover and Plan as one page each (it took three tries to get a Mac). The tap checks never got a Mac for this build.
- 2026-12-24: The pages behind Recover, Plan and Fuel's fronts (not on TestFlight). Recover: the night drawn by sleep stage when Apple Health tells them apart (taller is deeper; saved as `sleepStages` from this build on, so older nights stay one bar), a bedtime you drag on Tonight (two hours either way, the reminder takes it), a check-in that asks one question first ("Anything off this morning?"), and Log an injury in two steps (where and how bad, then Say more about it) with the warning signs behind a link. Plan: a Next block card, Change goal in two steps ("What do you want?", then its numbers), and Clear the plan moved to Settings › Backup & data. Fuel: minus and plus on each line of a typed meal, by halves.
- 2026-12-24: The lead figure at the top of every page is Regular, not Light (the total beside it stays Light): it was too thin on the coloured band. The Uptempo logo on Train is as it was.
- 2026-12-24: TestFlight 2.0 (1310) uploaded: the pages behind Recover, Plan and Fuel, and the lead figures in Regular. The tap check's page button is Plan my week now (Edit goals is gone from Plan's front); all four Mac jobs passed.
- 2026-12-25: The coach can propose goals (not on TestFlight): a new change type, `goals`, with one to three goals (what you want, main or just keeping it, and optional targets). It waits for Accept like the coach's other changes, then saves as the Goals page does, with the week ahead read first. Needs `Sync/supabase-8.sql` run once in Supabase before the coach can send one; `Sync/COACH-PROMPT.md` says how.
- 2026-12-25: TestFlight 2.0 (1311) uploaded: the coach's goals. Muscles says why a muscle has no sets (a tap on its row, and each one under Not trained): when it was last lifted, and which lifts count there. Lifts the app could not place are listed, and the counting rule is said once. The same goes to the coach as `muscles` in the summary.
- 2026-12-25: History moved from Progress to the foot of Train's week (twelve weeks as bars, All sessions, New bests, Lifts, Blocks); Progress is Trends and Muscles. Every page inside Trends reads in Charge's order: figure, pill and what it is against, the same line between two rules, a sentence on what is happening, then the numbers. A lift and Cardio now draw that line (goal and 150 min dashed across). Not on TestFlight.
- 2026-12-25: Muscle sets count by a new rule (MuscleCredit.swift, the owner's): a full set for each muscle a lift is for, half for a strong helper, a quarter for a small one, by the lift's name first and the list's main and second muscle otherwise. Muscles, Plan's weekly aim and the coach's summary read it; the planner still picks lifts on the list's two muscles (not changed: its answer files). Hips, ankles and neck show sets with no range. A Trends page opens in the colour of what it is about (Recover for Charge, sleep and resting HR; Train for lifts, sessions, cardio and running). Not on TestFlight.
- 2026-12-25: TestFlight 2.0 (1312) uploaded from 3667cff: History in Train's week, the Trends layout and colours, why a muscle has no sets, and the full, half and quarter counting. After it, not on TestFlight: tap tests for the rebuilt pages (typed meal, Fuel card, bedtime, check-in, Change goal, History, Muscles); no Low pill on the check-in; Train it explosively moved into the goal's Lift menu; the injury log is Recover blue when opened from Recover; a metric's page says the same change as its Trends row (against last month, or last week until there is a month). CI: the old-buttons tap comparison runs only the two tests it was written for.
- 2026-12-25: First pass of the audit (Fuel, Recover and Plan's front, read in code): removing a picked food from a typed meal no longer resets the other foods' amounts; a dragged bedtime starts again on a new day, and drops the "your sleep need" line while it is off the app's own time; VoiceOver says "about 72" for tomorrow's Charge. Still to audit: large text and VoiceOver on a running app.
- 2026-12-25: The coach's summary has `plan_vs_done` (PlanReview.swift): four weeks, each planned session done, late, missed, today or ahead, and lift by lift what was asked and logged. COACH-PROMPT.md says how to use it. Section 6 of the privacy policy now says planned and completed sessions (the owner's yes), in the app and docs/privacy.html; the public page is not published yet, and should be before the public launch.
- 2026-12-25: The new tap tests ran: 11 of 14 passed; the Protein, Tonight and Goal cards could not be found as buttons though on screen. 14 buttons whose spoken words are set by hand now say they are buttons (VoiceOver), and those tests say what the system calls the card if it happens again. Check-in: sleep and resting HR captions no longer touch.
- 2026-12-25: The missing button trait was why the tap tests could not find the cards (they pass now). testBedtime then found a real bug, in 1312 too: dragging Tonight's bedtime also swiped to the next tab. The slider now keeps its drag (AppModel.bedSwipe, as todaySwipe does for the day cards).
- 2026-12-25: Recover off (the owner's yes) now also stops the app asking Apple Health for, reading or being woken by sleep, resting and overnight heart rate, breathing, wrist temperature and blood oxygen (Sections.recoverHealth). Workout heart rate, weight, steps, food and workouts are still read. Switched back on, the last 60 days are read again, so there is no gap up to then. Nothing already kept is deleted.
- 2026-12-25: The coach's goals were refused by the server: the proposals table's own list of types (supabase-2.sql) did not have goals, and part 8 changed only the function. Sync/supabase-9.sql adds it; tried on a local Postgres with all parts in order (refused before, accepted after, the other types unchanged). The owner ran it on 2026-12-25 (Success).
- 2026-12-25: TestFlight 2.0 (1313) uploaded from d671bc6 (the app code is 9de36cb): the bedtime drag, the typed meal's amounts, plan_vs_done, Recover off and Apple Health, button traits, the loose ends. All 14 tap tests and the release build passed first. Next: the rest of the audit (large text, VoiceOver, black theme), then launch prep.
- 2026-12-25: The audit's tools: any screen at the largest text ([shot fuelxl], -PMLarge), and Apple's accessibility audit on 31 pages in both themes in the taps job (testAccessibilityAudit; it prints findings as AUDIT lines and does not fail on them yet).
- 2026-12-25: Launch prep. docs/appstore/listing.md rewritten for the app as it is (promotional text, description, What's New, captions; old web addresses gone); nothing sent to App Store Connect. The store pictures' frames take each tab's poster colour and the four-tile mark (tools/build-appstore-shots.mjs), from screens named store… (StoreDemo: an ordinary made-up week, screenshots only). docs/appstore/shots still holds the old set until the owner has seen the new one. Plan's Goal card says "Reached" where the lift's name and "reached" were cut off.
- 2026-12-25: Two paywall lines changed, with the owner's yes: "Your subscription or free trial has ended…" (it also shows to people who had been paying) and "Settings › your name › Subscriptions" (what iPhones show now).
- 2026-12-25: The audit at large text and with Apple's accessibility check (31 pages, both themes; the lift logging page timed out). Fixed: Recover's three reason bars collapsed and their numbers broke in two at large text; TONIGHT and TOMORROW split mid-word and the three small cards had different heights (Plan's too); a two-line sentence touched the buttons under it on every tab; row notes and the footer line cut off; the "What's moving your score" pill. Recover's week said "Mostly rested" with Charge averaging under 31: now "Charge ran low". Left alone: small white words on Recover's blue and Progress's magenta measure about 3.3 to 3.6 to 1 against the 4.5 Apple asks for, because white on those bands is the owner's choice.
- 2026-12-25: Found on the screens before the next TestFlight and fixed: Fuel's card words went dark at 68% full with the colour still below them (now each word takes the ink of what is behind it, at any fill); a lift logged before exercises had ids said "First time" above its own "Last time" (its weight is still last time's, not worked out by the rule, because the rule only matches by id); the last digit of a Trends figure was shaved; the yearly price wrapped on the paywall at large text.
- 2026-12-25: A page opened from Trends is Progress magenta whatever it is about (owner). It was the colour of its subject, so Charge opened blue and running purple; now every pushed page keeps the colour of the tab it was opened from.
- 2026-12-25: TestFlight 2.0 (1314) uploaded from 767bcc0: large text fixes, the two paywall lines, readable Fuel cards, no "First time" over a last time. Not in it: the Trends pages in magenta.
- 2026-12-25: The owner approved the six new App Store pictures; they replace the old set in docs/appstore/shots. Not uploaded to App Store Connect. A page from Trends in magenta: on its way as TestFlight 2.0 (1315), from 694c2b2.
- 2026-12-25: The owner approved the App Store words (docs/appstore/listing.md; not sent to App Store Connect). The public privacy page (site repo DOTA) now reads the same as the app: a coach key's summary has planned sessions too.
- 2026-12-25: TestFlight 2.0 (1315) uploaded (app code 590ae85): pages opened from Trends in magenta.
- 2026-12-26: Train is one page (the owner's pick from three drawings; not on TestFlight). Today and Week are gone, with the swiping cards: the seven days sit under the logo with each session's short name, and the day you tap shows its card. Swap lights up the days it can trade with, Remove takes a session out, both with Undo; a day can still be held and dragged onto another. Lifts are changed in the opened card, Log as planned sits under them, and the week's numbers, Week in review and History are one page behind the last row. Drawn, waiting for the owner: Fuel and Recover without Week, the week as one card further down the page.
- 2026-12-26: A coach's plan comes up as that plan (AppCore CoachPlan.swift, CoachPlanTests). What was wrong: Accept cleared only the days the plan named, so the app's own sessions stayed among the coach's; a revision with an earlier `updated_at` than the plan it changed was dropped silently (now told apart by what it holds); sessions showed as "Strength", not the coach's name; the app's own weight rule beat the coach's load; effort, rest, tempo, notes, a run's minutes and a hold's seconds were never shown; Plan stayed on the app's own block. A revision now touches only the sessions it changes, one you moved stays put, matches and locked days stay, and the card says what would change. A plan that can't be used says why on Train and in the summary (`refused_because`). New change type `workout` (one session set, moved or taken out): needs Sync/supabase-10.sql run once by the owner (tried on a local Postgres, parts 1 to 10 in order). An injury still makes a coach's weight lighter. Plan's ring of numbered sessions: two replacements drawn, waiting for a pick.
