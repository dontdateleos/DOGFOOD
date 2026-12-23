# Train audit

Every function, formula and screen behind the Train tab, reviewed on 22 Dec 2026 (app code as in 2.0 build 1300, plus
the readiness-learning change). The "Status" columns in sections 1 to 4 say how each was
found; all of it was then fixed the same day (merged from three branches), except where a line says it was left. Four reviews: the page and week, logging a
lift, the other forms and finish screens, and the training formulas (run on made-up people for 26 weeks).

"Read" = checked a second time in the code. "Reported" = found by one review and not yet checked again: check before fixing.

## 1. Loses or corrupts what you logged

| # | What happens | Where | Status |
|---|---|---|---|
| 1 | Leaving the log sheet part-way through a lift: it comes back done, with only the ticked sets. Added sets, swaps and unticked edits are lost. Ticking a warm-up drill does the same (it rebuilds the sheet). | LogSave.draftRecords, LogModel.restored, LogSheetView.toggleDrill | Read |
| 2 | An empty weight box opened and closed becomes 100 kg (the middle of the wheel), and fills the later sets. | Wheel.start, WheelPickerSheet.onDisappear | Read |
| 3 | "+2.5 kg next time?" stores at least 20 kg on any lift. | LogSheet.roundKg | Read |
| 4 | Finish also saves lifts with nothing ticked, as planned. Carried over from the web app; needs the owner's choice. | LogSave.boxes | Read |
| 5 | A session opened and finished in one go saves no duration or start time. | LogSave.saveRecords (startedAtMs read at opening) | Read |
| 6 | "As planned" can save the lift while Cardio or Mobility is showing. | TrainMore.holdArmed, Today.anySlot | Read |
| 7 | Editing a future day opens the log; Save marks it done. | TrainSheets.act, LogSheetView.save | Read |
| 8 | Closing a run form keeps only the minutes; a stretch session loses its ticks; cardio has no draft. | SessionForms.draftRecords | Read (run); reported (others) |
| 9 | A run with no distance is not logged and its minutes are dropped. | RunLog.save | Read |
| 10 | An unplanned evening run from Apple Health: Edit opens a blank form, Save adds a second run. | HealthMerge slot, Today slot | Read |
| 11 | Quick log reads "5x5 @8" as 8 kg when the weight is already known. | QuickLog | Read |
| 12 | Changing machine on a saved cardio session overwrites it. | CardioLog.pick | Read |
| 13 | A set at 0 kg is dropped from the weights, so the rest shift up one set. | LogSave.numbers | Read |
| 14 | Jumps and throws are asked for in kg; the result is not read back. | LogSave resultUnit, loggedRows | Read |
| 15 | A skill row logs one set whatever was planned, so skill time is counted short. | StretchLog row, save | Read |
| 16 | A level test's Held it / Not yet is not saved unless the row is ticked too. | StretchLog.save | Read |
| 17 | Swapping a lift drops its ticked sets, no Undo. A session left overnight is dropped after 3 days, unsaid. | LogModel.swapLift, DayOpen | Reported |
| 18 | Several common note formats are read wrongly by Quick log without a warning ("100/5", "80kg 8 reps 3 sets", "90s rest", "8+8+7", assisted "-20kg"). | QuickLog | Reported |

## 2. The weight you are given

| # | What happens | Status |
|---|---|---|
| 19 | The log sheet fills in last time's weight, not the one Train suggests (`Lift.target` is set and never read). An earned rise is not offered; after 200 days off Train says 65 and the sheet says 100. | Read |
| 20 | Breaks are measured per lift, from 10 days, off a weight that may already be cut: a squat done every 10 days went 100 to 35 in 10 sessions. Strength mostly holds for about 3 weeks. | Read |
| 21 | The quick return after a break never runs: `wasReintroSet` is always saved false (the web app saved the real value). | Read |
| 22 | "As planned" saves the weight moved by Charge, which becomes next time's base, so it drifts down. | Read |
| 23 | Accepting "-10% weight", "-1 set" or "-2 reps" changes nothing, yet says you accepted it. | Read |
| 24 | Light weights lock: if the next jump is over 20% it asks for more reps, and no number of reps is enough. | Read |
| 25 | 1.25 kg jumps can't be loaded on most bars; in lb small dumbbells round back to the same weight. | Reported |
| 26 | "Lots left in the tank, add weight" needs 4 in reserve; the buttons stop at 3+. "Too heavy" ignores reps in reserve. | Read |

