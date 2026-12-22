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
