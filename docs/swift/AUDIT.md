# Pre-release audit of the Swift app

2026-12-17, before the first TestFlight build that replaces the current app. Train and the log
sheet were left out (another worker was still on them). Everything here was checked in the code,
not taken from earlier notes. Tests: `cd native/Engine && swift test` (263 on Linux, 1 skipped),
`node tools/engine-tests.mjs` 312/312.

## Fixed in this audit

1. **The first-launch import could be lost for good.** It ran only into an empty store. If it
   found nothing or failed (it fails quietly), the first run showed. Answering it, or one Apple
   Health read, filled the store, and the old app's history was never imported after that, by
   this build or a later one. Now a store that already has records gets only the keys it lacks,
   once, and never over what is there. Start fresh leaves a marker so nothing comes back after it.
   (`Store.importFromOldAppOnFirstLaunch`, `Migration.records(from:notIn:)`, `noteStartFresh`)
2. **An empty WebKit file could stand in for the real one.** The best-ranked file was imported
   whatever it held. An empty newer-layout database (origin matched, so ranked first) beside the
   older file with the data would have been imported as "nothing" and marked done. Now the first
   candidate holding a key the import keeps is used. A read error still throws, so the import
   tries again next launch instead of falling back to a staler copy.
   (`WebKitLocalStorage.oldAppFile`)
3. **Bare-string settings were stored quoted.** The web keeps `off`, `balanced`, `white`, a
   date, as bare text (`{"__raw": …}` in the export). Native wrote a JSON string, so a Restore
   into the old app, or the account backup, would carry `"off"`. The old app reads that as
   neither on nor off (haptics, smart rest, theme, goal profile, health write, celebrated flags).
   `AppModel.write` now stores any top-level string as `localStorage.setItem` would
   (`RecordBag.storedForm`).
4. **Workout reminders wrote `on`/`off`.** The web keeps `1`/`0` and reads `=== '1'`. Now `1`/`0`.
5. **Smart rest showed off on a phone that never set it.** The rest timer had it on (the web's
   `!== 'off'`). Settings now reads it the same way.

New tests: `AuditTests`, `RestoreUndoTests`, `ModelCacheTests`, `FirstLaunchMergeTests`, `WebKitStorageTests.testAnEmptyNewerFileDoesNotHideTheData`,
`OddDataTests` (every tab's model on an empty store and on the sample bent: numbers as text,
nulls, empty objects, wrong kinds, negative and huge numbers; none traps), `BigHistoryTests`.
The macOS `StoreTests` first-launch test was updated for the merge and Start fresh (runs on CI).

## Blockers

None found outside Train and the log sheet.

## Should fix: done in a second pass

1. **Delete account** is hidden while `PMBackupOn` is false (`AppModel.backupOn`). The account is
   the old app's cloud copy of the real data, and this build never writes to it.
2. **Restore** now asks first ("Restore from this file?", saying a copy is kept). Before importing,
   everything on the phone is written to `restore-undo.json` in Application Support, as the web's
   `snapshot:<ms>`; no copy, no restore. Backup shows **Undo last restore** while the copy is
   there; it puts the store back exactly (`RestoreUndo.writes`: values back, added keys removed).
   Start fresh deletes the copy with everything else. A failed import is rolled back.
3. **Speed.** Each tab's model is kept per records version and minute (`ModelCache`,
   `AppModel.model(_:_:)`): Recover, Fuel, Build, Track, Muscles, Body guide, Week in review, the
   check-in sheet, See why and the metric page. On the two-year made-up history the first build
   of Recover and Track is about 0.5 and 0.75 s (release, Linux); each redraw after it takes about
   2 µs (`ModelCacheTests`). Still costing: the first redraw after each save or each new minute.
   Train now reads `app.trainWeekModel` and `app.readings` too (third pass below).
4. **The store's `try!` is gone.** If the store will not open, the file is left as it is, the app
   opens on an error page (`StoreErrorView`: what happened, nothing deleted, Copy details) over an
   empty store that is not kept, writes nothing and does not import. No crash at every launch.
5. **A failed first-launch import** now shows a quiet note above the tab bar (closable): the old
   app's data could not be brought over this time, nothing is lost, it will try again next launch.
   The half-done import is rolled back so a later save cannot keep part of it.