## 3. Scores and signals

| # | What happens | Status |
|---|---|---|
| 27 | Hard cardio logged in the app is left out of several-day fatigue, and hides the watch's copy (made-up case: readiness 82 instead of 12). | Read |
| 28 | A goal lift's trend looks at weight only, so adding reps reads as flat and can bring a deload. | Read |
| 29 | Stall check pairs the heaviest weight with the most reps, even from different sets: one drop set can fake a decline. | Read |
| 30 | The lift score jumps when reps in reserve are tapped one day and not another (50 to 99 for the same set), and mixes heavy and volume days. | Read (cause); reported (numbers) |
| 31 | Runs with heart rate are scored with all run types mixed: a tempo looks superb, hills look terrible. | Read |
| 32 | New best: 60x15 can beat 80x3, untouched planned sets count, bodyweight is ignored, a heaviest-ever single can be missed. | Read |
| 33 | The run cut only looks at the week, so one far longer run gets no cut; after a zero week it never cuts. | Read |
| 34 | Cardio week: watch minutes never count double when hard; one logged session hides all the watch's that day. | Read |
| 35 | The rest timer rests longer than the planned time allows (a 59 min day is 68 min by the app's own timer). | Reported |

## 4. Says the wrong thing or does nothing

| # | What happens | Status |
|---|---|---|
| 36 | After leaving Train on Strength or Cardio, swipes between tabs that start mid-screen are ignored on the other tabs. | Read |
| 37 | Every toast shown over the log sheet is hidden, "Could not save" included. | Read |
| 38 | A run's Warm-up and Cooldown rows open the plain run form. | Read |
| 39 | Easy week row's Undo does nothing and says "Back to as planned". | Read |
| 40 | Week in review: 0 of 3 says "Some of it done"; on Sunday, today's session counts as missed. | Read |
| 41 | "Every planned session done" goes by day, so one of two sessions sets it off; week counts treat cardio three ways. | Read |
| 42 | Pace can read "5:60 a km"; a Deadlift goal shows beside Romanian Deadlift. | Read |
| 43 | The kind picked (Cardio, Mobility) stays picked the next day. | Read |
| 44 | Session done can show another session than the one just saved. | Reported |
| 45 | Added warm-up sets are counted in the lift's aim and result line; bodyweight lifts read "0 kg"; plate line wrong for dumbbells. | Reported |
| 46 | No rest alert on a locked phone unless notifications are already on. | Reported |
| 47 | Skill lifts have no sets to log the first time; holds have no seconds. | Reported |
| 48 | Many tap targets under 44 pt (Undo, set number, pin, chips); VoiceOver gaps. | Reported |

## 5. Fine

The basic weight-up rule (all sets at the top, then a small jump) settled at sensible loads over 26 made-up weeks and did
not run away. Also fine: the easy-week halving, session order, warm-up choice, rest clock, watch matching,
Quick log's ordinary formats, cool-down choice, confetti, calorie figures for cardio, the 150 to 300 minute aim.

## 6. Cut or join

- Code only tests call: Load.compute, displayedSets, detectCompletionPattern, getRemainingWeekDemand, isLocalDeloadFor,
  WeekReview.build and its helpers, TrainMore.cards/autoApply, TodayCard.action/right, unused PlanTiles tiles.
- The second copy of the lift screen used only at very large text.
- On the page: Week in review twice, the count four times, three ways to open the log (button, floating button, strip).
- Taps for 5 lifts and 16 sets: about 31 to 39 now, about 20 once the weight is right first time and small steps move on
  by themselves.

## 7. Screens

From the 22 December pictures (iPhone 14, before the fixes). Twelve of these screens were only caught in one
theme: the Mac was slow and the picture was taken early. `loghero`, `loglong`, `logmenu`, `rest` and `launch`
were caught in neither, so they are still to be looked at. The picture job now waits for the app to draw.

| # | Seen | Status |
|---|---|---|
| V1 | The clock is black over white words on every tab and some pages in White | Fixed, to check on a Mac |
| V2 | New best: the confetti is cut off in a straight line under the title | Fixed: it fades behind the figures, to check on a Mac |
| V3 | Confetti is orange, pink and lime, not Train's magenta and mint; it falls over the title | Fixed: Train's own colours, to check on a Mac |
| V4 | Scrolled down, "Train" sits right on the bottom edge of its bar | Fixed |
| V5 | Workout card: the line under the figure runs off to the right, not centred under it | Fixed |
| V6 | Today: an empty row and a second line above the tab bar | Fixed, to check on a Mac |
| V7 | Run form: the running clock (30:00) sits next to the typed time (27:30), and the future run shows 0:00 twice | Fixed: the clock hides once a time is typed, to check on a Mac |
| V8 | Forms: the title sits closer to the back button than on Progress and Plan pages | Fixed, to check on a Mac |
| V9 | Contour lines pass over the solid buttons | Built (`LineHoles.swift`) |
| V10 | Day options, the rows under Today and Week in review still have icons; a bolt is used for two things | Built: no icons |
| V11 | The share card's corner is Plan's lime, not mint | Left as it is (owner) |
| V12 | Session done says new best three times (title, row, trend) | Built: said once |
| V13 | Skill sheet: "Easy" is as big as the skill's name | Built: smaller |

## 8. Built after the audit (22 Dec, from mock-ups I and J)

Not seen on an iPhone yet. Rules in `native/Engine/Sources/AppCore/WhyLine.swift` and `LockLog.swift`; tests `WhyWeightTests`, `LockLogTests`.

**Why this weight.** A line under each planned lift on Train and in the log sheet's lift card. `Progression.suggest` returns the
reason with the weight (`Suggestion.why`, one case for each way it answers); `Today.suggestion` adds its own for a today-only
change, an injury, the coach's weight and a test; `WhyLine.swift` only words it, in kg or lb, under about 45 characters. A
weight changed on the sheet reads "Your own weight today." A saved session shows no line.

**Welcome back.** Train's top when the last lifting session was 21 days or more ago (`Progression.reintroBreakDays`) and a
lift is planned today and not yet saved. Figure: days since that session. Percentage: today's weights as the break rule gives
them, over the weights from before, averaged over today's lifts, to the nearest 5. Time back: the smallest n with
share x (1 + `comebackHalfStep`)^n at 1 or more, times the middle gap between those lifts' last sessions (2 to 14 days, 7 when
unknown). Start lighter opens the session as the rule has it. As planned writes `settings:breakOverride` {date, since, days}:
on that date only the rule holds each lift at its weight from before the break (`Context.asBeforeBreak`); a lift then done
lighter than before is still saved as a comeback set, so the quick way back runs next time.

**Log the set from the Lock Screen.** The session's Live Activity shows the set to do next ("Set 3 of 4", the lift,
"Next: 85 kg x 5"), the rest over a thin line, and two buttons: Log and +30 s (`Shared/SessionIntents.swift`, both targets;
LiveActivityIntents, so the app does the work, `App/LockSession.swift`). A press names its set (day, slot, lift, set) and goes
through `LogSheet.tick`, the same function the sheet's own tick now calls; the draft is written as the sheet writes it and
the Lock Screen is drawn from the draft read back. A press for a set already in logs nothing; a second press within half a
second is the same press. After the last set: "Last set done. Open to finish." The Dynamic Island's expanded view has the same.
Not carried from the app's tick: the new-best moment and a rest length picked in the sheet when the app had been closed.
The picture job cannot show a Live Activity, so there is no screen name for it.

Screens: `trainwhy`, `welcomeback`, `logwhy`.
