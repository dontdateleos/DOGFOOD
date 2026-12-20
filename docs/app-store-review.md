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

Settings › Coach (a coach key, off until one is made): with a key that can read it, a training
summary (sessions, Charge, sleep, bodyweight, meals, targets, injuries; last 90 days) is stored with
Supabase **unencrypted**, so the coach the user chose can read it. Same categories as above, linked,
App Functionality; it is not tracking and not sold. Plans and changes the coach sends wait in the
app until the user accepts them. This alone means the health and fitness answers must be declared.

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

`ITSAppUsesNonExemptEncryption` is false. The only encryption is Apple's own: HTTPS to Supabase
for Account & backup, and CryptoKit (AES-GCM) and CommonCrypto (PBKDF2) to seal the backup. Encryption
built into iOS is exempt, so no export documents are needed.

## Subscriptions (Uptempo Plus)

- Auto-renewable subscriptions in one group, "Uptempo Plus": Monthly A$14.99 with a 7-day free
  trial, Annual A$119.99 with a 14-day free trial (introductory offers set in App Store Connect).
  Purchases are made and handled by Apple through StoreKit; the app stores no payment details.
- The paywall (Settings › Uptempo Plus) shows, above the button, the trial length, the price it
  renews at and how often, that it renews automatically, and "Cancel anytime in Settings › Apple ID
  › Subscriptions, at least 24 hours before it renews." Under it: Restore purchases, Redeem code,
  Terms (Apple's standard licence agreement) and Privacy (the Privacy Policy URL), as guideline
  3.1.2 asks.
- In this build nothing is locked behind the subscription (AppCore `PlusGate`, policy off); the
  reviewer can buy, restore and manage with a sandbox account. Add to the reviewer notes:
  "Uptempo Plus can be tested with any sandbox Apple ID from Settings › Uptempo Plus. All features
  are available without subscribing in this version."
- App Privacy: purchases add nothing to declare (Apple processes them; the app sends nothing).

## Notes for the reviewer

The current notes for 2.0, with the rest of the store page, are in `docs/appstore/listing.md`.

## Still to do in App Store Connect

- Fill in the App Privacy answers above.
- Add the reviewer notes from `docs/appstore/listing.md`.
- Age rating: no objectionable content (4+); it gives training advice, not medical advice.
- Category: Health & Fitness.

## Legal and pricing

See `docs/LAUNCH.md`. In short: the privacy policy is in the app (Settings, Version & legal) and as `docs/privacy.html`
for the Privacy Policy URL; Terms are Apple's standard licence agreement; a one-time medical-advice screen shows on first
launch. Account & backup is visible, so the App Privacy answer above declares email address and health data as collected
and linked to the user.