6. **Workout reminders** now do what the web's toggle does: turning it on asks for notifications,
   it stays on only if they are allowed (`1`, else `0`), and says "Workout reminders enabled" or
   "are off". **The web schedules nothing from this switch** (no code reads it but the toggle and
   the backup's device list), so neither does native. A real nudge would be new behaviour.
8. **testflight-native.yml** now runs testflight.yml's checks as they are: `APPLE_TEAM_ID` among
   the secrets, the `.p8` holding its BEGIN line, and "Ask Apple whether it accepts the key".

## Third pass: Train, the log sheet and the session forms

Checked after the Train worker finished (c70dfa2). Tests: 293 on Linux (1 skipped),
`node tools/engine-tests.mjs` 312/312.

**Blockers:** none.

Fixed:

1. **A corrected session lost its note.** Saving a logged lift session again (to fix a weight)
   wrote `notes: ""`. The web puts the logged note back in the form (`applyLoggedSession`), so
   it stays. Native has no notes box for a lift, so it now keeps the logged note.
   (`LogSheet.saveRecords`, `LogSaveTests.testCorrectionKeepsTheNote`)
2. **A crash on a corrupt block setting.** A `settings:blockConfig` with `blockIndex` or an
   early-deload length that is not a number trapped (`Int(NaN)`) in every tab that reads the
   block. Those now read as 0 (or one week), as JS carries on (`Plan.V.int0`). `JSONObject.int`
   uses `Int(exactly:)`, and the plan's typed set count can no longer trap on a huge draft value.
3. **The card stack took 1.7 s on two years of history** (release, Mac; about 5 s in debug). It
   is built off the main thread, but on every save, so the cards came late and the phone worked
   hard. Nearly all of it was recomputing Charge for the last three days to decide a stall
   deload, even when no lifts had stalled. That is now done only when lifts have stalled (the only
   case that reads it), and the stack takes 0.04 s. The answer is the same in every case.
4. **Train's body rebuilt Today and the log sheet on every redraw** (about 0.12 s each time on
   that history, Mac release; slower on a phone). `app.today` keeps the records part per records
   version and minute (Charge and readiness laid on fresh), and the Warm-up, Cooldown and alert
   rows are kept the same way.

New: `TrainOddDataTests`. It runs Train, the log sheet's Save, the run and stretch forms, Session
done, the card stack, day options and every day action, the injury check and Move. Inputs: an
empty store, the sample, and the sample bent (numbers as text or as words, nulls, empties, wrong
kinds, negative, zero and large numbers). Nothing traps. Timings on the two-year history: Today
0.012 s, log sheet 0.025 s, Save 0.005 s, card stack 0.04 s, day options 0.008 s (release).

Checked and fine:

- **Saves:** the lift save's key (the logged session's when there is one, so no duplicates),
  boxes, per-set reps and weights, volume, effort, result units, swaps and reconcile. Also the run
  form, the stretch form and Hold to log (tests against web output).
- **Destructive actions:** day options (Clear, Skip, Not training, Move, Swap) all give Undo.
  Remove lift and a swiped-away set give Undo. The rule the app applied itself gives Undo.
  Logged as planned has no Undo, as on the web.

Debatable, not changed:

- **Two lift sessions on one day:** fixed 2026-12-18. The log sheet now opens one slot
  (`Today(slot:)`) and edits that slot's own record (`findLoggedSession`, with the web's rule for
  old records with no slot); Save writes that slot's block and record and never the other one; a
  saved session's numbers come back into the sheet (`applyLoggedSession`), so a second save
  corrects it instead of writing the plan over it. The day's menu (Edit, Add a second session),
  the floating button, the strip, Start as planned and Hold to log (`todaysBlockAnySlot`), Skip
  today (the card's kind), Train's done state (either slot) and the sheet's AM/PM names
  (`renderLogSlotNames`) follow the web. The planned_session mirror already matched (the first
  lift of the day). Checked against `spec/golden-slots.json` (13 cases, `SlotTests`).
- **Numbers past about 1e18** in a record (someone typing 1e300 in a box) can still trap in
  places such as the score's inputs. Not realistic, so not chased.
  Chased 2026-12-22 (security pass, below).
- **Every set tick saves a draft.** Each save reworks the score sample and the card stack in the
  background. That is fine at 0.04 s, but it is CPU on every tick.

## Security pass (2026-12-22)

What comes from outside the phone (a coach's plan and changes, a file handed to Restore, a record
bent before it was stored) is held to limits. Tests: `HardLimitsTests`, `StoreCoreTests`,
`WebKitStorageTests`.

- **JSON depth.** The parser refuses anything nested past 64 levels ("nested too deep"), so a long
  run of `[` is a bad file, not a crash.
- **Whole numbers.** `Whole.int` (StoreCore) and `JS.int` (Engine) replace `Int(_:)` on any number
  that is or comes from a stored one: held to a range, NaN read as 0, the same answer inside the
  range. Every number in the sample set to 1e30, -1e30 and 1e300 builds every tab and every Train path.
- **Coach plans.** `PersonalSync.validate` refuses numbers out of range (sets 1 to 20, week 1 to 104,
  reps and seconds 0 to 3600, rpe and rir 0 to 10, load 0 to 2000, run 0 to 1000 km and 0 to 1440
  min), a weekday that is not Mon to Sun, and any text over 2,000 characters; `check` refuses a plan
  over 1 MB before parsing it. `flatten` keeps the week inside 1 to 104 for a plan kept by an older build.
- **Coach changes.** Dates must be real dates (`KeyCatalog.isRealDate`). The rows kept as waiting
  (`CoachChange.keep`): twenty at most, the note cut to 2,000 characters, none over 64 KB.
- **The old app's files** go on Start fresh and thirty days after the import (DATA.md).
- **Before set-up** there is only Train: no tab swipe, a link opens nothing, and records that stop
  being set up (Start fresh, an undone restore) bring the app back to Train.
- **Plain copies.** The undo copy of a restore is written with complete file protection, kept out of
  backups and removed after seven days; export files left in the temporary folder are removed at
  launch; Restore refuses a file over 50 MB before reading it.
- **Barcode lookup** has its own session: no cookies, no cache, "Uptempo" as its only name, and an
  answer said to be over 2 MB is not read.
- **Pasteboard.** Diagnostics are copied to this phone only, for ten minutes, like the coach key.
- **Launch arguments.** The last six `PMScreen` reads compiled into Release go through
  `MotionShots.screen`, nil outside Debug.
- **Lock Screen widgets** mark Charge as privacy sensitive. **The app switcher** sees the paper and
  the mark, not the app (`PrivacyCover`).

## Should fix later

7. **Start fresh** deletes every record and signs out, but leaves device state in UserDefaults
   (Health connected, score log, last export) and the backup's change list (tombstones for every
   key). If account backup is later turned on and the same account linked with "Keep both", those
   tombstones could delete the account's rows. Check before PMBackupOn goes true.
   Fixed 2026-12-19: Start fresh now empties the change list and clears that device state.

