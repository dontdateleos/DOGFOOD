# App Store submission notes

What goes into App Store Connect for Pacemade, and the answers to give. The privacy manifest
(`ios/App/App/PrivacyInfo.xcprivacy`) and `Info.plist` already say the same things in the
build itself.

## App Privacy ("nutrition label")

**Data collection: "Yes, we collect data from this app."**

Online backup is optional, but Apple counts data as *collected* once it is sent off the phone and
kept, and says data collected on an ongoing basis after the first permission must be disclosed. So
declare these five, each with the same three answers:

| Data type | Where it is in App Store Connect | Used for | Linked to the user | Used for tracking |
|---|---|---|---|---|
| Email Address | Contact Info | App Functionality | Yes | No |
| User ID | Identifiers | App Functionality | Yes | No |
| Health | Health & Fitness | App Functionality | Yes | No |
| Fitness | Health & Fitness | App Functionality | Yes | No |
| Other User Content (notes, meals) | User Content | App Functionality | Yes | No |

- Tracking: none. `NSPrivacyTracking` is false and there are no tracking domains.
- Required-reason APIs: `UserDefaults`, for the app's own settings (CA92.1) and to hand
  today's Charge to the widget through the app group (1C8F.1).
- If ads, analytics or tracking are ever added, this table, `PrivacyInfo.xcprivacy` and the policy
  all change first. Health data can never be used for advertising (guideline 5.1.3).

## Apple Health

- Read only. The app never writes to Health.
- Types read: sleep analysis, heart rate, resting heart rate, respiratory rate, sleeping wrist
  temperature, body mass, body fat percentage, VO2 max, step count, active energy, workouts,
  mindful minutes, and dietary energy, protein, carbohydrates, fat and water.
- Purpose string (`NSHealthShareUsageDescription`) names each of these and says the data stays
  on the iPhone unless online backup is turned on.
- Health data is not used for advertising, sold, or shared, which is what guideline 5.1.3 asks.

## Notifications

Local only, and off until the user taps **Remind me** on the bedtime note. Then one
notification is scheduled before bedtime on nights before a hard session. Nothing is pushed
from a server.

## Encryption

`ITSAppUsesNonExemptEncryption` is false: the only encryption is the
standard HTTPS used to reach the backup server, which is exempt.

## Notes for the reviewer (paste into "Notes" under App Review Information)

> Pacemade is a training app for lifting and running. No login is needed. An account is optional and only
> turns on online backup (Settings, Backup & data). It can be deleted there too.
>
> To see it working without Apple Health data: open the app, tap the mascot on the first
> screen to do the morning check-in, then open Workouts and log a session (tap a day on the
> week strip, then a set). The Charge score, its ring around the mascot, the Build tab's
> Training lines and the lock-screen widget all fill in from the check-in and the session.
>
> Apple Health is optional. When connected, Pacemade reads sleep, heart rate and workouts to
> estimate how recovered the user is. It never writes to Health. Nothing leaves
> the device unless the user signs in to back up.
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
launch. Online backup is visible to users, so the App Privacy
answer is the table above, not "Data not collected".
