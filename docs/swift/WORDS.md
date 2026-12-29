# Words

One word for one thing. Use the word on the left; never the ones on the right. Shorter is better.
Applies to everything a person reads: screens, sheets, toasts, the widget, notifications, Settings.
Code identifiers and storage keys keep their old names (`workoutTag`, `deload`, `Readiness`).

| Thing | Say | Not |
|---|---|---|
| Planned or logged training | session ("1 of 3 sessions this week", "Session reminders") | workout, training (as a noun for one) |
| What Apple Health records | workout, only where it comes from or goes to Apple Health ("Send my workouts to Apple Health") | |
| The 0–100 morning score | Charge ("Charge low", "Charge is down") | readiness, recovery score, recovery, battery |
| Something that hurts, as a record | injury ("1 injury", "Injuries") | pain, issue |
| Logging one (the action) | Log an injury (row, sheet title and the log sheet's button) | Log a niggle, Hurt something, Something else hurts |
| Hours a night you need | sleep need ("Your sleep need") | sleep target, sleep goal |
| Hours owed | sleep debt | sleep deficit |
| A run of training weeks | block ("Week 3 of 5", "a new block") | phase, cycle, mesocycle |
| The lighter week in a block | easy week ("Easy week in 2 weeks", "Week 5 · easy week") | deload, lighter week, recovery week |
| The skill check before a new level | level test | readiness test |
| A few days away from the gym | No gym ("No gym until Monday", "Back at the gym") | travel mode, home mode |
| Sessions from another app | Bring your history ("214 sessions brought in") | import, migrate |

## Numbers

| Thing | Format | Not |
|---|---|---|
| A set done | `100 kg × 5` (weight, then reps) | `5 × 100 kg`, `5x100`, `100kg x 5` |
| A prescription | `3 × 5` (sets × reps), `2 × 30 s`, `/side` after | `3x5`, `3×5`, `30s` |
| Weight | `120 kg` (space) | `120kg` |
| Duration | `7 h 45`, `8 h`, `45 min`, `~14 h` | `7h 45m`, `7:45` (that is a clock), `7.75 hrs` |
| Clock time | `22:40` (24-hour) | `10:40 pm` |
| Bedtime | `Bed by 22:40 for 7 h 45` | Lights out by, In bed by |
| Counting progress | `1 of 3`, with a middle dot after a phrase: `Fills in after a week · 2 of 7` | `(2 so far)`, `2/7` in sentences |
| Separators | ` · ` (middle dot, spaces) between facts | ` - `, ` | ` |

Chart bars may use `7:15` for hours where a bar is too narrow; nowhere else.

## Case

Sentence case for titles, buttons, rows and names: "Deep squat L3", "Full body", "Set a goal",
"Log an injury". Capitals stay for proper names (Apple Health, Charge, Uptempo, Romanian deadlift) and
for section kickers drawn in capitals by the view (`TRAINING · THIS WEEK`). Exercise names from the
library are title case in storage; `Words.sentence` puts them in sentence case where a row shows them.

## Empty states

Every blank spot says when it fills in and what to do, and counts real progress where there is
something to count. Lead with "Fills in …" (or "Charge starts after …"), then the count, then the
action:

- "Charge starts after 3 mornings with sleep from Apple Health. 1 of 3 so far: check back Wednesday."
- "From Apple Health each morning. Connect, or check in." (with a Connect button)
- "Needs a watch or ring worn to bed"
- "Fills in after a week · 2 of 7"
- "Fills in as you log." / "Fills in as you log sessions."

No bare "–", "—", "No data" or empty value where a sentence fits. A one-line row's sub stays under
about 45 characters. The wording lives in AppCore (`EmptyStates.swift`, `EmptyText`) so tests check it.

## Old lines in storage

Lines the old app wrote and kept (an auto-adjust note such as "Readiness low") are shown through
`Words.stored`, which swaps the old words for these. The Engine's own strings are matched against the
answer files in `spec/` and keep the old app's wording until those are regenerated.