## Fine (checked)

- **Import paths and decoding.** Both WebKit layouts and the `WebKit/<bundle id>/WebsiteData`
  variant are searched; the newer layout's `origin` file is matched for capacitor + localhost.
  Values are UTF-16LE BLOBs and keys TEXT, which is what WebKit's `SQLiteStorageArea` writes
  today (`bindBlob(String)` upconverts to UTF-16; read back with `columnBlobAsString`). The file
  and its `-wal`/`-shm` are copied to a temp folder and only the copy is opened, so the old data
  is never written; rows held only in the WAL are read (tested).
- **Partial failure.** The import saves once at the end, so a crash or kill mid-import leaves
  nothing half-written and it runs again next launch. It runs synchronously in `AppModel.init`,
  before any screen, so onboarding cannot start ahead of it.
- **Key catalog.** Every key literal index.html reads or writes (68 stems) is in a family. Unknown
  keys are carried, not dropped. Dropped keys are device, sync and diagnostic state only; the
  device state that matters (Health connected, last read, weight seen, last export, score log,
  sync folder) is carried into UserDefaults.
- **`sync:cloud:session`** is skipped before its value is read, refused by the importer and the
  exporter, and never written by native (tokens live in the Keychain).
- **Export/Restore.** The sample round-trips byte for byte; export is the old app's format, in
  the original order, and the old app's Bulk Import reads it.
- **Account backup** is gated in `backupRun`, the only path to pull, push, first link and Replace
  my account (`clearAccount`). Personal sync's "summary out" writes the `exports` table only when
  the owner taps Export, as the web does; Accept writes only `weekplan:` after the plan sheet.
- **Record writes spot-checked against index.html:** water and meals (`fuel:`; edits keep `t`,
  other days keep Health's part), Mind (`mind:` sessions), check-in fields, Clear everything (every
  week Generate reaches, `planned_session:` mirrors, `planSummary:`), workout delete (the one
  `training:` key, tap-again confirm), Health workouts (same `HKMetadataKeyExternalUUID` as the old
  plugin, so edits replace the old app's copy rather than duplicate it).
- **Release config.** Launch arguments are read only under `#if DEBUG`; the sample is copied only
  in Debug and `native.yml` fails if it is in a Release build. Info.plist has both Health usage
  strings (`NSHealthUpdateUsageDescription` included), Live Activities, `dogfood://`, encryption
  exempt. Entitlements match the current app (HealthKit, plus the App Group only with the widget).
  Version 2.0 above the current app's 1.0; builds 1000 + run number, above its 100 + run number.
- **testflight-native.yml** signs Release of the app (and the widget when the App Group is on both
  ids) with profiles named apart (`PROFILE_TAG=Swift`), and shares the `testflight` concurrency
  group. **tools/asc-sign.mjs** changes are behind `APP_NAME`, `PROFILE_TAG` and `NO_WIDGET`, none
  of which testflight.yml sets, so its profile names and steps are as before.
- **Launch crashes.** The only force unwraps at launch are the bundled libraries and the store.
  Empty and bent records build every tab's model without trapping (OddDataTests).
- **Destructive actions.** Clear everything: tap twice within 3 s, Undo offered, deletes planned
  weeks only. Start fresh: a confirmation naming what it deletes, then every record, and sign-out.
  Delete account: hidden while account backup is off; otherwise a confirmation, and it deletes
  the server account only, not the phone's data.
