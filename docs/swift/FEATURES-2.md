# Features, round two

## Sections: Fuel and Recover can be switched off

Settings › Sections has two switches, Fuel and Recover. Train, Plan and Progress have none. Off is one
stored word (`settings:sectionFuel`, `settings:sectionRecover` = `off`; absent or anything else is on),
read only through `Sections` (AppCore `Sections.swift`). Nothing is deleted and Apple Health is read as
before, so a section switched back on picks up where it left off. Sample data never carries the switches
and Clear leaves them.

**Tabs.** `AppModel.tabs` is the list that is on. The tab bar, the swipe and the warm-up walk it, so three
or four names spread across the same margins. A link to a tab that is off opens Train (`switchTab`), and
if the open tab is switched off Train opens.

**Recover off: no Charge anywhere.**

| Where | Gate |
|---|---|
| The morning score | `Readings.init`: the result is "not available", as for someone with no nights yet. Charge, the prescription and Charge cards, the weights' Charge adjustment, the day options' note, the bedtime note, the contour swell and Session done's "Charge going in" all read that and say nothing. |
| The plan | `Planner.recoveryOff` (set in `PlanBridge.planner`): no downgrade of a hard run on resting heart rate and sleep, the early deload reads lifts going backwards only, and training tolerance is not flagged. |
| Train's cards | `TrainMore.stack` reads nothing of the morning's entry and does not wait for a check-in, so the injury check, the reviews and the running cards still come. |
| Notifications | `LowChargeMorning.isOn` and `ReminderTimes.bedtimeOn` are false; switching off cancels what was waiting. Settings › Notifications hides both rows. |
| Moments | `Moment.due`: no Sleep screen in the morning. |
| Progress | `TrackScreen.init`: Charge, resting heart rate, sleep and sleep debt have no readings, so their rows and the Recovery heading go and the figure opens on weight. |
| Widget | `WidgetSnapshot.build` sends `off`, today's session and the link; the widget draws the session under the mark, or the mark alone. |

**Fuel off.** `Moment.due`: no Fuel screen at night. `Pillars.drains`: Charge reads nothing from food or
water (low fuel, low water, underfuelled). Recover's "Drink first" keeps its words without the Add water
button. The stored goal and targets are left alone, and Plan › Body's weight page still reads them.

Tests: `SectionsTests` (on is the same as never set at every gate; off is the quiet result).
Screens: `sections`, `sectionsoff`, `trainnorecover`, `tracknorecover`, `settingsnorecover`, `notifnorecover`.

# Features, second round

## Plan group

Six additions to Plan. The rules live in the Engine (`native/Engine/Sources/AppCore/` and
`Engine/Plan/`), the tests in `PlanGroupTests`, the views in `native/App/PlanExtras.swift` and
`BuildView.swift`. Everything that departs from the web app sits behind `!webRules`, so the web
answer files still pass.

### A length for each day (off until switched on)

- Program, under Session length: one row, "Different length each day". Off, nothing differs from
  before, and no new key is written.
- On: one row per training day with 30, 60 and 90, each starting at the single length.
- Stored on `settings:trainingSetup` as `perDayLength` (true or false) and `dayLengths`
  (`{"Mon":"30", ...}`).
- The planner reads the day's length through `Planner.lengthOn(date, base)` wherever it sized a
  session by the one length: lift picks and budget, the small-muscle top up, mobility, the run
  session's repeats and the validator. Week-wide shape (how many sessions, the run week) uses the
  rounded mean of the chosen days (`weekLength`).
- Train, Rest and the warm-up read the same day's length through `DayLength`.

### A locked day

- Program, This week: press and hold a day (or the Lock action with VoiceOver) to lock or unlock
  it. A locked day carries a small filled "Locked" tag.
- Stored as `details.locked` on each `weekplan:` block of the day, beside `yours`.
- Kept by a replan, by Rebalance (`spreadWeek` does not move it) and by Clear.
- Only an open day with a planned session locks. A day gone by, done or empty says why not.

### A replan is read before it is taken

- `ReplanPreview(day:records:writes:)` reads the writes a replan would make against the records
  as they are, and writes nothing. A day counts as changed when its sessions, lifts, sets or run
  repeats differ; notes alone do not count.
