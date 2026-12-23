# Fuel audit

22 December 2026. Every rule and formula behind the Fuel tab, read against the code. Not on TestFlight.
Screens are still to be looked at (section 5).

## 1. The target corrects itself (new, owner agreed)

`FuelLearn.swift`. A formula gives the average burn for a body of a given size. Over the last six weeks,
calories eaten less what the scale says was stored or lost (7,700 kcal a kg) gives the real one. The gap
moves the target.

- Needs 14 days logged in full and 6 weigh-ins over at least 14 days.
- Moves on Mondays, at most 100 a week, never more than 500 from the formula.
- A noisy scale or few days counts for less: the formula is trusted until the evidence outweighs it.
- Your own calorie number, if set, is left alone.

Tested on made-up people (`FuelLearnTests`, 12 runs each, 20 weeks; weeks 13 to 20 measured). The figure is
how far their weight change was from what the goal asked for, in kg a week.

| Person | Formula only | Corrected |
|---|---|---|
| Maintain, formula right | 0.02 | 0.05 |
| Maintain, burns 350 more | 0.32 | 0.06 |
| Maintain, burns 350 less | 0.31 | 0.07 |
| Lose, burns 350 less | 0.25 | 0.06 |
| Lose, forgets 15% of food | 0.32 | 0.11 |
| Gain, burns 350 more | 0.35 | 0.07 |
| Lose, logs 6 days in 10, weighs twice a week | 0.25 | 0.08 |

The cost: where the formula was already right, scale noise makes it slightly worse (0.02 to 0.05). These
people follow the target closely; real ones will do worse than this.

## 2. Found and fixed

1. No way to choose lose, hold or gain, or set your own numbers; "Your targets" did nothing. New sheet
   (`TargetsSheet`): goal in one tap, own calories, protein and water, empty means automatic.
2. Workouts a watch recorded outside the app added water but no food. Four fifths of the watch's calories
   now count (watches read high).
3. One logged cardio session dropped every watch workout that day. Now only the one it matches (overlapping,
   or about as long).
4. Session calories stopped at 1,200 a day, so a long run's last kilometres added nothing. Now 2,500.
5. The safe floor ignored training. The day's training now goes on top of it.
6. The floor per kg of lean mass was 30 for everyone. That is the usual line for women; for men it is now 25,
   the line the app's own weekly check already used. Where body fat is unknown it is estimated from height,
   weight, age and sex. The fixed minimum under it has not changed.
7. The week's average counted today half eaten, and compared logged days with all seven targets.
8. A planned rest counted as a training day, and a session missed on a past day still asked for food.
9. "Same as yesterday" and meals put on another day were stamped with the present time, which taught "usual
   now" the wrong hours. Each keeps its own time of day.
10. The energy check read half-logged days as under-eating, which could lower Charge. Days under half their
    need are left out.
11. With no weight known everyone got the same target and was not told. A row now asks for it.
12. Water: the larger of Health and the app counted, so +250 ml could change nothing. They add up. If another
    app sends the same glass to Health as well, it counts twice.
13. The evening Fuel screen never came up when food came only from Health.
14. The small chips were 42 pt to touch; now 50.

## 3. Checked and fine

Resting burn (Mifflin x 1.4), protein per kg, carbs by day type, water per kg with sweat and heat, the day's
pace curve, Health food matched to meals within 90 minutes, the 25% limit on a deficit.

## 4. Left for the owner

- Protein is set by total body weight, which runs high for heavier people.
- The macro ring is blue, lime and orange, none of them Fuel's colours.
- Score rows do not explain themselves when tapped (the web app's did).

Added at the owner's word (22 December), all on the phone with no network:
1. Type a meal in a line (`FoodLine.swift`): "2 eggs, toast, 250 g chicken". About 110 foods at average
   values, your own past meals first. A word it does not know makes that item unknown; it never guesses.
2. What fits (`WhatFits`): from 2 pm, one or two of your usual meals (or a plain food) that finish the day,
   as a row on Fuel and as chips in Log a meal. Never past the calories left by more than 5%.
3. Losing weight, a long run or a 900 calorie day gets half its deficit back; that week's days without
   training share it, at most 150 each. The safe floor still wins, so a week can lose slightly less.
4. Tap a day in Week to see, change or add its meals (or water).

5. Scan a barcode in Log a meal (`FoodCode.swift`, `BarcodeScan.swift`): the number is looked up in Open
   Food Facts and nothing else is sent. It shows a name, calories and protein, and the amount. Values that
   cannot be true are left out, since anyone can edit that database. The privacy policy (app and page) says so.

Visual:
1. Macro ring in Fuel's orange and green.
2. (Protein and Carbs already fill a line once a meal says its grams.)
3. Two hairlines sit close together under Carbs; one is enough.

## 5. Screens

Looked at on 22 December in both themes: fuel, fuelplus, fueltargets, mealday. One fault: a logged meal with a
long line sat cramped in its row; the row now grows with it.
