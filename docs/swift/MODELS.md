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

## Not tested yet
Sleep need (rebuilt and simulated 2026-12), calories (a formula from body and training: it does not
learn from your weight), estimated max and race times, illness, week-ahead Charge, the size of drains.
