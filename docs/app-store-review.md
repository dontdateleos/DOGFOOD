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

The backup is encrypted on the phone with a key made there from the password (AES-GCM, PBKDF2). The
key never leaves the phone, so neither the developer nor Supabase can read the stored backup without
the password (the password itself goes to Supabase Auth at sign in, which keeps only a hash). Apple's rules may let end-to-end encrypted data go
undeclared; we declare it anyway, the cautious reading.

Settings › Coach (a coach key, off until one is made): with a key that can read it, a training
summary (sessions, Charge, sleep, bodyweight, meals, targets, injuries; last 90 days) is stored with
Supabase **unencrypted**, so the coach the user chose can read it. Same categories as above, linked,
App Functionality; it is not tracking and not sold. Revoking the last key that can read deletes the
summary from the server (`Sync/supabase-4.sql` adds the delete policy). Plans and changes the coach
sends wait in the app until the user accepts them. This alone means the health and fitness answers must be declared.

- Tracking: none. `NSPrivacyTracking` is false and there are no tracking domains.
- Required-reason APIs: `UserDefaults`, for the app's own settings (CA92.1) and to hand
  today's Charge to the widget through the app group (1C8F.1); file timestamps (C617.1).
- Account deletion (5.1.1(v)): Settings › Backup & data › Account & backup › Delete account deletes the account
  and every backup row on the server (`delete_my_account`).

## Apple Health

- Reads: sleep analysis, heart rate, resting heart rate, respiratory rate, sleeping wrist
  temperature, blood oxygen, body mass, body fat percentage, VO2 max, step count, active energy, workouts, and
  nutrition and water logged in food apps.
- Writes: only the workouts logged in Uptempo (switch in Settings › Devices & recovery › Devices). `NSHealthUpdateUsageDescription`
  says so.
- The read purpose string says the data stays on the iPhone unless Account & backup is on, which
  keeps an encrypted copy only the password unlocks.
- Health data is not used for advertising, sold, or shared, and is not stored in iCloud, which is
  what guideline 5.1.3 asks.

## Notifications

Local only, made on the phone: session reminders, the weekly recap, the bedtime note before a
hard session, and the Low Charge morning note. Each can be turned off in Settings › Notifications.
Nothing is pushed from a server.

## Encryption

`ITSAppUsesNonExemptEncryption` is false. The only encryption is Apple's own: HTTPS to Supabase
for Account & backup, and CryptoKit (AES-GCM) and CommonCrypto (PBKDF2) to seal the backup. Encryption
built into iOS is exempt, so no export documents are needed.

## Subscription

- The whole app is paid by subscription, with a free trial; there is no free version and no
  separate tier. Uptempo subscription: A$10.00/month with a 7-day free trial, or A$100.00/year with a 14-day free trial. Auto-renews; manage or cancel in App Store settings.
- Auto-renewable subscriptions in one group, made and handled by Apple through StoreKit; the app
  stores no payment details. The paywall shows the trial length, the price it renews at and how
  often, that it renews automatically and how to cancel, above the button; under it Restore
  purchases, Redeem code, Terms (Apple's standard licence agreement) and Privacy (the Privacy
  Policy URL), as guideline 3.1.2 asks.
- The app requires a subscription after the free trial. The setup questions on first launch come
  first; then the paywall covers the app until a trial or subscription is active.
- The person's own data stays theirs either way: nothing is deleted or hidden without a
  subscription, and the paywall itself offers Export my data and Delete account (when signed in
  to Account & backup), as well as Restore purchases and Redeem code.
- Reviewer notes: reviewers can start the trial with any sandbox Apple ID; export and account
  deletion work without one (see `docs/appstore/listing.md`).
- App Privacy: purchases add nothing to declare (Apple processes them; the app sends nothing).

## Notes for the reviewer

The current notes for 2.0, with the rest of the store page, are in `docs/appstore/listing.md`.

## Still to do in App Store Connect

- Fill in the App Privacy answers above.
- Add the reviewer notes from `docs/appstore/listing.md`.
- Age rating: no objectionable content (4+); it gives training advice, not medical advice.
- Category: Health & Fitness.

## Legal and pricing

See `docs/LAUNCH.md`. In short: the privacy policy is in the app (Settings › About › Legal) and as `docs/privacy.html`
for the Privacy Policy URL; Terms are Apple's standard licence agreement; a one-time medical-advice screen shows on first
launch. Account & backup is visible, so the App Privacy answer above declares email address and health data as collected
and linked to the user.
