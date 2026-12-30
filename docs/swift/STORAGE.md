# Storage schema (current web app)

Everything the app stores, written down for the SwiftData port. Taken from `index.html` (every
`storage.set/get/list/delete`, every `localStorage`/`sessionStorage` call) and checked against a live
run with made-up data. Line numbers are approximate and will drift.

**How it is stored.** One flat string→string store. `window.storage` (get/set/list/delete) is a thin
wrapper over `localStorage` in the iPhone app (index.html ~10650), so the keys reached through
`window.storage` and the keys read with `localStorage` directly share one namespace. Values are JSON
except where marked *bare string*. Dates are local `YYYY-MM-DD`; a week is named by its Monday.
Timestamps (`at`, `timestamp`) are epoch ms unless marked ISO.

**Cloud backup copies everything that has a `family:` prefix** except the device-only list
(`sync|bk|studio|eyes|testdata|ui|debug|tmp|snapshot:` and 12 named `settings:` keys, ~60793). So the
key names are effectively a wire format too: the port must keep them or map them both ways.

## Summary

| Group | Count | What |
|---|---|---|
| 1. Data kinds | **29** key families (25 records + 4 day-scoped working state) | must migrate |
| 2. Settings | **46** keys: 26 the person chooses + 20 the app learns/bookkeeps under `settings:` | migrate (most) |
| 3. Other | **52** keys/families: 5 caches, 4 one-shot flags, 2 backup/dev, 24 device UI prefs, 14 sync/backup, 3 sessionStorage | rebuild or drop |

Honest counts: the brief guessed ~33 data kinds and ~28 settings. Data is 29 (34 if you count the 5
caches as data). Settings is 46 because 20 `settings:` keys are engine state, not choices, and 14 live
only in `localStorage` (no `window.storage` call), which is easy to miss.

| Key pattern | Group | Migrate |
|---|---|---|
| `entry:<date>` | 1 | yes |
| `training:<date>:<id>` | 1 | yes |
| `weekplan:<date>:<am\|pm>` | 1 | yes |
| `weekmeta:<monday>` | 1 | yes |
| `bodymetrics:<date>` | 1 | yes |
| `goals:<date>` | 1 | yes |
| `injury:<id>` | 1 | yes |
| `fuel:<date>` | 1 | yes |
| `mind:<date>` | 1 | yes |
| `practice:<date>` | 1 | yes |
| `condresult:<date>:<key>` | 1 | yes |
| `rec:<date>:<id>` | 1 | yes |
| `autoAdjust:<date>` / `autoAdjust:deload:<blockStart>` | 1 | yes (recent only) |
| `todayAdjustment:<date>` | 1 | today only |
| `exFlags:<date>` | 1 | today only |
| `mobilityPin:<date>` | 1 | yes |
| `dayoff:<date>` | 1 | yes |
| `prepDone:<date>:<warmup\|cooldown>` | 1 | yes |
| `warmupLog:<date>` | 1 | yes |
| `postMobilityLog:<date>` | 1 | yes |
| `stretchLedger:<date>` | 1 | yes (future dates rebuildable) |
| `mobilityAssessHist:<date>` | 1 | yes |
| `ktwHist:<date>` | 1 | yes (never read) |
| `nextkg:<exercise name, lowercased>` | 1 | yes |
| `emphasis:history` | 1 | yes |
| `chargeWoke:<date>` | 1 (day state) | today only |
| `morningAsked:<date>` | 1 (day state) | today only |
| `logdraft:<date>:<slot>` | 1 (day state) | optional |
| `logging:<date>` | 1 (day state) | optional |
| `settings:*` (45) + `practice:settings` | 2 | see tables |
| `planned_session:<date>`, `sessionSummary:<date>`, `planSummary:<monday>`, `scoreLog:<date>`, `health:vo2` | 3 cache | rebuild |
| `celebrated:<key>`, `celebrate-state:<id>`, `weekreview:seen:<monday>`, `plan:<date>` | 3 flag | carry the first three |
| `snapshot:<ms>`, `testdata:seeded` | 3 | drop |
| 24 device UI keys (`studio:*`, `eyes:*`, …) | 3 | map 5, drop rest |
| `sync:*`, `bk:*` (14) | 3 | drop |
| `dogfood:autoUpdatedTo`, `import:result`, `bk:reloaded` (sessionStorage) | 3 | drop |

