# Recover audit

Screens, actions and the night's data, reviewed 22 Dec 2026. The formulas behind Charge and the Sleep score are a
separate review (section 3, to come).

## 1. Fixed

| # | What happened | Now |
|---|---|---|
| 1 | Health's first read of a night was kept for good: open the app while the watch was still sending and 2.5 h stayed | The night fills in as Health gets more. `entry.fromHealth` holds what Health put there; what you typed stays |
| 2 | Steps and active calories froze at the first read of the day | Always the day's total so far |
| 3 | A guessed night blocked Health's real one | The guess gives way |
| 4 | A nap could become the wake time and add to the hours | Only the night's own sleep counts (`HealthMerge.night`) |
| 5 | Hours and wake time were typed unchecked ("730" was 730 h) and could not be cleared | Two time wheels, Asleep and Woke; the hours are worked out; Remove this night, with Undo |
| 6 | Closing the check-in dropped what was typed | Kept |
| 7 | Done on an unchanged guess made it a real night | It stays a guess |
| 8 | Without Health there was no way to check in once Charge showed | "Check in" until last night is in |
| 9 | Charge before last night's sleep was in did not say so | It says so |
| 10 | The time zone was kept from launch, so a flight left the app on the old day | Read each time |
| 11 | Flying west logged the same watch run twice | Matched on its start |
| 12 | Recover and the evening reminder gave two bedtimes | One rule |
| 13 | A forecast at the top beside "Not enough nights to say yet" below | The same test for both |
| 14 | Sleep timing never filled in without a watch | Worked out from the wake time and hours |
| 15 | The week's tip lost its first sentence ("This is not a diagnosis." alone) | Whole |
| 16 | The week used 50 as your normal and 7 h for everyone | Your own normal and need (short = over 30 min under) |
| 17 | Connecting from Recover read 14 days and hid errors; Settings read 30 | 30, and errors show |
| 18 | The low Charge note opened whatever Recover last showed | Charge, today |
| 19 | Edit night showed the morning's Charge and could set off confetti | Just the night |

Nights saved cut short before this are put right for as far back as a read goes (14 days), when the hours are plainly a
watch's (7.43, not 7.5) and Health now has more.

## 2. Left

- Drinks, illness and stress are only asked in the check-in, which does not open by itself when Health has the night.
- Morning Sleep screen and Recover's own line word the same score differently.
- Icons beside the Why rows (the owner's call). Large text: rows have little space at the bottom.

## 3. Formulas

All fixed, with tests in `ChargeRulesTests`. Where the app parts from the web app it does so behind
`SignalInputs.ownRules`, so the web's answer files are still checked exactly.

1. Days older than two weeks kept half-read steps, so normal days read as busy: 60 days are read once after updating.
2. A class or ride only the watch saw cost Charge nothing: it now counts (walks are in the steps).
3. A new watch, or the warmer half of a cycle, was held to 40%: devices are lined up, and small shifts hold to 70%.
4. A first snack or glass in the afternoon lowered Charge: little logged is no longer read as little eaten.
5. Why left out the biggest reason: "You said unwell", "Body under strain" or "Injury" comes first, here and in What would help.
6. Always sleeping short read as well recovered: it now says "Normal for you, but short on sleep."
7. A night not recorded counted as a perfect one: it counts as your usual.
8. "Of your usual week" was wrong for the first month and barely saw runs: weeks lived, every session in its own units.
9. Jet lag over the date line counted 23 hours: the short way round, and faster going west.
10. Putting a night right after training changed nothing: the morning is worked out again.
11. Cool skin and slow breathing counted as strain: only the high side does.
12. Past mornings moved later on: the week shows each morning as it was.
13. Why's parts did not add up to the number: they do, with "Everything else" for what is not listed.
14. One beat mattered too much with a very steady heart rate: the spread has a floor of 1.5.
15. Sleep after 2 pm was cut off (night shifts): read to 6 pm, the night still chosen over a nap.

Left: Charge refills at midnight with no sleep; a 3 h run with fewer than three on record costs little.
