# App Store page: Uptempo 2.0

Copy for App Store Connect, ready to paste. Each block is the exact text; the count after it is
characters as App Store Connect counts them (spaces included). Screenshots are in `shots/`, made by
`node tools/build-appstore-shots.mjs <screens dir>` from the CI screens job.

## App name (30 max)

```
Uptempo: Gym Workout Planner
```
28 characters. Plain "Uptempo" is taken on the store. Set in App Store Connect on 2026-12-21 (the
app there was "Pacemade" before). The name under the icon is still Uptempo.

## Subtitle (30 max)

```
Strength, running & recovery
```
28 characters.

## Promotional text (170 max)

```
Uptempo plans your lifting and running around last night's sleep, logs sessions from your Apple Watch, and tells you what to eat and when to back off.
```
150 characters. This can change any time without a new build.

## Description (4000 max)

```
Uptempo is a training app for lifting and running that changes the plan to fit how you slept, what you did last time and where your goal is.

CHARGE
Each morning Uptempo turns your sleep, resting heart rate and recent training from Apple Health into one score out of 100. Low Charge makes today's session lighter, with the weights brought down and a line saying why. Recover shows what is pulling Charge down most, what would help (an earlier night, an easy day, water) and what tomorrow morning could look like if you sleep your need.

TRAIN
Today's session is ready when you open the app. Every set shows what you did last time and today's target, and the plan moves the weights on when you hit your reps. A rest timer runs on the lock screen. Did a strength session with your Apple Watch? Uptempo matches it to today's plan so you only check the weights and save. Runs, mobility and skill work sit beside your lifts, with a how-to figure for each exercise.

ADAPTIVE PLAN
Set a goal: a lift, a race time, your longest run or weekly distance. Plan shows how far you are from it and, once your trend is clear, when you will get there. It builds training blocks with an easy week, reminds you when a test is due and offers the next target once you reach the goal.

FUEL
Food and water from Apple Health form the base, and meals you add go on top. Uptempo sets protein, carbs and water for the day's training, raises water for long or hot runs, and has one-tap chips for the meals you usually log.

PROGRESS
Charge, resting heart rate, sleep, weight and your lifts over time, with your best sets and the weekly review.

APPLE HEALTH
Uptempo reads sleep, heart rate, blood oxygen, workouts, steps, body measurements and nutrition. It writes only the sessions you log, and you can switch that off.

PRIVATE BY DESIGN
Your data stays on your iPhone. Account & backup is optional: if you turn it on, the backup is encrypted on your phone with a key from your password, so nobody else can read it, us included. Export or erase everything from Settings.

Also: a home screen widget for today's Charge, session reminders, a note on low Charge mornings, and White and Studio Black themes.

Uptempo gives general training information. It is not medical advice. Check with a doctor before you train hard.

Uptempo subscription: A$14.99/month with a 7-day free trial, or A$119.99/year with a 14-day free trial. Auto-renews; manage or cancel in App Store settings.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://dontdateleos.github.io/dogfood/privacy.html
```
2,635 characters. The Terms of Use line is Apple's standard licence agreement (EULA), which App Review
asks to see linked in the description of an app with auto-renewing subscriptions.

## Keywords (100 max, commas, no spaces)

```
lifting,log,tracker,training,program,sleep,run,readiness,macros,protein,coach,5k,marathon,plan,lift
```
99 characters. Words already in the name and subtitle ("gym", "workout", "planner", "strength",
"running", "recovery") are left out, since Apple counts those anyway.

## Category

- Primary: **Health & Fitness**
- Secondary: none (or Sports, optional)

## Age rating

Answers in the questionnaire (App Store Connect › App Information › Age Rating):

| Question | Answer |
|---|---|
| Violence (cartoon, realistic, graphic) | None |
| Sexual content, nudity | None |
| Profanity or crude humour | None |
| Horror or fear themes | None |
| Alcohol, tobacco or drug use or references | None (the morning check-in has an "alcohol last night" tap; that is a self-report, not a reference to drug use) |
| Mature or suggestive themes | None |
| Simulated gambling, contests | None |
| Medical or treatment information | None: general training guidance, with a not-medical-advice note |
| Health or wellness topics | Yes |
| Unrestricted web access | No |
| User-generated content shared with others, messaging or chat | No |
| Advertising | No |
| Parental controls, age assurance | No |

Expected result: **4+**. Check the rating App Store Connect shows after saving; if the health
question raises it, accept what it gives rather than answering differently.