---

## 1. Data kinds

### `entry:<date>` — morning check-in and wearable night
The day's recovery record; feeds every score. Writers (four, all merge onto what is there):
`saveRecoveryEntry` (Settings form, adds `algoVersion`, `disagreements`), `setMorningContext` (morning
sheet), Shortcut relay import (~18022, maps `hrvOura`→`hrvApple`), `syncNativeHealthOnce` (~18289, fills
gaps only). Read by `scoresForEntry`, the signal windows, the illness check, Charge, Recover.

| Field | Type | Notes |
|---|---|---|
| date | string | |
| durationHrs | number? | hours asleep |
| sleepEst | 1? | set when the "usual night" default was saved untouched |
| wakeClock / bedClock | "HH:MM"? | |
| sleepScoreOura, sleepScoreGarmin | number? | 0–100 |
| wakeTimeOura, wakeTimeGarmin, awakeMin | number? | minutes awake in the night |
| hrvGarmin, hrvOura, hrvApple | number? | ms; Apple is SDNN, kept apart |
| hrvBaseline | number? | ms |
| restingHR, sleepingHR | number? | bpm |
| hrvStatus | string? | `balanced\|unbalanced\|low\|poor` |
| trainingStatus | string? | `productive\|maintaining\|peaking\|overreaching\|detraining\|unproductive\|recovery` |
| loadRatio | number? | Garmin acute:chronic |
| readinessOura, bodyBattery | number? | 0–100 |
| alcohol | 0\|1\|2? | none / a drink or two / more |
| unwell | 0\|1? | |
| tagStress, tagTravel, tagCaffeine | 1? | absent when off |
| respiratoryRate | number? | breaths/min |
| temperatureDeviation, wristTempC | number? | °C |
| spo2 | number? | % |
| hrNadirFrac | number? | |
| steps, activeCalories, mindfulMin | number? | kcal, min |
| sleepSource | string? | |
| appleSleepStages | {deepMin, remMin, coreMin, awakeMin}? | min |
| appleRuns | [{start ISO, durationMin, distanceKm, avgHR, source}]? | turned into `training:` runs by `autoLogHealthRuns` |
| appleWorkouts | array? | other watch workouts, counted as load |
| appleHealthUnmatched | [{field, value}]? | unknown Shortcut fields, kept |
| disagreements | [{metric, ouraValue, garminValue, delta, thresholdUsed}]? | form only |
| algoVersion | string? | form only |

```json
{"date":"2026-03-04","durationHrs":7.25,"wakeClock":"06:40","hrvApple":48,"restingHR":54,
 "respiratoryRate":14.1,"alcohol":0,"unwell":0,"tagTravel":1,"steps":8120}
```

### `training:<date>:<id>` — a logged session
`<id>` is normally the session timestamp (`training:2026-03-04:1772600000000`); the seeders and tests
use other suffixes (`s1`, `r easy…`), so treat it as opaque. The key is the session's identity: edits
reuse it. Writers: `saveBlockPlanEdits` (strength/run/mobility, ~31216/31291/31354),
`reconcileLoggedSession` (rewrites `workoutTag`), workout editor (~58586), lift swap (~38326),
`autoLogHealthRuns` (Apple Health runs). Read through `getAllTrainingSessions` (cached).

Common: `date`, `slot` (`am|pm`, missing on old rows → am), `type` (`strength|run|mobility`),
`timestamp`, `notes` string?, `source`? (`Apple Health`).

Strength: `morningScore` number?, `workoutTag`, `focus`, `deload` true?, `durationMin`?, `startedAt` ms?,
`totalVolume` (kg·reps), `exercises[]`:

