# Workout generation audit (2026-12-21)

What was run: the planner (`Plan.Planner.generateMultiWeekProgram`) for 6 session lengths (20, 30,
45, 60, 75, 90 min) × 2 goals (strength, hypertrophy) × 4 made-up histories (new lifter, full-body
habit, upper/lower habit, push/pull/legs habit): two weeks each, 324 days, 288 lifting sessions.
Reproduce: `AUDIT_DUMP=/path/out.jsonl swift test --filter SessionAuditDumpTests`.
Sets per muscle count the primary area as 1 and the secondary as 0.5. Not covered: running goals,
rest times, warm-ups, real histories.

## What is already good
- Time: 0 of 270 normal sessions run over their length; median use is 91–100 % of it.
- The main lift is always first. Lifts per session scale 2 → 3 → 4–5 → 5 → 6–7 → 8–9; sets 6 → 27.
- No session has more than 10 direct sets for one muscle.
- Hypertrophy reps (8–12 compounds, 12–20 isolations) and strength reps for the new and
  upper/lower histories (1–5, 3–6) fit the evidence.

## Findings, worst first
1. **A 3-day hypertrophy week becomes push · pull · push, then pull · legs.** With a full-body or
   push/pull/legs history the planner keeps a push/pull/legs rotation even at 3–4 days, so week 1
   has no leg day at all (quads 0, glutes 0) and each muscle is trained about once in 5–7 days.
   Better: full body at ≤3 days, upper/lower at 4, push/pull/legs only at 5–6.
2. **Strength goal, hypertrophy reps.** For the full-body and push/pull/legs histories every day
   of a strength-goal week is planned as "Hypertrophy (8–12)": Back Squat 5×8–12, Bench 5×8–12
   (48 of 202 strength-goal main lifts). Heavy loads are what build 1RM; keep the main lift at
   ≤6 reps at least once a week in every phase.
3. **The same pull and press every day.** Barbell Row is in 94 % of full-body days and 100 % of
   upper days; a vertical pull (pulldown, chin-up) in 6 % of full-body days; an overhead press in
   6 %. Alternate row / pulldown and bench / overhead press across the week.
4. **Short sessions can skip the legs.** At 20–30 min a hypertrophy week for the full-body history
   is chest 6–16 sets, triceps 8–9, quads 0. Short sessions should be compounds only, rotating
   squat, hinge, push, pull, so every big muscle gets ≥4 sets a week.
5. **Leg day doubles up.** Leg Press, Hack Squat, RDL, Sliding Leg Curl, Seated Leg Curl: three
   hamstring lifts, no glute or calf work. Upper/lower strength weeks reach 22–30 quad sets against
   12 hamstring sets; returns flatten well before 30.
6. **Small muscles get nothing at ≤60 min.** Calves, abs, side and rear delts are 0 sets in most
   weeks at 60 min and under. Fine as a priority call at 20–45; at 60+ each should reach ≥4.
7. **Deload days are five lifts of one set.** (2×, 1×, 1×, 1×, 1×, in supersets.) Cleaner: keep the
   main lifts at 2–3 sets at the same weight and drop the accessories. It also lands in week 1.

## The evidence used
- Volume: more weekly sets, more growth, with diminishing returns; strength flattens sooner
  (Schoenfeld 2017; Pelland et al. preprint).
- Frequency: little effect on growth when weekly sets are equal; some for strength. Here the sets
  are not equal: a skipped muscle gets none (Schoenfeld 2016; Grgic 2019; Pelland).
- Short on time: ≥4 sets per muscle a week, bilateral multi-joint lifts, 6–15 RM, supersets
  (Iversen 2021).
- Load: heavy loads for maximal strength, any load near failure for size (Schoenfeld 2017).
- Minimum dose for strength: one hard set of 6–12, 2–3 times a week still gains, modestly
  (Androulakis-Korakakis 2019).
- Rest: a small benefit above 60 s, nothing clear above 90 s for size (Singer 2024).
- Deloads: about a week of reduced volume (Bell 2023, Delphi consensus).

## Fixes (2026-12-21)

Same 300 sessions, before → after:

| Finding | Before | After |
|---|---|---|
| 1. Weeks on push/pull/legs with 3–4 days | 66 days | 0 (whole body or upper/lower) |
| 4. Weeks with no quad sets | 6 of 96 | 0 |
| 2. Strength goal: days planned heavy | 66 of 150 | 90 of 150, at least one every week |
| 2. Strength goal: main lifts at 8+ reps | 48 of 202 | 24 of 198 |
| 3. Whole-body days with Barbell Row | 118 of 126 | 72 of 192 |
| 3. Whole-body days with a pull-up or pulldown | 14 of 126 | 61 of 192 |
| 3. Whole-body days with an overhead press | 19 of 126 | 89 of 192 |
| 5. Days with three lifts for one muscle | 5 | 0 |
| 6. Weeks (45 min+) with no glute work | 8 of 64 | 1 of 64 |
| 6. Weeks (45 min+) with no calf work | 24 of 64 | 18 of 64 |
| 7. One-set lifts on deload days | 49 | 1 |

Still open: finding 6 for calves, abs and rear delts at 60 minutes and under. They are now
picked, then trimmed to fit the time: a 60-minute day holds about five lifts. Pairing accessories
at 60 minutes (as the app already does at 45 and under) would make room.

The old app's rules stay behind `Planner.webRules`, for the tests that compare with `spec/`.

## Warm-up and cool-down (2026-12-21)

General warm-up 2 min at 30 and under, 4 min above; cool-down 3 min counted above 30, outside the
session length at 30 and under. Lifts a day: 3.2 → 4.0 at 30 min, 4.9 → 5.3 at 60, 7.9 → 8.2 at
90; no session over its length. Weeks (45 min+) with no rear-delt work: 33 → 25 of 64.

## Second pass (2026-12-21)

After an outside critique of a six-day push/pull/legs week. The four made-up histories, before → after:

| | Before | After |
|---|---|---|
| Push : pull sets at 30 min | 170 : 134 | 162 : 158 |
| Push : pull sets at 60 min | 199 : 173 | 186 : 194 |
| Lifts a day at 60 min | 5.3 | 5.6 |
| Weeks with no calf work at 60 min | 6 of 16 | 3 of 16 |
| Whole-body days back to back | 4 pairs | 2 (part weeks with four days for three lifts) |
| Sessions over their length | 0 | 0 |

A made-up six-day lifter (new in the dump): days with three lifts for one muscle 13 → 0.
Short blocks: two 3-week blocks now end on a deload in week 6.

Open: abs at 3 × 60 min (12 of 16 weeks without), and in the six-day week some pull days hold one
back lift and end near 42 minutes because the week's back volume is already met; the old rules
gave the same days.
