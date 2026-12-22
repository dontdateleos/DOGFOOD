# Progress tab audit (22 December 2026)

Every formula, button and page on Progress. Tests: `ProgressTabTests`.

## Wrong figures

- A run from Apple Health that you deleted came back at the next check. It stays gone (`settings:removedHealthRuns`); Undo brings it back.
- "vs last week" compared the last seven readings with the seven before, however old. It goes by the calendar now, and so does the 28-day average.
- Strength score: a woman was scored against a man's figures, and adding a lift could make the change negative. It uses the sex in Settings, and the change reads only the lifts done in both periods.
- A best had two rules, one on Session done and one here. One rule: heavier than ever, an estimated max over 1% up, or more bodyweight reps.
- Sets saved as planned with nothing typed could reach a goal. They cannot.
- An estimated max was the best of three sessions, which could be months old. It is the best of four weeks.
- Sleep debt was worked out in a second way here. It is Charge's.
- A muscle trained once ever counted as trained. It has to be in the last eight weeks.
- Two verdicts on your weight could disagree. Your own goal leads; without one, the block does.
- A weigh-in copied an old body fat reading onto today.
- A lift twice in one session counted as two sessions. Stretching with no clock counted as no time.

## Buttons and pages

- Strength, Running and skill rows open their pages. VO2 max has none and no longer pretends.
- Lifts has Show all. Its rows are a full 44 pt.
- A weigh-in outside 30 to 300 kg is refused, one a tenth off your last is asked twice, and saving has Undo.
- A session with no tag says Session. Bodyweight says no "0 kg". Different weights a set are all shown. Jumps show what they measured, holds say seconds.
- A lift page with no estimated max says why.
- The day chart shows three months. The switch says Day, not Today.
- PRs are called New bests everywhere.
- Weight and resting heart rate bars start just under the lowest, so a change shows.
- Each Performance change says what it is against.
- VoiceOver reads the charts in a sentence, and the twelve weeks' counts.

## Faster

- Charge's page reuses the readings already made (about a second down to under 20 ms). A workout's page and the weigh-in lines are kept, not built on every redraw.