| Field | Type | Notes |
|---|---|---|
| name, exerciseId? | string | |
| sets, reps | number | reps is the mean when per-set differs |
| repsPerSet, weightPerSet | number[]? | |
| weight | number | kg, heaviest set |
| area, secondaryArea, movement | string | |
| volume, primaryVolume, secondaryVolume | number | |
| effort | {level, label, dropPct, sets, assumesConstantLoad, rir?, source?}? | |
| toFailure, wasReintroSet | bool | |
| setTypes | string? | per-set letters, `d`/`f` = drop/failure |
| repsPrefilled, weightTyped | true? | |
| result, resultUnit | number, string? | timed/distance lifts |

Run: `runType` (`easy|long|tempo|interval|hills|race|…`), `distanceKm`?, `durationMin`, `pace`
("5:30/km"), `avgHR`?, `walkRun` true?, `plan` string?, `planReps` object?, `healthStart` ISO?,
`healthSource`?. Mobility: `stretches[{name, sets, holdSeconds, area, skill?, levelIndex?,
isReadinessTest, reps?, perSide, passed?}]`, `totalHoldSeconds`. A session from the flow player also has `durationMin`, `startedAt` and
`flow {part: morning|night, shape, focus, style, arc, minutes, moves[]}`: what the composer reads back as its history
(Swift only; `settings:flow {morning, night, focus}` keeps the length last chosen for each and the focus (full, upperBack, upper, lower)).
(Swift only; `settings:ease {reason, from, back, full, before: [{key, was, now}]}` is a spell off, Not feeling 100%: `before` puts the days back. A session made easy carries `details.eased`; a missed one you let go, `details.letGo`. `settings:nogym {kit: nothing|bands|dumbbells, bar?, from, back, before}` is a few days without a gym, kept the same way (`before` may hold a key more than once, the newest last): `back` is the first day at the gym again, a session made from what you have carries `details.noGym`, and the planner reads the record too. `settings:raceSoon {date, km}` is the race whose "too soon" word was answered with Keep it. `settings:coachPlan {id, print}` is the coach plan last accepted, by what it holds, so your other phone does not offer it again. A hot run answered carries `details.heat: slowed|left`. A session brought in from another app has `source: Hevy|Strong`, its start in `startedAt`, and is never written to Apple Health.)

```json
{"date":"2026-03-04","slot":"am","type":"strength","timestamp":1772600000000,"morningScore":71,
 "workoutTag":"lower","focus":"strength","notes":"","durationMin":52,"totalVolume":4200,
 "exercises":[{"name":"Back Squat","exerciseId":"back_squat","sets":4,"reps":5,"repsPerSet":[5,5,5,5],
 "weight":105,"weightPerSet":null,"area":"quads_knees","secondaryArea":"hips","movement":"squat",
 "volume":2100,"primaryVolume":1470,"secondaryVolume":630,"effort":null,"toFailure":false,"wasReintroSet":false}]}
```

### `weekplan:<date>:<am|pm>` — a planned block
The plan. ~120 call sites write it: the generator (`generateMultiWeekProgram`, `generateRunPlan`,
metcon/sport/mobility placers), every editor, swaps, injury changes, auto-adjust, plan sync accept.
Shape: `{ type, details }`.

- `type:"strength"` → `details`: `exercises[]` (name, area, secondaryArea, movement, exerciseId,
  sets, repLow, repHigh, plus engine flags as they apply: `isMainLift`, `goalNamed`,
  `plannedPattern`, `isPowerLead`, `isSkillWork`, `injuryFlagged`, `injuryLighter`,
  `skippedForInjury`, `supersetGroup`, `dropSet`, `tempo`, `timedHold`, `holdSeconds`, `perSide`,
  `dose`, `isConditioning`, `swappedFrom`), `workoutTag`, `plannedFocus`, `blockType`,
  `deloadApplied`, `supersetPairs`, `dropSetCount`, `densityMultiplier`, `finisher` object|null,
  `metcon` object? (`{key,name,format,minutes,title,moves,note,rpe,recovery,scoring,scaleDown,
  scaleUp,benchmark,grade,avoid}`), `notes`.
