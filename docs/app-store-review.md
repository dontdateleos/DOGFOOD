# App Store submission notes

What goes into App Store Connect for Uptempo, and the answers to give. The privacy manifest
(`native/Support/PrivacyInfo.xcprivacy`) and the Info.plist strings in `native/project.yml` say the
same things in the build itself.

## App Privacy ("nutrition label")

**Data collection: "Yes, we collect data from this app."** Only with Account & backup turned on,
but Apple asks about the app as a whole.

Declare these, each **linked to the user**, **not used for tracking**, purpose **App
Functionality** only:
- Contact Info › **Email Address** (the account's sign-in).
- Health & Fitness › **Health** and **Fitness** (the backup holds data read from Apple Health and
  the sessions logged in the app).
- User Content › **Other User Content** (meals, notes, goals, injuries in the backup).

The backup is encrypted on the phone with a key made from the password (AES-GCM, PBKDF2), so the
developer and Supabase can't read it. Apple's rules may let end-to-end encrypted data go
undeclared; we declare it anyway, the cautious reading.

- Tracking: none. `NSPrivacyTracking` is false and there are no tracking domains.
- Required-reason APIs: `UserDefaults`, for the app's own settings (CA92.1) and to hand
  today's Charge to the widget through the app group (1C8F.1); file timestamps (C617.1).
- Account deletion (5.1.1(v)): Settings › Account & backup › Delete account deletes the account
  and every backup row on the server (`delete_my_account`).

## Apple Health

- Reads: sleep analysis, heart rate, resting heart rate, respiratory rate, sleeping wrist
  temperature, body mass, body fat percentage, VO2 max, step count, active energy, workouts, and
  nutrition and water logged in food apps.
- Writes: only the workouts logged in Uptempo (switch in Settings). `NSHealthUpdateUsageDescription`
  says so.
- The read purpose string says the data stays on the iPhone unless Account & backup is on, which
  keeps an encrypted copy only the password unlocks.
- Health data is not used for advertising, sold, or shared, and is not stored in iCloud, which is
  what guideline 5.1.3 asks.

## Notifications

Local only, and off until the user taps **Remind me** on the bedtime note. Then one
notification is scheduled before bedtime on nights before a hard session. Nothing is pushed
from a server.

## Encryption

`ITSAppUsesNonExemptEncryption` is false: the app makes no network requests of its own.

## Notes for the reviewer (paste into "Notes" under App Review Information)

> Dogfood is a training app for lifting and running. There is no login.
>
> To see it working without Apple Health data: open the app, tap the mascot on the first
> screen to do the morning check-in, then open Workouts and log a session (tap a day on the
> week strip, then a set). The Charge score, its ring around the mascot, the Build tab's
> Training lines and the lock-screen widget all fill in from the check-in and the session.
>
> Apple Health is optional. When connected, Dogfood reads sleep, heart rate and workouts to
> estimate how recovered the user is. It never writes to Health and nothing leaves the device.
>
> The Live Activity appears on the lock screen once a set is ticked during today's session.

## Still to do in App Store Connect

- Fill in the App Privacy answers above.
- Add the reviewer notes above.
- Age rating: no objectionable content (4+); it gives training advice, not medical advice.
- Category: Health & Fitness.

## Legal and pricing

See `docs/LAUNCH.md`. In short: the privacy policy is in the app (Settings, Version & legal) and as `docs/privacy.html`
for the Privacy Policy URL; Terms are Apple's standard licence agreement; a one-time medical-advice screen shows on first
launch. Account & backup is visible, so the App Privacy answer above declares email address and health data as collected
and linked to the user.
