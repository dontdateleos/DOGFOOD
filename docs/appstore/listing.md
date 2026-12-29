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
Uptempo plans your lifting and running around how you slept. A little more on good days, a little less on rough ones, and a line saying why.
```
140 characters. This can change any time without a new build.

## Description (4000 max)

```
Some days you're ready to lift. Some days you slept five hours. Most plans can't tell the difference.

Uptempo plans your strength, running and mobility, then adjusts each day to how recovered you are.

CHARGE
Each morning, one number out of 100 from your sleep, resting heart rate and recent training. When it's low, Uptempo can take a set off your lifts or shorten the run. When it's high, it can add a set. It says so each time, and you can undo it.

TRAIN
Today's session is ready when you open the app. Tap the card to turn it over and change the exercises, or start. Each set shows what you did last time and what to aim for today. A moving figure shows how each lift is done, and the rest timer runs on your lock screen. Trained without your phone? Type it in the way you'd write it in your notes, or let Uptempo match the session from your Apple Watch.

PLAN
Getting stronger, building muscle, running, or just staying fit. Uptempo builds the weeks around it, with an easy one when you need it. Sessions run about 30, 60 or 90 minutes.

FUEL (BETA)
Type a meal or scan a barcode. Calories, protein, carbs and water are set for the day's training.

PROGRESS
Your lifts, runs, sleep and weight over time, and how much work each muscle got this week, counting the share it does in the bigger lifts.

TURN OFF WHAT YOU DON'T USE
Only here to train? Switch Fuel or Recover off in Settings and they're gone.

APPLE HEALTH
Uptempo reads sleep, heart rate, blood oxygen, workouts, steps, body measurements and nutrition. It writes only the sessions you log, and you can switch that off.

YOUR DATA
Your data stays on your iPhone unless you turn on something that sends it. Account & backup is optional, and the backup is encrypted on your phone with a key from your password. If you use an AI coach, you can give it a key to read a summary of your training and suggest changes. That summary is not encrypted, and nothing changes in your plan until you accept it. You can export or erase everything from Settings.

Uptempo gives general training information. It is not medical advice. Check with a doctor before you train hard.

Uptempo needs a subscription after the free trial: A$10.00/month with a 7-day free trial, or A$80.00/year with a 14-day free trial. Prices are for Australia and vary by country. Auto-renews; manage or cancel in App Store settings.

Your own pace. We'll keep the plan up to date.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://thinkswim.com.au/uptempo-privacy.html
```
2,549 characters. The Terms of Use line is Apple's standard licence agreement (EULA), which App Review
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
Uptempo 2.0 is rebuilt as a native iPhone app.
- Charge: one morning score from your sleep, heart rate and training
- Sessions that ease off when Charge is low
- Session cards you can turn over to see and change the lifts
- Log by typing it the way you'd write it in your notes
- Goals for strength, muscle, running, or just staying fit
- Fuel, in beta: type a meal or scan a barcode
- Muscle balance that counts the share each muscle does in the big lifts
Your training history comes across from the previous version.
```
518 characters (4000 max).

## URLs

Set in App Store Connect on 2026-12-21, all on the Thinkswim site:

- Support URL: `https://thinkswim.com.au/uptempo-support.html`
- Privacy Policy URL: `https://thinkswim.com.au/uptempo-privacy.html`
- Marketing URL: `https://thinkswim.com.au/uptempo.html`

## Notes for App Review

Paste into App Review Information › Notes. Sign-in required: **No**.

```
Uptempo is a training app for lifting and running, paid by subscription with a free trial (A$10.00/month with a 7-day free trial, or A$80.00/year with a 14-day free trial; it auto-renews and is managed or cancelled in App Store settings). The app requires a subscription after the free trial: after the first-launch setup questions, a paywall covers the app until a trial or subscription is active. Reviewers can start the trial with any sandbox Apple ID. In a TestFlight or sandbox install the paywall stays out of the way so testers can use the app: to see it there, open Settings > Subscription > Subscribe. Export and account deletion work without a subscription: the paywall itself has Export my data and Delete account (when signed in), and nothing is deleted while locked. No account is needed: the app works without signing in. Account & backup (Settings > Backup & data > Account & backup) is optional and only keeps an encrypted copy of the user's data; it can be deleted in the same place (Delete account).

To see every screen filled in at once: on first launch, tap "Try with sample data" under the first question on Train. It loads a made-up history (sessions, sleep, Charge, meals, a goal and a plan) ending this week. "Sample data · Clear" shows at the top of every tab while it is on; Clear (there, or the first row in Settings) removes it and returns to the first run. Sample data is never backed up to an account, written to Apple Health, or used for notifications.

To start from scratch without Apple Health data:
1. Open the app and answer the short setup on Train (goal, how often, how long, optional weight), then tap Build my first week.
2. Train shows today's session. Tap a set to log it; each set shows last time and today's target. Ticking a set starts the rest timer, which also appears on the lock screen as a Live Activity.
3. Recover > Check in adds last night's sleep by hand. Charge, the morning score, starts after three mornings with sleep, so on day one it says how many mornings it still needs.
4. Fuel > Log meal and Add water fill the day's protein, carbs and water.
5. Plan > Set a goal shows the goal and its progress; Progress shows the trends.

Apple Health is optional. When allowed, Uptempo reads sleep, heart rate, blood oxygen, workouts, steps, body measurements and nutrition to work out Charge and the day's fuel targets, and writes only the sessions logged in the app (a switch in Settings). A strength workout recorded on an Apple Watch today shows on Train as a card to confirm. Health data is not used for advertising and is not stored in iCloud.

Notifications are local only and need iOS permission, asked for when one is first used. After that the Sunday recap and Low Charge mornings are on; each can be switched off in Settings > Notifications.

Uptempo gives general training information and says it is not medical advice.
```
2,010 characters (4000 max).

The reviewer sees Charge filled in with "Try with sample data", so no demo account is needed.

## Screenshots

`shots/<n>-<name>-6.9.png` (1320 × 2868, the 6.9" set) and `shots/<n>-<name>-6.7.png`
(1290 × 2796, the 6.7" set), in this order:

| # | Screen (CI shot) | Caption |
|---|---|---|
| 1 | Train, today's card (`storetrain-white`) | Today's session, ready |
| 2 | Recover, sleep and Charge (`storerecover-black`) | It knows how you slept |
| 3 | Logging, a lift (`storeloglifts-white`) | Last time, and today |
| 4 | Fuel (`storefuel-black`) | Enough for the day's work |
| 5 | Plan (`storebuild-white`) | One goal, week by week |
| 6 | Progress (`storetrack-black`) | Slowly, then clearly |

The CI copies are 780 × 1688 (the simulator's 1170 × 2532 scaled down for the log), shown at
960 px wide in the frame, so they're upscaled about 1.2× with Lanczos. For sharper art, pull the
full-size `native-screens` artifact and pass that folder instead.
