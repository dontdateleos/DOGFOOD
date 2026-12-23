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

## Added after the audit (22 December 2026)

Tests: `ProgressGroupTests`. Models: `ProgressPages.swift` (AppCore), screens: `ProgressPages.swift` (App).

- **Muscles.** Tap a muscle and it opens in place: the lifts that counted in the 7 days, most sets first,
  each opening that lift's page. The rows are the same credit the total is made of (a whole set for the
  main muscle, half for the second), so they add up to it.
- **Weight.** The figure is your average this week: the mean of the weigh-ins in the seven days ending
  today (`WeightTrend`, the one definition; the cut signal's rolling average and Plan's Weight trend tile
  read it too). With none this week it is the average as it stood at your last weigh-in, and says so.
  "Down 0.3 a week" is the four-week slope the weigh-in form already used (`WeightGuidance.perWeek`).
  1M, 3M, 1Y or All (30, 91, 365 days, everything; 3M to begin with, remembered on the phone). Each
  weigh-in is a dot, the line is the seven-day average on that day. Tap or drag along the chart for a
  day's date and weight; VoiceOver reads the chart in a sentence and steps through the weigh-ins.
  Under it the range's weigh-ins, newest first: tap one for Remove, with Undo. A removed weigh-in keeps
  the day's height and body fat and is marked, so Apple Health's reading for that day is not taken again.
- **Running.** The Running row (Trends, and Cardio's page) opens a page. Easy and long runs of the last
  eight weeks, 1 km or more, with a time. With four or more that have a heart rate, each pace is brought
  to the middle heart rate of those runs (pace x heart rate / reference), a straight line is fitted, and
  the figure is the line at your last run: "Same heart rate, 14 s quicker in 7 weeks". With fewer it is
  the plain average easy pace and says so; under three runs it waits. Race estimates for 5 km, 10 km and
  the half are Plan's own (`PlanBoard.raceNow`: the best Riegel estimate of the last eight weeks), and say
  when they only had easy runs.

Screens: `musclesopen`, `metricweight`, `weightchart`, `weighttap`, `running`.
