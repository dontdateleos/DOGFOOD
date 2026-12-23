# Uptempo in Swift: the plan

Decided 2026-12-17: **option A**. Build a native SwiftUI app alongside the current one, reach parity, then
switch once. The current app (index.html in Capacitor) keeps shipping to TestFlight until the switch.

Each chat works on one step below. Start every chat by reading this file and `CLAUDE.md`, and end it by
updating the **Progress** log at the bottom.

## Decisions

| | Decision | Status |
|---|---|---|
| Approach | A: build alongside, switch once | decided |
| Platforms | iPhone only. Android would be a separate build later | decided 2026-12-17 |
| Current app | bug fixes only while the Swift app is built | decided 2026-12-17 |
| Minimum iOS | iOS 17 (Observation, SwiftData, Swift Charts, TipKit) | decided 2026-12-17 |
| Storage | SwiftData, a store file that can be exported and imported | proposed |
| Side by side | dropped: no separate β id | decided 2026-12-17 |
| Name | Uptempo (was Pacemade, before that Dogfood), wordmark UPTEMPO, the volt mark (three rounded parallelograms rising left to right; volt #D8FA36 on ink #0A0A0A, cream #F3F0E8). A side-by-side build, if ever made, is "Uptempo β". Bundle id, storage keys, widget kind and target names unchanged | decided 2026-12-18 |
| The switch | the Swift app replaces the current app under `com.touringgroup.dogfood` (App Store Connect app "Dogfood", version 2.0, builds from 1000) once it matches, and imports the old app's data on first launch | decided 2026-12-17 |

## Where things live

```
native/                     the Swift app (new)
  Pacemade.xcodeproj         from project.yml (XcodeGen), so the project file is generated, not hand-merged
                             (targets keep the Pacemade name; the app shows as Uptempo)
  Engine/                    Swift package: pure logic, no UI. Unit tests check it against spec/golden*.json
  App/                       SwiftUI screens, design tokens, motion
  Health/                    HealthKit reading and writing (ported from ios/App/App/HealthBridgePlugin.swift)
spec/                       the written rules and answer files the Swift engine must match
.github/workflows/native.yml   build + engine tests + simulator screenshots on GitHub's Macs
.github/workflows/testflight.yml   upload (app = swift; only when told to ship)
```

There is no Mac in the cloud session. Compiles, tests and simulator screenshots run on GitHub Actions macOS
runners and come back as artifacts. The Linux session can build and test the `Engine` package itself
(Swift on Linux), so most logic work does not wait on CI.

## Steps

| # | Step | Size | Done when |
|---|---|---|---|
| 0 | Rules and answer files: extend `spec/` beyond the scores to plan generation, progression, load and Charge, time estimates, warm-up and cool-down, the illness check, the weekly review. Storage schema (33 data kinds, 28 settings). A cut list for the user to approve. Design tokens (colours, type, spacing, radii) from the Studio look | ~1 week | `spec/` regenerates byte for byte; the user has approved the cut list |
| 1 | `Engine` Swift package | 2–3 weeks | every golden file and the 22 scenarios pass in Swift |
| 2 | Data: SwiftData models, import from the old app's storage and from an export file, export back out. Tested on an export from a real phone | ~1 week | a round trip loses nothing |
| 3 | Screens, in this order: Train and the log sheet, rest timer, Recover, Fuel, Build and Track, Settings and onboarding | 4–6 weeks | each screen matched against the current app's screenshot |
| 4 | Motion: animations, confetti, haptics, the 230 exercise figures | 2–3 weeks | figure contact sheets match |
| 5 | Side by side on both phones, fix the gaps, then the switch | 1–2 weeks | the user says switch |

Things that become easy once native, for after the switch: rest timer as a Live Activity (lock screen and
Dynamic Island), home-screen widgets, a Watch app, an iCloud backup.

## Progress

- 2026-12-17: plan agreed. v.341 shipped (last web feature release). Removed 9 functions nothing called.
- 2026-12-17: step 0, first pass. Merged `claude/admiring-johnson-81dg61` (watch double-count fix, 9 unused
  functions removed); 312/312 engine tests pass. Decisions confirmed: iPhone only, current app gets bug fixes
  only, iOS 17+.
  - `spec/` now regenerates byte for byte across runs: `tools/spec-dump.mjs` freezes the clock at
    2026-06-17 07:30 Brisbane. New answer files from made-up histories in `tools/spec-cases.js`:
    `golden-plan` (9), `golden-progression` (15), `golden-load` (load + Charge, 7), `golden-time` (96 +
    allowances), `golden-warmup` (warm-up + cool-down drills, 10), `golden-illness` (7 + CUSUM series),
    `golden-review` (5). Scenarios are 26 now, not 22.
  - `spec/tokens.json`: White and Studio Black, from computed styles (`tools/spec-tokens.js`): theme
    colours, type ramp, radii, padding, pills, tab bands, gutters.
  - `docs/swift/STORAGE.md`: 29 data kinds (34 with caches), 46 settings (26 chosen, 20 app-kept), 52 other.
    Key names double as the cloud backup's wire format. `sync:cloud:session` holds login tokens: never migrate.
  - `docs/swift/CUTS.md`: approved by the owner: cut 1–20 (not ported), keep 21–24 (personal sync, Files
    sync, the score readouts, Rebalance and Top up). Nothing removed from the current app.
  - Not done yet: `spec/README.md` still describes the old four files (it is not generated, so left alone);
    HRV is off in the app (`HRV_ENABLED = false`), so no answer file exercises it.
  - Step 0 is done. Next: step 1 (`Engine` Swift package).

- 2026-12-17: step 1 started. `native/Engine` (Swift package, iOS 17 / macOS 14) with 16 tests that read
  `spec/` directly. Ported and passing against the answer files: daily scorer, time estimates and
  allowances, illness CUSUM and radar gate, progression (all 15 cases), weekly review (core), load
  (EWMA channels, hard sets) and Charge. Every ported file also checks its constants against
  `spec/constants.json`. CI: `.github/workflows/native.yml` runs `swift test` on macOS for pushes touching
  `native/` or `spec/`. Swift 6.1 also runs in the cloud container (`/opt/swift`).
  - Charge's `size` in one load case is one unit in the last place off what a clean page gives; compared to
    1e-12 for now. Worth a look when the spec cases are next touched (state carried between cases).
  - Next in step 1: Systemic Readiness and the full illness window, bodyweight trend, warm-up and cool-down
    drill choice, the review's stretch/skills/deload parts, plan generation, then the 26 scenarios.
- 2026-12-17: step 1, second pass. Ported and matching every golden case: Systemic Readiness and its
  signal window (golden-load readiness, golden-illness gate), warm-up and cool-down drills (all 10), plan
  generation (all 9 `golden-plan` cases, two weeks each). 34 tests; green on Linux and macOS CI.
  - Apple's exp/log round a last unit differently from V8, so long raw doubles (readiness raw, Charge size)
    are held to 1e-12 relative; anything shown on screen is compared exactly.
  - Plan branches no case reaches stop with `fatalError("not ported")` rather than guess: injuries, sports,
    metcons and benchmarks, finishers/supersets, splits other than full body, goal-named lifts and skills,
    priority muscles, mobility assessments, races and taper, power blocks, learned swaps. Readiness and
    warm-up take injuries, Health runs/workouts, the stretch ledger and the bodyweight trend as inputs
    (empty in every case). Each needs answer cases before it can be ported: add them to `spec-cases.js`.
  - Spec gaps found: JS Sets dump as `{}` and Infinity as a string in `constants.json`; libraries must be
    loaded with key order kept (the daily drill rotation walks it).
  - Next: answer cases for the branches above, the review's stretch/skills/deload parts, then the 26
    scenarios.
- 2026-12-17: step 1, third pass. New answer cases from the app for branches the first ones missed:
  `golden-planBranches` (26: injuries, sport, engine block, benchmarks, finishers, supersets, upper/lower
  and PPL splits, goal-named lifts, skills, priority muscles, mobility assessment, races and taper, power
  blocks, learned swaps, six weeks with a deload), `golden-warmupBranches` (9), `golden-loadBranches` (7),
  `golden-reviewBranches` (5). `spec-cases.js` now clears the app's in-memory caches between cases: one
  answer had carried a stale form-level cache over from the case before (the app keys that cache without the
  morning entries' Health heart rate; harmless after a reload, not worth porting).
  - Swift: all 26 scenarios pass; every golden case passes except plan "tennis in season" (sports, being
    ported). 96 tests, green on Linux and macOS.
  - The warm-up's opener ramp reads injury flags left by the last `getInjuryMovementFlags()` call, not
    storage; the Swift side derives them from stored injuries.
- 2026-12-17: step 1, fourth pass. Sports ported (`Plan/PlanSports.swift`): `settings:sports`, game and
  session days, heavy-legs and heavy-upper eves, the in-season and off-season block orders, sport power and
  prehab work in lifts, the cardio trim, `placeSportSessions` and the validator's sport-load note. "tennis
  in season" passes; no plan case is pending. The last `fatalError`s are gone: pinning a mobility area,
  accepting a deload suggestion (`endBlockAtThisWeek(true)`), the localised deload, a metcon's sets. 101
  tests, green on Linux.
  - Not ported: unticking the Deload week box (`endBlockAtThisWeek(false)`) and `rebuildPlannedWeeksFrom`
    (only the automatic early-deload trigger needs it). Only one sport case exists; golf, climbing and two
    sports at once have no answer case yet.
- 2026-12-17: step 2 started. Data layer in `native/Engine` (see `docs/swift/DATA.md`): `StoreCore` (a
  JSON value that keeps key order and number text, the export file read and written byte for byte, a key
  catalog with what is kept or dropped, typed views that only change the field written, import and export
  without SwiftData), `WebKitStorage` (reads the old app's localStorage file, both WebKit layouts, with
  SQLite), `Store` (SwiftData records and the importer and exporter, Apple only). Sample:
  `spec/backup-sample.json`, a made-up history exported by the app's own button (`tools/spec-backup.js`,
  `node tools/spec-dump.mjs --backup-only`). 125 tests green on Linux (24 new); `StoreTests` (SwiftData)
  run only on macOS CI.
  - Found in the app's plan blocks: `injuryLighter` is an object (`{part}`), `plannedPattern` a boolean,
    and strength blocks carry `cooldown` and `cooldownNote`. None of these are in STORAGE.md.
  - Not done: a real phone's export (drop it at `native/Engine/Tests/Private/export.json`, gitignored, and
    run `testPrivateExportRoundTrip`); mapping the five device UI prefs into native preferences (screens
    step).
