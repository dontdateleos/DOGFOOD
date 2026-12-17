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
| Band per tab, tone change, band sweep | part | sweep's 240 ms ::before fade skipped |
| White and Studio Black themes | built | |
| Contour lines: draw-in, breath, Charge amplitude, seed per tab, redraw tick | part | no scroll parallax |
| Launch curtain (lockup, slabs split, letters) and launch-in (wash, rows, nav, lines) | built | launch ground is light in Black |
| Rows rise on tab change and first show | built | |
| Swipe between tabs, its ticks | part | no peek of the next tab while dragging |
| Toasts rising from the tap point, Undo toasts | built | |
| Press feedback (rows .97, pills .95, nav .92), tap haptic on a completed press | built | |
| Sheets: scrim, spring in, quick out, title rise | built | |
| Confetti rain and celebrateOnce rules | part | skill-level rule missing (no native skill advance) |
| Pull to sync | built | system refresh control |
| Mood marks on caps (stblink, stbob, stpop, stsleep) | missing | |
| Bar tap label (tooltip with tick) | missing | |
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
| Session-type pills (show the type) | part | tapping a pill does not switch today's type |
| Planned lifts with weights; a lift opens How to | built | |
| How to sheet with the moving figure | built | |
| Bedtime note (from 19:00 before a hard day) with Remind me at hh:mm | part | no "tomorrow's weights go up x%" line (chargeAdjustFor not ported); CUTS 14 lists the reminder as cut, built on request |
| Injury recommendation card and the card stack | missing | |
| "−1 rep" note on a lift | missing | |
| Warm-up and Cooldown rows on the plan | missing | |
| Change today's plan sheet (Trim, Move, Swap, Edit, Skip, Add second session, Not training this day) | missing | |
| Resume button and "Swipe down to resume logging" | missing | |
| Sticky Train bar | missing | |
| Hold to log | missing | |
| First run: onboarding panel, band at full strength, colophon | built | |
| Week: sets figure, insight, 14-day bars | built | |
| Week: the count opens Week in review | built | |
| Week: day strip with glyphs, ticks and scores | built | |
| Week: day options sheet (tap a day) | missing | |
| Week: Weekly focus opens Build | built | opens the Block page |
| Week: board hold and drag | missing | |
| Week in review page (verdict strip, figures, bests, next week, Done / Plan next week, Share) | part | Share sends text, not the contour share card; does not open itself on Sunday (the reminder links to it) |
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
| Drill rows pop and strike | part | strike line width not animated |
| Rest overlay, ring ticks fade | built | |
| Log timer dot | built | |
| Finish workout → Session done | built | |
| Add warm-up sets | missing | needs the warm set flag and rampUpSets |
| Superset, Swap lift, Edit tags, Add a lift, Remove lift | missing | |
| Mark warm-up done | missing | |
| Set type menu (W / D / F) | missing | |
| Flow bar | missing | |

## Session done

| Item | Status | Note |
|---|---|---|
| Page slide, title hop, count-ups, rows rise, best row shake, banner candy, success buzz | built | |
| Contour swell behind the page | built | |
| Share and Done | part | Share sends text, not the share card |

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
| Block page | part | "Open the week" missing |
| Plan the week: setup, Generate, the week as planned | built | |
| More: Weeks select, Unavailable dates row and list | built | placeholder dd/mm/yyyy |
| More: Rebalance week, Top up, Clear everything, Undo | built | CUTS 24 kept |
| Goals list and editor (type, running fields, power, how much it matters, remove, save) | built | |
| Goal editor: running start panel | missing | |
| Goal reached celebration | built | |
| Body: skills, injuries, tests; Body guide | built | |
| Skill level advance and its celebration | missing | |
| Weight row and weight sheet | missing | |
| Plan check | cut | CUTS 12 |
| Export calendar | cut | CUTS 13 |
| "Why this week" note | cut | CUTS 11 |

## Track

| Item | Status | Note |
|---|---|---|
| Hero, metric rows, sparks that draw | built | |
| Metric detail page (Daily / Weekly trend, chart draw) | missing | |
| History: bars, workouts, PRs, recent | part | rows do not open their pages (below) |
| History: All workouts page (See all) | part | its rows do not open a workout yet |
| History: a workout's page, its edit form and Delete | missing | |
| History: PRs set feed | part | its rows do not open the lift yet |
| History: Lifts and Blocks pages, a lift's page | missing | |
| Muscles | built | |
| Show idle collapsible | built | |

## Settings

| Item | Status | Note |
|---|---|---|
| Main menu, rows with subtitles at the web's sizes | built | |
| Display › Appearance: theme, contour lines, haptics switch | built | |
| Units, notifications, how hard to push | built | |
| Connect devices: Apple Health, connected state, details collapsible | built | |
| Body metrics | part | Strength standard select missing |
| Account & backup, file backup, personal sync | built | CUTS 21, 22 kept |
| About: score readouts (why it moved, what it is made of) | built | CUTS 23 kept |
| Legal | part | "Privacy policy" and "Read more" links missing |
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

## Counts

Built 55, part 15, missing 22, cut 17 (rows; some cut rows cover several CUTS items).

Recount: `python3 -c "import re;t=open('docs/swift/PARITY.md').read();print({k:len(re.findall(r'^\|[^|]+\| '+k+r' \|',t,re.M)) for k in ['built','part','missing','cut']})"`
