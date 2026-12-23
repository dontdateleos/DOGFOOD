# Plan tab audit (22 December 2026)

Every formula, button and page on Plan, what was wrong and what it does now. Tests: `PlanTabTests`.

## The week

| Was | Now |
| --- | --- |
| Ticking an easy week changed only the label; open sessions kept full sets | Open lifts drop to half their sets, and get them back when it is unticked (`EasyWeek`) |
| Saving the same goals, or a skill rung, planned everything again | Only a change that alters the plan's shape does (`GoalSave.shape`) |
| A replan wiped sessions you moved, swapped or placed, and a coach's | They stay, and count towards the week (`PlanKeep`) |
| Six days of push, pull, legs lost its sixth | Kept |
| Rebalance moved mobility and matches, and a day under way | Only open lifts and runs move |
| After a race the runs jumped straight back | They build back, no more than a quarter a week |
| One run a week grew without a ceiling | Capped, with a cutback week |
| Generate on a full week did nothing | It asks whether to plan the days ahead again |
| Clear removed today's logged day and a coach's sessions | From today on, a coach's stay |

## Goals

- A strength goal can name its lift and target weight; before, neither could be seen or changed.
- Changing the type of a goal clears the old type's target.
- A race time that is not a time is refused beside the field. Dates start today.
- Next targets are about 2.5 % and 5 % on, not a flat 5 and 10 kg.
- A race estimate reads the best run of eight weeks, and says when it has only easy runs to go on.
- Messages show over the Goals page (it covered them), and a replan has Undo.
- A new running starting point plans the days ahead again.
- Back leaves without a half-given running answer. Goals opened from Program goes back to Program.

## Program and Block

- Undo on Generate, replan and taking a day off away. An old Undo goes once something else changes.
- The split and mobility choices are kept with the records, not only on the phone.
- This week's list marks what is done and days off.
- A block week shows mobility, cardio and matches.

## Taken out

- The old Weight sheet (Weight opens Progress' page), an unused insight line, muscle gaps nobody saw.
