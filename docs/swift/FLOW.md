# Flow: how a mobility session is put together

A mobility session should run as one piece: start once, and the app carries you from move to move with as
little getting up and down as it can. This is the system for that. The data and a working reference are in
`tools/flow/` (`node tools/flow/flow.mjs focus lower 20`, `node tools/flow/flow-test.mjs`). In the app since 2026-12-26 as the flow player (morning and night); the rest of "To build" below is still open.

## What the research says (and how sure it is)

| Rule the system follows | How sure | From |
| --- | --- | --- |
| Count time per area per week: 5 to 10 minutes, nothing gained past 10; about 4 minutes in one session | Strong | Ingram 2025, Thomas 2018 |
| Total time matters, not the length of one hold; 30 to 60 s is plenty | Strong | Bandy 1994/97, Konrad 2024 |
| Comfortable tension, never pain: pain adds nothing | Strong | Behm 2023, Ingram 2025 |
| Before lifting: holds under 30 s, mostly moving. A long hold costs a little strength | Strong | Kay & Blazevich 2012, Behm 2016/21 |
| Still holds and press-and-release build range best; moving stretches are for warming up | Strong | Konrad 2024, Delphi 2025 |
| Strength at the end of range and slow lowering count toward range too | Strong | Afonso 2021, Alizadeh 2023 |
| Which side or area goes first makes no difference, so order is free to serve the flow | Moderate | Behm 2021 |
| First hour after waking: no deep rounding of the lower back | Weak to moderate | Adams 1987, Snook 1998 |
| Slow breathing, about six a minute, calms; it is not shown to add range | Strong for calm | Laborde 2022 |
| Changing the exercises costs nothing and helps people keep going; keep the shape of the session the same | Moderate | Sylvester 2016, Baz-Valle 2019 |
| Never claim less soreness, faster recovery, better posture or fewer injuries | Strong | Herbert 2011, Afonso 2021, Delphi 2025 |
| CARs and press-and-lift work (Kinstretch) have no trials of their own: call them control, not proven range | Strong (no trials) | none found |

Everything about **order** beyond "moving before still" is teaching craft, from yoga (Krishnamacharya, Mark
Stephens, Iyengar, yin) and the movement schools (Ido Portal, Animal Flow, Kinstretch, GMB, Original Strength,
MovNat). They agree on more than they differ: one position at a time, change position through a natural link,
gentle before deep, moving before still, both sides always, a neutral move after a deep one, end quiet.

The research was read from search summaries, not full papers (the session could not open them). The numbers
above match across sources; check a figure against the paper before it goes anywhere public.

## The pieces

- **Move** (`moves.txt`, 232: 102 the app had, 130 new). Each has the position it is done in (twelve: standing,
  wall, hanging, squat, lunge, kneeling, all fours, down dog, face down, sitting, on the back, on the side),
  the areas it works with a share each, its dose, its method (passive hold, press and release, moving, active,
  loaded, control, rest), a shape family, sides, what it needs, and flags (weight on hands, knee pressure,
  deep rounding, deep arch, twist, quiet, needs a neutral move after, can be the deepest hold).
- **Chain** (`chains.txt`, 69). A run of three to five moves that hand over without getting up, taken from the
  schools: runner's chain, lizard chain, 90/90 press and lift, Portal's squat routine, beast flow, sphinx
  series. A one-sided chain runs whole on one side, then the other.
- **Position map.** How far apart two positions are: 0 the same, 1 one natural step (all fours to down dog),
  2 workable, 3 awkward (standing straight to lying down). The get-ready before a move is 3, 5, 8 or 12 s by
  that number, and 4 s to switch sides.

## How a session is built

Input: the date, minutes, purpose, focus (lower, upper, full, or areas with weights), the planner's rung per
area (access, control, load), what the person has (wall, band, bar), what to avoid, and the last sessions.

