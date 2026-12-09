# Suggestions (not built yet)

Ideas that came out of the Studio look work. Each one is independent.

## Logging
- **Food search**: type "chicken breast", pick a result with calories and macros filled in. Needs an online food database.
- **Barcode scan**: scan packaged food. Needs camera permission and a barcode database.
- **One-tap water**: a +250 ml button on the Fuel hero, and an iOS Shortcut or Siri phrase to log water.
- **Undo after logging**: an Undo button on the "Meal added" toast.

## Settings and widget
- **Weekly recap switch**: a Settings toggle for the Sunday 7pm reminder (the code already honours `settings:weekRecap = off`).
- **Widget drivers**: send the biggest Charge drivers to the medium widget so it can list +6 / -3 lines.
- **Background Health wake-ups**: add the `com.apple.developer.healthkit.background-delivery` entitlement and switch on Background Delivery for HealthKit in the Apple developer portal. Risk: the TestFlight signing step builds profiles per run, so try it as its own build.

## Open work
- Bug: logged reps saved differently from what was entered (incline 8,8,8 came back 6,6,4). Needs a check on a phone.
- Bug: progression suggests 8 reps for lateral raises when the plan says 12-20.
- Log sheet: cramped set rows, restyle of cooldown, run and mobility sheets, quick-edit of a logged set.
- Conditioning: the 55-item library with benchmarks every 4-6 weeks.
- Older planned weeks still show the old rep ranges.