- `type:"run"` → `runType`, `distanceKm`, `targetPace` (min/km), `warmup`, `notes`, `weekKm`,
  `strides` {n, sec}?, `reps` {kind, n, onSec, offSec, onPace, easyPace, warmKm, coolKm, km, estMin}?,
  `estMin`?, `race` true?; walk-run: `walkRun`, `runLevel`, `runLevelLabel`, `runIntervalSec`,
  `walkIntervalSec`, `intervalReps`, `durationMin`, `sessionBody`.
- `type:"mobility"` → `stretches[]` (name, area, category, domain, reason, sets, holdSeconds, reps,
  perSide, prescriptionType, skill, skillLabel, levelIndex, levelCount, isReadinessTest, evidence…),
  `notes`; sport days add `sport`, `kind` (`game|training`), `title`.

```json
{"type":"run","details":{"runType":"easy","distanceKm":6,"targetPace":6.5,
 "warmup":"Walk, then ease into the first kilometre.","strides":{"n":6,"sec":20},"weekKm":18,
 "notes":"Auto-generated — part of an 18 km week"}}
```

### `weekmeta:<monday>` — week flags
Deload marker and validator notes. Writers: deload toggle (`{deload, manual:true}`), auto deload
(`{deload, auto:true}`), `pullDeloadForward` (`{deload, pulled:true}`), plan validator
(`validatorNotes`). Read by `isDeloadWeek`, Week tab.

| Field | Type |
|---|---|
| deload | bool? |
| manual, auto, pulled | true? (who set it) |
| validatorNotes | [{kind: spacing\|capacity\|volume, date?, text}]? |

```json
{"deload":true,"auto":true}
```

### `bodymetrics:<date>` — weight and body fat
Writers: Settings body metrics, Plan weight sheet, Fuel weigh-in (`source:"manual"`), first-run
setup (weight only), Apple Health scale (`source:"Apple Health"`). Read as "latest at or before day".

`{date, height cm?, weight kg?, bodyFat %?, source?}`
```json
{"date":"2026-03-01","height":178,"weight":77.6,"bodyFat":17.5,"source":"manual"}
```

### `goals:<date>` — goal set, dated when saved
The current record is the latest key ≤ today. Writers: `saveGoalsFromForm`, first-run setup,
`advanceSkillLevel`, auto mobility skill goal (~41961). Read by `getCurrentGoals`.

| Field | Type | Notes |
|---|---|---|
| date | string? | **missing** when rewritten by the auto mobility-skill path |
| list[] | | index 0 is the main goal |
| .type | `strength\|hypertrophy\|running\|…` | |
| .role | `main\|also`? | |
| .detail, .targetExercise | string | |
| .targetWeight kg, .targetDistance km, .targetTime min, .targetDate | ?| |
| .isMaintenance, .autoBenchmarked | bool | |
| .timeline, .timelineUnit | array, string? | |
| skillGoals[] | {category: exercise\|mobility, skill, levelIndex, isMaintenance, autoGenerated?, advancedOn?} | |

```json
{"date":"2026-02-20","list":[{"type":"strength","role":"main","detail":"","targetExercise":"Back Squat",
 "targetWeight":120,"targetDistance":null,"targetTime":null,"targetDate":"2026-06-01","isMaintenance":false}],
 "skillGoals":[{"category":"mobility","skill":"deepsquat","levelIndex":1,"isMaintenance":false}]}
```

### `injury:<id>` — an injury (`id` = creation ms)
Writers: `addInjury`, re-rate, check-in sheet (`applyInjuryCheckin`), resolve. Deleted on remove.

