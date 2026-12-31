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

- 2026-12-31: The figure relit at the owner's ask, a drawing for now: light from behind, the head almost black with a line of light along the skull, the body turning to smoke (`tools/body/fog.py`). Dots lose their white ring: a small bright point with a tight glow of its own colour, solid where it sits on white.
- 2026-12-31: The look of the five tabs, drawn again and with the owner to decide. The all-pale, one-black-card version was turned down (too black and white); the newest drawing keeps each tab's own colour fading into the paper, no cards on the first screen, one picture, up to four numbers and one button, with more space. Agreed whichever way it goes: Train takes over the front page's figure and numbers, and every chart's dot is green, yellow or red for good, middling or poor. The rule behind the dots is in the engine (`Standing.swift`, tested), always with a word beside it so colour is never the only sign; no screen shows it yet. The exercise figures keep their lime.
- 2026-12-31: Every exercise figure (529, over 364 poses) is now the front page's body in place of the dotted one, a man's or a woman's by the same setting, built and not shipped. The engine draws it (`AppCore/Body`: the pose from the old rigs, skin, light, bars and bells as solids); the app draws a move in 21 steps off the main thread and keeps them (`BodyReel.swift`). The working muscle stays lime, the owner's call. The old line drawing stays in the engine: it still gives the benches, cables and floor. Owner: the front page becomes the Train tab, and dots everywhere say good, middling or poor (green, yellow, red) with a word beside them.
- 2026-12-31: Front page: the first set of numbers now shows even if the records change while the app opens (some screenshots caught it blank); title closer together, tab names inside the edge, today's dot marked on black, no dot under the Male and Female buttons.
- 2026-12-31: Drawn for the owner, not agreed: the five tabs in the front page's style (a figure each, few numbers, one black card), on paper and on the tab colours, and the exercise figures as the same bodies, posed from `spec/figures.json` (`tools/body`).
- 2026-12-31: The front page, agreed and built (not shipped): `FrontPage` in AppCore, `FrontPageView`. It opens the first time the app is used each day (a switch in Appearance), and Train's logo opens it again. A soft-lit figure with Charge, sleep, resting heart rate, sessions and calories left beside it, over today's session, the week and the tabs' names. The figure is a man's or a woman's, from the setting that used to be called Strength standard, now Male or female; until it is answered the page asks. In the morning, tapping sleep opens the Sleep screen, which no longer opens by itself after the front page. The pictures come from `tools/body` (MakeHuman's body, public domain).
- 2026-12-30: TestFlight 2.0 (1325) uploaded (app code 810e870), to the team only: the pull-up bar, the five ideas, the privacy corrections. The website's policy went live with it. Shown as drawings, waiting on the owner: one black card a tab, a body picture on Muscles, a month calendar, and a finished run with its route and splits (needs Apple Health routes and a new privacy line).
- 2026-12-30: Privacy policy corrected with the owner's yes (widget and watch, what a coach's summary holds, how long things stay, internet addresses, changes told in the release notes), effective 30 December 2026, in `docs/privacy.html` and `SettingsModel.swift`; the website's copy goes live with the upload.
- 2026-12-30: Owner: a pull-up bar has to be an option, and build all five ideas from the audit. Without a gym nothing hangs now (`Plan.needsBar`), nor needs a low bar or dip bars (`Plan.needsKit`): not in No gym for a few days, "No gym, bodyweight only", days at home, swaps or the warm-up and cool-down. A tick brings the bar back in each place (`pullupBar` in the setup, `bar` in `settings:nogym`; the coach's `pullupBar` and `pullup_bar`). Setup's last step offers Apple Health (`HealthReader.sync` waits until the week is built). Foods that match sit straight under the typing box, in one row that swipes. Recover says "No night from your watch" when its nights come from one. Plan says once when a race is sooner than the long run can build to (`RaceSoon`: under seven tenths of the race at the planner's own ceiling), and Train has a Race Sunday card in the six days before (`RaceWeek`). Bring your history lists every lift and what it goes under, and takes it all out again later (`HistoryImport.brought`). New screens: nogymbar, firstdone, mealmatch, recovernonight, racesoon, raceweek, bringlist, broughtin. Not shipped.
- 2026-12-29: Last of the audit, from the screens: nothing on the hands before a run (`Warmup.Day.runsOnFeet`), chart labels move left when the line ends under them, Devices says the time in 24 hours, a throw or jump's first-time line no longer talks about load, a run's warm-up ends in Start run (it said Start lifts). Engine tests 973.
- 2026-12-29: TestFlight 2.0 (1324) uploaded (app code 65bff9c), to the team only, on the owner's word. The fixes of the audit below are not in it.
- 2026-12-29: Owner: "audit everything again". Six readers, fixes with tests in `SecondAuditTests`, `HolidayIdeasTests` and `PlannerAuditTests` (972 engine tests). Two phones: a day changed on both is joined, a restore's Undo keeps what came after, a coach plan accepted on one phone is not offered on the other. Health: a nap is not the night, runs matched by overlap. No gym: a session that lands in the spell is made over and comes back after it. Import: more date formats, no doubles after a time zone change, asks about bodyweight squats and assisted lifts. Train's week was slow with a long history (2.2 s to 0.08 s at 600 sessions, test build): it worked out the whole Charge window and used only its days.
- 2026-12-29: The planner, measured before and after on 1,632 made-up weeks and 372 races. A race is always on the plan (317 to 372: walk-run beginners had none), no leg work the day before (54 to 0), nothing hard after it (42 to 0), and locked, moved and coach sessions are kept (`settleRace`). What is done or kept comes off the week, and fills a training day only when it is on one. A new runner's longest run goes up by half a kilometre once one is logged (it stuck at 3 km for good). Easy weeks have no tempo. A filler lift must have room under the week's top (glutes over range 30% to 16% of weeks, quads 12% to 1%) and prefers a kind of lift the day lacks (near-identical pairs 43% to 23%, `LiftFamily.swift`). "No gym" no longer plans a bench or machine lift. Known and left: "no gym" still uses a pull-up bar (the owner's decision), leg work two days before a race, a long run then heavy legs in about 7% of weeks, no word when a race is too soon to build up to.
- 2026-12-29: TestFlight 2.0 (1323) uploaded (app code 4622549), to the team only, on the owner's word; build 1321 was given to the outside testers. Owner: "do all" of the four drawn ideas, built. No gym for a few days (`NoGym.swift`, under "Not feeling 100%?" on Train): nothing, bands or dumbbells, until a day; the lift days in between are made again from lists of lifts that need no bar or bench, injuries respected, runs and matches left, and "Back at the gym" restores them. This week said once (`WeekFacts.swift`, `WeekPage.swift`): the figure, one line, minutes a day; the 14-day set bars are gone, the 12 weeks open in their row. Bring your history (`HistoryImport.swift`, `ImportPage.swift`, in Backup & data): a Hevy or Strong export read on the phone, unsure lifts asked about, one toast to undo, never written to Apple Health. A run on a hot day (`HotRun.swift`, `HeatReader.swift`, WeatherKit): built but off (`PMWeatherOn` false). Before it goes on: the owner's yes to the location words in `project.yml` and a line in the privacy policy, WeatherKit switched on for the app id at Apple, its entitlement added with the signing check, and location in the privacy manifest. How much a run is slowed is a rule of thumb, not a study's figure.
- 2026-12-29: TestFlight 2.0 (1321), app code b31dc11, to the team only: missed sessions, Not feeling 100%, runs on Apple Watch, three buttons on today's card. Given to the outside testers the same day. The audit fixes after it are not in it.
- 2026-12-28: Owner: the coach would not send bodyweight sessions unless the setting was on. The app never refused one; the briefing said every day that is not a home day "is at the gym", and the export shows `bodyweightAll` false. `COACH-PROMPT.md` now says no setting is needed and that what is said in chat wins. "No gym, bodyweight only" moved out of What › More to Plan my week and When (`NoGymRow`).
- 2026-12-28: Third audit (four readers), first fixes, with tests in `AuditFixTests`: "I'm better" never puts old sessions over a newer plan, "2 more days" on a spell, unwell days off keep the streak; a missed session keeps off the day before a race and beside full body; small foods counted one by one, "1 1/2 cups" adds; nights read before a flight stay; Keep both goes by when each side was edited, a phone just set up takes the account's plan, a sign-out by the server is said; a flow waits in the background and leaves out what was skipped. Then the planner (`RunnerWeeksTests`): a week made on its own grows from the last two normal weeks, not an average with easy ones in it (`normalWeeklyRunKm`), and a long race's long run takes the kilometres the other runs have no time for; a worse injury never runs more than a milder one; calf, ankle and neck injuries reach the small lifts; no run past what the longest allows; a varied lift keeps its plain name; an easy week is not "low" on Muscles; late in the week the next one is planned; a new lifter's three is said on What. Still to do from it: glutes and quads over their range on 4 to 6 lift days, a walk-run beginner's race, near-identical lifts in one session, bodyweight weeks that use a band or bar.
- 2026-12-28: Owner: "do all of these", the four drawn ideas. Missed session (`MissedSession.swift`): under today's card, moved with one tap to the first free day this week that is not beside the same muscles, nor for heavy legs the day before a match; Let it go stops the asking. Matches and races are never moved. Not feeling 100% (`EaseOff.swift`, `EaseViews.swift`): Unwell and Away turn the next 2, 4 or 7 days into rest, Run down halves the sets and shortens the runs, Something hurts opens Log an injury; after being unwell the first days back are easy (about half the days off, plus one); I'm better puts the rest back at any time. Runs on Apple Watch (`WatchRun.swift`, `App/WatchRuns.swift`): the next seven days' planned runs go to Apple's Workout app through WorkoutKit, from a row under a planned run; the switch is the phone's. Not proven on a real watch; Apple's pages do not say outright that an iPhone-only app is enough. Today's card has Start, Quick log and Change; Change's rows are now Swap days, Different session, Edit, Remove. The privacy policy does not mention runs sent to the watch: wording is the owner's to settle.
- 2026-12-28: Second audit, against the best training, running, recovery and mobility apps (owner asked). Two mistakes of the day before put right: taking the row off Train had left the week page, All sessions and New bests with no way in, so Progress has "This week and history"; and Start on a match or a coach's mobility session would have opened a flow, so only mobility the planner placed does (`TrainWeek.Session.flows`, tested). Also: skills pages are named Strength skills and Mobility skills (Strength was two pages), the goal's two buttons are one line each, and "What's moving your score" is a plain heading. Bigger ideas are with the owner as pictures: move a missed session, Not feeling 100%, planned runs on the Apple Watch, fewer buttons on the day card. Tap tests now cover the Mobility chip opening and starting a flow, and Progress's row to the week. Not on a phone yet.
- 2026-12-28: Owner: "fix all of them". Mobility's Start opens the flow player (one under way, or one the coach wrote, keeps its own page); the Flow pill and chip are gone. "Thoracic/Upper back" is "Upper back" (index.html, spec regenerated). Settings lost its line under the title. Train lost "Week in review and history". Flow screenshot route asks again until the player shows. Owner: "try again" on the two sport moves with no figure: the drawer gained a golf club and an exercise bike (index.html and FigureSVG.swift), so practice swings and the bike spin have figures and all 115 sport-routine moves do (529 figures). Not on a phone yet.
- 2026-12-28: Screens reviewed tab by tab from a full Mac set. The screenshot run now answers the camera question first (it sat over every later picture). The flow start page shows one large picture of the first move instead of five small ones. Not on a phone yet.
- 2026-12-27: TestFlight 2.0 (1319) uploaded (app code 3612e85), also to outside testers: the flow player (morning and night) and the coach's generate change. The owner ran `supabase-11.sql`. Mac run on d547e5d: engine, release and the four flow screens passed; on 3612e85 engine and release passed. In the screenshots the flow cover twice had not opened yet when the picture was taken (a launch-time race in the screenshot route only; a tap opens it).
- 2026-12-27: The flow player has a focus (owner asked, with an upper back one): Full body, Upper back, Upper body, Hips and legs (`FlowDay.Focus`). It is the line above the headline, tapped to choose; kept in `settings:flow.focus` for morning and night alike. Upper back is its own area mix (mid-back and shoulder blades 1, chest 0.6, shoulders 0.5, neck 0.4); the others are the composer's upper and lower. Tested: every focus, both parts, every length, a fortnight fed back, always a session; upper back spends over 60% of its work time on those areas. Screens: flowback, flowbackplay. Words only say what it is for, no promise about what it does.
- 2026-12-27: Owner: Train said two changes from the coach but they did not show. Train's card now shows the first change that can be applied, not only the first sent (one that cannot be applied used to hide the rest behind Review). A change of a kind the build does not know says to update the app, not "Unknown change type". Not confirmed which of these the owner hit: asked for the build number and what the Coach page says.
- 2026-12-27: What the owner hit (on 1319): the coach sent `generate` with action build, every day was planned already, so Accept only said "Your days are already planned" and the change stayed waiting. Now an accepted build that finds every day planned plans the days ahead again (as rebuild), says so, and has Undo; the card's line and the coach briefing say this too.
- 2026-12-27: Owner: the golf routine had no picture. The sport-day routines (each sport's `beforeSession` / `afterSession`) were never in the figures' name check: 52 of their 115 moves had none. Now 113 have one: an exact-name rule each at the top of `NAME_FIX`, to poses that already existed, plus four new poses (club_turn, trunk_rot, shuffle, finger_pump). `figures-dump.mjs` reads these names too (1,317 names, 527 figures). Left without, no true pose yet: practice swings (two tries did not read as a swing) and the bike's easy spin (the rig has no bike).
- 2026-12-27: TestFlight 2.0 (1320) uploaded (app code 19a614b), also to outside testers, on the owner's yes: the flow focus picker with upper back, the coach fixes (an accepted build replans when every day is planned; Train shows the first change that can be applied) and the sport-routine figures. Mac: engine, screens and Release passed on 19a614b (Release needed a rerun: it had not been given a Mac).
- 2026-12-27: Owner: the coach said it could not send bodyweight or bodyweight mobility sessions. The app already took them (new test: a workout change with bodyweight lifts and one with a mobility session are both accepted); the briefing never said how, and its "Loads in kg" read as a rule. The briefing now spells out bodyweight lifts and mobility sessions. `generate` also takes `bodyweight` (the setup's bodyweightAll, kept) and `mobility` (with or without mobility sessions).
- 2026-12-30: Supabase organisation and project "Dogfood" are now called "Uptempo" (label only; the project ref and keys are the same). mail.thinkswim.com.au is verified in Resend, for sign-in emails from uptempo@mail.thinkswim.com.au. Uptempo is not on it yet: it needs a sending key pasted into Supabase by the owner, so it still uses the built-in mailer (2 an hour). Still open: Site URL is localhost and the account page is not live. Removing the Resend integration in Resend deletes its key and switches custom SMTP off.
- 2026-12-30: The account page is live at thinkswim.com.au/uptempo-account.html (a copy of `docs/account.html` in the website repo; change both together), and Supabase's Site URL points to it. The app still asks for the old github.io address, which is not in Redirect URLs, so Supabase should fall back to the Site URL. At the next app change, set `accountPage` in SyncClient.swift to the new address and add it to Redirect URLs. Not yet tried with a real email.
