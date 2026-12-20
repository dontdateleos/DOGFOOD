# Screen and motion parity: the Studio web app against the Swift app

Every tab, page, sheet, button, row, toggle, gesture and state in index.html's Studio look, and where
the Swift app is with it. Status: **built**, **part** (there, with a named difference), **missing**
(not built, not cut), **cut** (CUTS.md item). Motion detail is in MOTION.md; this list names each
motion once. Screens are compared in `docs/swift/screens/compare/` (web left, native right).

Counts are at the end (`python3` one-liner there recounts them).

## Everywhere

| Item | Status | Note |
|---|---|---|
| Five tabs, nav bar, dot glide, nav pop | built | |
| Band per tab, tone change, band sweep | built | the status bar's strip fades to the new colour over 240 ms as the band sweeps |
| White and Studio Black themes | built | |
| Contour lines: draw-in, breath, Charge amplitude, seed per tab, redraw tick | built | the lines follow a tab's scroll at half speed, a flick pushing them up to 60 pt (iOS 18 and later; iOS 17 keeps them still) |
| Launch curtain and launch-in (wash, rows, nav, lines) | built | the curtain is the Swift app's own ("uptempo", see Deliberate differences); the launch-in is the web's |
| Rows rise on tab change and first show | built | |
| Swipe between tabs, its ticks | built | the next tab peeks in beside the dragged page and the lines drift at 0.22; the band blends between the two tabs' colours with the finger, and no sweep or rise follows a landed swipe |
| Toasts rising from the tap point, Undo toasts | built | |
| Press feedback (rows .97, pills .95, nav .92), tap haptic on a completed press | built | |
| Sheets: scrim, spring in, quick out, title rise | built | |
| Confetti rain and celebrateOnce rules | built | skill:<category>:<skill>:<level> on Advance |
| Pull to sync | built | system refresh control |
| Mood marks on caps (stblink, stbob, stpop, stsleep) | cut | dead in Studio: its CSS retires the eyes on every cap (CUTS, Dead code) |
| Bar tap label (tooltip with tick) | part | Build's hero bars and Fuel / Recover week bars; Train's hero bars are the Train worker's |
| Deep links today / session / review / recover | built | review opens Week in review |
| Account backup | built | stays behind the PMBackupOn gate |
| Old header, mark, piñata, banner setting | cut | CUTS 1, 2, 3 |
| Update banner and check for update | cut | CUTS 4 |
| Web install bits, own text size and calm mode | cut | CUTS 16, 17 |

## Train