`{id, part, type: general|tendinopathy|sprain_strain, date, initialSeverity 1-10, onsetSeverity?,
prevSeverity?, movement, irritability, halfLife days, notes, resolved, resolvedOn?, decayFrom?,
confirmedOn?, checkins?[{d, v}], redFlags?[string]}`
```json
{"id":"1772000000000","part":"left knee","type":"tendinopathy","date":"2026-02-25","initialSeverity":4,
 "movement":"squat","irritability":"moderate","halfLife":45,"notes":"","resolved":false,
 "checkins":[{"d":"2026-03-01","v":4}]}
```

### `fuel:<date>` — meals and water
Writers: Fuel tab (`fsave`, `daySave`, water sheet), `mergeHealthFuel` (Apple Health totals), plan
sync. Read by `fuelEffective`, `pillarFuelTargets`, Charge.

`{meals:[{n, cal, p g?, c g?, f g?, t ms}], water ml, health?:{cal, p, c, f, waterMl, at}}`
```json
{"meals":[{"n":"Oats","cal":420,"p":18,"c":60,"f":9,"t":1772590000000}],"water":1500}
```

### `mind:<date>` — meditation
`logMind`. `{sessions:[{min, at, src: manual|timer}]}`. Apple Health minutes come from
`entry.mindfulMin`, not here.

### `practice:<date>` — daily squat-hold / hang seconds
`renderDailyPractice`. `{squat sec?, hang sec?, squatHalf?, hangHalf?}`
```json
{"squat":180,"hang":60}
```

### `condresult:<date>:<key>` — a metcon / benchmark result
`saveCondResult`. `{date, key, kind, bm bool, score string, rpe 5-10?, at}`. Also counts against Charge.

### `rec:<date>:<id>` — a recommendation-card decision
`logRecDecision`. `{date, type, title, meta object, decision: accepted|dismissed, timestamp}`. Read to
keep a dismissed card away and by the adaptation history.

### `autoAdjust:<date>` and `autoAdjust:deload:<blockStart>` — the app's own plan edits, with undo
`writeAutoAdj`, `readAutoAdj`. `{date, applied:{<rule>:{at, changes[], notice, line, on}}, undone:{<rule>:…}}`
where rule is `spacing|readiness|runload|charge|deload` and a change is
`{k:"field", key, path, from, absent, to}` or a whole-week swap. Only needs today's and the current
block's for a port.

### `todayAdjustment:<date>`
`applyTodayAdjustment`. `{date, lever: reps|sets|weight|pace|distance, delta}`.

### `exFlags:<date>`
`setExerciseFlagDecision`. Map `exerciseId or name → decision string`.

### `mobilityPin:<date>`
`{date, areas:[area]}`. Deleted when empty.

### `dayoff:<date>`
`setDayOff`. `{date, at}`; presence is the flag.

### `prepDone:<date>:<warmup|cooldown>`
`{done:true, at}`; deleted to untick.

### `warmupLog:<date>`, `postMobilityLog:<date>` — mobility done
`writeDrillLog` → `${logKey}:${date}`. `{date, areas:[area], secondsByArea:{area: sec}}` (warm-up
credits 0 s by design). Read by `loadWeekStretchLedger`.

### `stretchLedger:<date>` — mobility seconds planned
Written at plan generation (`saveStretchLedgerFor`). `{date, secondsByArea}`. Past dates count only
if not logged. Future ones are rebuildable from `weekplan`.

### `mobilityAssessHist:<date>`
Dated copy of each assessment. `{scores:{domain: score}, date, scaleVersion}`. Domains:
ankles, calves, knees, hips, hamstrings, adductors, spine, shoulders, chest, scapula, wrists.

### `ktwHist:<date>`
Knee-to-wall history. `{l cm?, r cm?, date}`. **Written, never read.**

### `nextkg:<exercise>` — next suggested load
Lift sheet. `{kg, date}`. Read by the plan when prescribing that lift.

### `emphasis:history` (singleton)
Which areas the mobility emphasis rotated through. `{blockIndex, areas[], goalType, lastSeen:{area: blockIndex}}`.