1. **Purpose** sets the shape. Wake (floor to standing, moving, holds under 25 s, no deep rounding), primer
   (before lifting: moving, ends on your feet), cool-down (standing to floor), wind-down (floor only, quiet
   moves, long holds), focus and recovery (the full arc), reset (five minutes, never leaves your feet).
2. **Style**, turned so the same focus never gets the same one twice running: flow (linked chains, short
   holds), long holds (few moves, calm), control (stretch, press, lift), movement (squats, crawls, get-ups).
3. **Each area is owed seconds** by its weight. Small areas (wrists, neck) are owed less and mostly paid in passing.
4. **The anchor**: one deep hold for the lead area, the same one for the whole four-week block, so progress shows.
5. **Chains first**, picked by how well they pay what is owed for the time they take, times how well the method
   suits the style and the rung, times freshness. Single moves only fill what is left. A chain never runs two
   sessions in a row; a move from the last session is worth a third.
6. **Order.** Phases in turn (arrive, open, main, close, rest). Inside one, by the arc's stations (for
   standing-to-floor: kneeling and squat, then all fours, then the floor: face down, side, sitting, back),
   then moving before still, then the smallest change of position. The anchor goes last in its station.
7. **Repairs.** Wrist prep before the first block that loads the hands; a shake-out after about three minutes
   on the hands; a neutral move after a long hip hold or a run of backbends.
8. **Fit the clock.** Holds stretch or shrink inside each move's range (reps too) until the session is within
   a few seconds of the time asked.
9. **Check and choose.** Sixteen candidates from the same seed; any that breaks a rule is thrown away (length,
   sides equal, feet to floor more than the arc allows, hands, ends in the wrong place); the best score wins.

The same input always gives the same session, so a session is stable all day and "another one" is a counted
re-roll. `flow-test.mjs` builds 1,026 sessions (seven purposes, three focuses, three kits, several lengths)
and checks every rule, then runs twelve sessions in a row per focus: no style twice running, the anchor
constant, and under a third of the main part shared with the session before.

## What it gives

Measured on the test set: a session lands within about 8 s of the time asked; a change of position on about
one step in four, nearly all of them one natural step; feet to floor once in a standing-to-floor session and
never in a floor one. Twelve lower-body sessions use 59 different moves.

## To build in the app

Built (2026-12-26): the composer in Swift (`AppCore/Flow/Flow.swift`), checked against `spec/flow-answers.json`
(`node tools/flow-dump.mjs` writes it and `spec/flow.json`, the library the app bundles); the player
(`App/FlowPlayerView.swift`, facts in `AppCore/Flow/FlowPlayer.swift`) with a morning session (wake) and a night
session (wind-down), full body, a wall as the only kit; figures for every move. Opened from Flow on today's
mobility card and from Train's add row. A focus on its start page (2026-12-27): full body, upper back, upper body, hips and legs. It logs itself as a mobility session. Not built yet: the planner choosing
areas and rungs for it, the other five purposes, coach plans, spoken cues, running with the
screen locked.

- **Engine.** Port the composer to Swift (`AppCore`), with answer files made by `flow.mjs` as the other
  engines have. The planner keeps deciding areas, rungs and minutes; the composer chooses the moves and order.
  New moves join the planner's lists by rung.
- **Player.** One Start. Full-screen move with its figure, the clock, and what is next. A sound and a buzz at
  each change, "switch sides", the next move named in the last seconds. Pause, Skip, Done early. Logs itself.
- **Figures** for the 130 new moves.
- **Coach plans.** A coach's session keeps its order; the app only adds get-ready times from the positions it
  can tell. A coach could also ask for "a 20-minute lower-body flow" and let the app compose it.
- **Words.** Style names (Flow, Long holds, Control, Movement) are a proposal: check WORDS.md first.

## Not decided

- Spoken cues or sounds only. A voice names the next move without a look at the phone; it has to keep working
  with the screen locked.
- Whether mobility skills (splits, bridge, deep squat) run inside a flow or stay as they are.
- Whether "another one" is offered, and where.