| Item | Status | Note |
|---|---|---|
| Today / Week segment | built | |
| Session hero: label, title, minutes count-up, tick line, caption, Start | built | |
| Session-type pills (switch today's type) | built | a run or stretch session opens its own form in the log sheet |
| Planned lifts with weights; a lift opens How to | built | |
| How to sheet with the moving figure | built | |
| Bedtime note (from 19:00 before a hard day) with Remind me at hh:mm | built | with the "tomorrow's weights go up x%" line (chargeAdjustFor); CUTS 14 lists the reminder as cut, built on request |
| Injury recommendation card and the card stack | built | the whole queue in the web's order: the injury check, Take today down / Room to push / Hold (with the tissue gate), devices disagree, the effort-setting line, return from a break (Yes, I was ill / No), deload (signal and due), Modify around, run flags, longest-run jump, intensity share, the spacing cards, the hard-session readiness card, variation rotation, retest, week and block review (Done); the rules the web applies itself (spacing, readiness, run load, Charge, deload) with their note and Undo. Completion pattern and remaining demand are Hold cards, which the web filters out before showing, so neither shows in either app. Checked against the web's queue and writes on ten sample variants (StackTests) |
| "−1 rep" note on a lift | built | the row under the session; a tap puts it back as planned (the Studio row has no link) |
| Warm-up and Cooldown rows on the plan | built | |
| Change today's plan sheet (Trim, Move, Swap, Edit, Skip, Add second session, Not training this day) | part | Edit opens the day's session in the log sheet, today or another day (the sheet then saves to that day; its warm-up and cooldown stay today's, as the web's); Add asks Lifted / Ran / Stretched in place, schedules it and opens it. Undo puts the blocks back and works each day's planned_session out again, as restoreWeekUndo. The recovery-time reason for Trim is not ported |
| Resume button and "Swipe down to resume logging" | built | the strip on the left, on the floating button's line (.log-strip-word, .log-fab 44 high) |
| Sticky Train bar | built | |
| Hold to log | built | |
| First run: onboarding panel, band at full strength, colophon | built | |
| Week: sets figure, insight, 14-day bars | built | |
| Week: the count opens Week in review | built | |
| Week: day strip with glyphs, ticks and scores | built | |
| Week: day options sheet (tap a day) | built | the same sheet as Change today's plan |
| Week: Weekly focus opens Build | built | opens the Block page |
| Week: board hold and drag | built | hold a day on the strip and drag it onto another (system drag and drop) |
| Week in review page (verdict strip, figures, bests, next week, Done / Plan next week, Share) | built | Share sends the contour card as a PNG; opens itself Sunday (after the day's planned sessions or 5 pm), Monday or Tuesday, once a week |
| Training load chart | cut | CUTS 8 |
| Recommendation history | cut | CUTS 9 |
| Old Sunday review panel | cut | CUTS 10 |

## Log sheet and rest

| Item | Status | Note |
|---|---|---|
| Log sheet on the sheet spring, stages Warm-up / Lifts / Cooldown | built | |
| Set rows: weight, reps, tick, Log set morph, ticks draw, sticks | built | |
| Add set, Same as set 1, swipe a set to delete with Undo | built | |
| ⋯ menu: How to | built | |
| Felt easy: Yes sets next time's weight | built | |
| Lift summary, bars, auto bar | built | |
| Drill rows pop and strike | built | the Studio log sheet hides the strike line (index.html css: `#logSheet .s2-phase .drill .drill-strike{ display:none }`) |
| Rest overlay, ring ticks fade | built | |
| Log timer dot | built | |
| Finish workout → Session done | built | |
| Add warm-up sets | built | |
| Superset, Swap lift, Edit tags, Add a lift, Remove lift | built | after a set of one half the sheet scrolls to the other and the log bar logs it; Swap has Pin; Add a lift takes a typed name too |
| Mark warm-up done | built | |
| Set type menu (W / D / F) | built | a done set's inline edit strip is the boxes |
| Flow bar | built | the hold card (Start, Now, Pause, Skip, Done; auto rest of 5 s) and the bottom bar |
| Run and stretch session forms (Ran / Stretched) | part | the same records as the web; distance, time, sets and holds on the web's wheels (same ranges and steps); the half-typed form kept as a draft; a readiness test row has Held it / Not yet, saved as passed. A stretch save closes the sheet and shows Session done, where the web stays open |
| Hurt something: Log an injury, then Update your plan? | built | the sheet goes down with the session kept, Log an injury comes up (where, when, how bad on a wheel, kind, movement, how easily it flares); Add injury writes injury:<id> as addInjury; the plan from today on is checked (injuryPlanChanges) and the swaps offered, Update writing each day's block and its planned_session. Checked against the web's record, sheet text and writes (InjuryLogTests) |

## Session done

| Item | Status | Note |
|---|---|---|
| Page slide, title hop, count-ups, rows rise, best row shake, banner candy, success buzz | built | |
| Contour swell behind the page | built | |
| Share and Done | built | Share sends the contour card as a PNG |

## Fuel

| Item | Status | Note |
|---|---|---|
| Hero, chips, targets, rows, more | built | |
| Log a meal sheet, Add water sheet | built | |
| Fuel target celebration | built | |

## Recover

| Item | Status | Note |
|---|---|---|
| Charge hero, gauge, See why sheet | built | |
| Morning check-in, tags, drinks, unwell, streak card | built | |
| Sleep, Lights out by, night plan rows | built | |
| Streak and Mind sub-tabs, meditation timer, its bell | built | |
| HRV | cut | CUTS 6 |
| Old watch and ring number boxes | cut | CUTS 7 |

## Build

| Item | Status | Note |
|---|---|---|
| Figure, insight, empty state, rows (Block, Program, Goals, Body) | built | |
| Block page | built | a week chip opens the week's days and scores |
| Plan the week: setup, Generate, the week as planned | built | |
| More: Weeks select, Unavailable dates row and list | built | placeholder dd/mm/yyyy |
| More: Rebalance week, Top up, Clear everything, Undo | built | CUTS 24 kept |
| Goals list and editor (type, running fields, power, how much it matters, remove, save) | built | Save sets first targets, timelines and plans the days ahead again (saveGoalsFromForm); the week undo offered after that is not ported |
| Goal editor: running start panel | built | |
| Goal reached celebration | built | |
| Body: skills, injuries, tests; Body guide | built | |
| Skill level advance and its celebration | built | Body › Strength / Mobility boards and the skill sheet, with Advance |
| Skill sheet: ticks, Working on, Save skill goals & assessment; blur behind | built | the draft also follows an Advance (the web's keeps the old level until reopened) |
| Mobility assessment / Retest | built | lanes, None of these yet, knee-to-wall, hold to confirm a jump; the knee-to-wall fields show the saved values (the web's show empty) |
| Strength forecast | built | |
| Block week: kettlebell on the Lift line | built | |
| Weight row and weight sheet | built | |
| Exercise library: swap a planned lift (swapPlannedLift) | built | a row under the library's search opens the next 14 days' planned lifts, then the library; the week's block and planned_session follow |
| Old plan clean-up on load (purgeStalePlans) | built | runs once a few seconds after launch; ladder labels, power in a hypertrophy block, lower riders on upper days |
| Plan check | cut | CUTS 12 |
| Export calendar | cut | CUTS 13 |
| "Why this week" note | cut | CUTS 11 |

## Track

| Item | Status | Note |
|---|---|---|
| Hero, metric rows, sparks that draw | built | |
| Metric detail page (Daily / Weekly trend, chart draw) | built | |
| History: bars, workouts, PRs, recent | built | |
| History: All workouts page (See all) | built | |
| History: a workout's page, Edit (the log sheet on the session) and Delete | built | |
| History: PRs set feed | built | |
| History: Lifts and Blocks pages, a lift's page | built | |
| Muscles | built | |
| Show idle collapsible | built | |

## Settings

| Item | Status | Note |
|---|---|---|
| Main menu, rows with subtitles at the web's sizes | built | |
| Display › Appearance: theme, contour lines, haptics switch | built | |
| Units, notifications, how hard to push | built | |
| Connect devices: Apple Health, connected state, details collapsible | built | |
| Body metrics | built | |
| Account & backup, file backup, personal sync | built | CUTS 21, 22 kept |
| About: score readouts (why it moved, what it is made of) | built | CUTS 23 kept |
| Legal | built | Terms and Privacy policy open in place; long paragraphs fold behind Read more |
| Report a problem, copy diagnostics | built | |
| Version | built | |
| Dev mode | cut | CUTS 3 |
| Health Shortcut relay | cut | CUTS 5 |
| Paste-in import and export boxes | cut | CUTS 15 |
| Subscriptions clause | cut | CUTS 18 |
| In-app changelog | cut | CUTS 19 |
| Old save formats | cut | CUTS 20 |

## Deliberate differences (not counted as gaps)

- "Top up priority muscles": the native label is right; the web's is stale.
- Week in review's Share outline is ink in Black (the web draws it #111 on black, nearly invisible).
- Unavailable dates use a date picker under a dd/mm/yyyy field.
- Charge's Daily / Weekly chip shows "↑ 1.3": the web writes the same text and its active chip's CSS paints it ink on ink.
- The Mobility assessment's knee-to-wall fields show the saved values; the web's open empty though its draft holds them.
- The skill sheet's draft follows an Advance; the web's keeps the old level until the sheet reopens.
- The launch curtain: both redraw the contour lines on the same quickening beats (LaunchMotion; the web's
  copy is checked by UptempoMarkTests), then the lockup leaves up and to the right. The Swift app adds a
  haptic tick per line, opens the ink along a 15° lean behind a volt edge, and pulses the lines while the
  app is slow to draw (MOTION.md row 39); the web fades its ink.
- Session done's share card puts a space between a lift and its figure ("Back Squat 125.5 kg est. max"); the web's textContent runs them together.

## Records written from Train and the log sheet (round three check)

Every place in index.html that writes from Train or the log sheet, against the native app. Each is
checked by a test against what the web wrote on the sample (made-up data), unless the note says not.

| Write | Status | Note |
|---|---|---|
| planned_session:<date> after every change to a day's blocks (syncPlannedSessionMirror) | built | day options (move, clear, not training, swap for best, skip, trim, lift first, top up), placing a session, the log sheet's Save and the run and stretch forms, the auto-adjust rules and their Undo, the deload rebuild, the injury swaps, and Undo of a day change. Build's callers too: rebalance, clear everything, goal rebuild, accepting a coach plan (personal sync), swapping a planned lift from the Exercise library, and purgeStalePlans once on load. Personal sync's revert (restoreSnap) is not ported, so it has no mirror to keep |
| autoAdjust:<date> and the blocks it changes (autoApplyAdvice, its Undo) | built | |
| settings:returnReason (return from a break) | built | |
| weekmeta, blockConfig and the early-deload key on an accepted or automatic deload | built | the rebuilt weeks match the web's, the "trimmed …" note included (the fixture's note was stale; refreshed from the web) |
| rec:<date> and todayAdjustment on Accept / Dismiss | built | |
| injury:<id> and the swapped blocks (Hurt something) | built | |
| A readiness test's passed (Held it / Not yet) | built | |
| Hold Start: today's session logged as it stands (logTodayAsPlanned) | built | was saving every set ticked; now Save on the untouched sheet, as the web |
| drills:warmup areas and seconds rewritten when the warm-up is drawn | part | the web rewrites them as it renders; native writes them when a drill is ticked |

## Counts

Built 104, part 4, missing 0, cut 18 (rows; some cut rows cover several CUTS items).

Recount: `python3 -c "import re;t=open('docs/swift/PARITY.md').read();print({k:len(re.findall(r'^\|[^|]+\| '+k+r' \|',t,re.M)) for k in ['built','part','missing','cut']})"`