### Day-scoped working state (migrate today's only, or drop)
| Key | Value | Writer |
|---|---|---|
| `chargeWoke:<date>` | `{v: score}` Charge at wake, frozen once trained | `computeChargeUncached` |
| `morningAsked:<date>` | `{at}` | `markMorningAsked` |
| `logdraft:<date>:<slot>` | `{rows:[{name, sets, reps, weight, fail, rir}], runMin}` (all strings) | `saveLogDraftNow` |
| `logging:<date>` | `{at}` start of the session being logged | `markLoggingStarted` |

---

## 2. Settings

Kind: **W** = via `window.storage`, **L** = `localStorage` only (no `window.storage` call; still in
backups via `storage.list('')` unless device-only). **D** = device-only (not cloud-synced).

### 2a. Chosen by the person (26)

| Key | Kind | Value | Example |
|---|---|---|---|
| `settings:trainingSetup` | W | `{availableDays:["Mon"…], sessionLength "15"–"90" (string), multiSessionOk, bodyweightAll, pullupBar? (Swift: a bar where there is no gym), bodyweightMobility, useSupersets, useDropSets, finishers?, runnerLift?, growth?, mobilitySlot? am\|pm}` | `{"availableDays":["Mon","Wed","Fri"],"sessionLength":"45","multiSessionOk":false,"bodyweightAll":false,"bodyweightMobility":false,"useSupersets":false,"useDropSets":false,"finishers":true,"runnerLift":true,"growth":false,"mobilitySlot":"pm"}` |
| `settings:goalProfile` | W | *bare string* `perform\|balanced\|longevity` | `balanced` |
| `settings:strengthStandardSex` | W | *bare string* `male\|female` | `female` |
| `settings:birthYear` | W | *bare string* year | `1990` |
| `settings:runStartingPoint` | W | `{longestKm, perWeek, date}` | `{"longestKm":8,"perWeek":2,"date":"2026-01-05"}` |
| `settings:sports` | W | `{<sport>:{on, season in\|off, gameDays[], days[]}}` sports: golf, soccer, basketball, tennis, cricket, rugby, afl, touch, volleyball, combat, cycling, swimming, climbing | `{"tennis":{"on":true,"season":"in","gameDays":["Sat"],"days":["Wed"]}}` |
| `settings:blockTypeOverride` | W | `{type, block n}`; deleted for auto | `{"type":"hypertrophy","block":4}` |
| `settings:priorityMuscles` | W | area[] (max 4) | `["shoulders","biceps"]` |
| `settings:rotationWeeks` | W | number 1–4 | `2` |
| `settings:pinnedExercises` | W | exerciseId[] | `["back_squat"]` |
| `settings:weekLoadUnit` | W | `{unit}` | `{"unit":"sets"}` |
| `settings:kneeToWall` | W | `{l, r, date}` cm | `{"l":9,"r":11,"date":"2026-02-01"}` |
| `settings:mobilityAssessment` | W | `{scores:{domain: n}, lastUpdated, scaleVersion}` | `{"scores":{"hips":2,"ankles":3},"lastUpdated":"2026-02-01","scaleVersion":2}` |
| `settings:fuelTarget` | W | `{cal?, protein?, carbs?, fat?, waterL?, adj?}` own numbers only; `{}` = automatic | `{"protein":140,"adj":-150}` |
| `settings:fuelFavs` | W | `[{n, cal, p, c, f}]` max 12 | `[{"n":"Oats","cal":420,"p":18,"c":60,"f":9}]` |
| `settings:bodyGoal` | W | `{dir: lose\|maintain\|gain, d date}` | `{"dir":"maintain","d":"2026-01-10"}` |
| `settings:bedtimeReminder` | W D | `{on:true, at}` | `{"on":true,"at":1772500000000}` |
| `practice:settings` | W | `{squat:{on, step, challenge, topSince}, hang:{…}}` | `{"squat":{"on":true,"step":2,"challenge":false,"topSince":null},"hang":{"on":false,"step":0,"challenge":false,"topSince":null}}` |
| `settings:units` | L | `{w: kg\|lb, d: km\|mi}` | `{"w":"kg","d":"km"}` |
| `settings:haptics` | L D | `off` or absent (on) | `off` |
| `settings:smartRest` | L | `off` or absent (on) | `off` |
| `settings:healthWrite` | L | `off` or absent (on) — save workouts to Health | `off` |
| `settings:workoutReminders` | L D | `1\|0` | `1` |
| `settings:appleHealthSync` | L D | `on` or absent — old Shortcut relay | `on` |
| `settings:nativeHealth` | L D | `on` or absent — HealthKit connected | `on` |
| `settings:weekRecap` | L | `off` disables the week recap. **Read, never written** (no control sets it) | — |