- The page: "N days change. Nothing is saved yet.", each day of this week from today with Was and
  Will be (unchanged days dimmer), what is kept (locked, moved, the coach's, logged), then
  "Use this week" and "Keep what I have". Changed days after this week are listed below.
- Shown for Generate on a full week, a goal save that reshapes the plan, a new running starting
  point, and the after-race save. Goals themselves are saved at once; only the plan waits.
- A replan that would change no day is not offered. Undo after applying stays.

### Race countdown

- A running goal with a distance and a date today or later: the Overview's top is the race
  (`RaceCountdown`). Label the race ("Half marathon", "10 km"), figure the days to go, line the
  date and the existing race estimate.
- "To the race": run kilometres for each week from this one to race week, at most eight
  (`PROGRAM_WEEKS_MAX`). A planned week is the sum of its planned runs; a week not planned yet is
  what Generate would place, found by running the planner on a copy of the records. No second
  formula. Easy weeks are lighter; labels Now, W2..., Race.
- The block stays reachable as a tile under the chart. Without a dated race nothing changes.

### After the race

- From the day after the race until answered, or seven days: the top says "Done", with the time
  (filled in from a run logged that day within a tenth of the distance) and Strong, Fine, Hard, Hurt.
- "Save and plan" writes `raceResult {date, km, minutes, felt, savedOn}` on the goal and adds the
  target to `reached`, as a reached target is kept. The race date stays on the goal so the easy
  weeks follow from it.
- The return is the planner's `RUN_RECOVERY_AFTER_RACE`. Hard or Hurt repeat its last week once
  (`raceRecoveryWeeks`). Then each week is at most a quarter over the one before until the usual
  build takes over.
- Hurt opens Log an injury after saving. "Did not race" stops the question and plans nothing.

### Next week's safe long run

- The goal's page, when running is on the plan: this week's long run, "Next week, up to", the
  longest run of each of the last eight weeks and a dashed bar for next week's most.
- The figure is the planner's own ceiling (`Planner.longRunCeiling`, the code `shapeRunWeek`
  uses): the longest run of the last 30 days (or the starting point's longest), times 1.10 for
  each week, never past what the race needs (5 km: 10, 10 km: 16, half: 21, longer: 32) or the
  longest time on feet at the long-run pace, to the half kilometre. The caption names whichever
  held.
- When the longest run was this week, next week is one tenth on, not two.

### Pictures

`-PMScreen` names, on made-up records (`PlanDemo`): `replanpreview`, `lockedday`, `daylengths`,
`racecountdown`, `afterrace`, `longrun`.

## How to: words per lift

Every lift in the library (254) has its own How-to words, keyed by exercise id, in
`native/Engine/Sources/AppCore/HowToWords*.swift` (one file per group: legs and jumps, hinges, pushes, pulls,
core and carries, arms and shoulders, lower leg, feet, hips, neck and running). 249 entries are written for
the lift itself; five ids are the same lift under a second id and share an entry (`HowToWords.alias`).

- An entry holds: three cues (set-up, first half, return), the most common fault (name, fix, cause, the joint
  to ring), up to three set-up notes tied to a joint and one set-up line, three "held" lines for the start,
  middle and end of the move, the breath for each phase with one line, and a look-for per view. A front
  look-for exists only for squats, hinges, lunges and the standing presses.
- `HowTo(name:content:)` takes the lift whose library name matches exactly, else the usual name guess. A
  library lift with no entry, or a name the library does not know, falls back to its movement family
  (`HowToWords.families`), then to the words any lift takes. `wordsId` says which entry was used.
- "Down" in `HowTo.Phase` is the first half of the figure's loop, whichever way the lift goes, so each entry
  also carries `phaseLabels` ("Set up", then Down/Up, Up/Down, Out/Back, Pull/Return or Hold/Finish) and
  `ends` for the two ends of the track.
- `HowTo.phase(k:returning:)`: set-up while k is under 0.1, then the first half going out and the return
  coming back. `HowTo.heldIndex(k:)`: 0 under 0.25, 1 under 0.75, else 2.
- Breathing: brace and hold only on the heavy strength and power lifts. Holds, carries and control drills
  breathe steadily and never hold.
- These words are native only. The web app's nine family tips are the fallback table, reworded to the new
  shape.
- Tests: `HowToWordsTests` (every id has words, the shape and length limits, no shared cue sets, front only
  where it teaches, no breath holding on holds).

## Figures: fault forms and front views (How to)

`native/Engine/Sources/AppCore/Figures/FigureForms.swift`. The app's own; the web draws one view of one form, and
that drawing (side, right) is untouched and still pinned by hash.

- `Figures.Joint`, `Figures.View` (side, front), `Figures.Form` (right, fault).
- `tables.svg(id, k, sm:, lite:, uid:, view:, form:)`: with `.side` and `.right` it returns the old call's drawing.
- Fault: the right pose's joints are placed first, then re-posed by family (`tables.family(of:)`, by what the
  drawing shows): squat, chest drops and heels lift; hinge, back rounds; press, bar drifts forward with the back
  arched (bench: bar over the neck, elbow flared); pull, the trunk heaves up (a hang swings its legs); lunge, knee
  past the toes with the heel up; isolation, lean back and the elbow swings; core, hips sag; carry, slumped
  forward; power, stiff knees. It is drawn in the right form's box and eased until it fits it.
  `tables.faultJoint(id, view:)` is the joint to ring; `Figures.faultJoint(family:view:)` the family's usual one.
- Front view (`tables.hasFront(id)`): squats, deadlifts and hinges, lunges, standing presses. Every joint is at
  the height the side figure has it at the same k. Its fault: knees caving in; a press leaning with the bar tilted.
- `point`, `box`, `guides` give places in the drawing's own viewBox units for rings, callouts and dashed lines.
- `Figures.loop(at:speed:)` and `Figures.time(forK:returning:)`: the loop's clock, for a screen that follows it.
- Pictures: `docs/swift/screens/sec/figures-fault.png`, `figures-front.png`, `figures-front-all.png`, made by
  `tools/figure-sheets.mjs` from `FigureFormsTests.testDumpForSheets`.
