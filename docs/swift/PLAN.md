# Pacemade in Swift: the plan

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
| Side by side | the Swift app ships to TestFlight under a separate id (`com.touringgroup.dogfood.native`, name "Pacemade β") so both install together; data moves by an export file | proposed |
| The switch | the final build goes out under `com.touringgroup.dogfood` and imports the old app's data on first launch | proposed |

## Where things live

```
native/                     the Swift app (new)
  Pacemade.xcodeproj         or project.yml (XcodeGen), so the project file is generated, not hand-merged
  Engine/                    Swift package: pure logic, no UI. Unit tests check it against spec/golden*.json
  App/                       SwiftUI screens, design tokens, motion
  Health/                    HealthKit reading and writing (ported from ios/App/App/HealthBridgePlugin.swift)
spec/                       the written rules and answer files the Swift engine must match
.github/workflows/native.yml   build + engine tests + simulator screenshots on GitHub's Macs
.github/workflows/native-testflight.yml   upload "Pacemade β" (only when told to ship)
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