### 2b. Learned or bookkeeping, stored under `settings:` (20)

| Key | Kind | Value | Port |
|---|---|---|---|
| `settings:blockConfig` | W | `{length weeks, anchor monday, blockIndex, auto, lengths[], early:{blockStart: week}}` | migrate (block position depends on it) |
| `settings:runProgressionStart` | W | `{date, startLevel}` | migrate |
| `settings:returnReason` | W | `{since, reason: ill\|none, date}` | migrate |
| `settings:localDeloads` | W | `{<lift name>:{start}}` | migrate |
| `settings:earlyDeloads` | W | `{<blockStart>:{week, was, on, manual?\|auto?\|lifts?}}` | migrate |
| `settings:weightPhase` | W | `{decided:{<block n>: {due, known, why?}}}` | migrate |
| `settings:benchmarkPlanned` | W | `{date, key}` | migrate |
| `settings:exerciseSwaps` | W | `{<from, lowercased>:{from, to, count, at}}` | migrate |
| `settings:swapsShown` | W | `{"<from>→<to>": 1}` | migrate |
| `settings:hrvSource` | W D | `{source: hrvApple\|hrvGarmin\|hrvOura, since date?}` | rebuildable from entries |
| `settings:sleepNeed` | W | `{h, at, v: 2, state}` (the web: `{h, at}`, learned afresh) | rebuildable |
| `settings:bodyGoalCheck` | W | `{d, delta kcal}` last auto calorie nudge | migrate |
| `settings:lastExport` | W D | `{at ISO}` | drop |
| `settings:updateValidator` | W | `{etag, lastModified, version}` web self-update | drop |
| `settings:disclaimer` | L D | `1` once accepted | carry (or re-ask) |
| `settings:tzByDate` | L | `{date: minutes east of UTC}` last 21 days | migrate (written on each open by AppCore DayOpen; jet lag) |
| `settings:nativeHealthLastSync` | L D | ISO string | drop |
| `settings:nativeHealthAuth` | L D | auth version string | drop |
| `settings:healthWriteDenied` | L D | `1` | drop |
| `settings:healthWeightSeen` | L D | `{checked, days, latest:{date, kg}}` | drop |

---

## 3. Other

### Caches (a port can rebuild all five)
| Key | What | Rebuild from |
|---|---|---|
| `planned_session:<date>` | `{date, exercises, workoutTag}` mirror of the strength block (`syncPlannedSessionMirror`) | `weekplan` |
| `sessionSummary:<date>` | copy of the last session saved that day, for the done card | `training` |
| `planSummary:<monday>` | `{html, at ISO}` the plan-change message, **stored as HTML** | regenerate or drop |
| `scoreLog:<date>` | array (≤60) of score computations `{at, for, shown, raw, pct, gate, present, complete, mature, avail, …, load}`; kept 7 days | drop (diagnostic) |
| `health:vo2` | `{day, samples:[{date, value, source}]}` 365 days from HealthKit | HealthKit |