- 2026-12-17: step 3 started (screens): the frame, Train and the log sheet.
  - `tools/screens-web.mjs` shoots the current app with the made-up sample on 2026-06-17 07:30 Brisbane,
    every tab plus the log sheet, White and Studio Black, 390×844 at 2x (`docs/swift/screens/web`,
    deterministic). Text size is forced to 1 (cut #17).
  - `native/project.yml` (XcodeGen) builds "Pacemade β" (`com.touringgroup.dogfood.native`, iOS 17,
    iPhone). `native/App`: Studio theme from tokens, Inter 4.1 (OFL, bundled), tab bar, SwiftData store,
    Train (Today) and the log sheet (warm-up and lifts, edits a draft, Save writes a `training:` record).
    Other tabs are blank placeholders. Debug-only launch args: `-PMSample`, `-PMNow`, `-PMTimeZone`,
    `-PMTheme`, `-PMScreen`.
  - New `AppCore` target (Linux-tested): what Train and the log sheet show, worked out from records and the
    Engine; Engine gained `warmupKeyed`, `warmupMinutes`, `drillKey`. 130 tests green on Linux.
  - CI `native.yml` job `screens` builds for the simulator and shoots each screen on an iPhone 14; shots
    are printed into the job log too (`tools/screens-from-log.py`), then `tools/screens-compare.py` makes
    `docs/swift/screens/compare/<screen>-<theme>.png` (web | native). Train, log and lifts match except the
    native shots sit 47 pt lower (status bar; the web shots have none).
  - Not done: cooldown stage minutes, timer runs from sheet open, ticked drills don't write `warmupLog`,
    `morningScore` isn't saved with the session, the Week segment.
- 2026-12-17: step 3 goes on: the rest countdown, Recover and Fuel.
  - Rest: ticking a set (or Log set) starts the rest the set calls for (`lfRestSeconds`; 90 s with smart
    rest off, as in the sample) and shows the full-screen countdown: big clock, fifty ticks, Next, +30s,
    Skip, close. Close hides it and the rest runs on; it ends on its own. Shot as `rest` (web and native).
  - Recover: Charge, Sleep, Streak, Mind chips, Today / Week, the figure (Charge with its gauge against
    your normal), the band pill and line, the rows, the colophon. Writes `chargeWoke:<day>` and a learned
    `settings:sleepNeed` as the web does. Fuel: Nutrition and Hydration, the line, Log meal, calories with
    its bar, protein, the nudge row and More details; Week shows bars.
  - AppCore: `Readings` (Engine readiness and Charge from records), `Pillars` (targets, scores, energy
    availability, body trend, balance, bands), `RecoverScreen`, `FuelScreen`, `RestTimer`; tests check the
    web's own numbers and copy for the sample. `spec/constants.json` is bundled (conditioning costs).
    136 tests green on Linux. The tab mark in the header now ends at the gear, as on the web.
  - Differs: Skip's word shows (the web paints it in the pill's colour); the countdown's two-line lift
    name sits about 8 pt higher (SwiftUI can't tighten line height). Not done: Charge Week recap ("Helped
    most / Cost most"), the learned drain factor (always 1 here), the lift summary after a lift's last
    set, Apple Health rows, the macro ring, See why / Log meal / Check in actions, picking a rest length.
- 2026-12-17: step 3 finishes its screens: Build, Track, Settings and the first run.
  - Build: Body guide, sessions in the last 4 weeks against the 4 before, 8 weeks as bars, the rows. Block
    (weeks, focus), Plan the week (days, length, two a day, more options, split, deload, Generate 1/4/8
    weeks through the Engine's planner, the week as planned, a toast), Goals (up to 3, edit, add, Save
    writes `goals:<today>`), Body (levels, daily practice, injuries). Writes `settings:blockConfig` as the
    web does. Engine gained `PlanPublic.swift` (position, block type, goals, split label for AppCore).
  - Track: Trends (the figure with dots and swipe, 28 days as bars, Recovery / Body rows with sparklines
    and week deltas, Performance, goal lines). History and Muscles say they are not built.
  - Settings (the gear, over the open tab): the list and its pages; Backup & data exports through the
    share sheet (`StoreExporter.backupFile`), restores from a file (`StoreImporter`), Start fresh, Report a
    problem. Personal sync (5 taps on the Backup title): AppCore `PersonalSync` checks a coach plan,
    shows it, Accept writes the week (`weekplan:`), and builds the summary (schema 1, the web's ids).
    `SyncClient` reads plan.json / writes export.json in a Files folder, or uses your own cloud account
    (tokens in the Keychain; address and public key from Info.plist `PMSyncURL`/`PMSyncKey`, left empty,
    so the cloud part says "not set up"). Coach keys not ported. Paste/copy boxes cut (#15).
  - First run on Train when nothing is set up: the questions, the days it picks, weight, Build my first
    week (writes the setup, goal, body weight, two weeks of plan).
  - Shots `build track settings backup program block onboarding` in both runs (onboarding: nothing stored;
    `-PMInMemory` without `-PMSample` on the phone). 146 tests green on Linux.
  - Differs or stubbed: no contour lines on the first run, and in Black the web's first run shows the
    pink band at full strength (native dims it as on every tab; cause not found); sync bookkeeping and last export are device
    state (the import drops `sync:*` and `settings:lastExport`, so the Sync row is hidden and Backup says
    "never exported"); the Charge row's delta shows its words (the web's pill is blank); Body guide,
    Account & backup, Apple Health, Body metrics editing and the score readouts are placeholder pages.
- 2026-12-17: step 3 gaps closed (screens now do what the web does, except CUTS.md).
  - Buttons: See why, Log meal, Check in, Add water open their sheets and write as the web does.
  - Train: Week view (AppCore `TrainWeek`: 14-day bars, the day strip, stats, Weekly focus). The log
    sheet keeps the morning score with a saved session, warm-up and cool-down ticks write `drills:`,
    `warmupLog:` and `postMobilityLog:` (the web's drill keys and seconds), rest length presets (1M 90S
    2M 3M), and the summary card after a lift's last set (`LiftSummary`).
  - Recover: week recap (`RecoverModel.recap`: helped most, cost most, a tip, nights under 7 h); Mind's
    Start opens a 3/10/20 min timer (`MindTimer`, logs `mind:<date>`, resumes after a relaunch).
  - Fuel: the Apple Health row and the macro ring (`FuelModel.macros`). Track: History and Muscles.
  - Build: Body guide (`BodyGuide`: areas, rotation, pins, goal cards graded as the web, search), full
    screen over the tab bar. Settings: Account & backup (sign in / create / sign out / delete only),
    Devices (Apple Health connect and read), Body metrics editing.
  - First run: contour lines (marching squares ported, `Contours.swift`) and the full pink band in Black.
  - Shots added: `mind` (and the screens above in both runs). 161 tests green on Linux, 1 skipped.
  - Still differs: the learned drain factor is 1 (needs the web's per-session calibration); Train week's
    "done" is planned + logged, not the web's performance score; the account does not back up or
    restore (kept off to protect real data); VO2 max and the weight-seen flag are not imported; the
    first run's date and tab label are light on pink in Black (dark on the web); the score readouts stay
    placeholders (CUTS #23 is Keep; built in the entry below).
- 2026-12-17: step 3, the last gaps.
  - CUTS #23 and #24 built (the owner kept 21–24). Settings › About: "Why the score moved" (AppCore
    `ScoreReadouts`: a sample of today's score each time the records change, kept on the phone for 7 days,
    each move with its reasons) and "What the score is made of" (each part's weight against where it
    started). Build › Program › More: Rebalance week, Top up arms & shoulders (or priority muscles), Clear
    everything, with Undo (Engine `PlanTopUp`, AppCore `ProgramMore`). Answer files `golden-learning` (2)
    and `golden-topup` (7) from `tools/spec-cases.js`.
  - The learned drain factor (per-session calibration) and session performance (`Performance`) ported;
    Train week's "done" is the web's performance score.
  - Apple Health: VO2 max read once a day into `health:vo2`; what Health said about weight kept on the
    phone, and the scale note in Settings › Apple Health.
  - Account backup key by key, as the web's cloud backup (AppCore `CloudBackup`, App `CloudBackupRun`):
    pull, push, the first-link question (keep both, replace this phone, replace the account), Back up now.
    Same rows and values as the web, so both apps can share one account. Login only in the Keychain.
  - First run in Black: date, tab mark and the Today/Week segment dark on the pink band. Meditate sheet
    as tall as the web's.
  - Shots added: `about scorelog weights programmore` in both runs.
  - Still differs: Top up's order among equally free days follows key order (the web's follows the
    browser's storage order, so the sample's Fri/Mon swap); unavailable days and off days are not shown in
    More or the week board; Export calendar and Plan check stay cut (#12, #13). The account backup has
    only been tested on made-up rows, never against the real server.
- **2026-12-17, step 4 figures.** `tools/figures-dump.mjs` writes `spec/figures.json` (405 figures, the
  name rules). The renderer is ported to `AppCore/Figures` and drawn by `native/App/FigureView.swift`.
  - Checked: on Linux every SVG matches the web byte for byte (405 × 6 drawings), and 978/978 names. The
    contact sheets (`-PMScreen figures`, `tools/figures-web.mjs`, `tools/figures-compare.py`) match on
    810 of 810 cells. Sheets are in `docs/swift/screens/figures/`.
  - Shown: the hero on the lift being logged (shot `loghero`), and the drill rows (all or none, as on the web).
  - Not done: How-to has no native sheet yet. The web animates only the 3 figures nearest mid-screen;
    native animates every one on screen.
- **2026-12-17, step 4 motion, confetti and haptics.** Inventory in `docs/swift/MOTION.md` (live Studio
  motion, 50 keyframes, 87 transitions, 24 haptic call sites, confetti), each with its native mapping.
  - AppCore: `Motion` (every timing and curve, a browser-style bezier, the count-up, the sheet spring),
    `Confetti` and `Celebration` (the rain piece by piece as the web's, what earns it), `HapticGate`.
    Tested against node's numbers.
  - App: presses on every button, sheets on the spring with the scrim, the tab sweep, rise and nav dot,
    hero intro and count-ups, the Charge gauge, growing bars, the log sheet's morph, ticks and drill pops,
    the rest overlay, the lift summary, the check-in streak, toasts, the confetti rain (new best, week
    done, fuel target, streak milestones, green Charge), haptics through the gate. Reduce Motion respected.
  - Shots added: `confetti confettilate` (the rain held at 600 and 1300 ms) in both runs.
  - Not done: the Session done page (and its banner confetti), launch-in, chart line draws, collapsibles,
    the rest ring's tick fade, goal and skill celebrations, the haptics that ride on holds, swipes and
    drags the native app does not have. Toasts always rise from the bottom.
- **2026-12-17, the native shell and the switch.** The Swift app is set up to replace the current app.
  - `native/project.yml`: id `com.touringgroup.dogfood`, "Pacemade", 2.0; the current app's icon and launch
    screen, `dogfood://` scheme, Live Activities, privacy manifest (`native/Support`). New target
    `PacemadeWidget` (`com.touringgroup.dogfood.widget`, App Group `group.com.touringgroup.dogfood`): the
    current widget and Live Activity copied (`native/Widget`, `native/Shared`), between `widget:begin/end`
    markers that the TestFlight workflow deletes when the App Group is not set up (as testflight.yml).
  - Ported: Health workout writes with calories and the `settings:healthWrite` switch (`HealthWriter`),
    heart rate for sessions, Health change watching and the ten-minute reads; the widget snapshot
    (`AppCore NativeShell`, `NativeBridge`); the session Live Activity (`LiveSession`); reminders (bedtime,
    Sunday recap, meditation bell) and taps; Backup via the share sheet; the sync folder's iCloud refusal,
    OneDrive download and coordinated write.
  - First launch: imports WebKit storage once, never over records already in the store, never writes the old
    files (tested with rows held in the WAL); carries Health connected, last read, weight seen, last export,
    score log and the sync folder; never the login. New tests: `NativeShellTests` (8), WebKit (3), Store (1).
  - `testflight-native.yml`: app "Dogfood", build 1000 + run, widget gated by `DOGFOOD_WIDGET`,
    `PROFILE_TAG=Swift` for its profile names. Not run. `native.yml` release builds with and without the widget.
  - Not done: the bedtime note and its "Remind me" button (no native screen yet; `Reminders.turnOnBedtime`
    is ready), the week in review (taps land on Train's Week), the Settings connection check.
- **2026-12-17, screen and motion parity sweep.** `docs/swift/PARITY.md` lists every Studio tab, page,
  sheet, row, toggle, gesture and state as built, part, missing or cut (CUTS item named for each cut).
  - Built: How to sheet; Session done page; Settings › Display › Appearance (theme, contour lines, haptics
    switch); contour draw-in, breath and Charge amplitude; launch curtain and launch-in; toasts from the tap
    point; tap haptic only on a completed press; the log sheet on the sheet spring; swipe between tabs;
    figures animate only the three nearest the middle; Plan the week's Weeks select and Unavailable dates;
    Goals editor; Settings row sizes, Devices connected state; spark draws, collapsibles, rest tick fade,
    goal-reached celebration; log sheet Add set, Same as set 1, swipe to delete with Undo, Felt easy;
    Train's bedtime note with Remind me at hh:mm (`Reminders.turnOnBedtime`); Week in review (Train ›
    Week's count and dogfood://review open it); Track › History's All workouts and PRs pages.
  - New screens in `tools/screens-web.mjs` and `native.yml`: howto, appearance, goaledit, review,
    allworkouts. MOTION.md statuses brought up to date.
  - Still missing: see PARITY.md (change today's plan sheet, day options, log sheet lift menu beyond How
    to, metric detail page, workout and lift pages, weight sheet, skill advance, mood marks, hold gestures).
  - Note: CUTS.md #14 lists the bedtime reminder as cut; the note and its button were built on request.
- **Train and the log sheet, parity rows closed**
  - Session done tonnage: the native 2,150 against the web's 2,510 was native logic. A lift with no
    history (Barbell Row) opens at the bare bar (startingLoadFor, 20 kg), a lift with history at last
    time's weights, and a result lift (the throw) moves no tonnage. Now 2,510 as the web.
  - Engine `PlanDayOps.swift`: move a day, clear, not training / can train, skip today, trim to the main
    lifts, lift first, swap a day for the best session (chooseBestSessionFor). Each checked against
    the old app's own functions on the sample (records written and toast words).
  - AppCore `TrainMore.swift`: the rows under the session (the change made to today with Back to as
    planned, Warm-up, Cooldown), the card stack's daily injury check and Modify around, the injury check
    sheet's model (applyInjuryCheckin, injuryRedFlag), the day options sheet, chargeAdjustFor and the
    bedtime note's "tomorrow's weights go up x%" line, the floating button's word, hold to log and the
    strip. `Today.charge` sets the ground work's band (groundChargeBand): the sample's Charge 12 is
    "vlow", which drops the squat rest and gives the cool-down the web's 90/90 hip switches (~9 min).
  - Log sheet: Add warm-up sets (rampUpSets, warm sets not saved), set type menu (W / D / F, setTypes
    saved), Superset with next, Swap lift (the old app's list), Edit tags, Add a lift, Remove lift with
    Undo, Mark done toggles with its toast. A run or stretch session gets no lift rows (its form is not
    ported).
  - SwiftUI: TrainView rows, card, Change today's plan, type pills switch today, the floating button
    with hold to log, the strip, the sticky bar, the week's day sheet and drag; `TrainSheets.swift`.
  - Screens trainrows, dayopts, injurycheck, logmenu in both runs. Still open: the readiness cards,
    the Flow bar (stretch session form), Edit from day options goes to Build, skill advance (Build).
- **Train and the log sheet, round two**
  - AppCore `SessionForms.swift`: the run form (RunLog: type chips, distance, minutes, pace, the plan
    line, last run) and the stretch form (StretchLog: rows by category, sets ticked, holds) write the
    same `weekplan:` and `log:` records as the web's save, checked as exact JSON on the sample.
    StretchFlow is the hold card (Start, Now, Pause, Skip, Done, 5 s auto rest). `LogFormsView.swift`.
  - The web logs three types (Lifted / Ran / Stretched). A sport block has no log fields and there is
    no conditioning log, so native has none either.
  - The readiness cards: Take today down / Room to push / Hold (goal thresholds, signals, meta),
    devices disagree, the effort-setting line with Change it, the spacing cards, the Charge auto-apply
    drop; Accept writes `todayAdjustment:`. The sample's stack matches the web's four cards.
  - Day options: Edit on today opens that session in the log sheet; Add asks Lifted / Ran / Stretched in
    place and writes placeBlock's empty block. An empty lift session shows Add a lift.
  - Log sheet: a superset jumps to its other half; Swap has Pin; Add a lift takes a typed name.
  - Train: the sticky bar reads the scroll with onGeometryChange (and onScrollGeometryChange on iOS 18),
    so scrollTo shows it; scrolling redraws only the bar and the button. Injury chips fill their rows;
    the rows, card and alert take the web's sizes and its pale pink.
  - Still open: Edit on another day goes to Build; run and stretch drafts are not kept; holds and pace
    are typed (no wheels); the cards listed in PARITY's card-stack row.
- **Track, Build, Settings, Share and motion, parity rows closed**
  - AppCore: `TrackPages.swift` (metric detail with Daily / Weekly and drivers, a workout's page, its
    edit form and Delete, a lift's page, Lifts, Blocks), `BuildMore.swift` (a block week's sheet, the
    Weight sheet's guidance and save, the running starting point, the share card's words, Week in
    review's Sunday rule), `SkillBoard.swift` (Body's Strength and Mobility boards, the skill sheet,
    the progress box and Advance). Each checked against the web on the sample in Linux tests.
  - SwiftUI: `TrackPages.swift`, `BarTip.swift`, `SkillViews.swift`, `ShareCardView.swift` (the card is
    drawn as the web's canvas draws it and goes through the share sheet as a PNG),
    `WeekReviewAuto.swift`, `ContourParallax.swift`; the Block week sheet, Weight sheet and running
    start panel in BuildView; Legal's full Terms and Privacy policy with Read more; the tab swipe's
    peek, the lines' drift and scroll parallax, and the status strip's 240 ms fade in RootView.
  - Charge's chip "↑ 1.3" is kept: the web writes it and only its CSS hides it (a deliberate difference).
  - Screens metric, workout, workoutedit, lift, lifts, blocks, blockweek, weight, legal, privacy,
    runstart, strength, mobility, skillsheet, sharecard in both runs.
  - Still open: the skill sheet's ticks, Working on and Save skill goals (read-only here), the Mobility
    assessment section, the strength forecast line; the band blends between colours during a swipe on
    the web, natively each page brings its own band; parallax needs iOS 18; Train's hero bar labels.
- **Build's last part rows closed**
  - AppCore: the skill sheet edits a draft (tick, Working on, two at most) and `GoalSave.swift` saves
    it as saveGoalsFromForm does (first targets, timelines, the days ahead planned again); the Goals
    sheet saves through it too. `MobilityAssessment.swift` (lanes, knee-to-wall, the two-rung jump,
    its four records). `WeekReview.skillForecast` for the strength progress box.
  - `toFixed` in AppCore now rounds the exact value as Number#toFixed does (65.55 gives 65.5, not
    65.6); shown values that used printf rounding go through it. Tests from node.
  - SwiftUI: `MobilityAssessmentView.swift`; the skill sheet blurs the page and hides the bar; the
    band blends between two tabs' colours during a swipe with no sweep after; the Studio kettlebell on
    Block week's Lift line; the running start question balanced on two lines.
  - Screen assessment in both runs. Still open: parallax needs iOS 18; Train's hero bar labels; the
    week undo after a goals save.
- **Pre-release audit** (`docs/swift/AUDIT.md`): no blockers outside Train and the log sheet. Fixed:
  the first-launch import now still runs (missing keys only) if the store got records first, and
  skips an empty WebKit file; Start fresh blocks it; bare-string settings stored as the web stores
  them; workout reminders 1/0; smart rest on by default in Settings. Should-fix list there (Delete
  account while backup is off, Restore undo, speed on a long history, the store's `try!`).
- **Train and the log sheet, round three**
  - Engine: `TissueReadiness.swift` (computeTissueReadiness, the gate on Room to push);
    `Plan/PlanCards.swift` (currentBreak, checkDeloadDue, the run flags, longest-run jump, intensity
    share, hard-session readiness, rotation, week, block and retest cards, the deload step);
    `Plan/PlanInjury.swift` (injuryPlanChanges); pullDeloadForward rebuilds the weeks after it
    (rebuildPlannedWeeksFrom, `Options.fromWeek` in the generator) and keeps the week undo; JS.str no
    longer traps on numbers past Int64.
  - AppCore: `AutoAdjust.swift` (autoApplyAdvice's five rules, their note on the session and Undo, each
    changed day's planned_session); TrainMore builds the whole queue in the web's order, off the main
    thread; `InjuryLog.swift` (Log an injury and Update your plan?); the stretch log's readiness test
    answer; `Wheel` (the web's wheel ranges); `LogSheet.restoreWeek` (Undo re-mirrors each day).
  - SwiftUI: the card buttons (Yes, I was ill / No, Done, Retest), `WheelPicker.swift` for run and
    stretch numbers and the injury's severity, Hurt something, Edit on another day opens the log
    sheet on that day, the strip clear of the floating button, Injury check's title at 30 pt under
    the close button. Screens injurylog and logother added.
  - Checked against the web on sample variants: StackTests (10), InjuryLogTests, LogAsPlannedTests
    (hold Start now saves the untouched sheet, as the web, not every set ticked), SessionFormTests.
  - PARITY.md lists every record Train and the log sheet write and where each stands.
  - Still open: the generator's "trimmed …" note on a rebuilt week differs (Build's planner); Trim's
    recovery-time reason; a stretch save closes the sheet where the web stays open; the web rewrites
    drills:warmup as it draws the warm-up.
- **Last pass before TestFlight** (`docs/swift/AUDIT.md`, third pass; PARITY.md updated)
  - Build's planned_session callers: accepting a coach plan now rebuilds each date's mirror;
    purgeStalePlans is ported (`PlanPurge.swift`) and runs a few seconds after launch; the Exercise
    library's swapPlannedLift is Body guide › Swap a lift in your plan (`LiftSwap.swift`,
    `LiftSwapView.swift`). Rebalance, Clear everything and the goal rebuild already matched. Each
    checked against the web on the sample.
  - The rebuilt deload week's "trimmed …" note already matched the current web: the fixture was
    stale and is refreshed, so StackTests compares the whole rebuild again.
  - Train audit: a corrected session keeps its note; a non-number block setting no longer traps;
    the card stack 1.7 s to 0.04 s on two years of history; Train keeps Today and its rows per
    records version. `TrainOddDataTests` added. No blockers.
  - Still open: personal sync's revert (restoreSnap) is not ported, so it needs no mirror; a second
    lift session on the same day opens the first.
- 2026-12-18: shipped to TestFlight on the owner's word ("push to TestFlight" once it matches, replacing the
  current app): the Swift app as version 2.0, build 1273, under com.touringgroup.dogfood, with the widget
  (App Group found). The upload is now a job of testflight.yml (app = swift; app = web still sends the
  Capacitor app), since only workflows also on main can be started by hand. Account backup stays off
  (PMBackupOn false) until the owner has checked their data came across. Next: step 5, both phones.
- 2026-12-18: two sessions on one day now behave as the web's. The log sheet opens a slot and edits that
  slot's own record; Save never touches the other session; a saved lift's numbers come back into the sheet,
  so saving again corrects it. The day's menu, the floating button, Hold to log, Skip today and Train's card
  follow the web's slot rules, and a day with two sessions shows both names in the sheet to switch between.
  New answer file `spec/golden-slots.json` (the sample with an evening lift added, from `tools/spec-cases.js`)
  and `SlotTests`. AUDIT.md item updated.
- 2026-12-18: build 1273 had gone up as 1.0 (1) (XcodeGen wrote fixed Info.plist versions), below the
  current app's 1.0 (371). Fixed (Info.plist versions from the build settings; the upload checks them) and
  re-sent: 2.0 (1275), processed, in testing for the internal group. testflight.yml app = status reads
  App Store Connect's build states without changing anything.
- 2026-12-18: renamed to **Uptempo**, with the volt mark, in both apps (not shipped). Visible names, Health
  texts, notifications, widget text, legal copy, the colophon ("uptempo (adj.) - at a quicker pace than
  before."), calendar and backup file names. The mark is drawn once (`tools/uptempo-mark.mjs`, copied from
  348958d with `build-icon.mjs`, `build-launch.mjs` and Unbounded 800, OFL); the name is outlines in
  `tools/art/uptempo-word.json` (`tools/uptempo-word.py`, which also writes `native/App/CurtainArt.swift`), so
  the launch images, the web curtain and the Swift curtain are one drawing. App icon (light, dark, tinted),
  launch images (ink in both themes, storyboards on ink) and the web icons regenerated. The header mark,
  share card and both widgets draw the three leaves (Swift: `UptempoMarkShape` in native/Shared, checked by
  `UptempoMarkTests` against the JS and the rendered mark). The curtain plays the same three beats on the new
  lockup. New screen `launch` (web and native) holds the curtain on its settled frame. Kept: bundle id,
  storage keys, widget kind, `Pacemade`/`PacemadeWidget` targets, scheme and project (the workflows build
  them by name). Web v.342.
- 2026-12-18: the pause on a tab switch. Cause: each tab's model was built on the main thread on the first
  redraw after a save or a new minute (the minute rolled over between switches, so it looked random). On a
  three-year made-up history (2,891 records) that was Readings 0.93 s, Recover 1.0 s, Track 1.7 s, the week
  board 0.65 s, Fuel 0.15 s (Linux, release). Now every tab's model is built in the background after each
  change and each minute (`ModelStore`, AppModel.refreshModels) and a tab switch only looks it up (0.0 ms in
  `TabSwitchTests`). A model older than the user's own save is never shown: that screen builds it at once;
  the app's own writes (Health, the account, purge, the writes Recover and Build keep) are `quiet` and swap
  in when ready. The swipe's peek only glances (`tabPeek`); Train's card stack is kept across switches.
  Faster underneath, same answers (316 Linux tests): date parsing (`Day.number`/`string`), names without
  Foundation trimming, one decode per record per bag, Pillars' sessions once, Track's sleep debt, readings
  shared by Recover, Track and the week board, and a clock tick reuses the readiness window. Cold: Readings
  0.33 s, Recover 0.26 s, Track 0.28 s, Fuel 4 ms. `write` fetches only the keys it writes. Contours for
  every tab are traced ahead. To check on a phone: main-thread builds show as "Model built on the main
  thread" in Instruments' Points of Interest.
- 2026-12-18: CI made quicker at the owner's request: the screens job runs only for a commit whose message
  has `[shots]` (or by hand); runs queue instead of cancelling each other (cancel-in-progress false).
- 2026-12-18: 2.0 (1277) sent to TestFlight on the owner's yes: the Uptempo rename and Volt mark, the
  tab-switch fix (models built in the background), and two sessions a day (with the fix for re-saving a
  logged lift session).
- 2026-12-18: a new launch curtain for the Swift app, "uptempo" (not shipped): from the launch image's
  picture the three leaves pop in turn on a quickening beat (140, 440, 660 ms; a light tick each), the
  lockup shoots off up and to the right on the fourth (820 ms) and the ink opens along the leaves' slant
  behind a volt edge as Train rises in; gone at 1.3 s. A hitch pauses it; a slow launch breathes on the
  last beat (at most 4 × 720 ms). Touches go to the app from the exit on. Reduce Motion: a 300 ms
  cross-fade. Times in `LaunchMotion` / `CurtainClock` (AppCore, `LaunchMotionTests`); the web keeps its
  own curtain (PARITY.md). CI job `curtain` (`[curtain]`) holds a frame every 30 ms:
  `docs/swift/screens/curtain-sheet.png`, `docs/swift/screens/curtain/launch.mp4` and `launch.gif`.
- 2026-12-18: **No tap worked on the phone** (1275 and 1277; only swipes). Every Studio button had a
  TapGesture beside it for the press buzz; on iOS 18 and later it took the tap and the button's action
  never ran. `StudioPress` is now a primitive style around an inner Button that buzzes, then triggers
  (still only on a completed tap). CI job `taps` (`[taps]`, scheme `TapCheck`, native/UITests) taps the
  tab bar and Body guide on the newest simulator (iOS 26.2): the old buttons (`-PMOldPress`) fail, the
  new pass.
- 2026-12-18: **Tab switch by swipe.** The owner's recording showed the tab bar moving about 250 ms after
  the page landed, the swiped-in page drawn again on landing (count-up from 0, bars, a dim), and the peek
  playing its intro. The pages now sit on one strip keyed by tab: the tab opens at the release (tab bar
  then), the page under the finger is the same view once open (nothing drawn again or replayed), the
  page left stays beside it until the settle ends, and a page that comes back keeps its peek. Nothing
  plays on a peek; a swiped-in tab marks nothing fresh for 2.2 s (`switchTab(landed:)`, the web's
  `__noIntroUntil`); it starts its own work (writes, goal check) as it lands; the lines redraw as it
  lands. Track's hero keeps the swipe off only when open. A cancelled drag goes back. CI job `tabs`
  (`[tabs]`): `-PMTabDemo` taps and swipes through the real handlers while simctl records;
  `tools/tab-switch-frames.py` measures from a corner mark. Simulator, release to tab bar change: 200 to
  450 ms before, 0 to 83 ms after; changes after landing (replays) 4 to 32 frames before, 0 after.
  Taps still remount the tab (100 to 300 ms frames on the CI simulator, first visits worst): not yet
  kept alive.
- 2026-12-18: 2.0 (1279) sent to TestFlight on the owner's yes (run 279, fe1b4aa): the tap fix, the
  uptempo launch curtain (status bar hidden while it plays), the swipe fix. Open: keep tab views alive so
  taps are instant; check taps and swipes on a phone.
- 2026-12-18: 2.0 (1280) sent to TestFlight on the owner's yes (run 280, de8eccc). Owner: taps keep their
  own animation (a tap-slide was tried and reverted); a swipe that goes through redraws the lines at the
  release, as a tap does.
- 2026-12-18: Sleep need, a new method (the owner's ask; differs from the web on purpose). The web took the
  hours before the best quarter of Charge mornings, which fed on itself (Charge is partly sleep against
  the need). `Engine/SleepNeed.swift` starts from what you sleep (the larger of mean and median over six
  weeks, 21 nights at least) and moves up only on signs of debt: nights leaning long (catch-up, at 0.15,
  up to 0.5 h), and body (HRV, resting HR) or training still gaining with longer three-night stretches
  (a quarter hour each). Under 7 h only when confirmed; 6 to 10 h; a look a week, a quarter hour a step;
  "Still learning your need." until settled. Simulated sleepers come out 0.1 to 0.4 h over their need.
  Train's Today / Week is the other tabs' pill. Sent as 2.0 (1281) on the owner's yes (run 281, 89a89c9).
- 2026-12-19: On the owner's "do all of these": Recover's Sleep shows "Your sleep need" (learning or
  settled); Start fresh empties the backup's change list and clears old device state (AUDIT 7); account
  backup on (PMBackupOn true); workout reminders work: 7:00 on each of the next seven days with a session
  planned and none logged (ReminderTimes.workouts), rescheduled with the widget refresh. The E's notch is
  Unbounded's own design (the official file has it too). Tab pages kept alive: separate worker.
- 2026-12-19: **Tabs kept built.** A tab's page stays on the strip once opened (hidden: opacity 0, no
  taps, hidden from VoiceOver, a glance via `tabPeek`), and the tabs not opened yet are built hidden one
  at a time once the launch-in has played, so a tap only shows a page. The tap animation is as it was:
  the rise, hero intro, bars and count-ups play as a kept page turns from a glance into the open tab
  (`onChange(of: peek)` beside their `onAppear`); band sweep and lines are RootView's. Each tab keeps its
  scroll (the lines jump to the opened page's offset, `ContourScroll.jump`, `tabOpen`) and its own
  chips and segments. Hidden pages run no band sweep (`tabHidden`). Settings goes over the pages
  instead of taking them down. CI `tabs`, longest frame after a tap (display link, simulator): repeat
  visits 33 to 90 ms (was 59 to 125), first visits of Recover and Build 34 to 124 (was 98 to 280). The
  app's first tap of all still has one long frame (90 to 300 ms), not the page. The count-ups now show
  on a tap (the old stall had swallowed most of them).
- 2026-12-19: 2.0 (1282) sent to TestFlight on the owner's yes (run 282, e9bc007): tabs kept built, account
  backup on, workout reminders, sleep need on Recover.
- 2026-12-19: **Recover fleshed out** (owner: "flesh out Recover"; mobility and injuries felt hidden).
  Charge, under its rows: Tomorrow morning (the Charge a night of your need gives and lights out, from
  NightPlan; "Needs 7 nights" or "Hours have not clearly moved your Charge yet" when it can't say), What
  would help (the input pulling today down most, a point or more: earlier night, same wake time, easy
  day, breathing session, mobility routine, water; its pill opens Sleep, Mind, Add water or Train), Today's
  session when Charge is low or the app changed it (the auto-adjust lines, an accepted lever, weights
  down for Charge; Open Train), and Body: current injuries worst first with how bad now (tap: the
  injury check), log another, and mobility only as recovery work (today's routine, or one for the
  injured area or tired muscles: Train on mobility). Skill ladders stay on Plan. Sleep: a Sleep timing row
  (usual bed and wake over 14 nights and how far nights stray: Steady, Varies, Irregular; a late last
  night said). AppCore `RecoverMore.swift`, `RecoverMoreTests`; screens `recoversleep`, `recovermore`.
- 2026-12-19: **Fuel fleshed out** (the owner's ask; differs from the web on purpose). Apple Health's food
  is the base and meals logged here go on top only when Health has no food within 90 min of them
  (`Pillars.effective`, Health's food times now kept in `fuel:<day>.health.times`; without times, or
  when the meals here come to more, the larger counts as before; water stays the larger). Nutrition
  shows "From Apple Health" (its calories, protein and what was added here), the day's training row
  (carbs in g and g/kg, protein g/kg; fat 20% of calories on long run days up to 30% on rest days, so
  carbs follow the plan), and a carbs bar under protein. One-tap chips beside Log meal: the meals you
  usually log around now (twice in 28 days, within 2.5 h) and Same as yesterday; beside Add water:
  +250 and +500 ml; each with Undo. Timing tips by slot (a morning session: a snack 30 to 60 min
  before), tomorrow's long or hard run (carbs with dinner), rest days (protein over 3 to 4 meals).
  Water rises with sweat: 600 ml an hour of running, x1.15 from 20°, x1.35 from 24°, x1.6 from 28°
  (the weather a watch saves with a workout, now read as `tempC` on runs and workouts), 500 ml an hour
  of rides, sport and classes a watch recorded; the Water target row says why in one line. Screens
  `fuelplus`, `hydration`, `mealplus` (AppCore `FuelDemo`, made-up). On the owner's word, More details shows Energy
  availability only once it has a value and no longer shows Body trend (it moves to Progress).
- 2026-12-19: **Plan and Progress** (the owner: flesh out Build; goals, tests and skills felt hidden). The
  tab bar reads Train · Fuel · Recover · Plan · Progress (labels only; `Tab.build` and `Tab.track` stay).
  Plan (`PlanBoard`, AppCore) leads with the main goal: a lift's estimated max (best of the last three
  sessions), a race time from your runs (Riegel), the longest run or the weekly km, against the target
  with a bar, and a date only when the last 8 weeks' least-squares trend is moving the right way with
  three points over two weeks (otherwise it says why: not enough yet, not moving, over a year away);
  its history as bars with a dashed goal line. Then Goals (Edit), Block (the weeks, the easy week ahead,
  sessions done this week), Muscles under their weekly aim (lifted muscles, VOLUME_LANDMARKS), Skills &
  tests (each ladder you work on with its level, next rung and forecast, opening its sheet; Pick/Add a
  skill; the mobility test opens straight away), Recent bests (open the lift on Progress), and Program,
  Body, Weight. Progress leads with Charge, resting HR and sleep as a 28-day average against the 28
  days before (weight and body fat stay latest); its goals list moved to Plan. Shots `planmid`,
  `planlow`. Also: a skill saved with a negative level no longer crashes its progress box.
  Trims on the owner's yes: the mobility test has one home, Plan › Skills & tests (gone from Progress'
  Performance and the end of Body › Mobility; Train's retest card opens the same sheet; `-PMScreen
  assessment` opens it over Plan); no sessions hero on Plan (with no goal: "No goal yet" and Set a goal).
  Body trend moved from Fuel to Progress › Weight, under the chart (`MetricDetail.trendLine`: the weekly
  change against settings:bodyGoal's band, or "needs 4 weigh-ins over 10 days"); shot `metricweight`.
- 2026-12-19: **Trim** (the owner's audit: 1 to 4 and 6, with the moves). Cut Mind (chip, Meditate timer,
  bell, mindful minutes read, `mind` deep link screen), Recover's Streak chip and the sleep streak
  (Recover is Charge and Sleep; the training streak is a line on Train's Week, `TrainWeek.streak`
  from `RecoverScreen.trainStreakLine`), personal sync (AppCore `PersonalSync`, the Sync page, Paste a
  plan, the Files folder; the account session stays), About's score readouts (AppCore
  `ScoreReadouts` and the app's score log), and the unused Settings placeholders. Smart rest is a
  switch on the rest timer now. Old `mind:` and `sync:` records stay in storage and backups. Device
  state of the cut features is cleared once (`pm.cutTrim1`). Legal and Where your data goes now
  describe Account & backup instead of personal sync. About 1,250 lines out. CUTS.md lists it.
- 2026-12-20: Privacy text matches account backup (Health Shortcut out; how to delete a backup). Train's
  Week streak line says only what the streak needs ("1 more session this week keeps it going"), since the
  line above already counts the week's sessions.
- 2026-12-20: **Goal finish line, Low Charge mornings, pull to refresh** (the owner's yes on 4, 5, 7).
  Plan's hero, once the main goal is reached, says "🎉 Goal reached / 120 kg on 4 Jun, 7 weeks after
  setting it." (set date: the oldest goals record in an unbroken run holding that target), offers two
  next targets (lift +5 / +10 kg to 2.5; race time −2 / −4 %; longest run +10 / +20 %, from whichever
  of now and the target is further on) and Other (the goal editor), and "At your pace, 132.5 kg is about
  3 weeks away." only when the trend gives a date (AppCore `PlanBoard.Finish`). A chip saves the new
  target (`GoalSave.nextTarget`; the old target kept on the goal under `reached`, date and checkpoints
  dropped). The rain once per goal (celebrated:goal-reached:…), not when Progress already rained on the
  same lift goal, nor for one reached over two weeks ago. Low Charge mornings (AppCore
  `LowChargeMorning`): one note, "Charge 31 · Low / Short night after a heavy week. Today's session is
  lighter: weights down 5%. An early night tonight helps most.", from Recover's drivers, session lines
  and bedtime; 4:00 to noon, once last night's sleep is in and before a session, once a day (device
  `pm.lowChargeDay`); Settings › Notifications "Low Charge mornings", on by default. It goes when the
  morning's Charge is first worked out: on opening the app (shown as a banner even then) or when Apple
  Health wakes it. There is no BGAppRefresh. Health's background delivery needs the
  `com.apple.developer.healthkit.background-delivery` entitlement, added the same day (see the
  Forgot password entry below), so new sleep can wake the closed app and send the note; until a
  build with it is signed, it fires on the first open of a low morning. Pull down on Recover or Fuel reads Apple Health
  now (`NativeBridge.pullRefresh`). Shots `goalreached` (Plan with the rain held) and `notifications`.
- 2026-12-20: **Train: watch, last time, tests** (the owner's yes to the mock-up). AppCore `TrainPrompts.swift`.
  Watch logging: a strength workout Health has for today (entry.appleWorkouts, kind strength, 10 min or
  more) on a lift day whose slot is not logged gives a card on Train's Today ("From your Apple Watch",
  "Strength · 58 min", times, kcal, avg bpm, "Matched to today's Lower body. Check the weights, then save.").
  Confirm session writes settings:watchLink and opens the log sheet on that slot with every set ticked;
  Save stamps the session with the watch's start, end, minutes and heart rate (healthStart), so the load
  counts it once and nothing goes back to Health. Not this keeps the workout's start in settings:watchSkip.
  Last time: each set row reads "Last 97.5 × 5" (per-set weights when logged that way), and under
  the lift's aim "Last time 97.5 kg × 5, 5, 5, 4, 4" (the aim line already says today's change).
  Test due: in the block's last or easy week, the main goal's lift (else the most trained) with no set of
  3 reps or fewer under load in six weeks gets "Test due · end of block / Back squat 3-rep max / Week 5 is
  your easy week, a good time to test. Last test 112.5 kg, 8 weeks ago." Add puts a 1 × 3 test (isTest,
  coachKg from the best recent estimated max) at the top of the next lift day in 7 days, in place of the
  lift's usual sets; Later waits for the next block (settings:testLater). No lift due: the mobility test
  at six weeks (Start test opens it). Skill ladder tests are not offered yet. Shots `watchmatch`,
  `lasttime`, `testdue`. 13 tests (365).
- 2026-12-20: **Empty states and one word for one thing** (the owner's 6 and 8). Blank spots say when
  they fill in and what to do, counted where there is a count (AppCore `EmptyStates.swift`,
  `EmptyText`): Charge "starts after 3 mornings with sleep from Apple Health. 1 of 3 so far: check back
  Thursday" (3 is where the score really starts; a test checks it), Sleep without Health "From Apple
  Health each morning" with a Connect button (the existing Health request), resting HR "Needs a watch
  or ring worn to bed", Tomorrow morning "Fills in after a week · 2 of 7", sleep timing and Training
  and sleep counted, Progress' measures, Train's week, Plan's goals, Fuel, the widget. No more "-"
  values. `docs/swift/WORDS.md` is the word list (session not workout, Charge not readiness, easy week
  not deload, Log a niggle, block, `100 kg × 5`, `7 h 45`, `Bed by 22:40`, sentence case), and the
  app's strings follow it; old stored lines ("Readiness low") go through `Words.stored`. The Engine's
  own strings still match spec/ and keep the old words.
- 2026-12-20: **Security and privacy for launch** (the owner: do what can be done now). Account backup is
  encrypted on the phone: each value is sealed with AES-GCM (the row's key as associated data) under
  a key made from the password at sign in (PBKDF2-SHA256, 310,000 rounds, salted by account), kept in
  the Keychain as `backup-key` (AppCore `BackupSeal` is the format; CryptoKit in `SyncClient.Seal`).
  Plain rows from before still read; a phone that backed up before sends everything again, sealed
  (`State.sealed`, `resealAll`); one signed in before is asked for the password once in Account &
  backup (Unlock backup). Privacy policy (app and `docs/privacy.html`, effective 20 December 2026),
  the Health read string and the privacy manifest (email, health, fitness, other user content; linked,
  app functionality) now match Account & backup. `Sync/supabase-4.sql` drops personal sync's tables
  and token functions (run by the owner). 385 tests.
- 2026-12-20: **Forgot password, Change password, Low Charge while closed.** Sign in has "Forgot
  password?" (Supabase `auth/v1/recover`; "Check your email for a reset link."). The reset link opens
  Supabase's web page, and a password set there can't open the old encrypted backup: after signing in
  with it, a backup no key opens is AppCore `BackupSeal.OpenError.otherPassword` (`openRows(keys:)`
  tries the current key, then the old one), passes stop, and Account & backup asks "Your backup was
  locked with your old password. Start a new backup from this phone?" with Start new backup (the
  account's rows deleted, `CloudBackup.startNew` links as Replace my account with this phone, all
  sent sealed) and Not now. Nothing is deleted without that tap. Change password (signed in, with the
  key): current and new (8+, `PasswordChange.problem`), the current one checked by a password sign in,
  `PUT auth/v1/user`, and only then the new key is made and stored; the old one is kept as
  `backup-key-old` (opens only, never seals) and `State.beginRekey` makes the next pass reseal and send
  every key. The old key goes when a full push under the new one went through (`State.pushed(…,
  wasFull:)`); a failed push leaves pushedAt at 0, so the next pass sends all again with the new key.
  A second change waits until that is done. Sign out drops both keys. Low Charge while closed: the
  `com.apple.developer.healthkit.background-delivery` entitlement in project.yml and in the Capacitor
  app's App.entitlements and AppWithWidget.entitlements; asc-sign checks this run's profile carries it
  (`DOGFOOD_HEALTH_BG`) and testflight.yml takes it out with a warning when not, so signing can't fail on
  it. Health's observers now start at launch (PacemadeApp.init), not only on coming to the front, so a
  background wake is heard; sleep is delivered at once (others hourly), a sleep wake skips the
  once-a-minute limit, and iOS is told the wake is done once: after the read and `NativeBridge.refresh`
  (now returns its task, so the Low Charge note is scheduled first), after 25 s, or at once on an error.
  Health data can't be read while the phone is locked, so a wake while it is locked finds nothing new
  and the note waits for a later wake or the first open. 4 tests (389).
- 2026-12-20: **Before you start** in the Swift app: once per install (settings:disclaimer "1", the old
  app's key, so people who said yes there aren't asked again), the not-medical-advice card with I
  understand, over the tabs and under the curtain. Not on CI's sample or in-memory runs. Where your data
  goes reads "This phone · optional backup".
- 2026-12-20: **Accessibility for launch** (the look at the default text size unchanged). Text follows
  the phone's text size: `Inter.font` scales reading sizes like body text and 24 to 39 pt titles like a
  large title, leaves 40 pt and up (the heroes) as they are, and the whole app is capped at
  accessibility1 (`RootType` in Theme.swift). Rows measured to the point use `lineBox(h)`: exactly
  `h` at the default size, at least `h` when the text is bigger. The tab header, tab bar, Charge /
  Sleep chips with Today / Week and the charts' labels stay at the default size (laid out to the
  point); tab names show in the Large Content Viewer. VoiceOver: heroes read as one with the final
  figure ("Charge, 72, Good", "Calories, 1,840 of 2,600"), not the count-up's; rows read title, line
  and value; selected chips, pills, ticks and tabs say so; set rows say "Set 2 of Back Squat, 100
  kilograms for 5 reps, done" with Delete set as an action (the swipe); kg and reps boxes, rest
  lengths, reps in reserve, Log set, the floating button (Log as planned as an action), the week's
  days, the wheel (one adjustable control), Progress' hero (swipe up or down for the next measure),
  charts as a summary (low, high, latest), the widget as one line, the scrims as Close. Decorative
  marks, contours, gauges, tick lines and chevrons are hidden. Reduce Motion now also stops the
  confetti (the line and the buzz still come); Reduce Transparency swaps the sheets' blur for a plain
  dim. Small controls get 44 pt tap areas without changing what is drawn (settings button, back
  buttons, chips, Today / Week, Add set, rest, servings). Shot `largetext` (Recover at accessibility1).
- 2026-12-20: The log sheet starts a lift Train marks "lighter for injury" at that lighter weight (it
  started at last time's, as the old app did). Accessibility labels split for the compiler; the tab
  heading keeps "03 — RECOVER" as its identifier for the tap check.
- 2026-12-20: TestFlight 2.0 (1284) the nine suggestions, (1285) encrypted backup, (1286) passwords,
  Low Charge in the background (the profile carried the background-delivery entitlement), Before you
  start, accessibility, the last-time and injury-weight fixes. Personal sync and the coach key are
  coming back on the owner's word (they use an outside coach with a key).
- 2026-12-20: **Try with sample data** (for App Review and anyone new). On an empty first run (nothing
  this phone would back up), a quiet "Try with sample data" under the first question loads
  `spec/backup-sample.json` (made-up data only; now bundled in every build, and the release job checks
  it is there) through the store's importer. AppCore `SampleData.rebased` moves it to end this week:
  whole weeks, so weekdays, Mondays and the plan's days stay; the last night lands on today or up to
  six days before and the nights after it are copied from a week earlier, so Charge has last night.
  Every YYYY-MM-DD in keys, values and member names and every epoch-ms time (numbers, 13-digit ids,
  training:<date>:<ms>) moves the same days. The sample's phone state (bk:, sync:, studio:, Health and
  reminder switches, disclaimer, appearance, installKey) is left out. `settings:sampleMode` "1"
  (device-only in CloudBackup) marks it: "Sample data · Clear" under the date on every tab and a first
  row in Settings; Clear deletes every record but this phone's own display and device settings and the
  first run shows again. While it is on: CloudBackup's `note` records nothing (loading, using and
  clearing send nothing, no deletes) and passes stop (`CloudBackup.paused`); HealthWorkout.on, Low
  Charge, session, bedtime and week-recap reminders are off; Health reads and the old app's import
  wait. Shot `sampledemo` (first run with -PMInMemory, then the link's load). Review notes updated.
  8 tests (397).
- 2026-12-20: **Personal sync is back as Settings › Coach** (the owner's request; CUTS.md). A new row in
  Settings, signed in to the account only ("Sign in to Account & backup first" otherwise). Make a key
  ("Read my data and send plans" = scope `read`, "Send plans only" = `write`; `create_agent_token`),
  the raw key shown once with Copy (the key plus how to call `submit_plan`, `read_plan`,
  `read_export`, `submit_change`, `read_proposals`), the keys with Revoke (`revoke_agent_token`).
  The summary (AppCore `PersonalSync.buildExport`, now also `exercise_library`, `fuel_log`,
  `completed_at`, stretches, protein; checked against `Sync/Schemas/export.schema.json`) is upserted to
  `exports` 10 s after the last write it shows (`CoachSync.Debounce`, `touchesExport`) and on each
  check, only with a read key, never with `settings:sampleMode` on or in CI's sample and in-memory
  runs, and not again when it says the same (`fingerprint`). It is NOT encrypted; the page, the
  privacy policy (section 3, 6, 10, `dataGoes`, `docs/privacy.html`), the Health read string and
  `docs/app-store-review.md` say so. A check (app open, coming back at most once a minute, the page)
  reads the keys, the newest `plans` row (`PersonalSync.check`) and pending `proposals`. A new plan
  shows "Plan from your coach" on Train's Today (Review opens Coach, Not now hides it until a newer
  plan); the page has Accept (writes the week, Undo), Not now and Turn it down. Change proposals
  (nutrition targets, a day's meals, bodyweight, training setup, a new injury: AppCore `CoachChange`,
  the old app's buildChange) have Accept (Undo) and Turn down, and the coach is told. State in
  `pm.sync.state` (`PersonalSync.State`, reads older saves), no longer cleared by `pm.cutTrim1`.
  App: `CoachRun.swift`, `CoachPage.swift`, SyncClient's coach requests. 400 tests.
- 2026-12-20: **Uptempo Plus (StoreKit 2), nothing locked.** One group "Uptempo Plus": Monthly
  `com.touringgroup.dogfood.plus.monthly` A$14.99 (7-day trial), Annual `…plus.annual` A$119.99
  (14-day trial), Australian storefront; trials are App Store introductory offers read from
  `Product.subscription?.introductoryOffer` and `isEligibleForIntroOffer`, never written in the app.
  `PlusStore` (App/PlusStore.swift; not `Store`, the data module) starts at launch: loads the
  products, listens to `Transaction.updates`, reads `Transaction.currentEntitlements` (verified,
  unrevoked, unexpired), finishes transactions, buy (pending, cancelled, unverified handled),
  Restore (`AppStore.sync`), Redeem code (`AppStore.presentOfferCodeRedeemSheet(in:)`).
  `PaywallView` (App/PaywallView.swift): Annual pre-selected with "Save X%" from the real prices,
  "A$10.00/mo, billed A$119.99/yr", the trial, renewal and cancel lines above the button ("Start
  14-day free trial" / "Subscribe"), Restore purchases, Redeem code, Terms, Privacy; Reduce Motion
  and VoiceOver. Settings gets one row, `PlusSettingsRow` ("Not subscribed" → paywall, "Active ·
  renews 12 Jan" → Apple's manage sheet). AppCore `Paywall.swift`: the words and sums, `PlusStatus`,
  and `PlusGate` (policy `.off`; `.hardAfterTrial`, `.freeCore` and where each hooks in are written
  above it). `native/StoreKit/Uptempo.storekit` (both products, trials, a 1-month code, AUD) is the
  Pacemade scheme's StoreKit configuration (project.yml `storeKitConfiguration`, run from Xcode).
  Shot `paywall`: simctl launches don't use the StoreKit file, so it shows made-up A$ plans (Debug).
  docs/LAUNCH.md has the App Store Connect steps; docs/app-store-review.md the subscription notes.
  8 tests (397).
- 2026-12-20: **Short sessions fit more lifts** (the owner: a 45-minute session only got 3). At 45 min
  and under the Swift app now diverges from the old app (60 and up unchanged, proved by the spec's
  60-minute plan cases and a before/after snapshot of 60-minute weeks in `ShortSessionTests`).
  `TimeEstimate`: warm-up 5 / 4 / 3 min at 45 / 30 / 20 (was 7 / 5 / 3, which also held a 3 min
  cool-down), cool-down budget 5 / 4 / 3 (was 11 / 7 / 7) and now counted inside the session (the
  estimate is warm-up + lifts + cool-down, so the planner's lift time is the length less the
  cool-down), ramp-up 1 min for every compound after the day's first (2 min), heavy compound rest
  180 s at 31 to 45 min (150 s at 30 and under as before). `isShort` = 1 to 45. Planner
  (PlanStrength): picks a day 8 / 5 / 5 / 4 / 3 at 75 / 60 / 45 / 30 / under (was 8 / 5 / 3 / 2);
  over time on a short day, accessories pair into supersets on their own (antagonists first, then
  any two accessories off each other's muscles; main, skill, goal-named, sport and injury-flagged
  lifts never), marked A1/A2 as the superset setting does, before any cut, and again between
  cuts; after the cuts the last lifts cut come back if they fit (paired if that is what fits); the
  weekly-coverage top-up does the same on short days. Warm-up drills trim to the new allowance; the
  short cool-down still picks an area and keeps planned stretches, holds, moves and PNF before
  rolls, as many as fit. Lifts a day (made-up histories, strength / hypertrophy): 45 min 4-5 on
  full body and upper/lower (was 3, sometimes 4), estimate 39-45; a push/pull/legs split 3-5; 30
  min 3-4 (was 2-3); 20 min mostly 2, a heavy bodyweight day can drop to 1; 60 min as before.
  Train on the sample at 45: Warm-up ~5 min, Cooldown ~5 min (30: ~3 / ~4, 20: ~3 / ~3; 60 still ~6
  / ~9). Spec tests that compare short cases now assert the Swift values (TimeTests, PlanTests'
  three short cases, WarmupTests / WarmupBranchesTests' three short cases). The Train and log
  screens list a pair next to each other but do not label supersets yet. 416 tests.

- 2026-12-20: Build 2.0 (1287) on TestFlight: the coach without subscriptions (Uptempo Plus held out, back on
  the branch right after). Plan redrawn as six tiles (owner picked design C): Goal, This week, Block, Skills,
  Body, Weight (AppCore PlanTiles, tested); Goal opens the old hero and goals list, Skills the ladders and
  mobility test; muscles and recent bests stay on Progress only. planmid/planlow shots now show those two
  pages. Account creation failing for the second tester: Supabase "Confirm email" is on and the built-in
  mailer only sends to team members; the owner turns it off (or adds SMTP) in the dashboard.
- 2026-12-20: Plan in three tabs (owner's pick after the skills mock-ups): Overview (Goal, This week, Block,
  Weight tiles, Next up, Edit goals, Program), Skills (a card per ladder with Practise, the mobility test,
  add a skill), Body (injuries with Log, the weight's line, body guide, levels, measurements). One switch
  (`Segments`) for Plan's tabs and every Today · Week (Train, Fuel, Recover). planmid / planlow shots show the
  Skills and Body tabs.
- 2026-12-20: Build 2.0 (1288) on TestFlight (34d1ecf): Plan's three tabs, one Today · Week switch, shorter
  sessions at 45 min and below, Uptempo Plus in (PlusGate off, nothing locked).
- 2026-12-20: Consistency pass (not built yet; CI compiles the app). Shared pieces: RoundIconButton (every back
  and close, 44 pt hairline circle), PillButton sizes (compact 38, standard 42, wide 54 full width), one BandPill
  (dot / outline options), UnderlineTabs for Progress' chips and the log's stages, DaySeg on metric pages,
  DisclosureRow (folds, What the stages mean now opens its glossary), RowChevron, ChipLabel (36 pt chips),
  LinkLabel (caps links with ›), kicker() / micro() type tokens, calloutRule (left-rule notes), theme.bad (one
  red), StatusBarStrip (band behind the status bar on pages, sheets, the log and Recover). Progress pages and
  Week in review take BigPage's top and title; section heads lose their numbers; names keep their own case.
  Plan: cards on Overview only, Skills and Body as hairline rows, the Body guide pill gone. Goals: header back
  returns to the list, everything at the gutter; Remove this goal takes two taps. One Weight page: Plan opens
  Progress' Weight, which starts with the weigh-in (WeighInForm). AppCore: 24-hour clock, "7 Jun", "8–14 Jun",
  no full stop after the header date, "cal", "−1 rep", "Edit Lower", Settings row "Devices". Engine's warm-up
  ramp "35kg×5" left as is (golden spec). 427 tests.
- 2026-12-20: Fewer taps and accessibility pass (not built yet; CI compiles the app). Log: opens on Lifts
  once the warm-up is marked done, a set is ticked or there is no warm-up; the bar turns into "Finish · N of N"
  when every set is done; the lift's name opens Swap and its figure How-to; "+ Add set · Swap · How-to" under
  each lift (••• keeps warm-up sets, Same as set 1, superset, tags, remove); Add a lift always after the last
  lift; Log as planned has Undo. Delete on a past session goes at once with Undo; a stretch row's × is 44 pt
  with Undo; run types wrap. Plan: All blocks, Daily practice, Injuries and the Program week's days open
  things; Sport is a plain row; one More on Program; Rebalance, Clear everything and Remove this goal in one
  tap. The current rung is marked on a skill's sheet and the mobility test. Fuel and Recover rows that open
  nothing are plain rows; the meal sheet's chips have Undo; Log a niggle uses the 1–10 chips and a pinned
  Log it. Settings: Units on Display, How hard to push on Devices (their pages stay). Onboarding points to
  Plan › Program. VoiceOver: toasts spoken, Undo 10 s, the lift card waits, a Confirm action for Hold to
  confirm, selected states on chips, stats read as one; 44 pt targets on links, chips and •••; tab labels
  at dim; a gear for Settings. Reps-in-reserve chips left as they are (the scroll already ends well clear
  of the bar).
- 2026-12-20: widget redesign, option D (owner's pick of four mock-ups). Ink card, the number in cream,
  the mark in volt, and the day's Charge as a volt line from waking to now with a dotted line on to bed
  that drops by the next session's cost. The snapshot gains `line` (minute, Charge pairs from
  `WidgetSnapshot.line`: timed sessions drop over 40 min, untimed drain runs evenly, long day left to the
  widget). Lock Screen: a capacity ring and a bar with "woke N" and the next line.
- 2026-12-20: Fewer taps, round two (not built yet; CI compiles the app). Log: the rest runs in the bar
  (countdown, +30s, Log set live; its clock opens the full rest); a finished lift keeps a one-line result
  ("4×5 · +2.5 kg vs last") and the full card only for a new best; kg and reps on the wheel (kg by the
  plate jump), a change fills the later sets not yet done, Same as set 1 gone. Train: Log as planned beside
  Start. How-to from Train's session: Swap for today (Undo). Plan the week saves each change (split and
  weeks on the phone); Generate only replans; Unavailable's date and Add gone. Skills save when the sheet
  closes. Progress' Edit opens the log sheet when its save writes the same record (a lift session whose
  plan holds its lifts), else the old form; a correction keeps the saved duration, morning score and
  watch fields. Goals: Back saves (refused: stays), one Save goals with the running starting point.
  Fuel: +250 ml on Nutrition. Levels opens Skills; the Body page gone. Practise on a mobility skill opens
  the stretch log on its rung (AppCore SkillPractice). 436 tests.
- 2026-12-20: polish. The kg wheel goes finer (1.25, 0.5 or 0.25) when a logged weight is off the plate steps, so opening it never moves the weight. The widget line ends at the usual bedtime (`bedAt`: median bedClock of the last 14 nights, else wake + 16 h), labelled with its time.
- 2026-12-20: build 2.0 (1289) uploaded to TestFlight: the 13 fewer-taps changes, widget D, kg wheel and bedtime polish.
- 2026-12-20: sample mode no longer sends made-up Charge to the widget: the snapshot is `{day, sample: true}` and the widget says "Sample data is on. Turn it off in Uptempo."
- 2026-12-20: the E in the UPTEMPO wordmark redrawn plain (straight spine; Unbounded's notched one read as a flaw). One path, `PLAIN_E` in tools/uptempo-word.py, written into tools/art/uptempo-word.json, CurtainArt.swift and the web curtain; launch images rebuilt with tools/build-launch.mjs.
- 2026-12-20: Progress' Edit is always the log sheet, for a lift, a run or a stretch session (the old
  edit form is gone; the workoutedit shot shows the sheet). `Today(editing:)` opens the record's own kind
  and slot whatever the slot's plan holds, and Save writes back to that key. A lift session lists every
  logged lift (the plan's first, then the ones it lacks, ticked as saved, with drop and failure sets and
  reps in reserve); lifts left as saved are kept exactly. A run and a stretch session fill from the saved
  record and keep every field the sheet does not write (heart rate, start, splits, notes). A correction
  never creates a plan or writes over another kind's, never starts the day's clock, moves the day's
  summary only when it is this session's, and has no rest timer or Session done page. 443 tests.
- 2026-12-20: release audit fixes. Privacy policy (app and docs/privacy.html, same words) brought up to date: blood oxygen, nutrition and water, Health write, the encrypted backup stated precisely (the key stays on the phone; the password goes to Supabase Auth, which keeps a hash), coach summary deleted on revoke, account deletion, correct Settings paths, a marked `[support email]` placeholder (AppCore `SettingsScreen.supportEmail`). The whole app is paid by subscription with a free trial (no free version, no Plus tier): Terms and the policy say so, and that export and account deletion keep working without one (the gating itself is the owner's). Revoking the last read key deletes the `exports` row (`Sync/supabase-4.sql` adds the delete policy; run it in Supabase). Forgot password sends `redirect_to` docs/account.html, a static page that sets the new password or confirms the email. **Owner, in Supabase › Authentication › URL Configuration: Site URL = https://dontdateleos.github.io/dogfood/account.html, and add the same URL to Redirect URLs** (custom SMTP is still needed for emails to reach anyone outside the team). "Signs of illness" wording now says strain (the engine's spec-pinned gate reason is reworded on screen by `LowChargeMorning.gateWords`). Coach key copied this-phone-only with a 10-minute expiry; the plain export temp file removed after the share sheet; Oura/Garmin copy made generic; export file named uptempo-backup; workflows read-only token, the Apple key's jobs in a `testflight` environment, app and group names no longer logged. 446 tests.
- 2026-12-20: new app icon, the owner's design: contour lines, cream on ink, traced to tools/art/uptempo-icon.svg; tools/build-icon.mjs draws every icon from it (tinted slot white on black). The volt mark stays in the app and on the launch screen.
- 2026-12-20: app audit fixes (not shipped). Offline no longer signs you out (only a refused refresh
  token does; one refresh at a time; a quiet "Offline" note). Done over every keyboard, sheets rise
  above it, and the scrim puts the keyboard away before it closes a sheet. The injury check scrolls.
  The rest and the session clock outlive the log sheet (AppModel; the clock runs from
  logging:<date>.at), and a rest's end buzzes and chimes in the app or notifies in the background.
  A locked or failed Health read is not "no data" and not a sync. No more fixed 390 pt rows. Also:
  Undo toasts, Plan the week asks before Clear, bedtime and Sunday recap switches, the Live
  Activity opens the session and says NEXT SET, Restore and Sign in spinners, Replace this phone
  keeps an undo copy, race day is a date picker, Session done stops redrawing after its intro.
  447 tests.
- 2026-12-20: engine audit fixes (all but units). Bent stored dates, "nan"/"inf" text and odd array items can no longer crash or hang a launch (Day helpers total, bad-date records left out of RecordBag, plain-decimal number reading); RecordBag gives a changed copy its own decode cache; coach plans' dates checked strictly and coach sessions left alone by the purge, Rebalance and Top up; sleep debt against the learned need; jet lag noted on each open (DayOpen, which also prunes old today-only records); Health's second run and deleted food; per-day fuel targets; first link Keep both keeps the phone's edits; a Restore never turns sample mode on or mixes with it; wake clock, 0 kg, DST decay. Engine side only: own calorie target below the floor flagged (Targets.floorWarning), run minutes accept mm:ss. 475 tests.
- 2026-12-20: the in-app mark and the launch are the icon's contour lines (not shipped). tools/art/uptempo-contours.json
  is the one drawing (its inner and top lines were misnamed; fixed); `tools/contour-mark.py` writes
  `native/Shared/ContourMarkShape.swift` (replaces UptempoMarkShape), the current app's widget mark and the web's
  `<symbol id="upt-mark">`. Header mark 29 × 24 (lines never under 1.4 pt), widgets 18 × 15 and 17 × 14 in volt,
  share card 96 tall. Launch lockup: the mark, cream, centred over UPTEMPO (uptempo-word.json mark box 344.4 × 289.8);
  launch images rebuilt. New curtain: starts on the launch image (every line drawn), then each line is redrawn by a
  travelling gap, inner ring, middle, outer, top arc, at 140, 380, 560, 695 ms with a tick each; exit at 795, gone by
  1275. Slow app: the lines pulse in turn. Web curtain plays the same beats. Web header logo and its Health-read pulse,
  share card and old h1 mark use the symbol.
- 2026-12-20: launch lockup rebalanced (not shipped). The mark is 1.7 times as big (box 585.5 × 492.8, centred
  over the name, 90 units above the caps) and its lines 46 wide in the 1024 box on the launch (the icon keeps 34),
  so it holds its own over UPTEMPO; lockup now 1033.2 × 730, baseline 710. `tools/uptempo-word.py` moves the
  letters, writes the stroke into uptempo-word.json, and now also writes the web curtain's LW/LH/MB/MS/WORD.
  LaunchMotion.markBox and markStroke follow; launch images rebuilt. Animation unchanged.
- 2026-12-20: **the whole app is paid by subscription after a free trial** (owner's decision: no
  free version, no "Plus" tier). Nothing the person reads says Plus: group "Uptempo", Settings ›
  Subscription (status "Free trial · ends 27 Dec" / "Renews 12 Jan" / "Ends 12 Jan" / "Not
  subscribed", Manage → Apple's subscriptions sheet, or Subscribe; Restore purchases; Redeem code).
  Product ids keep `.plus.` (invisible; App Store ids can't be renamed once created). Who gets in is
  AppCore `AccessGate` (Access.swift, tested): open on an active trial or subscription; while
  StoreKit hasn't answered, open on the last entitlement saved on the phone until its end (+3 days
  if renewing); a renewing period that just ended stays open 3 days for the renewal; refunded or
  revoked locks at once; nothing saved waits 15 s for StoreKit, then locks; a clock set back earns
  no grace. `SubscriptionGate` (PaywallView.swift, over RootView) covers the app with the locked
  paywall once the first run is done (sample data counts); the first run itself is never gated. The
  locked paywall: "Start your free trial. Your first week is ready." (or "has ended" once the trial
  is used), both plans with Annual picked, the 3.1.2 lines plus "cancel 24 hours before the trial
  ends and you won't be charged", Restore, Redeem, Terms, Privacy, Export my data, Delete account
  (signed in), Clear sample data (sample mode). Nothing is deleted or hidden. Cancelled purchase or
  restore, "Nothing to restore", offline and Screen Time read as plain words, never StoreKit's.
  `PlusGate` and its policies deleted; types renamed `Sub*` (SubStore, SubPlan, SubPeriod,
  SubProducts, SubStatus). Debug: `-PMUnlocked` (YES by default with -PMScreen, -PMSample or
  -PMInMemory, so screenshots and UI tests run as before; Release has no bypass); shot `paywall`
  is now the locked paywall over Train with made-up A$ prices. docs/LAUNCH.md, app-store-review.md
  and appstore/listing.md say the app requires a subscription after the trial. 488 tests.
- 2026-12-20: product ids renamed before they exist in App Store Connect: `com.touringgroup.dogfood.monthly` and `com.touringgroup.dogfood.annual` (the earlier `.plus.` ids are not used).
- 2026-12-20: **Units work everywhere** (Settings › Units, settings:units {w: kg|lb, d: km|mi}). Stored
  values stay kg and km; AppCore `Units` (Units.swift, tested) is the one converter every screen uses,
  ported from the web's UNITS layer: lb and miles shown to 0.1 (1,000 lb and over whole), paces per
  mile, `text()` rewrites model lines written in kg/km ("107.5 kg" → "237 lb", "5:30/km" → "8:51/mi",
  "1.6 g/kg" → "0.73 g/lb", "(km)" → "(miles)"; identity in kg/km, so metric output is unchanged),
  typed or dialed input back to kg/km to 0.001 (re-shows as typed; a field left alone keeps its exact
  value). Lifts in lb: planned weights (plan, last time, warm-up sets, Felt easy's next time, Train's
  tile) go on the nearest 5 lb, plates are a 45 lb bar with 45/35/25/10/5/2.5, the weight wheel turns by
  5 lb. Covered: log sheet (boxes, wheel, aim, last time, plates, lift summary, rest and lock-screen
  lines, best toast), run form (distance wheel in miles, pace /mi, last run, plan line), weigh-in and
  weight guidance, Plan goals (figure, bars, goal line, next-target chips), Plan tiles, Progress (weight
  metric and chart, running row, lift pages, history, blocks, workout pages), Session done, Week in
  review and both share cards, Fuel's per-kg line, Health notes, adviser cards and auto-adjust notes,
  onboarding weight and run answers, goal distance field, how-to cues. Run form minutes are typed now
  (numbersAndPunctuation, "min or mm:ss"). Restore of a sample-mode file shows the engine's own reason.
  Fuel shows the safe-floor warning under the calorie target when your own target is below it. 501 tests.
- 2026-12-20: **pre-release visual audit fixed** (not shipped). Bottom bars get a paper scrim and room to
  scroll clear; Resume and other floating pills sit inside the 22 pt gutter; no "…" on any control (two-line
  bar titles, Start fresh on its own line, equal water chips, assessment hints on their own line). Onboarding
  hides the gear, Today/Week and the tab bar; the tab bar shows only on the five tab roots, labels on the
  gutter. Settings use the Plan band, detail pages take the tab they came from (Charge always Recover),
  one pushed-page header (SheetPage = BigPage top). Devices page finished, About shows version and build.
  One dose format (AppCore Dose: sets × reps, en-dash ranges, spaced units, m:ss), one caps label, thin
  weights, destructive actions in red, bare numbers labelled (Sleep score 80, Score 41, est. max since…),
  injury rating unified on the last rating everywhere, confusing strings rewritten (Check in / Not now,
  Log an injury, Up next). Weight hero matches the weigh-in; editing a session compares with the one
  before it (tested). 512 tests.
- 2026-12-20: Contour lines drift slowly (now 26 pt across, 40 pt down, 80 s loop, grown 7%) as an animated offset of the drawn layer; off with Reduce Motion, subtle lines and shots.
- 2026-12-20: Sign-outs: the session token is refreshed only while the app is open (inside a background task), the Keychain updates in place, and a session the Keychain refused is kept for the run. Coach plans and changes are accepted on Train's card (Accept / Not now or Turn down, See it all opens Settings › Coach).
- 2026-12-20: Log sheet: set rows follow the finger on a swipe, Delete grows behind, a tick at the 150 pt line and the row slides away on release; done sets get a light shade and ink numbers.
- 2026-12-20: Log set row fits narrow phones and large text: the range column and number boxes shrink first, the tick keeps its size.
- 2026-12-20: Pull to refresh on every tab (Train, Plan, Progress added): Apple Health, the coach and the backup, with an "Up to date" toast since the spinner can sit under the band.
- 2026-12-20: TestFlight 2.0 (1290) and 2.0 (1291) uploaded.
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
- 2026-12-23: 2.0 (1301) uploaded to TestFlight on the owner's word: How to rebuilt, week cards, the Beta flag, Sections, ideas A to T and the security pass, and the first upload under the Uptempo target names. Mac build and engine tests green. The owner has the GitHub and Supabase steps (Apple key into the testflight environment, a ruleset on main, `Sync/supabase-5.sql`) and will do them; not confirmed done. Not yet: How to's movement seen on a phone.
- 2026-12-23: Train's sessions are one card on Today and Week (`App/PlanCard.swift`): the lifts between hairlines, the contour lines faint behind, set ticks, and the card you are on lit as you swipe. Owner picked it from `docs/swift/screens/sec/cards-*.png`. On Today a tap on the card starts the session and a lift's name opens How to; weights, why lines and lifts past the fourth sit under it. The lit card is in Train's second colour (`Theme.litSecond`). Same day the owner moved the poster pairs (`docs/swift/screens/sec/order-1.png`): Train violet with yellow, Progress magenta with mint; Fuel, Recover and Plan as before. Not uploaded.
- 2026-12-23: 2.0 (1302) uploaded to TestFlight on the owner's word, from 43e9227: the session cards and the new colour order. The tap checks' two swipes (Today's cards, the workout's lift cards) had not passed when it went; stronger strokes are in `TapCheckTests` and still to be read.
- 2026-12-23: on Week a card shows the workout's name alone (the owner's ask); a tap brings out its lifts in place and a button on the card starts, opens or changes it. Not uploaded.
