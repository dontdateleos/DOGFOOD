# The models, tested on made-up people (2026-12-22)

Hundreds of simulated people, 60 to 300 days each: mornings (sleep, resting heart rate, steps, wake
time), three lifts and two runs a week, and a hidden "true state" that moves their sessions by 0 to
2% a step. Because the truth is known, each model can be marked. Four kinds of person: led by sleep,
by sleep and resting heart rate, by recent form, by everything including fatigue.

What this cannot say: how large the effects are in real people. The simulated sizes are assumptions.

## The morning score's learning: replaced
- The old rule (ported from the web app) lowered every input it had data for unless that input alone
  lined up strongly with your sessions, so inputs with little data gained. In every case where state
  moved sessions at 60 and 120 days, the score followed the truth less well than with no learning.
- Now `Readiness.fitWeights`: all inputs fitted at once, starting from the usual weights and moving as
  far as the evidence carries them.
- How well the score follows the true state (correlation, 40 people a row, sessions moved 1.5% a step):

| Person | Days | Old | No learning | New |
|---|---|---|---|---|
| Sleep | 60 | 0.49 | 0.51 | 0.69 |
| Sleep | 300 | 0.41 | 0.40 | 0.82 |
| Sleep and heart rate | 60 | 0.39 | 0.42 | 0.56 |
| Sleep and heart rate | 300 | 0.30 | 0.34 | 0.64 |
| Form | 60 | 0.34 | 0.37 | 0.41 |
| Form | 300 | 0.18 | 0.22 | 0.37 |
| Everything | 60 | 0.42 | 0.44 | 0.53 |
| Everything | 300 | 0.31 | 0.37 | 0.55 |

- Where sessions follow nothing there is nothing to learn; the new rule still beats the old there,
  and is close to not learning at all (a little better at 60 days in three of four, a little worse for sleep).

## How far Charge moves your weights: kept, steadier
- It was already honest: for people whose sessions ignore the score it settled near zero.
- It was judged on the same sessions it learned from, and switched on or off at a line. Now each
  session is judged by weights learned from the others, and the size starts at 1% per ten points and
  moves with the evidence (`Readiness.calibrate`). Under 0.1% it leaves the weights alone.
- The cost: at 60 days, someone whose sessions truly ignore the score is moved about 0.8% at Charge
  25 (was 0.6%). By 300 days it is 0.2%.

## How much a session drains you: learning removed
- It was meant to learn from days with two sessions. For people whose sessions cost half, the usual or
  twice as much, it gave the same answer (1.06, 1.06, 1.05 and, with larger effects, 1.22, 1.26, 1.20).
- Two sessions a day are too few and too noisy to tell. Every session now costs the usual figure for its size.

## Training formulas: put right (2026-12-22)
Every rule below was run before and after on the same made-up lifters (20 per row, 26 weeks, seven
lifts, reps in reserve tapped 60% of the time). `FormulaFixTests` holds the cases.

- **Breaks.** Counted from your last lifting of any kind; cuts start at 21 days off (was 10, per lift).
  One lift left alone while you train: 5% after 4 weeks, 10% after 3 months.
- **Way back.** Up 20% a session when the top reps came with 3+ left, 10% when only one is known, never past
  the old weight.
- **Jumps.** Whole 5 lb steps in lb, 5 kg with home plates. A jump over 20% waits for the reps that support
  it (30 at most). A tapped 3 means 3 or more. Reserve counts before a weight is called too heavy.

| End weight after 26 weeks, true gain 5% | Start | Old | New |
|---|---|---|---|
| Deadlift, every 14 days | 127.5 | 35 | 117 |
| Romanian deadlift, every 10 days | 90 | 12.5 | 85 |
| Squat, twice a week | 102.5 | 99 | 99 |
| Bench, twice a week | 60 | 57 | 58 |
| Squat, 13 weeks off in the middle | 102.5 | 78 | 94 |
| Bench, 13 weeks off in the middle | 60 | 45 | 55 |

  The first weights are set a little heavy, so most lifts settle a few percent under their start. Nothing ran away: no set
  went over 95% of that day's true max.
- After 30 days off, squat 100 is back in 2 sessions (3 with nothing tapped); the old rule was not back after 14.
  After 90 days it opens at 75 and is at 90 by the second session; after 180, 65 then 92.5 by the third.
  The last few kilos follow real strength.
- **Session scores** compare a lift with the same rep range (1-6, 7 and up), a run with its own kind, and count
  reserve only when it is usually logged. Same strength, so 50 is right:

| Case | Old | New |
|---|---|---|
| Heavy and volume days, always tapped | 80 and 18 | 47 and 50 |
| Same set, 3 tapped today only | 99 | 50 |
| Same set, forgot to tap | 1 | 50 |
| Ordinary hill run | 1 | 38 |
| Truly stronger, 105 for 100 | 96 | 96 |

- **Fatigue** counts cardio logged by hand, never twice with the watch. Two weeks of hard rides: Charge 62 to 38
  by either route (by hand it stayed 62).
- **Stalls and goals** use your best estimated max from real weight and rep pairs; a drop set no longer reads as
  a best, and more reps count as progress.
- **New best** is the heaviest yet, the best estimated max (10 reps or fewer) or the most reps at bodyweight.
  Planned sets nobody touched don't count.
- **Rest** has one table (`RestTable`): heavy main 3 min, compound 2, isolation 75 s, shorter at 30 minutes.
  By the timer's old rests, days planned at 30 minutes took about 33 to 37 (worst 48), strength days at 60 took about 63
  (worst 72), at 90 about 85 (worst 96). With one table nothing planned goes over its length, for about 0.3 of a lift less at 60.
- **Run cut** also looks at your longest run of 30 days (10% past it, with four runs or more), a week off no
  longer switches it off, and a test is never cut.
- **Cardio minutes**: hard watch sessions count double by heart rate, runs only the watch saw count, mostly
  walked runs count once.

## Not tested yet
Sleep need (rebuilt and simulated 2026-12), calories (a formula from body and training: it does not
learn from your weight), estimated max and race times, illness, week-ahead Charge, the size of drains.