### One-shot flags
| Key | Value | Notes |
|---|---|---|
| `celebrated:<key>` | date string or `1` | keys: `pr:<date>:<lift>`, `week:<monday>`, `streak:<n>`, `skill:<cat>:<skill>:<level>`, `morning-green:<date>`; carry |
| `celebrate-state:goal:<label>:<target>` | *bare string* state | carry |
| `weekreview:seen:<monday>` | date string | carry |
| `plan:<date>` | `{date, planTypes:[]}` | **dead**: written on every warm-up, never read, `planTypes` is always empty |

### Backup and dev
`snapshot:<ms>` = `{at, reason:"before import", data:{key: value}}` (a whole copy before each import,
only the latest kept) — drop. `testdata:seeded` = array of keys the dev seeder wrote — drop.

### Device UI prefs (localStorage, 24)
Map to the port: `studio:mode` (`white|black`), `studio:tabcolour` (`on|off`), `studio:contours`
(`on|off`), `appearance:textScale` (`"1"`…), `appearance:highContrast` (`1|0`).
Drop or rethink: `masthead` (name), `ground` (**read, never written**), `cardStack:open` (`{date}`),
`collapsed:<section>` (`1|0`), `drills:<list>` (`{date, ids, areas, secs}` today's ticks, feeds
`warmupLog`/`postMobilityLog`), `eyes:anim` (diff of the mark's animation switches), `eyes:calm`
(`1|0`), `eyes:lastOpen` (date), `eyes:lastScore` (`{date, score}`), `eyes:paths` (map), `flow:auto`
(`on|off`), `dev` (`1|0`), `df_plates` (`home|gym`), `df_sess0` (live session timer), `mind:run`
(`{endAt, dur}` meditation timer in flight), `shell2:off` (**written, never read**), `purge:last`
(`{at, removed}`, **written, never read**), `firstLightSeen` (`1`), `installKey` (random id sent to
the relay worker).

### Sync and cloud backup (localStorage, 14) — drop
`sync:personal` (`1` flag), `sync:state`, `sync:plan:accepted`, `sync:plan:pending`, `sync:history`,
`sync:planmap`, `sync:ids`, `sync:charge`, `sync:changes:pending`, `sync:changes:history`,
`sync:cloud:session` (**access and refresh tokens**; never exported, never migrate), `bk:ts`
(`{key:[ms, deleted 0|1]}` for every synced key ever changed), `bk:meta` (`{uid, pulledAt, pushedAt, at}`),
`bk:offer` (ms).

### sessionStorage (3) — drop
`dogfood:autoUpdatedTo`, `import:result`, `bk:reloaded`.

### Legacy, removed on sight
`collapsed:warmup`, `collapsed:cooldown`, `collapsed:epoch` (one-time cleanup ~17868) and the undated
key `entry:` (`dropUndatedEntry`). A port's importer should skip them.

---

## Odd findings

1. **Written, never read:** `plan:<date>` (rewritten on every warm-up with an always-empty list),
   `ktwHist:<date>`, `shell2:off`, `purge:last`.
2. **Read, never written:** `settings:weekRecap`, `ground`. Both are dead switches.
3. **`goals:` loses `date`** when the auto mobility-skill path rewrites the record (~41961); readers
   take the date from the key, so it only shows in exports.
4. **`weekmeta:` writes overwrite rather than merge** in the auto-deload paths (`{deload, auto}`),
   dropping that week's `validatorNotes`.
5. **Settings live in two places:** 14 `settings:` keys bypass `window.storage` entirely, and 20 of
   the 46 are engine state rather than choices. `settings:goalProfile`, `strengthStandardSex`,
   `birthYear` and `celebrate-state:*` are bare strings, not JSON.
6. **`planSummary` stores HTML**, and `sessionSummary` duplicates a `training` record.
7. **`training:` key suffixes are not uniform** (timestamps from the app, `s1`/`d3`/`r…` from seeders
   and tests); the port should key sessions by a UUID and keep the old key as a legacy id.
8. **`settings:bedtimeReminder` can only be set on**; nothing writes `on:false`.
9. **`bk:ts` grows with every synced key ever touched**; it is only cleared on an account switch.