## What's New in 2.0

```
Uptempo 2.0 is rebuilt from the ground up as a native iPhone app.
- Charge: one morning score from your sleep, heart rate and training, and what would help
- Sessions that ease off on low Charge
- Strength sessions from your Apple Watch matched to today's plan
- Last time and today's target on every set
- Plan: goals with a finish date, blocks with an easy week, tests when they're due
- Fuel built on Apple Health's food, with targets for the day's training
- Rest timer on the lock screen, and a Charge widget
- Optional Account & backup, encrypted on your phone
Your training history comes across from the previous version.
```
628 characters (4000 max).

## URLs

- Support URL: `https://github.com/dontdateleos/dogfood/issues` for now. OWNER: App Review wants real
  contact details; put the support email (the `[support email]` placeholder in docs/privacy.html and
  AppCore SettingsModel.swift `supportEmail`) on a page and use that, or at least add it to the policy.
- Privacy Policy URL: `https://dontdateleos.github.io/dogfood/privacy.html` (load it in a browser before submitting;
  GitHub Pages must serve `docs/` from main)
- Marketing URL: none

## Notes for App Review

Paste into App Review Information › Notes. Sign-in required: **No**.

```
Uptempo is a training app for lifting and running, paid by subscription with a free trial (A$14.99/month with a 7-day free trial, or A$119.99/year with a 14-day free trial; it auto-renews and is managed or cancelled in App Store settings). The app requires a subscription after the free trial: after the first-launch setup questions, a paywall covers the app until a trial or subscription is active. Reviewers can start the trial with any sandbox Apple ID. Export and account deletion work without a subscription: the paywall itself has Export my data and Delete account (when signed in), and nothing is deleted while locked. No account is needed: the app works without signing in. Account & backup (Settings > Backup & data > Account & backup) is optional and only keeps an encrypted copy of the user's data; it can be deleted in the same place (Delete account).

To see every screen filled in at once: on first launch, tap "Try with sample data" under the first question on Train. It loads a made-up history (sessions, sleep, Charge, meals, a goal and a plan) ending this week. "Sample data · Clear" shows at the top of every tab while it is on; Clear (there, or the first row in Settings) removes it and returns to the first run. Sample data is never backed up to an account, written to Apple Health, or used for notifications.

To start from scratch without Apple Health data:
1. Open the app and answer the short setup on Train (goal, how often, how long, optional weight), then tap Build my first week.
2. Train shows today's session. Tap a set to log it; each set shows last time and today's target. Ticking a set starts the rest timer, which also appears on the lock screen as a Live Activity.
3. Recover > Check in adds last night's sleep by hand. Charge, the morning score, starts after three mornings with sleep, so on day one it says how many mornings it still needs.
4. Fuel > Log meal and Add water fill the day's protein, carbs and water.
5. Plan > Set a goal shows the goal and its progress; Progress shows the trends.

Apple Health is optional. When allowed, Uptempo reads sleep, heart rate, blood oxygen, workouts, steps, body measurements and nutrition to work out Charge and the day's fuel targets, and writes only the sessions logged in the app (a switch in Settings). A strength workout recorded on an Apple Watch today shows on Train as a card to confirm. Health data is not used for advertising and is not stored in iCloud.

Notifications are local only and off until turned on (Settings > Notifications).

Uptempo gives general training information and says it is not medical advice.
```
2,010 characters (4000 max).

The reviewer sees Charge filled in with "Try with sample data", so no demo account is needed.

## Screenshots

`shots/<n>-<name>-6.9.png` (1320 × 2868, the 6.9" set) and `shots/<n>-<name>-6.7.png`
(1290 × 2796, the 6.7" set), in this order:

| # | Screen (CI shot) | Caption |
|---|---|---|
| 1 | Recover, Charge (`recover-white`) | Train to how you slept |
| 2 | Train, watch card (`watchmatch-black`) | Logs itself from your watch |
| 3 | Log sheet, last time (`lasttime-white`) | Beat last time, set by set |
| 4 | Fuel (`fuelplus-black`) | Fuel for today's session |
| 5 | A lift on Progress, goal reached (`lift-white`) | Lifts climbing to your goal |
| 6 | Progress, trends (`track-black`) | Trends that matter |

The CI copies are 780 × 1688 (the simulator's 1170 × 2532 scaled down for the log), shown at
960 px wide in the frame, so they're upscaled about 1.2× with Lanczos. For sharper art, pull the
full-size `native-screens` artifact and pass that folder instead.
