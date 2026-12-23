# Every button outside the tabs, checked (2026-12-22)

Settings, the account, the first run, the sheets and the log. Read in code; the fixes have tests where a
model changed.

## Put right
- Moment screens and links work after the start-up animation is skipped or Reduce Motion is on.
- A link clears whatever covers the tabs; an open workout stays.
- Log set tapped twice in half a second logs one set. Save and the forms ignore a second tap.
- Undo on a removed set finds its lift by name, so removing another lift first does not misplace it.
- Another day's log has no warm-up, cool-down or running clock.
- Saving your height is no longer a weigh-in, and the scale's weight still comes in that day.
- Tapping a logged meal scrolls to the form; Cancel leaves it.
- Settings: errors are said, slow buttons take one tap, "Account created" is not in red, Clear sample
  data asks first, signing out drops the coach's cards.
- Coach: Undo on a turned-down and an accepted change.
- Week in review closes with a swipe from the edge. How-to scrolls at large text.
- Bigger tap areas, spoken labels on the bare fields, one tick of the haptics instead of two.
- The barcode camera no longer holds a thread while iOS asks.

## Removed (nothing on screen)
Old settings icon, old insight line, a second password-reset call, an unused wheel, the widget's old
battery drawing and palette, the sheets' second toast.

## The first screen (22 December 2026)
- The first run opens on its own screen, cream on ink: the name, Weights in KG or LB, Get started, and
  "I have an account or a backup".
- Weights in starts on pounds where the phone's region measures the American way, kilos elsewhere. It is
  saved with the first week as Settings' own units record, not before, so the phone still counts as
  empty for sample data, a restore and an account's backup.
- I have an account or a backup offers Sign in (Settings' Account page) and Restore a backup file
  (Settings' Restore). When the data lands the first run is over: Settings closes and Train shows.
- Back on the first question returns to this screen.

Screens: `onboarding` (the first screen), `firsthave`, `firstgoal`. Tests: `ProgressGroupTests`.
